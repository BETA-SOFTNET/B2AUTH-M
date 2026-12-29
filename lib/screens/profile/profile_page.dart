import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/models/user_account.dart';
import '../../core/providers/account_provider.dart';
import '../../core/services/local_storage_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/platform_utils.dart';
import '../../macos/theme/macos_theme.dart';
import '../../manage_account_api_bundle/screens/manage_account_screen.dart';
import '../../services/location_provider.dart';
import '../../widgets/profile_avatar.dart';
import '../auth/login_screen.dart';
import '../auth/notifiers/auth_notifier.dart';
import '../settings/settings_page.dart';

class ProfilePage extends StatefulWidget {
  final Function(int)? onSwitchTab;
  const ProfilePage({super.key, this.onSwitchTab});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const Color _headerGrey = Color(0xFF4B5563);
  static const Color _iconGrey = Color(0xFF4B5563);
  static const Color _pageBg = Color(0xFFF3F4F6);

  bool _accountsExpanded = false;

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: _headerGrey,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _pickProfileImage(UserAccount user) async {
    try {
      String? pickedPath;
      if (PlatformUtils.isMobile) {
        final picker = ImagePicker();
        final XFile? image = await picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
        );
        if (image != null) {
          pickedPath = image.path;
        }
      } else {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.image,
        );
        if (result != null &&
            result.files.isNotEmpty &&
            result.files.single.path != null) {
          pickedPath = result.files.single.path;
        }
      }

      if (pickedPath == null || pickedPath.isEmpty) return;

      String savePath = pickedPath;
      try {
        final File tempFile = File(pickedPath);
        if (tempFile.existsSync()) {
          final String parentPath = tempFile.parent.path;
          final Directory targetDir = Directory('$parentPath/b2auth_avatars');
          if (!targetDir.existsSync()) {
            targetDir.createSync(recursive: true);
          }
          final String newPath =
              '${targetDir.path}/avatar_${user.id.replaceAll('-', '_')}.jpg';
          final File copiedFile = tempFile.copySync(newPath);
          savePath = copiedFile.path;
        }
      } catch (copyErr) {
        debugPrint('Avatar copy note: $copyErr');
      }

      user.profileImagePath = savePath;
      user.avatarUrl = savePath;
      LocalStorageService.setString('profile_image_${user.id}', savePath);
      LocalStorageService.setString(
        'profile_image_${user.email.trim().toLowerCase()}',
        savePath,
      );
      if (mounted) {
        context.read<AccountProvider>().updateAccount(user);
        _showFeedback('Profile picture updated!');
      }
    } catch (e) {
      debugPrint('Error picking profile image: $e');
    }
  }

  void _openSettingsPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: MacOsTheme.background,
          appBar: AppBar(
            title: const Text(
              'Settings',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: MacOsTheme.textPrimary,
              ),
            ),
            backgroundColor: Colors.white,
            foregroundColor: MacOsTheme.textPrimary,
            elevation: 0,
            surfaceTintColor: Colors.white,
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: MacOsTheme.border),
            ),
          ),
          body: const SettingsPage(),
        ),
      ),
    );
  }

  void _openManageAccount(UserAccount user) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ManageAccountScreen(accountEmail: user.email),
      ),
    );
  }

  void _openAddAccount() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Future<void> _performSignOutCurrent() async {
    final accountProvider = context.read<AccountProvider>();
    final authNotifier = context.read<AuthNotifier>();
    final navigator = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);

    final hasRemaining = await accountProvider.signOutCurrentAccount(
      authNotifier: authNotifier,
    );
    if (!hasRemaining) {
      await container.read(authControllerProvider.notifier).signOut();
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  Future<void> _performSignOutAll() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final accountProvider = context.read<AccountProvider>();
    final authNotifier = context.read<AuthNotifier>();
    final navigator = Navigator.of(context);
    await container.read(authControllerProvider.notifier).signOut(
      onClearLocalCaches: () async {
        accountProvider.clearAccounts();
        await authNotifier.logout();
      },
    );
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  List<UserAccount> _uniqueAccounts(
    List<UserAccount> rawList,
    UserAccount selected,
  ) {
    final Map<String, UserAccount> uniqueMap = {};
    for (final acc in rawList) {
      final key = acc.email.trim().toLowerCase();
      if (key.isNotEmpty &&
          (!uniqueMap.containsKey(key) || acc.id == selected.id)) {
        uniqueMap[key] = acc;
      }
    }
    return uniqueMap.values.toList();
  }

  String _resolveLocationLabel() {
    try {
      final loc = context.watch<LocationProvider>().location;
      if (loc != null) {
        final city = loc.city.trim();
        if (city.isNotEmpty) return city;
        final street = loc.streetAddress?.trim() ?? '';
        if (street.isNotEmpty) return street;
      }
    } catch (_) {
      // LocationProvider may be omitted in isolated widget tests.
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final accountProvider = context.watch<AccountProvider>();
    final user = accountProvider.selectedAccount;
    if (user == null) {
      return const ColoredBox(
        color: _pageBg,
        child: Center(child: Text('No active account')),
      );
    }

    final uniqueAccounts = _uniqueAccounts(accountProvider.accounts, user);
    final locationLabel = _resolveLocationLabel();

    return ColoredBox(
      color: _pageBg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 108),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: _headerGrey,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          onPressed: _openSettingsPage,
                          tooltip: 'Settings',
                          icon: const Icon(
                            Icons.settings_outlined,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Stack(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.45),
                                width: 2.5,
                              ),
                            ),
                            child: ProfileAvatar(
                              letter: user.avatarLetter,
                              size: 86,
                              imagePath: user.profileImagePath,
                              imageUrl: user.avatarUrl,
                            ),
                          ),
                          Positioned(
                            bottom: 2,
                            right: 2,
                            child: GestureDetector(
                              onTap: () => _pickProfileImage(user),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.18,
                                      ),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  color: _iconGrey,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      InkWell(
                        onTap: () => setState(
                          () => _accountsExpanded = !_accountsExpanded,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  user.name,
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                _accountsExpanded
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user.email,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withValues(alpha: 0.85),
                          fontWeight: FontWeight.w400,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (!_accountsExpanded && locationLabel.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                color: Colors.white,
                                size: 15,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                locationLabel,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_accountsExpanded && uniqueAccounts.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Divider(
                          color: Colors.white.withValues(alpha: 0.18),
                          height: 1,
                        ),
                        const SizedBox(height: 14),
                        ...uniqueAccounts.map((acc) {
                          final isSelected = acc.id == user.id;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              onTap: () {
                                if (!isSelected) {
                                  accountProvider.switchAccount(acc.id);
                                }
                                setState(() => _accountsExpanded = false);
                              },
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(
                                    alpha: isSelected ? 0.18 : 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white.withValues(
                                      alpha: isSelected ? 0.45 : 0.20,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    ProfileAvatar(
                                      letter: acc.avatarLetter,
                                      size: 40,
                                      imagePath: acc.profileImagePath,
                                      imageUrl: acc.avatarUrl,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            acc.name.isNotEmpty
                                                ? acc.name
                                                : acc.username,
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            acc.email,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: Colors.white.withValues(
                                                alpha: 0.80,
                                              ),
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  _buildActionTile(
                    icon: Icons.manage_accounts_outlined,
                    iconColor: _iconGrey,
                    iconBgColor: const Color(0xFFE5E7EB),
                    title: 'Manage Account',
                    titleColor: AppColors.textPrimary,
                    chevronColor: const Color(0xFF6B7280),
                    onTap: () => _openManageAccount(user),
                  ),
                  const SizedBox(height: 14),
                  _buildActionTile(
                    icon: Icons.person_add_alt_1_outlined,
                    iconColor: _iconGrey,
                    iconBgColor: const Color(0xFFE5E7EB),
                    title: 'Add another account',
                    titleColor: AppColors.textPrimary,
                    chevronColor: const Color(0xFF6B7280),
                    onTap: _openAddAccount,
                  ),
                  const SizedBox(height: 14),
                  _buildActionTile(
                    icon: Icons.logout_rounded,
                    iconColor: const Color(0xFFD97706),
                    iconBgColor: const Color(0xFFFEF3C7),
                    title: 'Sign out of this account',
                    titleColor: const Color(0xFFD97706),
                    chevronColor: const Color(0xFFD97706),
                    onTap: _performSignOutCurrent,
                  ),
                  const SizedBox(height: 14),
                  _buildActionTile(
                    icon: Icons.power_settings_new_rounded,
                    iconColor: const Color(0xFFDC2626),
                    iconBgColor: const Color(0xFFFEE2E2),
                    title: 'Sign out of all accounts',
                    titleColor: const Color(0xFFDC2626),
                    chevronColor: const Color(0xFFDC2626),
                    onTap: _performSignOutAll,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required Color titleColor,
    required Color chevronColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: chevronColor,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
