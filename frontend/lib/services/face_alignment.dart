import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Pure-Dart 2D point for landmark math (no Flutter plugin dependency).
class LandmarkPoint {
  final double x;
  final double y;
  const LandmarkPoint(this.x, this.y);
}

/// 2D similarity transform parameters:
///   dstX = a * srcX - b * srcY + tx
///   dstY = b * srcX + a * srcY + ty
class Similarity2D {
  final double a;
  final double b;
  final double tx;
  final double ty;

  const Similarity2D({
    required this.a,
    required this.b,
    required this.tx,
    required this.ty,
  });

  LandmarkPoint apply(LandmarkPoint p) =>
      LandmarkPoint(a * p.x - b * p.y + tx, b * p.x + a * p.y + ty);

  /// Map destination coordinates back to source image coordinates.
  LandmarkPoint applyInverse(double dx, double dy) {
    final det = a * a + b * b;
    if (det < 1e-12) return const LandmarkPoint(0, 0);
    final ux = dx - tx;
    final uy = dy - ty;
    return LandmarkPoint((a * ux + b * uy) / det, (-b * ux + a * uy) / det);
  }
}

/// Exact InsightFace `arcface_dst` 5-point template for 112x112 recognition input.
/// Order (image/viewer coordinates):
///   0: viewer-left eye, 1: viewer-right eye, 2: nose tip,
///   3: viewer-left mouth corner, 4: viewer-right mouth corner.
const List<LandmarkPoint> arcfaceDst112 = [
  LandmarkPoint(38.2946, 51.6963),
  LandmarkPoint(73.5318, 51.5014),
  LandmarkPoint(56.0252, 71.7366),
  LandmarkPoint(41.5493, 92.3655),
  LandmarkPoint(70.7299, 92.2041),
];

/// Ensure eyes and mouth corners are ordered left-to-right in image X coordinates
/// so ML Kit anatomical labels (leftEye = subject's left) never mirror the warp.
List<LandmarkPoint> orderArcFaceLandmarks({
  required LandmarkPoint eyeA,
  required LandmarkPoint eyeB,
  required LandmarkPoint nose,
  required LandmarkPoint mouthA,
  required LandmarkPoint mouthB,
}) {
  final leftEye = eyeA.x <= eyeB.x ? eyeA : eyeB;
  final rightEye = eyeA.x <= eyeB.x ? eyeB : eyeA;
  final leftMouth = mouthA.x <= mouthB.x ? mouthA : mouthB;
  final rightMouth = mouthA.x <= mouthB.x ? mouthB : mouthA;
  return [leftEye, rightEye, nose, leftMouth, rightMouth];
}

/// Closed-form least-squares 2D similarity transform (equivalent to Umeyama with
/// positive determinant for 2D non-collinear landmarks).
Similarity2D computeSimilarityTransform(
  List<LandmarkPoint> src,
  List<LandmarkPoint> dst,
) {
  assert(src.length == dst.length && src.length >= 2);
  final n = src.length;

  double msx = 0, msy = 0, mdx = 0, mdy = 0;
  for (int i = 0; i < n; i++) {
    msx += src[i].x;
    msy += src[i].y;
    mdx += dst[i].x;
    mdy += dst[i].y;
  }
  msx /= n;
  msy /= n;
  mdx /= n;
  mdy /= n;

  double varSrc = 0;
  double numA = 0;
  double numB = 0;
  for (int i = 0; i < n; i++) {
    final sx = src[i].x - msx;
    final sy = src[i].y - msy;
    final dx = dst[i].x - mdx;
    final dy = dst[i].y - mdy;
    varSrc += sx * sx + sy * sy;
    numA += sx * dx + sy * dy;
    numB += sx * dy - sy * dx;
  }

  if (varSrc < 1e-12) {
    return Similarity2D(a: 1, b: 0, tx: mdx - msx, ty: mdy - msy);
  }
  final a = numA / varSrc;
  final b = numB / varSrc;
  final tx = mdx - (a * msx - b * msy);
  final ty = mdy - (b * msx + a * msy);
  return Similarity2D(a: a, b: b, tx: tx, ty: ty);
}

/// Warp [srcImage] to an aligned 112x112 RGB image using bilinear interpolation
/// and zero-padding outside image bounds (matches OpenCV warpAffine default).
img.Image alignFaceTo112(img.Image srcImage, List<LandmarkPoint> fiveLandmarks) {
  final tf = computeSimilarityTransform(fiveLandmarks, arcfaceDst112);
  final out = img.Image(width: 112, height: 112);
  final w = srcImage.width;
  final h = srcImage.height;

  for (int dy = 0; dy < 112; dy++) {
    for (int dx = 0; dx < 112; dx++) {
      final sp = tf.applyInverse(dx.toDouble(), dy.toDouble());
      final sx = sp.x;
      final sy = sp.y;

      if (sx < 0 || sy < 0 || sx > w - 1 || sy > h - 1) {
        out.setPixelRgb(dx, dy, 0, 0, 0);
        continue;
      }

      final x0 = sx.floor();
      final y0 = sy.floor();
      final x1 = (x0 + 1).clamp(0, w - 1);
      final y1 = (y0 + 1).clamp(0, h - 1);
      final fx = sx - x0;
      final fy = sy - y0;

      final p00 = srcImage.getPixel(x0, y0);
      final p10 = srcImage.getPixel(x1, y0);
      final p01 = srcImage.getPixel(x0, y1);
      final p11 = srcImage.getPixel(x1, y1);

      final w00 = (1 - fx) * (1 - fy);
      final w10 = fx * (1 - fy);
      final w01 = (1 - fx) * fy;
      final w11 = fx * fy;

      final r = (p00.r * w00 + p10.r * w10 + p01.r * w01 + p11.r * w11).round().clamp(0, 255);
      final g = (p00.g * w00 + p10.g * w10 + p01.g * w01 + p11.g * w11).round().clamp(0, 255);
      final b = (p00.b * w00 + p10.b * w10 + p01.b * w01 + p11.b * w11).round().clamp(0, 255);

      out.setPixelRgb(dx, dy, r, g, b);
    }
  }
  return out;
}

/// Convert 112x112 RGB image to NCHW Float32List in [-1, 1], matching
/// InsightFace `cv2.dnn.blobFromImages(..., 1/127.5, (112,112), 127.5, swapRB=True)`.
Float32List toArcFaceNchwFloat32(img.Image aligned112) {
  const int size = 112 * 112;
  final data = Float32List(3 * size);
  for (int y = 0; y < 112; y++) {
    for (int x = 0; x < 112; x++) {
      final p = aligned112.getPixel(x, y);
      final idx = y * 112 + x;
      data[idx] = (p.r - 127.5) / 127.5;
      data[size + idx] = (p.g - 127.5) / 127.5;
      data[2 * size + idx] = (p.b - 127.5) / 127.5;
    }
  }
  return data;
}
