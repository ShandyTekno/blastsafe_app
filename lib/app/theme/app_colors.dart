// lib/app/theme/app_colors.dart
// Sumber tunggal seluruh token warna BlastSafe 2.0 sesuai DESIGN_SYSTEM.md.

import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  // Brand & Primary
  static const Color primary = Color(0xFF2563EB);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryDark = Color(0xFF0B162B);
  static const Color onPrimaryDark = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFDBEAFE);
  static const Color onPrimaryContainer = Color(0xFF1E3A8A);

  // Accent
  static const Color accentCyan = Color(0xFF06B6D4);
  static const Color onAccentCyan = Color(0xFF083344);

  // Surfaces & Neutrals
  static const Color surface = Color(0xFFF4F7FB);
  static const Color surfaceCard = Color(0xFFFFFFFF);
  static const Color outline = Color(0xFFE2E8F0);
  static const Color outlineSubtle = Color(0xFFF1F5F9);

  // Text
  static const Color onSurface = Color(0xFF0F172A);
  static const Color onSurfaceSecondary = Color(0xFF64748B);
  static const Color onSurfaceMuted = Color(0xFF94A3B8);

  // Semantic Status (Strong)
  static const Color statusAman = Color(0xFF16A34A);
  static const Color statusWaspada = Color(0xFFD97706);
  static const Color statusSiaga = Color(0xFFEA580C);
  static const Color statusBahaya = Color(0xFFDC2626);
  static const Color cctv = Color(0xFF7C3AED);
  static const Color outdated = Color(0xFF94A3B8);

  // Semantic Soft Containers & Label Text (WCAG AA)
  static const Color amanSoft = Color(0xFFDCFCE7);
  static const Color amanText = Color(0xFF166534);

  static const Color waspadaSoft = Color(0xFFFEF3C7);
  static const Color waspadaText = Color(0xFF92400E);

  static const Color siagaSoft = Color(0xFFFFEDD5);
  static const Color siagaText = Color(0xFF9A3412);

  static const Color bahayaSoft = Color(0xFFFEE2E2);
  static const Color bahayaText = Color(0xFF991B1B);

  static const Color purpleSoft = Color(0xFFF3E8FF);
  static const Color purpleText = Color(0xFF5B21B6);

  static const Color outdatedSoft = Color(0xFFF1F5F9);
  static const Color outdatedText = Color(0xFF475569);

  static const Color infoSoft = Color(0xFFDBEAFE);
  static const Color infoText = Color(0xFF1E3A8A);
}
