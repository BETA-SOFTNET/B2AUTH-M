import 'package:b2auth/screens/dashboard/linked_apps_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('LinkedAppsPage renders asset logos and aligns cleanly on narrow mobile screen', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: LinkedAppsPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Linked Applications'), findsOneWidget);
    expect(find.text('Bnxmail'), findsOneWidget);
    expect(find.text('cliks business'), findsOneWidget);
    expect(find.text('cliks'), findsOneWidget);
    expect(find.text('Bit tool'), findsOneWidget);

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    final assetNames = images
        .map((img) => img.image)
        .whereType<AssetImage>()
        .map((asset) => asset.assetName)
        .toList();

    expect(assetNames, contains('assets/bnx_mail_logo.png'));
    expect(assetNames, contains('assets/cliks_business_img.png'));
    expect(assetNames, contains('assets/cliks_logo.png'));
    expect(assetNames, contains('assets/bit_tool_logo.png'));

    // Open Inspect modal for cliks business and confirm logo renders cleanly there too
    final inspectButtons = find.text('Inspect');
    expect(inspectButtons, findsNWidgets(4));
    await tester.tap(inspectButtons.at(1));
    await tester.pumpAndSettle();

    expect(find.text('OAuth 2.0 Integration Details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
