import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'auth_interceptor.dart';
import 'token_storage.dart';

/// Structured error codes returned by [AuthRepository.login].
enum LoginErrorKind {
  invalidCredentials,
  accountDisabledOrUnverified,
  accountLocked,
  rateLimited,
  networkOrServer,
}

class LoginResult {
  final bool success;
  final StoredSession? session;
  final LoginErrorKind? errorKind;
  final String? message;
  final int? retryAfterSeconds;

  const LoginResult._({
    required this.success,
    this.session,
    this.errorKind,
    this.message,
    this.retryAfterSeconds,
  });

  factory LoginResult.ok(StoredSession session) =>
      LoginResult._(success: true, session: session);

  factory LoginResult.fail({
    required LoginErrorKind kind,
    required String message,
    int? retryAfterSeconds,
  }) =>
      LoginResult._(
        success: false,
        errorKind: kind,
        message: message,
        retryAfterSeconds: retryAfterSeconds,
      );
}

/// Result of background `/auth/me` verification.
enum MeCheckStatus { valid, revoked, transientFailure }

/// Repository encapsulating all authentication network operations.
class AuthRepository {
  final Dio _dio;
  final Dio _refreshDio;
  final TokenStorage storage;
  final String baseUrl;

  AuthRepository({
    required this.storage,
    this.baseUrl = 'https://api.bnxmail.com/api',
    Dio? dio,
    Dio? refreshDio,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 15),
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                extra: const {'withCredentials': kIsWeb},
              ),
            ),
        _refreshDio = refreshDio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                extra: const {'withCredentials': kIsWeb},
              ),
            );

  Dio get client => _dio;

  /// Installs [AuthInterceptor] once on the primary [Dio] client.
  void attachInterceptor({
    required Future<void> Function() onSessionExpired,
  }) {
    _dio.interceptors.removeWhere((i) => i is AuthInterceptor);
    _dio.interceptors.add(
      AuthInterceptor(
        dio: _dio,
        storage: storage,
        refreshTokens: refreshSession,
        onSessionExpired: onSessionExpired,
      ),
    );
  }

  /// Authenticates with email + password + device metadata and persists tokens.
  Future<LoginResult> login({
    required String email,
    required String password,
    String? tenantId,
  }) async {
    final deviceId = await storage.getOrCreateDeviceId();
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {
          'email': email.trim(),
          'password': password,
          'device_id': deviceId,
          'device_name': _deviceName(),
          'platform': _platformName(),
          'tenant_id': ?tenantId,
        },
      );

      final body = response.data ?? const {};
      final data = (body['data'] is Map<String, dynamic>)
          ? body['data'] as Map<String, dynamic>
          : body;

      final accessToken = _pickString(data, ['accessToken', 'access_token', 'token']);
      final refreshToken = _pickString(data, ['refreshToken', 'refresh_token']);
      if (accessToken == null || accessToken.isEmpty) {
        return LoginResult.fail(
          kind: LoginErrorKind.networkOrServer,
          message: 'Invalid server response.',
        );
      }

      final expiresIn = (data['expires_in'] ?? data['expiresIn']) as num?;
      final expiresAt = expiresIn != null
          ? DateTime.now().toUtc().add(Duration(seconds: expiresIn.toInt()))
          : DateTime.now().toUtc().add(const Duration(minutes: 15));

      final userMap = (data['user'] is Map<String, dynamic>)
          ? data['user'] as Map<String, dynamic>
          : data;

      final session = StoredSession(
        accessToken: accessToken,
        refreshToken: refreshToken ?? (kIsWeb ? '__cookie__' : null),
        accessTokenExpiresAt: expiresAt,
        userId: _pickString(userMap, ['id', 'user_id', '_id']),
        email: _pickString(userMap, ['email']) ?? email.trim(),
        activeTenantId: _pickString(userMap, ['tenant_id', 'tenantId']) ?? tenantId,
        deviceId: deviceId,
      );

      await storage.saveSession(session);
      await flushPendingRevocationIfAny();
      return LoginResult.ok(session);
    } on DioException catch (e) {
      return _mapLoginError(e);
    } catch (_) {
      return LoginResult.fail(
        kind: LoginErrorKind.networkOrServer,
        message: 'Unable to connect. Please try again.',
      );
    }
  }

  /// Performs a silent token refresh using a dedicated [Dio] instance
  /// (never intercepted by [AuthInterceptor]).
  Future<RefreshStatus> refreshSession() async {
    final current = await storage.readSession();
    if (!current.hasRefreshToken) return RefreshStatus.revoked;

    final deviceId = current.deviceId ?? await storage.getOrCreateDeviceId();

    try {
      final response = await _refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {
          if (!kIsWeb) 'refreshToken': current.refreshToken,
          if (!kIsWeb) 'refresh_token': current.refreshToken,
          'device_id': deviceId,
        },
      );

      final body = response.data ?? const {};
      final data = (body['data'] is Map<String, dynamic>)
          ? body['data'] as Map<String, dynamic>
          : body;

      final newAccess = _pickString(data, ['accessToken', 'access_token', 'token']);
      if (newAccess == null || newAccess.isEmpty) {
        return RefreshStatus.transientFailure;
      }

      final newRefresh =
          _pickString(data, ['refreshToken', 'refresh_token']) ??
          current.refreshToken!;
      final expiresIn = (data['expires_in'] ?? data['expiresIn']) as num?;
      final expiresAt = expiresIn != null
          ? DateTime.now().toUtc().add(Duration(seconds: expiresIn.toInt()))
          : DateTime.now().toUtc().add(const Duration(minutes: 15));

      await storage.saveRotatedTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
        accessTokenExpiresAt: expiresAt,
      );
      return RefreshStatus.success;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) {
        await storage.clearSession();
        return RefreshStatus.revoked;
      }
      return RefreshStatus.transientFailure;
    } catch (_) {
      return RefreshStatus.transientFailure;
    }
  }

  /// Validates the active session against `/users/me` (or `/auth/me`).
  Future<MeCheckStatus> verifyCurrentUser() async {
    try {
      await _dio.get<Map<String, dynamic>>('/users/me');
      return MeCheckStatus.valid;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) return MeCheckStatus.revoked;
      return MeCheckStatus.transientFailure;
    } catch (_) {
      return MeCheckStatus.transientFailure;
    }
  }

  /// Best-effort server revocation followed by guaranteed local teardown.
  Future<void> logout({bool allDevices = false}) async {
    final current = await storage.readSession();
    final deviceId = current.deviceId;
    final refreshToken = current.refreshToken;

    // 1. Best-effort server revocation with short timeout (never blocks offline logout)
    bool serverRevoked = false;
    if (current.hasRefreshToken || current.hasAccessToken) {
      try {
        await _refreshDio
            .post<void>(
              allDevices ? '/auth/logout-all' : '/auth/logout',
              data: {
                if (!kIsWeb && refreshToken != null) 'refreshToken': refreshToken,
                if (!kIsWeb && refreshToken != null) 'refresh_token': refreshToken,
                'device_id': ?deviceId,
              },
              options: Options(
                sendTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 4),
                headers: {
                  if (current.hasAccessToken)
                    'Authorization': 'Bearer ${current.accessToken}',
                },
              ),
            )
            .timeout(const Duration(seconds: 4));
        serverRevoked = true;
      } catch (_) {
        // Offline or timeout: record pending revocation for next online session.
        if (!kIsWeb && refreshToken != null) {
          await storage.setPendingRevocationToken(refreshToken);
        }
      }

      // 2. Best-effort push token dissociation
      if (deviceId != null && serverRevoked) {
        try {
          await _refreshDio
              .delete<void>('/devices/$deviceId/push-token')
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
      }
    }

    // 3. Always wipe local secure session immediately
    await storage.clearSession();
  }

  /// Flushes any queued offline-logout revocation once network returns.
  Future<void> flushPendingRevocationIfAny() async {
    final pending = await storage.getPendingRevocationToken();
    if (pending == null || pending.isEmpty) return;
    try {
      await _refreshDio.post<void>(
        '/auth/logout',
        data: {'refreshToken': pending, 'refresh_token': pending},
      ).timeout(const Duration(seconds: 4));
      await storage.setPendingRevocationToken(null);
    } catch (_) {}
  }

  LoginResult _mapLoginError(DioException e) {
    final code = e.response?.statusCode;
    switch (code) {
      case 401:
        // Generic message so we never leak whether an email exists.
        return LoginResult.fail(
          kind: LoginErrorKind.invalidCredentials,
          message: 'Invalid email or password.',
        );
      case 403:
        return LoginResult.fail(
          kind: LoginErrorKind.accountDisabledOrUnverified,
          message: 'Account is disabled or awaiting verification.',
        );
      case 423:
        return LoginResult.fail(
          kind: LoginErrorKind.accountLocked,
          message: 'Account is temporarily locked. Please reset your password or contact support.',
        );
      case 429:
        final retryHeader = e.response?.headers.value('retry-after');
        final retrySec = int.tryParse(retryHeader ?? '') ?? 60;
        return LoginResult.fail(
          kind: LoginErrorKind.rateLimited,
          message: 'Too many sign-in attempts. Try again in ${retrySec}s.',
          retryAfterSeconds: retrySec,
        );
      default:
        return LoginResult.fail(
          kind: LoginErrorKind.networkOrServer,
          message: 'Unable to reach authentication server. Check your connection.',
        );
    }
  }

  static String? _pickString(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = map[k]?.toString();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  static String _platformName() {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isWindows) return 'windows';
    if (Platform.isLinux) return 'linux';
    return 'unknown';
  }

  static String _deviceName() {
    if (kIsWeb) return 'Web Browser';
    try {
      return Platform.localHostname;
    } catch (_) {
      return _platformName();
    }
  }
}
