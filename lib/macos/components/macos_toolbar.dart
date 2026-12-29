import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/user_account.dart';
import '../../core/providers/account_provider.dart';
import '../../screens/auth/login_screen.dart';
import '../../screens/auth/notifiers/auth_notifier.dart';
import '../../screens/legal/legal_documents_page.dart';
import '../../widgets/b2auth_logo.dart';
import '../../widgets/profile_avatar.dart';
import '../theme/macos_theme.dart';
import '../../manage_account_api_bundle/screens/manage_account_screen.dart';

class MacOsToolbar extends StatelessWidget {
  final int activeIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onSignOut;
  final VoidCallback? onAddAccount;

  const MacOsToolbar({
    super.key,
    required this.activeIndex,
    required this.onTabSelected,
    required this.onSignOut,
    this.onAddAccount,
  });

  void _showProfilePopup(BuildContext context, UserAccount? user, String userName, String avatarLetter) {
    final accountProvider = context.read<AccountProvider>();
    final allAccounts = accountProvider.accounts;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.04),
      builder: (dialogCtx) {
        return Stack(
          children: [
            Positioned(
              top: 56,
              right: 24,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: 320,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. Avatar with Profile Picture
                      ProfileAvatar(
                        letter: avatarLetter,
                        imageUrl: user?.effectiveAvatarUrl ?? user?.avatarUrl,
                        imagePath: user?.profileImagePath,
                        size: 58,
                        backgroundColor: user?.isBusiness == true
                            ? const Color(0xFF2F02BF)
                            : const Color(0xFF6B46C1),
                      ),
                      const SizedBox(height: 12),

                      // 2. Name & Email
                      Text(
                        userName,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user?.email ?? '',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // 3. Dynamic Badges Row (BUSINESS or PERSONAL & ✓ PRIMARY)
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: user?.isBusiness == true
                                  ? const Color(0xFFEDE9FE)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              user?.isBusiness == true ? 'BUSINESS' : 'PERSONAL',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: user?.isBusiness == true
                                    ? const Color(0xFF2F02BF)
                                    : const Color(0xFF475569),
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                          if (user?.isPrimary == true)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.check_rounded, size: 12, color: Color(0xFF16A34A)),
                                  SizedBox(width: 3),
                                  Text(
                                    'PRIMARY',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF16A34A),
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // 4. Manage your Account Button
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(dialogCtx);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ManageAccountScreen(
                                initialTab: 0,
                                accountEmail: user?.email,
                              ),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.0),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                        ),
                        child: const Text(
                          'Manage your Account',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),
                      // Other Logged-in Accounts with Profile Images
                      Builder(
                        builder: (context) {
                          final currentUserId = user?.id ?? '';
                          final currentUserEmail = (user?.email ?? '').trim().toLowerCase();
                          final currentUserPrefix = currentUserEmail.contains('@')
                              ? currentUserEmail.split('@').first
                              : currentUserEmail;

                          final Map<String, UserAccount> uniqueOthers = {};
                          for (final acc in allAccounts) {
                            if (acc.id == currentUserId) continue;
                            final accEmail = acc.email.trim().toLowerCase();
                            final accPrefix = accEmail.contains('@')
                                ? accEmail.split('@').first
                                : accEmail;

                            // Skip if matches active user by email or prefix
                            if (currentUserEmail.isNotEmpty && accEmail == currentUserEmail) continue;
                            if (currentUserPrefix.isNotEmpty && accPrefix == currentUserPrefix) continue;

                            final key = accEmail.isNotEmpty ? accEmail : (accPrefix.isNotEmpty ? accPrefix : acc.id);
                            if (!uniqueOthers.containsKey(key)) {
                              uniqueOthers[key] = acc;
                            }
                          }
                          final otherAccountsList = uniqueOthers.values.toList();

                          if (otherAccountsList.isEmpty) {
                            return const SizedBox.shrink();
                          }

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Divider(height: 1, color: Color(0xFFF1F5F9)),
                              const SizedBox(height: 12),
                              ...otherAccountsList.map((otherAcc) {
                                return MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () {
                                      Navigator.pop(dialogCtx);
                                      final auth = context.read<AuthNotifier>();
                                      accountProvider.switchAccount(otherAcc.id, authNotifier: auth);
                                    },
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(10),
                                        color: const Color(0xFFF8FAFC),
                                        border: Border.all(color: const Color(0xFFE2E8F0), width: 0.8),
                                      ),
                                      child: Row(
                                        children: [
                                          ProfileAvatar(
                                            letter: otherAcc.avatarLetter.isNotEmpty
                                                ? otherAcc.avatarLetter
                                                : (otherAcc.name.isNotEmpty
                                                    ? otherAcc.name[0].toUpperCase()
                                                    : (otherAcc.email.isNotEmpty
                                                        ? otherAcc.email[0].toUpperCase()
                                                        : 'U')),
                                            imageUrl: otherAcc.effectiveAvatarUrl ?? otherAcc.avatarUrl,
                                            imagePath: otherAcc.profileImagePath,
                                            size: 32,
                                            backgroundColor: otherAcc.isBusiness
                                                ? const Color(0xFF2F02BF)
                                                : const Color(0xFF6B46C1),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  otherAcc.displayName.isNotEmpty ? otherAcc.displayName : otherAcc.name,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF1E293B),
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                Text(
                                                  otherAcc.email,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: Color(0xFF64748B),
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 3),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                                  decoration: BoxDecoration(
                                                    color: otherAcc.isBusiness
                                                        ? const Color(0xFFEDE9FE)
                                                        : const Color(0xFFF1F5F9),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    otherAcc.isBusiness ? 'BUSINESS' : 'PERSONAL',
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      fontWeight: FontWeight.w700,
                                                      color: otherAcc.isBusiness
                                                          ? const Color(0xFF2F02BF)
                                                          : const Color(0xFF475569),
                                                      letterSpacing: 0.3,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.swap_horiz_rounded, size: 16, color: Color(0xFF64748B)),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                              const SizedBox(height: 4),
                            ],
                          );
                        },
                      ),
                      const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      const SizedBox(height: 14),

                      // 5. Add another account
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            Navigator.pop(dialogCtx);
                            if (onAddAccount != null) {
                              onAddAccount!();
                            }
                          },
                          child: Row(
                            children: const [
                              Icon(Icons.add, size: 18, color: Color(0xFF1E293B)),
                              SizedBox(width: 12),
                              Text(
                                'Add another account',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 6. Sign out of this account
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () async {
                            final accountProvider = context.read<AccountProvider>();
                            final authNotifier = context.read<AuthNotifier>();
                            final navigator = Navigator.of(context);
                            Navigator.pop(dialogCtx);
                            final hasRemaining =
                                await accountProvider.signOutCurrentAccount(
                                  authNotifier: authNotifier,
                                );
                            if (!hasRemaining) {
                              navigator.pushAndRemoveUntil(
                                MaterialPageRoute(
                                  builder: (_) => const LoginScreen(),
                                ),
                                (route) => false,
                              );
                            }
                          },
                          child: Row(
                            children: const [
                              Icon(
                                Icons.person_remove_outlined,
                                size: 17,
                                color: Color(0xFF1E293B),
                              ),
                              SizedBox(width: 12),
                              Text(
                                'Sign out of this account',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 7. Sign out of all accounts
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            Navigator.pop(dialogCtx);
                            onSignOut();
                          },
                          child: Row(
                            children: const [
                              Icon(Icons.logout_rounded, size: 17, color: Color(0xFF1E293B)),
                              SizedBox(width: 12),
                              Text(
                                'Sign out of all accounts',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 18),

                      // 7. Footer
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: () {
                                Navigator.pop(dialogCtx);
                                LegalDocumentsPage.openPrivacyPolicy(context);
                              },
                              child: Text(
                                'Privacy Policy',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '•',
                              style: TextStyle(
                                fontSize: 11,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: () {
                                Navigator.pop(dialogCtx);
                                LegalDocumentsPage.openTermsAndConditions(
                                  context,
                                );
                              },
                              child: Text(
                                'Terms of Service',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final accountProvider = context.watch<AccountProvider>();
    final user = accountProvider.selectedAccount;
    final userName = user?.displayName.isNotEmpty == true
        ? user!.displayName
        : (user?.name.isNotEmpty == true
            ? user!.name
            : (user?.email.isNotEmpty == true
                ? user!.email.split('@').first
                : 'User'));
    final avatarLetter = user?.avatarLetter.isNotEmpty == true
        ? user!.avatarLetter
        : (userName.isNotEmpty ? userName[0].toUpperCase() : 'U');

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final bool isCompact = width < 960;
        final bool isNarrow = width < 820;
        final bool isVeryNarrow = width < 580;
        final double tabHPadding = width < 480
            ? 6
            : (width < 640
                ? 9
                : (width < 760
                    ? 11
                    : (width < 960 ? 14 : 20)));

        return Container(
          height: 64,
          padding: EdgeInsets.symmetric(horizontal: isNarrow ? 12 : (isCompact ? 16 : 24)),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: MacOsTheme.border, width: 1.0),
            ),
          ),
          child: Row(
            children: [
              // 1. Logo & Brand Name
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: const B2AuthLogoImage(
                        padding: EdgeInsets.zero,
                        fit: BoxFit.cover,
                        fallbackColor: MacOsTheme.textPrimary,
                        fallbackIconSize: 24,
                      ),
                    ),
                  ),
                  if (!isVeryNarrow) ...[
                    const SizedBox(width: 8),
                    const Text(
                      'B2Auth',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: MacOsTheme.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ],
              ),

              // 2. Center Pill-shaped Segmented Tab Bar (Centered like before, responsive)
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: MacOsTheme.pillBackground,
                        borderRadius: BorderRadius.circular(MacOsTheme.radiusPill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildTabPill(index: 0, label: 'Dashboard', horizontalPadding: tabHPadding),
                          const SizedBox(width: 4),
                          _buildTabPill(index: 1, label: 'Security', horizontalPadding: tabHPadding),
                          const SizedBox(width: 4),
                          _buildTabPill(index: 2, label: 'Settings', horizontalPadding: tabHPadding),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // 3. User Avatar and Profile Pill Trigger matching Screenshot 1
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => _showProfilePopup(context, user, userName, avatarLetter),
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: width < 480
                          ? 38
                          : (width < 640
                              ? 76
                              : (width < 760 ? 110 : (width < 960 ? 140 : 180))),
                    ),
                    padding: EdgeInsets.fromLTRB(4, 4, width < 450 ? 4 : 10, 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFCBD5E1), width: 1.0),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Top right profile avatar with real profile picture
                        ProfileAvatar(
                          letter: avatarLetter,
                          imageUrl: user?.effectiveAvatarUrl ?? user?.avatarUrl,
                          imagePath: user?.profileImagePath,
                          size: 28,
                          backgroundColor: const Color(0xFF6B46C1),
                        ),
                        if (width >= 640) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              userName,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E293B),
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                        ],
                        if (width >= 450) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: Color(0xFF64748B),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTabPill({
    required int index,
    required String label,
    double horizontalPadding = 20,
  }) {
    final bool isSelected = activeIndex == index;

    return GestureDetector(
      onTap: () => onTabSelected(index),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(MacOsTheme.radiusPill),
            border: Border.all(
              color: isSelected ? MacOsTheme.primaryBlue : Colors.transparent,
              width: 1.2,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? MacOsTheme.primaryBlue : MacOsTheme.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
