// lib/features/auth/auth_gateway_screen.dart
// Implementasi layar 06_gerbang_masuk_tamu sesuai desain Stitch final.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/blast_design_widgets.dart';
import 'auth_controller.dart';

class AuthGatewayScreen extends StatelessWidget {
  const AuthGatewayScreen({super.key});

  Future<void> _handleGoogleTap(BuildContext context) async {
    final auth = context.read<AuthController>();
    final res = await auth.signInWithGoogle();
    if (!context.mounted) return;
    if (!res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.errorMessage ?? 'Masuk dengan Google belum tersedia.',
          ),
        ),
      );
      return;
    }
    if (res.requiresEmailVerification) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.authVerifyEmail);
    } else if (auth.session.isAdmin) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.adminRoot,
        (_) => false,
      );
    } else {
      final returnRoute = auth.consumeReturnRoute();
      Navigator.of(context).pushNamedAndRemoveUntil(
        returnRoute ?? AppRoutes.wargaRoot,
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthController>().isLoading;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.primaryOf(context),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryOf(context).withOpacity(0.24),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'BLASTSAFE 2.0',
                style: AppTypography.labelM.copyWith(
                  color: AppColors.primaryOf(context),
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Selamat Datang di BlastSafe',
                textAlign: TextAlign.center,
                style: AppTypography.headlineL.copyWith(
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Informasi lebih cepat, langkah lebih aman.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyM.copyWith(
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 32),
              BlastPrimaryButton(
                label: 'Masuk dengan Email',
                icon: Icons.mail_outline_rounded,
                isLoading: isLoading,
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.authEmailLogin),
              ),
              const SizedBox(height: 12),
              BlastSecondaryButton(
                label: 'Lanjutkan dengan Google',
                icon: Icons.g_mobiledata_rounded,
                onPressed: isLoading ? null : () => _handleGoogleTap(context),
              ),
              if (AppConfig.phoneOtpEnabled) ...[
                const SizedBox(height: 12),
                BlastSecondaryButton(
                  label: 'Masuk dengan Nomor HP',
                  icon: Icons.smartphone_outlined,
                  onPressed: isLoading
                      ? null
                      : () => Navigator.of(context)
                          .pushNamed(AppRoutes.authPhoneLogin),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: isLoading
                      ? null
                      : () => Navigator.of(context)
                          .pushNamed(AppRoutes.authRegister),
                  icon: const Icon(
                    Icons.person_add_alt_1_outlined,
                    size: 18,
                    color: AppColors.onPrimaryContainer,
                  ),
                  label: Text(
                    'Buat Akun Baru',
                    style: AppTypography.labelL.copyWith(
                      color: AppColors.onPrimaryContainer,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryContainer,
                    elevation: 0,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        BlastSafeTheme.radiusMd,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const BlastHairlineDivider(),
              const SizedBox(height: 20),
              BlastSecondaryButton(
                label: 'Lanjutkan sebagai Tamu',
                icon: Icons.explore_outlined,
                onPressed: () => Navigator.of(context)
                    .pushReplacementNamed(AppRoutes.wargaRoot),
              ),
              const SizedBox(height: 10),
              Text(
                'Anda tetap dapat mengakses informasi banjir, cuaca, shelter, CCTV, panduan, dan layanan darurat tanpa membuat akun.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyS.copyWith(
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => Navigator.of(context)
                    .pushReplacementNamed(AppRoutes.wargaDarurat),
                icon: const Icon(
                  Icons.emergency_outlined,
                  size: 16,
                  color: AppColors.statusBahaya,
                ),
                label: Text(
                  'Akses Cepat Pusat Darurat',
                  style: AppTypography.labelM.copyWith(
                    color: AppColors.statusBahaya,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Dengan melanjutkan, Anda menyetujui Syarat dan Ketentuan serta Kebijakan Privasi BlastSafe.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyS.copyWith(
                  fontSize: 11.5,
                  color: AppColors.textMutedOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
