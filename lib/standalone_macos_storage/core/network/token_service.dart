import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/storage_account_model.dart';

/// Secure token & multi-account session persistence manager for the Storage suite.
/// Works out-of-the-box across macOS, Windows, Linux, Android, iOS, and Web.
/// Automatically resolves active BNX sessions and per-account tokens from local stores.
class TokenService {
  static const _kAccess = 'bnx_access_token';
  static const _kRefresh = 'bnx_refresh_token';
  static const _kEmail = 'bnx_user_email';
  static const _kName = 'bnx_user_name';
  static const _kAvatar = 'bnx_user_avatar';
  static const _kSavedAccountsRegistry = 'bnx_saved_accounts_registry';
  static const _kThemePreference = 'bnx_storage_theme';

  static String? cachedAccessToken;
  static String? cachedEmail;
  static String? cachedThemePreference;

  /// Optional host-app callback for resolving tokens stored in host memory.
  static Future<String?> Function(String? email)? externalTokenResolver;

  /// Optional host-app callback for resolving refresh tokens stored in host memory.
  static Future<String?> Function(String? email)? externalRefreshTokenResolver;

  @visibleForTesting
  static Directory? debugBaseDirOverride;

  static String? _pendingAccountEmailHint;
  static SharedPreferences? _cachedPrefs;

  /// Seeds an account email & optional access token synchronously before first build.
  static void seedSessionHint({String? email, String? accessToken}) {
    final cleanEmail = email?.trim().toLowerCase();
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      _pendingAccountEmailHint = cleanEmail;
      cachedEmail = cleanEmail;
      if (accessToken != null &&
          accessToken.isNotEmpty &&
          !isTokenExpired(accessToken)) {
        _memoryFallback['token_$cleanEmail'] = accessToken;
        _memoryFallback['active_email'] = cleanEmail;
        cachedAccessToken = accessToken;
      }
    } else if (accessToken != null &&
        accessToken.isNotEmpty &&
        !isTokenExpired(accessToken)) {
      cachedAccessToken = accessToken;
    }
  }

  /// Consumes any one-shot account hint provided by the opening page.
  static String? consumePendingAccountEmailHint() {
    final hint = _pendingAccountEmailHint;
    _pendingAccountEmailHint = null;
    return hint;
  }

  // ── Resilient Fallback Storage ───────────────────────────────────────────
  static final Map<String, String> _memoryFallback = {};
  static final Map<String, String> _storageOwnedKeys = {};
  static bool _fallbackLoaded = false;
  static DateTime? _lastFileLoadTime;

  static Future<SharedPreferences?> _getPrefs() async {
    if (_cachedPrefs != null) return _cachedPrefs;
    try {
      _cachedPrefs = await SharedPreferences.getInstance();
      return _cachedPrefs;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _readPrefString(String key) async {
    final prefs = await _getPrefs();
    if (prefs == null) return null;
    try {
      return prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>?> _readPrefStringList(String key) async {
    final prefs = await _getPrefs();
    if (prefs == null) return null;
    try {
      return prefs.getStringList(key);
    } catch (_) {
      return null;
    }
  }

  static Directory? _getBaseDir() {
    try {
      if (debugBaseDirOverride != null) {
        if (!debugBaseDirOverride!.existsSync()) {
          debugBaseDirOverride!.createSync(recursive: true);
        }
        return debugBaseDirOverride;
      }
      if (kIsWeb) return null;
      Directory? baseDir;
      if (Platform.isMacOS) {
        final home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) {
          baseDir = Directory(
            '$home/Library/Application Support/com.bnxmail.app',
          );
        }
      } else if (Platform.isLinux) {
        final home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) {
          baseDir = Directory('$home/.config/com.bnxmail.app');
        }
      } else if (Platform.isWindows) {
        final appData = Platform.environment['APPDATA'];
        if (appData != null && appData.isNotEmpty) {
          baseDir = Directory('$appData/com.bnxmail.app');
        }
      }
      baseDir ??= Directory('${Directory.systemTemp.path}/com.bnxmail.app');
      if (!baseDir.existsSync()) {
        baseDir.createSync(recursive: true);
      }
      return baseDir;
    } catch (_) {
      return null;
    }
  }

  static File? _resolveFallbackFile() {
    final baseDir = _getBaseDir();
    if (baseDir == null) return null;
    return File('${baseDir.path}/.bnx_storage_store.json');
  }

  static File? _resolveMainAppStoreFile() {
    final baseDir = _getBaseDir();
    if (baseDir == null) return null;
    return File('${baseDir.path}/.bnx_local_store.json');
  }

  static void _ensureFallbackLoaded({bool forceReload = false}) {
    final now = DateTime.now();
    if (_fallbackLoaded && !forceReload) {
      if (_lastFileLoadTime != null &&
          now.difference(_lastFileLoadTime!).inSeconds < 2) {
        return;
      }
    }
    _fallbackLoaded = true;
    _lastFileLoadTime = now;
    try {
      // 1. Read storage-specific store (.bnx_storage_store.json) first
      final file = _resolveFallbackFile();
      if (file != null && file.existsSync()) {
        final content = file.readAsStringSync();
        if (content.isNotEmpty) {
          final decoded = jsonDecode(content);
          if (decoded is Map) {
            decoded.forEach((k, v) {
              if (k != null && v != null) {
                final key = k.toString();
                final val = v.toString();
                _storageOwnedKeys[key] = val;
                _memoryFallback[key] = val;
              }
            });
          }
        }
      }

      // 2. Overlay main app store (.bnx_local_store.json) so active B2Auth sessions
      // and newly switched tokens always take precedence over stale storage entries.
      final mainFile = _resolveMainAppStoreFile();
      if (mainFile != null && mainFile.existsSync()) {
        final content = mainFile.readAsStringSync();
        if (content.isNotEmpty) {
          final decoded = jsonDecode(content);
          if (decoded is Map) {
            decoded.forEach((k, v) {
              if (k != null && v != null) {
                _memoryFallback[k.toString()] = v.toString();
              }
            });
          }
        }
      }
      _memoryFallback.remove(_kAvatar);
    } catch (_) {}
  }

  static void _persistFallback() {
    try {
      final file = _resolveFallbackFile();
      if (file != null) {
        file.writeAsStringSync(jsonEncode(_storageOwnedKeys), flush: true);
      }
    } catch (_) {}
  }

  static Future<void> _writeKey(String key, String value) async {
    _ensureFallbackLoaded();
    _memoryFallback[key] = value;
    _storageOwnedKeys[key] = value;
    _persistFallback();
  }

  static Future<String?> _readKey(String key) async {
    _ensureFallbackLoaded(forceReload: true);
    return _memoryFallback[key];
  }

  static Future<void> _deleteKey(String key) async {
    _ensureFallbackLoaded();
    _memoryFallback.remove(key);
    _storageOwnedKeys.remove(key);
    _persistFallback();
  }

  // ── Token Expiration Validation ──────────────────────────────────────────

  static String? getEmailFromToken(String? token) {
    if (token == null || token.isEmpty) return null;
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;
      var normalized = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      while (normalized.length % 4 != 0) {
        normalized += '=';
      }
      final decodedBytes = base64Decode(normalized);
      final payload = jsonDecode(utf8.decode(decodedBytes));
      if (payload is Map) {
        return (payload['sub'] ?? payload['email'] ?? payload['username'])
            ?.toString();
      }
    } catch (_) {}
    return null;
  }

  static bool isTokenExpired(String? token) {
    if (token == null || token.isEmpty || token.startsWith('offline_')) {
      return true;
    }
    try {
      final parts = token.split('.');
      if (parts.length < 2) return false;
      var normalized = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      while (normalized.length % 4 != 0) {
        normalized += '=';
      }
      final decodedBytes = base64Decode(normalized);
      final payload = jsonDecode(utf8.decode(decodedBytes));
      if (payload is Map && payload.containsKey('exp')) {
        final exp = int.tryParse(payload['exp'].toString());
        if (exp != null) {
          final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          return now >= exp;
        }
      }
    } catch (_) {}
    return false;
  }

  // ── Public Accessors with Multi-Account Awareness ────────────────────────

  static Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
    String? email,
  }) async {
    cachedAccessToken = accessToken;
    await _writeKey(_kAccess, accessToken);
    await _writeKey('access_token', accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _writeKey(_kRefresh, refreshToken);
    }
    if (email != null && email.isNotEmpty) {
      final clean = email.trim().toLowerCase();
      cachedEmail = clean;
      await _writeKey(_kEmail, clean);
      await _writeKey('active_email', clean);
      await _writeKey('token_$clean', accessToken);
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _writeKey('refresh_token_$clean', refreshToken);
      }
      final prefs = await _getPrefs();
      if (prefs != null) {
        try {
          await prefs.setString('token_$clean', accessToken);
          await prefs.setString('access_token', accessToken);
          await prefs.setString('active_email', clean);
          if (refreshToken != null && refreshToken.isNotEmpty) {
            await prefs.setString('refresh_token_$clean', refreshToken);
            await prefs.setString('refresh_token', refreshToken);
          }
        } catch (_) {}
      }
    } else {
      final prefs = await _getPrefs();
      if (prefs != null) {
        try {
          await prefs.setString('access_token', accessToken);
          if (refreshToken != null && refreshToken.isNotEmpty) {
            await prefs.setString('refresh_token', refreshToken);
          }
        } catch (_) {}
      }
    }
  }

  /// Resolves the valid access token for [forEmail] or active account.
  static Future<String?> getAccessToken([String? forEmail]) async {
    _ensureFallbackLoaded(forceReload: true);

    String? cleanEmail = forEmail?.trim().toLowerCase();
    if (cleanEmail == null || cleanEmail.isEmpty) {
      final prefEmail = await _readPrefString('active_email');
      final active = (prefEmail != null && prefEmail.trim().isNotEmpty)
          ? prefEmail
          : (_memoryFallback['active_email'] ?? _memoryFallback[_kEmail]);
      if (active != null && active.trim().isNotEmpty) {
        cleanEmail = active.trim().toLowerCase();
      }
    }

    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      // 1. Check host-app live resolver first (in-memory LocalStorageService / AuthNotifier)
      if (externalTokenResolver != null) {
        try {
          final hostTok = await externalTokenResolver!(cleanEmail);
          if (hostTok != null && !isTokenExpired(hostTok)) {
            return hostTok;
          }
        } catch (_) {}
      }

      // 2. Check SharedPreferences direct account token (used by Android/iOS/Web & AccountProvider)
      final prefTok = await _readPrefString('token_$cleanEmail');
      if (prefTok != null && !isTokenExpired(prefTok)) {
        return prefTok;
      }

      // 3. Check SharedPreferences 'user_accounts' JSON list from main app
      final prefAccounts = await _readPrefStringList('user_accounts');
      if (prefAccounts != null) {
        for (final raw in prefAccounts) {
          try {
            final item = jsonDecode(raw);
            if (item is Map) {
              final itemEmail = (item['email']?.toString() ?? '')
                  .trim()
                  .toLowerCase();
              if (itemEmail == cleanEmail) {
                final itemId = item['id']?.toString() ?? '';
                final candidates = <String?>[
                  item['token']?.toString(),
                  if (itemId.isNotEmpty)
                    await _readPrefString('account_token_$itemId'),
                  if (itemId.isNotEmpty) await _readPrefString('token_$itemId'),
                ];
                for (final candidate in candidates) {
                  if (candidate != null &&
                      candidate.isNotEmpty &&
                      !isTokenExpired(candidate)) {
                    return candidate;
                  }
                }
              }
            }
          } catch (_) {}
        }
      }

      // 4. Check direct fallback map token key
      final directKey = 'token_$cleanEmail';
      if (_memoryFallback.containsKey(directKey)) {
        final tok = _memoryFallback[directKey];
        if (!isTokenExpired(tok)) {
          return tok;
        }
      }

      // 5. Search bnx_saved_accounts_registry
      if (_memoryFallback.containsKey(_kSavedAccountsRegistry)) {
        try {
          final regRaw = _memoryFallback[_kSavedAccountsRegistry];
          if (regRaw != null && regRaw.isNotEmpty) {
            final regList = jsonDecode(regRaw);
            if (regList is List) {
              for (final item in regList) {
                if (item is Map) {
                  final itemEmail = (item['email']?.toString() ?? '')
                      .trim()
                      .toLowerCase();
                  final itemTok = item['accessToken']?.toString();
                  if (itemEmail == cleanEmail &&
                      itemTok != null &&
                      !isTokenExpired(itemTok)) {
                    return itemTok;
                  }
                }
              }
            }
          }
        } catch (_) {}
      }

      // 6. Search user settings key
      final settingsKey = 'bnx_user_settings_$cleanEmail';
      if (_memoryFallback.containsKey(settingsKey)) {
        try {
          final setRaw = _memoryFallback[settingsKey];
          if (setRaw != null && setRaw.isNotEmpty) {
            final setData = jsonDecode(setRaw);
            if (setData is Map) {
              final tok =
                  setData['accessToken']?.toString() ??
                  setData['token']?.toString();
              if (tok != null && !isTokenExpired(tok)) {
                return tok;
              }
            }
          }
        } catch (_) {}
      }

      // If a specific email was requested and not found above, don't bleed another account's token
      if (forEmail != null && forEmail.trim().isNotEmpty) {
        final prefAccess =
            await _readPrefString('access_token') ??
            await _readPrefString('auth_token');
        final prefActiveEmail = (await _readPrefString(
          'active_email',
        ))?.trim().toLowerCase();

        // 6a. Check if active_email matches cleanEmail across SharedPreferences or fallback stores
        final activeEmail =
            (prefActiveEmail != null && prefActiveEmail.isNotEmpty)
            ? prefActiveEmail
            : (await getUserEmail())?.trim().toLowerCase();
        if (activeEmail != null &&
            activeEmail.isNotEmpty &&
            activeEmail == cleanEmail) {
          for (final candidate in <String?>[
            prefAccess,
            _memoryFallback['access_token'],
            _memoryFallback[_kAccess],
            cachedAccessToken,
          ]) {
            if (candidate != null && !isTokenExpired(candidate)) {
              cachedAccessToken = candidate;
              return candidate;
            }
          }
        }

        // 6b. Check if default/cached token JWT subject matches cleanEmail
        for (final generalToken in <String?>[
          prefAccess,
          _memoryFallback['access_token'],
          _memoryFallback[_kAccess],
          cachedAccessToken,
        ]) {
          if (generalToken != null && !isTokenExpired(generalToken)) {
            final tokSub = getEmailFromToken(
              generalToken,
            )?.trim().toLowerCase();
            if (tokSub != null &&
                (tokSub == cleanEmail ||
                    tokSub.split('@').first == cleanEmail.split('@').first)) {
              cachedAccessToken = generalToken;
              return generalToken;
            }
          }
        }

        return null;
      }
    }

    // Default fallback: active token key (SharedPreferences -> fallback store -> cache)
    final prefAccess =
        await _readPrefString('access_token') ??
        await _readPrefString('auth_token');
    if (prefAccess != null && !isTokenExpired(prefAccess)) return prefAccess;

    if (externalTokenResolver != null) {
      try {
        final hostTok = await externalTokenResolver!(cleanEmail);
        if (hostTok != null && !isTokenExpired(hostTok)) return hostTok;
      } catch (_) {}
    }

    if (_memoryFallback.containsKey('access_token')) {
      final tok = _memoryFallback['access_token'];
      if (!isTokenExpired(tok)) return tok;
    }
    if (_memoryFallback.containsKey(_kAccess)) {
      final tok = _memoryFallback[_kAccess];
      if (!isTokenExpired(tok)) return tok;
    }

    if (cachedAccessToken != null && !isTokenExpired(cachedAccessToken)) {
      return cachedAccessToken;
    }
    return null;
  }

  static Future<String?> getRefreshToken([String? forEmail]) async {
    _ensureFallbackLoaded(forceReload: true);
    final cleanEmail = (forEmail != null && forEmail.trim().isNotEmpty)
        ? forEmail.trim().toLowerCase()
        : (await getUserEmail())?.trim().toLowerCase();

    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      final prefRefresh = await _readPrefString('refresh_token_$cleanEmail');
      if (prefRefresh != null && prefRefresh.isNotEmpty) return prefRefresh;

      final memPerAccount = _memoryFallback['refresh_token_$cleanEmail'];
      if (memPerAccount != null && memPerAccount.isNotEmpty) {
        return memPerAccount;
      }

      if (_memoryFallback.containsKey(_kSavedAccountsRegistry)) {
        try {
          final regList = jsonDecode(_memoryFallback[_kSavedAccountsRegistry]!);
          if (regList is List) {
            for (final item in regList) {
              if (item is Map) {
                final itemEmail = (item['email']?.toString() ?? '')
                    .trim()
                    .toLowerCase();
                final refTok = item['refreshToken']?.toString();
                if (itemEmail == cleanEmail &&
                    refTok != null &&
                    refTok.isNotEmpty) {
                  return refTok;
                }
              }
            }
          }
        } catch (_) {}
      }

      if (externalRefreshTokenResolver != null) {
        try {
          final hostRef = await externalRefreshTokenResolver!(cleanEmail);
          if (hostRef != null && hostRef.isNotEmpty) return hostRef;
        } catch (_) {}
      }
    }

    final activeRef =
        await _readPrefString('refresh_token') ?? await _readKey(_kRefresh);
    if (activeRef != null && activeRef.isNotEmpty) {
      if (cleanEmail == null || cleanEmail.isEmpty) return activeRef;
      final storedActiveEmail =
          (await _readPrefString('active_email') ??
                  await _readKey('active_email') ??
                  await _readKey(_kEmail) ??
                  '')
              .trim()
              .toLowerCase();
      if (storedActiveEmail.isEmpty || storedActiveEmail == cleanEmail) {
        return activeRef;
      }
    }
    return null;
  }

  static Future<void> saveUserEmail(String email) async {
    final clean = email.trim().toLowerCase();
    cachedEmail = clean;
    await _writeKey(_kEmail, clean);
    await _writeKey('active_email', clean);
    final prefs = await _getPrefs();
    if (prefs != null) {
      try {
        await prefs.setString('active_email', clean);
      } catch (_) {}
    }
  }

  static Future<String?> getUserEmail([String? forEmail]) async {
    if (forEmail != null && forEmail.trim().isNotEmpty) {
      return forEmail.trim().toLowerCase();
    }
    final prefEmail = await _readPrefString('active_email');
    if (prefEmail != null && prefEmail.trim().isNotEmpty) {
      return prefEmail.trim().toLowerCase();
    }
    final email = await _readKey('active_email') ?? await _readKey(_kEmail);
    if (email != null && email.trim().isNotEmpty) {
      return email.trim().toLowerCase();
    }
    return cachedEmail;
  }

  static String? get activeEmailSynchronous {
    _ensureFallbackLoaded();
    try {
      final prefEmail = _cachedPrefs?.getString('active_email');
      if (prefEmail != null && prefEmail.trim().isNotEmpty) {
        return prefEmail.trim().toLowerCase();
      }
    } catch (_) {}
    final active = _memoryFallback['active_email'] ?? _memoryFallback[_kEmail];
    if (active != null && active.trim().isNotEmpty) {
      return active.trim().toLowerCase();
    }
    return cachedEmail;
  }

  static String? getUserNameSynchronous([String? forEmail]) {
    _ensureFallbackLoaded();
    final cleanEmail = forEmail?.trim().toLowerCase();
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      final settingsKey = 'bnx_user_settings_$cleanEmail';
      if (_memoryFallback.containsKey(settingsKey)) {
        try {
          final setData = jsonDecode(_memoryFallback[settingsKey]!);
          if (setData is Map) {
            final name =
                setData['name']?.toString() ??
                setData['fullName']?.toString() ??
                setData['displayName']?.toString();
            if (name != null && name.isNotEmpty) return name;
          }
        } catch (_) {}
      }
    }
    final name = _memoryFallback[_kName];
    if (name != null && name.isNotEmpty) return name;
    return null;
  }

  static Future<void> saveUserName(String name) async =>
      _writeKey(_kName, name);

  static Future<String?> getUserName([String? forEmail]) async {
    _ensureFallbackLoaded();
    final cleanEmail = forEmail?.trim().toLowerCase();
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      final settingsKey = 'bnx_user_settings_$cleanEmail';
      if (_memoryFallback.containsKey(settingsKey)) {
        try {
          final setData = jsonDecode(_memoryFallback[settingsKey]!);
          if (setData is Map) {
            final name =
                setData['name']?.toString() ??
                setData['fullName']?.toString() ??
                setData['displayName']?.toString();
            if (name != null && name.isNotEmpty) return name;
          }
        } catch (_) {}
      }
    }
    final name = await _readKey(_kName);
    if (name != null && name.isNotEmpty) return name;
    return null;
  }

  static Future<void> saveUserAvatar(
    String avatarUrl, [
    String? forEmail,
  ]) async {
    final cleanEmail = forEmail?.trim().toLowerCase();
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      if (avatarUrl.isNotEmpty) {
        await _writeKey('bnx_user_avatar_$cleanEmail', avatarUrl);
      } else {
        await _deleteKey('bnx_user_avatar_$cleanEmail');
      }
    }
    await _deleteKey(_kAvatar);
  }

  static Future<String?> getUserAvatar([String? forEmail]) async {
    _ensureFallbackLoaded();
    final cleanEmail = forEmail?.trim().toLowerCase();
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      final key = 'bnx_user_avatar_$cleanEmail';
      if (_memoryFallback.containsKey(key)) {
        final val = _memoryFallback[key];
        return (val != null && val.isNotEmpty) ? val : null;
      }
      return null;
    }
    return null;
  }

  /// Lists all logged in accounts stored in the local registry
  static Future<List<StorageAccountModel>> getSavedAccounts() async {
    _ensureFallbackLoaded(forceReload: true);
    final List<StorageAccountModel> accounts = [];
    final seenEmails = <String>{};

    if (_memoryFallback.containsKey(_kSavedAccountsRegistry)) {
      try {
        final regRaw = _memoryFallback[_kSavedAccountsRegistry];
        if (regRaw != null && regRaw.isNotEmpty) {
          final regList = jsonDecode(regRaw);
          if (regList is List) {
            for (final item in regList) {
              if (item is Map) {
                final email = (item['email']?.toString() ?? '').trim();
                if (email.isNotEmpty &&
                    !seenEmails.contains(email.toLowerCase())) {
                  seenEmails.add(email.toLowerCase());
                  final name =
                      item['name']?.toString() ?? email.split('@').first;
                  final avatar = item['avatarUrl']?.toString();
                  accounts.add(
                    StorageAccountModel(
                      id: email,
                      name: name,
                      email: email,
                      avatarUrl: (avatar != null && avatar.isNotEmpty)
                          ? avatar
                          : null,
                    ),
                  );
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    final prefAccounts = await _readPrefStringList('user_accounts');
    if (prefAccounts != null) {
      for (final raw in prefAccounts) {
        try {
          final item = jsonDecode(raw);
          if (item is Map) {
            final email = (item['email']?.toString() ?? '').trim();
            if (email.isNotEmpty && !seenEmails.contains(email.toLowerCase())) {
              seenEmails.add(email.toLowerCase());
              final disp = item['displayName']?.toString();
              final rawName = item['name']?.toString();
              final name = (disp != null && disp.isNotEmpty)
                  ? disp
                  : ((rawName != null && rawName.isNotEmpty)
                        ? rawName
                        : email.split('@').first);
              final avatar = item['avatarUrl']?.toString();
              accounts.add(
                StorageAccountModel(
                  id: email,
                  name: name,
                  email: email,
                  avatarUrl: (avatar != null && avatar.isNotEmpty)
                      ? avatar
                      : null,
                ),
              );
            }
          }
        } catch (_) {}
      }
    }

    if (accounts.isEmpty) {
      final activeEmail = await getUserEmail();
      if (activeEmail != null && activeEmail.isNotEmpty) {
        accounts.add(
          StorageAccountModel(
            id: activeEmail,
            name:
                await getUserName(activeEmail) ?? activeEmail.split('@').first,
            email: activeEmail,
            avatarUrl: await getUserAvatar(activeEmail),
          ),
        );
      }
    }

    return accounts;
  }

  /// Switches active session to [email] and persists it
  static Future<void> switchActiveAccount(String email) async {
    final clean = email.trim().toLowerCase();
    cachedEmail = clean;
    await _writeKey('active_email', clean);
    await _writeKey(_kEmail, clean);

    final tok = await getAccessToken(clean);
    if (tok != null && tok.isNotEmpty) {
      cachedAccessToken = tok;
      await _writeKey('access_token', tok);
      await _writeKey(_kAccess, tok);
    }

    final prefs = await _getPrefs();
    if (prefs != null) {
      try {
        await prefs.setString('active_email', clean);
        if (tok != null && tok.isNotEmpty) {
          await prefs.setString('access_token', tok);
        }
      } catch (_) {}
    }
  }

  static Future<void> saveThemePreference(String theme) async {
    cachedThemePreference = theme;
    await _writeKey(_kThemePreference, theme);
  }

  static Future<String> getThemePreference() async {
    final cached = cachedThemePreference;
    if (cached == 'Light' || cached == 'Dark' || cached == 'System') {
      return cached!;
    }
    final val = await _readKey(_kThemePreference);
    if (val == 'Light' || val == 'Dark' || val == 'System') {
      cachedThemePreference = val;
      return val!;
    }
    return 'System';
  }

  static Future<void> clearAll() async {
    cachedAccessToken = null;
    cachedEmail = null;
    await _deleteKey(_kAccess);
    await _deleteKey(_kRefresh);
    await _deleteKey(_kEmail);
    await _deleteKey(_kName);
    await _deleteKey(_kAvatar);
  }
}
