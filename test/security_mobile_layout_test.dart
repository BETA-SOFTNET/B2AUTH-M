import 'package:b2auth/core/models/user_account.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/providers/security_provider.dart';
import 'package:b2auth/core/theme/app_theme.dart';
import 'package:b2auth/macos/screens/macos_security_view.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';
import 'package:b2auth/screens/security/security_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

  testWidgets('SecurityPage aligns Authentication Factors and 2FA modal cleanly on 360x780 mobile', (tester) async {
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

    expect(find.text('Authentication Factors'), findsOneWidget);
    expect(find.text('Authenticator App'), findsOneWidget);
    expect(find.text('2FA Verification'), findsOneWidget);
    expect(find.text('SMS Recovery Backup'), findsOneWidget);
    expect(find.text('Biometric Access'), findsOneWidget);
    expect(find.text('Zero-Trust Protocol'), findsOneWidget);

    final switches = find.byType(Switch);
    expect(switches, findsWidgets);
    await tester.ensureVisible(switches.first);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(switches.first);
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
}
