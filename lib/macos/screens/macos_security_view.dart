import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/account_provider.dart';
import '../../core/providers/security_provider.dart';
import '../../core/services/auth_api_service.dart';
import '../../core/services/security_api_service.dart';
import '../../core/services/user_profile_api_service.dart';
import '../../core/services/local_storage_service.dart';
import '../../core/utils/platform_utils.dart';
import '../../core/utils/user_agent_parser.dart';
import '../../screens/auth/notifiers/auth_notifier.dart';
import '../../widgets/app_logo_badge.dart';
import '../../widgets/disable_2fa_dialog.dart';
import '../../widgets/enable_2fa_dialog.dart';
import '../theme/macos_theme.dart';

class MacOsSecurityView extends StatefulWidget {
  final bool isActive;
  const MacOsSecurityView({super.key, this.isActive = true});

  @override
  State<MacOsSecurityView> createState() => _MacOsSecurityViewState();
}

class _MacOsSecurityViewState extends State<MacOsSecurityView> {
  final SecurityApiService _securityApiService = SecurityApiService();
  final AuthApiService _authApiService = AuthApiService();

  List<Map<String, dynamic>> _devices = [];
  List<Map<String, dynamic>> _externalApps = [];
  List<dynamic> _authAccounts = [];
  final Set<String> _terminatingDeviceIds = {};
  final Set<String> _terminatingExternalIds = {};
  final Set<String> _deletingAuthAccountIds = {};
  bool _isLoadingSessions = false;
  bool _isLoadingApps = false;
  bool _showAllSessions = false;
  bool _showAllExternalApps = false;
  String? _twoFaStatusBanner;
  String? _lastSyncedAccountKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncForSelectedAccountIfChanged();
    });
  }

  @override
  void didUpdateWidget(covariant MacOsSecurityView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _fetchSecurityDataFromApi();
    }
  }

  String _authenticatorCacheKey() {
    final acc = context.read<AccountProvider>().selectedAccount;
    final email = (acc?.email ?? '').trim().toLowerCase();
    if (email.isNotEmpty) return 'cloud_authenticator_accounts_$email';
    return 'cloud_authenticator_accounts';
  }

  void _syncForSelectedAccountIfChanged() {
    if (!mounted) return;
    final acc = context.read<AccountProvider>().selectedAccount;
    final nextKey =
        '${acc?.id ?? ''}|${acc?.email.trim().toLowerCase() ?? ''}|${acc?.token ?? ''}';
    if (nextKey == _lastSyncedAccountKey) return;
    _lastSyncedAccountKey = nextKey;
    _fetchSecurityDataFromApi();
  }

  static List<dynamic> _extractList(dynamic raw, List<String> nestedKeys) {
    if (raw is List) return raw;
    if (raw is Map) {
      for (final key in nestedKeys) {
        final v = raw[key];
        if (v is List) return v;
      }
      if (raw['data'] is List) return raw['data'] as List;
    }
    return const [];
  }

  static String? _firstNonEmpty(List<dynamic> candidates) {
    for (final c in candidates) {
      final s = c?.toString().trim() ?? '';
      if (s.isNotEmpty) return s;
    }
    return null;
  }

  static String _authAccountId(dynamic acc) {
    if (acc is Map) {
      return _firstNonEmpty([
            acc['id'],
            acc['_id'],
            acc['accountId'],
          ]) ??
          '';
    }
    return '';
  }

  static IconData _sessionDeviceIcon(String deviceName) {
    final lower = deviceName.toLowerCase();
    if (lower.contains('windows')) return Icons.window_rounded;
    if (lower.contains('iphone') || lower.contains('android')) {
      return Icons.smartphone_rounded;
    }
    if (lower.contains('ipad')) return Icons.tablet_mac_rounded;
    return Icons.computer_rounded;
  }

  String _resolveAccessToken() {
    final accountProvider = context.read<AccountProvider>();
    final currentAcc = accountProvider.selectedAccount;
    return currentAcc?.token ??
        LocalStorageService.getAccountToken(currentAcc?.id ?? '') ??
        LocalStorageService.getString('token_${currentAcc?.id}') ??
        LocalStorageService.getString(
          'token_${currentAcc?.email.toLowerCase()}',
        ) ??
        context.read<AuthNotifier>().accessToken ??
        LocalStorageService.getString('access_token') ??
        '';
  }

  Future<void> _fetchSecurityDataFromApi() async {
    final token = _resolveAccessToken();
    if (mounted) {
      setState(() {
        _devices = [];
        _externalApps = [];
        _authAccounts = [];
        _showAllSessions = false;
        _showAllExternalApps = false;
        _isLoadingSessions = token.isNotEmpty;
        _isLoadingApps = token.isNotEmpty;
      });
    }
    if (token.isEmpty) return;

    try {
      // Fetch all 4 security endpoints in parallel with the latest token
      final latestToken = _resolveAccessToken();
      final effectiveToken = latestToken.isNotEmpty ? latestToken : token;

      final results = await Future.wait<ApiResponse>([
        UserProfileApiService().fetchCurrentUser(accessToken: effectiveToken),
        _securityApiService.fetchActiveSessions(effectiveToken),
        _securityApiService.fetchExternalSessions(effectiveToken),
        _securityApiService.fetch2FaAccounts(effectiveToken),
      ]);
      if (!mounted) return;

      final meRes = results[0];
      var response = results[1];
      var extResponse = results[2];
      final twoFaAccs = results[3];

      // 0. Sync 2-Step Verification state from GET /users/me
      if (meRes.success) {
        final is2faEnabled = SecurityApiService.parseTwoFactorEnabled(
          meRes.data,
        );
        if (is2faEnabled != null) {
          context.read<SecurityProvider>().sync2FAStatus(is2faEnabled);
        }
      }

      // Retry sessions/external once with fresh token if they failed
      if (!response.success || !extResponse.success) {
        final retryToken = _resolveAccessToken();
        final tok = retryToken.isNotEmpty ? retryToken : effectiveToken;
        if (!response.success) {
          debugPrint(
            '[MacOsSecurityView] fetchActiveSessions failed (${response.statusCode}): ${response.message}; retrying',
          );
          response = await _securityApiService.fetchActiveSessions(tok);
        }
        if (!extResponse.success) {
          debugPrint(
            '[MacOsSecurityView] fetchExternalSessions failed (${extResponse.statusCode}): ${extResponse.message}; retrying',
          );
          extResponse = await _securityApiService.fetchExternalSessions(tok);
        }
        if (!mounted) return;
      }

      // 1. Parse active user sessions: GET /auth/sessions
      if (response.success) {
        final sessionList = _extractList(
          response.data,
          const ['sessions', 'activeSessions', 'data', 'items'],
        );
        setState(() {
          _devices = sessionList.whereType<Map>().map<Map<String, dynamic>>((s) {
            final String ua = s['userAgent']?.toString().trim() ?? '';
            final String? explicitDevice = _firstNonEmpty([
              s['deviceInfo'],
              s['deviceName'],
              s['device'],
              s['os'],
              s['platform'],
            ]);
            final String deviceInfo =
                (explicitDevice != null &&
                    explicitDevice.toLowerCase() != 'unknown' &&
                    explicitDevice.toLowerCase() != 'unknown device')
                ? explicitDevice
                : UserAgentParser.parseDeviceName(ua);

            final String ip =
                s['ipAddress']?.toString() ?? s['ip']?.toString() ?? '';
            final String? explicitBrowser = _firstNonEmpty([s['browser']]);
            final String browser =
                explicitBrowser ?? UserAgentParser.parseBrowserName(ua);
            final String location = s['location']?.toString() ?? '';
            final parts = <String>[
              if (ip.isNotEmpty) ip,
              if (browser.isNotEmpty) browser,
              if (location.isNotEmpty) location,
            ];
            return {
              'id':
                  s['id']?.toString() ??
                  s['_id']?.toString() ??
                  s['sessionId']?.toString() ??
                  '',
              'name': deviceInfo,
              'ip': ip,
              'browser': browser,
              'details': parts.join(' • '),
            };
          }).toList();
        });
      }

      // 2. Parse external third-party sessions: GET /auth/sessions/external
      if (extResponse.success) {
        final extList = _extractList(
          extResponse.data,
          const ['externalSessions', 'sessions', 'apps', 'data', 'items'],
        );
        setState(() {
          _externalApps = extList.whereType<Map>().map<Map<String, dynamic>>((e) {
            final String appName =
                e['appName']?.toString() ??
                e['clientName']?.toString() ??
                e['applicationName']?.toString() ??
                e['app']?.toString() ??
                e['name']?.toString() ??
                e['deviceInfo']?.toString() ??
                'External App';
            final String ip =
                e['ipAddress']?.toString() ?? e['ip']?.toString() ?? '';
            final String ua = e['userAgent']?.toString().trim() ?? '';
            final String? explicitBrowser = _firstNonEmpty([
              e['browser'],
              e['os'],
            ]);
            final String browser =
                explicitBrowser ?? UserAgentParser.formatBrowserOnDevice(ua);
            final parts = <String>[
              if (ip.isNotEmpty) ip,
              if (browser.isNotEmpty) browser,
            ];
            return {
              'id':
                  e['id']?.toString() ??
                  e['_id']?.toString() ??
                  e['sessionId']?.toString() ??
                  '',
              'name': appName,
              'details': parts.join(' • '),
              'isVerified': true,
            };
          }).toList();
        });
      }

      // 3. Parse 2FA cloud accounts: GET /users/2fa/accounts
      if (twoFaAccs.success) {
        if (!mounted) return;
        final list = _extractList(
          twoFaAccs.data,
          const ['accounts', 'twoFaAccounts', 'items'],
        );
        setState(() {
          _authAccounts = list;
        });
        LocalStorageService.setString(
          _authenticatorCacheKey(),
          jsonEncode(list),
        );
      } else {
        final savedAuthAccountsJson = LocalStorageService.getString(
          _authenticatorCacheKey(),
        );
        if (savedAuthAccountsJson != null && savedAuthAccountsJson.isNotEmpty) {
          try {
            final decoded = jsonDecode(savedAuthAccountsJson) as List;
            if (!mounted) return;
            setState(() {
              _authAccounts = decoded;
            });
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('Error fetching security sessions from API: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingSessions = false;
          _isLoadingApps = false;
        });
      }
    }
  }

  void _showFeedback(String message) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: MacOsTheme.brandBlue,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MacOsTheme.radiusSmall),
        ),
        width: MediaQuery.sizeOf(context).width > 440 ? 380 : null,
      ),
    );
  }

  void _showPasswordChangeDialog() {
    final oldController = TextEditingController();
    final newController = TextEditingController();
    bool obscureOld = true;
    bool obscureNew = true;
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (modalCtx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(MacOsTheme.radiusMedium),
          ),
          title: const Text(
            'Change Password',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Update your master account password securely.',
                  style: TextStyle(
                    fontSize: 12,
                    color: MacOsTheme.textTertiary,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: oldController,
                  obscureText: obscureOld,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Current Password',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        MacOsTheme.radiusSmall,
                      ),
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureOld
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                      ),
                      onPressed: () =>
                          setDialogState(() => obscureOld = !obscureOld),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: newController,
                  obscureText: obscureNew,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        MacOsTheme.radiusSmall,
                      ),
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureNew
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                      ),
                      onPressed: () =>
                          setDialogState(() => obscureNew = !obscureNew),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(modalCtx),
              child: const Text(
                'Cancel',
                style: TextStyle(color: MacOsTheme.textTertiary),
              ),
            ),
            ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      if (oldController.text.isNotEmpty &&
                          newController.text.isNotEmpty) {
                        setDialogState(() => isSubmitting = true);
                        final token =
                            context.read<AuthNotifier>().accessToken ??
                            LocalStorageService.getString('access_token') ??
                            '';
                        final response = await _authApiService.changePassword(
                          accessToken: token,
                          oldPassword: oldController.text.trim(),
                          newPassword: newController.text.trim(),
                        );
                        if (modalCtx.mounted) Navigator.pop(modalCtx);
                        if (mounted) {
                          _showFeedback(
                            response.success
                                ? (response.message.isNotEmpty
                                      ? response.message
                                      : 'Password updated successfully!')
                                : (response.message.isNotEmpty
                                      ? response.message
                                      : 'Invalid current password.'),
                          );
                        }
                      } else {
                        _showFeedback('Please fill out all fields');
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: MacOsTheme.brandBlue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Update Password',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the 2-Step Verification modal fetching real setup details from API POST /users/2fa/setup
  void _show2FaWizard() {
    final token = _resolveAccessToken();
    final email =
        context.read<AccountProvider>().selectedAccount?.email ??
        'user@bnxmail.com';
    final securityProvider = context.read<SecurityProvider>();

    Enable2FaDialog.show(
      context,
      securityApiService: _securityApiService,
      accessToken: token,
      accountEmail: email,
      requireApiSuccess: true,
      onEnabled: () {
        securityProvider.enable2FA();
        if (mounted) {
          setState(() {
            _twoFaStatusBanner = null;
          });
          _fetchSecurityDataFromApi();
        }
      },
      onFeedback: _showFeedback,
    );
  }

  /// Opens the "Disable 2-Step Verification" modal connected to POST /users/2fa/disable
  void _showDisable2FaDialog() {
    final token = _resolveAccessToken();
    final securityProvider = context.read<SecurityProvider>();

    Disable2FaDialog.show(
      context,
      securityApiService: _securityApiService,
      accessToken: token,
      onDisabled: (message) {
        securityProvider.toggle2FA(false);
        if (mounted) {
          setState(() {
            _twoFaStatusBanner = message;
          });
          _showFeedback(message);
          _fetchSecurityDataFromApi();
        }
      },
    );
  }

  Widget _build2FaActionControls(
    SecurityProvider security, {
    required bool compact,
  }) {
    if (security.is2FAEnabled) {
      return Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 12,
              vertical: compact ? 5 : 6,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Text(
              'Enabled',
              style: TextStyle(
                fontSize: compact ? 11.5 : 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF059669),
              ),
            ),
          ),
          OutlinedButton(
            onPressed: _showDisable2FaDialog,
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xFFFEF2F2),
              foregroundColor: const Color(0xFFDC2626),
              side: const BorderSide(color: Color(0xFFFECACA)),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 12 : 14,
                vertical: compact ? 6 : 8,
              ),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Disable',
              style: TextStyle(
                fontSize: compact ? 11.5 : 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 5 : 6,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Text(
            'Disabled',
            style: TextStyle(
              fontSize: compact ? 11.5 : 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF64748B),
            ),
          ),
        ),
        ElevatedButton(
          onPressed: _show2FaWizard,
          style: ElevatedButton.styleFrom(
            backgroundColor: MacOsTheme.brandBlue,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 14 : 18,
              vertical: compact ? 6 : 8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shield_rounded,
                size: compact ? 13 : 14,
                color: Colors.white,
              ),
              SizedBox(width: compact ? 4 : 6),
              Text(
                'Enable',
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<bool> _addAuthenticatorAccount(String name, String secret) async {
    final token = _resolveAccessToken();
    if (token.isEmpty) {
      if (mounted) {
        _showFeedback('Please sign in to save authenticator accounts.');
      }
      return false;
    }

    final response = await _securityApiService.add2FaAccount(
      accessToken: token,
      name: name,
      secret: secret,
    );
    if (!mounted) return false;

    if (!response.success) {
      final msg = response.message.isNotEmpty
          ? response.message
          : 'Failed to add authenticator account.';
      _showFeedback(msg);
      return false;
    }

    final refreshed = await _securityApiService.fetch2FaAccounts(token);
    if (!mounted) return true;

    if (refreshed.success && refreshed.data is List) {
      setState(() {
        _authAccounts = List<dynamic>.from(refreshed.data as List);
      });
    } else {
      final created = response.data is Map<String, dynamic>
          ? Map<String, dynamic>.from(response.data as Map<String, dynamic>)
          : <String, dynamic>{
              'id': DateTime.now().millisecondsSinceEpoch.toString(),
              'accountName': name,
              'name': name,
              'secretKey': secret,
              'createdAt': DateTime.now().toIso8601String(),
            };
      setState(() {
        _authAccounts = [..._authAccounts, created];
      });
    }
    LocalStorageService.setString(
      _authenticatorCacheKey(),
      jsonEncode(_authAccounts),
    );
    _showFeedback('Authenticator account "$name" added successfully!');
    return true;
  }

  Future<void> _removeAuthenticatorAccount(String id, {String? name}) async {
    if (id.isEmpty) {
      debugPrint('Cannot delete authenticator account: missing account id');
      _showFeedback('Unable to delete: missing authenticator account ID.');
      return;
    }
    if (_deletingAuthAccountIds.contains(id)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Delete Authenticator Account',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Text(
          name != null && name.isNotEmpty
              ? 'Are you sure you want to delete "$name"?'
              : 'Are you sure you want to delete this authenticator account?',
          style: const TextStyle(fontSize: 13.5, color: MacOsTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deletingAuthAccountIds.add(id));
    try {
      final token = _resolveAccessToken();
      if (token.isEmpty) {
        _showFeedback('Session expired. Please sign in again.');
        return;
      }

      final res = await _securityApiService.delete2FaAccount(
        accessToken: token,
        accountId: id,
      );

      if (!mounted) return;
      if (!res.success) {
        _showFeedback(
          res.message.isNotEmpty
              ? res.message
              : 'Failed to delete authenticator account (${res.statusCode})',
        );
        return;
      }

      final refreshed = await _securityApiService.fetch2FaAccounts(token);
      if (!mounted) return;

      setState(() {
        if (refreshed.success) {
          final refreshedList = _extractList(
            refreshed.data,
            const ['accounts', 'twoFaAccounts', 'data', 'items'],
          );
          _authAccounts = refreshedList
              .where((a) => _authAccountId(a) != id)
              .toList();
        } else {
          _authAccounts = _authAccounts
              .where((a) => _authAccountId(a) != id)
              .toList();
        }
      });

      LocalStorageService.setString(
        _authenticatorCacheKey(),
        jsonEncode(_authAccounts),
      );
      _showFeedback(
        res.message.isNotEmpty ? res.message : 'Account deleted successfully',
      );
    } catch (e) {
      debugPrint('Delete authenticator account error: $e');
      if (mounted) {
        _showFeedback('Failed to delete authenticator account.');
      }
    } finally {
      if (mounted) {
        setState(() => _deletingAuthAccountIds.remove(id));
      } else {
        _deletingAuthAccountIds.remove(id);
      }
    }
  }

  void _showAddAuthenticatorModal() {
    bool isSaving = false;
    final nameController = TextEditingController();
    final secretController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (modalCtx, setDialogState) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 20,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 22,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header Row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF2FF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.shield_outlined,
                                size: 20,
                                color: Color(0xFF2F02BF),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'Add Authenticator Account',
                                    style: TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Connect an authenticator to secure your B2Auth account.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => Navigator.pop(modalCtx),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Enter Account Details (Manual Entry)
                        Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 20,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(
                                  child: Column(
                                    children: [
                                      Container(
                                        width: 48,
                                        height: 48,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFEEF2FF),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          Icons.dialpad_rounded,
                                          size: 24,
                                          color: Color(0xFF2F02BF),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      const Text(
                                        'Enter Account Details',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF1E293B),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      const Text(
                                        'Manually enter the information from your authenticator app.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF64748B),
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                const Text(
                                  'Account Name',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.person_outline_rounded,
                                        size: 18,
                                        color: Color(0xFF94A3B8),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: nameController,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            color: Color(0xFF1E293B),
                                          ),
                                          decoration: const InputDecoration(
                                            border: InputBorder.none,
                                            isDense: true,
                                            contentPadding: EdgeInsets.zero,
                                            hintText: 'e.g. GitHub: vishal',
                                            hintStyle: TextStyle(
                                              color: Color(0xFF94A3B8),
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                const Text(
                                  'Secret Key',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.key_rounded,
                                        size: 18,
                                        color: Color(0xFF94A3B8),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: secretController,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            color: Color(0xFF1E293B),
                                          ),
                                          decoration: const InputDecoration(
                                            border: InputBorder.none,
                                            isDense: true,
                                            contentPadding: EdgeInsets.zero,
                                            hintText: 'Enter 2FA secret',
                                            hintStyle: TextStyle(
                                              color: Color(0xFF94A3B8),
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                // Save Account > Button
                                SizedBox(
                                  width: double.infinity,
                                  height: 42,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF8B5CF6),
                                          Color(0xFF60A5FA),
                                        ],
                                      ),
                                    ),
                                    child: ElevatedButton(
                                      onPressed: isSaving
                                          ? null
                                          : () async {
                                              final accName = nameController
                                                  .text
                                                  .trim();
                                              final secret = secretController
                                                  .text
                                                  .trim();
                                              if (accName.isEmpty ||
                                                  secret.isEmpty) {
                                                _showFeedback(
                                                  'Please provide both Account Name and Secret Key',
                                                );
                                                return;
                                              }
                                              setDialogState(
                                                () => isSaving = true,
                                              );
                                              final saved =
                                                  await _addAuthenticatorAccount(
                                                    accName,
                                                    secret,
                                                  );
                                              if (saved) {
                                                if (modalCtx.mounted) {
                                                  Navigator.pop(modalCtx);
                                                }
                                              } else if (modalCtx.mounted) {
                                                setDialogState(
                                                  () => isSaving = false,
                                                );
                                              }
                                            },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      child: isSaving
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                      Color
                                                    >(Colors.white),
                                              ),
                                            )
                                          : const Text(
                                              'Save Account >',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 14),

                        // Cancel Button
                        SizedBox(
                          width: double.infinity,
                          height: 40,
                          child: TextButton(
                            onPressed: () => Navigator.pop(modalCtx),
                            style: TextButton.styleFrom(
                              backgroundColor: const Color(0xFFF1F5F9),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _terminateSession(String sessionId) async {
    if (sessionId.isEmpty || _terminatingDeviceIds.contains(sessionId)) return;
    _terminatingDeviceIds.add(sessionId);
    setState(() => _devices.removeWhere((d) => d['id'] == sessionId));
    try {
      final token = _resolveAccessToken();
      final res = await _securityApiService.terminateSession(
        accessToken: token,
        sessionId: sessionId,
      );
      if (mounted) {
        _showFeedback(
          res.success
              ? 'Session signed out successfully'
              : 'Failed to revoke session (${res.statusCode})',
        );
      }
    } catch (e) {
      debugPrint('Terminate session error: $e');
    } finally {
      _terminatingDeviceIds.remove(sessionId);
    }
  }

  Future<void> _terminateExternalSession(String sessionId) async {
    if (sessionId.isEmpty || _terminatingExternalIds.contains(sessionId)) {
      return;
    }
    _terminatingExternalIds.add(sessionId);
    setState(() => _externalApps.removeWhere((a) => a['id'] == sessionId));
    try {
      final token = _resolveAccessToken();
      final res = await _securityApiService.terminateExternalSession(
        accessToken: token,
        sessionId: sessionId,
      );
      if (mounted) {
        _showFeedback(
          res.success
              ? 'Access removed successfully'
              : 'Failed to remove access (${res.statusCode})',
        );
      }
    } catch (e) {
      debugPrint('Terminate external session error: $e');
    } finally {
      _terminatingExternalIds.remove(sessionId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final security = context.watch<SecurityProvider>();
    final selectedAcc = context.watch<AccountProvider>().selectedAccount;
    final currentKey =
        '${selectedAcc?.id ?? ''}|${selectedAcc?.email.trim().toLowerCase() ?? ''}|${selectedAcc?.token ?? ''}';
    if (_lastSyncedAccountKey != null && currentKey != _lastSyncedAccountKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncForSelectedAccountIfChanged();
      });
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxWidth = constraints.maxWidth;
        final bool isMultiColumn = maxWidth >= 860;
        final double hPadding = maxWidth < 650
            ? 16.0
            : (maxWidth < 950 ? 28.0 : 48.0);
        final double vPadding = maxWidth < 650 ? 20.0 : 36.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            hPadding,
            vPadding,
            hPadding,
            PlatformUtils.isMobile ? 96.0 : vPadding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Page Header
              const Text(
                'Security Dashboard',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: MacOsTheme.textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Settings and recommendations to help you keep your account secure.',
                style: TextStyle(fontSize: 14, color: MacOsTheme.textTertiary),
              ),
              const SizedBox(height: 20),
              if (_twoFaStatusBanner != null) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                        color: Color(0xFF059669),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _twoFaStatusBanner!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF065F46),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _twoFaStatusBanner = null),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: Color(0xFF059669),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else
                const SizedBox(height: 4),

              if (isMultiColumn)
                // Two Column Grid (Wide screen)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left Column (Signing In + Active Sessions)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSigningInCard(security),
                          const SizedBox(height: 36),
                          _buildActiveSessionsCard(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 28),
                    // Right Column (Cloud Authenticator + Third-party Apps)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildCloudAuthenticatorCard(),
                          const SizedBox(height: 36),
                          _buildThirdPartyAppsCard(),
                        ],
                      ),
                    ),
                  ],
                )
              else
                // Single Column Stacked Layout (Narrow/Minimized window)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSigningInCard(security),
                    const SizedBox(height: 28),
                    _buildCloudAuthenticatorCard(),
                    const SizedBox(height: 28),
                    _buildActiveSessionsCard(),
                    const SizedBox(height: 28),
                    _buildThirdPartyAppsCard(),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  /// Section 1: SIGNING IN TO B2AUTH
  Widget _buildSigningInCard(SecurityProvider security) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(
              Icons.lock_outline_rounded,
              size: 14,
              color: MacOsTheme.textTertiary,
            ),
            SizedBox(width: 8),
            Text(
              'SIGNING IN TO B2AUTH',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: MacOsTheme.textTertiary,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
            border: Border.all(color: MacOsTheme.border),
            boxShadow: MacOsTheme.cardShadow,
          ),
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (context, cardConstraints) {
              final bool isCardNarrow = cardConstraints.maxWidth < 360;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row 1: Password
                  if (isCardNarrow) ...[
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF0F4FE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.lock_outline_rounded,
                            color: MacOsTheme.brandBlue,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Password',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: MacOsTheme.textPrimary,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _showPasswordChangeDialog,
                          icon: const Icon(
                            Icons.edit_outlined,
                            size: 13,
                            color: MacOsTheme.brandBlue,
                          ),
                          label: const Text(
                            'Change',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: MacOsTheme.brandBlue,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFC7D2FE)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'A secure password helps protect your B2Auth account.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: MacOsTheme.textTertiary,
                      ),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF0F4FE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.lock_outline_rounded,
                            color: MacOsTheme.brandBlue,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'Password',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: MacOsTheme.textPrimary,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'A secure password helps protect your B2Auth account.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: MacOsTheme.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: _showPasswordChangeDialog,
                          icon: const Icon(
                            Icons.edit_outlined,
                            size: 14,
                            color: MacOsTheme.brandBlue,
                          ),
                          label: const Text(
                            'Change',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: MacOsTheme.brandBlue,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFC7D2FE)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Divider(height: 1, color: MacOsTheme.border),
                  ),
                  // Row 2: 2-Step Verification
                  if (isCardNarrow) ...[
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF0F4FE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            color: MacOsTheme.brandBlue,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '2-Step Verification',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: MacOsTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                security.is2FAEnabled ? 'On' : 'Off',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: security.is2FAEnabled
                                      ? MacOsTheme.success
                                      : MacOsTheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _build2FaActionControls(security, compact: true),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF0F4FE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            color: MacOsTheme.brandBlue,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '2-Step Verification',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: MacOsTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                security.is2FAEnabled ? 'On' : 'Off',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: security.is2FAEnabled
                                      ? MacOsTheme.success
                                      : MacOsTheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _build2FaActionControls(security, compact: false),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  /// Section 2: CLOUD AUTHENTICATOR
  Widget _buildCloudAuthenticatorCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: const [
                  Icon(
                    Icons.smartphone_rounded,
                    size: 14,
                    color: MacOsTheme.textTertiary,
                  ),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'CLOUD AUTHENTICATOR',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: MacOsTheme.textTertiary,
                        letterSpacing: 0.6,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: _showAddAuthenticatorModal,
              icon: const Icon(Icons.add, size: 14, color: Colors.white),
              label: const Text(
                'Add account',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: MacOsTheme.brandBlue,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
            border: Border.all(color: MacOsTheme.border),
            boxShadow: MacOsTheme.cardShadow,
          ),
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
          child: _authAccounts.isEmpty
              ? Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF0F4FE),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.phone_iphone_rounded,
                        color: MacOsTheme.brandBlue,
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'No authenticator accounts synced.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: MacOsTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Add an account to keep your B2Auth account secure.',
                      style: TextStyle(
                        fontSize: 12,
                        color: MacOsTheme.textTertiary,
                      ),
                    ),
                  ],
                )
              : Column(
                  children: _authAccounts.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final acc = entry.value;
                    final name = acc is Map
                        ? ((acc['accountName']?.toString().isNotEmpty == true)
                              ? acc['accountName'].toString()
                              : ((acc['name']?.toString().isNotEmpty == true)
                                    ? acc['name'].toString()
                                    : 'Cloud Authenticator'))
                        : acc.toString();
                    final id = _authAccountId(acc);
                    final code = acc is Map ? acc['code']?.toString() : null;
                    final accountTag = acc is Map
                        ? (acc['account']?.toString() ??
                              acc['email']?.toString() ??
                              '')
                        : '';
                    final statusText = (code != null && code.isNotEmpty)
                        ? 'Code: $code • Synced'
                        : (accountTag.isNotEmpty && !name.contains(accountTag)
                              ? 'Authenticator connected • $accountTag'
                              : 'Authenticator connected');

                    return Column(
                      children: [
                        if (idx > 0)
                          const Divider(height: 16, color: MacOsTheme.border),
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEEF2FF),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.security_rounded,
                                color: Color(0xFF2F02BF),
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: MacOsTheme.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    statusText,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF16A34A),
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: _deletingAuthAccountIds.contains(id)
                                  ? null
                                  : () => _removeAuthenticatorAccount(
                                        id,
                                        name: name,
                                      ),
                              icon: _deletingAuthAccountIds.contains(id)
                                  ? const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                        color: Color(0xFFDC2626),
                                      ),
                                    )
                                  : const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 13,
                                      color: Color(0xFFDC2626),
                                    ),
                              label: Text(
                                _deletingAuthAccountIds.contains(id)
                                    ? 'Removing...'
                                    : 'Remove',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                              style: TextButton.styleFrom(
                                backgroundColor: const Color(0xFFFEF2F2),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  side: const BorderSide(
                                    color: Color(0xFFFEE2E2),
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  /// Section 3: ACTIVE SESSIONS
  Widget _buildActiveSessionsCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(
              Icons.computer_rounded,
              size: 14,
              color: MacOsTheme.textTertiary,
            ),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'ACTIVE SESSIONS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: MacOsTheme.textTertiary,
                  letterSpacing: 0.8,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
            border: Border.all(color: MacOsTheme.border),
            boxShadow: MacOsTheme.cardShadow,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: _isLoadingSessions
              ? const Padding(
                  padding: EdgeInsets.all(24.0),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                )
              : _devices.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(20),
                  alignment: Alignment.center,
                  child: const Text(
                    'No active sessions found.',
                    style: TextStyle(
                      color: MacOsTheme.textTertiary,
                      fontSize: 13,
                    ),
                  ),
                )
              : Builder(
                  builder: (context) {
                    final visibleDevices = _showAllSessions
                        ? _devices
                        : _devices.take(6).toList();
                    return LayoutBuilder(
                      builder: (context, sessionConstraints) {
                        final bool isNarrowSession =
                            sessionConstraints.maxWidth < 340;

                        return Column(
                          children: [
                            ...visibleDevices.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final dev = entry.value;

                              return Column(
                                children: [
                                  if (idx > 0)
                                    const Divider(
                                      height: 16,
                                      color: MacOsTheme.border,
                                    ),
                                  Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFF0F4FE),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          _sessionDeviceIcon(
                                            dev['name']?.toString() ?? '',
                                          ),
                                          color: MacOsTheme.brandBlue,
                                          size: 18,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              dev['name'] ?? 'Unknown Device',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: MacOsTheme.textPrimary,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              dev['details'] ?? '',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: MacOsTheme.textTertiary,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Tooltip(
                                        message: 'Sign Out',
                                        child: TextButton(
                                          onPressed: () =>
                                              _terminateSession(dev['id']),
                                          style: TextButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFFFEF2F2,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              side: const BorderSide(
                                                color: Color(0xFFFEE2E2),
                                              ),
                                            ),
                                            padding: EdgeInsets.symmetric(
                                              horizontal: isNarrowSession
                                                  ? 8
                                                  : 10,
                                              vertical: 6,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.logout_rounded,
                                                size: 13,
                                                color: Color(0xFFDC2626),
                                              ),
                                              if (!isNarrowSession) ...[
                                                const SizedBox(width: 4),
                                                const Text(
                                                  'Sign Out',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFFDC2626),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            }),
                            if (_devices.length > 6) ...[
                              const Divider(
                                height: 16,
                                color: MacOsTheme.border,
                              ),
                              InkWell(
                                onTap: () {
                                  setState(
                                    () => _showAllSessions = !_showAllSessions,
                                  );
                                },
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        _showAllSessions
                                            ? 'Show less'
                                            : 'Show more (${_devices.length - 6} more)',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: MacOsTheme.brandBlue,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        _showAllSessions
                                            ? Icons.keyboard_arrow_up_rounded
                                            : Icons.keyboard_arrow_down_rounded,
                                        size: 16,
                                        color: MacOsTheme.brandBlue,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Section 4: THIRD-PARTY APPS WITH ACCOUNT ACCESS
  Widget _buildThirdPartyAppsCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(
              Icons.language_rounded,
              size: 14,
              color: MacOsTheme.textTertiary,
            ),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'THIRD-PARTY APPS WITH ACCOUNT ACCESS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: MacOsTheme.textTertiary,
                  letterSpacing: 0.8,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
            border: Border.all(color: MacOsTheme.border),
            boxShadow: MacOsTheme.cardShadow,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: _isLoadingApps
              ? const Padding(
                  padding: EdgeInsets.all(24.0),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                )
              : _externalApps.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(20),
                  alignment: Alignment.center,
                  child: const Text(
                    'No third-party apps connected.',
                    style: TextStyle(
                      color: MacOsTheme.textTertiary,
                      fontSize: 13,
                    ),
                  ),
                )
              : Builder(
                  builder: (context) {
                    final visibleApps = _showAllExternalApps
                        ? _externalApps
                        : _externalApps.take(6).toList();
                    return LayoutBuilder(
                      builder: (context, appConstraints) {
                        final bool isNarrowApp = appConstraints.maxWidth < 360;

                        return Column(
                          children: [
                            ...visibleApps.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final app = entry.value;

                              return Column(
                                children: [
                                  if (idx > 0)
                                    const Divider(
                                      height: 16,
                                      color: MacOsTheme.border,
                                    ),
                                  Row(
                                    children: [
                                      AppLogoBadge(
                                        appName: app['name'] ?? 'Bit Tool',
                                        size: 36,
                                        isCircular: true,
                                        preferLetterAvatarForBetaAndAccount:
                                            true,
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              app['name'] ?? 'Bit Tool',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: MacOsTheme.textPrimary,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              app['details'] ?? '',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: MacOsTheme.textTertiary,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Tooltip(
                                        message: 'Remove access',
                                        child: TextButton(
                                          onPressed: () =>
                                              _terminateExternalSession(
                                                app['id'],
                                              ),
                                          style: TextButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFFFEF2F2,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              side: const BorderSide(
                                                color: Color(0xFFFEE2E2),
                                              ),
                                            ),
                                            padding: EdgeInsets.symmetric(
                                              horizontal: isNarrowApp ? 8 : 10,
                                              vertical: 6,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.delete_outline_rounded,
                                                size: 13,
                                                color: Color(0xFFDC2626),
                                              ),
                                              if (!isNarrowApp) ...[
                                                const SizedBox(width: 4),
                                                const Text(
                                                  'Remove access',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFFDC2626),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            }),
                            if (_externalApps.length > 6) ...[
                              const Divider(
                                height: 16,
                                color: MacOsTheme.border,
                              ),
                              InkWell(
                                onTap: () {
                                  setState(
                                    () => _showAllExternalApps =
                                        !_showAllExternalApps,
                                  );
                                },
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        _showAllExternalApps
                                            ? 'Show less'
                                            : 'Show more (${_externalApps.length - 6} more)',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: MacOsTheme.brandBlue,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        _showAllExternalApps
                                            ? Icons.keyboard_arrow_up_rounded
                                            : Icons.keyboard_arrow_down_rounded,
                                        size: 16,
                                        color: MacOsTheme.brandBlue,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
