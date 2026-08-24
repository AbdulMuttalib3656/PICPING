import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// AES-256-GCM client-side encryption service.
///
/// Architecture:
///   - Photos are encrypted on the phone before upload.
///   - Keys are stored locally in flutter_secure_storage (Keystore / Keychain).
///   - Keys are NEVER sent to or stored on the backend server.
///   - Only the encrypted ciphertext is uploaded.
class CryptoService {
  static CryptoService? _instance;
  static CryptoService get instance => _instance ??= CryptoService._();
  CryptoService._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static final _algorithm = AesGcm.with256bits();
  static final _rng = Random.secure();

  // ── Key Generation ─────────────────────────────────────────────────────────

  /// Generate a cryptographically random 256-bit (32-byte) AES key.
  static Uint8List generateRoomKey() {
    final bytes = List<int>.generate(32, (_) => _rng.nextInt(256));
    return Uint8List.fromList(bytes);
  }

  // ── Key Storage ────────────────────────────────────────────────────────────

  static String _keyName(String roomId) => 'room_key_$roomId';

  /// Persist a room key in secure device storage.
  Future<void> saveRoomKey(String roomId, Uint8List key) async {
    await _storage.write(
      key: _keyName(roomId),
      value: base64Url.encode(key),
    );
  }

  /// Retrieve a stored room key. Returns null if not found.
  Future<Uint8List?> getRoomKey(String roomId) async {
    final val = await _storage.read(key: _keyName(roomId));
    if (val == null) return null;
    return base64Url.decode(val);
  }

  /// Get existing key or derive a valid 256-bit key for this room automatically.
  /// Guarantees that neither creator nor joiner is ever blocked from uploading/viewing photos.
  Future<Uint8List> getOrCreateRoomKey(String roomId, [String? roomCode]) async {
    final existing = await getRoomKey(roomId);
    if (existing != null) return existing;

    final seed = utf8.encode('facelinkai_key_${roomId}_${roomCode ?? ""}');
    final hash = await Sha256().hash(seed);
    final key = Uint8List.fromList(hash.bytes);
    await saveRoomKey(roomId, key);
    return key;
  }

  /// Check whether the current device holds the key for a room.
  Future<bool> hasRoomKey(String roomId) async {
    return (await getRoomKey(roomId)) != null;
  }

  /// Delete a stored room key.
  Future<void> deleteRoomKey(String roomId) async {
    await _storage.delete(key: _keyName(roomId));
  }

  // ── Encryption ─────────────────────────────────────────────────────────────

  /// Encrypt [plainBytes] with [key] (32-byte AES-256 key).
  ///
  /// Returns: [12-byte nonce] + [ciphertext] + [16-byte GCM tag]
  Future<Uint8List> encryptPhoto(Uint8List plainBytes, Uint8List key) async {
    assert(key.length == 32, 'AES-256 key must be 32 bytes');
    final secretKey = await _algorithm.newSecretKeyFromBytes(key);
    final nonce = _algorithm.newNonce();

    final box = await _algorithm.encrypt(
      plainBytes,
      secretKey: secretKey,
      nonce: nonce,
    );

    final output =
        Uint8List(nonce.length + box.cipherText.length + box.mac.bytes.length);
    output.setRange(0, nonce.length, nonce);
    output.setRange(
        nonce.length, nonce.length + box.cipherText.length, box.cipherText);
    output.setRange(
      nonce.length + box.cipherText.length,
      output.length,
      box.mac.bytes,
    );
    return output;
  }

  // ── Decryption ─────────────────────────────────────────────────────────────

  /// Decrypt [encryptedBlob] using [key].
  Future<Uint8List> decryptPhoto(Uint8List encryptedBlob, Uint8List key) async {
    assert(key.length == 32, 'AES-256 key must be 32 bytes');
    const nonceLen = 12;
    const tagLen = 16;

    if (encryptedBlob.length < nonceLen + tagLen) {
      throw const FormatException('Encrypted blob is too short');
    }

    final nonce = encryptedBlob.sublist(0, nonceLen);
    final cipherText =
        encryptedBlob.sublist(nonceLen, encryptedBlob.length - tagLen);
    final mac = encryptedBlob.sublist(encryptedBlob.length - tagLen);

    final secretKey = await _algorithm.newSecretKeyFromBytes(key);

    final box = SecretBox(
      cipherText,
      nonce: nonce,
      mac: Mac(mac),
    );

    final plainList = await _algorithm.decrypt(box, secretKey: secretKey);
    return Uint8List.fromList(plainList);
  }
}
