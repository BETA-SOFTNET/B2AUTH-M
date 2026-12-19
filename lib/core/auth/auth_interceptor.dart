import 'dart:async';
import 'package:dio/dio.dart';
import 'token_storage.dart';

/// Outcome of a token refresh attempt.
enum RefreshStatus {
  /// New access + rotated refresh token obtained and persisted.
  success,

  /// Server explicitly rejected the refresh token (401/403).
  revoked,

  /// Network error, timeout, or 5xx; session should remain alive offline.
  transientFailure,
}

/// Dio interceptor providing:
/// - Bearer token injection on protected routes
/// - Proactive refresh when access token is within 60s of expiry
/// - Concurrency-safe single-flight 401 refresh lock via [Completer]
class AuthInterceptor extends Interceptor {
  static const String _retriedKey = '_b2auth_retried';
  static const Duration _proactiveLeeway = Duration(seconds: 60);

  final Dio dio;
  final TokenStorage storage;
  final Future<RefreshStatus> Function() refreshTokens;
  final Future<void> Function() onSessionExpired;

  Completer<RefreshStatus>? _inFlightRefresh;

  static const List<String> _publicPaths = [
    '/auth/login',
    '/auth/refresh',
    '/auth/register',
    '/auth/forgot-password',
    '/auth/reset-password',
  ];

  AuthInterceptor({
    required this.dio,
    required this.storage,
    required this.refreshTokens,
    required this.onSessionExpired,
  });

  bool _isPublicRoute(String path) =>
      _publicPaths.any((publicPath) => path.contains(publicPath));

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_isPublicRoute(options.path)) {
      return handler.next(options);
    }

    var session = await storage.readSession();

    // Proactive refresh if access token is within 60s of expiry
    if (session.hasRefreshToken &&
        session.isAccessTokenExpired(leeway: _proactiveLeeway)) {
      final outcome = await _singleFlightRefresh();
      if (outcome == RefreshStatus.revoked) {
        await onSessionExpired();
        return handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: options, statusCode: 401),
            error: 'Session expired',
          ),
        );
      }
      session = await storage.readSession();
    }

    if (session.hasAccessToken) {
      options.headers['Authorization'] = 'Bearer ${session.accessToken}';
    }
    return handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final status = err.response?.statusCode;
    final options = err.requestOptions;

    final alreadyRetried = options.extra[_retriedKey] == true;
    if (status != 401 || alreadyRetried || _isPublicRoute(options.path)) {
      return handler.next(err);
    }

    final outcome = await _singleFlightRefresh();
    if (outcome == RefreshStatus.success) {
      final updated = await storage.readSession();
      final retryOptions = options.copyWith(
        headers: {
          ...options.headers,
          if (updated.hasAccessToken)
            'Authorization': 'Bearer ${updated.accessToken}',
        },
        extra: {...options.extra, _retriedKey: true},
      );
      try {
        final response = await dio.fetch<dynamic>(retryOptions);
        return handler.resolve(response);
      } on DioException catch (retryErr) {
        return handler.next(retryErr);
      }
    }

    if (outcome == RefreshStatus.revoked) {
      await onSessionExpired();
    }
    return handler.next(err);
  }

  /// Ensures N concurrent 401s or proactive refreshes issue only ONE refresh call.
  Future<RefreshStatus> _singleFlightRefresh() async {
    final existing = _inFlightRefresh;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<RefreshStatus>();
    _inFlightRefresh = completer;

    try {
      final result = await refreshTokens();
      completer.complete(result);
      return result;
    } catch (_) {
      completer.complete(RefreshStatus.transientFailure);
      return RefreshStatus.transientFailure;
    } finally {
      if (identical(_inFlightRefresh, completer)) {
        _inFlightRefresh = null;
      }
    }
  }
}
