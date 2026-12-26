import 'dart:convert';
import 'dart:typed_data';

/// Handles room encryption key distribution via URI / QR code.
///
/// Security model:
///   - The AES-256 key is embedded in the URI *fragment* (#).
///   - URI fragments are NEVER included in HTTP requests by the browser or OS.
///   - The key therefore never reaches any server — only the receiving app
///     parses it from the fragment after the deep link is handled locally.
///   - Risk: if the QR image or URI string is shared via an insecure channel,
///     the key is exposed. The UI instructs users to share in person or via E2E
///     encrypted channels only.
///
/// URI format:
///   facelinkai://join#code=XXXXXX&key=BASE64URL_KEY
///
/// The 6-digit room code is for membership joining (server-side).
/// The key is for photo decryption (client-side only, never sent to server).
class RoomKeyService {
  static RoomKeyService? _instance;
  static RoomKeyService get instance => _instance ??= RoomKeyService._();
  RoomKeyService._();

  static const String _scheme = 'picping';
  static const String _legacyScheme = 'facelinkai';
  static const String _host = 'join';

  /// Build the join URI that encodes both the room code and encryption key.
  /// The key goes into the fragment so it is never sent to any HTTP server.
  String buildJoinUri(String roomCode, Uint8List key) {
    final keyB64 = base64Url.encode(key);
    return '$_scheme://$_host#code=$roomCode&key=$keyB64';
  }

  /// Build a human-readable share text with the join URI embedded.
  String buildShareText(String roomCode, Uint8List key) {
    final uri = buildJoinUri(roomCode, key);
    return 'Join my PICPING room:\n$uri\n\n'
        '⚠️ Only share this via a secure channel (in person or end-to-end encrypted messaging). '
        'Anyone with this link can view room photos.';
  }

  /// Parse a join URI and extract the room code and key.
  /// Returns null if the URI is malformed or missing required fields.
  ({String roomCode, Uint8List key})? parseJoinUri(String uriString) {
    try {
      // The fragment-only URI won't parse correctly with Uri.parse if the
      // scheme isn't standard. We handle it manually.
      final hashIdx = uriString.indexOf('#');
      if (hashIdx == -1) return null;

      final fragment = uriString.substring(hashIdx + 1);
      final params = Uri.splitQueryString(fragment);

      final code = params['code'];
      final keyB64 = params['key'];

      if (code == null || code.length != 6) return null;
      if (keyB64 == null || keyB64.isEmpty) return null;

      final key = base64Url.decode(keyB64);
      if (key.length != 32) return null; // must be 256-bit

      return (roomCode: code, key: Uint8List.fromList(key));
    } catch (_) {
      return null;
    }
  }

  /// Check if a raw string looks like a PICPING (or legacy FaceLinkAI) join URI.
  bool isJoinUri(String s) =>
      (s.startsWith('$_scheme://$_host#') ||
          s.startsWith('$_legacyScheme://$_host#')) &&
      s.contains('code=') &&
      s.contains('key=');
}
