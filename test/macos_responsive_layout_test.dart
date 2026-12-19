import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/providers/security_provider.dart';
import 'package:b2auth/core/models/user_account.dart';
import 'package:b2auth/macos/components/macos_sidebar.dart';
import 'package:b2auth/macos/screens/macos_security_view.dart';
import 'package:b2auth/macos/screens/macos_settings_view.dart';
import 'package:b2auth/macos/screens/macos_dashboard_view.dart';
import 'package:b2auth/macos/screens/macos_home_shell.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AccountProvider accountProvider;
  late SecurityProvider securityProvider;
  late AuthNotifier authNotifier;

  setUp(() {
    accountProvider = AccountProvider();
    securityProvider = SecurityProvider();
    authNotifier = AuthNotifier();

    final testAccount = UserAccount(
      id: 'acc_1',
      name: 'Ravi Kumar C',
      displayName: 'Ravi Kumar',
      username: 'ravinew2004',
      email: 'ravinew2004@bnxmail.com',
      avatarLetter: 'R',
      type: AccountType.business,
      isPrimary: true,
      token: 'fake_jwt_token',
      createdAt: DateTime.now(),
      lastUsed: DateTime.now(),
    );
    accountProvider.addAccount(testAccount);
  });

  Widget createTestWidget(Widget child) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AccountProvider>.value(value: accountProvider),
        ChangeNotifierProvider<SecurityProvider>.value(value: securityProvider),
        ChangeNotifierProvider<AuthNotifier>.value(value: authNotifier),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: child,
        ),
      ),
    );
  }

  group('Responsive Sidebar Tests', () {
    testWidgets('Sidebar expands with labels on wide width', (tester) async {
      await tester.pumpWidget(
        createTestWidget(
          MacOsSidebar(
            isCompact: false,
            selectedFilterIndex: 0,
            onFilterSelected: (_) {},
            onAddAccount: () {},
            onSignOut: () {},
          ),
        ),
      );

      expect(find.text('YOUR ACCOUNTS'), findsOneWidget);
      expect(find.text('All Accounts'), findsOneWidget);
      expect(find.text('Add account'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Sidebar collapses to icon rail without labels in compact mode', (tester) async {
      await tester.pumpWidget(
        createTestWidget(
          MacOsSidebar(
            isCompact: true,
            selectedFilterIndex: 0,
            onFilterSelected: (_) {},
            onAddAccount: () {},
            onSignOut: () {},
          ),
        ),
      );

      // In compact mode, text labels are not rendered in the sidebar column
      expect(find.text('YOUR ACCOUNTS'), findsNothing);
      expect(find.text('All Accounts'), findsNothing);
      expect(find.byIcon(Icons.mail_outline_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.byIcon(Icons.logout_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Compact sidebar does not overflow at small window height (width 68, height 320)', (tester) async {
      tester.view.physicalSize = const Size(68, 320);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        createTestWidget(
          MacOsSidebar(
            isCompact: true,
            selectedFilterIndex: 0,
            onFilterSelected: (_) {},
            onAddAccount: () {},
            onSignOut: () {},
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive Settings View Header Tests', () {
    testWidgets('Settings View header renders Account Settings title and Manage Account button', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createTestWidget(const MacOsSettingsView()));
      await tester.pump();

      expect(find.text('Account Settings'), findsOneWidget);
      expect(find.text('Manage Account'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive Security View Tests', () {
    testWidgets('Zero overflow in Security View at wide resolution (1280x800)', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createTestWidget(const MacOsSecurityView()));
      await tester.pump();

      expect(find.text('Security Dashboard'), findsOneWidget);
      expect(find.text('SIGNING IN TO B2AUTH'), findsOneWidget);
      expect(find.text('CLOUD AUTHENTICATOR'), findsOneWidget);
      expect(find.text('ACTIVE SESSIONS'), findsOneWidget);
      expect(find.text('THIRD-PARTY APPS WITH ACCOUNT ACCESS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Zero overflow in Security View at narrow resolution (680x700)', (tester) async {
      // Simulates narrow/minimized/split-screen window where previous 62px and 71px overflows occurred
      tester.view.physicalSize = const Size(680, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createTestWidget(const MacOsSecurityView()));
      await tester.pump();

      expect(find.text('Security Dashboard'), findsOneWidget);
      expect(find.text('SIGNING IN TO B2AUTH'), findsOneWidget);
      expect(find.text('CLOUD AUTHENTICATOR'), findsOneWidget);
      expect(find.text('ACTIVE SESSIONS'), findsOneWidget);
      expect(find.text('THIRD-PARTY APPS WITH ACCOUNT ACCESS'), findsOneWidget);

      // Verify that NO RenderFlex overflow exception was thrown!
      expect(tester.takeException(), isNull);
    });

    testWidgets('Zero overflow in Security View at extreme narrow resolution (480x700)', (tester) async {
      tester.view.physicalSize = const Size(480, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createTestWidget(const MacOsSecurityView()));
      await tester.pump();

      expect(find.text('Security Dashboard'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive Settings and Dashboard View Tests', () {
    testWidgets('Settings view resizes smoothly without overflow at narrow (550x700)', (tester) async {
      tester.view.physicalSize = const Size(550, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createTestWidget(const MacOsSettingsView()));
      await tester.pump();

      expect(find.text('Account Settings'), findsOneWidget);
      expect(find.text('Recovery Information'), findsOneWidget);
      expect(find.text('Preferences'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Dashboard view resizes smoothly without overflow at narrow (550x700)', (tester) async {
      tester.view.physicalSize = const Size(550, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createTestWidget(const MacOsDashboardView()));
      await tester.pump();

      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('Logged-in Identities'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Full MacOsHomeShell adjusts sidebar and content responsively at 720x600', (tester) async {
      tester.view.physicalSize = const Size(720, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final oldOnError = FlutterError.onError;
      FlutterErrorDetails? errorDetails;
      FlutterError.onError = (details) {
        errorDetails = details;
        oldOnError?.call(details);
      };
      addTearDown(() {
        FlutterError.onError = oldOnError;
      });

      await tester.pumpWidget(createTestWidget(const MacOsHomeShell()));
      await tester.pump();

      if (errorDetails != null) {
        // ignore: avoid_print
        print('HOMESHELL 580 OVERFLOW: ${errorDetails?.toString()}');
      }

      expect(find.byType(MacOsHomeShell), findsOneWidget);
      expect(errorDetails, isNull);
    });

    testWidgets('MacOsHomeShell removes left sidebar for Security and Settings tabs and renders full width', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(createTestWidget(const MacOsHomeShell()));
      await tester.pump();

      // Tab 0 (Dashboard): Sidebar is present
      expect(find.byType(MacOsSidebar), findsOneWidget);

      // Tap Security tab (Tab 1)
      await tester.tap(find.text('Security'));
      await tester.pump();

      // Sidebar is removed in Security tab
      expect(find.byType(MacOsSidebar), findsNothing);
      expect(find.byType(MacOsSecurityView), findsOneWidget);

      // Tap Settings tab (Tab 2)
      await tester.tap(find.text('Settings'));
      await tester.pump();

      // Sidebar is removed in Settings tab
      expect(find.byType(MacOsSidebar), findsNothing);
      expect(find.byType(MacOsSettingsView), findsOneWidget);

      // Tap Dashboard tab (Tab 0) again
      await tester.tap(find.text('Dashboard'));
      await tester.pump();

      // Sidebar is restored in Dashboard tab
      expect(find.byType(MacOsSidebar), findsOneWidget);
    });

    testWidgets('Full MacOsHomeShell adjusts smoothly at extreme narrow 360x600 resolution', (tester) async {
      tester.view.physicalSize = const Size(360, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final oldOnError = FlutterError.onError;
      FlutterErrorDetails? errorDetails;
      FlutterError.onError = (details) {
        errorDetails = details;
        oldOnError?.call(details);
      };
      addTearDown(() {
        FlutterError.onError = oldOnError;
      });

      await tester.pumpWidget(createTestWidget(const MacOsHomeShell()));
      await tester.pump();

      if (errorDetails != null) {
        // ignore: avoid_print
        print('HOMESHELL 360 OVERFLOW: ${errorDetails?.toString()}');
      }

      expect(find.byType(MacOsHomeShell), findsOneWidget);
      expect(errorDetails, isNull);
    });

    testWidgets('Add Authenticator Account dialog opens without bottom overflow on small window height (600x500)', (tester) async {
      tester.view.physicalSize = const Size(600, 500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final oldOnError = FlutterError.onError;
      FlutterErrorDetails? errorDetails;
      FlutterError.onError = (details) {
        errorDetails = details;
        oldOnError?.call(details);
      };
      addTearDown(() {
        FlutterError.onError = oldOnError;
      });

      await tester.pumpWidget(createTestWidget(const MacOsSecurityView()));
      await tester.pump();

      // Find and tap the "Add account" button in Cloud Authenticator
      final addBtn = find.text('Add account');
      expect(addBtn, findsOneWidget);
      await tester.tap(addBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      if (errorDetails != null) {
        // ignore: avoid_print
        print('DIALOG 500 OVERFLOW: ${errorDetails?.toString()}');
      }

      // Verify the dialog opened cleanly with Manual Entry controls and zero camera/overflow
      expect(find.text('Add Authenticator Account'), findsOneWidget);
      expect(find.text('Enter Account Details'), findsOneWidget);
      expect(find.text('Request Camera Permissions'), findsNothing);
      expect(find.text('Cancel'), findsOneWidget);
      expect(errorDetails, isNull);
    });
  });
}
