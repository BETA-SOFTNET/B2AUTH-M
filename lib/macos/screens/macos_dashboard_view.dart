import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/providers/account_provider.dart';
import '../../core/models/user_account.dart';
import '../../core/utils/platform_utils.dart';
import '../../screens/auth/notifiers/auth_notifier.dart';
import '../../widgets/b2auth_logo.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/make_primary_dialogs.dart';
import '../theme/macos_theme.dart';

class MacOsDashboardView extends StatefulWidget {
  final int selectedFilterIndex; // 0: All, 1: Primary, 2: Business, 3: Personal, 4: Child

  const MacOsDashboardView({
    super.key,
    this.selectedFilterIndex = 0,
  });

  @override
  State<MacOsDashboardView> createState() => _MacOsDashboardViewState();
}

class _MacOsDashboardViewState extends State<MacOsDashboardView> {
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

  @override
  Widget build(BuildContext context) {
    final accountProvider = context.watch<AccountProvider>();
    final selectedUser = accountProvider.selectedAccount;

    if (selectedUser == null) {
      return const B2AuthReloadView(message: 'Loading account...');
    }

    final rawAccounts = accountProvider.accounts;
    final Map<String, UserAccount> uniqueAccountsMap = {};
    for (var a in rawAccounts) {
      final emailKey = a.email.trim().toLowerCase();
      final prefix = emailKey.contains('@') ? emailKey.split('@').first : emailKey;
      final key = emailKey.isNotEmpty ? emailKey : (prefix.isNotEmpty ? prefix : a.id);
      if (key.isNotEmpty) {
        if (!uniqueAccountsMap.containsKey(key) || a.isPrimary) {
          uniqueAccountsMap[key] = a;
        }
      }
    }
    final accounts = uniqueAccountsMap.values.toList();

    // Dynamic categorisation based on live API accountType
    final businessAccounts = accounts.where((a) => a.isBusiness).toList();
    final personalAccounts = accounts.where((a) => a.isPersonal).toList();
    final childAccounts = accounts.where((a) => a.isChild).toList();
    final primaryAccounts = accounts.where((a) => a.isPrimary).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxWidth = constraints.maxWidth;
        final double hPadding = maxWidth < 650 ? 16.0 : (maxWidth < 950 ? 28.0 : 48.0);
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
              // 1. Admin Section
          const Text(
            'Admin',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: MacOsTheme.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Manage your linked mail accounts and primary address.',
            style: TextStyle(
              fontSize: 14,
              color: MacOsTheme.textTertiary,
            ),
          ),
          const SizedBox(height: 20),

          // Admin Mail Account Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
              border: Border.all(color: MacOsTheme.border, width: 1.0),
              boxShadow: MacOsTheme.cardShadow,
            ),
            child: LayoutBuilder(
              builder: (context, cardConstraints) {
                final bool isNarrow = cardConstraints.maxWidth < 360;

                final avatarAndDetails = Row(
                  children: [
                    // Account Circular Profile Avatar
                    ProfileAvatar(
                      letter: selectedUser.avatarLetter.isNotEmpty
                          ? selectedUser.avatarLetter
                          : (selectedUser.name.isNotEmpty
                              ? selectedUser.name[0].toUpperCase()
                              : (selectedUser.email.isNotEmpty
                                  ? selectedUser.email[0].toUpperCase()
                                  : 'U')),
                      imageUrl: selectedUser.effectiveAvatarUrl ?? selectedUser.avatarUrl,
                      imagePath: selectedUser.profileImagePath,
                      size: 44,
                      backgroundColor: selectedUser.isBusiness ? const Color(0xFF2F02BF) : const Color(0xFF6B46C1),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selectedUser.email,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: MacOsTheme.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  selectedUser.username.isNotEmpty
                                      ? selectedUser.username
                                      : (selectedUser.name.isNotEmpty ? selectedUser.name : 'user'),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: MacOsTheme.textTertiary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: MacOsTheme.success,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'Active',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: MacOsTheme.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );

                final actionBadge = selectedUser.isPrimary
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: MacOsTheme.successLight,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: MacOsTheme.successBorder, width: 1.0),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.workspace_premium_outlined, color: MacOsTheme.success, size: 14),
                            SizedBox(width: 6),
                            Text(
                              'PRIMARY',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: MacOsTheme.success,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      )
                    : MakePrimaryButton(
                        onPressed: () => showMakePrimaryModal(context, account: selectedUser),
                      );

                if (isNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      avatarAndDetails,
                      const SizedBox(height: 12),
                      actionBadge,
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: avatarAndDetails),
                    const SizedBox(width: 12),
                    actionBadge,
                  ],
                );
              },
            ),
          ),

          const SizedBox(height: 40),

          // 2. Logged-in Identities Section
          const Text(
            'Logged-in Identities',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: MacOsTheme.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Quickly switch between your active B2Auth accounts.',
            style: TextStyle(
              fontSize: 14,
              color: MacOsTheme.textTertiary,
            ),
          ),
          const SizedBox(height: 24),

          // Render sections based on sidebar filter
          if (widget.selectedFilterIndex == 0) ...[
            // "All Accounts" tab -> Shows BUSINESS ACCOUNTS and PERSONAL ACCOUNTS groups dynamically
            if (businessAccounts.isNotEmpty) ...[
              _buildAccountSection(
                icon: Icons.domain_outlined,
                title: 'BUSINESS ACCOUNTS',
                sectionAccounts: businessAccounts,
                selectedUser: selectedUser,
                accountProvider: accountProvider,
              ),
              const SizedBox(height: 24),
            ],
            if (personalAccounts.isNotEmpty) ...[
              _buildAccountSection(
                icon: Icons.person_outline_rounded,
                title: 'PERSONAL ACCOUNTS',
                sectionAccounts: personalAccounts,
                selectedUser: selectedUser,
                accountProvider: accountProvider,
              ),
              const SizedBox(height: 24),
            ],
            if (childAccounts.isNotEmpty) ...[
              _buildAccountSection(
                icon: Icons.child_care_outlined,
                title: 'CHILD ACCOUNTS',
                sectionAccounts: childAccounts,
                selectedUser: selectedUser,
                accountProvider: accountProvider,
              ),
              const SizedBox(height: 24),
            ],
            if (businessAccounts.isEmpty &&
                personalAccounts.isEmpty &&
                childAccounts.isEmpty) ...[
              _buildAccountSection(
                icon: Icons.mail_outline_rounded,
                title: 'ALL ACCOUNTS',
                sectionAccounts: [],
                selectedUser: selectedUser,
                accountProvider: accountProvider,
                emptyMessage: 'No accounts logged in.',
              ),
            ],
          ] else if (widget.selectedFilterIndex == 1) ...[
            // "Primary Account" tab
            _buildAccountSection(
              icon: Icons.check_circle_outline_rounded,
              title: 'PRIMARY ACCOUNTS',
              sectionAccounts: primaryAccounts,
              selectedUser: selectedUser,
              accountProvider: accountProvider,
              emptyMessage: 'No primary accounts found.',
            ),
          ] else if (widget.selectedFilterIndex == 2) ...[
            // "Business Account" tab -> Only accounts that are truly Business
            _buildAccountSection(
              icon: Icons.domain_outlined,
              title: 'BUSINESS ACCOUNTS',
              sectionAccounts: businessAccounts,
              selectedUser: selectedUser,
              accountProvider: accountProvider,
              emptyMessage: 'No business accounts found.',
            ),
          ] else if (widget.selectedFilterIndex == 3) ...[
            // "Personal Account" tab -> Only accounts that are truly Personal
            _buildAccountSection(
              icon: Icons.person_outline_rounded,
              title: 'PERSONAL ACCOUNTS',
              sectionAccounts: personalAccounts,
              selectedUser: selectedUser,
              accountProvider: accountProvider,
              emptyMessage: 'No personal accounts found.',
            ),
          ] else if (widget.selectedFilterIndex == 4) ...[
            // "Child Account" tab
            _buildAccountSection(
              icon: Icons.child_care_outlined,
              title: 'CHILD ACCOUNTS',
              sectionAccounts: childAccounts,
              selectedUser: selectedUser,
              accountProvider: accountProvider,
              emptyMessage: 'No child accounts found.',
            ),
          ],
        ],
      ),
    );
  },
);
}

  Widget _buildAccountSection({
    required IconData icon,
    required String title,
    required List<UserAccount> sectionAccounts,
    required UserAccount selectedUser,
    required AccountProvider accountProvider,
    String? emptyMessage,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: MacOsTheme.textTertiary),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: MacOsTheme.textTertiary,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (sectionAccounts.isEmpty)
          CustomPaint(
            painter: const DashedBorderPainter(
              color: Color(0xFFCBD5E1),
              radius: 12.0,
              dashWidth: 5.0,
              dashSpace: 4.0,
            ),
            child: Container(
              width: double.infinity,
              height: 56,
              alignment: Alignment.center,
              child: Text(
                emptyMessage ?? 'No accounts found.',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
          )
        else
          ...sectionAccounts.map(
            (acc) => _buildIdentityCard(acc, selectedUser, accountProvider),
          ),
      ],
    );
  }

  Widget _buildIdentityCard(
    UserAccount acc,
    UserAccount selectedUser,
    AccountProvider accountProvider,
  ) {
    final bool isCurrent = acc.id == selectedUser.id;
    final bool isBusiness = acc.isBusiness;
    final Color avatarBg = isBusiness ? const Color(0xFF2F02BF) : const Color(0xFF6B46C1);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isCurrent ? const Color(0xFFF6F8FE) : Colors.white,
        borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
        border: Border.all(
          color: isCurrent ? const Color(0xFFD6E2FB) : MacOsTheme.border,
          width: 1.2,
        ),
        boxShadow: MacOsTheme.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(MacOsTheme.radiusCard),
        child: IntrinsicHeight(
          child: Row(
            children: [
              // Left vertical purple accent bar if current
              if (isCurrent)
                Container(
                  width: 4,
                  color: const Color(0xFF2F02BF),
                ),
              Expanded(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () {
                      if (!isCurrent) {
                        final auth = context.read<AuthNotifier>();
                        accountProvider.switchAccount(acc.id, authNotifier: auth);
                        _showFeedback('Switched to ${acc.displayName}');
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      child: Row(
                        children: [
                          ProfileAvatar(
                            letter: acc.avatarLetter.isNotEmpty
                                ? acc.avatarLetter
                                : (acc.name.isNotEmpty
                                    ? acc.name[0].toUpperCase()
                                    : (acc.email.isNotEmpty
                                        ? acc.email[0].toUpperCase()
                                        : 'U')),
                            imageUrl: acc.effectiveAvatarUrl ?? acc.avatarUrl,
                            imagePath: acc.profileImagePath,
                            size: 44,
                            backgroundColor: avatarBg,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        acc.displayName.isNotEmpty ? acc.displayName : acc.name,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: MacOsTheme.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isCurrent) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEEF2FF),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: const Text(
                                          'CURRENT',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF2F02BF),
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  acc.email,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: MacOsTheme.textTertiary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (!acc.isPrimary && !isCurrent) ...[
                            MakePrimaryButton(
                              fontSize: 11,
                              iconSize: 13,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              onPressed: () => showMakePrimaryModal(context, account: acc),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: isCurrent ? const Color(0xFFEEF2FF) : MacOsTheme.pillBackground,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 13,
                              color: isCurrent ? const Color(0xFF2F02BF) : MacOsTheme.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Custom painter to draw rounded rectangle dashed border matching empty state in designs
class DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double radius;
  final double dashWidth;
  final double dashSpace;

  const DashedBorderPainter({
    this.color = const Color(0xFFCBD5E1),
    this.strokeWidth = 1.0,
    this.radius = 12.0,
    this.dashWidth = 5.0,
    this.dashSpace = 4.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    final dashPath = Path();
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final length = math.min(dashWidth, metric.length - distance);
        dashPath.addPath(
          metric.extractPath(distance, distance + length),
          Offset.zero,
        );
        distance += dashWidth + dashSpace;
      }
    }

    canvas.drawPath(dashPath, paint);
  }

  @override
  bool shouldRepaint(covariant DashedBorderPainter oldDelegate) => false;
}
