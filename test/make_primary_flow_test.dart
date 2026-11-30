import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:b2auth/widgets/make_primary_dialogs.dart';

void main() {
  group('Make Primary UI & Dialog Tests', () {
    testWidgets('MakePrimaryButton renders crown icon and text cleanly', (tester) async {
      bool tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: MakePrimaryButton(
                onPressed: () => tapped = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Make Primary'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);

      await tester.tap(find.text('Make Primary'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('Step 1: Select Business Type renders both options', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MakePrimaryFlowDialog(),
          ),
        ),
      );

      expect(find.text('Select Business Type'), findsOneWidget);
      expect(
        find.text('Choose your business structure to proceed with primary account verification.'),
        findsOneWidget,
      );
      expect(find.text('Sole Proprietorship'), findsOneWidget);
      expect(
        find.text('For individual business owners & freelancers (Requires GSTIN)'),
        findsOneWidget,
      );
      expect(find.text('Organization'), findsOneWidget);
      expect(
        find.text('For registered companies, LLPs, etc. (Requires PAN)'),
        findsOneWidget,
      );
    });

    testWidgets('Step 2: Sole Proprietorship -> Verify GSTIN and Back navigation', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MakePrimaryFlowDialog(),
          ),
        ),
      );

      // Tap Sole Proprietorship card
      await tester.tap(find.text('Sole Proprietorship'));
      await tester.pumpAndSettle();

      // Verify Screen 2 elements
      expect(find.text('Verify GSTIN'), findsNWidgets(2)); // Title and button
      expect(
        find.text(
          'Please verify your active GSTIN to secure and upgrade this email as your primary business account.',
        ),
        findsOneWidget,
      );
      expect(find.text('Enter GSTIN'), findsOneWidget);
      expect(find.text('E.G. 22AAAAA0000A1Z5'), findsOneWidget);

      // Tap Back button
      final backButton = find.byTooltip('Back');
      expect(backButton, findsOneWidget);
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      // Returned to Step 1
      expect(find.text('Select Business Type'), findsOneWidget);
    });

    testWidgets('Step 3: Organization -> Verify Organization PAN and Fetch GSTINs', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MakePrimaryFlowDialog(),
          ),
        ),
      );

      // Tap Organization card
      await tester.tap(find.text('Organization'));
      await tester.pumpAndSettle();

      // Verify Screen 3 elements
      expect(find.text('Verify Organization PAN'), findsOneWidget);
      expect(
        find.text(
          "Please verify your organization's PAN to link this email as your primary business account.",
        ),
        findsOneWidget,
      );
      expect(find.text('Organization PAN Number'), findsOneWidget);
      expect(find.text('ENTER 10-DIGIT PAN'), findsOneWidget);
      expect(find.text('Fetch GSTINs'), findsOneWidget);
      expect(find.text('Complete Verification'), findsOneWidget);

      // Test Fetch GSTINs validation
      await tester.tap(find.text('Fetch GSTINs'));
      await tester.pumpAndSettle();
      expect(find.text('Enter complete 10-digit PAN first'), findsOneWidget);

      // Enter valid 10-digit PAN
      await tester.enterText(find.byType(TextField), 'ABCDE1234F');
      await tester.tap(find.text('Fetch GSTINs'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('1 active GSTIN found linked to ABCDE1234F'), findsOneWidget);

      // Tap Back button
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Select Business Type'), findsOneWidget);
    });

    testWidgets('Zero overflow check across phone (360x640) resolution', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MakePrimaryFlowDialog(),
          ),
        ),
      );

      expect(tester.takeException(), isNull);

      // Navigate to GSTIN step on small screen
      await tester.tap(find.text('Sole Proprietorship'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Back to step 1
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      // Navigate to PAN step on small screen
      await tester.tap(find.text('Organization'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
