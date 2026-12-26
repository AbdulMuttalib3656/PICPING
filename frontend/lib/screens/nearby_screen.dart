import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nearby_service/nearby_service.dart';

import '../services/face_inference_service.dart';
import '../services/nearby_share_service.dart';
import '../theme/app_theme.dart';

class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key});

  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen>
    with SingleTickerProviderStateMixin {
  bool _ready = false;
  bool _permissionError = false;
  String? _error;

  List<NearbyDevice> _peers = [];
  NearbyDevice? _connectedDevice;
  bool _connecting = false;

  final List<String> _receivedPhotoPaths = [];
  Map<String, dynamic>? _pendingFileRequest; // {requestId, sender}

  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _setup();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _setup() async {
    if (kIsWeb || !Platform.isAndroid) {
      if (mounted) {
        setState(() {
          _error =
              'Nearby Wi-Fi Direct sharing is available on Android devices only. '
              'Use Rooms on Web or iOS to share encrypted photos.';
        });
      }
      return;
    }
    try {
      await NearbyShareService.initialize();
      final granted =
          await NearbyShareService.requestPermissionsAndCheckWifi();
      if (!granted) {
        setState(() => _permissionError = true);
        return;
      }
      await NearbyShareService.startDiscovery();
      NearbyShareService.peersStream().listen((peers) {
        if (mounted) setState(() => _peers = peers);
      });
      setState(() => _ready = true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _connectTo(NearbyDevice device) async {
    setState(() => _connecting = true);
    try {
      final ok = await NearbyShareService.connect(device);
      if (!ok) {
        setState(() {
          _connecting = false;
          _error = 'Could not connect to that device.';
        });
        return;
      }
      NearbyShareService.connectedDeviceStream(device).listen((event) async {
        final connected = event?.status.isConnected ?? false;
        if (connected && _connectedDevice == null) {
          setState(() {
            _connectedDevice = event;
            _connecting = false;
          });
          await NearbyShareService.startCommunicationChannel(
            deviceId: device.info.id,
            onMessage: _handleMessage,
            onFiles: _handleFiles,
          );
        } else if (!connected) {
          setState(() => _connectedDevice = null);
        }
      });
    } catch (e) {
      setState(() {
        _connecting = false;
        _error = e.toString();
      });
    }
  }

  void _handleMessage(ReceivedNearbyMessage message) {
    final content = message.content;
    if (content is NearbyMessageFilesRequest) {
      setState(() {
        _pendingFileRequest = {
          'requestId': content.id,
          'sender': message.sender,
        };
      });
    }
  }

  Future<void> _handleFiles(ReceivedNearbyFilesPack pack) async {
    final paths = pack.files.map((f) => f.path).toList();
    if (paths.isEmpty) return;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Processing received photo on-device…'),
          duration: Duration(seconds: 2),
        ),
      );
    }

    try {
      for (final path in paths) {
        final file = File(path);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          // Verify photo locally using on-device face detector
          final faces =
              await FaceInferenceService.instance.detectAndEmbed(bytes);

          if (faces.isNotEmpty) {
            if (mounted) {
              setState(() => _receivedPhotoPaths.add(path));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                      '✅ Received photo with ${faces.length} face${faces.length == 1 ? '' : 's'} detected!'),
                  backgroundColor: AppTheme.success,
                ),
              );
            }
          } else {
            // Keep the photo anyway since it was explicitly sent P2P
            if (mounted) {
              setState(() => _receivedPhotoPaths.add(path));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('✅ Photo received and saved locally.'),
                ),
              );
            }
          }
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _receivedPhotoPaths.addAll(paths));
      }
    }
  }

  Future<void> _acceptFileRequest(bool accept) async {
    if (_pendingFileRequest == null) return;
    NearbyShareService.respondToFileRequest(
      receiver: _pendingFileRequest!['sender'] as NearbyDeviceInfo,
      requestId: _pendingFileRequest!['requestId'] as String,
      isAccepted: accept,
    );
    setState(() => _pendingFileRequest = null);
  }

  Future<void> _sendPhoto() async {
    if (_connectedDevice == null) return;
    final picker = ImagePicker();
    final file =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 92);
    if (file == null) return;

    NearbyShareService.sendFileRequest(
      receiver: _connectedDevice!.info,
      filePath: file.path,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Photo request sent — waiting for peer to accept.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDeep,
      body: AppTheme.gradientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: _buildBody(),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_permissionError) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: AppTheme.glassCard(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded,
                  color: AppTheme.coral, size: 48),
              const SizedBox(height: 16),
              Text('Wi-Fi & Location Required', style: AppTheme.heading),
              const SizedBox(height: 8),
              Text(
                'Nearby Sharing uses local Wi-Fi Direct to discover and transfer photos offline without internet.',
                style: AppTheme.body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _setup,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Grant & Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (!_ready) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }

    if (_pendingFileRequest != null) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: AppTheme.glassCard(
            borderColor: AppTheme.primary.withOpacity(0.4),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppTheme.primaryGradient,
                  boxShadow: AppTheme.primaryGlow,
                ),
                child: const Icon(Icons.photo_library_rounded,
                    color: Colors.white, size: 28),
              ),
              const SizedBox(height: 16),
              Text('Incoming Photo', style: AppTheme.heading),
              const SizedBox(height: 8),
              Text(
                'A nearby device wants to transfer a photo directly to you.',
                style: AppTheme.body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _acceptFileRequest(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textMuted,
                        side: const BorderSide(color: AppTheme.glassBorder),
                      ),
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _acceptFileRequest(true),
                      child: const Text('Accept'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ).animate().scale(duration: 400.ms, curve: Curves.easeOut),
      );
    }

    if (_connectedDevice != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.glassCard(
              borderColor: AppTheme.success.withOpacity(0.3),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.success.withOpacity(0.15),
                    borderRadius: AppTheme.radiusSm,
                  ),
                  child: const Icon(Icons.wifi_tethering_rounded,
                      color: AppTheme.success, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Connected Peer', style: AppTheme.label),
                      Text(_connectedDevice!.info.id,
                          style: AppTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ).animate().fadeIn(),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: _sendPhoto,
            child: Container(
              height: 52,
              decoration: BoxDecoration(
                gradient: AppTheme.coralGradient,
                borderRadius: AppTheme.radiusMd,
                boxShadow: AppTheme.coralGlow,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.send_rounded,
                      color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text('Send a Photo', style: AppTheme.buttonText),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Received Photos', style: AppTheme.heading),
          const SizedBox(height: 12),
          Expanded(
            child: _receivedPhotoPaths.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.photo_outlined,
                            color: AppTheme.textMuted, size: 40),
                        const SizedBox(height: 8),
                        Text('No photos received yet',
                            style: AppTheme.bodySmall),
                      ],
                    ),
                  )
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.85,
                    ),
                    itemCount: _receivedPhotoPaths.length,
                    itemBuilder: (context, i) {
                      final path = _receivedPhotoPaths[i];
                      return GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            PageRouteBuilder(
                              opaque: false,
                              barrierColor: Colors.black87,
                              pageBuilder: (_, __, ___) =>
                                  _NearbyPhotoViewer(path: path, index: i),
                            ),
                          );
                        },
                        child: Hero(
                          tag: 'nearby_photo_$i',
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: AppTheme.radiusMd,
                              color: AppTheme.bgCard,
                              border: Border.all(color: AppTheme.glassBorder),
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: Image.file(File(path),
                                      fit: BoxFit.cover),
                                ),
                                Positioned(
                                  right: 6,
                                  bottom: 6,
                                  child: Material(
                                    color: Colors.black54,
                                    shape: const CircleBorder(),
                                    child: IconButton(
                                      icon: const Icon(Icons.download_rounded,
                                          color: Colors.white, size: 18),
                                      onPressed: () async {
                                        try {
                                          await Gal.putImage(path);
                                          if (!mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                                content: Text(
                                                    'Saved to your photo gallery!')),
                                          );
                                        } catch (e) {
                                          if (!mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                                content:
                                                    Text('Could not save: $e')),
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.error.withOpacity(0.1),
              borderRadius: AppTheme.radiusSm,
              border: Border.all(color: AppTheme.error.withOpacity(0.3)),
            ),
            child: Text(_error!,
                style:
                    AppTheme.bodySmall.copyWith(color: AppTheme.error)),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Text('Nearby Devices', style: AppTheme.heading),
            const Spacer(),
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (_, __) => Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.teal.withOpacity(0.4 + _pulseCtrl.value * 0.6),
                  boxShadow: AppTheme.cyanGlow,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('Scanning', style: AppTheme.caption.copyWith(color: AppTheme.teal)),
          ],
        ),
        const SizedBox(height: 12),
        if (_peers.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.glassLight,
                      border: Border.all(color: AppTheme.glassBorder),
                    ),
                    child: const Icon(Icons.wifi_tethering_rounded,
                        color: AppTheme.textMuted, size: 32),
                  ).animate(onPlay: (c) => c.repeat(reverse: true)).scale(
                      begin: const Offset(0.9, 0.9),
                      end: const Offset(1.05, 1.05),
                      duration: 1500.ms),
                  const SizedBox(height: 16),
                  Text('Searching for devices…', style: AppTheme.subheading),
                  const SizedBox(height: 6),
                  Text(
                    'Make sure other devices have Nearby Sharing open.',
                    style: AppTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              itemCount: _peers.length,
              itemBuilder: (context, i) {
                final device = _peers[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: AppTheme.glassCard(),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: AppTheme.primaryGradient,
                        borderRadius: AppTheme.radiusSm,
                      ),
                      child: const Icon(Icons.phone_android_rounded,
                          color: Colors.white, size: 18),
                    ),
                    title: Text(device.info.id, style: AppTheme.label),
                    subtitle: Text('Tap to connect directly',
                        style: AppTheme.bodySmall),
                    trailing: _connecting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.primary,
                            ),
                          )
                        : const Icon(Icons.chevron_right_rounded,
                            color: AppTheme.textMuted, size: 20),
                    onTap: _connecting ? null : () => _connectTo(device),
                  ),
                ).animate().fadeIn(delay: (i * 60).ms).slideY(begin: 0.1);
              },
            ),
          ),
      ],
    );
  }
}

// ── Full-screen viewer for nearby received photos ─────────────────────────────
class _NearbyPhotoViewer extends StatelessWidget {
  final String path;
  final int index;

  const _NearbyPhotoViewer({required this.path, required this.index});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.black54,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(
            'Photo ${index + 1}',
            style: AppTheme.label.copyWith(color: Colors.white),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.download_rounded, color: Colors.white),
              tooltip: 'Save to Gallery',
              onPressed: () async {
                try {
                  await Gal.putImage(path);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Saved to your photo gallery!')),
                  );
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Could not save: $e')),
                  );
                }
              },
            ),
          ],
        ),
        body: Center(
          child: Hero(
            tag: 'nearby_photo_$index',
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Image.file(
                File(path),
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.broken_image_rounded,
                  color: Colors.white54,
                  size: 60,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}