/// Authentication lifecycle states for persistent session management.
enum AuthStatus {
  /// Initial cold-start state while [TokenStorage] is being inspected.
  unknown,

  /// No active session exists; user must sign in.
  unauthenticated,

  /// Valid session exists (verified or optimistically restored).
  authenticated,

  /// Refresh token exists, but cold-start refresh failed due to offline/5xx.
  /// User remains signed in locally in degraded mode until connectivity returns.
  authenticatedOffline,

  /// Server explicitly revoked/rejected the refresh token (401/403).
  /// Local tokens are wiped and user is routed to login with a calm notice.
  sessionExpired,
}

/// Immutable authentication state exposed by [AuthController].
class AuthSessionState {
  final AuthStatus status;
  final String? userId;
  final String? email;
  final String? activeTenantId;
  final String? deviceId;
  final String? errorMessage;
  final int? retryAfterSeconds;
  final bool isBusy;

  const AuthSessionState({
    this.status = AuthStatus.unknown,
    this.userId,
    this.email,
    this.activeTenantId,
    this.deviceId,
    this.errorMessage,
    this.retryAfterSeconds,
    this.isBusy = false,
  });

  bool get isSignedIn =>
      status == AuthStatus.authenticated ||
      status == AuthStatus.authenticatedOffline;

  bool get isOfflineDegraded => status == AuthStatus.authenticatedOffline;

  AuthSessionState copyWith({
    AuthStatus? status,
    String? userId,
    String? email,
    String? activeTenantId,
    String? deviceId,
    String? errorMessage,
    bool clearError = false,
    int? retryAfterSeconds,
    bool clearRetryAfter = false,
    bool? isBusy,
  }) {
    return AuthSessionState(
      status: status ?? this.status,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      activeTenantId: activeTenantId ?? this.activeTenantId,
      deviceId: deviceId ?? this.deviceId,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      retryAfterSeconds: clearRetryAfter
          ? null
          : (retryAfterSeconds ?? this.retryAfterSeconds),
      isBusy: isBusy ?? this.isBusy,
    );
  }
}
