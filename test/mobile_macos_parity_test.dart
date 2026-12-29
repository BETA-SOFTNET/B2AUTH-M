import 'dart:convert';
import 'package:b2auth/core/models/user_account.dart';
import 'package:b2auth/core/network/api_client.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/providers/notification_provider.dart';
import 'package:b2auth/core/providers/security_provider.dart';
import 'package:b2auth/core/providers/settings_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/core/theme/app_theme.dart';
import 'package:b2auth/core/utils/platform_utils.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';
import 'package:b2auth/screens/home_screen.dart';
import 'package:b2auth/screens/legal/legal_documents_page.dart';
import 'package:b2auth/screens/settings/settings_page.dart';
import 'package:b2auth/services/location_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  UserAccount buildAccount({
    String id = 'acc_bus_1',
    String name = 'Ravi kumar',
    String email = 'ravinew2004@bnxmail.com',
    AccountType type = AccountType.business,
    bool isPrimary = false,
  }) {
    return UserAccount(
      id: id,
      name: name,
      displayName: name,
      username: 'ravinew2004',
      email: email,
      avatarLetter: 'R',
      type: type,
      isPrimary: isPrimary,
      phoneNumber: '+916374943436',
      createdAt: DateTime.now(),
      lastUsed: DateTime.now(),
    );
  }

  Widget wrapMobile(
    Widget child, {
    required AccountProvider accountProvider,
    required SecurityProvider securityProvider,
    required AuthNotifier authNotifier,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AccountProvider>.value(value: accountProvider),
        ChangeNotifierProvider<SecurityProvider>.value(value: securityProvider),
        ChangeNotifierProvider<AuthNotifier>.value(value: authNotifier),
        ChangeNotifierProvider<SettingsProvider>(create: (_) => SettingsProvider()),
        ChangeNotifierProvider<NotificationProvider>(create: (_) => NotificationProvider()),
        ChangeNotifierProvider<LocationProvider>(create: (_) => LocationProvider()),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: child,
      ),
    );
  }

  testWidgets('DashboardPage and SettingsPage render macOS views without overflow on 360x780 mobile', (tester) async {
    PlatformUtils.debugOverrideMobile = true;
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      PlatformUtils.debugOverrideMobile = null;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();

    final accountProvider = AccountProvider()
      ..addAccount(buildAccount())
      ..addAccount(
        buildAccount(
          id: 'acc_pers_1',
          name: 'Personal User',
          email: 'personal@bnxmail.com',
          type: AccountType.personal,
          isPrimary: true,
        ),
      );
    final securityProvider = SecurityProvider();
    final authNotifier = AuthNotifier();

    await tester.pumpWidget(
      wrapMobile(
        const HomeScreen(),
        accountProvider: accountProvider,
        securityProvider: securityProvider,
        authNotifier: authNotifier,
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // macOS Dashboard sections rendered without top filter strip
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Logged-in Identities'), findsOneWidget);
    expect(find.text('Linked Apps'), findsNothing);
    expect(find.text('All Accounts'), findsNothing);
    expect(tester.takeException(), isNull);

    // Open left sidebar drawer and verify sidebar items match desktop sidebar
    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pumpAndSettle();

    expect(find.text('YOUR ACCOUNTS'), findsOneWidget);
    expect(find.text('All Accounts'), findsOneWidget);
    expect(find.text('Primary\nAccount'), findsOneWidget);
    expect(find.text('Business\nAccount'), findsOneWidget);
    expect(find.text('Personal\nAccount'), findsOneWidget);
    expect(find.text('Child\nAccount'), findsOneWidget);
    expect(find.text('Add account'), findsOneWidget);

    // Tap Business Account in left sidebar and confirm filter applies
    await tester.tap(find.text('Business\nAccount'));
    await tester.pumpAndSettle();
    expect(find.text('BUSINESS ACCOUNTS'), findsOneWidget);
    expect(find.text('PERSONAL ACCOUNTS'), findsNothing);
    expect(tester.takeException(), isNull);

    // SettingsPage matches MacOsSettingsView cleanly without legacy extras
    await tester.pumpWidget(
      wrapMobile(
        const Scaffold(body: SettingsPage()),
        accountProvider: accountProvider,
        securityProvider: securityProvider,
        authNotifier: authNotifier,
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Account Settings'), findsOneWidget);
    expect(find.text('Manage Account'), findsOneWidget);
    expect(find.text('Recovery Information'), findsOneWidget);
    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('Additional settings coming soon'), findsOneWidget);
    expect(find.text('Widgets'), findsNothing);
    expect(find.text('Wear OS'), findsNothing);
    expect(find.text('App lock'), findsNothing);
    expect(find.text('Share B2Auth'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HomeScreen preserves outer top header & bottom bar with Dashboard, Security, Profile tabs and opens Settings from Profile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    PlatformUtils.debugOverrideMobile = true;
    addTearDown(() {
      PlatformUtils.debugOverrideMobile = null;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      ApiClient.debugClientFactory = null;
    });

    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();

    ApiClient.debugClientFactory = () => MockClient((request) async {
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    });

    final accountProvider = AccountProvider()..addAccount(buildAccount(isPrimary: true));
    final securityProvider = SecurityProvider();
    final authNotifier = AuthNotifier();

    await tester.pumpWidget(
      wrapMobile(
        const HomeScreen(),
        accountProvider: accountProvider,
        securityProvider: securityProvider,
        authNotifier: authNotifier,
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Outer header & floating icon-only bottom tabs (no text wordings in bottom bar)
    expect(find.text('B2Auth'), findsOneWidget);
    expect(find.text('Set Location'), findsNothing);
    expect(find.byIcon(Icons.gps_fixed), findsNothing);
    expect(find.byIcon(Icons.notifications_none_outlined), findsNothing);
    expect(find.byIcon(Icons.notifications), findsNothing);
    expect(find.byTooltip('Dashboard'), findsOneWidget);
    expect(find.byTooltip('Security'), findsOneWidget);
    expect(find.byTooltip('Profile'), findsOneWidget);
    expect(find.byTooltip('Refresh'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsNothing);
    expect(tester.getSize(find.byTooltip('Dashboard')).height, lessThanOrEqualTo(60));
    expect(find.text('Dashboard'), findsNothing);
    expect(find.text('Security'), findsNothing);
    expect(find.text('Profile'), findsNothing);
    expect(find.text('MFA'), findsNothing);
    expect(find.text('Admin'), findsOneWidget);

    // Tap top-right Refresh button to trigger background refresh
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Switch to Security tab
    await tester.tap(find.byTooltip('Security'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Security Dashboard'), findsOneWidget);

    // Switch to Profile tab
    await tester.tap(find.byTooltip('Profile'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Manage Account'), findsOneWidget);
    expect(find.text('Add another account'), findsOneWidget);
    expect(find.text('Sign out of this account'), findsOneWidget);
    expect(find.text('Sign out of all accounts'), findsOneWidget);

    // Rapidly switch between all tabs to ensure no InheritedElement assertion
    for (final tooltip in ['Dashboard', 'Security', 'Profile', 'Security', 'Dashboard', 'Profile']) {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();

    // Tapping Settings icon inside Profile opens Settings as a separate page
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Account Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LegalDocumentsPage renders Privacy Policy and Terms & Conditions cleanly on mobile and desktop', (tester) async {
    for (final size in [const Size(360, 780), const Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: LegalDocumentsPage(
            key: ValueKey('legal_$size'),
            initialDocument: LegalDocumentType.privacyPolicy,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Privacy Policy: b2auth'), findsOneWidget);
      expect(find.text('1. Introduction'), findsOneWidget);
      expect(find.text('5. User Rights (Compliance)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Terms'));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Terms and Conditions for b2auth'), findsOneWidget);
      expect(find.text('1. Scope of Service'), findsOneWidget);
      expect(find.text('5. Limitation of Liability'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
