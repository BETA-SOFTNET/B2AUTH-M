import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as prov;
import 'package:uuid/uuid.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/models/user_account.dart';
import '../../core/providers/account_provider.dart';
import '../../core/services/local_storage_service.dart';
import '../../manage_account_api_bundle/core/network/token_service.dart';
import '../../manage_account_api_bundle/data/providers/account_provider.dart'
    as manage_acc;
import '../../manage_account_api_bundle/models/user_model.dart';
import 'notifiers/auth_notifier.dart';

/// Synchronizes a freshly authenticated or onboarded account across TokenService,
/// LocalStorageService, AccountProvider, and AuthNotifier / authProvider.
Future<void> syncAuthenticatedAccountToApp(
  BuildContext context,
  WidgetRef ref, {
  required String email,
  UserModel? user,
  String? accountTypeOverride,
  String? fallbackAccessToken,
}) async {
  final accountProvider = prov.Provider.of<AccountProvider>(
    context,
    listen: false,
  );
  final authNotifier = prov.Provider.of<AuthNotifier>(context, listen: false);

  final cleanEmail = email.trim().toLowerCase();
  final normalizedEmail =
      cleanEmail.contains('@') ? cleanEmail : '$cleanEmail@bnxmail.com';
  final accessToken =
      (await TokenService.getAccessToken(normalizedEmail)) ??
      fallbackAccessToken ??
      '';
  final storedSettings =
      (await TokenService.getUserSettings(normalizedEmail)) ??
      <String, dynamic>{};

  final rawType =
      accountTypeOverride ??
      user?.accountType ??
      storedSettings['accountType']?.toString() ??
      storedSettings['mode']?.toString();
  final isBusiness =
      (rawType != null && rawType.toUpperCase().contains('BUSINESS')) ||
      (storedSettings['role']?.toString().toUpperCase().contains('ORG') ==
          true) ||
      (storedSettings['organization'] != null);
  final resolvedType = isBusiness ? AccountType.business : AccountType.personal;

  final fallbackHandle =
      normalizedEmail.contains('@')
          ? normalizedEmail.split('@').first
          : normalizedEmail;
  final resolvedName =
      (user != null && user.name.trim().isNotEmpty)
          ? user.name.trim()
          : (storedSettings['fullName']?.toString().trim().isNotEmpty == true
              ? storedSettings['fullName'].toString().trim()
              : fallbackHandle);

  final savedAvatar =
      user?.avatarUrl ?? (await TokenService.getUserAvatar(normalizedEmail));

  UserAccount? existingAccount;
  for (final a in accountProvider.accounts) {
    if (a.email.trim().toLowerCase() == normalizedEmail) {
      existingAccount = a;
      break;
    }
  }

  if (existingAccount == null) {
    final newAcc = UserAccount(
      id: const Uuid().v4(),
      name: resolvedName,
      displayName: resolvedName,
      username: user?.username ?? fallbackHandle,
      email: normalizedEmail,
      avatarLetter:
          resolvedName.isNotEmpty ? resolvedName[0].toUpperCase() : 'B',
      createdAt: DateTime.now(),
      lastUsed: DateTime.now(),
      type: resolvedType,
      avatarUrl: savedAvatar,
      token: accessToken,
    );
    if (accessToken.isNotEmpty) {
      LocalStorageService.setAccountToken(newAcc.id, accessToken);
      LocalStorageService.setString('token_${newAcc.id}', accessToken);
      LocalStorageService.setString('token_$normalizedEmail', accessToken);
      LocalStorageService.setString('access_token', accessToken);
    }
    LocalStorageService.setString('active_email', normalizedEmail);
    LocalStorageService.setString(
      'account_type_${newAcc.id}',
      resolvedType == AccountType.business ? 'BUSINESS' : 'PERSONAL',
    );
    LocalStorageService.setSelectedAccountId(newAcc.id);
    accountProvider.addAccount(newAcc);
    existingAccount = newAcc;
  } else {
    if (accessToken.isNotEmpty) {
      existingAccount.token = accessToken;
      LocalStorageService.setAccountToken(existingAccount.id, accessToken);
      LocalStorageService.setString('token_${existingAccount.id}', accessToken);
      LocalStorageService.setString('token_$normalizedEmail', accessToken);
      LocalStorageService.setString('access_token', accessToken);
    }
    existingAccount.email = normalizedEmail;
    existingAccount.type = resolvedType;
    if (resolvedName.isNotEmpty &&
        (existingAccount.name.isEmpty ||
            existingAccount.name == fallbackHandle)) {
      existingAccount.name = resolvedName;
      existingAccount.displayName = resolvedName;
    }
    if (savedAvatar != null && savedAvatar.isNotEmpty) {
      existingAccount.avatarUrl = savedAvatar;
    }
    LocalStorageService.setString('active_email', normalizedEmail);
    LocalStorageService.setString(
      'account_type_${existingAccount.id}',
      resolvedType == AccountType.business ? 'BUSINESS' : 'PERSONAL',
    );
    LocalStorageService.setSelectedAccountId(existingAccount.id);
    existingAccount.lastUsed = DateTime.now();
    accountProvider.updateAccount(existingAccount);
  }

  if (accessToken.isNotEmpty) {
    await TokenService.saveAccountToRegistry({
      'id': existingAccount.id,
      'email': normalizedEmail,
      'name':
          existingAccount.displayName.isNotEmpty
              ? existingAccount.displayName
              : existingAccount.name,
      'accessToken': accessToken,
      'isPrimary': existingAccount.isPrimary,
      'accountType': existingAccount.isBusiness ? 'BUSINESS' : 'PERSONAL',
    });
  }

  accountProvider.switchAccount(existingAccount.id, authNotifier: authNotifier);
  if (accessToken.isNotEmpty) {
    authNotifier.loginSuccess(
      accessToken: accessToken,
      email: existingAccount.email,
    );
  } else {
    authNotifier.login();
  }
  ref
      .read(authProvider.notifier)
      .login(
        accessToken: accessToken.isNotEmpty ? accessToken : null,
        email: existingAccount.email,
      );

  if (accessToken.isNotEmpty) {
    final syncedAccount = existingAccount;
    final accountsNotifier = ref.read(manage_acc.accountsProvider.notifier);
    final authController = ref.read(authControllerProvider.notifier);

    LocalStorageService.setString('active_email', syncedAccount.email.trim().toLowerCase());
    LocalStorageService.setString('access_token', accessToken);
    unawaited(() async {
      final refreshToken = await TokenService.getRefreshToken();
      await TokenService.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken ?? '',
        email: syncedAccount.email,
      );
      await authController.recordAuthenticatedSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        userId: syncedAccount.id,
        email: syncedAccount.email,
        activeTenantId: syncedAccount.isBusiness ? 'BUSINESS' : 'PERSONAL',
      );
      await accountsNotifier.switchAccount(syncedAccount.email);
    }());
    accountProvider.fetchProfileFromApi(
      accessToken,
      targetAccountId: existingAccount.id,
    );
  }
}
