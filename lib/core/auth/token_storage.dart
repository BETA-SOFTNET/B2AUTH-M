import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Persisted token bundle and non-sensitive session metadata.
class StoredSession {
  final String? accessToken;
  final String? refreshToken;
  final DateTime? accessTokenExpiresAt;
  final String? userId;
  final String? email;
  final String? activeTenantId;
  final String? deviceId;

  const StoredSession({
    this.accessToken,
    this.refreshToken,
    this.accessTokenExpiresAt,
    this.userId,
    this.email,
    this.activeTenantId,
    this.deviceId,
  });

  bool get hasRefreshToken =>
      refreshToken != null && refreshToken!.trim().isNotEmpty;

  bool get hasAccessToken =>
      accessToken != null && accessToken!.trim().isNotEmpty;

  /// Returns true if the access token is missing or within [leeway] of expiry.
  bool isAccessTokenExpired({Duration leeway = const Duration(seconds: 60)}) {
    if (!hasAccessToken) return true;
    final exp = accessTokenExpiresAt ?? _extractJwtExpiry(accessToken!);
    if (exp == null) return false;
    return DateTime.now().toUtc().isAfter(exp.toUtc().subtract(leeway));
  }

  static DateTime? _extractJwtExpiry(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return null;
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is Map && payload['exp'] is num) {
        final expSec = (payload['exp'] as num).toInt();
        return DateTime.fromMillisecondsSinceEpoch(expSec * 1000, isUtc: true);
      }
    } catch (_) {}
    return null;
  }
}

/// Platform-agnostic interface for secure token persistence.
abstract class TokenStorage {
  /// Wipes leftover Keychain tokens on fresh iOS/macOS reinstall.
  Future<void> ensureCleanInstallState();

  /// Reads the current persisted session.
  Future<StoredSession> readSession();

  /// Persists tokens and metadata atomically.
  Future<void> saveSession(StoredSession session);

  /// Updates only the rotated token fields while preserving metadata.
  Future<void> saveRotatedTokens({
    required String accessToken,
    required String refreshToken,
    required DateTime? accessTokenExpiresAt,
  });

  /// Returns a stable per-device identifier (generated once and persisted).
  Future<String> getOrCreateDeviceId();

  /// Records or clears a pending refresh token revocation for offline logout.
  Future<void> setPendingRevocationToken(String? refreshToken);
  Future<String?> getPendingRevocationToken();

  /// Clears all active tokens and session metadata (preserving device_id).
  Future<void> clearSession();
}

/// Keys shared across platform implementations.
abstract final class _StorageKeys {
  static const accessToken = 'b2auth_access_token';
  static const refreshToken = 'b2auth_refresh_token';
  static const expiresAt = 'b2auth_access_token_expires_at';
  static const userId = 'b2auth_user_id';
  static const email = 'b2auth_user_email';
  static const tenantId = 'b2auth_active_tenant_id';
  static const deviceId = 'b2auth_device_id';
  static const pendingRevocation = 'b2auth_pending_revocation_token';
  static const firstLaunchFlag = 'b2auth_has_launched_before';
}

/// Mobile & Desktop implementation backed by platform Keystore / Keychain.
/// Falls back to an in-memory map if the platform plugin channel is unavailable
/// (e.g., inside headless widget tests).
class SecureTokenStorage implements TokenStorage {
  final FlutterSecureStorage _secure;
  final Future<SharedPreferences> Function() _prefsFactory;
  final Map<String, String> _memoryFallback = {};

  SecureTokenStorage({
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences> Function()? prefsFactory,
  })  : _secure = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
              mOptions: MacOsOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            ),
        _prefsFactory = prefsFactory ?? SharedPreferences.getInstance;

  @override
  Future<void> ensureCleanInstallState() async {
    try {
      final prefs = await _prefsFactory();
      final hasLaunched = prefs.getBool(_StorageKeys.firstLaunchFlag) ?? false;
      if (!hasLaunched) {
        // Only treat as a fresh install if no prior app session exists in
        // SharedPreferences; normal app updates keep existing Keychain tokens.
        final hasExistingPrefsSession =
            (prefs.getStringList('user_accounts')?.isNotEmpty ?? false) ||
            (prefs.getString('active_email')?.isNotEmpty ?? false) ||
            (prefs.getString('access_token')?.isNotEmpty ?? false);
        if (!hasExistingPrefsSession) {
          // iOS/macOS Keychain survives app uninstall; wipe stale tokens once.
          await clearSession();
          await _safeDelete(_StorageKeys.pendingRevocation);
        }
        await prefs.setBool(_StorageKeys.firstLaunchFlag, true);
      }
    } catch (e) {
      debugPrint('[TokenStorage] ensureCleanInstallState warning: $e');
    }
  }

  @override
  Future<StoredSession> readSession() async {
    final all = await _safeReadAll();
    final expRaw = all[_StorageKeys.expiresAt];
    return StoredSession(
      accessToken: all[_StorageKeys.accessToken],
      refreshToken: all[_StorageKeys.refreshToken],
      accessTokenExpiresAt:
          expRaw != null ? DateTime.tryParse(expRaw)?.toUtc() : null,
      userId: all[_StorageKeys.userId],
      email: all[_StorageKeys.email],
      activeTenantId: all[_StorageKeys.tenantId],
      deviceId: all[_StorageKeys.deviceId],
    );
  }

  @override
  Future<void> saveSession(StoredSession session) async {
    final cleanEmail = session.email?.trim().toLowerCase();
    await Future.wait([
      _writeOrDelete(_StorageKeys.accessToken, session.accessToken),
      _writeOrDelete(_StorageKeys.refreshToken, session.refreshToken),
      _writeOrDelete(
        _StorageKeys.expiresAt,
        session.accessTokenExpiresAt?.toUtc().toIso8601String(),
      ),
      _writeOrDelete(_StorageKeys.userId, session.userId),
      _writeOrDelete(_StorageKeys.email, session.email),
      _writeOrDelete(_StorageKeys.tenantId, session.activeTenantId),
      if (cleanEmail != null && cleanEmail.isNotEmpty)
        _writeOrDelete('b2auth_acct_refresh_$cleanEmail', session.refreshToken),
      if (cleanEmail != null && cleanEmail.isNotEmpty)
        _writeOrDelete('b2auth_acct_access_$cleanEmail', session.accessToken),
      if (session.deviceId != null)
        _safeWrite(_StorageKeys.deviceId, session.deviceId!),
    ]);
  }

  @override
  Future<void> saveRotatedTokens({
    required String accessToken,
    required String refreshToken,
    required DateTime? accessTokenExpiresAt,
  }) async {
    final activeEmail = (await _safeRead(_StorageKeys.email))?.trim().toLowerCase();
    await Future.wait([
      _safeWrite(_StorageKeys.accessToken, accessToken),
      _safeWrite(_StorageKeys.refreshToken, refreshToken),
      _writeOrDelete(
        _StorageKeys.expiresAt,
        accessTokenExpiresAt?.toUtc().toIso8601String(),
      ),
      if (activeEmail != null && activeEmail.isNotEmpty)
        _safeWrite('b2auth_acct_access_$activeEmail', accessToken),
      if (activeEmail != null && activeEmail.isNotEmpty)
        _safeWrite('b2auth_acct_refresh_$activeEmail', refreshToken),
    ]);
  }

  @override
  Future<String> getOrCreateDeviceId() async {
    final existing = await _safeRead(_StorageKeys.deviceId);
    if (existing != null && existing.isNotEmpty) return existing;
    final generated = const Uuid().v4();
    await _safeWrite(_StorageKeys.deviceId, generated);
    return generated;
  }

  @override
  Future<void> setPendingRevocationToken(String? refreshToken) =>
      _writeOrDelete(_StorageKeys.pendingRevocation, refreshToken);

  @override
  Future<String?> getPendingRevocationToken() =>
      _safeRead(_StorageKeys.pendingRevocation);

  @override
  Future<void> clearSession() async {
    await Future.wait([
      _safeDelete(_StorageKeys.accessToken),
      _safeDelete(_StorageKeys.refreshToken),
      _safeDelete(_StorageKeys.expiresAt),
      _safeDelete(_StorageKeys.userId),
      _safeDelete(_StorageKeys.email),
      _safeDelete(_StorageKeys.tenantId),
    ]);
  }

  Future<void> _writeOrDelete(String key, String? value) {
    if (value == null || value.isEmpty) {
      return _safeDelete(key);
    }
    return _safeWrite(key, value);
  }

  Future<void> _safeWrite(String key, String value) async {
    _memoryFallback[key] = value;
    try {
      await _secure.write(key: key, value: value);
    } on MissingPluginException {
      // Headless widget tests without platform channels
    }
  }

  Future<String?> _safeRead(String key) async {
    try {
      final val = await _secure.read(key: key);
      if (val != null) return val;
    } on MissingPluginException {
      // Headless widget tests without platform channels
    }
    return _memoryFallback[key];
  }

  Future<Map<String, String>> _safeReadAll() async {
    try {
      return await _secure.readAll();
    } on MissingPluginException {
      return Map<String, String>.from(_memoryFallback);
    }
  }

  Future<void> _safeDelete(String key) async {
    _memoryFallback.remove(key);
    try {
      await _secure.delete(key: key);
    } on MissingPluginException {
      // Headless widget tests without platform channels
    }
  }
}

/// Web implementation: NEVER persists refresh tokens in JS-accessible storage.
/// Refresh tokens are managed via HttpOnly; Secure; SameSite cookies by the
/// browser and backend. Short-lived access token stays in memory only.
class WebTokenStorage implements TokenStorage {
  final Future<SharedPreferences> Function() _prefsFactory;

  String? _inMemoryAccessToken;
  DateTime? _inMemoryExpiresAt;
  String? _pendingRevocation;

  WebTokenStorage({Future<SharedPreferences> Function()? prefsFactory})
      : _prefsFactory = prefsFactory ?? SharedPreferences.getInstance;

  @override
  Future<void> ensureCleanInstallState() async {
    // No Keychain on Web.
  }

  @override
  Future<StoredSession> readSession() async {
    final prefs = await _prefsFactory();
    return StoredSession(
      accessToken: _inMemoryAccessToken,
      // On Web, cookie-based refresh is indicated by userId/session marker.
      refreshToken: prefs.getString(_StorageKeys.userId) != null ? '__cookie__' : null,
      accessTokenExpiresAt: _inMemoryExpiresAt,
      userId: prefs.getString(_StorageKeys.userId),
      email: prefs.getString(_StorageKeys.email),
      activeTenantId: prefs.getString(_StorageKeys.tenantId),
      deviceId: prefs.getString(_StorageKeys.deviceId),
    );
  }

  @override
  Future<void> saveSession(StoredSession session) async {
    _inMemoryAccessToken = session.accessToken;
    _inMemoryExpiresAt = session.accessTokenExpiresAt;
    final prefs = await _prefsFactory();
    if (session.userId != null) {
      await prefs.setString(_StorageKeys.userId, session.userId!);
    }
    if (session.email != null) {
      await prefs.setString(_StorageKeys.email, session.email!);
    }
    if (session.activeTenantId != null) {
      await prefs.setString(_StorageKeys.tenantId, session.activeTenantId!);
    }
    if (session.deviceId != null) {
      await prefs.setString(_StorageKeys.deviceId, session.deviceId!);
    }
  }

  @override
  Future<void> saveRotatedTokens({
    required String accessToken,
    required String refreshToken,
    required DateTime? accessTokenExpiresAt,
  }) async {
    _inMemoryAccessToken = accessToken;
    _inMemoryExpiresAt = accessTokenExpiresAt;
  }

  @override
  Future<String> getOrCreateDeviceId() async {
    final prefs = await _prefsFactory();
    final existing = prefs.getString(_StorageKeys.deviceId);
    if (existing != null && existing.isNotEmpty) return existing;
    final generated = const Uuid().v4();
    await prefs.setString(_StorageKeys.deviceId, generated);
    return generated;
  }

  @override
  Future<void> setPendingRevocationToken(String? refreshToken) async {
    _pendingRevocation = refreshToken;
  }

  @override
  Future<String?> getPendingRevocationToken() async => _pendingRevocation;

  @override
  Future<void> clearSession() async {
    _inMemoryAccessToken = null;
    _inMemoryExpiresAt = null;
    final prefs = await _prefsFactory();
    await prefs.remove(_StorageKeys.userId);
    await prefs.remove(_StorageKeys.email);
    await prefs.remove(_StorageKeys.tenantId);
  }
}

/// Pure in-memory implementation for unit/widget tests.
class MemoryTokenStorage implements TokenStorage {
  StoredSession _session = const StoredSession();
  String? _pendingRevocation;
  bool firstLaunchCleaned = false;

  @override
  Future<void> ensureCleanInstallState() async {
    firstLaunchCleaned = true;
  }

  @override
  Future<StoredSession> readSession() async => _session;

  @override
  Future<void> saveSession(StoredSession session) async {
    _session = session;
  }

  @override
  Future<void> saveRotatedTokens({
    required String accessToken,
    required String refreshToken,
    required DateTime? accessTokenExpiresAt,
  }) async {
    _session = StoredSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      accessTokenExpiresAt: accessTokenExpiresAt,
      userId: _session.userId,
      email: _session.email,
      activeTenantId: _session.activeTenantId,
      deviceId: _session.deviceId,
    );
  }

  @override
  Future<String> getOrCreateDeviceId() async {
    if (_session.deviceId != null && _session.deviceId!.isNotEmpty) {
      return _session.deviceId!;
    }
    final id = const Uuid().v4();
    _session = StoredSession(
      accessToken: _session.accessToken,
      refreshToken: _session.refreshToken,
      accessTokenExpiresAt: _session.accessTokenExpiresAt,
      userId: _session.userId,
      email: _session.email,
      activeTenantId: _session.activeTenantId,
      deviceId: id,
    );
    return id;
  }

  @override
  Future<void> setPendingRevocationToken(String? refreshToken) async {
    _pendingRevocation = refreshToken;
  }

  @override
  Future<String?> getPendingRevocationToken() async => _pendingRevocation;

  @override
  Future<void> clearSession() async {
    _session = StoredSession(deviceId: _session.deviceId);
  }
}

/// Factory returning the appropriate [TokenStorage] for the current platform.
TokenStorage createPlatformTokenStorage() {
  if (kIsWeb) return WebTokenStorage();
  return SecureTokenStorage();
}
