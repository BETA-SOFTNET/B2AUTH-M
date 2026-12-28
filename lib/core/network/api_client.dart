import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiResponse {
  final bool success;
  final String message;
  final dynamic data;
  final int statusCode;

  ApiResponse({
    required this.success,
    required this.message,
    this.data,
    this.statusCode = 200,
  });

  factory ApiResponse.fromJson(
    Map<String, dynamic> json, {
    int statusCode = 200,
  }) {
    return ApiResponse(
      success:
          json['success'] as bool? ?? (statusCode >= 200 && statusCode < 300),
      message:
          json['message'] as String? ??
          json['error'] as String? ??
          (statusCode >= 200 && statusCode < 300
              ? 'Success'
              : 'API Request Failed ($statusCode)'),
      data: json['data'] ?? json,
      statusCode: statusCode,
    );
  }
}

class ApiClient {
  @visibleForTesting
  static http.Client Function()? debugClientFactory;

  /// Optional single-flight refresh hook returning a fresh access token on 401.
  static Future<String?> Function()? onTokenRefresh;
  static Completer<String?>? _refreshCompleter;

  static http.Client _createClient() =>
      debugClientFactory?.call() ?? http.Client();

  static Map<String, String> _buildHeaders({String? token}) {
    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static const Set<String> _sensitiveKeys = {
    'authorization',
    'password',
    'oldpassword',
    'newpassword',
    'token',
    'accesstoken',
    'access_token',
    'refreshtoken',
    'refresh_token',
    'temptoken',
    'resettoken',
    'secret',
    'secretkey',
    'otp',
    'pan',
    'gstin',
  };

  static Map<String, dynamic> _redactMap(Map<String, dynamic> input) {
    final out = <String, dynamic>{};
    input.forEach((key, value) {
      if (_sensitiveKeys.contains(key.toLowerCase())) {
        out[key] = '***REDACTED***';
      } else if (value is Map<String, dynamic>) {
        out[key] = _redactMap(value);
      } else {
        out[key] = value;
      }
    });
    return out;
  }

  static void _logSafe(
    String method,
    String url, {
    Map<String, dynamic>? body,
  }) {
    if (!kDebugMode) return;
    debugPrint('➡️ [API $method] $url');
    if (body != null) {
      debugPrint('   Payload: ${jsonEncode(_redactMap(body))}');
    }
  }

  static void _logResponseSafe(String url, int statusCode) {
    if (!kDebugMode) return;
    debugPrint('⬅️ [API RESPONSE $statusCode] $url');
  }

  static bool _isPublicAuthEndpoint(String url) {
    return url.contains('/auth/login') ||
        url.contains('/auth/refresh') ||
        url.contains('/auth/register') ||
        url.contains('/auth/logout');
  }

  static Future<String?> _singleFlightRefresh() async {
    final hook = onTokenRefresh;
    if (hook == null) return null;

    final existing = _refreshCompleter;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<String?>();
    _refreshCompleter = completer;

    try {
      final newToken = await hook();
      completer.complete(newToken);
      return newToken;
    } catch (_) {
      completer.complete(null);
      return null;
    } finally {
      if (identical(_refreshCompleter, completer)) {
        _refreshCompleter = null;
      }
    }
  }

  static Future<http.Response> _dispatch(
    http.Client client,
    String method,
    Uri uri,
    Map<String, String> headers,
    String? bodyStr,
  ) {
    switch (method) {
      case 'POST':
        return client.post(uri, headers: headers, body: bodyStr);
      case 'PATCH':
        return client.patch(uri, headers: headers, body: bodyStr);
      case 'PUT':
        return client.put(uri, headers: headers, body: bodyStr);
      case 'DELETE':
        return client.delete(uri, headers: headers);
      case 'GET':
      default:
        return client.get(uri, headers: headers);
    }
  }

  static Future<ApiResponse> _send(
    String method,
    String url, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final client = _createClient();
    try {
      final uri = Uri.parse(url);
      final bodyStr = body != null ? jsonEncode(body) : null;
      _logSafe(method, url, body: body);

      var response = await _dispatch(
        client,
        method,
        uri,
        _buildHeaders(token: token),
        bodyStr,
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 401 &&
          token != null &&
          token.isNotEmpty &&
          !_isPublicAuthEndpoint(url)) {
        final refreshedToken = await _singleFlightRefresh();
        if (refreshedToken != null && refreshedToken.isNotEmpty) {
          response = await _dispatch(
            client,
            method,
            uri,
            _buildHeaders(token: refreshedToken),
            bodyStr,
          ).timeout(const Duration(seconds: 15));
        }
      }

      _logResponseSafe(url, response.statusCode);

      dynamic parsed;
      try {
        parsed = jsonDecode(response.body);
      } catch (_) {
        parsed = {'message': response.body};
      }

      if (parsed is Map<String, dynamic>) {
        return ApiResponse.fromJson(parsed, statusCode: response.statusCode);
      }
      return ApiResponse(
        success: response.statusCode >= 200 && response.statusCode < 300,
        message: response.statusCode >= 200 && response.statusCode < 300
            ? 'Success'
            : response.body,
        data: parsed,
        statusCode: response.statusCode,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [API ERROR] $url: $e');
      }
      return ApiResponse(
        success: false,
        message: 'Network connection error: ${e.toString()}',
        statusCode: 500,
      );
    } finally {
      client.close();
    }
  }

  static Future<ApiResponse> post(
    String url, {
    Map<String, dynamic>? body,
    String? token,
  }) =>
      _send('POST', url, body: body, token: token);

  static Future<ApiResponse> patch(
    String url, {
    Map<String, dynamic>? body,
    String? token,
  }) =>
      _send('PATCH', url, body: body, token: token);

  static Future<ApiResponse> put(
    String url, {
    Map<String, dynamic>? body,
    String? token,
  }) =>
      _send('PUT', url, body: body, token: token);

  static Future<ApiResponse> get(
    String url, {
    String? token,
  }) =>
      _send('GET', url, token: token);

  static Future<ApiResponse> delete(
    String url, {
    String? token,
  }) =>
      _send('DELETE', url, token: token);
}
