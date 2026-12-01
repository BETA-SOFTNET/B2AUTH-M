import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_exception.dart';
import 'token_service.dart';

/// Central HTTP client for the Storage module APIs with per-account routing.
class ApiClient {
  static String _customBaseUrl = 'https://api.bnxmail.com';

  static String get baseUrl => _customBaseUrl;

  /// Override the API base URL if needed (e.g., custom environment or testing).
  static void setBaseUrl(String url) {
    _customBaseUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  static const Duration _timeout = Duration(seconds: 25);
  static final Map<String, Future<bool>> _inFlightRefreshByEmail = {};

  /// Attempts to refresh the access token for [accountEmail] via /api/auth/refresh.
  /// Concurrent 401 calls for the same account share a single refresh request.
  static Future<bool> refreshSession([String? accountEmail]) async {
    final key = (accountEmail ?? '').trim().toLowerCase();
    if (_inFlightRefreshByEmail.containsKey(key)) {
      return _inFlightRefreshByEmail[key]!;
    }
    final future = _performRefresh(accountEmail);
    _inFlightRefreshByEmail[key] = future;
    try {
      return await future;
    } finally {
      _inFlightRefreshByEmail.remove(key);
    }
  }

  static Future<bool> _performRefresh([String? accountEmail]) async {
    final refresh = await TokenService.getRefreshToken(accountEmail);
    if (refresh == null || refresh.isEmpty) return false;
    try {
      final r = await http
          .post(
            Uri.parse('$baseUrl/api/auth/refresh'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode({'refreshToken': refresh}),
          )
          .timeout(_timeout);
      if (r.statusCode == 200) {
        final decoded = _parseBody(r);
        final data = decoded is Map<String, dynamic>
            ? (decoded['data'] is Map<String, dynamic>
                  ? decoded['data'] as Map<String, dynamic>
                  : decoded)
            : <String, dynamic>{};
        final newAccess = data['accessToken']?.toString() ?? '';
        final newRefresh = data['refreshToken']?.toString() ?? refresh;
        if (newAccess.isNotEmpty) {
          final targetEmail =
              (accountEmail != null && accountEmail.trim().isNotEmpty)
              ? accountEmail.trim().toLowerCase()
              : await TokenService.getUserEmail();
          await TokenService.saveTokens(
            accessToken: newAccess,
            refreshToken: newRefresh,
            email: targetEmail,
          );
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  static Future<Map<String, String>> _headers({
    bool auth = true,
    String? accountEmail,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth) {
      final token = await TokenService.getAccessToken(accountEmail);
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  static dynamic _parseBody(http.Response response) {
    if (response.body.isEmpty) return <String, dynamic>{};
    try {
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is List) return {'data': decoded};
      return {'data': decoded};
    } catch (_) {
      return {'message': response.body};
    }
  }

  static ApiException _toException(http.Response r) {
    final body = _parseBody(r);
    final msg = body is Map
        ? (body['message']?.toString() ??
            body['error']?.toString() ??
            'Request failed (${r.statusCode})')
        : 'Request failed (${r.statusCode})';
    return ApiException(statusCode: r.statusCode, message: msg);
  }

  static void _assertOk(http.Response r) {
    if (r.statusCode < 200 || r.statusCode >= 300) {
      throw _toException(r);
    }
  }

  static Uri _buildUri(String path, [Map<String, dynamic>? queryParams]) {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final baseUri = Uri.parse('$baseUrl$cleanPath');
    if (queryParams == null || queryParams.isEmpty) return baseUri;

    final stringParams = queryParams.map(
      (k, v) => MapEntry(k, v?.toString() ?? ''),
    )..removeWhere((k, v) => v.isEmpty);

    return baseUri.replace(queryParameters: {
      ...baseUri.queryParameters,
      ...stringParams,
    });
  }

  static Future<http.Response> _sendWithRefreshRetry(
    Future<http.Response> Function(Map<String, String> headers) send, {
    required bool auth,
    String? accountEmail,
  }) async {
    var headers = await _headers(auth: auth, accountEmail: accountEmail);
    var response = await send(headers).timeout(_timeout);
    if (response.statusCode == 401 && auth) {
      final refreshed = await refreshSession(accountEmail);
      if (refreshed) {
        headers = await _headers(auth: auth, accountEmail: accountEmail);
        response = await send(headers).timeout(_timeout);
      }
    }
    return response;
  }

  // ── GET ─────────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParams,
    bool auth = true,
    String? accountEmail,
  }) async {
    final uri = _buildUri(path, queryParams);
    final response = await _sendWithRefreshRetry(
      (headers) => http.get(uri, headers: headers),
      auth: auth,
      accountEmail: accountEmail,
    );
    _assertOk(response);
    final body = _parseBody(response);
    return body is Map<String, dynamic> ? body : {'data': body};
  }

  // ── POST ────────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> post(
    String path, {
    dynamic body,
    bool auth = true,
    String? accountEmail,
  }) async {
    final uri = _buildUri(path);
    final payload = body != null ? json.encode(body) : null;
    final response = await _sendWithRefreshRetry(
      (headers) => http.post(uri, headers: headers, body: payload),
      auth: auth,
      accountEmail: accountEmail,
    );
    _assertOk(response);
    final resBody = _parseBody(response);
    return resBody is Map<String, dynamic> ? resBody : {'data': resBody};
  }

  // ── DELETE ──────────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? queryParams,
    bool auth = true,
    String? accountEmail,
  }) async {
    final uri = _buildUri(path, queryParams);
    final response = await _sendWithRefreshRetry(
      (headers) => http.delete(uri, headers: headers),
      auth: auth,
      accountEmail: accountEmail,
    );
    _assertOk(response);
    final body = _parseBody(response);
    return body is Map<String, dynamic> ? body : {'data': body};
  }

  // ── MULTIPART UPLOAD ────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> upload(
    String path,
    String filePath, {
    String fieldName = 'file',
    String? accountEmail,
  }) async {
    final uri = _buildUri(path);

    Future<http.Response> sendMultipart() async {
      final token = await TokenService.getAccessToken(accountEmail);
      final request = http.MultipartRequest('POST', uri);
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.headers['Accept'] = 'application/json';
      request.files.add(await http.MultipartFile.fromPath(fieldName, filePath));
      final streamedResponse =
          await request.send().timeout(const Duration(seconds: 90));
      return http.Response.fromStream(streamedResponse);
    }

    var response = await sendMultipart();
    if (response.statusCode == 401) {
      final refreshed = await refreshSession(accountEmail);
      if (refreshed) {
        response = await sendMultipart();
      }
    }
    _assertOk(response);
    final body = _parseBody(response);
    return body is Map<String, dynamic> ? body : {'data': body};
  }
}
