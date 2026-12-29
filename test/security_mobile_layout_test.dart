import 'dart:convert';
import 'package:b2auth/core/models/user_account.dart';
import 'package:b2auth/core/network/api_client.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/providers/security_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/core/theme/app_theme.dart';
import 'package:b2auth/core/utils/platform_utils.dart';
import 'package:b2auth/core/utils/user_agent_parser.dart';
import 'package:b2auth/macos/screens/macos_security_view.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';
import 'package:b2auth/screens/security/security_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  UserAccount buildAccount() => UserAccount(
        id: 'acc_mobile_1',
        name: 'Ravi Kumar C',
        displayName: 'Ravi Kumar',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.business,
        isPrimary: true,
        phoneNumber: '8072909876',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

  testWidgets('SecurityPage renders macOS Security Dashboard and 2FA modal cleanly on 360x780 mobile', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final accountProvider = AccountProvider()..addAccount(buildAccount());
    final securityProvider = SecurityProvider();
    final authNotifier = AuthNotifier();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AccountProvider>.value(value: accountProvider),
          ChangeNotifierProvider<SecurityProvider>.value(value: securityProvider),
          ChangeNotifierProvider<AuthNotifier>.value(value: authNotifier),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: SecurityPage(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Security Dashboard'), findsOneWidget);
    expect(find.text('SIGNING IN TO B2AUTH'), findsOneWidget);
    expect(find.text('2-Step Verification'), findsOneWidget);
    expect(find.text('CLOUD AUTHENTICATOR'), findsOneWidget);
    expect(find.text('ACTIVE SESSIONS'), findsOneWidget);
    expect(find.text('THIRD-PARTY APPS WITH ACCOUNT ACCESS'), findsOneWidget);
    expect(find.text('Enable'), findsOneWidget);

    await tester.ensureVisible(find.text('Enable'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Enable'));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    expect(find.text('Enable 2-Step Verification'), findsOneWidget);
    expect(find.text('SECRET KEY (MANUAL ENTRY)'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Verification Code'), findsOneWidget);
    expect(find.text('Enter the current 6-digit code shown in your app'), findsOneWidget);
    expect(find.text('Verify & Enable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MacOsSecurityView opens matching Enable 2-Step Verification dialog cleanly on desktop/web', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final accountProvider = AccountProvider()..addAccount(buildAccount());
    final securityProvider = SecurityProvider();
    final authNotifier = AuthNotifier();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AccountProvider>.value(value: accountProvider),
          ChangeNotifierProvider<SecurityProvider>.value(value: securityProvider),
          ChangeNotifierProvider<AuthNotifier>.value(value: authNotifier),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: MacOsSecurityView(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final enableBtn = find.text('Enable');
    expect(enableBtn, findsOneWidget);
    await tester.tap(enableBtn);
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    expect(find.text('Enable 2-Step Verification'), findsOneWidget);
    expect(find.text('SECRET KEY (MANUAL ENTRY)'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Verification Code'), findsOneWidget);
    expect(find.text('Verify & Enable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'MacOsSecurityView loads web-saved accountName and persists new account via POST /users/2fa/accounts',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageService.init();
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        ApiClient.debugClientFactory = null;
      });

      final serverAccounts = <Map<String, dynamic>>[
        {
          'id': 'web_1',
          'accountName': 'ravi',
          'secretKey': 'EXISTINGSERVERSCT',
        },
      ];
      Map<String, dynamic>? capturedPostBody;
      String? capturedAuthHeader;

      ApiClient.debugClientFactory = () => MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/users/2fa/accounts') && request.method == 'GET') {
          return http.Response(
            jsonEncode({'success': true, 'data': serverAccounts}),
            200,
          );
        }
        if (path.endsWith('/users/2fa/accounts') && request.method == 'POST') {
          capturedAuthHeader = request.headers['Authorization'];
          capturedPostBody = jsonDecode(request.body) as Map<String, dynamic>;
          final newEntry = {
            'id': 'srv_new_2',
            'accountName': capturedPostBody!['name'],
            'secretKey': capturedPostBody!['secret'],
          };
          serverAccounts.add(newEntry);
          return http.Response(
            jsonEncode({'success': true, 'data': newEntry}),
            201,
          );
        }
        if (path.endsWith('/auth/sessions') || path.endsWith('/auth/sessions/external')) {
          return http.Response(jsonEncode({'success': true, 'data': []}), 200);
        }
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      });

      final acc = UserAccount(
        id: 'acc_web_sync_1',
        name: 'Ravi Kumar C',
        displayName: 'Ravi Kumar',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.personal,
        isPrimary: true,
        token: 'jwt_test_token_123',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );
      final accountProvider = AccountProvider()..addAccount(acc);
      final securityProvider = SecurityProvider();
      final authNotifier = AuthNotifier()
        ..loginSuccess(accessToken: 'jwt_test_token_123', email: acc.email);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AccountProvider>.value(value: accountProvider),
            ChangeNotifierProvider<SecurityProvider>.value(value: securityProvider),
            ChangeNotifierProvider<AuthNotifier>.value(value: authNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: MacOsSecurityView()),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Displays accountName ('ravi') from GET /users/2fa/accounts instead of fallback
      expect(find.text('ravi'), findsOneWidget);
      expect(find.text('Authenticator connected'), findsOneWidget);

      // Open Add Authenticator Account dialog
      await tester.tap(find.text('Add account'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Enter Account Details directly in Manual Entry modal

      // Fill Account Name and Secret Key
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'GitHub: vishal');
      await tester.enterText(textFields.at(1), 'JBSWY3DPEHPK3PXP');
      await tester.pump();

      // Tap Save Account >
      await tester.tap(find.text('Save Account >'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(capturedAuthHeader, 'Bearer jwt_test_token_123');
      expect(capturedPostBody, {
        'name': 'GitHub: vishal',
        'secret': 'JBSWY3DPEHPK3PXP',
      });
      expect(find.text('Add Authenticator Account'), findsNothing);
      expect(find.text('GitHub: vishal'), findsOneWidget);
      expect(find.text('ravi'), findsOneWidget);
    },
  );

  testWidgets(
    'SecurityPage (mobile) persists new authenticator account via POST /users/2fa/accounts',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageService.init();
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        ApiClient.debugClientFactory = null;
      });

      final serverAccounts = <Map<String, dynamic>>[
        {
          'id': 'web_1',
          'accountName': 'ravi',
          'secretKey': 'EXISTINGSERVERSCT',
        },
      ];
      Map<String, dynamic>? capturedPostBody;

      ApiClient.debugClientFactory = () => MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/users/2fa/accounts') && request.method == 'GET') {
          return http.Response(
            jsonEncode({'success': true, 'data': serverAccounts}),
            200,
          );
        }
        if (path.endsWith('/users/2fa/accounts') && request.method == 'POST') {
          capturedPostBody = jsonDecode(request.body) as Map<String, dynamic>;
          final created = {
            'id': 'mob_new_1',
            'accountName': capturedPostBody!['name'],
            'secretKey': capturedPostBody!['secret'],
          };
          serverAccounts.add(created);
          return http.Response(
            jsonEncode({'success': true, 'data': created}),
            201,
          );
        }
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      });

      final acc = UserAccount(
        id: 'acc_mob_sync_1',
        name: 'Ravi Kumar C',
        displayName: 'Ravi Kumar',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.personal,
        isPrimary: true,
        token: 'mob_jwt_token_456',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );
      final accountProvider = AccountProvider()..addAccount(acc);
      final securityProvider = SecurityProvider();
      final authNotifier = AuthNotifier()
        ..loginSuccess(accessToken: 'mob_jwt_token_456', email: acc.email);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AccountProvider>.value(value: accountProvider),
            ChangeNotifierProvider<SecurityProvider>.value(value: securityProvider),
            ChangeNotifierProvider<AuthNotifier>.value(value: authNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: SecurityPage()),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('ravi'), findsOneWidget);

      // Open Add Authenticator modal from Cloud Authenticator header
      final addBtn = find.text('Add account').first;
      await tester.ensureVisible(addBtn);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(addBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Enter Account Details directly in Manual Entry modal

      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'AWS Console');
      await tester.enterText(textFields.at(1), 'AWSSECRETKEY9988');
      await tester.pump();

      final saveBtn = find.text('Save Account >');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      expect(capturedPostBody, {
        'name': 'AWS Console',
        'secret': 'AWSSECRETKEY9988',
      });
      expect(find.text('Add Authenticator Account'), findsNothing);
      expect(find.text('AWS Console'), findsOneWidget);
    },
  );

  testWidgets(
    'MacOsSecurityView renders Enabled/Disable when twoFactorEnabled is true and disables 2FA end-to-end via password or code',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await LocalStorageService.init();
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        ApiClient.debugClientFactory = null;
      });

      bool twoFactorEnabledOnServer = true;
      final List<Map<String, dynamic>> disableRequests = [];
      int disableAttempts = 0;

      ApiClient.debugClientFactory = () => MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/users/me') && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'user': {
                  'id': 'u_1',
                  'email': 'ravinew2004@bnxmail.com',
                  'twoFactorEnabled': twoFactorEnabledOnServer,
                },
              },
            }),
            200,
          );
        }
        if (path.endsWith('/users/2fa/disable') && request.method == 'POST') {
          disableAttempts++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          disableRequests.add(body);
          if (disableAttempts == 1) {
            return http.Response(
              jsonEncode({'success': false, 'message': 'Incorrect password'}),
              400,
            );
          }
          twoFactorEnabledOnServer = false;
          return http.Response(
            jsonEncode({
              'success': true,
              'message': '2FA disabled successfully',
            }),
            200,
          );
        }
        if (path.endsWith('/users/2fa/accounts') && request.method == 'GET') {
          return http.Response(jsonEncode({'success': true, 'data': []}), 200);
        }
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      });

      final acc = UserAccount(
        id: 'acc_desk_disable_1',
        name: 'Ravi Kumar C',
        displayName: 'Ravi Kumar',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.personal,
        isPrimary: true,
        token: 'desk_jwt_token_789',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );
      final accountProvider = AccountProvider()..addAccount(acc);
      final securityProvider = SecurityProvider();
      final authNotifier = AuthNotifier()
        ..loginSuccess(accessToken: 'desk_jwt_token_789', email: acc.email);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AccountProvider>.value(value: accountProvider),
            ChangeNotifierProvider<SecurityProvider>.value(value: securityProvider),
            ChangeNotifierProvider<AuthNotifier>.value(value: authNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: MacOsSecurityView()),
          ),
        ),
      );

      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Synced Enabled state from /users/me
      expect(securityProvider.is2FAEnabled, isTrue);
      expect(find.text('Enabled'), findsOneWidget);
      expect(find.text('Disable'), findsOneWidget);

      await tester.tap(find.text('Disable'));
      for (int i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }

      expect(find.text('Disable 2-Step Verification'), findsOneWidget);
      expect(find.text('Account Password'), findsNWidgets(2));
      expect(find.text('Verification Code'), findsOneWidget);

      // First attempt: password fails -> stays open with inline error & 2FA still enabled
      await tester.enterText(find.byType(TextField).first, 'wrongpass');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Disable'));
      for (int i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Incorrect password'), findsOneWidget);
      expect(securityProvider.is2FAEnabled, isTrue);

      // Second attempt: switch to Verification Code tab and succeed
      await tester.tap(find.text('Verification Code'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Authenticator or Recovery Code'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '123456');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Disable'));
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(disableRequests, [
        {'password': 'wrongpass'},
        {'code': '123456'},
      ]);
      expect(find.text('Disable 2-Step Verification'), findsNothing);
      expect(securityProvider.is2FAEnabled, isFalse);
      expect(find.text('Disabled'), findsOneWidget);
      expect(find.text('Enable'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SecurityPage (mobile) syncs twoFactorEnabled and opens Disable 2-Step Verification when toggling OFF',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await LocalStorageService.init();
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        ApiClient.debugClientFactory = null;
      });

      bool twoFactorEnabledOnServer = true;
      Map<String, dynamic>? capturedDisableBody;

      ApiClient.debugClientFactory = () => MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/users/me') && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'id': 'u_mob_1',
                'email': 'ravinew2004@bnxmail.com',
                'twoFactorEnabled': twoFactorEnabledOnServer,
              },
            }),
            200,
          );
        }
        if (path.endsWith('/users/2fa/disable') && request.method == 'POST') {
          capturedDisableBody = jsonDecode(request.body) as Map<String, dynamic>;
          twoFactorEnabledOnServer = false;
          return http.Response(
            jsonEncode({
              'success': true,
              'message': '2FA disabled successfully',
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      });

      final acc = UserAccount(
        id: 'acc_mob_disable_1',
        name: 'Ravi Kumar C',
        displayName: 'Ravi Kumar',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.personal,
        isPrimary: true,
        token: 'mob_jwt_disable_999',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );
      final accountProvider = AccountProvider()..addAccount(acc);
      final securityProvider = SecurityProvider();
      final authNotifier = AuthNotifier()
        ..loginSuccess(accessToken: 'mob_jwt_disable_999', email: acc.email);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AccountProvider>.value(value: accountProvider),
            ChangeNotifierProvider<SecurityProvider>.value(value: securityProvider),
            ChangeNotifierProvider<AuthNotifier>.value(value: authNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: SecurityPage()),
          ),
        ),
      );

      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(securityProvider.is2FAEnabled, isTrue);
      expect(find.text('Enabled'), findsOneWidget);
      expect(find.text('Disable'), findsOneWidget);

      await tester.ensureVisible(find.text('Disable'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Disable'));
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }

      expect(find.text('Disable 2-Step Verification'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'MySecretPass!1');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Disable'));
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(capturedDisableBody, {'password': 'MySecretPass!1'});
      expect(find.text('Disable 2-Step Verification'), findsNothing);
      expect(securityProvider.is2FAEnabled, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MacOsSecurityView fetches Active Sessions and Third-Party Apps per active account and re-fetches on account switch',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageService.init();
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        ApiClient.debugClientFactory = null;
      });

      ApiClient.debugClientFactory = () => MockClient((request) async {
        final auth = request.headers['Authorization'];
        final path = request.url.path;
        if (path.endsWith('/auth/sessions') && request.method == 'GET') {
          if (auth == 'Bearer token_acc_1') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {'id': 's1', 'deviceInfo': 'Pixel 8 Pro', 'ipAddress': '10.0.0.1', 'browser': 'Android App'},
                ],
              }),
              200,
            );
          }
          if (auth == 'Bearer token_acc_2') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {'id': 's2', 'deviceInfo': 'MacBook Air M3', 'ipAddress': '10.0.0.2', 'browser': 'Safari'},
                ],
              }),
              200,
            );
          }
        }
        if (path.endsWith('/auth/sessions/external') && request.method == 'GET') {
          if (auth == 'Bearer token_acc_1') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {'id': 'e1', 'appName': 'BNX Mail', 'ipAddress': '10.0.0.1', 'browser': 'Chrome'},
                ],
              }),
              200,
            );
          }
          if (auth == 'Bearer token_acc_2') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {'id': 'e2', 'appName': 'Cliks Business', 'ipAddress': '10.0.0.2', 'browser': 'Edge'},
                ],
              }),
              200,
            );
          }
        }
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      });

      final acc1 = UserAccount(
        id: 'id-1',
        name: 'Account One',
        displayName: 'Account One',
        username: 'one',
        email: 'one@bnxmail.com',
        avatarLetter: 'O',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
        type: AccountType.personal,
        token: 'token_acc_1',
      );
      final acc2 = UserAccount(
        id: 'id-2',
        name: 'Account Two',
        displayName: 'Account Two',
        username: 'two',
        email: 'two@bnxmail.com',
        avatarLetter: 'T',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
        type: AccountType.business,
        token: 'token_acc_2',
      );

      final accountProvider = AccountProvider();
      accountProvider.addAccount(acc1);
      accountProvider.addAccount(acc2);
      accountProvider.switchAccount(acc1.id);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: accountProvider),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
            ChangeNotifierProvider(create: (_) => SecurityProvider()),
          ],
          child: const MaterialApp(home: Scaffold(body: MacOsSecurityView())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pixel 8 Pro'), findsOneWidget);
      expect(find.text('BNX Mail'), findsOneWidget);
      expect(find.text('MacBook Air M3'), findsNothing);

      // Switch to account 2 -> MacOsSecurityView must re-fetch with token_acc_2
      accountProvider.switchAccount(acc2.id);
      await tester.pumpAndSettle();

      expect(find.text('MacBook Air M3'), findsOneWidget);
      expect(find.text('Cliks Business'), findsOneWidget);
      expect(find.text('Pixel 8 Pro'), findsNothing);
      expect(find.text('BNX Mail'), findsNothing);
    },
  );

  test('UserAgentParser extracts OS/device and browser names like web UI', () {
    const macChromeUa =
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36';
    const winChromeUa =
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36';
    const dartUa = 'Dart/3.13 (dart:io)';

    expect(UserAgentParser.parseDeviceName(macChromeUa), 'MacBook');
    expect(UserAgentParser.parseBrowserName(macChromeUa), 'Chrome');
    expect(
      UserAgentParser.formatBrowserOnDevice(macChromeUa),
      'Chrome on MacBook',
    );

    expect(UserAgentParser.parseDeviceName(winChromeUa), 'Windows PC');
    expect(UserAgentParser.parseBrowserName(winChromeUa), 'Chrome');
    expect(
      UserAgentParser.formatBrowserOnDevice(winChromeUa),
      'Chrome on Windows PC',
    );

    expect(UserAgentParser.parseDeviceName(dartUa), 'Unknown Device');
    expect(UserAgentParser.parseBrowserName(dartUa), 'Web Browser');
  });

  testWidgets(
    'MacOsSecurityView parses raw userAgent into OS/device and browser in Active Sessions',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageService.init();
      PlatformUtils.debugOverrideMobile = true;
      addTearDown(() {
        PlatformUtils.debugOverrideMobile = null;
        ApiClient.debugClientFactory = null;
      });

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      ApiClient.debugClientFactory = () => MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/auth/sessions') && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 's_mac',
                  'ipAddress': '122.167.158.216',
                  'userAgent':
                      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36',
                },
                {
                  'id': 's_win',
                  'ipAddress': '122.167.158.216',
                  'userAgent':
                      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36',
                },
                {
                  'id': 's_dart',
                  'ipAddress': '157.51.141.55',
                  'userAgent': 'Dart/3.13 (dart:io)',
                },
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/auth/sessions/external') &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 'e_cliks',
                  'appName': 'Cliks',
                  'ipAddress': '122.167.158.95',
                  'userAgent':
                      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36',
                },
              ],
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      });

      final acc = UserAccount(
        id: 'acc_ua_test',
        name: 'Ravi Kumar',
        displayName: 'Ravi Kumar',
        username: 'ravi',
        email: 'ravi@bnxmail.com',
        avatarLetter: 'R',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
        type: AccountType.personal,
        isPrimary: true,
        token: 'jwt_ua_test',
      );
      final accountProvider = AccountProvider();
      accountProvider.addAccount(acc);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: accountProvider),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
            ChangeNotifierProvider(create: (_) => SecurityProvider()),
          ],
          child: const MaterialApp(home: Scaffold(body: SecurityPage())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MacBook'), findsOneWidget);
      expect(find.text('Windows PC'), findsOneWidget);
      expect(find.text('Unknown Device'), findsOneWidget);
      expect(find.text('122.167.158.216 • Chrome'), findsNWidgets(2));
      expect(find.text('157.51.141.55 • Web Browser'), findsOneWidget);
      expect(
        find.text('122.167.158.95 • Chrome on Windows PC'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'MacOsSecurityView deletes Cloud Authenticator account via DELETE /users/2fa/accounts/{id} and refreshes list',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageService.init();
      PlatformUtils.debugOverrideMobile = true;
      addTearDown(() {
        PlatformUtils.debugOverrideMobile = null;
        ApiClient.debugClientFactory = null;
      });

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool deletedOnServer = false;
      String? deletedPath;

      ApiClient.debugClientFactory = () => MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/users/2fa/accounts') && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': deletedOnServer
                  ? []
                  : [
                      {
                        'id': 30,
                        'accountName': 'BNX Auth (chandran123@bnxmail.com)',
                      },
                    ],
            }),
            200,
          );
        }
        if (path.endsWith('/users/2fa/accounts/30') &&
            request.method == 'DELETE') {
          deletedOnServer = true;
          deletedPath = path;
          return http.Response(
            jsonEncode({
              'success': true,
              'message': 'Account deleted successfully',
              'data': null,
              'timestamp': 1798524954293,
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'success': true, 'data': []}), 200);
      });

      final acc = UserAccount(
        id: 'acc_del_2fa',
        name: 'Chandran',
        displayName: 'Chandran',
        username: 'chandran123',
        email: 'chandran123@bnxmail.com',
        avatarLetter: 'C',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
        type: AccountType.personal,
        isPrimary: true,
        token: 'jwt_del_test',
      );
      final accountProvider = AccountProvider();
      accountProvider.addAccount(acc);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: accountProvider),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
            ChangeNotifierProvider(create: (_) => SecurityProvider()),
          ],
          child: const MaterialApp(home: Scaffold(body: SecurityPage())),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('BNX Auth (chandran123@bnxmail.com)'),
        findsOneWidget,
      );

      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Authenticator Account'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(deletedOnServer, isTrue);
      expect(deletedPath, endsWith('/users/2fa/accounts/30'));
      expect(find.text('BNX Auth (chandran123@bnxmail.com)'), findsNothing);
      expect(find.text('No authenticator accounts synced.'), findsOneWidget);
    },
  );
}
