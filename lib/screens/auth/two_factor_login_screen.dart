import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../manage_account_api_bundle/core/network/api_exception.dart';
import '../../manage_account_api_bundle/data/repositories/auth_repository.dart';
import '../../manage_account_api_bundle/models/user_model.dart';
import 'widgets/bnx_auth_widgets.dart';

enum _TwoFactorChallengeMode {
  authenticatorTotp,
  backupRecoveryCode,
  emailRecoveryOtp,
}

/// Two-Factor Authentication challenge screen shown after `POST /api/auth/login`
/// returns `status: "2FA_REQUIRED"` with a `tempToken`.
///
/// Supports:
/// - 6-digit Authenticator TOTP (`POST /api/auth/login/2fa`)
/// - Backup Recovery Code (`POST /api/auth/login/2fa`)
/// - Email Recovery OTP (`POST /api/auth/login/2fa/send-otp` & `/verify-otp`)
class TwoFactorLoginScreen extends StatefulWidget {
  final String email;
  final String tempToken;

  const TwoFactorLoginScreen({
    super.key,
    required this.email,
    required this.tempToken,
  });

  @override
  State<TwoFactorLoginScreen> createState() => _TwoFactorLoginScreenState();
}

class _TwoFactorLoginScreenState extends State<TwoFactorLoginScreen> {
  final _codeController = TextEditingController();
  final _codeFocusNode = FocusNode();

  _TwoFactorChallengeMode _mode = _TwoFactorChallengeMode.authenticatorTotp;
  bool _isLoading = false;
  bool _isSendingEmailOtp = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _codeFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _codeController.dispose();
    _codeFocusNode.dispose();
    super.dispose();
  }

  void _switchMode(_TwoFactorChallengeMode nextMode, {String? infoMessage}) {
    setState(() {
      _mode = nextMode;
      _errorMessage = null;
      _infoMessage = infoMessage;
      _codeController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _codeFocusNode.requestFocus();
      }
    });
  }

  Future<void> _handleVerify() async {
    final code = _codeController.text.trim();
    if (_mode == _TwoFactorChallengeMode.authenticatorTotp) {
      if (code.length != 6 || !RegExp(r'^\d{6}$').hasMatch(code)) {
        setState(() {
          _errorMessage = 'Please enter the 6-digit code from your authenticator app.';
        });
        return;
      }
    } else if (_mode == _TwoFactorChallengeMode.backupRecoveryCode) {
      if (code.isEmpty) {
        setState(() {
          _errorMessage = 'Please enter a backup recovery code.';
        });
        return;
      }
    } else {
      if (code.isEmpty) {
        setState(() {
          _errorMessage = 'Please enter the recovery code sent to your email.';
        });
        return;
      }
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final UserModel user;
      if (_mode == _TwoFactorChallengeMode.emailRecoveryOtp) {
        user = await AuthRepository.verify2faRecoveryOtp(
          tempToken: widget.tempToken,
          otp: code,
          email: widget.email,
        );
      } else {
        user = await AuthRepository.verifyLogin2fa(
          tempToken: widget.tempToken,
          code: code,
          email: widget.email,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(user);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message.isNotEmpty
            ? e.message
            : 'Invalid verification code. Please try again.';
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
      final msg = await AuthRepository.send2faRecoveryOtp(
        tempToken: widget.tempToken,
      );
      if (!mounted) return;
      setState(() => _isSendingEmailOtp = false);
      _switchMode(
        _TwoFactorChallengeMode.emailRecoveryOtp,
        infoMessage: msg,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSendingEmailOtp = false;
        _errorMessage = e.message.isNotEmpty
            ? e.message
            : 'Failed to send recovery code to your email.';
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
      case _TwoFactorChallengeMode.authenticatorTotp:
        return 'Enter the 6-digit code from your authenticator app.';
      case _TwoFactorChallengeMode.backupRecoveryCode:
        return 'Enter one of your single-use backup recovery codes.';
      case _TwoFactorChallengeMode.emailRecoveryOtp:
        return 'Enter the recovery code sent to your email.';
    }
  }

  String get _fieldLabel {
    switch (_mode) {
      case _TwoFactorChallengeMode.authenticatorTotp:
        return 'Enter the 6-digit code from your Authenticator App';
      case _TwoFactorChallengeMode.backupRecoveryCode:
        return 'Backup Recovery Code';
      case _TwoFactorChallengeMode.emailRecoveryOtp:
        return 'Enter the recovery code sent to your email';
    }
  }

  String get _buttonLabel {
    switch (_mode) {
      case _TwoFactorChallengeMode.authenticatorTotp:
        return 'Verify Code';
      case _TwoFactorChallengeMode.backupRecoveryCode:
        return 'Verify Recovery Code';
      case _TwoFactorChallengeMode.emailRecoveryOtp:
        return 'Verify Email OTP';
    }
  }

  bool get _canSubmit {
    final text = _codeController.text.trim();
    if (_mode == _TwoFactorChallengeMode.authenticatorTotp) {
      return text.length == 6;
    }
    return text.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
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
      onBack: () => Navigator.of(context).maybePop(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BnxMailLogo(size: 52),
          const SizedBox(height: 18),
          Text(
            'Two-Factor\nAuthentication',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: isCompact ? 25 : 27,
              height: 1.18,
              fontWeight: FontWeight.w800,
              color: BnxAuthPalette.textPrimary,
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
              fontWeight: FontWeight.w400,
              color: BnxAuthPalette.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          if (_infoMessage != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: Color(0xFF059669),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _infoMessage!,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF065F46),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (_errorMessage != null) ...[
            BnxInlineErrorBanner(
              message: _errorMessage!,
              onDismiss: () => setState(() => _errorMessage = null),
            ),
            const SizedBox(height: 16),
          ],
          Align(
            alignment: Alignment.center,
            child: Text(
              _fieldLabel,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF334155),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _buildCodeInput(),
          const SizedBox(height: 20),
          BnxAuthGradientButton(
            label: _buttonLabel,
            isLoading: _isLoading,
            enabled: _canSubmit,
            showArrow: true,
            onPressed: _handleVerify,
          ),
          const SizedBox(height: 22),
          const Divider(color: Color(0xFFE5E7EB), height: 1),
          const SizedBox(height: 18),
          if (_mode == _TwoFactorChallengeMode.authenticatorTotp)
            _buildIndigoLink(
              label: 'Use a backup recovery code',
              onTap: () => _switchMode(
                _TwoFactorChallengeMode.backupRecoveryCode,
              ),
            )
          else
            _buildIndigoLink(
              label: 'Use authenticator app code',
              onTap: () => _switchMode(
                _TwoFactorChallengeMode.authenticatorTotp,
              ),
            ),
          const SizedBox(height: 10),
          if (_mode == _TwoFactorChallengeMode.emailRecoveryOtp)
            _buildMutedActionLink(
              label: _isSendingEmailOtp
                  ? 'Sending recovery code...'
                  : 'Resend code to email',
              onTap: _isSendingEmailOtp ? null : _handleSendEmailOtp,
            )
          else
            _buildMutedActionLink(
              label: _isSendingEmailOtp
                  ? 'Sending recovery code...'
                  : "Don't have your device or recovery codes? Send code to email",
              onTap: _isSendingEmailOtp ? null : _handleSendEmailOtp,
            ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              size: 16,
              color: BnxAuthPalette.textSecondary,
            ),
            label: Text(
              'Back to Sign In',
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: BnxAuthPalette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeInput() {
    final isTotp = _mode == _TwoFactorChallengeMode.authenticatorTotp;
    final isEmailOtp = _mode == _TwoFactorChallengeMode.emailRecoveryOtp;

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
        if (_canSubmit && !_isLoading) {
          _handleVerify();
        }
      },
      style: GoogleFonts.inter(
        fontSize: isTotp ? 22 : 16,
        fontWeight: FontWeight.w700,
        letterSpacing: isTotp ? 10 : (isEmailOtp ? 6 : 1.5),
        color: BnxAuthPalette.textPrimary,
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
        fillColor: BnxAuthPalette.inputFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: BnxAuthPalette.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: BnxAuthPalette.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: BnxAuthPalette.indigo,
            width: 1.5,
          ),
        ),
      ),
    );
  }

  Widget _buildIndigoLink({
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: _isLoading ? null : onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: BnxAuthPalette.indigo,
          ),
        ),
      ),
    );
  }

  Widget _buildMutedActionLink({
    required String label,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: _isLoading ? null : onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: BnxAuthPalette.textSecondary,
          ),
        ),
      ),
    );
  }
}
