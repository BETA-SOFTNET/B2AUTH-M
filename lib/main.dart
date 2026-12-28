import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, UncontrolledProviderScope;
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';
import 'core/auth/auth_controller.dart';
import 'core/network/api_client.dart';
import 'core/theme/app_theme.dart';
import 'screens/splash_screen.dart';
import 'core/services/local_storage_service.dart';
import 'core/providers/account_provider.dart';
import 'core/providers/settings_provider.dart';
import 'core/providers/notification_provider.dart';
import 'core/providers/security_provider.dart';
import 'core/providers/threat_provider.dart';
import 'core/providers/passkey_provider.dart';
import 'core/providers/zero_trust_provider.dart';
import 'services/location_provider.dart';
import 'screens/auth/notifiers/auth_notifier.dart';
import 'standalone_macos_storage/pages/macos_storage_page.dart';
import 'standalone_macos_storage/core/network/token_service.dart'
    as storage_token;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final ImagePickerPlatform imagePickerImplementation =
      ImagePickerPlatform.instance;
  if (imagePickerImplementation is ImagePickerAndroid) {
    imagePickerImplementation.useAndroidPhotoPicker = true;
  }

  await LocalStorageService.init();

  storage_token.TokenService.externalTokenResolver = ([String? email]) async {
    final clean = (email != null && email.trim().isNotEmpty)
        ? email.trim().toLowerCase()
        : (LocalStorageService.getString('active_email') ?? '')
            .trim()
            .toLowerCase();
    if (clean.isNotEmpty) {
      final tok = LocalStorageService.getString('token_$clean');
      if (tok != null && !storage_token.TokenService.isTokenExpired(tok)) {
        return tok;
      }
      for (final acc in LocalStorageService.getAccounts()) {
        if (acc.email.trim().toLowerCase() == clean) {
          final accTok = acc.token ?? LocalStorageService.getAccountToken(acc.id);
          if (accTok != null &&
              !storage_token.TokenService.isTokenExpired(accTok)) {
            return accTok;
          }
        }
      }
      final activeEmail =
          (LocalStorageService.getString('active_email') ?? '')
              .trim()
              .toLowerCase();
      if (activeEmail == clean) {
        final activeTok = LocalStorageService.getString('access_token');
        if (activeTok != null &&
            !storage_token.TokenService.isTokenExpired(activeTok)) {
          return activeTok;
        }
      }
      return null;
    }
    final activeTok = LocalStorageService.getString('access_token');
    if (activeTok != null &&
        !storage_token.TokenService.isTokenExpired(activeTok)) {
      return activeTok;
    }
    return null;
  };

  final providerContainer = ProviderContainer();
  ApiClient.onTokenRefresh = () =>
      providerContainer.read(authControllerProvider.notifier).refreshAccessTokenSingleFlight();

  runApp(
    UncontrolledProviderScope(
      container: providerContainer,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AccountProvider()),
          ChangeNotifierProvider(create: (_) => AuthNotifier()),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
          ChangeNotifierProvider(create: (_) => SecurityProvider()),
          ChangeNotifierProvider(create: (_) => LocationProvider()),
          ChangeNotifierProvider(create: (_) => ThreatProvider()),
          ChangeNotifierProvider(create: (_) => PasskeyProvider()),
          ChangeNotifierProvider(create: (_) => ZeroTrustProvider()),
        ],
        child: const B2AuthApp(),
      ),
    ),
  );
}

class B2AuthApp extends StatelessWidget {
  const B2AuthApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    
    return MaterialApp(
      title: 'B2Auth Dashboard',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: settings.themeMode,
      home: const SplashScreen(),
      routes: {
        '/storage': (context) {
          final email = ModalRoute.of(context)?.settings.arguments as String?;
          return MacOsStoragePage(
            accountEmail: email,
            onBack: () => Navigator.of(context).pop(),
            backButtonTooltip: 'Back to Account',
          );
        },
      },
    );
  }
}
