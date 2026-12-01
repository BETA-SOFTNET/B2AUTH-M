import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

/// Displays an official app logo asset matching [appName], with clean framing
/// and a letter-avatar or icon fallback if no matching asset exists.
class AppLogoBadge extends StatelessWidget {
  final String appName;
  final double size;
  final bool isCircular;
  final IconData? fallbackIcon;
  final Color? fallbackColor;
  final bool preferLetterAvatarForBetaAndAccount;

  const AppLogoBadge({
    super.key,
    required this.appName,
    this.size = 44,
    this.isCircular = true,
    this.fallbackIcon,
    this.fallbackColor,
    this.preferLetterAvatarForBetaAndAccount = false,
  });

  @override
  Widget build(BuildContext context) {
    final lower = appName.toLowerCase().trim();
    final radius = BorderRadius.circular(size * 0.28);

    Widget wrapFrame(Widget child) {
      if (isCircular) {
        return ClipOval(child: child);
      }
      return ClipRRect(borderRadius: radius, child: child);
    }

    Widget whiteLogoContainer(String assetPath, Widget fallback) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: isCircular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircular ? null : radius,
          border: Border.all(color: AppColors.border, width: 1),
        ),
        padding: EdgeInsets.all(size * 0.14),
        child: Image.asset(
          assetPath,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => fallback,
        ),
      );
    }

    if (lower.contains('cliks business') ||
        lower.contains('cliks_business') ||
        lower.contains('cliks_biz')) {
      return wrapFrame(
        Image.asset(
          'assets/cliks_business_img.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _buildFallback(
            'C',
            bg: const Color(0xFFDCFCE7),
            fg: const Color(0xFF16A34A),
          ),
        ),
      );
    }

    if (lower.contains('bit tool') ||
        lower.contains('bit_tool') ||
        lower.contains('bittool')) {
      return whiteLogoContainer(
        'assets/bit_tool_logo.png',
        _buildFallback(
          'B',
          bg: const Color(0xFFEFF6FF),
          fg: const Color(0xFF2563EB),
        ),
      );
    }

    if (lower.contains('cliks')) {
      return wrapFrame(
        Image.asset(
          'assets/cliks_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _buildFallback(
            'C',
            bg: const Color(0xFFDCFCE7),
            fg: const Color(0xFF16A34A),
          ),
        ),
      );
    }

    if (lower.contains('bnx') || lower.contains('mail')) {
      return whiteLogoContainer(
        'assets/bnx_mail_logo.png',
        _buildFallback(
          'M',
          bg: const Color(0xFFEFF6FF),
          fg: const Color(0xFF2563EB),
        ),
      );
    }

    if (lower.contains('b2auth') || lower == 'auth') {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: isCircular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircular ? null : radius,
          border: Border.all(color: AppColors.border, width: 1),
        ),
        child: wrapFrame(
          Transform.scale(
            scale: 1.65,
            child: Image.asset(
              'assets/Auth_img.png',
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => _buildFallback(
                'B',
                bg: const Color(0xFFEFF6FF),
                fg: const Color(0xFF2563EB),
              ),
            ),
          ),
        ),
      );
    }

    if (lower.contains('beta')) {
      if (preferLetterAvatarForBetaAndAccount) {
        return _buildFallback(
          'B',
          bg: const Color(0xFFEFF6FF),
          fg: const Color(0xFF2563EB),
        );
      }
      return wrapFrame(
        Image.asset(
          'assets/beta_logo.jpg',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _buildFallback(
            'B',
            bg: const Color(0xFFEFF6FF),
            fg: const Color(0xFF2563EB),
          ),
        ),
      );
    }

    if (preferLetterAvatarForBetaAndAccount &&
        (lower.contains('account') || lower.contains('settings'))) {
      return _buildFallback(
        'A',
        bg: const Color(0xFFEFF6FF),
        fg: const Color(0xFF2563EB),
      );
    }

    if (fallbackIcon != null) {
      final color = fallbackColor ?? AppColors.primary;
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          shape: isCircular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircular ? null : radius,
        ),
        alignment: Alignment.center,
        child: Icon(fallbackIcon, color: color, size: size * 0.54),
      );
    }

    final initial = appName.trim().isNotEmpty ? appName.trim()[0].toUpperCase() : 'A';
    return _buildFallback(
      initial,
      bg: const Color(0xFFEFF6FF),
      fg: const Color(0xFF2563EB),
    );
  }

  Widget _buildFallback(String letter, {required Color bg, required Color fg}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        shape: isCircular ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircular ? null : BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          fontSize: size * 0.44,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
