import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:b2auth/core/models/user_account.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/manage_account_api_bundle/core/network/token_service.dart';
import 'package:b2auth/manage_account_api_bundle/screens/manage_account_screen.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
  });

  testWidgets('ManageAccountScreen mounts and renders top bar and tabs', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: ManageAccountScreen(initialTab: 0),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify presence of Account title in top bar
    expect(find.textContaining('Account'), findsWidgets);
    // Verify presence of Home tab
    expect(find.text('Home'), findsWidgets);
    // Verify presence of Personal info tab
    expect(find.text('Personal info'), findsWidgets);
    // Verify presence of Account storage tab
    expect(find.text('Account storage'), findsWidgets);
    // Verify B2Auth tab is removed
    expect(find.text('B2Auth'), findsNothing);
  });

  testWidgets('ManageAccountScreen mobile 360x780 renders Signing in to BNX without overflow and omits B2Auth tab', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: ManageAccountScreen(initialTab: 0),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('B2Auth'), findsNothing);
    await tester.ensureVisible(find.text('Protect your account'));
    await tester.tap(find.text('Protect your account'));
    await tester.pumpAndSettle();

    expect(find.text('Signing in to BNX'), findsOneWidget);
    await tester.ensureVisible(find.text('2-Step Verification'));
    await tester.pumpAndSettle();
    expect(find.text('2-Step Verification'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('AccountProvider.signOutCurrentAccount switches to next account or clears when last', () async {
    final provider = AccountProvider();
    final acc1 = UserAccount(
      id: 'id-1',
      name: 'Ravi Kumar',
      displayName: 'Ravi Kumar',
      username: 'ravinew2004',
      email: 'ravinew2004@bnxmail.com',
      avatarLetter: 'R',
      createdAt: DateTime.now(),
      lastUsed: DateTime.now(),
      type: AccountType.personal,
      token: 'tok-1',
    );
    final acc2 = UserAccount(
      id: 'id-2',
      name: 'Ram Krish',
      displayName: 'Ram Krish',
      username: 'ramkrish025',
      email: 'ramkrish025@bnxmail.com',
      avatarLetter: 'R',
      createdAt: DateTime.now(),
      lastUsed: DateTime.now(),
      type: AccountType.personal,
      token: 'tok-2',
    );
    provider.addAccount(acc1);
    provider.addAccount(acc2);
    provider.switchAccount(acc2.id);
    expect(provider.selectedAccount?.email, 'ramkrish025@bnxmail.com');

    // Sign out of current (ramkrish025) -> automatically switches to ravinew2004
    final hasRemaining = await provider.signOutCurrentAccount();
    expect(hasRemaining, isTrue);
    expect(provider.selectedAccount?.email, 'ravinew2004@bnxmail.com');

    // Sign out of last account -> returns false and clears accounts
    final hasMore = await provider.signOutCurrentAccount();
    expect(hasMore, isFalse);
    expect(provider.selectedAccount, isNull);
    expect(provider.accounts, isEmpty);
  });

  testWidgets('ManageAccountScreen shows requested accountEmail instead of older first account', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await LocalStorageService.saveAccounts([
      UserAccount(
        id: 'id-1',
        name: 'Ravi Kumar',
        displayName: 'Ravi Kumar',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
        type: AccountType.personal,
      ),
      UserAccount(
        id: 'id-2',
        name: 'Ram Krish',
        displayName: 'Ram Krish',
        username: 'ramkrish025',
        email: 'ramkrish025@bnxmail.com',
        avatarLetter: 'R',
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
        type: AccountType.personal,
      ),
    ]);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: ManageAccountScreen(
            initialTab: 0,
            accountEmail: 'ramkrish025@bnxmail.com',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('ramkrish025@bnxmail.com'), findsWidgets);
    expect(find.textContaining('Welcome, Ram'), findsOneWidget);
  });

  test('Multi-Account Avatar isolation: avatar does not bleed across accounts', () async {
    // 1. Account 1 has a custom avatar URL
    const email1 = 'account1@bnxmail.com';
    const avatar1 = 'https://api.bnxmail.com/api/users/profile-picture/account1';
    await TokenService.saveUserAvatar(email1, avatar1);

    // 2. Account 2 has NO avatar URL
    const email2 = 'account2@bnxmail.com';

    // Verify Account 1 returns its avatar
    final res1 = await TokenService.getUserAvatar(email1);
    expect(res1, equals(avatar1));

    // Verify Account 2 returns NULL and does NOT bleed Account 1's avatar
    final res2 = await TokenService.getUserAvatar(email2);
    expect(res2, isNull);

    // 3. Save a distinct avatar for Account 3
    const email3 = 'account3@bnxmail.com';
    const avatar3 = 'https://api.bnxmail.com/api/users/profile-picture/account3';
    await TokenService.saveUserAvatar(email3, avatar3);

    expect(await TokenService.getUserAvatar(email3), equals(avatar3));
    expect(await TokenService.getUserAvatar(email1), equals(avatar1));
    expect(await TokenService.getUserAvatar(email2), isNull);
  });

  group('ManageAccountScreen Responsive Sidebar & Dialog Tests', () {
    testWidgets('Sidebar expands with labels on wide width (1280x800)', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;

      try {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: ManageAccountScreen(initialTab: 0),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('YOUR ACCOUNTS'), findsOneWidget);
        expect(find.text('Sign out'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    });

    testWidgets('Sidebar collapses to 68px compact rail on narrow width (720x600)', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      tester.view.physicalSize = const Size(720, 600);
      tester.view.devicePixelRatio = 1.0;

      try {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: ManageAccountScreen(initialTab: 0),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // In compact mode (< 960px), expanded section title 'YOUR ACCOUNTS' is hidden
        expect(find.text('YOUR ACCOUNTS'), findsNothing);
        // Tooltips and icon buttons are present
        expect(find.byIcon(Icons.home_outlined), findsWidgets);
        expect(find.byIcon(Icons.logout_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    });

    testWidgets('Sidebar does not overflow on small window height (720x350)', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      tester.view.physicalSize = const Size(720, 350);
      tester.view.devicePixelRatio = 1.0;

      try {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: ManageAccountScreen(initialTab: 0),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Ensures SingleChildScrollView prevents vertical overflow
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    });

    testWidgets('Edit dialog triggers submission on keyboard Enter', (tester) async {
      bool submitted = false;
      final controller = TextEditingController(text: 'Initial Name');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) {
                        void submit() {
                          submitted = true;
                          Navigator.pop(ctx);
                        }

                        return AlertDialog(
                          title: const Text('Update Full Name'),
                          content: TextField(
                            controller: controller,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => submit(),
                            autofocus: true,
                          ),
                          actions: [
                            FilledButton(
                              onPressed: submit,
                              child: const Text('Save'),
                            ),
                          ],
                        );
                      },
                    );
                  },
                  child: const Text('Open Dialog'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Update Full Name'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Ravi Kumar Updated');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(submitted, isTrue);
      expect(find.text('Update Full Name'), findsNothing);
    });

    testWidgets('Tapping NAME row navigates to Name sub-page and Cancel returns', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ManageAccountScreen(initialTab: 1), // Personal info tab
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify on Personal info tab
      expect(find.text('Basic info'), findsOneWidget);
      expect(find.text('NAME'), findsOneWidget);

      // Tap on NAME row
      await tester.tap(find.text('NAME'));
      await tester.pumpAndSettle();

      // Should now show Name sub-page (Image 4)
      expect(find.text('Changes to your name will be reflected across your BNX Account.'), findsOneWidget);
      expect(find.text('First name'), findsOneWidget);
      expect(find.text('Last name'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);

      // Tap Cancel to return
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Back to Basic info
      expect(find.text('Basic info'), findsOneWidget);
      expect(find.text('First name'), findsNothing);
    });

    testWidgets('Tapping NICKNAME and DISPLAY NAME rows opens their sub-pages', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ManageAccountScreen(initialTab: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap NICKNAME
      await tester.tap(find.text('NICKNAME'));
      await tester.pumpAndSettle();

      // Should show Nickname sub-page (Image 5)
      expect(find.text('Your nickname can be seen by people when you communicate with them.'), findsOneWidget);
      expect(find.text('Nickname'), findsWidgets);

      // Return via back arrow
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text('Basic info'), findsOneWidget);

      // Tap DISPLAY NAME
      await tester.tap(find.text('DISPLAY NAME'));
      await tester.pumpAndSettle();

      // Should show Display Name sub-page (Image 6)
      expect(find.text('Choose how you want your name to appear in profiles and emails.'), findsOneWidget);
      expect(find.text('Display Name'), findsWidgets);
    });

    testWidgets('Pressing Enter in sub-page saves details and returns to Personal info without clicking Save button', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ManageAccountScreen(initialTab: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap NICKNAME row
      await tester.tap(find.text('NICKNAME'));
      await tester.pumpAndSettle();

      expect(find.text('Your nickname can be seen by people when you communicate with them.'), findsOneWidget);

      // Enter new text in TextField
      final textFieldFinder = find.byType(TextField);
      expect(textFieldFinder, findsOneWidget);
      await tester.enterText(textFieldFinder, 'Ramani Team');
      await tester.pump();

      // Send Enter key (desktop keyboard Return)
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      // Verify sub-page automatically closed and returned to Basic info
      expect(find.text('Basic info'), findsOneWidget);
      expect(find.text('Your nickname can be seen by people when you communicate with them.'), findsNothing);
    });
  });
}
