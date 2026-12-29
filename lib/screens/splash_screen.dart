import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/auth/auth_controller.dart';
import '../core/auth/auth_state.dart';
import '../core/network/connectivity_checker.dart';
import '../core/theme/app_colors.dart';
import '../widgets/b2auth_logo.dart';
import 'auth/login_screen.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<double> _progressAnimation;

  String _loadingStatus = 'Initializing Zero-Trust Engine...';
  bool _isOfflineBlocked = false;
  bool _isRetryingConnection = false;
  AuthSessionState? _lastAuthState;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.45, curve: Curves.easeIn),
    );

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOutBack),
      ),
    );

    _progressAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.2, 0.95, curve: Curves.easeInOut),
      ),
    );

    _controller.addListener(() {
      final val = _progressAnimation.value;
      if (val > 0.7 && _loadingStatus != 'Preparing Authentication...') {
        setState(() => _loadingStatus = 'Preparing Authentication...');
      } else if (val > 0.35 &&
          val <= 0.7 &&
          _loadingStatus != 'Verifying Security Tokens...') {
        setState(() => _loadingStatus = 'Verifying Security Tokens...');
      }
    });

    _controller.forward().then((_) async {
      final connectivityFuture = ConnectivityChecker.hasInternet();
      Future<AuthSessionState?> bootstrapFuture;
      try {
        final container = ProviderScope.containerOf(context, listen: false);
        bootstrapFuture = container
            .read(authControllerProvider.notifier)
            .bootstrap()
            .then<AuthSessionState?>((s) {
              _lastAuthState = s;
              return s;
            });
      } catch (_) {
        bootstrapFuture = Future.value(null);
      }

      final isOnline = await connectivityFuture;
      if (!mounted) return;

      final authState = await bootstrapFuture;
      if (!mounted) return;
      _lastAuthState = authState;

      // Stay signed in when offline if a persisted/degraded session exists.
      if (authState != null && authState.isSignedIn) {
        _navigateFromBootstrap(authState);
        return;
      }

      if (!isOnline) {
        setState(() {
          _isOfflineBlocked = true;
          _loadingStatus = 'Connect to internet';
        });
        return;
      }

      _navigateFromBootstrap(authState);
    });
  }

  void _navigateFromBootstrap(AuthSessionState? authState) {
    if (!mounted) return;
    final Widget targetScreen = (authState != null && authState.isSignedIn)
        ? const HomeScreen()
        : const LoginScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, animation, _) => targetScreen,
        transitionsBuilder: (_, animation, _, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );

    if (authState?.status == AuthStatus.sessionExpired &&
        authState?.errorMessage != null) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(authState!.errorMessage!)));
    }
  }

  Future<void> _retryConnection() async {
    if (_isRetryingConnection) return;
    setState(() {
      _isRetryingConnection = true;
      _loadingStatus = 'Checking internet connection...';
    });

    final isOnline = await ConnectivityChecker.hasInternet();
    if (!mounted) return;

    if (!isOnline) {
      setState(() {
        _isRetryingConnection = false;
        _isOfflineBlocked = true;
        _loadingStatus = 'Connect to internet';
      });
      return;
    }

    AuthSessionState? authState = _lastAuthState;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      authState = await container
          .read(authControllerProvider.notifier)
          .bootstrap();
    } catch (_) {}
    if (!mounted) return;
    _navigateFromBootstrap(authState);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECE6FD),
      body: Container(
        decoration: const BoxDecoration(color: Color(0xFFECE6FD)),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      return FadeTransition(
                        opacity: _fadeAnimation,
                        child: ScaleTransition(
                          scale: _scaleAnimation,
                          child: Container(
                            width: 132,
                            height: 132,
                            decoration: BoxDecoration(
                              color: const Color(0xFFECE6FD),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: AppColors.primary.withValues(
                                  alpha: 0.14,
                                ),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.15,
                                  ),
                                  blurRadius: 25,
                                  spreadRadius: 1,
                                  offset: const Offset(0, 10),
                                ),
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(28),
                              child: B2AuthLogoImage(
                                padding: EdgeInsets.zero,
                                fit: BoxFit.cover,
                                fallbackBuilder: (_) => const Center(
                                  child: Icon(
                                    Icons.shield_outlined,
                                    size: 92,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 36),
                  FadeTransition(
                    opacity: _fadeAnimation,
                    child: const Text(
                      'B2Auth',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FadeTransition(
                    opacity: _fadeAnimation,
                    child: const Text(
                      'Next-Gen Zero-Trust Identity Gateway',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 56),
                  if (_isOfflineBlocked)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.redAccent.withValues(alpha: 0.3),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.wifi_off_rounded,
                              size: 36,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Connect to internet',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'No internet connection detected. Please check your Wi-Fi or mobile data and try again.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: _isRetryingConnection
                                      ? null
                                      : _retryConnection,
                                  icon: _isRetryingConnection
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.refresh_rounded,
                                          size: 18,
                                        ),
                                  label: const Text('Retry'),
                                ),
                                if (_lastAuthState?.isSignedIn == true) ...[
                                  const SizedBox(width: 12),
                                  TextButton(
                                    onPressed: () =>
                                        _navigateFromBootstrap(_lastAuthState),
                                    child: const Text('Continue Offline'),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 56),
                      child: AnimatedBuilder(
                        animation: _progressAnimation,
                        builder: (context, child) {
                          return Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: _progressAnimation.value,
                                  minHeight: 6,
                                  backgroundColor: AppColors.primary.withValues(
                                    alpha: 0.1,
                                  ),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        AppColors.primary,
                                      ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _loadingStatus,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
