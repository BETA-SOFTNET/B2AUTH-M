import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/providers/account_provider.dart';
import '../../macos/screens/macos_settings_view.dart';
import '../../macos/theme/macos_theme.dart';

class SettingsPage extends StatelessWidget {
  final Function(int)? onSwitchTab;
  const SettingsPage({super.key, this.onSwitchTab});

  @override
  Widget build(BuildContext context) {
    final activeId =
        context.select<AccountProvider, String?>((p) => p.selectedAccount?.id) ??
            'default';

    return ColoredBox(
      color: MacOsTheme.background,
      child: MacOsSettingsView(key: ValueKey('sett_$activeId')),
    );
  }
}
