import 'package:flutter/material.dart';
import '../../screens/auth/login_screen.dart';

class MacOsLoginView extends StatelessWidget {
  final String? initialEmail;
  const MacOsLoginView({super.key, this.initialEmail});

  @override
  Widget build(BuildContext context) {
    return LoginScreen(initialEmail: initialEmail);
  }
}
