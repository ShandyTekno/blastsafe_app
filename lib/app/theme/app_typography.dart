// lib/app/theme/app_typography.dart
// Skala tipografi BlastSafe 2.0 menggunakan font lokal PlusJakartaSans.

import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTypography {
  const AppTypography._();

  static const String fontFamily = 'PlusJakartaSans';

  static const TextStyle displayDesktop = TextStyle(
    fontFamily: fontFamily,
    fontSize: 44,
    height: 48 / 44,
    fontWeight: FontWeight.w700,
    color: AppColors.onSurface,
    letterSpacing: -0.8,
  );

  static const TextStyle displayMobile = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    height: 38 / 32,
    fontWeight: FontWeight.w700,
    color: AppColors.onSurface,
    letterSpacing: -0.5,
  );

  static const TextStyle headlineL = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w700,
    color: AppColors.onSurface,
    letterSpacing: -0.4,
  );

  static const TextStyle headlineM = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w700,
    color: AppColors.onSurface,
    letterSpacing: -0.3,
  );

  static const TextStyle titleL = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w700,
    color: AppColors.onSurface,
    letterSpacing: -0.2,
  );

  static const TextStyle titleM = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    color: AppColors.onSurface,
  );

  static const TextStyle titleS = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    color: AppColors.onSurface,
  );

  static const TextStyle bodyL = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    color: AppColors.onSurface,
  );

  static const TextStyle bodyM = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: AppColors.onSurface,
  );

  static const TextStyle bodyS = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 17 / 12,
    fontWeight: FontWeight.w400,
    color: AppColors.onSurfaceSecondary,
  );

  static const TextStyle labelL = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 18 / 14,
    fontWeight: FontWeight.w600,
    color: AppColors.onSurface,
  );

  static const TextStyle labelM = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    color: AppColors.onSurface,
  );

  static const TextStyle labelS = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 14 / 12,
    fontWeight: FontWeight.w500,
    color: AppColors.onSurfaceSecondary,
  );

  static TextTheme get textTheme => const TextTheme(
        displayLarge: displayDesktop,
        displayMedium: displayMobile,
        headlineLarge: headlineL,
        headlineMedium: headlineM,
        titleLarge: titleL,
        titleMedium: titleM,
        titleSmall: titleS,
        bodyLarge: bodyL,
        bodyMedium: bodyM,
        bodySmall: bodyS,
        labelLarge: labelL,
        labelMedium: labelM,
        labelSmall: labelS,
      );
}
