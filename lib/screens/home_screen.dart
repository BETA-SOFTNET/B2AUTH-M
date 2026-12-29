import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../widgets/b2auth_logo.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_overlay.dart';
import '../core/theme/app_colors.dart';
import '../core/providers/settings_provider.dart';
import '../core/providers/account_provider.dart';
import '../core/services/local_storage_service.dart';
import 'auth/login_screen.dart';
import 'dashboard/dashboard_page.dart';
import 'profile/profile_page.dart';
import 'security/security_page.dart';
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
  int _selectedFilterIndex = 0;
  final GlobalKey _avatarKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();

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
    final pages = [
      DashboardPage(
        selectedFilterIndex: _selectedFilterIndex,
        onSwitchTab: (index) => setState(() => _selectedIndex = index),
      ),
      SecurityPage(
        onSwitchTab: (index) => setState(() => _selectedIndex = index),
      ),
      ProfilePage(
        onSwitchTab: (index) => setState(() => _selectedIndex = index),
      ),
    ];

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: MacOsTheme.background,
      extendBody: true,
      drawer: _selectedIndex == 0
          ? _buildMobileLeftSidebarDrawer(settings.accentColor)
          : null,
      body: SafeArea(
        top: _selectedIndex != 2,
        bottom: false,
        child: Column(
          children: [
            if (_selectedIndex != 2) _buildTopBar(settings.accentColor),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: IndexedStack(
                  key: ValueKey<int>(_selectedIndex),
                  index: _selectedIndex,
                  children: pages,
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavigationBar(settings.accentColor),
    );
  }

  Widget _buildMobileLeftSidebarDrawer(Color accentColor) {
    const items = <({int index, IconData icon, String label})>[
      (index: 0, icon: Icons.mail_outline_rounded, label: 'All Accounts'),
      (index: 1, icon: Icons.check_circle_outline_rounded, label: 'Primary\nAccount'),
      (index: 2, icon: Icons.domain_outlined, label: 'Business\nAccount'),
      (index: 3, icon: Icons.person_outline_rounded, label: 'Personal\nAccount'),
      (index: 4, icon: Icons.person_outline_rounded, label: 'Child\nAccount'),
    ];

    return Drawer(
      width: 248,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top B2Auth header matching the screenshot
            Container(
              padding: const EdgeInsets.fromLTRB(24, 18, 20, 18),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: MacOsTheme.border, width: 1.0),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: B2AuthLogoImage(
                        padding: EdgeInsets.zero,
                        fit: BoxFit.cover,
                        fallbackColor: accentColor,
                        fallbackIconSize: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'B2Auth',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: MacOsTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(left: 12, bottom: 14),
                      child: Text(
                        'YOUR ACCOUNTS',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                    ...items.map((item) {
                      final isSelected = _selectedFilterIndex == item.index;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: InkWell(
                          onTap: () {
                            setState(() => _selectedFilterIndex = item.index);
                            Navigator.of(context).pop();
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFFF3F0FF)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? Colors.transparent
                                        : const Color(0xFFF1F5F9),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    item.icon,
                                    size: 18,
                                    color: isSelected
                                        ? const Color(0xFF350DB8)
                                        : const Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    item.label,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      height: 1.2,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? const Color(0xFF350DB8)
                                          : const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                        );
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.add,
                              size: 20,
                              color: Color(0xFF475569),
                            ),
                            SizedBox(width: 18),
                            Expanded(
                              child: Text(
                                'Add account',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF475569),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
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
          if (_selectedIndex == 0) ...[
            IconButton(
              icon: const Icon(
                Icons.menu_rounded,
                color: AppColors.textPrimary,
                size: 24,
              ),
              tooltip: 'Accounts Menu',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
            const SizedBox(width: 6),
          ],
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFFEFEFFF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: B2AuthLogoImage(
                padding: EdgeInsets.zero,
                fit: BoxFit.cover,
                fallbackColor: accentColor,
                fallbackIconSize: 20,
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
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 236,
              height: 58,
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
                      Icons.person_outline_rounded,
                      Icons.person_rounded,
                      'Profile',
                    ),
                  ),
                ],
              ),
            ),
          ],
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
    const Color activeHighlight = Color(0xFF350DB8);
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
            height: 46,
            decoration: BoxDecoration(
              color: isSelected ? activeHighlight : Colors.transparent,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Center(
              child: Icon(
                isSelected ? solidIcon : outlineIcon,
                color: isSelected ? Colors.white : inactiveGrey,
                size: 22,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
