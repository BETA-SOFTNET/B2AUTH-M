import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/standalone_macos_storage/standalone_macos_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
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
      'Mobile: Top tab bar navigates Storage & Settings cleanly in Dark mode without overflow',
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

        // Scroll mobile top tab bar to reveal Settings and tap it
        final mobileTabList = find.byType(ListView).first;
        await tester.dragUntilVisible(
          find.text('Settings'),
          mobileTabList,
          const Offset(-120, 0),
        );
        await tester.ensureVisible(find.text('Settings').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Settings').first);
        await tester.pumpAndSettle();

        // Check sub-tabs in mobile Settings
        final privacyPill = find.text('Privacy & Control').first;
        await tester.ensureVisible(privacyPill);
        await tester.tap(privacyPill);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final manageAppsPill = find.text('Manage Apps').at(1);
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

        // Cycle key mobile Storage tabs in Dark mode and ensure no layout overflow
        for (final entry in [
          ('Home', const Offset(150, 0)),
          ('Usage', const Offset(-120, 0)),
          ('Recycle Bin', const Offset(-120, 0)),
          ('Settings', const Offset(-120, 0)),
        ]) {
          final label = entry.$1;
          final delta = entry.$2;
          await tester.dragUntilVisible(
            find.text(label),
            mobileTabList,
            delta,
          );
          await tester.ensureVisible(find.text(label).first);
          await tester.pumpAndSettle();
          await tester.tap(find.text(label).first);
          await tester.pumpAndSettle();
          expect(
            storageScaffold().backgroundColor,
            const Color(0xFF111827),
            reason: 'Expected dark background on mobile $label tab',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
