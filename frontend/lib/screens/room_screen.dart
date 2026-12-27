import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';

import '../services/api_client.dart';
import '../services/crypto_service.dart';
import '../services/face_inference_service.dart';
import '../services/room_key_service.dart';
import '../theme/app_theme.dart';
import 'room_key_screen.dart';

class RoomScreen extends StatefulWidget {
  final Map<String, dynamic> room;
  const RoomScreen({super.key, required this.room});

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  List<dynamic> _myPhotos = [];
  bool _loadingPhotos = false;
  bool _uploading = false;
  String? _uploadStatus;
  String? _error;
  Uint8List? _roomKey;

  String get roomId => widget.room['id'].toString();
  String get roomCode => widget.room['code'].toString();
  String get roomName => widget.room['name']?.toString() ?? '';
  bool get isCreator => widget.room['is_creator'] == true;
  bool get canUpload =>
      widget.room['upload_permission'] == 'anyone' || isCreator;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _initKey();
  }

  final _inviteLinkCtrl = TextEditingController();
  bool _loadingKey = true;

  @override
  void dispose() {
    _tabCtrl.dispose();
    _inviteLinkCtrl.dispose();
    super.dispose();
  }

  // ── Key Management ────────────────────────────────────────────────────────

  Future<void> _initKey() async {
    final key = await CryptoService.instance.getRoomKey(roomId);
    if (mounted) {
      setState(() {
        _roomKey = key;
        _loadingKey = false;
      });
      if (key != null) {
        _loadMyPhotos();
      }
    }
  }

  Future<void> _importInviteLink(String raw) async {
    final parsed = RoomKeyService.instance.parseJoinUri(raw.trim());
    if (parsed == null) {
      setState(() => _error =
          'Invalid invite link. Paste a full picping://join#code=...&key=... link.');
      return;
    }
    if (parsed.roomCode != roomCode) {
      setState(() => _error =
          'That invite link is for room ${parsed.roomCode}, not $roomCode.');
      return;
    }
    await CryptoService.instance.saveRoomKey(roomId, parsed.key);
    _inviteLinkCtrl.clear();
    if (mounted) {
      setState(() {
        _roomKey = parsed.key;
        _error = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Room key imported. Photos unlocked on this device.'),
          backgroundColor: AppTheme.success,
        ),
      );
      _loadMyPhotos();
    }
  }

  Future<void> _scanKeyQr() async {
    final scanned = await showDialog<String>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: AppTheme.bgCard,
        shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  Text('Scan Room Key QR', style: AppTheme.heading),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 280,
              child: ClipRRect(
                borderRadius: AppTheme.radiusMd,
                child: MobileScanner(
                  onDetect: (capture) {
                    final value = capture.barcodes.firstOrNull?.rawValue;
                    if (value != null && value.isNotEmpty) {
                      Navigator.pop(context, value);
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
    if (scanned != null && mounted) {
      await _importInviteLink(scanned);
    }
  }

  void _showKeyScreen() {
    if (_roomKey == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RoomKeyScreen(
        roomCode: roomCode,
        roomName: roomName,
        roomKey: _roomKey!,
      ),
    ));
  }

  // ── Photo Loading ─────────────────────────────────────────────────────────

  Future<void> _loadMyPhotos() async {
    setState(() {
      _loadingPhotos = true;
      _error = null;
    });
    try {
      final photos = await ApiClient.getMyPhotos(roomId);
      setState(() => _myPhotos = photos);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingPhotos = false);
    }
  }

  // ── Photo Upload (Client-Side Encrypted) ───────────────────────────────────

  Future<void> _uploadPhoto() async {
    final key = _roomKey;
    if (key == null) {
      if (mounted) {
        setState(() {
          _error =
              'Room key is missing on this device. Scan the QR code or paste the invite link first.';
        });
      }
      return;
    }

    final picker = ImagePicker();
    final files = await picker.pickMultiImage(
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 85,
    );
    if (files.isEmpty) return;

    setState(() {
      _uploading = true;
      _error = null;
      _uploadStatus = null;
    });

    int succeeded = 0, failed = 0;

    for (int i = 0; i < files.length; i++) {
      final file = files[i];
      setState(() => _uploadStatus =
          'Analyzing faces (${i + 1} of ${files.length})…');

      try {
        // 1. Client-side face detection & ArcFace 512-d embedding extraction
        List<Map<String, dynamic>> faceResults = [];
        try {
          final results = await FaceInferenceService.instance
              .detectAndEmbedFromPath(file.path);
          faceResults = results.map((r) => r.toJson()).toList();
        } catch (err) {
          debugPrint('[Upload] Client face detection notice: $err');
        }

        // 2. Client-side AES-256-GCM encryption with the room key
        setState(() => _uploadStatus =
            'Encrypting photo ${i + 1} of ${files.length}…');
        final plainBytes = await file.readAsBytes();
        final encryptedBytes =
            await CryptoService.instance.encryptPhoto(plainBytes, key);

        // 3. Upload ONLY encrypted ciphertext blob to Supabase Storage
        setState(() => _uploadStatus =
            'Uploading encrypted photo ${i + 1} of ${files.length}…');
        await ApiClient.uploadEncryptedPhoto(
          roomId,
          encryptedBytes,
          faceResults,
        );
        succeeded++;
      } on ApiException catch (e) {
        failed++;
        debugPrint('Upload API error for ${file.name}: ${e.message}');
      } catch (e) {
        failed++;
        debugPrint('Upload error for ${file.name}: $e');
      }
    }

    if (!mounted) return;
    setState(() {
      _uploading = false;
      _uploadStatus = null;
    });

    if (failed == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '✅ $succeeded encrypted photo${succeeded == 1 ? '' : 's'} uploaded!'),
          backgroundColor: AppTheme.success,
        ),
      );
    } else if (succeeded > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ $succeeded uploaded, ⚠️ $failed failed'),
          backgroundColor: AppTheme.gold,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Upload failed. Please check network and try again.'),
          backgroundColor: AppTheme.error,
        ),
      );
    }

    _loadMyPhotos();
  }

  void _copyCode() {
    Clipboard.setData(ClipboardData(text: roomCode));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Room code copied!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDeep,
      body: AppTheme.gradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              _buildTabBar(),
              Expanded(
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _buildPhotosTab(),
                    _buildSharingTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: (canUpload && _roomKey != null) ? _buildFab() : null,
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_ios_rounded,
                color: AppTheme.textPrimary, size: 20),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  roomName.isNotEmpty ? roomName : 'Room',
                  style: AppTheme.heading,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.glassLight,
                      borderRadius: AppTheme.radiusFull,
                      border: Border.all(color: AppTheme.glassBorder),
                    ),
                    child: Text(
                      roomCode,
                      style: AppTheme.caption.copyWith(
                        color: AppTheme.primary,
                        fontFamily: 'monospace',
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                ]),
              ],
            ),
          ),
          if (_roomKey != null)
            IconButton(
              tooltip: 'Show Room QR & Share',
              onPressed: _showKeyScreen,
              icon: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: AppTheme.radiusSm,
                  boxShadow: AppTheme.primaryGlow,
                ),
                child: const Icon(Icons.qr_code_rounded,
                    color: Colors.white, size: 18),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          color: AppTheme.glassLight,
          borderRadius: AppTheme.radiusMd,
          border: Border.all(color: AppTheme.glassBorder),
        ),
        child: TabBar(
          controller: _tabCtrl,
          indicator: BoxDecoration(
            gradient: AppTheme.primaryGradient,
            borderRadius: AppTheme.radiusMd,
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          labelStyle: AppTheme.label.copyWith(fontSize: 12),
          unselectedLabelStyle:
              AppTheme.label.copyWith(fontSize: 12, color: AppTheme.textMuted),
          dividerColor: Colors.transparent,
          tabs: const [
            Tab(text: 'My Photos'),
            Tab(text: 'Share Room'),
          ],
        ),
      ),
    );
  }

  // ── Photos Tab ────────────────────────────────────────────────────────────

  Widget _buildPhotosTab() {
    if (_loadingKey) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }
    if (_roomKey == null) {
      return _buildMissingKeyCard();
    }
    if (_uploading) {
      return _buildUploadProgress();
    }
    if (_loadingPhotos && _myPhotos.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }
    if (_error != null && _myPhotos.isEmpty) {
      return _buildError(_error!);
    }
    if (_myPhotos.isEmpty) {
      return _buildEmptyState();
    }
    return RefreshIndicator(
      onRefresh: _loadMyPhotos,
      color: AppTheme.primary,
      child: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.85,
        ),
        itemCount: _myPhotos.length,
        itemBuilder: (_, i) {
          final photo = _myPhotos[i];
          return _PhotoCard(
            photo: photo,
            roomKey: _roomKey ?? Uint8List(32),
          ).animate().fadeIn(delay: (i * 60).ms).scale(
                begin: const Offset(0.9, 0.9),
                duration: 300.ms,
                curve: Curves.easeOut,
              );
        },
      ),
    );
  }

  Widget _buildUploadProgress() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(
              color: AppTheme.primary,
              strokeWidth: 3,
            ),
          )
              .animate(onPlay: (c) => c.repeat())
              .shimmer(
                  duration: 1500.ms,
                  color: AppTheme.primary.withOpacity(0.3)),
          const SizedBox(height: 20),
          if (_uploadStatus != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                _uploadStatus!,
                style: AppTheme.body,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMissingKeyCard() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: AppTheme.glassCard(borderColor: AppTheme.gold.withValues(alpha: 0.45)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.vpn_key_outlined, color: AppTheme.gold, size: 40),
            const SizedBox(height: 12),
            Text('Room key required on this device',
                style: AppTheme.heading, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              'Keys are random and never derived from the room code. '
              'Ask the room creator for the invite link or QR code to view or upload photos.',
              style: AppTheme.body,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _inviteLinkCtrl,
              decoration: const InputDecoration(
                labelText: 'Invite link (picping://join#code=...&key=...)',
                prefixIcon: Icon(Icons.link_rounded),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.error)),
            ],
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () => _importInviteLink(_inviteLinkCtrl.text),
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Unlock with Invite Link'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _scanKeyQr,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scan Room Key QR'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppTheme.primaryGradient,
              boxShadow: AppTheme.primaryGlow,
            ),
            child: const Icon(Icons.photo_library_outlined,
                color: Colors.white, size: 36),
          ).animate().scale(duration: 600.ms, curve: Curves.elasticOut),
          const SizedBox(height: 20),
          Text('No matched photos yet', style: AppTheme.heading),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Upload photos to this room or wait for others. '
              'Photos where your face is detected will appear here automatically.',
              style: AppTheme.body,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 20),
          if (canUpload)
            ElevatedButton.icon(
              onPressed: _uploadPhoto,
              icon: const Icon(Icons.add_photo_alternate_rounded),
              label: const Text('Upload Photos Now'),
            )
          else
            OutlinedButton.icon(
              onPressed: _loadMyPhotos,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Refresh'),
            ),
        ],
      ),
    );
  }

  Widget _buildError(String msg) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                color: AppTheme.error, size: 48),
            const SizedBox(height: 16),
            Text(msg, style: AppTheme.body, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
                onPressed: _loadMyPhotos, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  // ── Sharing Tab ───────────────────────────────────────────────────────────

  Widget _buildSharingTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: AppTheme.glassCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: AppTheme.primaryGradient,
                      borderRadius: AppTheme.radiusSm,
                    ),
                    child: const Icon(Icons.pin_rounded,
                        color: Colors.white, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Room Code', style: AppTheme.label),
                      Text('Share with friends to join this room',
                          style: AppTheme.bodySmall),
                    ],
                  ),
                ]),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withOpacity(0.08),
                        borderRadius: AppTheme.radiusSm,
                        border: Border.all(
                            color: AppTheme.primary.withOpacity(0.2)),
                      ),
                      child: Text(
                        roomCode,
                        style: AppTheme.displayMd.copyWith(
                          fontFamily: 'monospace',
                          letterSpacing: 8,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton(
                      onPressed: _copyCode,
                      icon: const Icon(Icons.copy_rounded,
                          color: AppTheme.textSecondary, size: 20),
                    ),
                    IconButton(
                      onPressed: () => Share.share(
                        'Join my PICPING room with code: $roomCode',
                      ),
                      icon: const Icon(Icons.ios_share_rounded,
                          color: AppTheme.textSecondary, size: 20),
                    ),
                  ],
                ),
              ],
            ),
          ).animate().fadeIn().slideY(begin: 0.15),
          const SizedBox(height: 16),
          if (_roomKey != null)
            GestureDetector(
              onTap: _showKeyScreen,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: AppTheme.radiusMd,
                  boxShadow: AppTheme.primaryGlow,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.qr_code_rounded,
                        color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Text('Show Room QR Code', style: AppTheme.buttonText),
                  ],
                ),
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: _scanKeyQr,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scan Room Key QR to Unlock'),
            ),
        ],
      ),
    );
  }

  // ── FAB ───────────────────────────────────────────────────────────────────

  Widget _buildFab() {
    return FloatingActionButton.extended(
      onPressed: _uploading ? null : _uploadPhoto,
      backgroundColor: Colors.transparent,
      elevation: 0,
      label: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: AppTheme.radiusFull,
          boxShadow: AppTheme.primaryGlow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add_photo_alternate_rounded,
                color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Text('Upload Photos', style: AppTheme.buttonText),
          ],
        ),
      ),
    );
  }
}

// ── Photo Card with Decryption ───────────────────────────────────────────────

class _PhotoCard extends StatefulWidget {
  final Map<String, dynamic> photo;
  final Uint8List roomKey;

  const _PhotoCard({required this.photo, required this.roomKey});

  @override
  State<_PhotoCard> createState() => _PhotoCardState();
}

class _PhotoCardState extends State<_PhotoCard> {
  Uint8List? _decryptedBytes;
  bool _loading = true;
  bool _error = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadAndDecrypt();
  }

  Future<void> _loadAndDecrypt() async {
    try {
      final url = widget.photo['signed_url'] as String;
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) throw Exception('Download failed');

      final isEncrypted = widget.photo['encrypted'] == true;
      if (isEncrypted) {
        try {
          final plain = await CryptoService.instance.decryptPhoto(
            response.bodyBytes,
            widget.roomKey,
          );
          if (mounted) {
            setState(() {
              _decryptedBytes = plain;
              _loading = false;
            });
          }
        } catch (decErr) {
          debugPrint('[PhotoCard] Decryption error: $decErr');
          if (mounted) {
            setState(() {
              _error = true;
              _loading = false;
            });
          }
        }
      } else {
        if (mounted) {
          setState(() {
            _decryptedBytes = response.bodyBytes;
            _loading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _savePhoto() async {
    if (_decryptedBytes == null || _saving) return;
    setState(() => _saving = true);
    try {
      await Gal.putImageBytes(_decryptedBytes!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Photo saved to gallery'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ Could not save photo to device'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openViewer() {
    if (_decryptedBytes == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenPhotoViewer(
          imageBytes: _decryptedBytes!,
          similarityScore: widget.photo['similarity_score'],
          onSave: _savePhoto,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _openViewer,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: AppTheme.radiusMd,
          color: AppTheme.bgCard,
          border: Border.all(color: AppTheme.glassBorder),
          boxShadow: AppTheme.cardShadow,
        ),
        clipBehavior: Clip.hardEdge,
        child: Stack(
          children: [
            if (_loading)
              const Center(
                child: CircularProgressIndicator(
                    color: AppTheme.primary, strokeWidth: 2),
              )
            else if (_error || _decryptedBytes == null)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.broken_image_outlined,
                        color: AppTheme.textMuted, size: 32),
                    const SizedBox(height: 4),
                    Text('Load failed',
                        style: AppTheme.caption, textAlign: TextAlign.center),
                  ],
                ),
              )
            else
              Positioned.fill(
                child: Image.memory(
                  _decryptedBytes!,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),

            // Download icon button (bottom-right)
            if (_decryptedBytes != null)
              Positioned(
                bottom: 8,
                right: 8,
                child: GestureDetector(
                  onTap: _savePhoto,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.65),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(
                            Icons.download_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Full Screen Photo Viewer ────────────────────────────────────────────────

class _FullScreenPhotoViewer extends StatefulWidget {
  final Uint8List imageBytes;
  final dynamic similarityScore;
  final Future<void> Function() onSave;

  const _FullScreenPhotoViewer({
    required this.imageBytes,
    this.similarityScore,
    required this.onSave,
  });

  @override
  State<_FullScreenPhotoViewer> createState() => _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState extends State<_FullScreenPhotoViewer> {
  bool _saving = false;

  Future<void> _handleSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    await widget.onSave();
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Zoomable / pannable image
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.memory(
                  widget.imageBytes,
                  fit: BoxFit.contain,
                ),
              ),
            ),

            // Top action bar with back button, match badge, and download button
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.arrow_back_ios_rounded,
                          color: Colors.white, size: 18),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Download Photo',
                    onPressed: _saving ? null : _handleSave,
                        icon: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.download_rounded,
                                  color: Colors.white, size: 20),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
