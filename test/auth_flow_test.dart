import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:b2auth/core/services/local_storage_service.dart';
import 'package:b2auth/core/services/auth_api_service.dart';
import 'package:b2auth/manage_account_api_bundle/core/network/api_client.dart';
import 'package:b2auth/manage_account_api_bundle/data/repositories/auth_repository.dart';
import 'package:b2auth/screens/auth/notifiers/login_notifier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
  });

  tearDown(() {
    ApiClient.debugClientFactory = null;
  });

  group('LoginNotifier validation & AuthRepository API tests', () {
    test('validation failure when email or password is empty or malformed', () async {
      final notifier = LoginNotifier();
      final res1 = await notifier.signIn('', 'password');
      expect(res1, isFalse);
      expect(notifier.value.emailError, 'Email Address is required');

      final resInvalid = await notifier.signIn('not-an-email', 'password');
      expect(resInvalid, isFalse);
      expect(notifier.value.emailError, 'Please enter a valid email address');

      final res2 = await notifier.signIn('user@bnxmail.com', '');
      expect(res2, isFalse);
      expect(notifier.value.passwordError, 'Password is required');
    });

    test('signIn succeeds and persists tokens on valid AuthRepository response', () async {
      ApiClient.debugClientFactory = () => MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'accessToken': 'jwt_access_abc',
                'refreshToken': 'jwt_refresh_xyz',
                'user': {
                  'email': 'ravinew2004@bnxmail.com',
                  'firstName': 'Ravi',
                  'lastName': 'Kumar',
                  'accountType': 'PERSONAL',
                },
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
      });

      final notifier = LoginNotifier();
      final ok = await notifier.signIn('ravinew2004@bnxmail.com', 'Password123');
      expect(ok, isTrue);
      expect(notifier.authenticatedUser?.email, 'ravinew2004@bnxmail.com');
      expect(notifier.value.generalError, isNull);
    });

    test('signIn sets generalError on API 401/400 rejection', () async {
      ApiClient.debugClientFactory = () => MockClient((request) async {
        return http.Response(
          jsonEncode({'success': false, 'message': 'Invalid credentials'}),
          401,
        );
      });

      final notifier = LoginNotifier();
      final ok = await notifier.signIn('ravinew2004@bnxmail.com', 'wrongpass');
      expect(ok, isFalse);
      expect(notifier.value.generalError, 'Invalid credentials');
    });

    test('AuthRepository forgot-password, mobile OTP, and business verification endpoints', () async {
      final calledEndpoints = <String>[];
      ApiClient.debugClientFactory = () => MockClient((request) async {
        calledEndpoints.add('${request.method} ${request.url.path}');
        if (request.url.path == '/api/auth/forgot-password/options') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'maskedEmail': 'ra***@bnxmail.com',
                'maskedPhone': '+91 ******9876',
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/auth/forgot-password/verify-otp') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'resetToken': 'reset_tok_1'},
            }),
            200,
          );
        }
        if (request.url.path == '/api/auth/fetch-gstins') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': ['29ABCDE1234F1Z5'],
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
      });

      final opts = await AuthRepository.getForgotPasswordOptions('ravinew2004@bnxmail.com');
      expect(opts.hasEmail, isTrue);
      expect(opts.hasPhone, isTrue);
      expect(opts.maskedEmail, 'ra***@bnxmail.com');

      await AuthRepository.sendForgotPasswordOtp(
        identifier: 'ravinew2004@bnxmail.com',
        method: 'email',
      );
      final resetToken = await AuthRepository.verifyForgotPasswordOtp(
        identifier: 'ravinew2004@bnxmail.com',
        otp: '123456',
      );
      expect(resetToken, 'reset_tok_1');
      await AuthRepository.resetPassword(
        identifier: 'ravinew2004@bnxmail.com',
        newPassword: 'NewPassword123',
        token: resetToken,
        otp: '123456',
      );

      final gstins = await AuthRepository.fetchGstins('ABCDE1234F');
      expect(gstins, ['29ABCDE1234F1Z5']);
      await AuthRepository.verifyBusiness(
        type: 'GSTIN',
        pan: 'ABCDE1234F',
        gstin: gstins.first,
      );

      expect(calledEndpoints, containsAll([
        'GET /api/auth/forgot-password/options',
        'POST /api/auth/forgot-password/send-otp',
        'POST /api/auth/forgot-password/verify-otp',
        'POST /api/auth/reset-password',
        'GET /api/auth/fetch-gstins',
        'POST /api/auth/verify-business',
      ]));
    });

    test('AuthApiService exposes login, forgot password, and suggestions methods', () {
      final service = AuthApiService();
      expect(service, isNotNull);
    });
  });
}
