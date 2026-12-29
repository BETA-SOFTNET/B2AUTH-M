import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/bnx_2fa_models.dart';
import '../services/bnx_2fa_api_service.dart';
import 'bnx_2fa_widgets.dart';

enum _Bnx2FaMode {
  authenticatorTotp,
  backupRecoveryCode,
  emailRecoveryOtp,
}

/// Drop-in Two-Factor Authentication screen for any Flutter app.
///
/// Push this screen when [BnxTwoFactorApiService.login] returns
/// `outcome.requires2fa == true`. On successful verification, it pops with
/// [BnxTwoFactorAuthResult]. If the user taps "Back to Sign In", it pops `null`.
class BnxTwoFactorLoginScreen extends StatefulWidget {
  final String email;
  final String tempToken;
  final BnxTwoFactorApiService apiService;
  final String? logoAssetPath;

  const BnxTwoFactorLoginScreen({
    super.key,
    required this.email,
    required this.tempToken,
    this.apiService = const BnxTwoFactorApiService(),
    this.logoAssetPath = 'assets/bnx_mail_logo.png',
  });

  @override
  State<BnxTwoFactorLoginScreen> createState() =>
      _BnxTwoFactorLoginScreenState();
}

class _BnxTwoFactorLoginScreenState extends State<BnxTwoFactorLoginScreen> {
  final _codeController = TextEditingController();
  final _codeFocusNode = FocusNode();

  _Bnx2FaMode _mode = _Bnx2FaMode.authenticatorTotp;
  bool _isLoading = false;
  bool _isSendingEmailOtp = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _codeController.dispose();
    _codeFocusNode.dispose();
    super.dispose();
  }

  void _switchMode(_Bnx2FaMode nextMode, {String? infoMessage}) {
    setState(() {
      _mode = nextMode;
      _errorMessage = null;
      _infoMessage = infoMessage;
      _codeController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocusNode.requestFocus();
    });
  }

  Future<void> _handleVerify() async {
    final code = _codeController.text.trim();
    if (_mode == _Bnx2FaMode.authenticatorTotp &&
        !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() {
        _errorMessage =
            'Please enter the 6-digit code from your authenticator app.';
      });
      return;
    }
    if (code.isEmpty) {
      setState(() {
        _errorMessage = 'Please enter a valid verification code.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final BnxTwoFactorAuthResult result;
      if (_mode == _Bnx2FaMode.emailRecoveryOtp) {
        result = await widget.apiService.verify2faRecoveryOtp(
          tempToken: widget.tempToken,
          otp: code,
          email: widget.email,
        );
      } else {
        result = await widget.apiService.verifyLogin2fa(
          tempToken: widget.tempToken,
          code: code,
          email: widget.email,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on BnxTwoFactorException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Verification failed. Please try again.';
      });
    }
  }

  Future<void> _handleSendEmailOtp() async {
    if (_isSendingEmailOtp || _isLoading) return;
    setState(() {
      _isSendingEmailOtp = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final msg = await widget.apiService.send2faRecoveryOtp(
        tempToken: widget.tempToken,
      );
      if (!mounted) return;
      setState(() => _isSendingEmailOtp = false);
      _switchMode(_Bnx2FaMode.emailRecoveryOtp, infoMessage: msg);
    } on BnxTwoFactorException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSendingEmailOtp = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSendingEmailOtp = false;
        _errorMessage = 'Failed to send recovery code. Please try again.';
      });
    }
  }

  String get _subtitle {
    switch (_mode) {
      case _Bnx2FaMode.authenticatorTotp:
        return 'Enter the 6-digit code from your authenticator app.';
      case _Bnx2FaMode.backupRecoveryCode:
        return 'Enter one of your single-use backup recovery codes.';
      case _Bnx2FaMode.emailRecoveryOtp:
        return 'Enter the recovery code sent to your email.';
    }
  }

  String get _fieldLabel {
    switch (_mode) {
      case _Bnx2FaMode.authenticatorTotp:
        return 'Enter the 6-digit code from your Authenticator App';
      case _Bnx2FaMode.backupRecoveryCode:
        return 'Backup Recovery Code';
      case _Bnx2FaMode.emailRecoveryOtp:
        return 'Enter the recovery code sent to your email';
    }
  }

  String get _buttonLabel {
    switch (_mode) {
      case _Bnx2FaMode.authenticatorTotp:
        return 'Verify Code';
      case _Bnx2FaMode.backupRecoveryCode:
        return 'Verify Recovery Code';
      case _Bnx2FaMode.emailRecoveryOtp:
        return 'Verify Email OTP';
    }
  }

  bool get _canSubmit {
    final text = _codeController.text.trim();
    if (_mode == _Bnx2FaMode.authenticatorTotp) {
      return text.length == 6;
    }
    return text.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 520;

    return Bnx2FaScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Bnx2FaLogo(size: 52, assetPath: widget.logoAssetPath),
          const SizedBox(height: 18),
          Text(
            'Two-Factor\nAuthentication',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: isCompact ? 25 : 27,
              height: 1.18,
              fontWeight: FontWeight.w800,
              color: Bnx2FaPalette.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              height: 1.4,
              color: Bnx2FaPalette.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          if (_infoMessage != null) ...[
            Bnx2FaInlineBanner(
              message: _infoMessage!,
              isError: false,
            ),
            const SizedBox(height: 16),
          ],
          if (_errorMessage != null) ...[
            Bnx2FaInlineBanner(
              message: _errorMessage!,
              isError: true,
              onDismiss: () => setState(() => _errorMessage = null),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            _fieldLabel,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 10),
          _buildCodeInput(),
          const SizedBox(height: 20),
          Bnx2FaGradientButton(
            label: _buttonLabel,
            isLoading: _isLoading,
            enabled: _canSubmit,
            showArrow: true,
            onPressed: _handleVerify,
          ),
          const SizedBox(height: 22),
          const Divider(color: Color(0xFFE5E7EB), height: 1),
          const SizedBox(height: 18),
          InkWell(
            onTap:
                _isLoading
                    ? null
                    : () => _switchMode(
                      _mode == _Bnx2FaMode.authenticatorTotp
                          ? _Bnx2FaMode.backupRecoveryCode
                          : _Bnx2FaMode.authenticatorTotp,
                    ),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                _mode == _Bnx2FaMode.authenticatorTotp
                    ? 'Use a backup recovery code'
                    : 'Use authenticator app code',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Bnx2FaPalette.indigo,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: (_isLoading || _isSendingEmailOtp) ? null : _handleSendEmailOtp,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                _isSendingEmailOtp
                    ? 'Sending recovery code...'
                    : (_mode == _Bnx2FaMode.emailRecoveryOtp
                        ? 'Resend code to email'
                        : "Don't have your device or recovery codes? Send code to email"),
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: Bnx2FaPalette.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              size: 16,
              color: Bnx2FaPalette.textSecondary,
            ),
            label: Text(
              'Back to Sign In',
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: Bnx2FaPalette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeInput() {
    final isTotp = _mode == _Bnx2FaMode.authenticatorTotp;
    final isEmailOtp = _mode == _Bnx2FaMode.emailRecoveryOtp;

    return TextField(
      controller: _codeController,
      focusNode: _codeFocusNode,
      enabled: !_isLoading,
      textAlign: TextAlign.center,
      obscureText: isTotp,
      obscuringCharacter: '•',
      keyboardType:
          (isTotp || isEmailOtp) ? TextInputType.number : TextInputType.text,
      textInputAction: TextInputAction.done,
      maxLength: isTotp ? 6 : (isEmailOtp ? 6 : 16),
      inputFormatters:
          (isTotp || isEmailOtp)
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
      onChanged: (_) => setState(() {
        if (_errorMessage != null) _errorMessage = null;
      }),
      onSubmitted: (_) {
        if (_canSubmit && !_isLoading) _handleVerify();
      },
      style: GoogleFonts.inter(
        fontSize: isTotp ? 22 : 16,
        fontWeight: FontWeight.w700,
        letterSpacing: isTotp ? 10 : (isEmailOtp ? 6 : 1.5),
        color: Bnx2FaPalette.textPrimary,
      ),
      decoration: InputDecoration(
        counterText: '',
        hintText: isTotp ? '••••••' : (isEmailOtp ? '123456' : 'XXXX-XXXX'),
        hintStyle: GoogleFonts.inter(
          fontSize: isTotp ? 22 : 15,
          fontWeight: FontWeight.w600,
          letterSpacing: isTotp ? 10 : 1.5,
          color: const Color(0xFF94A3B8),
        ),
        filled: true,
        fillColor: Bnx2FaPalette.inputFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Bnx2FaPalette.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Bnx2FaPalette.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: Bnx2FaPalette.indigo,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}
