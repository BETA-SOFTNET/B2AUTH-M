import 'dart:convert';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/providers/notification_provider.dart';
import 'package:b2auth/core/providers/security_provider.dart';
import 'package:b2auth/core/providers/settings_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/manage_account_api_bundle/core/network/api_client.dart'
    as manage_api;
import 'package:b2auth/manage_account_api_bundle/core/network/api_exception.dart';
import 'package:b2auth/manage_account_api_bundle/data/repositories/auth_repository.dart';
import 'package:b2auth/screens/auth/login_screen.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';
import 'package:b2auth/screens/auth/two_factor_login_screen.dart';
import 'package:b2auth/services/location_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart' as prov;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
  });

  tearDown(() {
    manage_api.ApiClient.debugClientFactory = null;
  });

  Widget wrapWithProviders(Widget child) {
    return ProviderScope(
      child: prov.MultiProvider(
        providers: [
          prov.ChangeNotifierProvider<AccountProvider>(
            create: (_) => AccountProvider(),
          ),
          prov.ChangeNotifierProvider<SecurityProvider>(
            create: (_) => SecurityProvider(),
          ),
          prov.ChangeNotifierProvider<AuthNotifier>(
            create: (_) => AuthNotifier(),
          ),
          prov.ChangeNotifierProvider<SettingsProvider>(
            create: (_) => SettingsProvider(),
          ),
          prov.ChangeNotifierProvider<NotificationProvider>(
            create: (_) => NotificationProvider(),
          ),
          prov.ChangeNotifierProvider<LocationProvider>(
            create: (_) => LocationProvider(),
          ),
        ],
        child: MaterialApp(home: child),
      ),
    );
  }

  test('AuthRepository.login throws TwoFactorRequiredException when 2FA_REQUIRED', () async {
    manage_api.ApiClient.debugClientFactory = () => MockClient((request) async {
      expect(request.url.path, '/api/auth/login');
      return http.Response(
        jsonEncode({
          'success': true,
          'message': 'Two-factor authentication required',
          'data': {
            'status': '2FA_REQUIRED',
            'tempToken': 'temp-jwt-123',
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await expectLater(
      AuthRepository.login('ravinew2004@bnxmail.com', 'Secret@123'),
      throwsA(
        isA<TwoFactorRequiredException>()
            .having((e) => e.tempToken, 'tempToken', 'temp-jwt-123')
            .having((e) => e.email, 'email', 'ravinew2004@bnxmail.com'),
      ),
    );
  });

  test('AuthRepository.login succeeds directly when 2FA is not enabled', () async {
    manage_api.ApiClient.debugClientFactory = () => MockClient((request) async {
      if (request.url.path == '/api/auth/login') {
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Login successful',
            'data': {
              'email': 'no2fa@bnxmail.com',
              'firstName': 'No',
              'lastName': 'TwoFa',
              'accountType': 'PERSONAL',
              'accessToken': 'access-direct-123',
              'refreshToken': 'refresh-direct-123',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 200);
    });

    final user = await AuthRepository.login('no2fa@bnxmail.com', 'Secret@123');
    expect(user.email, 'no2fa@bnxmail.com');
  });

  testWidgets('2FA-enabled login navigates to TwoFactorLoginScreen and verifies 6-digit TOTP', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    String? verifiedTempToken;
    String? verifiedCode;

    manage_api.ApiClient.debugClientFactory = () => MockClient((request) async {
      if (request.url.path == '/api/auth/login') {
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Two-factor authentication required',
            'data': {
              'status': '2FA_REQUIRED',
              'tempToken': 'temp-token-abc',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/auth/login/2fa') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        verifiedTempToken = body['tempToken']?.toString();
        verifiedCode = body['code']?.toString();
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Login successful',
            'data': {
              'email': 'ravinew2004@bnxmail.com',
              'firstName': 'Ravi',
              'lastName': 'Kumar',
              'accountType': 'BUSINESS',
              'accessToken': 'access-2fa-ok',
              'refreshToken': 'refresh-2fa-ok',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
    });

    await tester.pumpWidget(wrapWithProviders(const LoginScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'ravinew2004@bnxmail.com');
    await tester.enterText(fields.at(1), 'Secret@123');
    await tester.pump();

    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(find.byType(TwoFactorLoginScreen), findsOneWidget);
    expect(find.text('Two-Factor\nAuthentication'), findsOneWidget);
    expect(find.text('Use a backup recovery code'), findsOneWidget);
    expect(
      find.text("Don't have your device or recovery codes? Send code to email"),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField), '654321');
    await tester.pump();

    await tester.tap(find.text('Verify Code'));
    await tester.pumpAndSettle();

    expect(verifiedTempToken, 'temp-token-abc');
    expect(verifiedCode, '654321');
    expect(tester.takeException(), isNull);
  });

  testWidgets('TwoFactorLoginScreen supports backup recovery code and email OTP', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    bool sendOtpCalled = false;
    String? verifiedOtp;

    manage_api.ApiClient.debugClientFactory = () => MockClient((request) async {
      if (request.url.path == '/api/auth/login/2fa/send-otp') {
        sendOtpCalled = true;
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Recovery code sent to your email',
            'data': null,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/auth/login/2fa/verify-otp') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        verifiedOtp = body['otp']?.toString();
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Login successful via recovery',
            'data': {
              'email': 'ravinew2004@bnxmail.com',
              'firstName': 'Ravi',
              'lastName': 'Kumar',
              'accessToken': 'access-otp-ok',
              'refreshToken': 'refresh-otp-ok',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 200);
    });

    await tester.pumpWidget(
      wrapWithProviders(
        const TwoFactorLoginScreen(
          email: 'ravinew2004@bnxmail.com',
          tempToken: 'temp-token-xyz',
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Use a backup recovery code'));
    await tester.pump();
    expect(find.text('Backup Recovery Code'), findsOneWidget);
    expect(find.text('Verify Recovery Code'), findsOneWidget);

    await tester.tap(find.text("Don't have your device or recovery codes? Send code to email"));
    await tester.pumpAndSettle();

    expect(sendOtpCalled, isTrue);
    expect(find.text('Recovery code sent to your email'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '987654');
    await tester.pump();
    await tester.tap(find.text('Verify Email OTP'));
    await tester.pumpAndSettle();

    expect(verifiedOtp, '987654');
    expect(tester.takeException(), isNull);
  });
}
