import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:b2auth/core/auth/auth_controller.dart';
import 'package:b2auth/core/auth/auth_repository.dart';
import 'package:b2auth/core/auth/auth_state.dart';
import 'package:b2auth/core/auth/token_storage.dart';
import 'package:b2auth/core/models/user_account.dart';
import 'package:b2auth/core/network/api_client.dart' as core_api;
import 'package:b2auth/core/network/connectivity_checker.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/providers/settings_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/macos/screens/macos_settings_view.dart';
import 'package:b2auth/manage_account_api_bundle/core/network/token_service.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';
import 'package:b2auth/screens/splash_screen.dart';

class _MockAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _MockAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

class _FakeSecureStorage extends FlutterSecureStorage {
  final Map<String, String> store = {};

  _FakeSecureStorage() : super();

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      store.remove(key);
    } else {
      store[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      store[key];

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      Map<String, String>.from(store);

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    store.remove(key);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.clearAllData();
  });

  test('Cold start with valid access & refresh token restores authenticated state optimistically', () async {
    final storage = MemoryTokenStorage();
    await storage.saveSession(
      StoredSession(
        accessToken: 'valid_access',
        refreshToken: 'valid_refresh',
        accessTokenExpiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
        userId: 'u1',
        email: 'user@bnxmail.com',
        deviceId: 'dev-1',
      ),
    );

    final dio = Dio(BaseOptions(baseUrl: 'https://api.bnxmail.com/api'));
    dio.httpClientAdapter = _MockAdapter((opts) async {
      if (opts.path == '/users/me') {
        return _jsonBody({'success': true, 'email': 'user@bnxmail.com'}, 200);
      }
      return _jsonBody({}, 404);
    });

    final repo = AuthRepository(storage: storage, dio: dio, refreshDio: dio);
    final controller = AuthController(storage: storage, repository: repo);

    final result = await controller.bootstrap();
    expect(result.status, AuthStatus.authenticated);
    expect(result.email, 'user@bnxmail.com');
  });

  test('Cold start with expired access token silently refreshes and rotates tokens', () async {
    final storage = MemoryTokenStorage();
    await storage.saveSession(
      StoredSession(
        accessToken: 'expired_access',
        refreshToken: 'old_refresh',
        accessTokenExpiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        userId: 'u1',
        email: 'user@bnxmail.com',
        deviceId: 'dev-1',
      ),
    );

    final dio = Dio(BaseOptions(baseUrl: 'https://api.bnxmail.com/api'));
    dio.httpClientAdapter = _MockAdapter((opts) async {
      if (opts.path == '/auth/refresh') {
        return _jsonBody({
          'accessToken': 'new_access',
          'refreshToken': 'new_refresh',
          'expires_in': 900,
        }, 200);
      }
      return _jsonBody({}, 404);
    });

    final repo = AuthRepository(storage: storage, dio: dio, refreshDio: dio);
    final controller = AuthController(storage: storage, repository: repo);

    final result = await controller.bootstrap();
    expect(result.status, AuthStatus.authenticated);

    final saved = await storage.readSession();
    expect(saved.accessToken, 'new_access');
    expect(saved.refreshToken, 'new_refresh');
  });

  test('Cold start offline keeps user in authenticatedOffline instead of logging out', () async {
    final storage = MemoryTokenStorage();
    await storage.saveSession(
      StoredSession(
        accessToken: 'expired_access',
        refreshToken: 'valid_refresh',
        accessTokenExpiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        userId: 'u1',
        email: 'user@bnxmail.com',
        deviceId: 'dev-1',
      ),
    );

    final dio = Dio(BaseOptions(baseUrl: 'https://api.bnxmail.com/api'));
    dio.httpClientAdapter = _MockAdapter((opts) async {
      throw DioException(
        requestOptions: opts,
        type: DioExceptionType.connectionError,
      );
    });

    final repo = AuthRepository(storage: storage, dio: dio, refreshDio: dio);
    final controller = AuthController(storage: storage, repository: repo);

    final result = await controller.bootstrap();
    expect(result.status, AuthStatus.authenticatedOffline);
    expect(result.isSignedIn, isTrue);
    expect((await storage.readSession()).hasRefreshToken, isTrue);
  });

  test('Cold start with revoked refresh token (401) wipes session and emits sessionExpired', () async {
    final storage = MemoryTokenStorage();
    await storage.saveSession(
      StoredSession(
        accessToken: 'expired_access',
        refreshToken: 'revoked_refresh',
        accessTokenExpiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        userId: 'u1',
        email: 'user@bnxmail.com',
        deviceId: 'dev-1',
      ),
    );

    final dio = Dio(BaseOptions(baseUrl: 'https://api.bnxmail.com/api'));
    dio.httpClientAdapter = _MockAdapter((opts) async {
      return _jsonBody({'message': 'Refresh token revoked'}, 401);
    });

    final repo = AuthRepository(storage: storage, dio: dio, refreshDio: dio);
    final controller = AuthController(storage: storage, repository: repo);

    final result = await controller.bootstrap();
    expect(result.status, AuthStatus.sessionExpired);
    expect((await storage.readSession()).hasRefreshToken, isFalse);
  });

  test('5 concurrent 401 responses trigger exactly ONE /auth/refresh and retry all 5 once', () async {
    final storage = MemoryTokenStorage();
    await storage.saveSession(
      StoredSession(
        accessToken: 'stale_token',
        refreshToken: 'refresh_1',
        accessTokenExpiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
        deviceId: 'dev-1',
      ),
    );

    int refreshCalls = 0;
    int protectedCallsWithNewToken = 0;

    final dio = Dio(BaseOptions(baseUrl: 'https://api.bnxmail.com/api'));
    final refreshDio = Dio(BaseOptions(baseUrl: 'https://api.bnxmail.com/api'));

    refreshDio.httpClientAdapter = _MockAdapter((opts) async {
      if (opts.path == '/auth/refresh') {
        refreshCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return _jsonBody({
          'accessToken': 'fresh_token',
          'refreshToken': 'refresh_2',
          'expires_in': 900,
        }, 200);
      }
      return _jsonBody({}, 404);
    });

    dio.httpClientAdapter = _MockAdapter((opts) async {
      final authHeader = opts.headers['Authorization']?.toString();
      if (authHeader == 'Bearer stale_token') {
        return _jsonBody({'message': 'Expired'}, 401);
      }
      if (authHeader == 'Bearer fresh_token') {
        protectedCallsWithNewToken++;
        return _jsonBody({'ok': true}, 200);
      }
      return _jsonBody({}, 401);
    });

    final repo = AuthRepository(storage: storage, dio: dio, refreshDio: refreshDio);
    final controller = AuthController(storage: storage, repository: repo);
    repo.attachInterceptor(onSessionExpired: controller.handleSessionExpired);

    final responses = await Future.wait(
      List.generate(5, (i) => dio.get<Map<String, dynamic>>('/protected/$i')),
    );

    expect(refreshCalls, 1);
    expect(protectedCallsWithNewToken, 5);
    expect(responses.every((r) => r.statusCode == 200), isTrue);
  });

  test('Manual logout while offline wipes local session immediately and queues revocation', () async {
    final storage = MemoryTokenStorage();
    await storage.saveSession(
      StoredSession(
        accessToken: 'access_1',
        refreshToken: 'refresh_1',
        accessTokenExpiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
        userId: 'u1',
        email: 'user@bnxmail.com',
        deviceId: 'dev-1',
      ),
    );

    final dio = Dio(BaseOptions(baseUrl: 'https://api.bnxmail.com/api'));
    dio.httpClientAdapter = _MockAdapter((opts) async {
      throw DioException(
        requestOptions: opts,
        type: DioExceptionType.connectionError,
      );
    });

    final repo = AuthRepository(storage: storage, dio: dio, refreshDio: dio);
    final controller = AuthController(storage: storage, repository: repo);

    await controller.signOut();
    expect(controller.state.status, AuthStatus.unauthenticated);
    expect((await storage.readSession()).hasRefreshToken, isFalse);
    expect(await storage.getPendingRevocationToken(), 'refresh_1');
  });

  test('iOS/macOS reinstall Keychain cleanup wipes stale tokens on first launch', () async {
    final fakeSecure = _FakeSecureStorage();
    fakeSecure.store['b2auth_access_token'] = 'leftover_access';
    fakeSecure.store['b2auth_refresh_token'] = 'leftover_refresh';

    SharedPreferences.setMockInitialValues({});
    final storage = SecureTokenStorage(
      secureStorage: fakeSecure,
      prefsFactory: SharedPreferences.getInstance,
    );

    await storage.ensureCleanInstallState();
    final session = await storage.readSession();
    expect(session.hasAccessToken, isFalse);
    expect(session.hasRefreshToken, isFalse);

    // Subsequent launches do NOT wipe tokens again
    await storage.saveSession(
      const StoredSession(accessToken: 'new_access', refreshToken: 'new_refresh'),
    );
    await storage.ensureCleanInstallState();
    expect((await storage.readSession()).hasRefreshToken, isTrue);
  });

  testWidgets('SplashScreen shows "Connect to internet" message when offline on app entry', (
    WidgetTester tester,
  ) async {
    ConnectivityChecker.debugCheckOverride = () async => false;
    addTearDown(() => ConnectivityChecker.debugCheckOverride = null);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        ],
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AccountProvider()),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
            ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ],
          child: const MaterialApp(home: SplashScreen()),
        ),
      ),
    );

    // Complete the 2.2s splash animation + connectivity check
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(find.text('Connect to internet'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  test('Multi-account TokenService isolation prevents first account token leaking to second account', () async {
    await LocalStorageService.init();

    // First account logs in
    await TokenService.saveTokens(
      accessToken: 'jwt_ravi_111',
      refreshToken: 'ref_ravi_111',
      email: 'ravinew2004@bnxmail.com',
    );
    await TokenService.saveUserInfo(
      email: 'ravinew2004@bnxmail.com',
      name: 'Ravi Kumar',
      accessToken: 'jwt_ravi_111',
    );

    // Second account logs in while first account was active
    await TokenService.saveTokens(
      accessToken: 'jwt_ram_222',
      refreshToken: 'ref_ram_222',
      email: 'ramkrish025@bnxmail.com',
    );
    await TokenService.saveUserInfo(
      email: 'ramkrish025@bnxmail.com',
      name: 'Ram Krish',
      accessToken: 'jwt_ram_222',
    );

    expect(
      await TokenService.getAccessToken('ravinew2004@bnxmail.com'),
      'jwt_ravi_111',
    );
    expect(
      await TokenService.getAccessToken('ramkrish025@bnxmail.com'),
      'jwt_ram_222',
    );
  });

  testWidgets('MacOsSettingsView fetches recovery email & phone per account without bleeding', (
    WidgetTester tester,
  ) async {
    await LocalStorageService.init();
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      core_api.ApiClient.debugClientFactory = null;
    });

    core_api.ApiClient.debugClientFactory = () => MockClient((request) async {
      final auth = request.headers['Authorization'];
      final path = request.url.path;
      if (path.endsWith('/users/me')) {
        if (auth == 'Bearer tok_ravi') {
          return http.Response(
            jsonEncode({'success': true, 'data': {'email': 'ravinew2004@bnxmail.com'}}),
            200,
          );
        }
        if (auth == 'Bearer tok_ram') {
          return http.Response(
            jsonEncode({'success': true, 'data': {'email': 'ramkrish025@bnxmail.com'}}),
            200,
          );
        }
      }
      if (path.endsWith('/users/recovery')) {
        if (auth == 'Bearer tok_ravi') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'recoveryEmail': 'ravi.alt@example.com',
                'phoneNumber': '+916374943436',
              },
            }),
            200,
          );
        }
        if (auth == 'Bearer tok_ram') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'recoveryEmail': 'ram.recovery@example.com',
                'phoneNumber': '+919999988888',
              },
            }),
            200,
          );
        }
      }
      return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
    });

    final acc1 = UserAccount(
      id: 'u1',
      name: 'Ravi',
      displayName: 'Ravi',
      username: 'ravi',
      email: 'ravinew2004@bnxmail.com',
      avatarLetter: 'R',
      createdAt: DateTime.now(),
      lastUsed: DateTime.now(),
      type: AccountType.personal,
      token: 'tok_ravi',
    );
    final acc2 = UserAccount(
      id: 'u2',
      name: 'Ram',
      displayName: 'Ram',
      username: 'ram',
      email: 'ramkrish025@bnxmail.com',
      avatarLetter: 'R',
      createdAt: DateTime.now(),
      lastUsed: DateTime.now(),
      type: AccountType.personal,
      token: 'tok_ram',
    );

    final accountProvider = AccountProvider();
    accountProvider.addAccount(acc1);
    accountProvider.addAccount(acc2);
    accountProvider.switchAccount(acc1.id);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: accountProvider),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: const MaterialApp(home: Scaffold(body: MacOsSettingsView())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ravi.alt@example.com'), findsOneWidget);
    expect(find.text('+916374943436'), findsOneWidget);

    // Switch to account 2 -> must show Ram's recovery email & phone, not Ravi's
    accountProvider.switchAccount(acc2.id);
    await tester.pumpAndSettle();

    expect(find.text('ram.recovery@example.com'), findsOneWidget);
    expect(find.text('+919999988888'), findsOneWidget);
    expect(find.text('+916374943436'), findsNothing);
    expect(find.text('ravi.alt@example.com'), findsNothing);
  });

  test('ensureCleanInstallState preserves Keychain tokens on normal app updates', () async {
    final fakeSecure = _FakeSecureStorage();
    fakeSecure.store['b2auth_access_token'] = 'existing_access';
    fakeSecure.store['b2auth_refresh_token'] = 'existing_refresh';

    // Simulate an app update where firstLaunchFlag was not yet set,
    // but SharedPreferences already has an active_email from the prior version.
    SharedPreferences.setMockInitialValues({'active_email': 'user@bnxmail.com'});
    final storage = SecureTokenStorage(
      secureStorage: fakeSecure,
      prefsFactory: SharedPreferences.getInstance,
    );

    await storage.ensureCleanInstallState();
    final session = await storage.readSession();
    expect(session.hasAccessToken, isTrue);
    expect(session.hasRefreshToken, isTrue);
  });

  test('Core ApiClient 5 concurrent 401s trigger exactly ONE single-flight refresh and retry all 5', () async {
    int refreshCalls = 0;
    int successCalls = 0;

    core_api.ApiClient.debugClientFactory = () => MockClient((request) async {
      final auth = request.headers['Authorization'];
      if (auth == 'Bearer expired_tok') {
        return http.Response(jsonEncode({'message': 'Expired'}), 401);
      }
      if (auth == 'Bearer refreshed_tok') {
        successCalls++;
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      }
      return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
    });

    core_api.ApiClient.onTokenRefresh = () async {
      refreshCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 25));
      return 'refreshed_tok';
    };

    addTearDown(() {
      core_api.ApiClient.debugClientFactory = null;
      core_api.ApiClient.onTokenRefresh = null;
    });

    final results = await Future.wait(
      List.generate(
        5,
        (i) => core_api.ApiClient.get(
          'https://api.bnxmail.com/api/users/me',
          token: 'expired_tok',
        ),
      ),
    );

    expect(refreshCalls, 1);
    expect(successCalls, 5);
    expect(results.every((r) => r.success && r.statusCode == 200), isTrue);
  });
}
