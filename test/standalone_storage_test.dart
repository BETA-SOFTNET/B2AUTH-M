import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:b2auth/standalone_macos_storage/standalone_macos_storage.dart';
import 'package:b2auth/manage_account_api_bundle/screens/manage_account_screen.dart';
import 'package:b2auth/core/services/local_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempStoreDir;

  setUpAll(() async {
    tempStoreDir = await Directory.systemTemp.createTemp(
      'b2auth_storage_test_',
    );
    await File('${tempStoreDir.path}/.bnx_local_store.json').writeAsString(
      jsonEncode({
        'bnx_user_settings_chandran123@bnxmail.com': jsonEncode({
          'name': 'ravi kumar',
        }),
      }),
    );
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

  group('Standalone Storage Models & Repository Unit Tests', () {
    test('StorageQuota model deserializes accurately and computes metrics', () {
      final json = {
        'email': 'ravinew2004@bnxmail.com',
        'storageLimit': 5368709120, // 5.0 GB
        'storageUsed': 10276044, // 9.80 MB
        'storagePercentage': 0.1914,
      };

      final quota = StorageQuota.fromJson(json);

      expect(quota.email, 'ravinew2004@bnxmail.com');
      expect(quota.storageLimit, 5368709120);
      expect(quota.storageUsed, 10276044);
      expect(quota.storagePercentage, closeTo(0.1914, 0.001));
      expect(quota.fraction, closeTo(0.001914, 0.0001));
      expect(quota.usedFormatted, contains('MB'));
      expect(quota.limitFormatted, contains('GB'));
      expect(quota.status, 'Normal');
      expect(quota.statusColor, const Color(0xFF10B981));
    });

    test('VaultFile model handles file details and formatting', () {
      final json = {
        'id': 1042,
        'filename': 'q3_backup.zip',
        'contentType': 'application/zip',
        'size': 10485760, // 10 MB
        'createdAt': '2026-10-15T14:32:00.000Z',
      };

      final file = VaultFile.fromJson(json);

      expect(file.id, 1042);
      expect(file.filename, 'q3_backup.zip');
      expect(file.contentType, 'application/zip');
      expect(file.size, 10485760);
      expect(file.sizeFormatted, contains('MB'));
    });
    test(
      'TokenService resolves account-specific tokens without bleeding across accounts',
      () async {
        await TokenService.saveTokens(
          accessToken: 'token_user_a',
          email: 'usera@bnxmail.com',
        );
        await TokenService.saveTokens(
          accessToken: 'token_user_b',
          email: 'userb@bnxmail.com',
        );

        final tokenA = await TokenService.getAccessToken('usera@bnxmail.com');
        final tokenB = await TokenService.getAccessToken('userb@bnxmail.com');

        expect(tokenA, 'token_user_a');
        expect(tokenB, 'token_user_b');
        expect(tokenA, isNot(equals(tokenB)));
      },
    );

    test(
      'TokenService externalTokenResolver resolves switched account token without bleeding',
      () async {
        TokenService.externalTokenResolver = ([String? email]) async {
          if (email == 'itsokletssee123@bnxmail.com') return 'host_tok_itsok';
          if (email == 'chandran123@bnxmail.com') return 'host_tok_chandran';
          return null;
        };
        addTearDown(() => TokenService.externalTokenResolver = null);

        final resolvedItsok = await TokenService.getAccessToken(
          'itsokletssee123@bnxmail.com',
        );
        final resolvedUnknown = await TokenService.getAccessToken(
          'nobody@bnxmail.com',
        );

        expect(resolvedItsok, 'host_tok_itsok');
        expect(resolvedUnknown, isNull);
      },
    );

    test(
      'ApiClient refreshes 401 token once across concurrent Storage and Vault requests',
      () async {
        await TokenService.saveTokens(
          accessToken: 'stale_access_token',
          refreshToken: 'valid_refresh_token',
          email: 'itsokletssee123@bnxmail.com',
        );

        final prevBaseUrl = ApiClient.baseUrl;
        int refreshCalls = 0;
        int quotaAttempts = 0;
        int vaultAttempts = 0;

        final prevOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        ApiClient.setBaseUrl('http://127.0.0.1:${server.port}');

        server.listen((HttpRequest req) async {
          final auth = req.headers.value('authorization') ?? '';
          if (req.uri.path == '/api/auth/refresh' && req.method == 'POST') {
            refreshCalls++;
            final bodyStr = await utf8.decoder.bind(req).join();
            final payload = jsonDecode(bodyStr) as Map<String, dynamic>;
            if (payload['refreshToken'] == 'valid_refresh_token') {
              req.response
                ..statusCode = 200
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode({
                    'success': true,
                    'data': {
                      'accessToken': 'fresh_access_token',
                      'refreshToken': 'fresh_refresh_token',
                    },
                  }),
                );
            } else {
              req.response.statusCode = 401;
            }
          } else if (req.uri.path == '/api/mail/storage-quota') {
            quotaAttempts++;
            if (auth == 'Bearer fresh_access_token') {
              req.response
                ..statusCode = 200
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode({
                    'success': true,
                    'data': {
                      'email': 'itsokletssee123@bnxmail.com',
                      'storageLimit': 5368709120,
                      'storageUsed': 1048576,
                      'storagePercentage': 0.02,
                    },
                  }),
                );
            } else {
              req.response
                ..statusCode = 401
                ..headers.contentType = ContentType.json
                ..write(jsonEncode({'message': 'Unauthorized'}));
            }
          } else if (req.uri.path == '/api/vault') {
            vaultAttempts++;
            if (auth == 'Bearer fresh_access_token') {
              req.response
                ..statusCode = 200
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode({
                    'success': true,
                    'data': [
                      {
                        'id': 77,
                        'filename': 'mail_backup.zip',
                        'contentType': 'application/zip',
                        'size': 2048,
                        'createdAt': '2026-12-01T10:00:00.000Z',
                      },
                    ],
                  }),
                );
            } else {
              req.response
                ..statusCode = 401
                ..headers.contentType = ContentType.json
                ..write(jsonEncode({'message': 'Unauthorized'}));
            }
          } else {
            req.response.statusCode = 404;
          }
          await req.response.close();
        });

        try {
          final results = await Future.wait([
            StorageRepository.fetchStorageQuota('itsokletssee123@bnxmail.com'),
            VaultRepository.listVaultFiles('itsokletssee123@bnxmail.com'),
          ]);

          final quota = results[0] as StorageQuota;
          final files = results[1] as List<VaultFile>;

          expect(quota.email, 'itsokletssee123@bnxmail.com');
          expect(quota.storageUsed, 1048576);
          expect(files.length, 1);
          expect(files.first.filename, 'mail_backup.zip');
          expect(refreshCalls, 1);
          expect(quotaAttempts, 2);
          expect(vaultAttempts, 2);
          expect(
            await TokenService.getAccessToken('itsokletssee123@bnxmail.com'),
            'fresh_access_token',
          );
        } finally {
          ApiClient.setBaseUrl(prevBaseUrl);
          HttpOverrides.global = prevOverrides;
          await server.close(force: true);
        }
      },
    );
  });

  group('MacOsStoragePage Widget & Interaction Tests', () {
    testWidgets(
      'MacOsStoragePage mounts and renders header and navigation tabs',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: MacOsStoragePage(backButtonTooltip: 'Back to Account'),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Header verification
        expect(find.byType(MacOsStoragePage), findsOneWidget);
        expect(find.text('Beta'), findsWidgets);

        // Verify back button is present near beta logo on desktop / all OS platforms
        final backButtonFinder = find.byIcon(Icons.arrow_back_rounded);
        expect(backButtonFinder, findsWidgets);

        // Verify tabs exist
        expect(find.text('BNX Mail'), findsWidgets);
        expect(find.text('Cliks'), findsWidgets);
        expect(find.text('Cliks Business'), findsWidgets);
        expect(find.text('Recycle Bin'), findsWidgets);
        expect(find.text('Settings'), findsWidgets);
      },
    );

    testWidgets('Tapping sidebar items switches views in MacOsStoragePage', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: MacOsStoragePage(backButtonTooltip: 'Back to Account'),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Click on Recycle Bin in the sidebar
      final recycleBinTab = find.text('Recycle Bin');
      expect(recycleBinTab, findsWidgets);
      await tester.tap(recycleBinTab.first);
      await tester.pumpAndSettle();

      // Verify Recycle Bin content displays
      expect(find.textContaining('Recycle Bin'), findsWidgets);

      // Click on Settings in sidebar
      final settingsTab = find.text('Settings');
      expect(settingsTab, findsWidgets);
      await tester.tap(settingsTab.first);
      await tester.pumpAndSettle();

      // Verify Settings options display
      expect(find.textContaining('Storage Unit'), findsWidgets);

      // Return Home and open Cliks from the Home Application Storage card
      expect(find.text('APPLICATION STORAGE'), findsNothing);
      await tester.tap(find.text('Home').first);
      await tester.pumpAndSettle();

      final cliksDetails = find.text('View Details').at(1);
      await tester.ensureVisible(cliksDetails);
      await tester.tap(cliksDetails);
      await tester.pumpAndSettle();

      // Verify Cliks Storage view displays (Image 1 & 2)
      expect(find.text('Cliks Storage'), findsOneWidget);
      expect(
        find.text('Track how your 1 GB storage is used in Cliks.'),
        findsOneWidget,
      );
      expect(find.text('Typical Storage Share'), findsWidgets);
      expect(find.text('Books & Accounting'), findsOneWidget);
      expect(find.text('35%'), findsOneWidget);
      expect(find.text('Finance & Investments'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(
        find.textContaining(
          'Keep your storage light! Review cache logs, large attachments, or database backups inside Cliks.',
        ),
        findsOneWidget,
      );

      // Return Home and open Cliks Business from the Home Application Storage card
      await tester.tap(find.text('Home').first);
      await tester.pumpAndSettle();

      final cliksBusinessDetails = find.text('View Details').at(2);
      await tester.ensureVisible(cliksBusinessDetails);
      await tester.tap(cliksBusinessDetails);
      await tester.pumpAndSettle();

      // Verify Cliks Business Storage view displays (Image 3 & 4)
      expect(find.text('Cliks Business Storage'), findsOneWidget);
      expect(
        find.text('Track how your 1 GB storage is used in Cliks Business.'),
        findsOneWidget,
      );
      expect(find.text('Storage by Category'), findsOneWidget);
      expect(find.text('Audit & Tax (FIN-PRO)'), findsOneWidget);
      expect(find.text('Sales & Purchases'), findsOneWidget);
      expect(find.text('0%'), findsWidgets);
      expect(
        find.textContaining(
          'Keep your storage light! Review cache logs, large attachments, or database backups inside Cliks Business.',
        ),
        findsOneWidget,
      );
    });
    testWidgets(
      'MacOsStoragePage mounts and renders for specific accountEmail',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: MacOsStoragePage(
                accountEmail: 'chandran123@bnxmail.com',
                backButtonTooltip: 'Back to Account',
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(MacOsStoragePage), findsOneWidget);
        expect(find.text('ravi kumar'), findsOneWidget);
      },
    );

    testWidgets('Tapping back button near Beta logo invokes onBack callback', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      bool backCalled = false;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: MacOsStoragePage(
              backButtonTooltip: 'Back to Account',
              onBack: () => backCalled = true,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final backBtn = find.byIcon(Icons.arrow_back_rounded);
      expect(backBtn, findsOneWidget);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();

      expect(backCalled, isTrue);
    });
  });

  group('ManageAccountScreen Account Storage Integration', () {
    testWidgets('Tapping Account storage in sidebar opens MacOsStoragePage', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: ManageAccountScreen(initialTab: 0)),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Sidebar has 'Account storage'
      final accountStorageTab = find.text('Account storage').first;
      expect(accountStorageTab, findsOneWidget);

      await tester.tap(accountStorageTab);
      await tester.pumpAndSettle();

      // Verify MacOsStoragePage is pushed
      expect(find.byType(MacOsStoragePage), findsOneWidget);
    });

    testWidgets(
      'Manage storage action on Overview card pushes MacOsStoragePage',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: ManageAccountScreen(initialTab: 0)),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // Scroll until 'Manage storage' is visible
        final manageStorageAction = find.text('Manage storage');
        expect(manageStorageAction, findsOneWidget);

        await tester.scrollUntilVisible(
          manageStorageAction,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        // Tap Manage storage
        await tester.tap(manageStorageAction);
        await tester.pumpAndSettle();

        // Verify MacOsStoragePage has appeared
        expect(find.byType(MacOsStoragePage), findsOneWidget);
      },
    );
  });
}
