import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart' as prov;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/macos/screens/macos_login_view.dart';
import 'package:b2auth/manage_account_api_bundle/core/network/api_client.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
    ApiClient.debugClientFactory = () => MockClient((request) async {
      return http.Response(
        jsonEncode({'success': false, 'message': 'Invalid credentials'}),
        401,
      );
    });
  });

  tearDown(() {
    ApiClient.debugClientFactory = null;
  });

  Widget createLoginWidget() {
    return ProviderScope(
      child: prov.MultiProvider(
        providers: [
          prov.ChangeNotifierProvider(create: (_) => AccountProvider()),
          prov.ChangeNotifierProvider(create: (_) => AuthNotifier()),
        ],
        child: const MaterialApp(
          home: MacOsLoginView(),
        ),
      ),
    );
  }

  testWidgets('Submitting empty email shows inline validation error', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createLoginWidget());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextField);
    expect(textFields, findsNWidgets(2));

    await tester.tap(find.text('Sign In'));
    await tester.pump();

    expect(find.text('Email Address is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
  });

  testWidgets('Pressing enter in email field when password is empty focuses password field', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createLoginWidget());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextField);
    final emailField = textFields.first;
    final passwordField = textFields.last;

    await tester.enterText(emailField, 'ravinew2004@bnxmail.com');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();

    final FocusNode passwordFocusNode =
        tester.widget<TextField>(passwordField).focusNode!;
    expect(passwordFocusNode.hasFocus, isTrue);
  });

  testWidgets('Submitting password field via TextInputAction.done triggers login flow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createLoginWidget());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextField);
    await tester.enterText(textFields.first, 'ravinew2004@bnxmail.com');
    await tester.enterText(textFields.last, 'test_password_123');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Invalid credentials'), findsWidgets);
  });
}
