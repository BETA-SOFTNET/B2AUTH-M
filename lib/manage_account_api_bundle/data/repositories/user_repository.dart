import 'dart:io';
import 'dart:typed_data';
import '../../core/network/api_client.dart';
import '../../core/network/token_service.dart';
import '../../models/account_model.dart';
import '../../models/user_model.dart';

/// Handles user-profile and mailbox-list API calls.
class UserRepository {
  // ── Current User Profile ─────────────────────────────────────────────────

  static Future<UserModel?> getProfile({
    String? email,
    String? tempToken,
  }) async {
    try {
      dynamic res;
      Map<String, dynamic> data = {};
      final cleanEmail = (email != null && email.isNotEmpty)
          ? email.trim().toLowerCase()
          : (await TokenService.getUserEmail() ?? '').trim().toLowerCase();

      try {
        res = await ApiClient.get(
          '/api/users/me',
          tempToken: tempToken,
          accountEmail: cleanEmail,
        );
        data =
            (res['data'] as Map<String, dynamic>?) ??
            (res is Map<String, dynamic> ? res : {});
      } catch (_) {
        try {
          res = await ApiClient.get(
            '/api/users/settings',
            tempToken: tempToken,
            accountEmail: cleanEmail,
          );
          data = (res['data'] as Map<String, dynamic>?) ?? res;
        } catch (_) {}
      }

      // Fetch recovery info if available
      try {
        final rec = await ApiClient.get(
          '/api/users/recovery',
          tempToken: tempToken,
          accountEmail: cleanEmail,
        );
        final rData = (rec['data'] as Map<String, dynamic>?) ?? rec;
        if (rData['recoveryEmail'] != null &&
            rData['recoveryEmail'].toString().isNotEmpty) {
          data['recoveryEmail'] = rData['recoveryEmail'].toString();
        }
        if (rData['phoneNumber'] != null &&
            rData['phoneNumber'].toString().isNotEmpty) {
          data['phoneNumber'] = rData['phoneNumber'].toString();
          data['phone'] = rData['phoneNumber'].toString();
        }
      } catch (_) {}

      if (data.isEmpty) return null;

      final remoteEmail = (data['email'] ?? data['userEmail'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (cleanEmail.isNotEmpty &&
          remoteEmail.isNotEmpty &&
          remoteEmail != cleanEmail) {
        print(
          '[PROFILE REPO WARNING] Remote profile email $remoteEmail does not match requested $cleanEmail. Discarding mismatched remote data.',
        );
        return null;
      }

      if ((data['email'] == null || data['email'].toString().isEmpty) &&
          cleanEmail.isNotEmpty) {
        data['email'] = cleanEmail;
      }
      final user = UserModel.fromJson(data);
      if (cleanEmail.isNotEmpty) {
        final existing = await TokenService.getUserSettings(cleanEmail) ?? {};
        await TokenService.saveUserSettings(cleanEmail, {...existing, ...data});
        if (data['businessOnboarded'] == true ||
            data['businessOnboardingCompleted'] == true ||
            data['business_onboarded'] == true ||
            (data['businessType'] != null &&
                data['businessType'].toString().isNotEmpty) ||
            (data['companySize'] != null &&
                data['companySize'].toString().isNotEmpty) ||
            (data['industry'] != null &&
                data['industry'].toString().isNotEmpty) ||
            (data['businessAddress'] != null &&
                data['businessAddress'].toString().isNotEmpty)) {
          await TokenService.setBusinessOnboardingCompleted(
            cleanEmail,
            completed: true,
          );
        }
      }
      final savedAvatar = await TokenService.getUserAvatar(user.email);

      String? avatarToUse;
      if (user.avatarUrl != null &&
          user.avatarUrl!.isNotEmpty &&
          user.avatarUrl != 'null') {
        if (user.avatarUrl!.startsWith('data:image') || user.avatarUrl!.contains(';base64,')) {
          avatarToUse = user.avatarUrl;
        } else {
          // If local storage has a versioned URL with a cache-buster (?t=...) for this same base URL, preserve it!
          final remoteBase = user.avatarUrl!.split('?').first.trim();
          if (savedAvatar != null &&
              savedAvatar.split('?').first.trim() == remoteBase &&
              savedAvatar.contains('?t=')) {
            avatarToUse = savedAvatar;
          } else {
            avatarToUse = user.avatarUrl;
          }
        }
      } else {
        // Server indicates no profile picture exists or it was removed
        avatarToUse = null;
      }

      if (avatarToUse != null && avatarToUse.isNotEmpty) {
        await TokenService.saveUserAvatar(user.email, avatarToUse);
        return user.copyWith(avatarUrl: avatarToUse);
      } else {
        // Avatar was cleared/removed on backend
        await TokenService.saveUserAvatar(user.email, '');
        return user.copyWith(avatarUrl: null);
      }
    } catch (_) {
      return null;
    }
  }

  /// Retrieves user profile fields (from /api/users/me or /api/users/settings, merged with local storage).
  static Future<Map<String, dynamic>?> getProfileData({
    String? email,
    String? tempToken,
  }) async {
    final cleanEmail = (email ?? await TokenService.getUserEmail() ?? '')
        .trim()
        .toLowerCase();
    final localSettings = cleanEmail.isNotEmpty
        ? await TokenService.getUserSettings(cleanEmail) ?? {}
        : <String, dynamic>{};

    Map<String, dynamic> remoteData = {};

    try {
      final res = await ApiClient.get(
        '/api/users/me',
        tempToken: tempToken,
        accountEmail: cleanEmail,
      );
      final d = (res['data'] as Map<String, dynamic>?) ?? res;
      remoteData.addAll(d);
    } catch (_) {
      try {
        final res = await ApiClient.get(
          '/api/users/settings',
          tempToken: tempToken,
          accountEmail: cleanEmail,
        );
        final d = (res['data'] as Map<String, dynamic>?) ?? res;
        remoteData.addAll(d);
      } catch (_) {}
    }

    // Always fetch and merge recovery information (recoveryEmail, phoneNumber)
    try {
      final rec = await ApiClient.get(
        '/api/users/recovery',
        tempToken: tempToken,
        accountEmail: cleanEmail,
      );
      final rData = (rec['data'] as Map<String, dynamic>?) ?? rec;
      if (rData['recoveryEmail'] != null &&
          rData['recoveryEmail'].toString().isNotEmpty) {
        remoteData['recoveryEmail'] = rData['recoveryEmail'].toString();
      }
      if (rData['phoneNumber'] != null &&
          rData['phoneNumber'].toString().isNotEmpty) {
        remoteData['phoneNumber'] = rData['phoneNumber'].toString();
        remoteData['phone'] = rData['phoneNumber'].toString();
      }
    } catch (_) {}

    final remoteEmail = (remoteData['email'] ?? remoteData['userEmail'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (cleanEmail.isNotEmpty &&
        remoteEmail.isNotEmpty &&
        remoteEmail != cleanEmail) {
      print(
        '[PROFILE REPO WARNING] Remote profile email $remoteEmail does not match requested $cleanEmail. Discarding mismatched remote data.',
      );
      return localSettings.isNotEmpty ? localSettings : null;
    }

    final merged = {...localSettings, ...remoteData};
    if (remoteData.isNotEmpty) {
      final pp = remoteData['profilePicture']?.toString();
      final avUrl = remoteData['avatarUrl']?.toString();
      if (pp != null && pp.startsWith('data:image')) {
        merged['avatarUrl'] = pp;
        merged['profilePicture'] = pp;
      } else if (avUrl != null && avUrl.startsWith('data:image')) {
        merged['avatarUrl'] = avUrl;
      }

      final remoteAvatar = merged['avatarUrl'] ??
          remoteData['profilePictureUrl'] ??
          remoteData['avatarUrl'] ??
          remoteData['profilePicture'];
      if (remoteAvatar == null || remoteAvatar.toString().isEmpty || remoteAvatar == 'null') {
        merged.remove('profilePictureUrl');
        merged.remove('avatarUrl');
        merged.remove('profilePicture');
        merged.remove('profile_picture');
      }
    }
    if (cleanEmail.isNotEmpty && merged.isNotEmpty) {
      await TokenService.saveUserSettings(cleanEmail, merged);
    }
    return merged.isNotEmpty ? merged : null;
  }

  /// Checks whether a business account has already completed onboarding either locally or remotely.
  static Future<bool> isBusinessAccountOnboarded(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;

    // 1. Check local persistent store
    if (await TokenService.isBusinessOnboardingCompleted(cleanEmail)) {
      return true;
    }

    final altEmail = cleanEmail.contains('@')
        ? cleanEmail.split('@').first
        : '$cleanEmail@bnxmail.com';

    if (await TokenService.isBusinessOnboardingCompleted(altEmail)) {
      await TokenService.setBusinessOnboardingCompleted(
        cleanEmail,
        completed: true,
      );
      return true;
    }

    // 2. Check remote/local merged profile data
    try {
      final profile = await getProfileData(email: cleanEmail);
      if (profile != null) {
        if (profile['businessOnboarded'] == true ||
            profile['businessOnboardingCompleted'] == true ||
            profile['business_onboarded'] == true) {
          await TokenService.setBusinessOnboardingCompleted(
            cleanEmail,
            completed: true,
          );
          await TokenService.setBusinessOnboardingCompleted(
            altEmail,
            completed: true,
          );
          return true;
        }
        final bType = profile['businessType']?.toString();
        final ind = profile['industry']?.toString();
        final cSize = profile['companySize']?.toString();
        final bAddr =
            profile['businessAddress']?.toString() ??
            profile['workAddress']?.toString();
        if ((bType != null && bType.isNotEmpty) ||
            (ind != null && ind.isNotEmpty) ||
            (cSize != null && cSize.isNotEmpty) ||
            (bAddr != null && bAddr.isNotEmpty)) {
          await TokenService.setBusinessOnboardingCompleted(
            cleanEmail,
            completed: true,
          );
          await TokenService.setBusinessOnboardingCompleted(
            altEmail,
            completed: true,
          );
          return true;
        }
      }
    } catch (_) {}

    return false;
  }

  static Future<void> updateProfile(
    Map<String, dynamic> fields, {
    String? email,
  }) async {
    final cleanEmail = (email ?? await TokenService.getUserEmail() ?? '')
        .trim()
        .toLowerCase();
    if (cleanEmail.isNotEmpty) {
      final existing = await TokenService.getUserSettings(cleanEmail) ?? {};
      await TokenService.saveUserSettings(cleanEmail, {...existing, ...fields});
    }
    try {
      // 5.7 Update Profile: PATCH /api/users/profile
      final res = await ApiClient.patch(
        '/api/users/profile',
        body: fields,
        accountEmail: cleanEmail,
      );
      final data = res['data'];
      if (data is Map<String, dynamic> && cleanEmail.isNotEmpty) {
        final returnedEmail = (data['email'] ?? data['userEmail'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        if (returnedEmail.isEmpty || returnedEmail == cleanEmail) {
          final existing = await TokenService.getUserSettings(cleanEmail) ?? {};
          await TokenService.saveUserSettings(cleanEmail, {...existing, ...data});
        }
      }
    } catch (_) {
      try {
        // Fallback 1: PATCH /api/users/settings
        final res = await ApiClient.patch(
          '/api/users/settings',
          body: fields,
          accountEmail: cleanEmail,
        );
        final data = res['data'];
        if (data is Map<String, dynamic> && cleanEmail.isNotEmpty) {
          final returnedEmail = (data['email'] ?? data['userEmail'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          if (returnedEmail.isEmpty || returnedEmail == cleanEmail) {
            final existing = await TokenService.getUserSettings(cleanEmail) ?? {};
            await TokenService.saveUserSettings(cleanEmail, {
              ...existing,
              ...data,
            });
          }
        }
      } catch (e) {
        print('[PROFILE UPDATE API LOG] $e');
      }
    }
  }

  static Future<String?> uploadAvatar(
    String email,
    String imagePath, {
    Uint8List? bytes,
    String? filePath,
    String? filename,
  }) async {
    final cleanEmail = email.trim().toLowerCase();

    try {
      final res = await ApiClient.uploadProfilePicture(
        filePath ?? imagePath,
        bytes: bytes,
        filename: filename,
        accountEmail: cleanEmail,
      );
      print('[AVATAR UPLOAD API RESPONSE] $res');

      final remoteData = (res['data'] as Map<String, dynamic>?) ?? res;

      String? serverAvatarUrl;
      final pp = remoteData['profilePicture']?.toString() ??
          remoteData['avatarUrl']?.toString() ??
          remoteData['avatar']?.toString() ??
          remoteData['url']?.toString();

      if (pp != null && pp.isNotEmpty && pp != 'null') {
        if (pp.startsWith('data:image') || pp.contains(';base64,')) {
          serverAvatarUrl = pp;
        } else if (pp.startsWith('/') || pp.startsWith('http')) {
          serverAvatarUrl = pp;
        }
      }

      if (serverAvatarUrl == null || serverAvatarUrl.isEmpty) {
        final ppUrl = remoteData['profilePictureUrl']?.toString();
        if (ppUrl != null && ppUrl.isNotEmpty && ppUrl != 'null') {
          serverAvatarUrl = ppUrl;
        }
      }

      if (serverAvatarUrl != null &&
          serverAvatarUrl.isNotEmpty &&
          serverAvatarUrl != 'null') {
        String finalUrl = serverAvatarUrl;
        if (!serverAvatarUrl.startsWith('data:')) {
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final cleanServerUrl = serverAvatarUrl.split('?').first;
          finalUrl = '$cleanServerUrl?t=$timestamp';
        }

        if (cleanEmail.isNotEmpty) {
          await TokenService.saveUserAvatar(cleanEmail, finalUrl);
        }
        return finalUrl;
      }
    } catch (e) {
      print('[AVATAR UPLOAD ERROR] $e');
    }

    return imagePath;
  }

  /// 1.4 Delete Profile Picture: DELETE /api/users/profile-picture
  static Future<bool> deleteAvatar(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isNotEmpty) {
      await TokenService.saveUserAvatar(cleanEmail, '');
    }
    try {
      final res = await ApiClient.delete(
        '/api/users/profile-picture',
        accountEmail: cleanEmail,
      );
      return res['success'] == true || res['error'] == null;
    } catch (e) {
      print('[AVATAR DELETE ERROR] $e');
      return false;
    }
  }

  // ── Mailboxes (multiple accounts) ────────────────────────────────────────

  static List<dynamic>? _extractList(dynamic json) {
    if (json is List) return json;
    if (json is Map) {
      final listKeys = [
        'emails',
        'messages',
        'items',
        'content',
        'data',
        'list',
        'mailboxes',
      ];
      for (final key in listKeys) {
        if (json.containsKey(key)) {
          final val = json[key];
          if (val is List) return val;
          if (val is Map) {
            final nested = _extractList(val);
            if (nested is List) return nested;
          }
        }
      }
      for (final val in json.values) {
        if (val is List) return val;
        if (val is Map) {
          final nested = _extractList(val);
          if (nested is List) return nested;
        }
      }
    }
    return null;
  }

  /// Returns all mailboxes/accounts linked to the authenticated user.
  static Future<List<AccountModel>> getMailboxes() async {
    try {
      final res = await ApiClient.get('/api/emails/list');
      print('[MAILBOXES LIST LOG] GET /api/emails/list returned: $res');
      final raw = _extractList(res);
      if (raw == null) return [];

      final list = raw
          .whereType<Map<String, dynamic>>()
          .map((json) => AccountModel.fromJson(json))
          .toList();

      if (list.isNotEmpty && !list.any((a) => a.isActive)) {
        list[0] = list[0].copyWith(isActive: true);
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  // ── Settings ──────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>?> getSettings() async {
    final email = await TokenService.getUserEmail() ?? '';
    final localSettings = await TokenService.getUserSettings(email) ?? {};

    try {
      // Primary official endpoint: GET /api/users/settings
      final res = await ApiClient.get('/api/users/settings');
      final remoteData = (res['data'] as Map<String, dynamic>?) ?? (res);
      final merged = {...localSettings, ...remoteData};
      if (email.isNotEmpty && merged.isNotEmpty) {
        await TokenService.saveUserSettings(email, merged);
      }
      return merged.isNotEmpty ? merged : null;
    } catch (_) {
      return localSettings.isNotEmpty ? localSettings : null;
    }
  }

  static Future<void> updateSettings(Map<String, dynamic> settings) async {
    final email = await TokenService.getUserEmail() ?? '';
    final existing = await TokenService.getUserSettings(email) ?? {};

    // Prepare cleaned payload: parse String undoSendDelay to int if needed
    final payload = Map<String, dynamic>.from(settings);
    if (payload.containsKey('undoSendDelay')) {
      final val = payload['undoSendDelay'];
      if (val is String) {
        final match = RegExp(r'\d+').firstMatch(val);
        if (match != null) {
          payload['undoSendDelay'] = int.tryParse(match.group(0)!) ?? 0;
        } else {
          payload['undoSendDelay'] = 0;
        }
      }
    }

    final updated = {...existing, ...payload};

    if (email.isNotEmpty) {
      await TokenService.saveUserSettings(email, updated);
    }

    try {
      // Official endpoint: PATCH /api/users/settings
      try {
        await ApiClient.patch('/api/users/settings', body: payload);
      } catch (_) {
        // Fallback: PUT /api/users/settings (Plural /users/)
        await ApiClient.put('/api/users/settings', body: payload);
      }
    } catch (e) {
      print('[SETTINGS UPDATE API LOG] $e');
    }
  }

  // ── Recovery ─────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>?> getRecovery({String? email}) async {
    try {
      final res = await ApiClient.get(
        '/api/users/recovery',
        accountEmail: email,
      );
      return res['data'] as Map<String, dynamic>? ?? res;
    } catch (_) {
      return null;
    }
  }

  static Future<void> updateRecovery(
    String recoveryEmail,
    String phoneNumber, {
    String? email,
  }) async {
    final cleanEmail = (email ?? await TokenService.getUserEmail() ?? '')
        .trim()
        .toLowerCase();
    final body = {'recoveryEmail': recoveryEmail, 'phoneNumber': phoneNumber};
    if (cleanEmail.isNotEmpty) {
      final existing = await TokenService.getUserSettings(cleanEmail) ?? {};
      await TokenService.saveUserSettings(cleanEmail, {
        ...existing,
        'recoveryEmail': recoveryEmail,
        'phoneNumber': phoneNumber,
        'phone': phoneNumber,
      });
    }
    try {
      await ApiClient.patch(
        '/api/users/recovery',
        body: body,
        accountEmail: cleanEmail,
      );
    } catch (_) {
      try {
        await ApiClient.put(
          '/api/user/profile',
          body: body,
          accountEmail: cleanEmail,
        );
      } catch (_) {}
    }
  }

  // ── Signatures ────────────────────────────────────────────────────────────

  static Future<List<Map<String, dynamic>>> getSignatures() async {
    try {
      final res = await ApiClient.get('/api/signatures');
      final list = res['data'] ?? res['signatures'] ?? res;
      if (list is List) {
        return list
            .map(
              (e) =>
                  e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{},
            )
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> createSignature({
    required String name,
    required String content,
    bool isDefault = true,
  }) async {
    try {
      await ApiClient.post(
        '/api/signatures',
        body: {'name': name, 'content': content, 'isDefault': isDefault},
      );
    } catch (_) {}
  }

  static Future<void> updateSignature({
    required String id,
    required String name,
    required String content,
    bool isDefault = true,
  }) async {
    try {
      await ApiClient.put(
        '/api/signatures/$id',
        body: {'name': name, 'content': content, 'isDefault': isDefault},
      );
    } catch (_) {}
  }

  static Future<void> deleteSignature(String id) async {
    try {
      await ApiClient.delete('/api/signatures/$id');
    } catch (_) {}
  }

  static Future<void> setDefaultSignature(String id) async {
    try {
      await ApiClient.patch('/api/signatures/$id/default');
    } catch (_) {}
  }

  // ── Change Password ───────────────────────────────────────────────────────

  static Future<void> changePassword(
    String currentPassword,
    String newPassword, {
    String? email,
  }) async {
    try {
      await ApiClient.post(
        '/api/auth/change-password',
        body: {
          'oldPassword': currentPassword,
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        },
        accountEmail: email,
      );
    } catch (_) {
      await ApiClient.post(
        '/api/user/change-password',
        body: {
          'oldPassword': currentPassword,
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        },
        accountEmail: email,
      );
    }
  }

  // ── Section 5: Manage Accounts & Sub-IDs ───────────────────────────────────

  /// 5.1 List Connected Mail Accounts (GET /api/emails/list)
  static Future<List<Map<String, dynamic>>> getConnectedEmails({String? email}) async {
    try {
      final res = await ApiClient.get('/api/emails/list', accountEmail: email);
      final data = res['data'];
      dynamic list;
      if (data is Map && data.containsKey('emails')) {
        list = data['emails'];
      } else if (data is List) {
        list = data;
      } else if (res['emails'] is List) {
        list = res['emails'];
      } else {
        list = _extractList(res);
      }
      if (list is List) {
        return list
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
      return [];
    } catch (e) {
      print('[GET CONNECTED EMAILS ERROR] $e');
      return [];
    }
  }

  /// 5.2 Create New Mailbox / Alias (POST /api/emails/create)
  static Future<Map<String, dynamic>?> createMailbox({
    required String emailName,
    required String password,
    String? email,
  }) async {
    try {
      final res = await ApiClient.post(
        '/api/emails/create',
        body: {'emailName': emailName.trim(), 'password': password},
        accountEmail: email,
      );
      final data = res['data'];
      if (data is Map) {
        return Map<String, dynamic>.from(data['email'] ?? data);
      }
      return Map<String, dynamic>.from(res);
    } catch (e) {
      print('[CREATE MAILBOX ERROR] $e');
      rethrow;
    }
  }

  /// 5.3 Switch Primary Mailbox (POST /api/emails/{emailId}/set-primary)
  static Future<bool> switchPrimaryMailbox(dynamic emailId, {String? email}) async {
    try {
      final res = await ApiClient.post(
        '/api/emails/$emailId/set-primary',
        accountEmail: email,
      );
      return res['success'] == true || res['data'] != null;
    } catch (e) {
      print('[SWITCH PRIMARY MAILBOX ERROR] $e');
      return false;
    }
  }

  /// Alias for switchPrimaryMailbox for backward compatibility
  static Future<void> setPrimaryMailbox(dynamic emailId, {String? email}) async {
    await switchPrimaryMailbox(emailId, email: email);
  }

  /// 5.1 Initiate Email Verification: POST /api/verification/initiate/{emailId}
  static Future<bool> initiateEmailVerification(dynamic emailId, {String? email}) async {
    try {
      final res = await ApiClient.post(
        '/api/verification/initiate/$emailId',
        accountEmail: email,
      );
      return res['success'] == true || res['error'] == null;
    } catch (_) {
      try {
        final res = await ApiClient.get(
          '/api/verification/initiate/$emailId',
          accountEmail: email,
        );
        return res['success'] == true || res['error'] == null;
      } catch (e) {
        print('[EMAIL VERIFICATION INITIATE ERROR] $e');
        return false;
      }
    }
  }

  /// POST /api/verification/initiate/{emailId} returning full response map (redirectUrl / referenceId)
  static Future<Map<String, dynamic>?> initiateEmailVerificationDetails(
    dynamic emailId, {
    String? email,
  }) async {
    try {
      final res = await ApiClient.post(
        '/api/verification/initiate/$emailId',
        accountEmail: email,
      );
      return Map<String, dynamic>.from(res);
    } catch (e) {
      print('[EMAIL VERIFICATION INITIATE ERROR] $e');
      return null;
    }
  }

  /// GET /api/verification/status/{referenceId}
  static Future<Map<String, dynamic>?> checkVerificationStatus(
    String referenceId,
  ) async {
    try {
      final res = await ApiClient.get(
        '/api/verification/status/$referenceId',
        auth: false,
      );
      return Map<String, dynamic>.from(res);
    } catch (e) {
      print('[VERIFICATION STATUS ERROR] $e');
      return null;
    }
  }

  /// POST /api/verification/verify-pan/{emailId}
  static Future<Map<String, dynamic>> verifyPanAndPromotePrimary({
    required dynamic emailId,
    required String pan,
    required String name,
    String? gstin,
    String? email,
  }) async {
    final body = <String, dynamic>{
      'pan': pan.trim().toUpperCase(),
      'name': name.trim(),
      if (gstin != null && gstin.trim().isNotEmpty)
        'gstin': gstin.trim().toUpperCase(),
    };
    final res = await ApiClient.post(
      '/api/verification/verify-pan/$emailId',
      body: body,
      accountEmail: email,
    );
    return Map<String, dynamic>.from(res);
  }

  /// POST /api/verification/verify-gst/{emailId}
  static Future<Map<String, dynamic>> verifyGstAndPromotePrimary({
    required dynamic emailId,
    required String gstin,
    String? email,
  }) async {
    final res = await ApiClient.post(
      '/api/verification/verify-gst/$emailId',
      body: {'gstin': gstin.trim().toUpperCase()},
      accountEmail: email,
    );
    return Map<String, dynamic>.from(res);
  }

  /// `GET /api/verification/fetch-gstins?pan=<PAN>`
  static Future<List<String>> fetchAuthenticatedGstins(
    String pan, {
    String? email,
  }) async {
    try {
      final res = await ApiClient.get(
        '/api/verification/fetch-gstins',
        queryParams: {'pan': pan.trim().toUpperCase()},
        accountEmail: email,
      );
      final data = res['data'];
      if (data is List) return data.map((e) => e.toString()).toList();
      if (data is Map && data['gstins'] is List) {
        return (data['gstins'] as List).map((e) => e.toString()).toList();
      }
    } catch (e) {
      print('[VERIFICATION FETCH GSTINS ERROR] $e');
    }
    return [];
  }

  /// POST /api/business/domain/init
  static Future<Map<String, dynamic>> initBusinessDomain(
    dynamic organizationId, {
    String? email,
  }) async {
    final res = await ApiClient.post(
      '/api/business/domain/init',
      body: {'organizationId': organizationId},
      accountEmail: email,
    );
    return Map<String, dynamic>.from(res);
  }

  /// POST /api/business/domain/verify
  static Future<Map<String, dynamic>> verifyBusinessDomain(
    dynamic organizationId, {
    String? email,
  }) async {
    final res = await ApiClient.post(
      '/api/business/domain/verify',
      body: {'organizationId': organizationId},
      accountEmail: email,
    );
    return Map<String, dynamic>.from(res);
  }

  /// POST /api/business/invite-member
  static Future<Map<String, dynamic>> inviteBusinessMember({
    required String emailName,
    required String firstName,
    required String lastName,
    String role = 'ROLE_USER',
    String? email,
  }) async {
    final res = await ApiClient.post(
      '/api/business/invite-member',
      body: {
        'emailName': emailName.trim(),
        'firstName': firstName.trim(),
        'lastName': lastName.trim(),
        'role': role,
      },
      accountEmail: email,
    );
    return Map<String, dynamic>.from(res);
  }

  /// POST /api/business/accept-invite
  static Future<Map<String, dynamic>> acceptBusinessInvite({
    required String inviteToken,
    required String username,
    required String password,
    String? email,
  }) async {
    final res = await ApiClient.post(
      '/api/business/accept-invite',
      body: {
        'inviteToken': inviteToken.trim(),
        'username': username.trim(),
        'password': password,
      },
      accountEmail: email,
    );
    return Map<String, dynamic>.from(res);
  }

  /// POST /api/business/onboard
  static Future<Map<String, dynamic>> onboardBusinessProfile({
    required String businessType,
    required String industry,
    required String companySize,
    String? businessWebsite,
    String? businessAddress,
    String? timeZone,
    String? language,
    String? profilePhoto,
    String? companyLogo,
    bool acceptTerms = true,
    String? email,
  }) async {
    final body = <String, dynamic>{
      'businessType': businessType,
      'industry': industry,
      'companySize': companySize,
      if (businessWebsite != null && businessWebsite.isNotEmpty)
        'businessWebsite': businessWebsite,
      if (businessAddress != null && businessAddress.isNotEmpty)
        'businessAddress': businessAddress,
      if (timeZone != null && timeZone.isNotEmpty) 'timeZone': timeZone,
      if (language != null && language.isNotEmpty) 'language': language,
      if (profilePhoto != null && profilePhoto.isNotEmpty)
        'profilePhoto': profilePhoto,
      if (companyLogo != null && companyLogo.isNotEmpty)
        'companyLogo': companyLogo,
      'acceptTerms': acceptTerms,
    };
    final res = await ApiClient.post(
      '/api/business/onboard',
      body: body,
      accountEmail: email,
    );
    return Map<String, dynamic>.from(res);
  }

  /// 5.4 Create Sub-ID Account (POST /api/subid/create)
  static Future<Map<String, dynamic>?> createSubId({
    required String prefix,
    required String password,
    required String firstName,
    required String lastName,
    String accountType = 'BUSINESS',
    List<int> permissions = const [],
    String? accountEmail,
  }) async {
    try {
      // Backend Jackson deserializer strictly expects List<Integer> for permissions
      final List<int> intPermissions = permissions;

      final normAccountType = accountType.toUpperCase().contains('PERSONAL')
          ? 'PERSONAL'
          : (accountType.toUpperCase().contains('CHILD')
                ? 'CHILD'
                : 'BUSINESS');

      final body = {
        'prefix': prefix.trim(),
        'password': password,
        'firstName': firstName.trim(),
        'lastName': lastName.trim(),
        'accountType': normAccountType,
        'permissions': intPermissions,
      };
      try {
        final res = await ApiClient.post(
          '/api/subid/create',
          body: body,
          accountEmail: accountEmail,
        );
        final data = res['data'];
        if (data is Map) {
          return Map<String, dynamic>.from(data);
        }
        return Map<String, dynamic>.from(res);
      } catch (e) {
        // Fallback with standard minimal payload as documented in Section 4.2
        final minimalBody = {
          'prefix': prefix.trim(),
          'password': password,
          'accountType': normAccountType,
        };
        final res = await ApiClient.post(
          '/api/subid/create',
          body: minimalBody,
          accountEmail: accountEmail,
        );
        final data = res['data'];
        if (data is Map) {
          return Map<String, dynamic>.from(data);
        }
        return Map<String, dynamic>.from(res);
      }
    } catch (e) {
      print('[CREATE SUBID ERROR] $e');
      rethrow;
    }
  }

  /// 5.5 List Sub-ID Accounts (GET /api/subid/list)
  static Future<List<Map<String, dynamic>>> listSubIds([String? email]) async {
    try {
      final res = await ApiClient.get('/api/subid/list', accountEmail: email);
      final data = res['data'];
      dynamic list;
      if (data is List) {
        list = data;
      } else if (data is Map && data['subIds'] is List) {
        list = data['subIds'];
      } else if (res['subids'] is List) {
        list = res['subids'];
      } else {
        list = _extractList(res);
      }
      if (list is List) {
        return list
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
      return [];
    } catch (e) {
      print('[LIST SUB-IDS ERROR] $e');
      return [];
    }
  }

  /// Delete Sub-ID Account (DELETE /api/subid/{id})
  static Future<bool> deleteSubId(dynamic id, [String? accountEmail]) async {
    try {
      print('[SUBID DELETE] Calling DELETE endpoint: /api/subid/$id');
      final res = await ApiClient.delete(
        '/api/subid/$id',
        accountEmail: accountEmail,
      );
      print('[SUBID DELETE] Response body: $res');
      return res['success'] == true || res['error'] == null;
    } catch (e) {
      print('[SUBID DELETE ERROR] $e');
      rethrow;
    }
  }

  /// 5.6 Parent Approval for Child Accounts (PATCH /api/users/{id}/approve)
  static Future<bool> approveChildAccount(dynamic userId, {String? email}) async {
    try {
      final res = await ApiClient.patch(
        '/api/users/$userId/approve',
        accountEmail: email,
      );
      return res['success'] == true ||
          (res['data'] is Map && res['data']['approved'] == true);
    } catch (e) {
      print('[APPROVE CHILD ACCOUNT ERROR] $e');
      return false;
    }
  }

  // ── Sessions & Activity Logs ──────────────────────────────────────────────

  /// Fetches active authenticated login sessions from GET /api/auth/sessions
  static Future<List<Map<String, String>>> getSessions({String? email}) async {
    try {
      final res = await ApiClient.get(
        '/api/auth/sessions',
        accountEmail: email,
      );
      final list = res['data'] ?? res['sessions'] ?? res;
      if (list is List) {
        return list.map((item) {
          final map = item is Map
              ? Map<String, dynamic>.from(item)
              : <String, dynamic>{};
          final ua = map['userAgent']?.toString() ?? '';
          String deviceTitle = 'Web Browser Session';
          if (ua.contains('Dart')) {
            deviceTitle = 'Bnx mail Desktop App';
          } else if (ua.contains('Macintosh') || ua.contains('Mac OS')) {
            deviceTitle = 'macOS Browser';
          } else if (ua.contains('Windows')) {
            deviceTitle = 'Windows Browser';
          } else if (ua.contains('Android')) {
            deviceTitle = 'Android Mobile';
          } else if (ua.contains('iPhone') || ua.contains('iPad')) {
            deviceTitle = 'iOS Mobile';
          }

          final loc = map['location']?.toString();
          final ip =
              map['ipAddress']?.toString() ??
              map['ip']?.toString() ??
              '127.0.0.1';
          final ipAndLoc = (loc != null && loc.isNotEmpty) ? '$ip — $loc' : ip;

          return {
            'id': map['id']?.toString() ?? '',
            'title': deviceTitle,
            'ip': ipAndLoc,
            'userAgent': ua,
            'lastActive':
                map['createdAt']?.toString() ??
                map['lastActive']?.toString() ??
                'Active Now',
            'currentSession': (map['currentSession'] == true).toString(),
          };
        }).toList();
      }
    } catch (e) {
      print('[USER_REPOSITORY] getSessions error: $e');
    }
    return [];
  }

  /// Revokes an active session via DELETE /api/auth/sessions/{id}
  static Future<bool> revokeSession(String sessionId, {String? email}) async {
    try {
      final res = await ApiClient.delete(
        '/api/auth/sessions/$sessionId',
        accountEmail: email,
      );
      return res['success'] == true;
    } catch (e) {
      print('[USER_REPOSITORY] revokeSession error: $e');
      return false;
    }
  }

  /// Fetches recent security and activity logs from GET /api/users/activity-logs
  static Future<List<Map<String, String>>> getActivityLogs([
    String? email,
  ]) async {
    try {
      final res = await ApiClient.get(
        '/api/users/activity-logs',
        accountEmail: email,
      );
      final list = res['data'] ?? res['activityLogs'] ?? res;
      if (list is List) {
        return list.map((item) {
          final map = item is Map
              ? Map<String, dynamic>.from(item)
              : <String, dynamic>{};
          return {
            'activity': map['activity']?.toString() ?? 'Account Event',
            'ip': map['ipAddress']?.toString() ?? map['ip']?.toString() ?? '',
            'details': map['details']?.toString() ?? '',
            'timestamp': map['timestamp']?.toString() ?? '',
          };
        }).toList();
      }
    } catch (e) {
      print('[USER_REPOSITORY] getActivityLogs error: $e');
    }
    return [];
  }

  // ── Device Token API for FCM Push Notifications ──────────────────────────

  /// Registers FCM device token with backend API after login or token refresh.
  static Future<void> registerDeviceToken(String deviceToken) async {
    if (deviceToken.trim().isEmpty) return;
    final deviceType = Platform.isIOS ? 'ios' : 'android';
    try {
      print('[DEVICE TOKEN API] Registering FCM device token with backend...');
      await ApiClient.post(
        '/api/users/device-token',
        body: {'deviceToken': deviceToken.trim(), 'deviceType': deviceType},
      );
      print('[DEVICE TOKEN API] FCM device token registered successfully');
    } catch (e) {
      print('[DEVICE TOKEN API ERROR] Failed to register device token: $e');
    }
  }

  /// Unregisters FCM device token from backend API on logout.
  static Future<void> unregisterDeviceToken(String deviceToken) async {
    if (deviceToken.trim().isEmpty) return;
    try {
      print(
        '[DEVICE TOKEN API] Unregistering FCM device token from backend...',
      );
      final encodedToken = Uri.encodeComponent(deviceToken.trim());
      await ApiClient.delete('/api/users/device-token/$encodedToken');
      print('[DEVICE TOKEN API] FCM device token unregistered successfully');
    } catch (e) {
      print('[DEVICE TOKEN API ERROR] Failed to unregister device token: $e');
    }
  }
}
