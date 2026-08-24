import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );
  static const _tokenKey = 'access_token';
  static String? _cachedToken;

  /// Persist token to memory cache and secure device storage.
  static Future<void> saveToken(String token) async {
    _cachedToken = token;
    await _storage.write(key: _tokenKey, value: token);
  }

  /// Retrieve token from fast memory cache or persistent secure storage.
  static Future<String?> getToken() async {
    if (_cachedToken != null && _cachedToken!.isNotEmpty) {
      return _cachedToken;
    }
    try {
      final token = await _storage.read(key: _tokenKey);
      _cachedToken = token;
      return token;
    } catch (_) {
      return _cachedToken;
    }
  }

  /// Clear token from memory cache and secure device storage.
  static Future<void> clearToken() async {
    _cachedToken = null;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
  }
}
