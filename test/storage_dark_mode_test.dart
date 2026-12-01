import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/standalone_macos_storage/standalone_macos_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempStoreDir;

  setUpAll(() async {
    tempStoreDir = await Directory.systemTemp.createTemp('b2auth_dark_test_');
    TokenService.debugBaseDirOverride = tempStoreDir;
    await LocalStorageService.init();
    await LocalStorageService.setString(
      'access_token',
      'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJyYXZpbmV3MjAwNEBibnhtYWlsLmNvbSIsImV4cCI6MTc5NTY3NTYxMX0.fake_sig',
    );
    await LocalStorageService.setString(
      'active_email',
      'ravinew2004@bnxmail.com',
    );
  });

  tearDownAll(() async {
    TokenService.debugBaseDirOverride = null;
    if (tempStoreDir.existsSync()) {
      await tempStoreDir.delete(recursive: true);
    }
  });

  setUp(() async {
    await TokenService.saveThemePreference('System');
  });

  tearDown(() async {
    await TokenService.saveThemePreference('System');
  });

  group('TokenService Theme Preference Persistence', () {
    test('saveThemePreference and getThemePreference persist across reads',
        () async {
      await TokenService.saveThemePreference('Dark');
      expect(TokenService.cachedThemePreference, 'Dark');
      expect(await TokenService.getThemePreference(), 'Dark');

      await TokenService.saveThemePreference('Light');
      expect(TokenService.cachedThemePreference, 'Light');
      expect(await TokenService.getThemePreference(), 'Light');

      await TokenService.saveThemePreference('System');
      expect(TokenService.cachedThemePreference, 'System');
      expect(await TokenService.getThemePreference(), 'System');
    });
  });

  group('MacOsStoragePage Dark Mode & Navigation', () {
    testWidgets(
      'Desktop: Dark mode toggles, persists, and navigates all Storage views cleanly',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        try {
          tester.view.physicalSize = const Size(1440, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: MacOsStoragePage(
                backButtonTooltip: 'Back to Account',
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        Scaffold storageScaffold() => tester.widget<Scaffold>(
              find
                  .descendant(
                    of: find.byType(MacOsStoragePage),
                    matching: find.byType(Scaffold),
                  )
                  .first,
            );

        Theme storageTheme() => tester.widget<Theme>(
              find
                  .descendant(
                    of: find.byType(MacOsStoragePage),
                    matching: find.byType(Theme),
                  )
                  .first,
            );

        // Starts in Light mode when System theme is Light
        expect(storageScaffold().backgroundColor, Colors.white);
        expect(storageTheme().data.brightness, Brightness.light);

        // Navigate to Settings
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();

        // Scroll to and tap 'Dark'
        final darkOption = find.text('Dark').last;
        await tester.ensureVisible(darkOption);
        await tester.pumpAndSettle();
        await tester.tap(darkOption);
        await tester.pumpAndSettle();

        // Verify dark surface and ThemeData brightness
        expect(storageScaffold().backgroundColor, const Color(0xFF111827));
        expect(storageTheme().data.brightness, Brightness.dark);
        expect(storageTheme().data.scaffoldBackgroundColor,
            const Color(0xFF0B1120));

        // Tap Save Changes and verify persistence
        final saveBtn = find.text('Save Changes').last;
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        expect(await TokenService.getThemePreference(), 'Dark');

        // Navigate Settings sub-sections in Dark mode
        final privacyNav = find.text('Privacy & Data Control').first;
        await tester.ensureVisible(privacyNav);
        await tester.tap(privacyNav);
        await tester.pumpAndSettle();
        expect(storageScaffold().backgroundColor, const Color(0xFF111827));

        final manageAppsSettingsNav = find.text('Manage Apps').at(1);
        await tester.ensureVisible(manageAppsSettingsNav);
        await tester.tap(manageAppsSettingsNav);
        await tester.pumpAndSettle();
        expect(storageScaffold().backgroundColor, const Color(0xFF111827));

        // Navigate through all main sidebar Storage tabs in Dark mode
        for (final tab in [
          'Home',
          'BNX Mail',
          'Cliks',
          'Cliks Business',
          'Storage Usage',
          'Recycle Bin',
          'Manage Apps',
        ]) {
          await tester.tap(find.text(tab).first);
          await tester.pumpAndSettle();
          expect(
            storageScaffold().backgroundColor,
            const Color(0xFF111827),
            reason: 'Expected dark background on $tab tab',
          );
          expect(tester.takeException(), isNull);
        }

        // Return to Settings -> General, switch to Light, then Reset to System
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();

        await tester.tap(find.text('General').first);
        await tester.pumpAndSettle();

        final lightOption = find.text('Light').last;
        await tester.ensureVisible(lightOption);
        await tester.tap(lightOption);
        await tester.pumpAndSettle();
        expect(storageScaffold().backgroundColor, Colors.white);
        expect(storageTheme().data.brightness, Brightness.light);

        final resetBtn = find.text('Reset').last;
        await tester.ensureVisible(resetBtn);
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();
        expect(await TokenService.getThemePreference(), 'System');
        expect(storageScaffold().backgroundColor, Colors.white);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'Mobile: Hamburger drawer navigates Storage & Settings cleanly in Dark mode without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: MacOsStoragePage(
                backButtonTooltip: 'Back to Account',
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        Scaffold storageScaffold() => tester.widget<Scaffold>(
              find
                  .descendant(
                    of: find.byType(MacOsStoragePage),
                    matching: find.byType(Scaffold),
                  )
                  .first,
            );

        // Sidebar is hidden behind the hamburger menu button on compact viewports
        expect(find.text('STORAGE ECOSYSTEM'), findsNothing);
        expect(find.byIcon(Icons.menu_rounded), findsOneWidget);

        Future<void> openDrawerAndSelect(String label) async {
          await tester.tap(find.byIcon(Icons.menu_rounded));
          await tester.pumpAndSettle();
          expect(find.text('STORAGE ECOSYSTEM'), findsOneWidget);
          final item = find.text(label).last;
          await tester.ensureVisible(item);
          await tester.tap(item);
          await tester.pumpAndSettle();
          expect(find.text('STORAGE ECOSYSTEM'), findsNothing);
        }

        // Open drawer and tap Settings
        await openDrawerAndSelect('Settings');

        // Check sub-tabs in mobile Settings
        final privacyPill = find.text('Privacy & Control').first;
        await tester.ensureVisible(privacyPill);
        await tester.tap(privacyPill);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final manageAppsPill = find.text('Manage Apps').first;
        await tester.ensureVisible(manageAppsPill);
        await tester.tap(manageAppsPill);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Return to General and select Dark
        final generalPill = find.text('General').first;
        await tester.ensureVisible(generalPill);
        await tester.tap(generalPill);
        await tester.pumpAndSettle();

        final darkOption = find.text('Dark').last;
        await tester.ensureVisible(darkOption);
        await tester.tap(darkOption);
        await tester.pumpAndSettle();

        expect(storageScaffold().backgroundColor, const Color(0xFF111827));

        // Cycle key Storage tabs through the hamburger drawer in Dark mode
        for (final label in ['Home', 'Storage Usage', 'Recycle Bin', 'Settings']) {
          await openDrawerAndSelect(label);
          expect(
            storageScaffold().backgroundColor,
            const Color(0xFF111827),
            reason: 'Expected dark background on mobile $label tab',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'Desktop Resize: Minimizing window hides sidebar behind menu icon and opens blurred drawer cleanly',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        try {
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.resetPhysicalSize());

          // 1. Start at full desktop width (>= 960px): permanent sidebar visible
          tester.view.physicalSize = const Size(1440, 900);
          await tester.pumpWidget(
            const ProviderScope(
              child: MaterialApp(
                home: MacOsStoragePage(
                  accountEmail: 'ravinew2004@bnxmail.com',
                  backButtonTooltip: 'Back to Account',
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('APPLICATION STORAGE'), findsOneWidget);
          expect(find.byIcon(Icons.menu_rounded), findsNothing);

          // 2. Resize/minimize window down to 820x780 (matching compact desktop window)
          tester.view.physicalSize = const Size(820, 780);
          await tester.pumpAndSettle();

          // Left sidebar is hidden behind hamburger line icon; back arrow stays accessible
          expect(find.text('APPLICATION STORAGE'), findsNothing);
          expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
          expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);

          // 2-column Application Storage grid: BNX Mail and Cliks share row 1 top coordinate,
          // while Cliks Business wraps below them cleanly with zero overflow.
          final bnxTop = tester.getTopLeft(find.text('BNX Mail').first).dy;
          final cliksTop = tester.getTopLeft(find.text('Cliks').first).dy;
          final cliksBizTop =
              tester.getTopLeft(find.text('Cliks Business').first).dy;
          expect(bnxTop, closeTo(cliksTop, 4.0));
          expect(cliksBizTop, greaterThan(bnxTop + 40));
          expect(tester.takeException(), isNull);

          // 3. Tap the menu icon to reveal the slide-over drawer with blurred overlay
          await tester.tap(find.byIcon(Icons.menu_rounded));
          await tester.pumpAndSettle();

          expect(find.text('BETA'), findsOneWidget);
          expect(find.text('STORAGE ECOSYSTEM'), findsOneWidget);
          expect(find.text('APPLICATION STORAGE'), findsOneWidget);
          expect(find.textContaining('Sign Out ('), findsOneWidget);
          expect(find.byType(BackdropFilter), findsOneWidget);

          // Close via close button, then reopen and navigate to Cliks Business
          await tester.tap(find.byIcon(Icons.close_rounded));
          await tester.pumpAndSettle();
          expect(find.text('STORAGE ECOSYSTEM'), findsNothing);

          await tester.tap(find.byIcon(Icons.menu_rounded));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Cliks Business').last);
          await tester.pumpAndSettle();

          expect(find.text('STORAGE ECOSYSTEM'), findsNothing);
          expect(find.text('Cliks Business Storage'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Test BNX Mail and Storage Usage & Settings in minimized 820x780 window
          for (final label in ['BNX Mail', 'Storage Usage', 'Recycle Bin', 'Manage Apps', 'Settings']) {
            await tester.tap(find.byIcon(Icons.menu_rounded));
            await tester.pumpAndSettle();
            await tester.tap(find.text(label).last);
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Unexpected overflow/exception on $label at 820x780',
            );
          }

          // Expand window back to 1440x900: permanent sidebar returns automatically
          tester.view.physicalSize = const Size(1440, 900);
          await tester.pumpAndSettle();
          expect(find.text('APPLICATION STORAGE'), findsOneWidget);
          expect(find.byIcon(Icons.menu_rounded), findsNothing);
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'Manage Apps cards launch exact external URLs for Bnx mail, Cliks, and Cliks Business',
      (tester) async {
        final launchedUrls = <String>[];
        MacOsStoragePage.debugUrlLauncherOverride = (url) async {
          launchedUrls.add(url);
          return true;
        };
        addTearDown(() => MacOsStoragePage.debugUrlLauncherOverride = null);

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: MacOsStoragePage(
                backButtonTooltip: 'Back to Account',
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // 1. Navigate to Storage Management -> Manage Apps
        await tester.tap(find.text('Manage Apps').first);
        await tester.pumpAndSettle();

        expect(find.text('Connected App Allocation Limits'), findsOneWidget);

        await tester.ensureVisible(find.text('Bnx mail').first);
        await tester.tap(find.text('Bnx mail').first);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Cliks').last);
        await tester.tap(find.text('Cliks').last);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Cliks Business').last);
        await tester.tap(find.text('Cliks Business').last);
        await tester.pumpAndSettle();

        expect(launchedUrls, [
          'https://bnxmail.com/',
          'https://cliks.beta-softnet.com/',
          'https://cliksbusiness.com/',
        ]);

        // 2. Also verify Settings -> Manage Apps launches the same URLs
        launchedUrls.clear();
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Manage Apps').at(1));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Bnx mail').first);
        await tester.tap(find.text('Bnx mail').first);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Cliks').last);
        await tester.tap(find.text('Cliks').last);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Cliks Business').last);
        await tester.tap(find.text('Cliks Business').last);
        await tester.pumpAndSettle();

        expect(launchedUrls, [
          'https://bnxmail.com/',
          'https://cliks.beta-softnet.com/',
          'https://cliksbusiness.com/',
        ]);
      },
    );
  });
}
