import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/providers/account_provider.dart';
import '../../core/models/user_account.dart';
import '../../core/services/local_storage_service.dart';
import '../../core/utils/platform_utils.dart';
import '../theme/macos_theme.dart';
import '../../widgets/b2auth_logo.dart';
import '../../manage_account_api_bundle/screens/manage_account_screen.dart';

class MacOsSettingsView extends StatefulWidget {
  final bool isActive;
  const MacOsSettingsView({super.key, this.isActive = true});

  @override
  State<MacOsSettingsView> createState() => _MacOsSettingsViewState();
}

class _MacOsSettingsViewState extends State<MacOsSettingsView> {
  bool _isEditingRecovery = false;
  bool _isRefreshing = false;
  late TextEditingController _recoveryEmailController;
  late TextEditingController _recoveryPhoneController;
  String? _lastSyncedAccountKey;

  @override
  void initState() {
    super.initState();
    _recoveryEmailController = TextEditingController();
    _recoveryPhoneController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncForSelectedAccountIfChanged();
    });
  }

  @override
  void didUpdateWidget(covariant MacOsSettingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _refreshSettingsFromApi();
    }
  }

  Future<void> _refreshSettingsFromApi() async {
    if (!mounted || _isRefreshing) return;
    final accountProvider = context.read<AccountProvider>();
    final user = accountProvider.selectedAccount;
    if (user == null) return;
    final token = _resolveAccessToken(user);
    if (token.isEmpty) return;

    setState(() => _isRefreshing = true);
    try {
      await accountProvider.fetchProfileFromApi(
        token,
        targetAccountId: user.id,
      );
      if (mounted) {
        _syncControllersWithAccount(accountProvider.selectedAccount);
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  String _resolveAccessToken(UserAccount? user) {
    if (user == null) return '';
    return user.token ??
        LocalStorageService.getAccountToken(user.id) ??
        LocalStorageService.getString('token_${user.id}') ??
        LocalStorageService.getString('token_${user.email.toLowerCase()}') ??
        LocalStorageService.getString('access_token') ??
        '';
  }

  void _syncForSelectedAccountIfChanged() {
    if (!mounted) return;
    final accountProvider = context.read<AccountProvider>();
    final user = accountProvider.selectedAccount;
    if (user == null) return;
    final nextKey =
        '${user.id}|${user.email.trim().toLowerCase()}|${user.token ?? ''}';
    if (nextKey == _lastSyncedAccountKey) return;
    _lastSyncedAccountKey = nextKey;

    final token = _resolveAccessToken(user);
    if (token.isNotEmpty) {
      accountProvider.fetchProfileFromApi(token, targetAccountId: user.id);
    }
  }

  void _syncControllersWithAccount(UserAccount? user) {
    if (user == null || _isEditingRecovery) return;
    final savedEmail = LocalStorageService.getString('recovery_email_${user.id}');
    final savedPhone = LocalStorageService.getString('recovery_phone_${user.id}');

    final emailVal = (user.recoveryEmail != null && user.recoveryEmail!.isNotEmpty)
        ? user.recoveryEmail!
        : (savedEmail ?? '');

    final phoneVal = (user.phoneNumber != null && user.phoneNumber!.isNotEmpty)
        ? user.phoneNumber!
        : (savedPhone ?? '');

    if (_recoveryEmailController.text != emailVal) {
      _recoveryEmailController.text = emailVal;
    }
    if (_recoveryPhoneController.text != phoneVal) {
      _recoveryPhoneController.text = phoneVal;
    }
  }

  @override
  void dispose() {
    _recoveryEmailController.dispose();
    _recoveryPhoneController.dispose();
    super.dispose();
  }

  void _showFeedback(String message) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: MacOsTheme.brandBlue,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MacOsTheme.radiusSmall)),
        width: MediaQuery.sizeOf(context).width > 440 ? 380 : null,
      ),
    );
  }

  Future<void> _saveRecoveryDetails(UserAccount user) async {
    final email = _recoveryEmailController.text.trim();
    final phone = _recoveryPhoneController.text.trim();

    final accountProvider = context.read<AccountProvider>();
    final token = _resolveAccessToken(user);

    setState(() {
      _isEditingRecovery = false;
    });

    if (token.isNotEmpty) {
      final res = await accountProvider.updateRecoveryOptions(
        token: token,
        recoveryEmail: email,
        phoneNumber: phone,
      );
      if (!mounted) return;
      _showFeedback(
        res['success'] == true
            ? 'Recovery details updated successfully!'
            : (res['message']?.toString() ?? 'Failed to update recovery details'),
      );
      return;
    }

    if (email.isNotEmpty) {
      LocalStorageService.setString('recovery_email_${user.id}', email);
    }
    if (phone.isNotEmpty) {
      LocalStorageService.setString('recovery_phone_${user.id}', phone);
    }
    _showFeedback('Recovery details updated successfully!');
  }

  @override
  Widget build(BuildContext context) {
    final accountProvider = context.watch<AccountProvider>();
    final user = accountProvider.selectedAccount;
    if (user != null) {
      final currentKey =
          '${user.id}|${user.email.trim().toLowerCase()}|${user.token ?? ''}';
      if (_lastSyncedAccountKey != null && currentKey != _lastSyncedAccountKey) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _syncForSelectedAccountIfChanged();
        });
      }
    }

    _syncControllersWithAccount(user);

    if (user == null) {
      return const B2AuthReloadView(message: 'Loading account settings...');
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxWidth = constraints.maxWidth;
        final double hPadding = maxWidth < 650 ? 16.0 : (maxWidth < 950 ? 28.0 : 48.0);
        final double vPadding = maxWidth < 650 ? 20.0 : 36.0;
        final bool isNarrowHeader = maxWidth < 500;

        final manageAccountBtn = OutlinedButton.icon(
          onPressed: () {
            final activeAcc = context.read<AccountProvider>().selectedAccount;
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ManageAccountScreen(
                  initialTab: 0,
                  accountEmail: activeAcc?.email,
                ),
              ),
            );
          },
          icon: const Icon(Icons.manage_accounts_outlined, size: 16),
          label: const Text('Manage Account'),
          style: OutlinedButton.styleFrom(
            foregroundColor: MacOsTheme.brandBlue,
            side: const BorderSide(color: MacOsTheme.brandBlue, width: 1.2),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );

        final refreshBtn = Tooltip(
          message: 'Refresh Settings',
          child: OutlinedButton.icon(
            onPressed: _isRefreshing ? null : _refreshSettingsFromApi,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: MacOsTheme.brandBlue,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, size: 16),
            label: Text(_isRefreshing ? 'Refreshing...' : 'Refresh'),
            style: OutlinedButton.styleFrom(
              foregroundColor: MacOsTheme.brandBlue,
              side: const BorderSide(color: MacOsTheme.border, width: 1.2),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        );

        const settingsHeaderText = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Account Settings',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: MacOsTheme.textPrimary,
                letterSpacing: -0.4,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Manage your recovery information and security preferences.',
              style: TextStyle(
                fontSize: 14,
                color: MacOsTheme.textTertiary,
              ),
            ),
          ],
        );

        return RefreshIndicator(
          color: MacOsTheme.brandBlue,
          onRefresh: _refreshSettingsFromApi,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              hPadding,
              vPadding,
              hPadding,
              PlatformUtils.isMobile ? 96.0 : vPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Header with Manage Account & Refresh Action Buttons
                if (isNarrowHeader) ...[
                  settingsHeaderText,
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [manageAccountBtn, refreshBtn],
                  ),
                ] else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Expanded(child: settingsHeaderText),
                      const SizedBox(width: 16),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          refreshBtn,
                          const SizedBox(width: 10),
                          manageAccountBtn,
                        ],
                      ),
                    ],
                  ),
              const SizedBox(height: 24),

              // 2. Main Content Grid (Two Cards side by side or stacked)
              LayoutBuilder(
                builder: (context, cardConstraints) {
                  final bool isWide = cardConstraints.maxWidth >= 760;

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildRecoveryCard(user),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: _buildPreferencesCard(),
                        ),
                      ],
                    );
                  } else {
                    return Column(
                      children: [
                        _buildRecoveryCard(user),
                        const SizedBox(height: 24),
                        _buildPreferencesCard(),
                      ],
                    );
                  }
                },
              ),
            ],
          ),
        ),
        );
      },
    );
  }

  Widget _buildRecoveryCard(UserAccount user) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (_isEditingRecovery) _saveRecoveryDetails(user);
        },
        const SingleActivator(LogicalKeyboardKey.numpadEnter): () {
          if (_isEditingRecovery) _saveRecoveryDetails(user);
        },
      },
      child: Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
        border: Border.all(color: MacOsTheme.border, width: 1.0),
        boxShadow: MacOsTheme.cardShadow,
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: Color(0xFFEFF6FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: MacOsTheme.brandBlue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Recovery Information',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: MacOsTheme.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Keep your recovery details up to date to secure your account.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: MacOsTheme.textTertiary,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Recovery Email
          const Text(
            'Recovery Email',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: MacOsTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Used to recover your account and receive important notifications.',
            style: TextStyle(
              fontSize: 12,
              color: MacOsTheme.textTertiary,
            ),
          ),
          const SizedBox(height: 8),

          Container(
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(MacOsTheme.radiusMedium),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                const Icon(
                  Icons.mail_outline_rounded,
                  color: Color(0xFF64748B),
                  size: 18,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _isEditingRecovery
                      ? TextField(
                          controller: _recoveryEmailController,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _saveRecoveryDetails(user),
                          onEditingComplete: () => _saveRecoveryDetails(user),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: MacOsTheme.textPrimary,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        )
                      : Text(
                          _recoveryEmailController.text.isNotEmpty
                              ? _recoveryEmailController.text
                              : 'Not set',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: _recoveryEmailController.text.isNotEmpty
                                ? MacOsTheme.textPrimary
                                : MacOsTheme.textTertiary,
                          ),
                        ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Phone Number
          const Text(
            'Phone Number',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: MacOsTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Used for account recovery and security alerts.',
            style: TextStyle(
              fontSize: 12,
              color: MacOsTheme.textTertiary,
            ),
          ),
          const SizedBox(height: 8),

          Container(
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(MacOsTheme.radiusMedium),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                const Icon(
                  Icons.phone_outlined,
                  color: Color(0xFF64748B),
                  size: 18,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _isEditingRecovery
                      ? TextField(
                          controller: _recoveryPhoneController,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _saveRecoveryDetails(user),
                          onEditingComplete: () => _saveRecoveryDetails(user),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: MacOsTheme.textPrimary,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        )
                      : Text(
                          _recoveryPhoneController.text.isNotEmpty
                              ? _recoveryPhoneController.text
                              : 'Not set',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: MacOsTheme.textPrimary,
                          ),
                        ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          // Action Button (Bottom Right)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (_isEditingRecovery) ...[
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _isEditingRecovery = false;
                      _syncControllersWithAccount(user);
                    });
                  },
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(MacOsTheme.radiusMedium),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              ElevatedButton.icon(
                onPressed: () {
                  if (_isEditingRecovery) {
                    _saveRecoveryDetails(user);
                  } else {
                    setState(() {
                      _isEditingRecovery = true;
                    });
                  }
                },
                icon: Icon(
                  _isEditingRecovery ? Icons.check_rounded : Icons.edit_outlined,
                  size: 15,
                  color: Colors.white,
                ),
                label: Text(
                  _isEditingRecovery ? 'Save Details' : 'Edit Details',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: MacOsTheme.brandBlue,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(MacOsTheme.radiusMedium),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

  Widget _buildPreferencesCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
        border: Border.all(color: MacOsTheme.border, width: 1.0),
        boxShadow: MacOsTheme.cardShadow,
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: Color(0xFFF5F3FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.settings_outlined,
                  color: Color(0xFF2F02BF),
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Preferences',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: MacOsTheme.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Customize your account experience and security preferences.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: MacOsTheme.textTertiary,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 52),

          // Center illustration & placeholder
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF5F3FF),
                        shape: BoxShape.circle,
                      ),
                    ),
                    // Small floating dots
                    Positioned(
                      top: 4,
                      right: 12,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Color(0xFF818CF8),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 12,
                      left: 8,
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: const BoxDecoration(
                          color: Color(0xFF2F02BF),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.settings_outlined,
                      size: 34,
                      color: Color(0xFF2F02BF),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'Additional settings coming soon',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: MacOsTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  "We're working on new features to give you more\ncontrol over your account.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: MacOsTheme.textTertiary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 52),
        ],
      ),
    );
  }
}
