import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'api_config.dart';
import 'token_storage.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  const ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

class ApiClient {
  static Future<Map<String, String>> _authHeaders() async {
    final token = await TokenStorage.getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Uri _uri(String path) => Uri.parse('${ApiConfig.baseUrl}$path');

  static void _checkOk(http.Response res) {
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String detail = res.body;
      try {
        final parsed = jsonDecode(res.body);
        if (parsed is Map && parsed['detail'] != null) {
          final d = parsed['detail'];
          if (d is List) {
            detail = d.map((item) => item['msg'] ?? item.toString()).join('\n');
          } else {
            detail = d.toString();
          }
        }
      } catch (_) {}
      throw ApiException(res.statusCode, detail.isNotEmpty ? detail : 'Request failed (${res.statusCode})');
    }
  }

  // ── Auth ───────────────────────────────────────────────────────────────────

  static Future<String> signup(
      String email, String password, String displayName) async {
    final res = await http.post(
      _uri('/auth/signup'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(
          {'email': email, 'password': password, 'display_name': displayName}),
    );
    _checkOk(res);
    final data = jsonDecode(res.body);
    final token = data['access_token'] as String;
    await TokenStorage.saveToken(token);
    return token;
  }

  static Future<String> login(String email, String password) async {
    final res = await http.post(
      _uri('/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    _checkOk(res);
    final data = jsonDecode(res.body);
    final token = data['access_token'] as String;
    await TokenStorage.saveToken(token);
    return token;
  }

  static Future<Map<String, dynamic>> getMe() async {
    final res = await http.get(_uri('/auth/me'), headers: await _authHeaders());
    _checkOk(res);
    return jsonDecode(res.body);
  }

  // ── Rooms ──────────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> createRoom(
      String? name, String uploadPermission) async {
    final res = await http.post(
      _uri('/rooms'),
      headers: await _authHeaders(),
      body:
          jsonEncode({'name': name, 'upload_permission': uploadPermission}),
    );
    _checkOk(res);
    return jsonDecode(res.body);
  }

  static Future<Map<String, dynamic>> joinRoom(
      String code, bool consentAccepted) async {
    final res = await http.post(
      _uri('/rooms/join'),
      headers: await _authHeaders(),
      body: jsonEncode({'code': code, 'consent_accepted': consentAccepted}),
    );
    _checkOk(res);
    return jsonDecode(res.body);
  }

  static Future<List<dynamic>> getRoomMembers(String roomId) async {
    final res = await http.get(_uri('/rooms/$roomId/members'),
        headers: await _authHeaders());
    _checkOk(res);
    return jsonDecode(res.body);
  }

  static Future<List<dynamic>> getMyRooms() async {
    final res =
        await http.get(_uri('/rooms/mine'), headers: await _authHeaders());
    _checkOk(res);
    return jsonDecode(res.body);
  }

  static Future<void> leaveRoom(String roomId) async {
    final res = await http.delete(_uri('/rooms/$roomId/leave'),
        headers: await _authHeaders());
    _checkOk(res);
  }

  static Future<Map<String, dynamic>> getRoomStats(String roomId) async {
    final res = await http.get(_uri('/rooms/$roomId/photos/stats'),
        headers: await _authHeaders());
    _checkOk(res);
    return jsonDecode(res.body);
  }

  static Future<List<dynamic>> getRoomPhotoStatuses(String roomId) async {
    final res = await http.get(_uri('/rooms/$roomId/photos'),
        headers: await _authHeaders());
    _checkOk(res);
    return jsonDecode(res.body);
  }

  static Future<void> deletePhoto(String roomId, String photoId) async {
    final res = await http.delete(_uri('/rooms/$roomId/photos/$photoId'),
        headers: await _authHeaders());
    _checkOk(res);
  }

  // ── Photos ─────────────────────────────────────────────────────────────────


  /// Upload an encrypted or raw photo blob with optional precomputed embeddings
  static Future<Map<String, dynamic>> uploadEncryptedPhoto(
    String roomId,
    Uint8List encryptedBytes,
    List<dynamic> faceResults,
  ) async {
    final uri = _uri('/rooms/$roomId/photos');
    final request = http.MultipartRequest('POST', uri);
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      throw const ApiException(401, 'Please log in to upload photos.');
    }
    request.headers['Authorization'] = 'Bearer $token';

    request.files.add(http.MultipartFile.fromBytes(
      'file',
      encryptedBytes,
      filename: 'photo.enc',
      contentType: MediaType('application', 'octet-stream'),
    ));

    final embeddingsJson = jsonEncode(faceResults);
    request.fields['embeddings_json'] = embeddingsJson;
    request.fields['encrypted'] = 'true';

    final streamedRes = await request.send();
    final res = await http.Response.fromStream(streamedRes);
    _checkOk(res);
    return jsonDecode(res.body);
  }

  /// Fetch matched photos for the authenticated user.
  static Future<List<dynamic>> getMyPhotos(String roomId) async {
    final res = await http.get(_uri('/rooms/$roomId/photos/mine'),
        headers: await _authHeaders());
    _checkOk(res);
    return jsonDecode(res.body);
  }

  // ── Face Profile (Live Selfie Challenge) ───────────────────────────────────

  /// Fetch a short-lived, single-use live selfie pose challenge from the server.
  static Future<Map<String, dynamic>> createEnrollmentChallenge() async {
    final res = await http.get(
      _uri('/face-profile/challenge'),
      headers: await _authHeaders(),
    );
    _checkOk(res);
    return jsonDecode(res.body);
  }

  /// Upload in-memory JPEG frames from live camera enrollment along with the
  /// server-issued single-use [challengeToken].
  static Future<Map<String, dynamic>> uploadEnrollmentFrames(
    List<Uint8List> frames, {
    required String challengeToken,
    bool consentAccepted = true,
  }) async {
    final uri = _uri('/face-profile/upload');
    final request = http.MultipartRequest('POST', uri);
    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      throw const ApiException(401, 'Please log in to register face profile.');
    }
    request.headers['Authorization'] = 'Bearer $token';
    request.fields['consent_accepted'] = consentAccepted.toString();
    request.fields['challenge_token'] = challengeToken;
    request.fields['min_embeddings'] = '3';

    for (int i = 0; i < frames.length; i++) {
      request.files.add(http.MultipartFile.fromBytes(
        'files',
        frames[i],
        filename: 'enrollment_$i.jpg',
        contentType: MediaType('image', 'jpeg'),
      ));
    }

    final streamedRes = await request.send();
    final res = await http.Response.fromStream(streamedRes);
    _checkOk(res);
    return jsonDecode(res.body);
  }

  /// Returns {enrolled: bool, enrolled_at: String?}
  static Future<Map<String, dynamic>> getFaceProfileStatus() async {
    final res = await http.get(_uri('/face-profile/status'),
        headers: await _authHeaders());
    _checkOk(res);
    return jsonDecode(res.body);
  }

  static Future<void> deleteFaceProfile() async {
    final res = await http.delete(_uri('/face-profile'),
        headers: await _authHeaders());
    _checkOk(res);
  }

  // ── Account ────────────────────────────────────────────────────────────────

  static Future<void> deleteAccount(String password) async {
    final res = await http.delete(
      _uri('/auth/account'),
      headers: await _authHeaders(),
      body: jsonEncode({'password': password}),
    );
    _checkOk(res);
  }
}