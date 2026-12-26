// lib/core/widgets/blast_brand_logo.dart
// Komponen logo resmi BlastSafe (B gelombang) yang reusable & adaptif Light/Dark Mode.

import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';

class BlastBrandLogo extends StatelessWidget {
  static const String brandAsset = 'assets/images/logo/icon.png';
  static const String brandTagline = 'Pantau. Siaga. Lindungi.';
  static const Color midnightNavy = Color(0xFF0D1525);

  final double size;
  final bool showContainer;
  final bool showWordmark;
  final bool showTagline;
  final bool onDarkSurface;

  const BlastBrandLogo({
    super.key,
    this.size = 36,
    this.showContainer = true,
    this.showWordmark = false,
    this.showTagline = false,
    this.onDarkSurface = false,
  });

  @override
  Widget build(BuildContext context) {
    final logoMark = Image.asset(
      brandAsset,
      width: showContainer ? size * 0.68 : size,
      height: showContainer ? size * 0.68 : size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => Icon(
        Icons.water_drop_rounded,
        color: AppColors.accentCyan,
        size: showContainer ? size * 0.54 : size * 0.8,
      ),
    );

    final badge = showContainer
        ? Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: midnightNavy,
              borderRadius: BorderRadius.circular(size * 0.27),
              border: Border.all(
                color: AppColors.isDark(context) || onDarkSurface
                    ? Colors.white.withValues(alpha: 0.14)
                    : AppColors.hairlineOf(context),
                width: 1,
              ),
            ),
            child: Center(child: logoMark),
          )
        : SizedBox(width: size, height: size, child: Center(child: logoMark));

    if (!showWordmark) return badge;

    final titleColor =
        onDarkSurface ? Colors.white : AppColors.textPrimaryOf(context);
    final subColor =
        onDarkSurface ? Colors.white70 : AppColors.textSecondaryOf(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'BlastSafe',
              style: AppTypography.titleL.copyWith(
                color: titleColor,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (showTagline)
              Text(
                brandTagline,
                style: AppTypography.bodyS.copyWith(
                  color: subColor,
                  fontSize: 11,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
