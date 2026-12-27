// lib/features/onboarding/onboarding_screen.dart
// Implementasi 4 layar onboarding BlastSafe 2.0 menggunakan ilustrasi resmi
// pada assets/images/onboarding/.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/blast_brand_logo.dart';
import '../auth/auth_controller.dart';

class _OnboardingSlide {
  final String imageAsset;
  final IconData fallbackIcon;
  final Color accent;
  final String title;
  final String description;

  const _OnboardingSlide({
    required this.imageAsset,
    required this.fallbackIcon,
    required this.accent,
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
      imageAsset:
          'assets/images/onboarding/Lebih Siap Menghadapi Banjir.jpeg',
      fallbackIcon: Icons.water_drop_outlined,
      accent: AppColors.primary,
      title: 'Lebih Siap Menghadapi Banjir',
      description:
          'Pantau status banjir resmi kecamatan, prakiraan cuaca BMKG, dan peringatan dini wilayah Bandar Lampung.',
    ),
    _OnboardingSlide(
      imageAsset: 'assets/images/onboarding/Pantau Peta, Shelter & CCTV.jpeg',
      fallbackIcon: Icons.map_outlined,
      accent: AppColors.accentCyan,
      title: 'Pantau Peta, Shelter & CCTV',
      description:
          'Temukan lokasi evakuasi beserta status operasionalnya, rute menuju lokasi, dan informasi CCTV publik.',
    ),
    _OnboardingSlide(
      imageAsset: 'assets/images/onboarding/Berbagi Informasi Lapangan.jpeg',
      fallbackIcon: Icons.forum_outlined,
      accent: AppColors.cctv,
      title: 'Berbagi Informasi Lapangan',
      description:
          'Kirim laporan kondisi nyata langsung dari kamera dengan koordinat GPS untuk membantu warga sekitar.',
    ),
    _OnboardingSlide(
      imageAsset: 'assets/images/onboarding/Akses Bantuan Darurat Cepat.jpeg',
      fallbackIcon: Icons.emergency_outlined,
      accent: AppColors.statusBahaya,
      title: 'Akses Bantuan Darurat Cepat',
      description:
          'Hubungi kontak darurat, buka panduan keselamatan banjir, dan temukan shelter kapan saja tanpa login.',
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
      backgroundColor: AppColors.canvasOf(context),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
              child: Row(
                children: [
                  const BlastBrandLogo(size: 32, showWordmark: true),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _skipAsGuest,
                    child: Text(
                      'Lewati',
                      style: AppTypography.labelL.copyWith(
                        color: AppColors.textSecondaryOf(context),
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
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final imageHeight =
                          (constraints.maxHeight * 0.50).clamp(180.0, 320.0);
                      return SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                width: double.infinity,
                                height: imageHeight,
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceSubtleOf(context),
                                  border: Border.all(
                                    color: AppColors.hairlineOf(context),
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Image.asset(
                                  s.imageAsset,
                                  fit: BoxFit.cover,
                                  cacheWidth: 1200,
                                  filterQuality: FilterQuality.medium,
                                  errorBuilder: (_, __, ___) => Center(
                                    child: Icon(
                                      s.fallbackIcon,
                                      size: 56,
                                      color: s.accent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            Text(
                              s.title,
                              textAlign: TextAlign.center,
                              style: AppTypography.headlineL.copyWith(
                                color: AppColors.textPrimaryOf(context),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              s.description,
                              textAlign: TextAlign.center,
                              style: AppTypography.bodyL.copyWith(
                                color: AppColors.textSecondaryOf(context),
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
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
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active
                              ? AppColors.primaryOf(context)
                              : AppColors.hairlineOf(context),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 20),
                  BlastPrimaryButton(
                    label: isLast ? 'Mulai' : 'Lanjut',
                    onPressed: () {
                      if (isLast) {
                        _finishToGateway();
                      } else {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _skipAsGuest,
                    child: Text(
                      'Jelajahi sebagai Tamu',
                      style: AppTypography.labelM.copyWith(
                        color: AppColors.textSecondaryOf(context),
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
