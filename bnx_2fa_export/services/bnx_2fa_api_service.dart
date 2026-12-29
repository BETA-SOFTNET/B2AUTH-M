import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/bnx_2fa_models.dart';

/// Self-contained API service for BNX Mail Two-Factor Authentication (2FA).
///
/// Endpoints implemented:
/// - `POST /api/auth/login` (detects `2FA_REQUIRED` + `tempToken` vs direct login)
/// - `POST /api/auth/login/2fa` (verifies 6-digit TOTP or backup recovery code)
/// - `POST /api/auth/login/2fa/send-otp` (sends email recovery OTP)
/// - `POST /api/auth/login/2fa/verify-otp` (verifies email recovery OTP)
/// - `POST /api/users/2fa/setup`, `/verify`, `/disable`, `/enable` (authenticated management)
class BnxTwoFactorApiService {
  final String baseUrl;
  final Duration timeout;
  final http.Client Function()? clientFactory;

  const BnxTwoFactorApiService({
    this.baseUrl = 'https://api.bnxmail.com',
    this.timeout = const Duration(seconds: 15),
    this.clientFactory,
  });

  String get _cleanBase => baseUrl.replaceAll(RegExp(r'/+$'), '');

  /// Step 1: Authenticates credentials via `POST /api/auth/login`.
  ///
  /// Returns [BnxLoginOutcome.requiresTwoFactor] when 2FA is enabled on the
  /// account (`status == "2FA_REQUIRED"` with `tempToken`), or
  /// [BnxLoginOutcome.authenticated] when 2FA is not enabled.
  Future<BnxLoginOutcome> login({
    required String email,
    required String password,
  }) async {
    final res = await _post(
      '/api/auth/login',
      body: {'email': email.trim(), 'password': password},
    );
    final data = _extractDataMap(res);
    final status = data['status']?.toString().toUpperCase();
    final tempToken = data['tempToken']?.toString() ?? '';

    if (status == '2FA_REQUIRED' ||
        data['twoFactorRequired'] == true ||
        data['requires2fa'] == true) {
      if (tempToken.isEmpty) {
        throw const BnxTwoFactorException(
          statusCode: 400,
          message: 'Missing 2FA session token from server',
        );
      }
      return BnxLoginOutcome.requiresTwoFactor(
        BnxTwoFactorChallenge(
          tempToken: tempToken,
          email: email.trim(),
          message:
              res['message']?.toString() ?? 'Two-factor authentication required',
        ),
      );
    }

    return BnxLoginOutcome.authenticated(_parseAuthResult(data, email.trim()));
  }

  /// Step 2A: Verifies a 6-digit authenticator TOTP code or backup recovery
  /// code (`XXXX-XXXX`) via `POST /api/auth/login/2fa`.
  Future<BnxTwoFactorAuthResult> verifyLogin2fa({
    required String tempToken,
    required String code,
    required String email,
  }) async {
    final res = await _post(
      '/api/auth/login/2fa',
      body: {'tempToken': tempToken, 'code': code.trim()},
    );
    return _parseAuthResult(_extractDataMap(res), email.trim());
  }

  /// Step 2B: Sends a recovery OTP to the account's email when the user does
  /// not have their authenticator device or backup recovery codes
  /// (`POST /api/auth/login/2fa/send-otp`).
  Future<String> send2faRecoveryOtp({required String tempToken}) async {
    final res = await _post(
      '/api/auth/login/2fa/send-otp',
      body: {'tempToken': tempToken},
    );
    return res['message']?.toString() ?? 'Recovery code sent to your email';
  }

  /// Step 2C: Verifies the email recovery OTP and completes login
  /// (`POST /api/auth/login/2fa/verify-otp`).
  Future<BnxTwoFactorAuthResult> verify2faRecoveryOtp({
    required String tempToken,
    required String otp,
    required String email,
  }) async {
    final res = await _post(
      '/api/auth/login/2fa/verify-otp',
      body: {'tempToken': tempToken, 'otp': otp.trim()},
    );
    return _parseAuthResult(_extractDataMap(res), email.trim());
  }

  // ---------------------------------------------------------------------------
  // Optional Authenticated 2FA Management APIs (Settings / Security Screen)
  // ---------------------------------------------------------------------------

  /// `POST /api/users/2fa/setup`
  Future<BnxTwoFactorSetupData> initiateSetup({
    required String accessToken,
    bool refresh = false,
  }) async {
    final path = refresh ? '/api/users/2fa/setup?refresh=true' : '/api/users/2fa/setup';
    final res = await _post(path, accessToken: accessToken);
    final data = _extractDataMap(res);
    return BnxTwoFactorSetupData(
      secret: data['secret']?.toString() ?? '',
      qrCodeUrl: data['qrCodeUrl']?.toString() ?? '',
      otpauthUri: data['otpauthUri']?.toString() ?? '',
    );
  }

  /// `POST /api/users/2fa/verify` — returns generated backup recovery codes.
  Future<List<String>> verifyAndEnable2fa({
    required String accessToken,
    required String code,
  }) async {
    final res = await _post(
      '/api/users/2fa/verify',
      accessToken: accessToken,
      body: {'code': code.trim()},
    );
    final data = _extractDataMap(res);
    final rawCodes = data['recoveryCodes'];
    if (rawCodes is List) {
      return rawCodes.map((e) => e.toString()).toList();
    }
    return const [];
  }

  /// `POST /api/users/2fa/disable` — pass either `password` or `code`.
  Future<void> disable2fa({
    required String accessToken,
    String? password,
    String? code,
  }) async {
    final body = <String, dynamic>{};
    if (code != null && code.trim().isNotEmpty) {
      body['code'] = code.trim();
    } else if (password != null && password.trim().isNotEmpty) {
      body['password'] = password.trim();
    }
    await _post('/api/users/2fa/disable', accessToken: accessToken, body: body);
  }

  /// `POST /api/users/2fa/enable`
  Future<void> reEnable2fa({required String accessToken}) async {
    await _post('/api/users/2fa/enable', accessToken: accessToken);
  }

  // ---------------------------------------------------------------------------
  // Internal HTTP Helpers
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _post(
    String path, {
    String? accessToken,
    Map<String, dynamic>? body,
  }) async {
    final client = clientFactory != null ? clientFactory!() : http.Client();
    try {
      final uri = Uri.parse('$_cleanBase$path');
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (accessToken != null && accessToken.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      };
      final response = await client
          .post(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          )
          .timeout(timeout);

      Map<String, dynamic> decoded = {};
      if (response.body.isNotEmpty) {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] == false) {
        throw BnxTwoFactorException(
          statusCode: response.statusCode,
          errorCode: decoded['errorCode']?.toString(),
          message:
              decoded['message']?.toString() ??
              'Request failed (${response.statusCode})',
        );
      }

      return decoded;
    } on TimeoutException {
      throw const BnxTwoFactorException(
        statusCode: 408,
        message: 'Request timed out. Please check your internet connection.',
      );
    } finally {
      client.close();
    }
  }

  Map<String, dynamic> _extractDataMap(Map<String, dynamic> res) {
    final d = res['data'];
    if (d is Map<String, dynamic>) return d;
    if (d is Map) return Map<String, dynamic>.from(d);
    return res;
  }

  BnxTwoFactorAuthResult _parseAuthResult(
    Map<String, dynamic> data,
    String fallbackEmail,
  ) {
    final accessToken =
        (data['accessToken'] ??
                data['token'] ??
                data['jwt'] ??
                data['access_token'])
            ?.toString() ??
        '';
    final refreshToken =
        (data['refreshToken'] ?? data['refresh_token'])?.toString() ?? '';

    if (accessToken.isEmpty) {
      throw const BnxTwoFactorException(
        statusCode: 401,
        message: 'Invalid credentials or missing access token',
      );
    }

    final userJson =
        data['user'] is Map
            ? Map<String, dynamic>.from(data['user'] as Map)
            : data;
    final resolvedEmail =
        (userJson['email']?.toString().trim().isNotEmpty == true)
            ? userJson['email'].toString().trim().toLowerCase()
            : fallbackEmail.toLowerCase();

    return BnxTwoFactorAuthResult(
      accessToken: accessToken,
      refreshToken: refreshToken,
      email: resolvedEmail,
      accessTokenExpiresIn: (data['accessTokenExpiresIn'] as num?)?.toInt(),
      refreshTokenExpiresIn: (data['refreshTokenExpiresIn'] as num?)?.toInt(),
      userJson: userJson,
      rawData: data,
    );
  }
}
