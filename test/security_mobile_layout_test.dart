import 'package:b2auth/core/models/user_account.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/providers/security_provider.dart';
import 'package:b2auth/core/theme/app_theme.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';
import 'package:b2auth/screens/security/security_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('SecurityPage aligns Authentication Factors and 2FA modal cleanly on 360x780 mobile', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final accountProvider = AccountProvider();
    final securityProvider = SecurityProvider();
    final authNotifier = AuthNotifier();

    accountProvider.addAccount(
      UserAccount(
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
      ),
    );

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
    expect(find.text('Add Account'), findsWidgets);

    // Tap the 2FA switch to verify the Enable 2-Step Verification modal aligns cleanly
    final switches = find.byType(Switch);
    expect(switches, findsWidgets);
    await tester.ensureVisible(switches.first);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(switches.first);
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    expect(find.text('Enable 2-Step Verification'), findsOneWidget);
    expect(find.text('Secret Key (Manual Entry)'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byIcon(Icons.copy_rounded),
      ),
      findsOneWidget,
    );
    expect(find.text('Verify & Enable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
