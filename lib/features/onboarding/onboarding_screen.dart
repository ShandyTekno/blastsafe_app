// lib/features/onboarding/onboarding_screen.dart
// Implementasi 4 layar onboarding Stitch (02..05):
// Kesiapsiagaan -> Pantau Sekitar -> Berbagi Info -> Bantuan Darurat.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../auth/auth_controller.dart';

class _OnboardingSlide {
  final IconData icon;
  final Color accent;
  final Color softBg;
  final String title;
  final String description;

  const _OnboardingSlide({
    required this.icon,
    required this.accent,
    required this.softBg,
    required this.title,
    required this.description,
  });
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _index = 0;

  static const List<_OnboardingSlide> _slides = [
    _OnboardingSlide(
      icon: Icons.water_drop_outlined,
      accent: AppColors.primary,
      softBg: AppColors.primaryContainer,
      title: 'Lebih Siap Menghadapi Banjir',
      description:
          'Pantau status resmi banjir per kecamatan, prakiraan cuaca BMKG, dan informasi penting untuk meningkatkan kewaspadaan.',
    ),
    _OnboardingSlide(
      icon: Icons.map_outlined,
      accent: AppColors.accentCyan,
      softBg: Color(0xFFCFFAFE),
      title: 'Pantau Peta, Shelter & CCTV',
      description:
          'Lihat titik shelter evakuasi, kondisi genangan sekitar, dan tayangan CCTV publik secara interaktif di Kota Bandar Lampung.',
    ),
    _OnboardingSlide(
      icon: Icons.forum_outlined,
      accent: AppColors.cctv,
      softBg: AppColors.purpleSoft,
      title: 'Berbagi Informasi Lapangan',
      description:
          'Kirim laporan kondisi nyata langsung dari kamera dengan koordinat GPS untuk membantu warga lain tetap waspada.',
    ),
    _OnboardingSlide(
      icon: Icons.shield_outlined,
      accent: AppColors.statusBahaya,
      softBg: AppColors.bahayaSoft,
      title: 'Akses Bantuan Darurat Cepat',
      description:
          'Hubungi kontak darurat, buka panduan keselamatan, dan temukan shelter terdekat kapan saja bahkan tanpa login.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishToGateway() async {
    await context.read<AuthController>().completeOnboarding();
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed(AppRoutes.authGateway);
  }

  Future<void> _skipAsGuest() async {
    await context.read<AuthController>().completeOnboarding();
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed(AppRoutes.wargaRoot);
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _index == _slides.length - 1;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.shield_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text('BlastSafe', style: AppTypography.titleM),
                  const Spacer(),
                  TextButton(
                    onPressed: _skipAsGuest,
                    child: Text(
                      'Lewati',
                      style: AppTypography.labelL.copyWith(
                        color: AppColors.onSurfaceSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (ctx, i) {
                  final s = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: double.infinity,
                          height: 220,
                          decoration: BoxDecoration(
                            color: s.softBg.withOpacity(0.55),
                            borderRadius: BorderRadius.circular(
                              BlastSafeTheme.radius2xl,
                            ),
                            border: Border.all(
                              color: s.accent.withOpacity(0.18),
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(28),
                                boxShadow: [
                                  BoxShadow(
                                    color: s.accent.withOpacity(0.16),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Icon(s.icon, size: 46, color: s.accent),
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                        Text(
                          s.title,
                          textAlign: TextAlign.center,
                          style: AppTypography.headlineL,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          s.description,
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyL.copyWith(
                            color: AppColors.onSurfaceSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_slides.length, (i) {
                      final active = i == _index;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active
                              ? AppColors.primary
                              : AppColors.outline,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 20),
                  BlastPrimaryButton(
                    label: isLast ? 'Mulai Sekarang' : 'Lanjut',
                    onPressed: () {
                      if (isLast) {
                        _finishToGateway();
                      } else {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOut,
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _skipAsGuest,
                    child: Text(
                      'Jelajahi sebagai Tamu',
                      style: AppTypography.labelM.copyWith(
                        color: AppColors.onSurfaceSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
