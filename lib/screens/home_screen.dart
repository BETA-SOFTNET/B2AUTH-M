import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../widgets/b2auth_logo.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_overlay.dart';
import '../core/theme/app_colors.dart';
import '../core/providers/settings_provider.dart';
import '../core/providers/account_provider.dart';
import '../core/services/local_storage_service.dart';
import 'dashboard/dashboard_page.dart';
import 'security/security_page.dart';
import 'settings/settings_page.dart';
import '../core/utils/platform_utils.dart';
import '../macos/screens/macos_home_shell.dart';
import '../macos/theme/macos_theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0; // Match macOS default tab (Dashboard)
  final GlobalKey _avatarKey = GlobalKey();

  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      DashboardPage(
        onSwitchTab: (index) => setState(() => _selectedIndex = index),
      ),
      SecurityPage(
        onSwitchTab: (index) => setState(() => _selectedIndex = index),
      ),
      SettingsPage(
        onSwitchTab: (index) => setState(() => _selectedIndex = index),
      ),
    ];

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final accProvider = context.read<AccountProvider>();
      final selected = accProvider.selectedAccount;
      final selectedEmail = selected?.email.trim().toLowerCase() ?? '';
      final token =
          selected?.token ??
          (selectedEmail.isNotEmpty
              ? LocalStorageService.getString('token_$selectedEmail')
              : null) ??
          (selected != null
              ? LocalStorageService.getAccountToken(selected.id)
              : null) ??
          LocalStorageService.getString('access_token') ??
          '';
      if (token.isNotEmpty) {
        accProvider.fetchProfileFromApi(token, targetAccountId: selected?.id);
      }
    });
  }

  void _showProfileOverlay() {
    final RenderBox renderBox =
        _avatarKey.currentContext!.findRenderObject() as RenderBox;
    final offset = renderBox.localToGlobal(Offset.zero);

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.05),
      builder: (context) => Stack(
        children: [
          Positioned(
            top: offset.dy + renderBox.size.height + 12,
            right: 20,
            child: const ProfileOverlay(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isDesktopOrWeb) {
      return const MacOsHomeShell();
    }

    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      backgroundColor: MacOsTheme.background,
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopBar(settings.accentColor),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: IndexedStack(
                  key: ValueKey<int>(_selectedIndex),
                  index: _selectedIndex,
                  children: _pages,
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavigationBar(settings.accentColor),
    );
  }

  Widget _buildTopBar(Color accentColor) {
    final accountProvider = context.watch<AccountProvider>();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(
            color: AppColors.border.withValues(alpha: 0.75),
            width: 1,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: B2AuthLogoImage(
                padding: const EdgeInsets.all(3),
                fallbackColor: accentColor,
                fallbackIconSize: 24,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'B2Auth',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          GestureDetector(
            key: _avatarKey,
            onTap: _showProfileOverlay,
            child: Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border, width: 1),
              ),
              child: ProfileAvatar(
                letter:
                    accountProvider.selectedAccount?.avatarLetter ?? 'R',
                imageUrl: accountProvider.selectedAccount?.avatarUrl,
                imagePath:
                    accountProvider.selectedAccount?.profileImagePath,
                size: 34,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigationBar(Color accentColor) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.10),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildNavItem(
                  0,
                  Icons.dashboard_outlined,
                  Icons.dashboard_rounded,
                  'Dashboard',
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  1,
                  Icons.vpn_key_outlined,
                  Icons.vpn_key_rounded,
                  'Security',
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  2,
                  Icons.settings_outlined,
                  Icons.settings_rounded,
                  'Settings',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    int index,
    IconData outlineIcon,
    IconData solidIcon,
    String label,
  ) {
    final bool isSelected = _selectedIndex == index;
    const Color activeBlue = Color(0xFF1A73E8);
    const Color inactiveGrey = Color(0xFF64748B);

    return Tooltip(
      message: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => _selectedIndex = index),
          borderRadius: BorderRadius.circular(30),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: isSelected ? activeBlue : Colors.transparent,
              borderRadius: BorderRadius.circular(30),
            ),
            alignment: Alignment.center,
            child: Icon(
              isSelected ? solidIcon : outlineIcon,
              color: isSelected ? Colors.white : inactiveGrey,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}
