// lib/app/router/auth_guard.dart
// Guard autentikasi & otorisasi sisi client (pelengkap RLS/verifikasi server).

import 'package:flutter/material.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

enum InteractionGateResult {
  allowed,
  needsLogin,
  needsEmailVerification,
  accountBlocked,
}

class AuthGuard {
  const AuthGuard._();

  /// Cek apakah sesi boleh mengakses route Admin (wajib role admin, aktif, dan email terverifikasi).
  static bool canAccessAdmin(UserSession session) {
    return session.isAdmin && session.emailVerified && !session.isGuest;
  }

  /// Cek apakah sesi boleh melakukan interaksi warga (like, komentar, simpan, lapor, profil lain).
  static InteractionGateResult evaluateCitizenInteraction(UserSession session) {
    if (session.isGuest) return InteractionGateResult.needsLogin;
    if (session.isBlocked) return InteractionGateResult.accountBlocked;
    if (!session.emailVerified) {
      return InteractionGateResult.needsEmailVerification;
    }
    return InteractionGateResult.allowed;
  }

  /// Menampilkan bottom sheet kontekstual (15_sheet_login_kontekstual) ketika tamu
  /// atau akun belum terverifikasi mencoba aksi terbatas.
  static Future<bool> guardCitizenAction({
    required BuildContext context,
    required UserSession session,
    required String actionDescription,
    VoidCallback? onRequestLogin,
    VoidCallback? onRequestRegister,
    VoidCallback? onRequestVerifyEmail,
  }) async {
    final result = evaluateCitizenInteraction(session);
    if (result == InteractionGateResult.allowed) return true;

    if (result == InteractionGateResult.accountBlocked) {
      await showBlastBottomSheet<void>(
        context: context,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: AppColors.bahayaSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.block_rounded,
                  color: AppColors.statusBahaya,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Akun Dibatasi',
                style: AppTypography.titleL,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Akun Anda sedang diblokir sehingga tidak dapat $actionDescription. Anda tetap dapat membaca informasi publik, panduan, dan kontak darurat.',
                style: AppTypography.bodyM.copyWith(
                  color: AppColors.onSurfaceSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              BlastSecondaryButton(
                label: 'Mengerti',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      );
      return false;
    }

    if (result == InteractionGateResult.needsEmailVerification) {
      await showBlastBottomSheet<void>(
        context: context,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: AppColors.waspadaSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.mark_email_unread_outlined,
                  color: AppColors.statusWaspada,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Verifikasi Email Diperlukan',
                style: AppTypography.titleL,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Untuk $actionDescription, silakan verifikasi alamat email akun Anda terlebih dahulu.',
                style: AppTypography.bodyM.copyWith(
                  color: AppColors.onSurfaceSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              BlastPrimaryButton(
                label: 'Verifikasi Email Sekarang',
                onPressed: () {
                  Navigator.of(ctx).pop();
                  onRequestVerifyEmail?.call();
                },
              ),
              const SizedBox(height: 10),
              BlastSecondaryButton(
                label: 'Nanti Saja',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      );
      return false;
    }

    // Guest contextual login sheet
    await showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.10),
                shape: BoxShape.circle,
              ),
              child: Image.asset(
                'assets/images/logo/icon.png',
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Masuk untuk Melanjutkan',
              style: AppTypography.titleL,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Masuk atau buat akun BlastSafe terverifikasi untuk $actionDescription.',
              style: AppTypography.bodyM.copyWith(
                color: AppColors.onSurfaceSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            BlastPrimaryButton(
              label: 'Masuk',
              icon: Icons.login_rounded,
              onPressed: () {
                Navigator.of(ctx).pop();
                onRequestLogin?.call();
              },
            ),
            const SizedBox(height: 10),
            BlastSecondaryButton(
              label: 'Buat Akun',
              icon: Icons.person_add_outlined,
              onPressed: () {
                Navigator.of(ctx).pop();
                onRequestRegister?.call();
              },
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Lanjutkan sebagai Tamu',
                style: AppTypography.labelM.copyWith(
                  color: AppColors.onSurfaceSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return false;
  }
}
