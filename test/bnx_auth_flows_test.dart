import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart' as prov;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/providers/notification_provider.dart';
import 'package:b2auth/core/providers/passkey_provider.dart';
import 'package:b2auth/core/providers/security_provider.dart';
import 'package:b2auth/core/providers/settings_provider.dart';
import 'package:b2auth/core/providers/threat_provider.dart';
import 'package:b2auth/core/providers/zero_trust_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/manage_account_api_bundle/core/network/api_client.dart';
import 'package:b2auth/screens/auth/login_screen.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';
import 'package:b2auth/screens/auth/register_account_type_screen.dart';
import 'package:b2auth/services/location_provider.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
  });

  tearDown(() {
    ApiClient.debugClientFactory = null;
  });

  Widget wrapWithProviders(Widget home) {
    return ProviderScope(
      child: prov.MultiProvider(
        providers: [
          prov.ChangeNotifierProvider(create: (_) => AccountProvider()),
          prov.ChangeNotifierProvider(create: (_) => AuthNotifier()),
          prov.ChangeNotifierProvider(create: (_) => SettingsProvider()),
          prov.ChangeNotifierProvider(create: (_) => NotificationProvider()),
          prov.ChangeNotifierProvider(create: (_) => SecurityProvider()),
          prov.ChangeNotifierProvider(create: (_) => LocationProvider()),
          prov.ChangeNotifierProvider(create: (_) => ThreatProvider()),
          prov.ChangeNotifierProvider(create: (_) => PasskeyProvider()),
          prov.ChangeNotifierProvider(create: (_) => ZeroTrustProvider()),
        ],
        child: MaterialApp(home: home),
      ),
    );
  }

  testWidgets('LoginScreen opens ForgotPasswordScreen and completes 4-step reset flow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final requests = <String>[];
    ApiClient.debugClientFactory = () => MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      if (request.url.path == '/api/auth/forgot-password/options') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'maskedEmail': 'ra***@bnxmail.com',
              'maskedPhone': '+91 ******9876',
            },
          }),
          200,
        );
      }
      if (request.url.path == '/api/auth/forgot-password/verify-otp') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'resetToken': 'reset_tok_999'},
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
    });

    await tester.pumpWidget(wrapWithProviders(const LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Create one for free'), findsOneWidget);

    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(find.text('Reset Password'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'ravinew2004@bnxmail.com');
    await tester.pump();
    await tester.tap(find.text('Find Account'));
    await tester.pumpAndSettle();

    expect(find.text('ra***@bnxmail.com'), findsOneWidget);
    await tester.tap(find.text('Email'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.pump();
    await tester.tap(find.text('Verify Code'));
    await tester.pumpAndSettle();

    expect(find.text('New Password'), findsWidgets);
    await tester.enterText(find.byType(TextField).at(0), 'NewPass1234');
    await tester.enterText(find.byType(TextField).at(1), 'NewPass1234');
    await tester.pump();
    await tester.tap(find.text('Reset Password').last);
    await tester.pumpAndSettle();

    expect(requests, containsAll([
      'GET /api/auth/forgot-password/options',
      'POST /api/auth/forgot-password/send-otp',
      'POST /api/auth/forgot-password/verify-otp',
      'POST /api/auth/reset-password',
    ]));
    expect(find.text('Welcome Back'), findsOneWidget);
  });

  testWidgets('RegisterAccountTypeScreen personal registration flow calls register and createMailbox', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final requests = <String>[];
    ApiClient.debugClientFactory = () => MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      if (request.url.path == '/api/auth/username-suggestions') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': ['rahulkm123'],
          }),
          200,
        );
      }
      if (request.url.path == '/api/auth/register') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'tempToken': 'temp_reg_tok_123'},
          }),
          200,
        );
      }
      if (request.url.path == '/api/emails/create') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'email': 'rahulkm123@bnxmail.com',
            },
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
    });

    await tester.pumpWidget(
      wrapWithProviders(const RegisterAccountTypeScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('For myself'), findsOneWidget);
    expect(find.text('For my child'), findsOneWidget);
    expect(find.text('For business'), findsOneWidget);

    await tester.tap(find.text('For myself'));
    await tester.pumpAndSettle();

    expect(find.text('Personal Details'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Rahul');
    await tester.enterText(find.byType(TextField).at(1), 'Kumar');
    await tester.enterText(find.byType(TextField).at(2), '01/01/1998');
    await tester.pump();

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('Choose your email address'), findsOneWidget);
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    expect(find.text('Mobile Verification'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '9876543210');
    await tester.pump();
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.pump();
    await tester.tap(find.text('Verify OTP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Secure your account'), findsOneWidget);
    expect(find.text('Password strength'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'StrongPass!1');
    await tester.enterText(find.byType(TextField).at(1), 'StrongPass!1');
    await tester.pump();
    expect(find.text('Strong'), findsOneWidget);
    await tester.tap(find.text('Complete Setup'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(requests, containsAll([
      'GET /api/auth/username-suggestions',
      'POST /api/auth/send-mobile-otp',
      'POST /api/auth/verify-mobile-otp',
      'POST /api/auth/register',
      'POST /api/emails/create',
    ]));
    expect(find.text('Welcome Back'), findsOneWidget);
  });

  testWidgets('Logging into a BUSINESS account goes straight to HomeScreen without BusinessOnboardingScreen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    ApiClient.debugClientFactory = () => MockClient((request) async {
      if (request.url.path == '/api/auth/login') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'accessToken': 'biz_login_jwt_123',
              'refreshToken': 'biz_refresh_123',
              'user': {
                'id': 'biz_u_1',
                'email': 'acme@bnxmail.com',
                'name': 'Acme Corp',
                'accountType': 'BUSINESS',
                'isPrimary': false,
              },
            },
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    });

    await tester.pumpWidget(wrapWithProviders(const LoginScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField).at(0), 'acme@bnxmail.com');
    await tester.enterText(find.byType(TextField).at(1), 'SecretPass123');
    await tester.pump();

    await tester.tap(find.text('Sign In'));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('Welcome to Bnx Mail for Business'), findsNothing);
    expect(find.text('Step 1: Business Profile'), findsNothing);
    expect(find.text('Admin'), findsOneWidget);
  });

  test('DobSlashInputFormatter handles single-digit day/month and digit-only auto-formatting', () {
    final formatter = DobSlashInputFormatter();
    const empty = TextEditingValue.empty;

    expect(
      formatter.formatEditUpdate(empty, const TextEditingValue(text: '5-4-1996')).text,
      '5-4-1996',
    );
    expect(
      formatter.formatEditUpdate(empty, const TextEditingValue(text: '5/4/1996')).text,
      '5/4/1996',
    );
    expect(
      formatter.formatEditUpdate(empty, const TextEditingValue(text: '11041996')).text,
      '11-04-1996',
    );
    expect(
      formatter.formatEditUpdate(empty, const TextEditingValue(text: '12-3266262')).text,
      '12-32-6626',
    );
    final yearTyping = formatter.formatEditUpdate(
      const TextEditingValue(
        text: '14-10',
        selection: TextSelection.collapsed(offset: 5),
      ),
      const TextEditingValue(
        text: '14-102',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    expect(yearTyping.text, '14-10-2');
    expect(yearTyping.selection.baseOffset, 7);
  });

  testWidgets('Personal Details accepts single-char Last Name and single-digit DOB, and OTP supports autofill', (
    WidgetTester tester,
  ) async {
    ApiClient.debugClientFactory = () => MockClient((request) async {
      if (request.url.path.contains('/auth/username-suggestions')) {
        return http.Response(
          jsonEncode({'success': true, 'data': ['monicag123']}),
          200,
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
    });

    await tester.pumpWidget(wrapWithProviders(const RegisterAccountTypeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('For myself'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'Monica');
    await tester.enterText(find.byType(TextField).at(1), 'G');
    await tester.enterText(find.byType(TextField).at(2), '5-4-1996');
    await tester.pump();

    await tester.tap(find.text('Next Step'));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('Last Name must be at least 2 characters'), findsNothing);
    expect(find.text('Please enter date in dd/mm/yyyy format'), findsNothing);
    expect(find.text('Choose your email address'), findsOneWidget);

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    // Mobile verification step: India +91 is hardcoded with no country dropdown
    expect(find.text('Mobile Verification'), findsOneWidget);
    expect(find.text('+91'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_drop_down), findsNothing);
    await tester.enterText(find.byType(TextField).first, '9566393028');
    await tester.pump();
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final otpField = tester.widget<TextField>(find.byType(TextField).first);
    expect(otpField.autofillHints, contains(AutofillHints.oneTimeCode));

    // Pasting spaced OTP "507 901" must sanitize to "507901"
    await tester.enterText(find.byType(TextField).first, '507 901');
    await tester.pump();
    expect(otpField.controller?.text, '507901');
  });

  testWidgets('Normal (secondary) Business registration skips BusinessOnboardingScreen and routes to LoginScreen', (
    WidgetTester tester,
  ) async {
    ApiClient.debugClientFactory = () => MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/auth/username-suggestions')) {
        return http.Response(
          jsonEncode({'success': true, 'data': ['bizteam123']}),
          200,
        );
      }
      if (path.endsWith('/auth/register')) {
        return http.Response(
          jsonEncode({'success': true, 'data': {'tempToken': 'temp_biz_tok'}}),
          200,
        );
      }
      if (path.endsWith('/emails/create')) {
        return http.Response(
          jsonEncode({'success': true, 'data': {'email': 'bizteam123@bnxmail.com'}}),
          200,
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
    });

    await tester.pumpWidget(wrapWithProviders(const RegisterAccountTypeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('For business'));
    await tester.pumpAndSettle();

    // Secondary (normal business) is selected by default
    await tester.enterText(find.byType(TextField).at(0), 'Acme');
    await tester.enterText(find.byType(TextField).at(1), 'Corp');
    await tester.enterText(find.byType(TextField).at(2), 'Acme Systems');
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '9876543210');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.tap(find.text('Verify OTP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(find.byType(TextField).at(0), 'StrongPass!1');
    await tester.enterText(find.byType(TextField).at(1), 'StrongPass!1');
    await tester.pump();
    await tester.ensureVisible(find.text('Complete Setup'));
    await tester.pump();
    await tester.tap(find.text('Complete Setup'));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('Welcome to Bnx Mail for Business'), findsNothing);
    expect(find.text('Sign In'), findsOneWidget);
  });
}
