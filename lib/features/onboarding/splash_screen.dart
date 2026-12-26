// lib/features/onboarding/splash_screen.dart
// Implementasi layar 01_splash_screen BlastSafe 2.0 (Midnight Navy + B gelombang).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/blast_brand_logo.dart';
import '../auth/auth_controller.dart';

class BlastSplashScreen extends StatefulWidget {
  final Duration minDisplayDuration;

  const BlastSplashScreen({
    super.key,
    this.minDisplayDuration = const Duration(milliseconds: 600),
  });

  @override
  State<BlastSplashScreen> createState() => _BlastSplashScreenState();
}

class _BlastSplashScreenState extends State<BlastSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _scaleAnim = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic),
    );
    _animCtrl.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final auth = context.read<AuthController>();
    await Future.wait([
      auth.initialize(),
      Future<void>.delayed(widget.minDisplayDuration),
    ]);
    if (!mounted) return;

    final session = auth.session;
    if (session.isAdmin) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.adminRoot);
      return;
    }

    if (!session.isGuest) {
      if (!session.emailVerified) {
        Navigator.of(context).pushReplacementNamed(AppRoutes.authVerifyEmail);
        return;
      }
      Navigator.of(context).pushReplacementNamed(AppRoutes.wargaRoot);
      return;
    }

    if (!auth.onboardingCompleted) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.onboarding);
      return;
    }

    Navigator.of(context).pushReplacementNamed(AppRoutes.authGateway);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BlastBrandLogo.midnightNavy,
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              BlastBrandLogo.midnightNavy,
              Color(0xFF101F3B),
              Color(0xFF13294B),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 3),
              FadeTransition(
                opacity: _fadeAnim,
                child: ScaleTransition(
                  scale: _scaleAnim,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BlastBrandLogo(
                        size: 112,
                        showContainer: false,
                        onDarkSurface: true,
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'BlastSafe',
                        style: AppTypography.displayMobile.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        BlastBrandLogo.brandTagline,
                        style: AppTypography.titleM.copyWith(
                          color: AppColors.accentCyan,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Bandar Lampung · Sistem Mitigasi Banjir',
                        style: AppTypography.bodyS.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(flex: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.accentCyan,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Menyiapkan data wilayah...',
                    style: AppTypography.bodyS.copyWith(color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Mengarahkan otomatis',
                style: AppTypography.bodyS.copyWith(
                  color: Colors.white70,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }
}
