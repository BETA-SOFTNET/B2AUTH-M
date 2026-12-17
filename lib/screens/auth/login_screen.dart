import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../manage_account_api_bundle/core/network/token_service.dart';
import '../../manage_account_api_bundle/data/repositories/user_repository.dart';
import '../home_screen.dart';
import 'auth_session_helper.dart';
import 'business_onboarding_screen.dart';
import 'forgot_password_screen.dart';
import 'notifiers/login_notifier.dart';
import 'register_account_type_screen.dart';
import 'widgets/bnx_auth_widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  final String? initialEmail;
  const LoginScreen({super.key, this.initialEmail});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with TickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _loginNotifier = LoginNotifier();
  bool _staySignedIn = false;
  bool _obscurePassword = true;

  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _logoSlideAnimation;
  late Animation<Offset> _cardSlideAnimation;

  @override
  void initState() {
    super.initState();
    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      _emailController.text = widget.initialEmail!;
    }
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeIn,
    );

    _logoSlideAnimation =
        Tween<Offset>(begin: const Offset(0, -0.5), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutBack),
        );

    _cardSlideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutQuart),
        );

    _fadeController.forward();
    _slideController.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _loginNotifier.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    super.dispose();
  }

  void _handleSignIn() async {
    final success = await _loginNotifier.signIn(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (success && mounted) {
      final user = _loginNotifier.authenticatedUser;
      final newEmail =
          (user != null && user.email.trim().isNotEmpty
                  ? user.email
                  : _emailController.text)
              .trim()
              .toLowerCase();

      // Determine if onboarding is required (BUSINESS accounts only, once).
      final rawAccountType = user?.accountType?.toUpperCase();
      bool isBusiness = false;

      if (rawAccountType != null && rawAccountType.isNotEmpty) {
        isBusiness = (rawAccountType == 'BUSINESS');
      } else {
        final localSettings = await TokenService.getUserSettings(newEmail);
        final cachedType =
            localSettings?['accountType']?.toString().toUpperCase() ??
            localSettings?['mode']?.toString().toUpperCase();
        if (cachedType != null && cachedType.isNotEmpty) {
          isBusiness = (cachedType == 'BUSINESS');
        } else {
          try {
            final profile = await UserRepository.getProfile(
              email: newEmail,
            ).timeout(const Duration(milliseconds: 1200));
            isBusiness = (profile?.accountType?.toUpperCase() == 'BUSINESS');
          } catch (_) {}
        }
      }

      if (!mounted) return;
      await syncAuthenticatedAccountToApp(
        context,
        ref,
        email: newEmail,
        user: user,
        accountTypeOverride: isBusiness ? 'BUSINESS' : null,
      );

      if (isBusiness && mounted) {
        bool alreadyOnboarded = await TokenService.isBusinessOnboardingCompleted(
          newEmail,
        );
        if (!alreadyOnboarded && newEmail.contains('@')) {
          alreadyOnboarded = await TokenService.isBusinessOnboardingCompleted(
            newEmail.split('@').first,
          );
        }

        if (!alreadyOnboarded) {
          try {
            alreadyOnboarded = await UserRepository.isBusinessAccountOnboarded(
              newEmail,
            ).timeout(const Duration(milliseconds: 1500));
          } catch (_) {}
        }

        if (!alreadyOnboarded && mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) =>
                  BusinessOnboardingScreen(initialData: {'email': newEmail}),
            ),
          );
          return;
        }
      }

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      }
    } else if (mounted && _loginNotifier.value.generalError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_loginNotifier.value.generalError!),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _openForgotPassword(BuildContext context) {
    final identifier = _emailController.text.trim();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ForgotPasswordScreen(
          initialIdentifier: identifier.isNotEmpty ? identifier : null,
        ),
      ),
    );
  }

  void _openRegister(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const RegisterAccountTypeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 520;

    return BnxAuthScaffold(
      maxWidth: 430,
      cardPadding: EdgeInsets.fromLTRB(
        isCompact ? 22 : 38,
        isCompact ? 30 : 40,
        isCompact ? 22 : 38,
        isCompact ? 26 : 34,
      ),
      onBack:
          canPop ? () => Navigator.of(context).maybePop() : null,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _cardSlideAnimation,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SlideTransition(
                position: _logoSlideAnimation,
                child: const BnxMailLogo(size: 50),
              ),
              const SizedBox(height: 18),
              Text(
                'Welcome Back',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: isCompact ? 24 : 26,
                  fontWeight: FontWeight.w800,
                  color: BnxAuthPalette.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Securely access your BNX Mail account.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: BnxAuthPalette.textSecondary,
                ),
              ),
              ValueListenableBuilder<LoginState>(
                valueListenable: _loginNotifier,
                builder: (context, state, child) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (state.generalError != null) ...[
                        const SizedBox(height: 18),
                        BnxInlineErrorBanner(message: state.generalError!),
                      ],
                      const SizedBox(height: 26),
                      Text(
                        'Email Address',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: BnxAuthPalette.inputFill,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: state.emailError != null
                                ? const Color(0xFFEF4444)
                                : BnxAuthPalette.inputBorder,
                            width: 1.2,
                          ),
                        ),
                        child: TextField(
                          controller: _emailController,
                          focusNode: _emailFocusNode,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            color: BnxAuthPalette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'you@bnxmail.com',
                            hintStyle: GoogleFonts.inter(
                              fontSize: 13.5,
                              color: const Color(0xFF94A3B8),
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                          ),
                          onSubmitted: (_) {
                            if (_emailController.text.trim().isNotEmpty &&
                                _passwordController.text.isEmpty) {
                              _passwordFocusNode.requestFocus();
                            } else {
                              _handleSignIn();
                            }
                          },
                        ),
                      ),
                      if (state.emailError != null) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 2),
                          child: Text(
                            state.emailError!,
                            style: GoogleFonts.inter(
                              color: const Color(0xFFEF4444),
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        'Password',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: BnxAuthPalette.inputFill,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: state.passwordError != null
                                ? const Color(0xFFEF4444)
                                : BnxAuthPalette.inputBorder,
                            width: 1.2,
                          ),
                        ),
                        child: TextField(
                          controller: _passwordController,
                          focusNode: _passwordFocusNode,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          textAlignVertical: TextAlignVertical.center,
                          autofillHints: const [AutofillHints.password],
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            color: BnxAuthPalette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: '••••••••',
                            hintStyle: GoogleFonts.inter(
                              fontSize: 13.5,
                              color: const Color(0xFF94A3B8),
                              letterSpacing: 2,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.fromLTRB(
                              14,
                              14,
                              8,
                              14,
                            ),
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? 'Show password'
                                  : 'Hide password',
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: BnxAuthPalette.textSecondary,
                                size: 19,
                              ),
                            ),
                          ),
                          onSubmitted: (_) => _handleSignIn(),
                        ),
                      ),
                      if (state.passwordError != null) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 2),
                          child: Text(
                            state.passwordError!,
                            style: GoogleFonts.inter(
                              color: const Color(0xFFEF4444),
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  setState(
                                    () => _staySignedIn = !_staySignedIn,
                                  );
                                  _loginNotifier.toggleStaySignedIn(
                                    _staySignedIn,
                                  );
                                },
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 16,
                                      height: 16,
                                      decoration: BoxDecoration(
                                        color: _staySignedIn
                                            ? BnxAuthPalette.indigo
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: _staySignedIn
                                              ? BnxAuthPalette.indigo
                                              : const Color(0xFFCBD5E1),
                                          width: 1.4,
                                        ),
                                      ),
                                      child: _staySignedIn
                                          ? const Icon(
                                              Icons.check,
                                              size: 11,
                                              color: Colors.white,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        'Stay signed in',
                                        style: GoogleFonts.inter(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF475569),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _openForgotPassword(context),
                                child: Text(
                                  'Forgot password?',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: BnxAuthPalette.indigo,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      BnxAuthGradientButton(
                        label: 'Sign In',
                        isLoading: state.isLoading,
                        enabled: !state.isLoading,
                        onPressed: _handleSignIn,
                      ),
                      const SizedBox(height: 24),
                      const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      const SizedBox(height: 18),
                      Center(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 4,
                          children: [
                            Text(
                              "Don't have an account? ",
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: BnxAuthPalette.textSecondary,
                              ),
                            ),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _openRegister(context),
                                child: Text(
                                  'Create one for free',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: BnxAuthPalette.indigo,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
