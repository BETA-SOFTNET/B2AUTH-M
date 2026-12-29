import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Brand palette for the standalone BNX 2FA UI.
class Bnx2FaPalette {
  static const Color gradientStart = Color(0xFF5B35E5);
  static const Color gradientEnd = Color(0xFF2563EB);
  static const Color indigo = Color(0xFF4F46E5);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color inputFill = Color(0xFFF4F5F7);
  static const Color inputBorder = Color(0xFFE5E7EB);
  static const Color errorRed = Color(0xFFDC2626);
  static const Color errorBorder = Color(0xFFFCA5A5);
  static const Color errorBg = Color(0xFFFEF2F2);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [gradientStart, gradientEnd],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient softDisabledGradient = LinearGradient(
    colors: [Color(0xFFA7B3F5), Color(0xFF93B8FD)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
}

/// Responsive centered card scaffold for mobile, tablet, desktop, and web.
class Bnx2FaScaffold extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? cardPadding;
  final VoidCallback? onBack;

  const Bnx2FaScaffold({
    super.key,
    required this.child,
    this.maxWidth = 430,
    this.cardPadding,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 520;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF4F7FF),
              Color(0xFFFFFFFF),
              Color(0xFFF8FAFF),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 16 : 24,
                vertical: isCompact ? 20 : 32,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Container(
                  width: double.infinity,
                  padding:
                      cardPadding ??
                      EdgeInsets.fromLTRB(
                        isCompact ? 22 : 38,
                        isCompact ? 30 : 40,
                        isCompact ? 22 : 38,
                        isCompact ? 26 : 34,
                      ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                        blurRadius: 32,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// BNX bird-over-envelope logo with crisp vector rendering (works with or
/// without an asset image).
class Bnx2FaLogo extends StatelessWidget {
  final double size;
  final String? assetPath;

  const Bnx2FaLogo({
    super.key,
    this.size = 52,
    this.assetPath = 'assets/bnx_mail_logo.png',
  });

  @override
  Widget build(BuildContext context) {
    if (assetPath != null && assetPath!.isNotEmpty) {
      return SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          assetPath!,
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder:
              (_, _, _) => CustomPaint(
                size: Size.square(size),
                painter: _Bnx2FaLogoPainter(),
              ),
        ),
      );
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _Bnx2FaLogoPainter(),
    );
  }
}

class _Bnx2FaLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 100.0;
    final fill =
        Paint()
          ..color = const Color(0xFF1557A0)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true;
    final stroke =
        Paint()
          ..color = const Color(0xFF1557A0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.2 * s
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..isAntiAlias = true;

    final envPath =
        Path()
          ..moveTo(20 * s, 58 * s)
          ..lineTo(20 * s, 82 * s)
          ..quadraticBezierTo(20 * s, 88 * s, 26 * s, 88 * s)
          ..lineTo(74 * s, 88 * s)
          ..quadraticBezierTo(80 * s, 88 * s, 80 * s, 82 * s)
          ..lineTo(80 * s, 40 * s);
    canvas.drawPath(envPath, stroke);
    canvas.drawLine(Offset(22 * s, 85 * s), Offset(36 * s, 70 * s), stroke);
    canvas.drawLine(Offset(78 * s, 85 * s), Offset(64 * s, 70 * s), stroke);

    final topWing =
        Path()
          ..moveTo(16 * s, 14 * s)
          ..quadraticBezierTo(44 * s, 18 * s, 43 * s, 43 * s)
          ..quadraticBezierTo(41 * s, 51 * s, 32 * s, 54 * s)
          ..quadraticBezierTo(36 * s, 32 * s, 16 * s, 14 * s)
          ..close();
    canvas.drawPath(topWing, fill);

    final birdBody =
        Path()
          ..moveTo(10 * s, 54 * s)
          ..quadraticBezierTo(15 * s, 44 * s, 23 * s, 44 * s)
          ..quadraticBezierTo(27 * s, 44 * s, 28 * s, 47 * s)
          ..quadraticBezierTo(23 * s, 47 * s, 22 * s, 51 * s)
          ..quadraticBezierTo(26 * s, 58 * s, 36 * s, 55 * s)
          ..quadraticBezierTo(46 * s, 50 * s, 54 * s, 39 * s)
          ..quadraticBezierTo(68 * s, 25 * s, 91 * s, 37 * s)
          ..quadraticBezierTo(76 * s, 36 * s, 64 * s, 49 * s)
          ..quadraticBezierTo(52 * s, 61 * s, 41 * s, 63 * s)
          ..quadraticBezierTo(56 * s, 62 * s, 68 * s, 69 * s)
          ..quadraticBezierTo(54 * s, 68 * s, 46 * s, 72 * s)
          ..quadraticBezierTo(30 * s, 74 * s, 20 * s, 56 * s)
          ..quadraticBezierTo(14 * s, 53 * s, 10 * s, 54 * s)
          ..close();
    canvas.drawPath(birdBody, fill);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class Bnx2FaGradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool enabled;
  final bool showArrow;

  const Bnx2FaGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.enabled = true,
    this.showArrow = true,
  });

  @override
  Widget build(BuildContext context) {
    final canTap = enabled && !isLoading && onPressed != null;

    return SizedBox(
      width: double.infinity,
      height: 46,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient:
              canTap
                  ? Bnx2FaPalette.primaryGradient
                  : Bnx2FaPalette.softDisabledGradient,
          borderRadius: BorderRadius.circular(10),
          boxShadow:
              canTap
                  ? [
                    BoxShadow(
                      color: Bnx2FaPalette.gradientStart.withValues(alpha: 0.25),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ]
                  : [],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: canTap ? onPressed : null,
            child: Center(
              child:
                  isLoading
                      ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                      : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: GoogleFonts.inter(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                          if (showArrow) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ],
                        ],
                      ),
            ),
          ),
        ),
      ),
    );
  }
}

class Bnx2FaInlineBanner extends StatelessWidget {
  final String message;
  final bool isError;
  final VoidCallback? onDismiss;

  const Bnx2FaInlineBanner({
    super.key,
    required this.message,
    this.isError = true,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isError ? Bnx2FaPalette.errorBg : const Color(0xFFECFDF5);
    final border = isError ? Bnx2FaPalette.errorBorder : const Color(0xFFA7F3D0);
    final fg = isError ? Bnx2FaPalette.errorRed : const Color(0xFF065F46);
    final icon =
        isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              icon: Icon(Icons.close_rounded, size: 16, color: fg),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}
