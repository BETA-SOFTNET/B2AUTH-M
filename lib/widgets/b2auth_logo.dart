import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

/// Shared B2Auth brand shield-and-fingerprint logo renderer.
///
/// Uses `assets/B2Auth_withbackground.png` preserving its full background.
class B2AuthLogoImage extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  final Color fallbackColor;
  final double fallbackIconSize;
  final BoxFit fit;
  final double innerScale;
  final WidgetBuilder? fallbackBuilder;

  const B2AuthLogoImage({
    super.key,
    this.padding = EdgeInsets.zero,
    this.fallbackColor = AppColors.primary,
    this.fallbackIconSize = 24,
    this.fit = BoxFit.cover,
    this.innerScale = 0.82,
    this.fallbackBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFECE6FD),
      child: Padding(
        padding: padding,
        child: FractionallySizedBox(
          widthFactor: innerScale,
          heightFactor: innerScale,
          child: Image.asset(
            'assets/B2Auth_withbackground.png',
            fit: fit,
            filterQuality: FilterQuality.high,
            errorBuilder: (context, error, stackTrace) {
              if (fallbackBuilder != null) {
                return fallbackBuilder!(context);
              }
              return Icon(
                Icons.shield_outlined,
                color: fallbackColor,
                size: fallbackIconSize,
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Branded reload / loading page state displaying the `B2Auth_withbackground.png`
/// logo card alongside a progress indicator without overflow on any screen size.
class B2AuthReloadView extends StatelessWidget {
  final String message;

  const B2AuthReloadView({
    super.key,
    this.message = 'Loading your workspace...',
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: const B2AuthLogoImage(
                  padding: EdgeInsets.zero,
                  fit: BoxFit.cover,
                  fallbackIconSize: 36,
                ),
              ),
            ),
            const SizedBox(height: 20),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
