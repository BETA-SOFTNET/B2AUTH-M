/// Typed exception thrown by [ApiClient] for all non-2xx HTTP responses
/// and network/timeout failures.
class ApiException implements Exception {
  final int statusCode;
  final String message;

  const ApiException({required this.statusCode, required this.message});

  /// Whether this exception represents an expired / invalid token.
  bool get isAuthError => statusCode == 401;

  /// Whether this exception represents a missing / stale resource (e.g. "Email with UID X not found").
  bool get isNotFound =>
      statusCode == 404 ||
      message.toLowerCase().contains('not found') ||
      message.toLowerCase().contains('does not exist');

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Thrown when `POST /api/auth/login` requires a 2FA challenge (`2FA_REQUIRED`).
class TwoFactorRequiredException extends ApiException {
  final String tempToken;
  final String email;

  const TwoFactorRequiredException({
    required this.tempToken,
    required this.email,
    super.message = 'Two-factor authentication required',
  }) : super(statusCode: 200);
}
