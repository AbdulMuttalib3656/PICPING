import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

import '../services/api_client.dart';
import '../theme/app_theme.dart';

// ── Enrollment stages ─────────────────────────────────────────────────────────

enum _Stage { front, slightLeft, left, slightRight, right, done }

class _StageInfo {
  final String title;
  final String instruction;
  final String completedBadge;
  final IconData icon;

  const _StageInfo({
    required this.title,
    required this.instruction,
    required this.completedBadge,
    required this.icon,
  });
}

const _stageDetails = <_Stage, _StageInfo>{
  _Stage.front: _StageInfo(
    title: 'Frontal Pose',
    instruction: 'Look straight at the camera',
    completedBadge: 'Front complete',
    icon: Icons.face_rounded,
  ),
  _Stage.slightLeft: _StageInfo(
    title: 'Slight Left',
    instruction: 'Turn your head slightly to the left',
    completedBadge: 'Slight left complete',
    icon: Icons.turn_left_rounded,
  ),
  _Stage.left: _StageInfo(
    title: 'Left Profile',
    instruction: 'Turn your head further to the left',
    completedBadge: 'Left side complete',
    icon: Icons.arrow_back_rounded,
  ),
  _Stage.slightRight: _StageInfo(
    title: 'Slight Right',
    instruction: 'Turn your head slightly to the right',
    completedBadge: 'Slight right complete',
    icon: Icons.turn_right_rounded,
  ),
  _Stage.right: _StageInfo(
    title: 'Right Profile',
    instruction: 'Turn your head further to the right',
    completedBadge: 'Right side complete',
    icon: Icons.arrow_forward_rounded,
  ),
};

const _orderedStages = [
  _Stage.front,
  _Stage.slightLeft,
  _Stage.left,
  _Stage.slightRight,
  _Stage.right,
];

const _framesPerStage = 3; // 3 accepted frames per stage -> 15 total
const _totalTarget = 15;
const _minFaceDimension = 80.0; // minimum face bbox dimension

// ── Screen ───────────────────────────────────────────────────────────────────

class GuidedEnrollmentScreen extends StatefulWidget {
  const GuidedEnrollmentScreen({super.key});

  @override
  State<GuidedEnrollmentScreen> createState() => _GuidedEnrollmentScreenState();
}

class _GuidedEnrollmentScreenState extends State<GuidedEnrollmentScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  CameraController? _cam;
  FaceDetector? _detector;

  _Stage _stage = _Stage.front;
  final Map<_Stage, int> _counts = {for (final s in _orderedStages) s: 0};
  final List<Uint8List> _frames = [];

  bool _streaming = false;
  bool _processing = false;
  bool _accepting = false;
  bool _flashGreen = false;
  String? _challengeToken;

  // Separate evaluation timing from capture timing
  int _lastEvalMs = 0;
  int _lastAcceptedMs = 0;
  int _poseHoldStartMs = 0;

  // Sign detection for left/right turns (auto-calibrates for camera mirroring)
  int _leftSign = 0; // 0 = uncalibrated, -1 or 1

  String _hint = 'Starting camera…';
  String? _error;

  static final _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopStream();
    _cam?.dispose();
    _detector?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (_cam == null || !_cam!.value.isInitialized) return;
    if (s == AppLifecycleState.inactive) {
      _stopStream();
      _cam?.dispose();
    } else if (s == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  // ── Camera Initialization ──────────────────────────────────────────────────

  Future<void> _initCamera() async {
    if (mounted) {
      setState(() {
        _hint = 'Starting camera…';
        _error = null;
      });
    }

    try {
      final cams = await availableCameras();
      final front = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cams.first,
      );

      final ctrl = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );

      await ctrl.initialize();
      if (!mounted) {
        ctrl.dispose();
        return;
      }

      _cam = ctrl;
      _detector = FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.accurate,
          enableTracking: false,
          enableLandmarks: false,
          enableClassification: false,
          enableContours: false,
          minFaceSize: 0.15,
        ),
      );

      if (mounted) {
        setState(() => _hint = 'Requesting live challenge…');
      }
      final ch = await ApiClient.createEnrollmentChallenge();
      _challengeToken = ch['challenge_token'] as String?;

      if (mounted) {
        setState(() => _hint = _stageDetails[_stage]!.instruction);
      }
      _startStream();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Camera unavailable: $e');
      }
    }
  }

  void _startStream() {
    if (_cam == null || !_cam!.value.isInitialized || _streaming) return;
    _streaming = true;
    _cam!.startImageStream(_onFrame);
  }

  void _stopStream() {
    if (!_streaming) return;
    _streaming = false;
    try {
      _cam?.stopImageStream();
    } catch (_) {}
  }

  // ── ML Kit InputImage Builder ──────────────────────────────────────────────

  InputImageRotation? _calcRotation() {
    if (_cam == null) return null;
    final sensorOrientation = _cam!.description.sensorOrientation;
    if (Platform.isIOS) {
      return InputImageRotationValue.fromRawValue(sensorOrientation);
    }
    var rotationCompensation =
        _orientations[_cam!.value.deviceOrientation] ?? 0;
    if (_cam!.description.lensDirection == CameraLensDirection.front) {
      rotationCompensation = (sensorOrientation + rotationCompensation) % 360;
    } else {
      rotationCompensation =
          (sensorOrientation - rotationCompensation + 360) % 360;
    }
    return InputImageRotationValue.fromRawValue(rotationCompensation);
  }

  InputImage? _buildInputImage(CameraImage image) {
    if (_cam == null) return null;
    try {
      final rotation = _calcRotation();
      if (rotation == null) return null;

      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (format == null) return null;

      final plane = image.planes.first;
      Uint8List bytes;
      if (image.planes.length == 1) {
        bytes = plane.bytes;
      } else {
        final allBytes = WriteBuffer();
        for (final p in image.planes) {
          allBytes.putUint8List(p.bytes);
        }
        bytes = allBytes.done().buffer.asUint8List();
      }

      return InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: format,
          bytesPerRow: plane.bytesPerRow,
        ),
      );
    } catch (e) {
      debugPrint('[GuidedEnroll] InputImage error: $e');
      return null;
    }
  }

  // ── Frame Evaluation Callback ──────────────────────────────────────────────

  void _onFrame(CameraImage image) {
    if (!_streaming || _accepting || _processing || _stage == _Stage.done) return;
    final now = DateTime.now().millisecondsSinceEpoch;

    // Throttle ML Kit evaluation to ~5 times per second
    if (now - _lastEvalMs < 180) return;
    _lastEvalMs = now;

    _evaluateFrame(image, now);
  }

  Future<void> _evaluateFrame(CameraImage image, int now) async {
    _accepting = true;
    try {
      final inputImage = _buildInputImage(image);
      if (inputImage == null) return;

      final faces = await _detector!.processImage(inputImage);
      if (!mounted || _stage == _Stage.done) return;

      if (faces.isEmpty) {
        _poseHoldStartMs = 0;
        _setHint('Face not detected. Look at the camera.');
        return;
      }

      if (faces.length > 1) {
        _poseHoldStartMs = 0;
        _setHint('Only one person in frame please.');
        return;
      }

      final face = faces.first;

      // Face size constraint
      if (face.boundingBox.width < _minFaceDimension ||
          face.boundingBox.height < _minFaceDimension) {
        _poseHoldStartMs = 0;
        _setHint('Move a little closer');
        return;
      }

      // Pose yaw verification
      final yaw = face.headEulerAngleY;
      if (yaw == null) {
        _poseHoldStartMs = 0;
        _setHint(_stageDetails[_stage]!.instruction);
        return;
      }

      final bool matchesPose = _checkPoseCondition(_stage, yaw);

      if (!matchesPose) {
        _poseHoldStartMs = 0;
        _setHint(_stageDetails[_stage]!.instruction);
        return;
      }

      // Pose condition is met! Check hold stability (stable for >= 200ms)
      if (_poseHoldStartMs == 0) {
        _poseHoldStartMs = now;
        _setHint('Hold still…');
        return;
      }

      final isHeldSteady = (now - _poseHoldStartMs) >= 200;
      if (!isHeldSteady) return;

      // Throttle between accepted captures (>= 400ms)
      final canCapture = (now - _lastAcceptedMs) >= 400;
      if (!canCapture) return;

      // ── ACCEPT FRAME ────────────────────────────────────────────────────────
      final params = _ConvertParams.from(
        image,
        _cam!.description.sensorOrientation,
        _cam!.description.lensDirection == CameraLensDirection.front,
      );

      final jpeg = await compute(_convertFrameToJpeg, params);
      if (jpeg == null || jpeg.isEmpty) {
        debugPrint('[GuidedEnroll] Conversion failed; skipping frame.');
        return;
      }

      if (!mounted || _stage == _Stage.done) return;

      _frames.add(jpeg);
      _lastAcceptedMs = DateTime.now().millisecondsSinceEpoch;
      _poseHoldStartMs = 0; // reset hold timer for next frame

      // Haptic & visual feedback
      HapticFeedback.lightImpact();
      _triggerFlash();

      final currentStageCount = (_counts[_stage] ?? 0) + 1;
      _counts[_stage] = currentStageCount;

      if (currentStageCount >= _framesPerStage) {
        // Advance to next angle stage
        final nextIdx = _orderedStages.indexOf(_stage) + 1;
        final next = nextIdx < _orderedStages.length
            ? _orderedStages[nextIdx]
            : _Stage.done;

        setState(() {
          _stage = next;
          _hint = next == _Stage.done
              ? 'All angles captured! Registering…'
              : _stageDetails[next]!.instruction;
        });

        if (next == _Stage.done) {
          _stopStream();
          await _upload();
        }
      } else {
        if (mounted) {
          setState(() {
            _hint = 'Great! Hold still for next frame…';
          });
        }
      }
    } catch (e) {
      debugPrint('[GuidedEnroll] evaluateFrame error: $e');
    } finally {
      _accepting = false;
    }
  }

  bool _checkPoseCondition(_Stage stage, double yaw) {
    switch (stage) {
      case _Stage.front:
        return yaw.abs() <= 12.0;

      case _Stage.slightLeft:
        if (yaw.abs() >= 12.0 && yaw.abs() <= 32.0) {
          if (_leftSign == 0) _leftSign = yaw < 0 ? -1 : 1;
          return true;
        }
        return false;

      case _Stage.left:
        if (_leftSign != 0) {
          return (_leftSign * yaw >= 22.0);
        }
        return yaw.abs() >= 22.0 && yaw.abs() <= 55.0;

      case _Stage.slightRight:
        if (_leftSign != 0) {
          final rightYaw = -_leftSign * yaw;
          return rightYaw >= 12.0 && rightYaw <= 34.0;
        }
        return yaw.abs() >= 12.0 && yaw.abs() <= 32.0;

      case _Stage.right:
        if (_leftSign != 0) {
          final rightYaw = -_leftSign * yaw;
          return rightYaw >= 22.0;
        }
        return yaw.abs() >= 22.0 && yaw.abs() <= 55.0;

      case _Stage.done:
        return false;
    }
  }

  void _triggerFlash() {
    if (!mounted) return;
    setState(() => _flashGreen = true);
    Future.delayed(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _flashGreen = false);
    });
  }

  void _setHint(String h) {
    if (mounted && _hint != h) {
      setState(() => _hint = h);
    }
  }

  // ── Upload ───────────────────────────────────────────────────────────────────

  Future<void> _upload() async {
    if (!mounted) return;
    setState(() {
      _processing = true;
      _error = null;
    });

    try {
      final token = _challengeToken;
      if (token == null || token.isEmpty) {
        final ch = await ApiClient.createEnrollmentChallenge();
        _challengeToken = ch['challenge_token'] as String?;
      }
      await ApiClient.uploadEnrollmentFrames(
        _frames,
        challengeToken: _challengeToken!,
        consentAccepted: true,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      _resetAfterError(e.message);
    } catch (e) {
      _resetAfterError('Upload failed: ${e.toString().split('\n').first}');
    }
  }

  Future<void> _resetAfterError(String message) async {
    try {
      final ch = await ApiClient.createEnrollmentChallenge();
      _challengeToken = ch['challenge_token'] as String?;
    } catch (_) {
      _challengeToken = null;
    }
    if (!mounted) return;
    setState(() {
      _processing = false;
      _error = message;
      _stage = _Stage.front;
      for (final k in _counts.keys) {
        _counts[k] = 0;
      }
      _frames.clear();
      _leftSign = 0;
      _hint = _stageDetails[_Stage.front]!.instruction;
    });
    _startStream();
  }

  int get _totalCaptured => _counts.values.fold(0, (a, b) => a + b);

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_error != null && _cam == null) return _buildError();
    if (_cam == null || !_cam!.value.isInitialized) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.primary),
        ),
      );
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final totalCount = _totalCaptured;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Live Camera Preview
          Center(
            child: CameraPreview(_cam!),
          ),

          // Face-ID Oval Guide Overlay with 15-segment progress ring
          CustomPaint(
            painter: _FaceIdOvalPainter(
              totalAccepted: totalCount,
              totalTarget: _totalTarget,
              activeStage: _stage,
              counts: _counts,
              flashGreen: _flashGreen,
            ),
          ),

          // Top App Bar
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close,
                          color: Colors.white, size: 28),
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        'Face ID Enrollment',
                        style: AppTheme.body.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48), // spacer
                  ],
                ),
              ),
            ),
          ),

          // Bottom Control Panel & Guidance
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildBottomGuidance(screenWidth),
          ),

          // Uploading Overlay
          if (_processing) _buildProcessing(),
        ],
      ),
    );
  }

  Widget _buildBottomGuidance(double screenWidth) {
    final stageInfo = _stageDetails[_stage] ?? _stageDetails[_Stage.front]!;
    final stageCount = _counts[_stage] ?? 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withOpacity(0.88),
            Colors.black,
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 5 Stage progress indicators
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: _orderedStages.asMap().entries.map((entry) {
              final idx = entry.key;
              final s = entry.value;
              final count = _counts[s] ?? 0;
              final isDone = count >= _framesPerStage;
              final isCurrent = s == _stage && !_processing;

              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDone
                      ? AppTheme.success.withOpacity(0.2)
                      : isCurrent
                          ? AppTheme.primary.withOpacity(0.25)
                          : Colors.white10,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDone
                        ? AppTheme.success
                        : isCurrent
                            ? AppTheme.primary
                            : Colors.white24,
                    width: isCurrent ? 1.8 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isDone
                          ? Icons.check_circle_rounded
                          : _stageDetails[s]!.icon,
                      size: 14,
                      color: isDone
                          ? AppTheme.success
                          : isCurrent
                              ? AppTheme.primary
                              : Colors.white54,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${idx + 1}',
                      style: TextStyle(
                        color: isDone
                            ? AppTheme.success
                            : isCurrent
                                ? Colors.white
                                : Colors.white54,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 16),

          // Current stage title & count
          if (_stage != _Stage.done)
            Text(
              '${stageInfo.title} ($stageCount / $_framesPerStage)',
              style: const TextStyle(
                color: AppTheme.primary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),

          const SizedBox(height: 6),

          // Hint / Instruction
          Text(
            _hint,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(color: Colors.black, blurRadius: 6)],
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 8),

          // Overall progress
          Text(
            '$_totalCaptured of $_totalTarget reference frames captured',
            style: TextStyle(
              color: Colors.white.withOpacity(0.6),
              fontSize: 12,
            ),
          ),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.error.withOpacity(0.18),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.error.withOpacity(0.5)),
              ),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProcessing() => Container(
        color: Colors.black.withOpacity(0.85),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(
              color: AppTheme.primary,
              strokeWidth: 3,
            ),
            const SizedBox(height: 24),
            const Text(
              'Registering Face ID references…',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'InsightFace is analyzing 15 angle representations',
              style: TextStyle(
                color: Colors.white.withOpacity(0.55),
                fontSize: 13,
              ),
            ),
          ],
        ),
      );

  Widget _buildError() => Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.camera_alt_outlined,
                    color: AppTheme.error, size: 52),
                const SizedBox(height: 16),
                Text(
                  _error ?? 'Camera error',
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Back'),
                ),
              ],
            ),
          ),
        ),
      );
}

// ── Face-ID Oval Guide & 15-Segment Progress Ring ─────────────────────────────

class _FaceIdOvalPainter extends CustomPainter {
  final int totalAccepted;
  final int totalTarget;
  final _Stage activeStage;
  final Map<_Stage, int> counts;
  final bool flashGreen;

  const _FaceIdOvalPainter({
    required this.totalAccepted,
    required this.totalTarget,
    required this.activeStage,
    required this.counts,
    required this.flashGreen,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.40;
    final rx = size.width * 0.38;
    final ry = size.height * 0.26;
    final ovalRect =
        Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2);

    // 1. Darken outer cutout outside the oval
    final backdropPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(ovalRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      backdropPath,
      Paint()..color = Colors.black.withOpacity(0.52),
    );

    // 2. Oval border outline
    final borderColor = flashGreen
        ? AppTheme.success
        : (totalAccepted >= totalTarget)
            ? AppTheme.success
            : AppTheme.primary.withOpacity(0.7);

    canvas.drawOval(
      ovalRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = flashGreen ? 4.5 : 2.5,
    );

    // 3. Draw 15 Face-ID Tick Marks around the oval perimeter
    final tickRadiusX = rx + 14.0;
    final tickRadiusY = ry + 14.0;
    const totalTicks = 15;

    for (int i = 0; i < totalTicks; i++) {
      // Angle in radians: start from top (-pi/2)
      final angle = -3.141592653589793 / 2 + (2 * 3.141592653589793 * i / totalTicks);

      final isCompleted = i < totalAccepted;
      final isCurrent = i == totalAccepted && activeStage != _Stage.done;

      final pInner = Offset(
        cx + (tickRadiusX - 5.0) * mathCos(angle),
        cy + (tickRadiusY - 5.0) * mathSin(angle),
      );
      final pOuter = Offset(
        cx + (tickRadiusX + 5.0) * mathCos(angle),
        cy + (tickRadiusY + 5.0) * mathSin(angle),
      );

      final tickColor = isCompleted
          ? AppTheme.success
          : isCurrent
              ? AppTheme.primary
              : Colors.white24;

      canvas.drawLine(
        pInner,
        pOuter,
        Paint()
          ..color = tickColor
          ..strokeWidth = (isCompleted || isCurrent) ? 3.2 : 1.8
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  double mathCos(double radians) {
    return _fastCos(radians);
  }

  double mathSin(double radians) {
    return _fastSin(radians);
  }

  // Fast trigonometric approximations
  static double _fastSin(double x) {
    x = x % (2 * 3.141592653589793);
    if (x < -3.141592653589793) x += 2 * 3.141592653589793;
    if (x > 3.141592653589793) x -= 2 * 3.141592653589793;
    const b = 4 / 3.141592653589793;
    const c = -4 / (3.141592653589793 * 3.141592653589793);
    final y = b * x + c * x * (x < 0 ? -x : x);
    const p = 0.225;
    return p * (y * (y < 0 ? -y : y) - y) + y;
  }

  static double _fastCos(double x) => _fastSin(x + 3.141592653589793 / 2);

  @override
  bool shouldRepaint(_FaceIdOvalPainter old) {
    return old.totalAccepted != totalAccepted ||
        old.activeStage != activeStage ||
        old.flashGreen != flashGreen;
  }
}

// ── Compute Isolate: CameraImage -> Upright Portrait JPEG ─────────────────────

class _ConvertParams {
  final int width;
  final int height;
  final int sensorOrientation;
  final bool isFrontCamera;
  final ImageFormatGroup format;
  final List<Uint8List> planes;
  final List<int> rowStrides;
  final List<int> pixStrides;

  const _ConvertParams({
    required this.width,
    required this.height,
    required this.sensorOrientation,
    required this.isFrontCamera,
    required this.format,
    required this.planes,
    required this.rowStrides,
    required this.pixStrides,
  });

  factory _ConvertParams.from(
    CameraImage image,
    int sensorOrientation,
    bool isFrontCamera,
  ) =>
      _ConvertParams(
        width: image.width,
        height: image.height,
        sensorOrientation: sensorOrientation,
        isFrontCamera: isFrontCamera,
        format: image.format.group,
        planes: image.planes.map((p) => Uint8List.fromList(p.bytes)).toList(),
        rowStrides: image.planes.map((p) => p.bytesPerRow).toList(),
        pixStrides: image.planes.map((p) => p.bytesPerPixel ?? 1).toList(),
      );
}

Uint8List? _convertFrameToJpeg(_ConvertParams p) {
  try {
    final bool rotate = p.sensorOrientation == 90 || p.sensorOrientation == 270;
    final int outW = rotate ? p.height : p.width;
    final int outH = rotate ? p.width : p.height;
    final rgbImg = img.Image(width: outW, height: outH);

    final int width = p.width;
    final int height = p.height;
    final int rot = p.sensorOrientation;

    if (p.format == ImageFormatGroup.bgra8888) {
      final bytes = p.planes[0];
      final rowStride = p.rowStrides[0];
      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final i = y * rowStride + x * 4;
          if (i + 3 >= bytes.length) break;
          final b = bytes[i];
          final g = bytes[i + 1];
          final r = bytes[i + 2];

          int outX = x;
          int outY = y;
          if (rot == 90) {
            outX = (height - 1) - y;
            outY = x;
          } else if (rot == 270) {
            outX = y;
            outY = (width - 1) - x;
          }
          rgbImg.setPixelRgb(outX, outY, r, g, b);
        }
      }
    } else {
      // YUV420 / NV21
      final yBytes = p.planes[0];
      final uBytes = p.planes.length > 1 ? p.planes[1] : p.planes[0];
      final vBytes = p.planes.length > 2
          ? p.planes[2]
          : (p.planes.length > 1 ? p.planes[1] : p.planes[0]);
      final yRow = p.rowStrides[0];
      final uvRow = p.rowStrides.length > 1 ? p.rowStrides[1] : yRow;
      final uvPix = p.pixStrides.length > 1
          ? (p.pixStrides[1] == 0 ? 1 : p.pixStrides[1])
          : 2;

      final bool isSinglePlaneNv21 = p.planes.length == 1;

      for (int y = 0; y < height; y++) {
        final int yOffset = y * yRow;
        final int uvYOffset = (y >> 1) * uvRow;

        for (int x = 0; x < width; x++) {
          final int yi = yOffset + x;
          if (yi >= yBytes.length) break;
          final int yv = yBytes[yi] & 0xFF;

          int u = 128;
          int v = 128;

          if (isSinglePlaneNv21) {
            final int uvI = width * height + (y >> 1) * width + (x & ~1);
            if (uvI + 1 < yBytes.length) {
              v = yBytes[uvI] & 0xFF;
              u = yBytes[uvI + 1] & 0xFF;
            }
          } else {
            final int uvI = uvYOffset + (x >> 1) * uvPix;
            if (uvI < uBytes.length) u = uBytes[uvI] & 0xFF;
            if (uvI < vBytes.length) v = vBytes[uvI] & 0xFF;
          }

          // Fast integer BT.601 YUV -> RGB
          final int c = yv - 16;
          final int d = u - 128;
          final int e = v - 128;

          final int r = ((298 * c + 409 * e + 128) >> 8).clamp(0, 255);
          final int g =
              ((298 * c - 100 * d - 208 * e + 128) >> 8).clamp(0, 255);
          final int b = ((298 * c + 516 * d + 128) >> 8).clamp(0, 255);

          int outX = x;
          int outY = y;
          if (rot == 90) {
            outX = (height - 1) - y;
            outY = x;
          } else if (rot == 270) {
            outX = y;
            outY = (width - 1) - x;
          }

          rgbImg.setPixelRgb(outX, outY, r, g, b);
        }
      }
    }

    return Uint8List.fromList(img.encodeJpg(rgbImg, quality: 85));
  } catch (_) {
    return null;
  }
}
