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
import 'package:b2auth/screens/dashboard/dashboard_page.dart';
import 'package:b2auth/screens/home_screen.dart';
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
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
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
        const Scaffold(body: DashboardPage()),
        accountProvider: accountProvider,
        securityProvider: securityProvider,
        authNotifier: authNotifier,
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // macOS Dashboard sections & filter pills without Linked Apps shortcut
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Logged-in Identities'), findsOneWidget);
    expect(find.text('Linked Apps'), findsNothing);
    expect(find.text('All Accounts'), findsOneWidget);
    expect(find.text('Primary'), findsOneWidget);
    expect(find.text('Business'), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tap Business filter pill and confirm only business accounts show
    await tester.ensureVisible(find.text('Business'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Business'));
    await tester.pump(const Duration(milliseconds: 150));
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

  testWidgets('HomeScreen preserves outer top header & bottom bar with Dashboard, Security, Settings tabs', (tester) async {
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

    // Outer header & bottom tabs (location pill removed)
    expect(find.text('B2Auth'), findsOneWidget);
    expect(find.text('Set Location'), findsNothing);
    expect(find.byIcon(Icons.gps_fixed), findsNothing);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Security'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('MFA'), findsNothing);
    expect(find.text('Admin'), findsOneWidget);

    // Switch to Security tab
    await tester.tap(find.text('Security'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Security Dashboard'), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Account Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
