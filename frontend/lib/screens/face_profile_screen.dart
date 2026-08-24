import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/api_client.dart';
import '../theme/app_theme.dart';

class FaceProfileScreen extends StatefulWidget {
  const FaceProfileScreen({super.key});

  @override
  State<FaceProfileScreen> createState() => _FaceProfileScreenState();
}

class _FaceProfileScreenState extends State<FaceProfileScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _status;

  bool _loadingStatus = true;
  bool _processing    = false;
  String? _processStep;
  String? _error;
  bool _consentGiven  = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ── Data Loading ─────────────────────────────────────────────────────────

  Future<void> _load() async {
    if (mounted) setState(() { _loadingStatus = true; _error = null; });
    try {
      final results = await Future.wait([
        ApiClient.getMe(),
        ApiClient.getFaceProfileStatus(),
      ]);
      if (mounted) {
        setState(() {
          _user   = results[0] as Map<String, dynamic>;
          _status = results[1] as Map<String, dynamic>;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingStatus = false);
    }
  }

  bool get _enrolled => _status?['enrolled'] == true;

  // ── Enrollment Entry Point ───────────────────────────────────────────────

  Future<void> _startEnrollmentFlow() async {
    // Step 1: Consent
    if (!_consentGiven) {
      final ok = await _showConsentDialog();
      if (!ok) return;
    }

    // Step 2: Choose mode — Guided Face ID Camera (Primary) or Gallery (Alternative)
    final mode = await _showModeDialog();
    if (mode == null) return;

    if (mode == 'camera') {
      await _startGuidedFaceIdCapture();
    } else if (mode == 'gallery') {
      await _pickFromGallery();
    }
  }

  // ── Guided Face ID Camera Capture Flow (3 Angles) ─────────────────────────

  Future<void> _startGuidedFaceIdCapture() async {
    try {
      final camStatus = await Permission.camera.request();
      if (camStatus.isDenied || camStatus.isPermanentlyDenied) {
        if (mounted) {
          setState(() => _error =
              'Camera permission is required for Face ID enrollment. Please enable it in Settings or choose from Gallery.');
        }
        return;
      }
    } catch (_) {}

    final picker = ImagePicker();
    final List<String> capturedPaths = [];

    final steps = [
      {
        'title': 'Step 1: Frontal Pose',
        'subtitle': 'Look directly at the front camera with a neutral expression.',
        'icon': Icons.face_rounded,
      },
      {
        'title': 'Step 2: Turn Left',
        'subtitle': 'Turn your head slightly to the left (~25°) and capture.',
        'icon': Icons.turn_left_rounded,
      },
      {
        'title': 'Step 3: Turn Right',
        'subtitle': 'Turn your head slightly to the right (~25°) and capture.',
        'icon': Icons.turn_right_rounded,
      },
    ];

    for (int i = 0; i < steps.length; i++) {
      if (!mounted) return;

      // Show angle prompt dialog before launching camera
      final proceed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusLg),
          title: Row(
            children: [
              Icon(steps[i]['icon'] as IconData, color: AppTheme.primary, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  steps[i]['title'] as String,
                  style: AppTheme.heading.copyWith(fontSize: 18),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                steps[i]['subtitle'] as String,
                style: AppTheme.body,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(3, (stepIdx) {
                  final isDone = stepIdx < i;
                  final isCurrent = stepIdx == i;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDone
                          ? AppTheme.success.withOpacity(0.2)
                          : isCurrent
                              ? AppTheme.primary.withOpacity(0.2)
                              : AppTheme.glassLight,
                      borderRadius: AppTheme.radiusFull,
                      border: Border.all(
                        color: isDone
                            ? AppTheme.success
                            : isCurrent
                                ? AppTheme.primary
                                : AppTheme.glassBorder,
                      ),
                    ),
                    child: Text(
                      isDone
                          ? '✓ Angle ${stepIdx + 1}'
                          : isCurrent
                              ? '• Angle ${stepIdx + 1}'
                              : 'Angle ${stepIdx + 1}',
                      style: AppTheme.caption.copyWith(
                        color: isDone
                            ? AppTheme.success
                            : isCurrent
                                ? AppTheme.primary
                                : AppTheme.textMuted,
                        fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('Cancel', style: AppTheme.body.copyWith(color: AppTheme.textMuted)),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.camera_alt_rounded, size: 18),
              label: Text(i == 0 ? 'Start Capture' : 'Capture Next Angle'),
            ),
          ],
        ),
      );

      if (proceed != true) return;

      try {
        final picked = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 90,
          preferredCameraDevice: CameraDevice.front,
        );

        if (picked == null) {
          // User cancelled camera
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Enrollment cancelled.')),
            );
          }
          return;
        }

        capturedPaths.add(picked.path);
      } catch (err) {
        if (mounted) {
          setState(() => _error = 'Could not open camera: $err');
        }
        return;
      }
    }

    if (capturedPaths.length == 3) {
      await _processAndEnrollFiles(capturedPaths);
    }
  }

  // ── Gallery Picker Flow ──────────────────────────────────────────────────

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    try {
      final files = await picker.pickMultiImage(
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 90,
      );

      if (files.isEmpty) return;
      final paths = files.take(3).map((f) => f.path).toList();
      await _processAndEnrollFiles(paths);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not pick photos from gallery: $e');
    }
  }

  // ── Multi-Angle Backend Enrollment Pipeline ──────────────────────────────

  Future<void> _processAndEnrollFiles(List<String> filePaths) async {
    if (!mounted || filePaths.isEmpty) return;
    setState(() {
      _processing = true;
      _processStep = 'Validating ${filePaths.length} capture(s)…';
      _error = null;
    });

    try {
      for (final p in filePaths) {
        final f = File(p);
        if (!await f.exists() || await f.length() == 0) {
          throw const ApiException(400, 'Captured photo file is missing or empty.');
        }
      }

      if (mounted) {
        setState(() => _processStep =
            'Analyzing ${filePaths.length} facial angles on secure server…');
      }

      await ApiClient.uploadFaceProfilePhotos(
        filePaths,
        consentAccepted: true,
      );

      if (mounted) setState(() => _consentGiven = true);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✅ Face ID enrolled successfully with ${filePaths.length} angle(s)! Photos discarded.',
          ),
          backgroundColor: AppTheme.success,
          duration: const Duration(seconds: 4),
        ),
      );
      await _load();

    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Enrollment failed: ${e.toString().split('\n').first}');
      }
    } finally {
      if (mounted) setState(() { _processing = false; _processStep = null; });
    }
  }

  // ── Delete Profile ────────────────────────────────────────────────────────

  Future<void> _deleteProfile() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusLg),
        title: Text('Delete Face Profile', style: AppTheme.heading),
        content: Text(
          'Your face embedding will be permanently deleted. '
          'You will stop appearing in future photo matches.',
          style: AppTheme.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() { _processing = true; _processStep = 'Deleting…'; });
    try {
      await ApiClient.deleteFaceProfile();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() { _processing = false; _processStep = null; });
    }
  }

  // ── Dialogs ───────────────────────────────────────────────────────────────

  Future<bool> _showConsentDialog() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusLg),
        title: Text('Biometric Consent', style: AppTheme.heading),
        content: Text(
          'FaceLinkAI will:\n\n'
          '• Analyze your photo angles to extract a mathematical face vector\n'
          '• Store only that numeric vector in the database\n'
          '• Immediately discard and delete source photos (never stored)\n'
          '• Use the vector to match photos of you in rooms you join\n\n'
          'You can delete your face profile at any time from Settings.',
          style: AppTheme.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel',
                style: AppTheme.body.copyWith(color: AppTheme.textMuted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I Consent'),
          ),
        ],
      ),
    );
    if (ok == true) setState(() => _consentGiven = true);
    return ok == true;
  }

  Future<String?> _showModeDialog() async {
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusLg),
        title: Text('Enroll Face Identity', style: AppTheme.heading),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose how you would like to enroll your face representation:',
              style: AppTheme.body,
            ),
            const SizedBox(height: 18),
            // Primary Face ID Camera option
            Container(
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: AppTheme.radiusMd,
                boxShadow: AppTheme.primaryGlow,
              ),
              child: ListTile(
                shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
                leading: const Icon(Icons.face_retouching_natural_rounded, color: Colors.white, size: 28),
                title: const Text('Face ID Camera (Recommended)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Guided 3-angle capture (Front, Left, Right) for highest matching accuracy.', style: TextStyle(color: Colors.white70, fontSize: 12)),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
            ),
            const SizedBox(height: 12),
            // Alternative Gallery option
            ListTile(
              tileColor: AppTheme.glassLight,
              shape: RoundedRectangleBorder(
                borderRadius: AppTheme.radiusMd,
                side: BorderSide(color: AppTheme.glassBorder),
              ),
              leading: const Icon(Icons.photo_library_outlined, color: AppTheme.primary),
              title: Text('Choose from Gallery', style: AppTheme.label),
              subtitle: Text('Select 1 to 3 existing photos.', style: AppTheme.bodySmall),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: Text('Cancel', style: AppTheme.body.copyWith(color: AppTheme.textMuted)),
          ),
        ],
      ),
    );
  }

  // ── Build UI ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDeep,
      body: AppTheme.gradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: _loadingStatus
                    ? const Center(
                        child: CircularProgressIndicator(color: AppTheme.primary))
                    : _error != null && _user == null
                        ? _buildNetworkError()
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              children: [
                                _buildAvatar(),
                                const SizedBox(height: 24),
                                _buildStatusCard(),
                                const SizedBox(height: 16),
                                _buildPrivacyCard(),
                                const SizedBox(height: 24),
                                if (_processing)
                                  _buildProcessing()
                                else
                                  _buildActions(),
                                if (_error != null) ...[
                                  const SizedBox(height: 14),
                                  _buildError(),
                                ],
                              ],
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 20, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_ios_rounded,
                color: AppTheme.textPrimary, size: 20),
          ),
          Text('Face Profile', style: AppTheme.heading),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    final name = _user?['display_name'] ?? _user?['email'] ?? '?';
    final initial = (name as String).isNotEmpty ? name[0].toUpperCase() : '?';
    return Column(
      children: [
        Container(
          width: 88, height: 88,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: _enrolled
                ? AppTheme.goldGradient
                : AppTheme.primaryGradient,
            boxShadow: _enrolled ? AppTheme.goldGlow : AppTheme.primaryGlow,
          ),
          child: Center(
            child: Text(
              initial,
              style: AppTheme.displayLg.copyWith(
                  color: Colors.white, fontSize: 36),
            ),
          ),
        ).animate().scale(duration: 600.ms, curve: Curves.elasticOut),
        const SizedBox(height: 12),
        Text(name, style: AppTheme.heading),
        if (_user?['email'] != null)
          Text(_user!['email'] as String, style: AppTheme.body),
      ],
    );
  }

  Widget _buildStatusCard() {
    final enrolled = _enrolled;
    final enrolledAt = _status?['enrolled_at'];
    String? dateStr;
    if (enrolledAt != null) {
      try {
        final dt = DateTime.parse(enrolledAt as String).toLocal();
        dateStr = '${dt.day}/${dt.month}/${dt.year}';
      } catch (_) {}
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.glassCard(
        borderColor: enrolled
            ? AppTheme.gold.withOpacity(0.3)
            : AppTheme.glassBorder,
      ),
      child: Row(
        children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: enrolled ? AppTheme.goldGradient : null,
              color: enrolled ? null : AppTheme.glassLight,
              border: enrolled
                  ? null
                  : Border.all(color: AppTheme.glassBorder),
            ),
            child: Icon(
              enrolled ? Icons.verified_rounded : Icons.person_off_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                enrolled ? 'Profile Enrolled (Face ID Active)' : 'Not Enrolled',
                style: AppTheme.label.copyWith(
                    color: enrolled ? AppTheme.gold : AppTheme.textSecondary),
              ),
              Text(
                enrolled
                    ? (dateStr != null ? 'Multi-angle representation active ($dateStr)' : 'Multi-angle active')
                    : 'Enroll to appear in room photos',
                style: AppTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(delay: 100.ms);
  }

  Widget _buildPrivacyCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primary.withOpacity(0.06),
        borderRadius: AppTheme.radiusMd,
        border: Border.all(color: AppTheme.primary.withOpacity(0.15)),
      ),
      child: Column(
        children: [
          _privacyRow(Icons.face_retouching_natural_rounded, 'Multi-angle representation for front, left, & right poses'),
          _privacyRow(Icons.security_rounded, 'Photos are analyzed in memory and immediately discarded'),
          _privacyRow(Icons.numbers_rounded, 'Only 512-number vectors are stored in database'),
          _privacyRow(Icons.delete_outline_rounded, 'Delete your profile anytime from Settings'),
        ],
      ),
    ).animate().fadeIn(delay: 200.ms);
  }

  Widget _privacyRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primary, size: 14),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: AppTheme.bodySmall)),
        ],
      ),
    );
  }

  Widget _buildProcessing() {
    return Column(
      children: [
        const SizedBox(
          width: 48, height: 48,
          child: CircularProgressIndicator(
              color: AppTheme.primary, strokeWidth: 2.5),
        ).animate(onPlay: (c) => c.repeat())
            .shimmer(duration: 1500.ms, color: AppTheme.primary.withOpacity(0.3)),
        const SizedBox(height: 12),
        Text(
          _processStep ?? 'Processing…',
          style: AppTheme.body,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: _startEnrollmentFlow,
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient,
              borderRadius: AppTheme.radiusMd,
              boxShadow: AppTheme.primaryGlow,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.face_retouching_natural_rounded,
                    color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Text(
                  _enrolled ? 'Update Face ID Profile' : 'Enroll Face ID Profile',
                  style: AppTheme.buttonText,
                ),
              ],
            ),
          ),
        ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.2),
        if (_enrolled) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _deleteProfile,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.error,
              side: BorderSide(color: AppTheme.error.withOpacity(0.4)),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Remove Face Profile'),
          ).animate().fadeIn(delay: 350.ms),
        ],
      ],
    );
  }

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.error.withOpacity(0.08),
        borderRadius: AppTheme.radiusSm,
        border: Border.all(color: AppTheme.error.withOpacity(0.3)),
      ),
      child: Text(
        _error!,
        style: AppTheme.body.copyWith(color: AppTheme.error, fontSize: 13),
        textAlign: TextAlign.center,
      ),
    ).animate().shake();
  }

  Widget _buildNetworkError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded, color: AppTheme.error, size: 48),
          const SizedBox(height: 16),
          Text(_error!, style: AppTheme.body, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ],
      ),
    );
  }
}
