import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        baseUrl = (baseUrl ?? const String.fromEnvironment(
          'API_BASE_URL',
          defaultValue: 'https://qaf-islamic-api.mouhamed-support.workers.dev',
        )).replaceAll(RegExp(r'/+$'), '');

  final http.Client _client;
  final String baseUrl;
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _tokenKey = 'muslim_access_token_v1';

  Future<String?> get token => _storage.read(key: _tokenKey);
  Future<void> saveToken(String value) => _storage.write(key: _tokenKey, value: value);
  Future<void> clearToken() => _storage.delete(key: _tokenKey);

  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    bool auth = false,
    Duration? requestTimeout,
  }) async {
    if (baseUrl.isEmpty) throw const ApiException('عنوان الخادم غير مضبوط.');
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'content-type': 'application/json',
      'accept': 'application/json',
    };
    if (auth) {
      final value = await token;
      if (value != null && value.isNotEmpty) headers['authorization'] = 'Bearer $value';
    }

    final encoded = jsonEncode(body ?? <String, dynamic>{});
    late http.Response response;
    try {
      switch (method.toUpperCase()) {
        case 'POST':
          response = await _client.post(uri, headers: headers, body: encoded).timeout(requestTimeout ?? const Duration(seconds: 90));
          break;
        case 'PATCH':
          response = await _client.patch(uri, headers: headers, body: encoded).timeout(const Duration(seconds: 45));
          break;
        case 'PUT':
          response = await _client.put(uri, headers: headers, body: encoded).timeout(const Duration(seconds: 45));
          break;
        case 'DELETE':
          response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 45));
          break;
        default:
          response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 30));
      }
    } on TimeoutException {
      throw const ApiException('تأخر الخادم عن الرد. تحقق من الاتصال ثم حاول مجدداً.');
    } on http.ClientException {
      throw const ApiException('تعذر الاتصال بالخادم. تحقق من الإنترنت وحاول مجدداً.');
    } on FormatException {
      throw const ApiException('تعذر قراءة استجابة الخادم.');
    }

    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      data = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      data = <String, dynamic>{};
    }
    if (response.statusCode < 200 || response.statusCode >= 300 || data['ok'] == false) {
      final error = data['error'];
      final message = error is Map ? error['message'] : (error is String ? error : null);
      throw ApiException(message?.toString() ?? 'حدث خطأ في الاتصال (${response.statusCode}).');
    }
    return data;
  }

  Future<Map<String, dynamic>> register({
    required String username,
    required String email,
    required String password,
    String inviteCode = '',
  }) => request('/api/auth/register', method: 'POST', body: {
        'username': username,
        'email': email,
        'password': password,
        'invite_code': inviteCode,
      });

  Future<Map<String, dynamic>> verify(String email, String code) async {
    final data = await request('/api/auth/verify', method: 'POST', body: {'email': email, 'code': code});
    final value = data['token'];
    if (value is String) await saveToken(value);
    return data;
  }

  Future<Map<String, dynamic>> login(String identifier, String password) async {
    final data = await request('/api/auth/login', method: 'POST', body: {
      'identifier': identifier,
      'password': password,
    });
    final value = data['token'];
    if (value is String) await saveToken(value);
    return data;
  }

  Future<Map<String, dynamic>> googleAuthConfig() => request('/api/auth/google/config');

  Future<Map<String, dynamic>> googleLogin(String idToken, {String inviteCode = ''}) async {
    final data = await request('/api/auth/google', method: 'POST', body: {
      'id_token': idToken,
      'invite_code': inviteCode,
    });
    final value = data['token'];
    if (value is String) await saveToken(value);
    return data;
  }

  Future<Map<String, dynamic>> me() => request('/api/me', auth: true);
  Future<Map<String, dynamic>> config() => request('/api/config', auth: true);
  Future<Map<String, dynamic>> aiDiagnostics() => request('/api/diagnostics/ai', auth: true);
  Future<Map<String, dynamic>> sources() => request('/api/sources', auth: true);

  Future<Map<String, dynamic>> chat(
    String message, {
    String? conversationId,
    Map<String, dynamic>? image,
  }) => request(
        '/api/chat',
        method: 'POST',
        auth: true,
        requestTimeout: const Duration(seconds: 50),
        body: {
        'message': message,
        if (conversationId != null) 'conversation_id': conversationId,
        if (image != null) 'image': image,
      },
      );

  Future<Map<String, dynamic>> conversations() => request('/api/conversations', auth: true);
  Future<Map<String, dynamic>> conversation(String id) => request('/api/conversations/$id', auth: true);
  Future<void> clearHistory() async {
    await request('/api/history', method: 'DELETE', auth: true);
  }
  Future<void> deleteConversation(String id) async {
    await request('/api/conversations/$id', method: 'DELETE', auth: true);
  }

  Future<Map<String, dynamic>> updatePreferences(Map<String, dynamic> values) =>
      request('/api/preferences', method: 'PATCH', auth: true, body: values);

  Future<Map<String, dynamic>> resendCode(String email) =>
      request('/api/auth/resend', method: 'POST', body: {'email': email});
  Future<Map<String, dynamic>> forgot(String email) =>
      request('/api/auth/forgot', method: 'POST', body: {'email': email});
  Future<Map<String, dynamic>> resetPassword(String email, String code, String password) =>
      request('/api/auth/reset', method: 'POST', body: {
        'email': email,
        'code': code,
        'password': password,
      });

  Future<Map<String, dynamic>> feedback(int rating, String note) =>
      request('/api/feedback', method: 'POST', auth: true, body: {'rating': rating, 'note': note});

  // Community API — all access is session-authenticated and visibility is enforced server-side.
  Future<Map<String, dynamic>> communityPosts({String? before, String? tag, String? authorId, int limit = 20}) {
    final query = <String, String>{'limit': '$limit'};
    if (before != null && before.isNotEmpty) query['before'] = before;
    if (tag != null && tag.isNotEmpty) query['tag'] = tag;
    if (authorId != null && authorId.isNotEmpty) query['author_id'] = authorId;
    return request('/api/community/posts?${Uri(queryParameters: query).query}', auth: true);
  }

  Future<Map<String, dynamic>> createCommunityPost({
    required String content,
    String visibility = 'public',
    List<String> tags = const [],
  }) => request('/api/community/posts', method: 'POST', auth: true, body: {
        'content': content,
        'visibility': visibility,
        'tags': tags,
      });

  Future<Map<String, dynamic>> toggleCommunityLike(String postId) =>
      request('/api/community/posts/$postId/like', method: 'POST', auth: true);

  Future<Map<String, dynamic>> communityComments(String postId) =>
      request('/api/community/posts/$postId/comments', auth: true);

  Future<Map<String, dynamic>> addCommunityComment(String postId, String content, {String? parentId}) =>
      request('/api/community/posts/$postId/comments', method: 'POST', auth: true, body: {
        'content': content,
        if (parentId != null) 'parent_id': parentId,
      });

  Future<Map<String, dynamic>> communityProfile(String userId) =>
      request('/api/community/users/$userId', auth: true);

  Future<Map<String, dynamic>> toggleCommunityFollow(String userId) =>
      request('/api/community/users/$userId/follow', method: 'POST', auth: true);

  Future<Map<String, dynamic>> toggleCommunitySave(String postId) =>
      request('/api/community/posts/$postId/save', method: 'POST', auth: true);

  Future<Map<String, dynamic>> savedCommunityPosts() =>
      request('/api/community/saved', auth: true);

  Future<Map<String, dynamic>> reportCommunityPost(String postId, String reason) =>
      request('/api/community/posts/$postId/report', method: 'POST', auth: true, body: {'reason': reason});

  Future<void> deleteCommunityPost(String postId) async {
    await request('/api/community/posts/$postId', method: 'DELETE', auth: true);
  }

  Future<void> deleteAccount() async {
    await request('/api/auth/account', method: 'DELETE', auth: true);
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // The user may have signed in with the legacy email/password flow.
    }
    await clearToken();
  }

  Future<void> logout() async {
    try {
      await request('/api/auth/logout', method: 'POST', auth: true);
    } finally {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Ignore an uninitialized Google session for legacy accounts.
      }
      await clearToken();
    }
  }
}

class ApiException implements Exception {
  const ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}
