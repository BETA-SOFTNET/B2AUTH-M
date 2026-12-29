/// Typed exception thrown by [BnxTwoFactorApiService] for non-2xx responses
/// or malformed payloads.
class BnxTwoFactorException implements Exception {
  final int statusCode;
  final String message;
  final String? errorCode;

  const BnxTwoFactorException({
    required this.statusCode,
    required this.message,
    this.errorCode,
  });

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;

  @override
  String toString() => 'BnxTwoFactorException($statusCode): $message';
}

/// Challenge details returned when `POST /api/auth/login` responds with
/// `data.status == "2FA_REQUIRED"`.
class BnxTwoFactorChallenge {
  final String tempToken;
  final String email;
  final String message;

  const BnxTwoFactorChallenge({
    required this.tempToken,
    required this.email,
    this.message = 'Two-factor authentication required',
  });
}

/// Authenticated login payload returned either directly from `POST /api/auth/login`
/// (when 2FA is disabled) or after 2FA verification (`POST /api/auth/login/2fa`
/// or `POST /api/auth/login/2fa/verify-otp`).
class BnxTwoFactorAuthResult {
  final String accessToken;
  final String refreshToken;
  final String email;
  final int? accessTokenExpiresIn;
  final int? refreshTokenExpiresIn;
  final Map<String, dynamic> userJson;
  final Map<String, dynamic> rawData;

  const BnxTwoFactorAuthResult({
    required this.accessToken,
    required this.refreshToken,
    required this.email,
    this.accessTokenExpiresIn,
    this.refreshTokenExpiresIn,
    this.userJson = const {},
    this.rawData = const {},
  });
}

/// Outcome of `POST /api/auth/login`.
///
/// Check [requires2fa]:
/// - `true`: navigate to `BnxTwoFactorLoginScreen` with [challenge].
/// - `false`: complete sign-in immediately with [authResult].
class BnxLoginOutcome {
  final bool requires2fa;
  final BnxTwoFactorChallenge? challenge;
  final BnxTwoFactorAuthResult? authResult;

  const BnxLoginOutcome._({
    required this.requires2fa,
    this.challenge,
    this.authResult,
  });

  factory BnxLoginOutcome.requiresTwoFactor(BnxTwoFactorChallenge challenge) {
    return BnxLoginOutcome._(
      requires2fa: true,
      challenge: challenge,
    );
  }

  factory BnxLoginOutcome.authenticated(BnxTwoFactorAuthResult result) {
    return BnxLoginOutcome._(
      requires2fa: false,
      authResult: result,
    );
  }
}

/// Response from `POST /api/users/2fa/setup`.
class BnxTwoFactorSetupData {
  final String secret;
  final String qrCodeUrl;
  final String otpauthUri;

  const BnxTwoFactorSetupData({
    required this.secret,
    required this.qrCodeUrl,
    required this.otpauthUri,
  });
}
