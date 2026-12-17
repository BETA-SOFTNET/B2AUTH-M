import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/providers/account_provider.dart';
import '../../macos/screens/macos_security_view.dart';
import '../../macos/theme/macos_theme.dart';

class SecurityPage extends StatelessWidget {
  final Function(int)? onSwitchTab;
  const SecurityPage({super.key, this.onSwitchTab});

  @override
  Widget build(BuildContext context) {
    final activeId =
        context.select<AccountProvider, String?>((p) => p.selectedAccount?.id) ??
            'default';

    return ColoredBox(
      color: MacOsTheme.background,
      child: MacOsSecurityView(key: ValueKey('sec_$activeId')),
    );
  }
}
