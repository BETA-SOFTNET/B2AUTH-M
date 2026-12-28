import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/providers/account_provider.dart';
import '../../macos/screens/macos_dashboard_view.dart';
import '../../macos/theme/macos_theme.dart';

class DashboardPage extends StatelessWidget {
  final Function(int)? onSwitchTab;
  final int selectedFilterIndex;

  const DashboardPage({
    super.key,
    this.onSwitchTab,
    this.selectedFilterIndex = 0,
  });

  @override
  Widget build(BuildContext context) {
    final activeId =
        context.select<AccountProvider, String?>((p) => p.selectedAccount?.id) ??
            'default';

    return ColoredBox(
      color: MacOsTheme.background,
      child: MacOsDashboardView(
        key: ValueKey('dash_${activeId}_$selectedFilterIndex'),
        selectedFilterIndex: selectedFilterIndex,
      ),
    );
  }
}
