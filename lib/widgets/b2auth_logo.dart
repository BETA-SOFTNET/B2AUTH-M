import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

/// Shared B2Auth brand shield-and-fingerprint logo renderer.
///
/// Uses `assets/final_b2auth.png` with calibrated inner padding so the shield
/// matches the previous scaled visual footprint without clipping its edges.
class B2AuthLogoImage extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  final Color fallbackColor;
  final double fallbackIconSize;
  final BoxFit fit;
  final WidgetBuilder? fallbackBuilder;

  const B2AuthLogoImage({
    super.key,
    this.padding = const EdgeInsets.all(3),
    this.fallbackColor = AppColors.primary,
    this.fallbackIconSize = 24,
    this.fit = BoxFit.contain,
    this.fallbackBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Image.asset(
        'assets/final_b2auth.png',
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
    );
  }
}
