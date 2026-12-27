import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

import 'face_alignment.dart';

/// Result of detecting and embedding a single face in a photo.
class FaceResult {
  final List<double> embedding; // 512-dim ArcFace vector (L2-normalized)
  final int bboxX;
  final int bboxY;
  final int bboxW;
  final int bboxH;

  const FaceResult({
    required this.embedding,
    required this.bboxX,
    required this.bboxY,
    required this.bboxW,
    required this.bboxH,
  });

  Map<String, dynamic> toJson() => {
        'embedding': embedding,
        'bbox_x': bboxX,
        'bbox_y': bboxY,
        'bbox_w': bboxW,
        'bbox_h': bboxH,
      };
}

/// On-device face detection + ArcFace embedding pipeline.
///
/// Detection: Google ML Kit (fast mode, offline-first).
/// Recognition: ArcFace MobileFaceNet ONNX (w600k_mbf.onnx, 512-dim).
///
/// SAFETY CONTRACT: every public method MUST NOT throw — returns [] on any error.
class FaceInferenceService {
  static FaceInferenceService? _instance;
  static FaceInferenceService get instance =>
      _instance ??= FaceInferenceService._();

  FaceInferenceService._();

  bool _initialized = false;
  OrtSession? _session;
  // Tracks if ONNX has permanently failed so we stop retrying
  bool _onnxFailed = false;

  /// Pre-warm the ONNX session. Safe to call multiple times.
  Future<void> initialize() async {
    if (_initialized && _session != null) return;
    if (_onnxFailed) return;

    try {
      debugPrint('[FaceInferenceService] Starting ONNX session init…');
      final ort = OnnxRuntime();
      _session = await ort.createSessionFromAsset(
        'assets/models/w600k_mbf.onnx',
        options: OrtSessionOptions(
          intraOpNumThreads: 1,
          interOpNumThreads: 1,
        ),
      );
      _initialized = true;
      debugPrint('[FaceInferenceService] ONNX session ready. '
          'inputs=${_session!.inputNames} outputs=${_session!.outputNames}');
    } catch (e, st) {
      debugPrint('[FaceInferenceService] ONNX init FAILED: $e');
      debugPrint('[FaceInferenceService] Stack: $st');
      _initialized = false;
      _session = null;
      _onnxFailed = true; // stop retrying forever
    }
  }

  /// Validate a file path before attempting any processing.
  /// Returns an error string if invalid, or null if it looks OK.
  static Future<String?> validateImageFile(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return 'Image file not found at $filePath';
      }
      final size = await file.length();
      if (size == 0) {
        return 'Image file is empty (0 bytes)';
      }
      if (size > 30 * 1024 * 1024) {
        return 'Image file is too large (${(size / 1024 / 1024).toStringAsFixed(1)} MB). '
            'Please choose a smaller image.';
      }
      final ext = filePath.toLowerCase().split('.').last;
      if (!['jpg', 'jpeg', 'png', 'webp', 'bmp', 'heic', 'heif'].contains(ext)) {
        debugPrint('[FaceInferenceService] Unusual extension: $ext — continuing anyway');
      }
      return null; // valid
    } catch (e) {
      return 'File validation failed: $e';
    }
  }

  /// Detect all faces from a file path and return a 512-dim ArcFace embedding for each.
  ///
  /// NEVER throws — returns empty list on any error, including native ML Kit crashes.
  Future<List<FaceResult>> detectAndEmbedFromPath(String filePath) async {
    debugPrint('[FaceInferenceService] detectAndEmbedFromPath: $filePath');

    try {
      // ── Guard: validate the file first ─────────────────────────────────────
      final validationError = await validateImageFile(filePath);
      if (validationError != null) {
        debugPrint('[FaceInferenceService] Validation failed: $validationError');
        throw Exception(validationError);
      }

      // ── Init ONNX if not already done ──────────────────────────────────────
      await initialize();

      // ── 1. ML Kit face detection (must run on main thread) ─────────────────
      debugPrint('[FaceInferenceService] Starting ML Kit face detection…');
      final inputImage = InputImage.fromFilePath(filePath);
      final detector = FaceDetector(
        options: FaceDetectorOptions(
          enableLandmarks: true,
          enableClassification: false,
          enableTracking: false,
          minFaceSize: 0.08,
          performanceMode: FaceDetectorMode.accurate,
        ),
      );

      List<Face> faces;
      try {
        faces = await detector.processImage(inputImage);
        debugPrint('[FaceInferenceService] ML Kit found ${faces.length} face(s)');
      } catch (mlkitErr, mlkitSt) {
        debugPrint('[FaceInferenceService] ML Kit detection error: $mlkitErr');
        debugPrint('[FaceInferenceService] Stack: $mlkitSt');
        faces = [];
      } finally {
        try { await detector.close(); } catch (_) {}
      }

      if (faces.isEmpty) {
        debugPrint('[FaceInferenceService] No faces found — returning empty.');
        return [];
      }

      // Collect bounding boxes + 5-point landmarks for ArcFace similarity alignment
      final bboxes = <List<int>>[];
      final landmarksList = <List<List<double>>?>[];
      for (final f in faces) {
        bboxes.add([
          f.boundingBox.left.toInt(),
          f.boundingBox.top.toInt(),
          f.boundingBox.width.toInt(),
          f.boundingBox.height.toInt(),
        ]);

        final lEye = f.landmarks[FaceLandmarkType.leftEye]?.position;
        final rEye = f.landmarks[FaceLandmarkType.rightEye]?.position;
        final nose = f.landmarks[FaceLandmarkType.noseBase]?.position;
        final lMouth = f.landmarks[FaceLandmarkType.leftMouth]?.position;
        final rMouth = f.landmarks[FaceLandmarkType.rightMouth]?.position;
        if (lEye != null && rEye != null && nose != null && lMouth != null && rMouth != null) {
          final ordered = orderArcFaceLandmarks(
            eyeA: LandmarkPoint(lEye.x.toDouble(), lEye.y.toDouble()),
            eyeB: LandmarkPoint(rEye.x.toDouble(), rEye.y.toDouble()),
            nose: LandmarkPoint(nose.x.toDouble(), nose.y.toDouble()),
            mouthA: LandmarkPoint(lMouth.x.toDouble(), lMouth.y.toDouble()),
            mouthB: LandmarkPoint(rMouth.x.toDouble(), rMouth.y.toDouble()),
          );
          landmarksList.add(ordered.map((p) => [p.x, p.y]).toList());
        } else {
          landmarksList.add(null);
        }
      }

      // ── 2. Image decode + 5-point ArcFace alignment on compute isolate ────
      debugPrint('[FaceInferenceService] Reading file bytes…');
      final fileBytes = await File(filePath).readAsBytes();
      debugPrint('[FaceInferenceService] File bytes: ${fileBytes.length}. Launching align isolate…');

      List<Float32List>? faceCrops;
      try {
        faceCrops = await compute(
          _cropAndNormalizeIsolate,
          _CropsParams(
            fileBytes: fileBytes,
            bboxes: bboxes,
            landmarksList: landmarksList,
          ),
        );
      } catch (cropErr) {
        debugPrint('[FaceInferenceService] Crop isolate error: $cropErr');
        faceCrops = null;
      }

      if (faceCrops == null || faceCrops.isEmpty) {
        debugPrint('[FaceInferenceService] Crop failed — returning empty.');
        return [];
      }
      debugPrint('[FaceInferenceService] Crop complete. ${faceCrops.length} crop(s) ready.');

      // ── 3. ONNX inference ───────────────────────────────────────────────────
      if (_session == null || _onnxFailed) {
        debugPrint('[FaceInferenceService] ONNX unavailable — returning empty.');
        return [];
      }

      final results = <FaceResult>[];

      for (int i = 0; i < faceCrops.length; i++) {
        final cropData = faceCrops[i];
        final bbox = bboxes[i];

        OrtValue? inputTensor;
        Map<String, OrtValue>? outputs;
        try {
          debugPrint('[FaceInferenceService] Running ONNX inference for face $i…');
          inputTensor = await OrtValue.fromList(cropData, [1, 3, 112, 112]);

          final inputName = (_session!.inputNames.isNotEmpty)
              ? _session!.inputNames.first
              : 'input.1';

          outputs = await _session!.run({inputName: inputTensor});

          if (outputs.isNotEmpty) {
            final outputVal = outputs.values.first;
            // asFlattenedList() returns a true 1-D list — never crashes on cast
            final rawFlat = await outputVal.asFlattenedList();

            final embRaw = rawFlat
                .map<double>((e) => (e as num).toDouble())
                .toList(growable: false);

            final vec = embRaw.length >= 512
                ? embRaw.sublist(embRaw.length - 512)
                : List<double>.filled(512, 0.0);

            // L2-normalize
            final norm = vec.fold<double>(0.0, (s, v) => s + v * v);
            final normSqrt = norm < 1e-10 ? 1.0 : math.sqrt(norm);
            final embedding = vec.map((v) => v / normSqrt).toList(growable: false);

            results.add(FaceResult(
              embedding: embedding,
              bboxX: bbox[0],
              bboxY: bbox[1],
              bboxW: bbox[2],
              bboxH: bbox[3],
            ));
            debugPrint('[FaceInferenceService] Face $i embedded successfully.');
          }
        } catch (onnxErr, onnxSt) {
          debugPrint('[FaceInferenceService] ONNX inference error (face $i): $onnxErr');
          debugPrint('[FaceInferenceService] Stack: $onnxSt');
        } finally {
          try { await inputTensor?.dispose(); } catch (_) {}
          if (outputs != null) {
            for (final v in outputs.values) {
              try { await v.dispose(); } catch (_) {}
            }
          }
        }
      }

      debugPrint('[FaceInferenceService] Done. ${results.length} embedding(s) produced.');
      return results;

    } catch (e, st) {
      // Top-level catch — should never reach here but guarantees no crash
      debugPrint('[FaceInferenceService] UNEXPECTED top-level error: $e');
      debugPrint('[FaceInferenceService] Stack: $st');
      return [];
    }
  }

  /// Detect faces from raw in-memory bytes via a temporary file.
  Future<List<FaceResult>> detectAndEmbed(Uint8List imageBytes) async {
    Directory? tempDir;
    try {
      tempDir = await Directory.systemTemp.createTemp('facelink_');
      final tempFile = File(
          '${tempDir.path}/face_${DateTime.now().microsecondsSinceEpoch}.jpg');
      await tempFile.writeAsBytes(imageBytes, flush: true);
      return await detectAndEmbedFromPath(tempFile.path);
    } catch (e) {
      debugPrint('[FaceInferenceService] detectAndEmbed error: $e');
      return [];
    } finally {
      try { await tempDir?.delete(recursive: true); } catch (_) {}
    }
  }

  void dispose() {
    try { _session?.close(); } catch (_) {}
    _session = null;
    _initialized = false;
    _onnxFailed = false;
    _instance = null;
  }
}

// ─── Compute-isolate helpers ────────────────────────────────────────────────

class _CropsParams {
  final Uint8List fileBytes;
  final List<List<int>> bboxes;
  final List<List<List<double>>?> landmarksList;
  _CropsParams({
    required this.fileBytes,
    required this.bboxes,
    required this.landmarksList,
  });
}

/// Runs in a separate Dart isolate (no Flutter plugin access).
/// Decodes image, bakes EXIF orientation, aligns each face via 5 landmarks to
/// the ArcFace 112×112 template (falling back to bbox crop if unavailable),
/// and normalizes to [-1,1] NCHW RGB.
List<Float32List> _cropAndNormalizeIsolate(_CropsParams params) {
  try {
    var srcImage = img.decodeImage(params.fileBytes);
    if (srcImage == null) {
      debugPrint('[CropIsolate] decodeImage returned null');
      return [];
    }

    srcImage = img.bakeOrientation(srcImage);

    final result = <Float32List>[];

    for (int i = 0; i < params.bboxes.length; i++) {
      final bbox = params.bboxes[i];
      final lmk = i < params.landmarksList.length ? params.landmarksList[i] : null;
      try {
        img.Image aligned;
        if (lmk != null && lmk.length == 5) {
          final pts = lmk.map((p) => LandmarkPoint(p[0], p[1])).toList();
          aligned = alignFaceTo112(srcImage, pts);
        } else {
          final x = bbox[0].clamp(0, srcImage.width - 1);
          final y = bbox[1].clamp(0, srcImage.height - 1);
          final w = bbox[2].clamp(1, srcImage.width - x);
          final h = bbox[3].clamp(1, srcImage.height - y);
          final cropped = img.copyCrop(srcImage, x: x, y: y, width: w, height: h);
          aligned = img.copyResize(cropped,
              width: 112, height: 112, interpolation: img.Interpolation.linear);
        }

        result.add(toArcFaceNchwFloat32(aligned));
      } catch (e) {
        debugPrint('[CropIsolate] Error processing bbox $bbox: $e');
      }
    }

    return result;
  } catch (e, st) {
    debugPrint('[CropIsolate] Fatal error: $e\n$st');
    return [];
  }
}
