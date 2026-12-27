import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:facelinkai/services/face_alignment.dart';

void main() {
  group('ArcFace 5-point alignment', () {
    test('orderArcFaceLandmarks sorts eyes and mouth left-to-right by X', () {
      final ordered = orderArcFaceLandmarks(
        eyeA: const LandmarkPoint(180, 100), // subject left eye = viewer right
        eyeB: const LandmarkPoint(120, 102), // subject right eye = viewer left
        nose: const LandmarkPoint(150, 140),
        mouthA: const LandmarkPoint(175, 180),
        mouthB: const LandmarkPoint(125, 182),
      );
      expect(ordered[0].x, equals(120));
      expect(ordered[1].x, equals(180));
      expect(ordered[2].x, equals(150));
      expect(ordered[3].x, equals(125));
      expect(ordered[4].x, equals(175));
    });

    test('computeSimilarityTransform accurately recovers known transform', () {
      // Apply scale=2, rotation=90deg, translate=(10, 20) to arcfaceDst112
      final src = arcfaceDst112
          .map((p) => LandmarkPoint(-2.0 * p.y + 10.0, 2.0 * p.x + 20.0))
          .toList();
      final tf = computeSimilarityTransform(src, arcfaceDst112);
      for (int i = 0; i < src.length; i++) {
        final mapped = tf.apply(src[i]);
        expect(mapped.x, closeTo(arcfaceDst112[i].x, 1e-4));
        expect(mapped.y, closeTo(arcfaceDst112[i].y, 1e-4));
      }
    });

    test('alignFaceTo112 outputs 112x112 and normalized tensor in [-1, 1]', () {
      final src = img.Image(width: 240, height: 240);
      img.fill(src, color: img.ColorRgb8(200, 150, 100));
      final landmarks = arcfaceDst112
          .map((p) => LandmarkPoint(p.x + 40, p.y + 40))
          .toList();

      final aligned = alignFaceTo112(src, landmarks);
      expect(aligned.width, equals(112));
      expect(aligned.height, equals(112));

      final tensor = toArcFaceNchwFloat32(aligned);
      expect(tensor.length, equals(3 * 112 * 112));
      for (final v in tensor) {
        expect(v, greaterThanOrEqualTo(-1.0));
        expect(v, lessThanOrEqualTo(1.0));
      }
      // Center pixel should map back inside the filled image
      final centerIdx = 56 * 112 + 56;
      expect(tensor[centerIdx], closeTo((200 - 127.5) / 127.5, 0.02));
    });
  });
}
