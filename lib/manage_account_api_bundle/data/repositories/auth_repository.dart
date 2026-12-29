import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/token_service.dart';
import '../../models/user_model.dart';
import 'user_repository.dart';

/// Handles all authentication API calls.
/// Saves/clears tokens after successful login/logout.
class AuthRepository {
  /// Optional callback to retrieve FCM / push notification token if used by the app.
  static String? Function()? fcmTokenProvider;
  // ── Login ────────────────────────────────────────────────────────────────

  /// Authenticates the user and persists tokens.
  /// Returns the [UserModel] on success.
  /// Throws [TwoFactorRequiredException] if 2FA is enabled on the account.
  /// Throws [ApiException] on failure.
  static Future<UserModel> login(String email, String password) async {
    final res = await ApiClient.post(
      '/api/auth/login',
      body: {'email': email, 'password': password},
      auth: false,
    );
    final data = res['data'] as Map<String, dynamic>? ?? res;
    final status = data['status']?.toString().toUpperCase();
    final tempToken = data['tempToken']?.toString() ?? '';

    if (status == '2FA_REQUIRED' ||
        data['twoFactorRequired'] == true ||
        data['requires2fa'] == true) {
      if (tempToken.isEmpty) {
        throw const ApiException(
          statusCode: 400,
          message: 'Missing 2FA session token from server',
        );
      }
      throw TwoFactorRequiredException(
        tempToken: tempToken,
        email: email,
        message: res['message']?.toString() ?? 'Two-factor authentication required',
      );
    }

    return _finalizeLoginResponse(data, email);
  }

  /// Verifies a 6-digit TOTP authenticator code or single-use backup recovery
  /// code (`XXXX-XXXX`) for a 2FA-challenged login (`POST /api/auth/login/2fa`).
  static Future<UserModel> verifyLogin2fa({
    required String tempToken,
    required String code,
    required String email,
  }) async {
    final res = await ApiClient.post(
      '/api/auth/login/2fa',
      body: {'tempToken': tempToken, 'code': code.trim()},
      auth: false,
    );
    final data = res['data'] as Map<String, dynamic>? ?? res;
    return _finalizeLoginResponse(data, email);
  }

  /// Sends a 2FA recovery OTP to the user's email
  /// (`POST /api/auth/login/2fa/send-otp`).
  static Future<String> send2faRecoveryOtp({required String tempToken}) async {
    final res = await ApiClient.post(
      '/api/auth/login/2fa/send-otp',
      body: {'tempToken': tempToken},
      auth: false,
    );
    return res['message']?.toString() ?? 'Recovery code sent to your email';
  }

  /// Verifies the email recovery OTP and completes login
  /// (`POST /api/auth/login/2fa/verify-otp`).
  static Future<UserModel> verify2faRecoveryOtp({
    required String tempToken,
    required String otp,
    required String email,
  }) async {
    final res = await ApiClient.post(
      '/api/auth/login/2fa/verify-otp',
      body: {'tempToken': tempToken, 'otp': otp.trim()},
      auth: false,
    );
    final data = res['data'] as Map<String, dynamic>? ?? res;
    return _finalizeLoginResponse(data, email);
  }

  static Future<UserModel> _finalizeLoginResponse(
    Map<String, dynamic> data,
    String email,
  ) async {
    final accessToken = (data['accessToken'] ??
            data['token'] ??
            data['jwt'] ??
            data['access_token'])
        ?.toString() ??
        '';
    final refreshToken = (data['refreshToken'] ?? data['refresh_token'])
        ?.toString() ??
        '';

    if (accessToken.isEmpty) {
      throw const ApiException(statusCode: 401, message: 'Invalid credentials');
    }

    // Build a minimal user model from login response
    final userJson = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : (data.containsKey('email') ||
                data.containsKey('accountType') ||
                data.containsKey('firstName'))
            ? Map<String, dynamic>.from(data)
            : <String, dynamic>{};
    final user = userJson.isNotEmpty
        ? UserModel.fromJson(userJson)
        : UserModel(name: email.split('@').first, email: email);

    final resolvedEmail =
        (user.email.trim().isNotEmpty ? user.email : email).trim().toLowerCase();
    final normalizedEmail =
        resolvedEmail.contains('@') ? resolvedEmail : '$resolvedEmail@bnxmail.com';

    await TokenService.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      email: normalizedEmail,
    );

    await TokenService.saveUserInfo(
      email: normalizedEmail,
      name: user.name,
      accessToken: accessToken,
    );
    if (userJson.isNotEmpty) {
      final existingSettings =
          await TokenService.getUserSettings(normalizedEmail) ?? {};
      await TokenService.saveUserSettings(normalizedEmail, {
        ...existingSettings,
        ...userJson,
      });
      if (userJson['businessOnboarded'] == true ||
          userJson['businessOnboardingCompleted'] == true ||
          (userJson['businessType'] != null &&
              userJson['businessType'].toString().isNotEmpty) ||
          (userJson['companySize'] != null &&
              userJson['companySize'].toString().isNotEmpty) ||
          (userJson['industry'] != null &&
              userJson['industry'].toString().isNotEmpty)) {
        await TokenService.setBusinessOnboardingCompleted(
          normalizedEmail,
          completed: true,
        );
      }
    }
    final avatarFromResponse =
        userJson['avatarUrl']?.toString() ?? userJson['avatar']?.toString();
    if (avatarFromResponse != null && avatarFromResponse.isNotEmpty) {
      await TokenService.saveUserAvatar(normalizedEmail, avatarFromResponse);
    } else {
      // Non-blocking background fetch of user profile avatar
      UserRepository.getProfile(email: normalizedEmail)
          .then((profile) {
            if (profile?.avatarUrl != null && profile!.avatarUrl!.isNotEmpty) {
              TokenService.saveUserAvatar(normalizedEmail, profile.avatarUrl!);
            }
          })
          .catchError((_) {});
    }

    // Register device token with backend API immediately after login if available
    try {
      final fcmToken = fcmTokenProvider?.call();
      if (fcmToken != null && fcmToken.isNotEmpty) {
        UserRepository.registerDeviceToken(fcmToken).catchError((_) {});
      }
    } catch (_) {}

    return user;
  }

  // ── Logout ────────────────────────────────────────────────────────────────

  static Future<void> logout() async {
    try {
      final fcmToken = fcmTokenProvider?.call();
      if (fcmToken != null && fcmToken.isNotEmpty) {
        await UserRepository.unregisterDeviceToken(fcmToken);
      }
    } catch (_) {}

    try {
      await ApiClient.post('/api/auth/logout');
    } catch (_) {
      // Always clear local tokens even if the server call fails
    } finally {
      await TokenService.clearTokens();
    }
  }

  static Future<void> logoutSpecificAccount(String email) async {
    try {
      final fcmToken = fcmTokenProvider?.call();
      if (fcmToken != null && fcmToken.isNotEmpty) {
        await UserRepository.unregisterDeviceToken(fcmToken);
      }
    } catch (_) {}

    try {
      await ApiClient.post('/api/auth/logout');
    } catch (_) {}
    await TokenService.removeAccountFromRegistry(email);
    await TokenService.clearTokens();
  }

  // ── Token Refresh ─────────────────────────────────────────────────────────

  static Future<void> refreshToken() async {
    final refresh = await TokenService.getRefreshToken();
    if (refresh == null) {
      throw const ApiException(statusCode: 401, message: 'No refresh token');
    }
    final res = await ApiClient.post(
      '/api/auth/refresh',
      body: {'refreshToken': refresh},
      auth: false,
    );
    final data = res['data'] as Map<String, dynamic>? ?? res;
    await TokenService.saveTokens(
      accessToken: data['accessToken']?.toString() ?? '',
      refreshToken: data['refreshToken']?.toString() ?? refresh,
    );
  }

  // ── Registration — Step 1 ─────────────────────────────────────────────────

  /// Registers a new account and returns the tempToken for Step 2 (email creation).
  static Future<String> register({
    required String mode, // 'PERSONAL' | 'BUSINESS' | 'CHILD'
    required String firstName,
    required String lastName,
    required String username,
    required String password,
    required String dob,
    String? phoneNumber,
    String? businessName,
    String? customDomain,
    String? parentEmail,
    String? securityQuestion,
    String? securityAnswer,
    String? businessFlow,
    String? registrationNumber,
    String? gstin,
    String? cin,
    String? businessType,
  }) async {
    final isChildMode = mode.toUpperCase() == 'CHILD';
    final initialMode = isChildMode ? 'PERSONAL' : mode;

    final body = <String, dynamic>{
      'mode': initialMode,
      'firstName': firstName,
      'lastName': lastName,
      'username': username,
      'password': password,
      'dob': dob,
    };

    if (phoneNumber != null && phoneNumber.isNotEmpty) {
      body['phoneNumber'] = phoneNumber;
    }

    if (isChildMode || (parentEmail != null && parentEmail.isNotEmpty)) {
      body['isChild'] = true;
      body['accountType'] = 'CHILD';
    }

    if (businessName != null && businessName.isNotEmpty) {
      body['businessName'] = businessName;
    }
    if (businessFlow != null && businessFlow.isNotEmpty) {
      body['businessFlow'] = businessFlow;
    }
    if (registrationNumber != null && registrationNumber.isNotEmpty) {
      body['registrationNumber'] = registrationNumber;
    }
    if (gstin != null && gstin.isNotEmpty) {
      body['gstin'] = gstin;
    }
    if (cin != null && cin.isNotEmpty) {
      body['cin'] = cin;
    }
    if (businessType != null && businessType.isNotEmpty) {
      body['businessType'] = businessType;
    }
    if (customDomain != null && customDomain.isNotEmpty) {
      body['customDomain'] = customDomain;
      body['domain'] = customDomain;
    }
    if (parentEmail != null && parentEmail.isNotEmpty) {
      body['parentEmail'] = parentEmail;
    }
    if (securityQuestion != null) body['securityQuestion'] = securityQuestion;
    if (securityAnswer != null) body['securityAnswer'] = securityAnswer;

    Map<String, dynamic> res;
    try {
      res = await ApiClient.post('/api/auth/register', body: body, auth: false);
    } catch (e) {
      if (e.toString().toLowerCase().contains(
        'unsupported registration mode',
      )) {
        body['mode'] = isChildMode ? 'child' : mode.toLowerCase();
        res = await ApiClient.post(
          '/api/auth/register',
          body: body,
          auth: false,
        );
      } else {
        rethrow;
      }
    }

    final data = res['data'] as Map<String, dynamic>? ?? res;
    final tempToken = data['tempToken']?.toString() ?? '';
    if (tempToken.isEmpty) {
      throw const ApiException(
        statusCode: 500,
        message: 'Registration failed: no temp token returned',
      );
    }
    return tempToken;
  }

  // ── Registration — Step 2 (Email Handle) ─────────────────────────────────

  /// Creates the email handle (mailbox) using the tempToken from Step 1.
  /// Automatically logs in and saves real tokens afterwards.
  static Future<UserModel> createMailbox({
    required String tempToken,
    required String emailName,
    required String password,
    bool isPrimary = true,
  }) async {
    final res = await ApiClient.post(
      '/api/emails/create',
      body: {
        'emailName': emailName,
        'password': password,
        'isPrimary': isPrimary,
      },
      tempToken: tempToken,
    );
    final data = res['data'] as Map<String, dynamic>? ?? res;

    // If the API returns tokens directly after creation, save them
    final accessToken = data['accessToken']?.toString() ?? '';
    final refreshToken = data['refreshToken']?.toString() ?? '';
    if (accessToken.isNotEmpty) {
      final userJson = data['user'] as Map<String, dynamic>? ?? {};
      final user = userJson.isNotEmpty
          ? UserModel.fromJson(userJson)
          : UserModel(name: emailName, email: '$emailName@bnxmail.com');
      final normalizedEmail =
          (user.email.trim().isNotEmpty ? user.email : '$emailName@bnxmail.com')
              .trim()
              .toLowerCase();
      await TokenService.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
        email: normalizedEmail,
      );
      await TokenService.saveUserInfo(
        email: normalizedEmail,
        name: user.name,
        accessToken: accessToken,
      );
      return user;
    }

    // Otherwise build a placeholder — caller will login separately
    return UserModel(name: emailName, email: '$emailName@bnxmail.com');
  }

  // ── Mobile OTP Verification ───────────────────────────────────────────────

  static Future<void> sendMobileOtp(String mobile) async {
    await ApiClient.post(
      '/api/auth/send-mobile-otp',
      body: {'mobile': mobile},
      auth: false,
    );
  }

  static Future<void> verifyMobileOtp(String mobile, String otp) async {
    await ApiClient.post(
      '/api/auth/verify-mobile-otp',
      body: {'mobile': mobile, 'otp': otp},
      auth: false,
    );
  }

  // ── Child Registration — Parent OTP ───────────────────────────────────────

  static Future<void> sendParentOtp(String parentEmail) async {
    await ApiClient.post(
      '/api/auth/child/send-parent-otp',
      body: {'parentEmail': parentEmail},
      auth: false,
    );
  }

  static Future<void> verifyParentOtp(String parentEmail, String otp) async {
    await ApiClient.post(
      '/api/auth/child/verify-parent-otp',
      body: {'parentEmail': parentEmail, 'otp': otp},
      auth: false,
    );
  }

  // ── Username Suggestions ─────────────────────────────────────────────────

  static Future<List<String>> getUsernameSuggestions({
    required String firstName,
    required String lastName,
    required String dob,
  }) async {
    try {
      final res = await ApiClient.get(
        '/api/auth/username-suggestions',
        queryParams: {'firstName': firstName, 'lastName': lastName, 'dob': dob},
        auth: false,
      );
      final data = res['data'];
      if (data is List) return data.map((s) => s.toString()).toList();
    } catch (_) {}
    return [];
  }

  // ── Mobile Availability & Business Verification ──────────────────────────

  static Future<Map<String, dynamic>> checkMobileAvailability(String mobile) async {
    try {
      final res = await ApiClient.get(
        '/api/auth/mobile-availability',
        queryParams: {'mobile': mobile},
        auth: true,
      );
      return Map<String, dynamic>.from(res);
    } catch (e) {
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> verifyBusiness({
    required String type,
    required String pan,
    String? gstin,
  }) async {
    final body = <String, dynamic>{
      'type': type,
      'pan': pan,
      if (gstin != null && gstin.isNotEmpty) 'gstin': gstin,
    };
    final res = await ApiClient.post(
      '/api/auth/verify-business',
      body: body,
      auth: false,
    );
    return Map<String, dynamic>.from(res);
  }

  // ── Business Verification ─────────────────────────────────────────────────

  static Future<List<String>> fetchGstins(String pan) async {
    try {
      final res = await ApiClient.get(
        '/api/auth/fetch-gstins',
        queryParams: {'pan': pan},
        auth: false,
      );
      final data = res['data'];
      if (data is List) return data.map((s) => s.toString()).toList();
      if (data is Map && data['gstins'] is List) {
        return (data['gstins'] as List).map((s) => s.toString()).toList();
      }
    } catch (_) {}
    return [];
  }

  // ── Forgot / Reset Password ───────────────────────────────────────────────

  /// Retrieves available recovery methods (masked email and/or phone) for [identifier].
  static Future<ForgotPasswordOptions> getForgotPasswordOptions(
    String identifier,
  ) async {
    final res = await ApiClient.get(
      '/api/auth/forgot-password/options',
      queryParams: {'identifier': identifier},
      auth: false,
    );
    final data = res['data'] as Map<String, dynamic>? ?? res;
    return ForgotPasswordOptions.fromJson(data);
  }

  /// Sends a password reset OTP via [method] ('email' or 'phone').
  static Future<void> sendForgotPasswordOtp({
    required String identifier,
    required String method,
  }) async {
    await ApiClient.post(
      '/api/auth/forgot-password/send-otp',
      body: {'identifier': identifier, 'method': method},
      auth: false,
    );
  }

  /// Verifies the password reset OTP and returns a reset token if provided.
  static Future<String?> verifyForgotPasswordOtp({
    required String identifier,
    required String otp,
  }) async {
    final res = await ApiClient.post(
      '/api/auth/forgot-password/verify-otp',
      body: {'identifier': identifier, 'otp': otp},
      auth: false,
    );
    final data = res['data'] as Map<String, dynamic>? ?? res;
    final token =
        data['token']?.toString() ??
        data['resetToken']?.toString() ??
        data['tempToken']?.toString();
    return (token != null && token.isNotEmpty) ? token : null;
  }

  /// Completes password reset using the verified [token] and/or [otp].
  static Future<void> resetPassword({
    required String identifier,
    required String newPassword,
    String? token,
    String? otp,
  }) async {
    final body = <String, dynamic>{
      'identifier': identifier,
      'newPassword': newPassword,
    };
    if (token != null && token.isNotEmpty) {
      body['token'] = token;
    }
    if (otp != null && otp.isNotEmpty) {
      body['otp'] = otp;
    }
    await ApiClient.post(
      '/api/auth/reset-password',
      body: body,
      auth: false,
    );
  }
}

class ForgotPasswordOptions {
  final String? maskedEmail;
  final String? maskedPhone;

  const ForgotPasswordOptions({
    this.maskedEmail,
    this.maskedPhone,
  });

  bool get hasEmail => maskedEmail != null && maskedEmail!.isNotEmpty;
  bool get hasPhone => maskedPhone != null && maskedPhone!.isNotEmpty;

  factory ForgotPasswordOptions.fromJson(Map<String, dynamic> json) {
    String? email =
        json['maskedEmail']?.toString() ?? json['email']?.toString();
    String? phone =
        json['maskedPhone']?.toString() ??
        json['phone']?.toString() ??
        json['phoneNumber']?.toString();

    final methods = json['methods'];
    if (methods is List) {
      for (final m in methods) {
        if (m is Map) {
          final type = m['type']?.toString().toLowerCase() ??
              m['method']?.toString().toLowerCase();
          final value =
              m['value']?.toString() ??
              m['masked']?.toString() ??
              m['label']?.toString();
          if (type == 'email' && (email == null || email.isEmpty)) {
            email = value;
          } else if ((type == 'phone' || type == 'sms' || type == 'mobile') &&
              (phone == null || phone.isEmpty)) {
            phone = value;
          }
        }
      }
    }

    return ForgotPasswordOptions(
      maskedEmail: email?.trim(),
      maskedPhone: phone?.trim(),
    );
  }
}
