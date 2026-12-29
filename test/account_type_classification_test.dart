import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:b2auth/core/models/user_account.dart';
import 'package:b2auth/core/providers/account_provider.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/macos/screens/macos_dashboard_view.dart';
import 'package:b2auth/screens/auth/notifiers/auth_notifier.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
  });

  group('Dynamic AccountType API parsing unit tests', () {
    test('UserAccount.fromMap parses BUSINESS and PERSONAL dynamically from API map', () {
      final businessAcc = UserAccount.fromMap({
        'id': '149',
        'email': 'ravinew2004@bnxmail.com',
        'name': 'Ravi Kumar C',
        'accountType': 'BUSINESS',
        'role': 'ORG_ADMIN',
      });
      expect(businessAcc.type, equals(AccountType.business));
      expect(businessAcc.isBusiness, isTrue);
      expect(businessAcc.isPersonal, isFalse);
      expect(businessAcc.accountTypeDisplay, equals('BUSINESS'));

      final personalAcc = UserAccount.fromMap({
        'id': '575',
        'email': 'chandran123@bnxmail.com',
        'name': 'ravi kumar',
        'accountType': 'PERSONAL',
      });
      expect(personalAcc.type, equals(AccountType.personal));
      expect(personalAcc.isBusiness, isFalse);
      expect(personalAcc.isPersonal, isTrue);
      expect(personalAcc.accountTypeDisplay, equals('PERSONAL'));
    });
  });

  group('MacOsDashboardView dynamic account classification widget tests', () {
    testWidgets('Dashboard renders separate BUSINESS and PERSONAL groups in All Accounts', (
      WidgetTester tester,
    ) async {
      final businessAcc = UserAccount(
        id: '1',
        name: 'Ravi Kumar C',
        displayName: 'Ravi Kumar C',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.business,
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

      final personalAcc = UserAccount(
        id: '2',
        name: 'ravi kumar',
        displayName: 'ravi kumar',
        username: 'chandran123',
        email: 'chandran123@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.personal,
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

      final provider = AccountProvider();
      provider.addAccount(businessAcc);
      provider.addAccount(personalAcc);
      provider.switchAccount(personalAcc.id);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: MacOsDashboardView(selectedFilterIndex: 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check that both section headers exist dynamically
      expect(find.text('BUSINESS ACCOUNTS'), findsOneWidget);
      expect(find.text('PERSONAL ACCOUNTS'), findsOneWidget);

      // Check both accounts are present
      expect(find.text('ravinew2004@bnxmail.com'), findsOneWidget);
      expect(find.text('chandran123@bnxmail.com'), findsNWidgets(2)); // Primary and list card
    });

    testWidgets('Dashboard filters strictly by Business Account tab', (
      WidgetTester tester,
    ) async {
      final businessAcc = UserAccount(
        id: '1',
        name: 'Ravi Kumar C',
        displayName: 'Ravi Kumar C',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.business,
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

      final personalAcc = UserAccount(
        id: '2',
        name: 'ravi kumar',
        displayName: 'ravi kumar',
        username: 'chandran123',
        email: 'chandran123@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.personal,
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

      final provider = AccountProvider();
      provider.addAccount(businessAcc);
      provider.addAccount(personalAcc);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: MacOsDashboardView(selectedFilterIndex: 2), // Business filter
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Should show BUSINESS ACCOUNTS header and only the business account in the identity cards
      expect(find.text('BUSINESS ACCOUNTS'), findsOneWidget);
      expect(find.text('PERSONAL ACCOUNTS'), findsNothing);
      expect(find.text('ravinew2004@bnxmail.com'), findsOneWidget);
    });

    testWidgets('Dashboard filters strictly by Personal Account tab', (
      WidgetTester tester,
    ) async {
      final businessAcc = UserAccount(
        id: '1',
        name: 'Ravi Kumar C',
        displayName: 'Ravi Kumar C',
        username: 'ravinew2004',
        email: 'ravinew2004@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.business,
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

      final personalAcc = UserAccount(
        id: '2',
        name: 'ravi kumar',
        displayName: 'ravi kumar',
        username: 'chandran123',
        email: 'chandran123@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.personal,
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

      final provider = AccountProvider();
      provider.addAccount(businessAcc);
      provider.addAccount(personalAcc);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: MacOsDashboardView(selectedFilterIndex: 3), // Personal filter
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Should show PERSONAL ACCOUNTS header and only the personal account
      expect(find.text('PERSONAL ACCOUNTS'), findsOneWidget);
      expect(find.text('BUSINESS ACCOUNTS'), findsNothing);
    });

    test('UserAccount.fromMap parses CHILD dynamically from API map', () {
      final childAcc = UserAccount.fromMap({
        'id': '901',
        'email': 'childravi1@bnxmail.com',
        'name': 'Ravi Child',
        'accountType': 'CHILD',
      });
      expect(childAcc.type, equals(AccountType.child));
      expect(childAcc.isChild, isTrue);
      expect(childAcc.isPersonal, isFalse);
      expect(childAcc.isBusiness, isFalse);
      expect(childAcc.accountTypeDisplay, equals('CHILD'));
    });

    testWidgets('Dashboard classifies CHILD accounts under CHILD ACCOUNTS and not PERSONAL ACCOUNTS', (
      WidgetTester tester,
    ) async {
      final personalAcc = UserAccount(
        id: 'p1',
        name: 'Ravi',
        displayName: 'Ravi',
        username: 'ravi',
        email: 'ravi@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.personal,
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );
      final childAcc = UserAccount(
        id: 'c1',
        name: 'Ravi Child',
        displayName: 'Ravi Child',
        username: 'childravi1',
        email: 'childravi1@bnxmail.com',
        avatarLetter: 'R',
        type: AccountType.child,
        createdAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

      final provider = AccountProvider()
        ..addAccount(personalAcc)
        ..addAccount(childAcc);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: MacOsDashboardView(selectedFilterIndex: 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PERSONAL ACCOUNTS'), findsOneWidget);
      expect(find.text('CHILD ACCOUNTS'), findsOneWidget);

      // Child filter tab (selectedFilterIndex: 4) shows only child account
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            ChangeNotifierProvider(create: (_) => AuthNotifier()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: MacOsDashboardView(selectedFilterIndex: 4),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CHILD ACCOUNTS'), findsOneWidget);
      expect(find.text('childravi1@bnxmail.com'), findsWidgets);
      expect(find.text('ravi@bnxmail.com'), findsNothing);
    });
  });
}
