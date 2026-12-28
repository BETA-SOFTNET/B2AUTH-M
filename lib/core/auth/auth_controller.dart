import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/local_storage_service.dart';
import 'auth_interceptor.dart';
import 'auth_repository.dart';
import 'auth_state.dart';
import 'token_storage.dart';

/// Riverpod provider for platform-appropriate [TokenStorage].
final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => createPlatformTokenStorage(),
);

/// Riverpod provider for [AuthRepository] with [AuthInterceptor] wired.
final Provider<AuthRepository> authRepositoryProvider = Provider<AuthRepository>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  final repo = AuthRepository(storage: storage);
  repo.attachInterceptor(
    onSessionExpired: () =>
        ref.read(authControllerProvider.notifier).handleSessionExpired(),
  );
  return repo;
});

/// Global persistent authentication state controller.
final StateNotifierProvider<AuthController, AuthSessionState>
    authControllerProvider =
    StateNotifierProvider<AuthController, AuthSessionState>((ref) {
      final storage = ref.watch(tokenStorageProvider);
      final repo = ref.watch(authRepositoryProvider);
      return AuthController(storage: storage, repository: repo);
    });

/// Manages Cold Start ("Stay Signed In"), Sign-In, Silent Refresh, and Sign-Out.
class AuthController extends StateNotifier<AuthSessionState> {
  final TokenStorage storage;
  final AuthRepository repository;
  Future<AuthSessionState>? _bootstrapFuture;
  Completer<String?>? _singleFlightRefreshCompleter;

  AuthController({
    required this.storage,
    required this.repository,
  }) : super(const AuthSessionState());

  /// Cold-start / App Restart gate. Single-flight so repeated calls share work.
  Future<AuthSessionState> bootstrap() {
    return _bootstrapFuture ??= _runBootstrap().whenComplete(() {
      _bootstrapFuture = null;
    });
  }

  Future<void> _syncSessionToLegacyCaches(StoredSession session) async {
    final token = session.accessToken;
    final cleanEmail = session.email?.trim().toLowerCase();
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      await LocalStorageService.setString('active_email', cleanEmail);
    }
    if (token != null && token.isNotEmpty) {
      await LocalStorageService.setString('access_token', token);
      if (cleanEmail != null && cleanEmail.isNotEmpty) {
        await LocalStorageService.setString('token_$cleanEmail', token);
      }
    }
  }

  /// Single-flight silent refresh usable by non-Dio HTTP clients (`ApiClient`).
  /// Returns the new access token on success, or `null` on transient failure
  /// (keeping the user signed in) or revocation.
  Future<String?> refreshAccessTokenSingleFlight() async {
    final existing = _singleFlightRefreshCompleter;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<String?>();
    _singleFlightRefreshCompleter = completer;

    try {
      final outcome = await repository.refreshSession();
      if (outcome == RefreshStatus.success) {
        final refreshed = await storage.readSession();
        await _syncSessionToLegacyCaches(refreshed);
        state = AuthSessionState(
          status: AuthStatus.authenticated,
          userId: refreshed.userId,
          email: refreshed.email,
          activeTenantId: refreshed.activeTenantId,
          deviceId: refreshed.deviceId,
        );
        completer.complete(refreshed.accessToken);
        return refreshed.accessToken;
      }
      if (outcome == RefreshStatus.revoked) {
        await handleSessionExpired();
      }
      completer.complete(null);
      return null;
    } catch (_) {
      completer.complete(null);
      return null;
    } finally {
      if (identical(_singleFlightRefreshCompleter, completer)) {
        _singleFlightRefreshCompleter = null;
      }
    }
  }

  Future<AuthSessionState> _runBootstrap() async {
    await storage.ensureCleanInstallState();
    final session = await storage.readSession();

    if (!session.hasRefreshToken) {
      // Fallback: if user accounts exist in LocalStorageService with an access token,
      // stay signed in until explicit manual Sign Out.
      final accounts = LocalStorageService.getAccounts();
      if (accounts.isNotEmpty) {
        final selectedId = LocalStorageService.getSelectedAccountId();
        final active = accounts.firstWhere(
          (a) => a.id == selectedId,
          orElse: () => accounts.firstWhere((a) => a.isPrimary, orElse: () => accounts.first),
        );
        final tok = active.token ??
            LocalStorageService.getAccountToken(active.id) ??
            LocalStorageService.getString('token_${active.email.toLowerCase()}') ??
            LocalStorageService.getString('access_token');
        if (tok != null && tok.isNotEmpty) {
          state = AuthSessionState(
            status: AuthStatus.authenticated,
            userId: active.id,
            email: active.email,
            activeTenantId: active.isBusiness ? 'BUSINESS' : 'PERSONAL',
            deviceId: session.deviceId,
          );
          return state;
        }
      }

      state = AuthSessionState(
        status: AuthStatus.unauthenticated,
        deviceId: session.deviceId,
      );
      return state;
    }

    // Access token still valid: enter app optimistically, validate in background
    if (!session.isAccessTokenExpired()) {
      await _syncSessionToLegacyCaches(session);
      state = AuthSessionState(
        status: AuthStatus.authenticated,
        userId: session.userId,
        email: session.email,
        activeTenantId: session.activeTenantId,
        deviceId: session.deviceId,
      );
      unawaited(_validateInBackground());
      return state;
    }

    // Access token expired, refresh token present: attempt single silent refresh
    final refreshOutcome = await repository.refreshSession();
    switch (refreshOutcome) {
      case RefreshStatus.success:
        final refreshed = await storage.readSession();
        await _syncSessionToLegacyCaches(refreshed);
        state = AuthSessionState(
          status: AuthStatus.authenticated,
          userId: refreshed.userId,
          email: refreshed.email,
          activeTenantId: refreshed.activeTenantId,
          deviceId: refreshed.deviceId,
        );
        unawaited(repository.flushPendingRevocationIfAny());
        return state;

      case RefreshStatus.transientFailure:
        // Network/timeout/5xx: keep user signed in (degraded offline mode)
        await _syncSessionToLegacyCaches(session);
        state = AuthSessionState(
          status: AuthStatus.authenticatedOffline,
          userId: session.userId,
          email: session.email,
          activeTenantId: session.activeTenantId,
          deviceId: session.deviceId,
        );
        return state;

      case RefreshStatus.revoked:
        await storage.clearSession();
        state = AuthSessionState(
          status: AuthStatus.sessionExpired,
          deviceId: session.deviceId,
          errorMessage: 'Session expired, please sign in again.',
        );
        return state;
    }
  }

  Future<void> _validateInBackground() async {
    await repository.flushPendingRevocationIfAny();
    final meStatus = await repository.verifyCurrentUser();
    if (!mounted) return;
    if (meStatus == MeCheckStatus.revoked) {
      // Double-check via refresh before kicking user out
      final refreshOutcome = await repository.refreshSession();
      if (refreshOutcome == RefreshStatus.revoked) {
        await handleSessionExpired();
      }
    }
  }

  /// Signs in via [AuthRepository.login] and updates global [AuthSessionState].
  Future<LoginResult> signIn({
    required String email,
    required String password,
    String? tenantId,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true, clearRetryAfter: true);
    final result = await repository.login(
      email: email,
      password: password,
      tenantId: tenantId,
    );

    if (result.success && result.session != null) {
      final s = result.session!;
      state = AuthSessionState(
        status: AuthStatus.authenticated,
        userId: s.userId,
        email: s.email,
        activeTenantId: s.activeTenantId,
        deviceId: s.deviceId,
        isBusy: false,
      );
    } else {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: result.message,
        retryAfterSeconds: result.retryAfterSeconds,
        isBusy: false,
      );
    }
    return result;
  }

  /// Bridges an external login flow (e.g. 2FA verification) into [TokenStorage].
  Future<void> recordAuthenticatedSession({
    required String accessToken,
    String? refreshToken,
    DateTime? accessTokenExpiresAt,
    String? userId,
    String? email,
    String? activeTenantId,
  }) async {
    final deviceId = await storage.getOrCreateDeviceId();
    final session = StoredSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      accessTokenExpiresAt: accessTokenExpiresAt,
      userId: userId,
      email: email,
      activeTenantId: activeTenantId,
      deviceId: deviceId,
    );
    await storage.saveSession(session);
    state = AuthSessionState(
      status: AuthStatus.authenticated,
      userId: userId,
      email: email,
      activeTenantId: activeTenantId,
      deviceId: deviceId,
    );
  }

  /// Manual Sign-Out: best-effort server revocation + guaranteed local wipe.
  Future<void> signOut({
    bool allDevices = false,
    Future<void> Function()? onClearLocalCaches,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    await repository.logout(allDevices: allDevices);
    if (onClearLocalCaches != null) {
      await onClearLocalCaches();
    }
    state = AuthSessionState(
      status: AuthStatus.unauthenticated,
      deviceId: state.deviceId,
      isBusy: false,
    );
  }

  /// Called when the server explicitly revokes/rejects the refresh token.
  Future<void> handleSessionExpired() async {
    await storage.clearSession();
    state = AuthSessionState(
      status: AuthStatus.sessionExpired,
      deviceId: state.deviceId,
      errorMessage: 'Session expired, please sign in again.',
    );
  }
}
