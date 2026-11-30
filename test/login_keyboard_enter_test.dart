import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/macos/screens/macos_login_view.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
  });

  Widget createLoginWidget() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AccountProvider()),
        ChangeNotifierProvider(create: (_) => AuthNotifier()),
      ],
      child: const MaterialApp(
        home: MacOsLoginView(),
      ),
    );
  }

  testWidgets('Pressing enter in empty email field shows validation snackbar', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createLoginWidget());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextField);
    expect(textFields, findsNWidgets(2));

    // Focus email field and press Enter
    await tester.tap(textFields.first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    // Validation snackbar should be displayed
    expect(find.text('Please enter your email'), findsOneWidget);
  });

  testWidgets('Pressing enter in email field when password is empty focuses password field', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createLoginWidget());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextField);
    final emailField = textFields.first;
    final passwordField = textFields.last;

    // Focus email field, enter text, and submit via enter
    await tester.enterText(emailField, 'ravinew2004@bnxmail.com');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();

    // Password field should now have focus
    final FocusNode passwordFocusNode = tester.widget<TextField>(passwordField).focusNode!;
    expect(passwordFocusNode.hasFocus, isTrue);
  });

  testWidgets('Submitting password field via TextInputAction.done triggers login flow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createLoginWidget());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextField);
    final emailField = textFields.first;
    final passwordField = textFields.last;

    // Enter email and password
    await tester.enterText(emailField, 'ravinew2004@bnxmail.com');
    await tester.enterText(passwordField, 'test_password_123');

    // Submit password via Done action
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    // Verification: login was executed and resulted in feedback snackbar (since test client returns 400)
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('Pressing physical Enter key in password field triggers login flow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createLoginWidget());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextField);
    final emailField = textFields.first;
    final passwordField = textFields.last;

    // Enter email and password
    await tester.enterText(emailField, 'ravinew2004@bnxmail.com');
    await tester.tap(passwordField);
    await tester.enterText(passwordField, 'test_password_123');
    await tester.pump();

    // Press physical Enter key
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    // Verification: login was executed and feedback snackbar was triggered
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('Pressing physical Enter key in email field when password is filled triggers login flow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createLoginWidget());
    await tester.pumpAndSettle();

    final textFields = find.byType(TextField);
    final emailField = textFields.first;
    final passwordField = textFields.last;

    // Enter password first, then enter email
    await tester.enterText(passwordField, 'test_password_123');
    await tester.tap(emailField);
    await tester.enterText(emailField, 'ravinew2004@bnxmail.com');
    await tester.pump();

    // Press physical Enter key in email field
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    // Verification: login was executed directly because password was already filled
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
