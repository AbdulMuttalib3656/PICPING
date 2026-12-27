import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:facelinkai/services/crypto_service.dart';
import 'package:facelinkai/services/room_key_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RoomKeyService URI tests', () {
    final service = RoomKeyService.instance;
    final testKey = Uint8List.fromList(List.generate(32, (i) => i));

    test('build and parse join URI with fragment', () {
      final uri = service.buildJoinUri('123456', testKey);
      expect(uri, startsWith('picping://join#'));
      expect(uri, contains('code=123456'));
      expect(uri, contains('key='));

      final parsed = service.parseJoinUri(uri);
      expect(parsed, isNotNull);
      expect(parsed!.roomCode, equals('123456'));
      expect(parsed.key.length, equals(32));
      expect(parsed.key, equals(testKey));
    });

    test('legacy facelinkai join URI remains compatible', () {
      const legacyPrefix = 'facelinkai://join#code=654321&key=';
      final uri = '$legacyPrefix${base64Url.encode(testKey)}';
      expect(service.isJoinUri(uri), isTrue);
      final parsed = service.parseJoinUri(uri);
      expect(parsed, isNotNull);
      expect(parsed!.roomCode, equals('654321'));
    });

    test('isJoinUri detection', () {
      final uri = service.buildJoinUri('654321', testKey);
      expect(service.isJoinUri(uri), isTrue);
      expect(service.isJoinUri('123456'), isFalse);
      expect(service.isJoinUri('https://example.com'), isFalse);
    });

    test('invalid URI parsing returns null', () {
      expect(service.parseJoinUri('facelinkai://join#code=123&key=short'), isNull);
      expect(service.parseJoinUri('random text'), isNull);
    });
  });

  group('CryptoService encryption & decryption tests', () {
    final crypto = CryptoService.instance;
    final testKey = CryptoService.generateRoomKey();

    test('encrypt and decrypt roundtrip preserves exact bytes', () async {
      final originalData = utf8.encode('Hello FaceLinkAI Privacy-First Architecture!');
      final encryptedBlob = await crypto.encryptPhoto(Uint8List.fromList(originalData), testKey);

      expect(encryptedBlob.length, greaterThan(originalData.length));
      expect(encryptedBlob, isNot(equals(originalData)));

      final decryptedBytes = await crypto.decryptPhoto(encryptedBlob, testKey);
      expect(decryptedBytes, equals(originalData));
    });

    test('different nonces produce different ciphertexts for same plain bytes', () async {
      final plain = Uint8List.fromList(utf8.encode('Same image data'));
      final enc1 = await crypto.encryptPhoto(plain, testKey);
      final enc2 = await crypto.encryptPhoto(plain, testKey);

      expect(enc1, isNot(equals(enc2))); // random nonces guarantee different ciphertext
      expect(await crypto.decryptPhoto(enc1, testKey), equals(plain));
      expect(await crypto.decryptPhoto(enc2, testKey), equals(plain));
    });

    test('generateRoomKey produces unique random 32-byte keys', () {
      final k1 = CryptoService.generateRoomKey();
      final k2 = CryptoService.generateRoomKey();
      expect(k1.length, equals(32));
      expect(k2.length, equals(32));
      expect(k1, isNot(equals(k2)));
    });

    test('decrypting with the wrong room key throws', () async {
      final plain = Uint8List.fromList(utf8.encode('Secret photo bytes'));
      final enc = await crypto.encryptPhoto(plain, CryptoService.generateRoomKey());
      final wrongKey = CryptoService.generateRoomKey();
      await expectLater(
        () => crypto.decryptPhoto(enc, wrongKey),
        throwsA(anything),
      );
    });
  });
}
