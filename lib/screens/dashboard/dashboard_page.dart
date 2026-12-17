import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/providers/account_provider.dart';
import '../../macos/screens/macos_dashboard_view.dart';
import '../../macos/theme/macos_theme.dart';
import '../auth/login_screen.dart';

class DashboardPage extends StatefulWidget {
  final Function(int)? onSwitchTab;
  const DashboardPage({super.key, this.onSwitchTab});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedFilterIndex = 0;

  static const List<({String label, IconData icon})> _filters = [
    (label: 'All Accounts', icon: Icons.mail_outline_rounded),
    (label: 'Primary', icon: Icons.check_circle_outline_rounded),
    (label: 'Business', icon: Icons.domain_outlined),
    (label: 'Personal', icon: Icons.person_outline_rounded),
    (label: 'Child', icon: Icons.person_outline_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final activeId =
        context.select<AccountProvider, String?>((p) => p.selectedAccount?.id) ??
            'default';

    return ColoredBox(
      color: MacOsTheme.background,
      child: Column(
        children: [
          _buildAccountFilterStrip(context),
          Expanded(
            child: MacOsDashboardView(
              key: ValueKey('dash_$activeId'),
              selectedFilterIndex: _selectedFilterIndex,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountFilterStrip(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: MacOsTheme.border, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            ..._filters.asMap().entries.map((entry) {
              final idx = entry.key;
              final item = entry.value;
              final isSelected = _selectedFilterIndex == idx;

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () => setState(() => _selectedFilterIndex = idx),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFFF0F5FE)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF2563EB)
                            : MacOsTheme.border,
                        width: isSelected ? 1.4 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.icon,
                          size: 15,
                          color: isSelected
                              ? MacOsTheme.primaryBlue
                              : MacOsTheme.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: isSelected
                                ? MacOsTheme.primaryBlue
                                : MacOsTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: MacOsTheme.border),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, size: 15, color: MacOsTheme.brandBlue),
                    SizedBox(width: 4),
                    Text(
                      'Add account',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: MacOsTheme.brandBlue,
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
}
