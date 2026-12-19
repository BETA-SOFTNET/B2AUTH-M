import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_controller.dart';
import 'auth_state.dart';

/// Pure route guard helper (works directly with GoRouter `redirect` or imperative routing).
String? resolveAuthRedirect({
  required AuthStatus status,
  required String location,
  String splashRoute = '/splash',
  String loginRoute = '/login',
  String homeRoute = '/home',
}) {
  final isSplash = location == splashRoute;
  final isLogin = location == loginRoute;

  switch (status) {
    case AuthStatus.unknown:
      return isSplash ? null : splashRoute;
    case AuthStatus.authenticated:
    case AuthStatus.authenticatedOffline:
      return (isSplash || isLogin) ? homeRoute : null;
    case AuthStatus.unauthenticated:
    case AuthStatus.sessionExpired:
      return isLogin ? null : loginRoute;
  }
}

/// Wraps the authenticated shell to react to background [AuthStatus.sessionExpired]
/// events by clearing the navigation stack and returning to the login route.
class AuthSessionListener extends ConsumerWidget {
  final Widget child;
  final WidgetBuilder loginBuilder;

  const AuthSessionListener({
    super.key,
    required this.child,
    required this.loginBuilder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AuthSessionState>(authControllerProvider, (previous, next) {
      if (next.status == AuthStatus.sessionExpired &&
          previous?.status != AuthStatus.sessionExpired) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger != null && next.errorMessage != null) {
          messenger.showSnackBar(
            SnackBar(content: Text(next.errorMessage!)),
          );
        }
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: loginBuilder),
          (_) => false,
        );
      }
    });
    return child;
  }
}
