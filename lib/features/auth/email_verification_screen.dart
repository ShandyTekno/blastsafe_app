// lib/features/auth/email_verification_screen.dart
// Implementasi layar 09_verifikasi_email dengan cooldown resend & akses tamu.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import 'auth_controller.dart';

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key});

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  int _cooldownSeconds = 0;
  Timer? _timer;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _maskEmail(String? email) {
    if (email == null || !email.contains('@')) return 'email Anda';
    final parts = email.split('@');
    final local = parts[0];
    final maskedLocal =
        local.length <= 2 ? '${local[0]}***' : '${local.substring(0, 2)}***';
    return '$maskedLocal@${parts[1]}';
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldownSeconds = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        t.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _resend() async {
    final auth = context.read<AuthController>();
    final email = auth.pendingEmailForVerification ?? auth.session.email;
    if (email == null || email.isEmpty) {
      setState(() {
        _isError = true;
        _statusMessage =
            'Alamat email belum tertaut. Silakan lengkapi profil atau daftar ulang.';
      });
      return;
    }

    final res = await auth.resendVerificationEmail(email);
    if (!mounted) return;
    if (res.success) {
      _startCooldown();
      setState(() {
        _isError = false;
        _statusMessage =
            'Tautan verifikasi telah dikirim ulang. Silakan periksa kotak masuk atau folder spam Anda.';
      });
    } else {
      setState(() {
        _isError = true;
        _statusMessage = res.errorMessage ?? 'Gagal mengirim ulang email verifikasi.';
      });
    }
  }

  Future<void> _checkStatus() async {
    final auth = context.read<AuthController>();
    final res = await auth.refreshSessionStatus();
    if (!mounted) return;
    if (res.success && !res.requiresEmailVerification) {
      final target = auth.session.isAdmin
          ? AppRoutes.adminRoot
          : (auth.pendingReturnRoute ?? AppRoutes.wargaRoot);
      auth.clearPendingContext();
      Navigator.of(context).pushNamedAndRemoveUntil(target, (_) => false);
      return;
    }
    setState(() {
      _isError = true;
      _statusMessage =
          'Email masih belum terverifikasi. Klik tautan pada email Anda lalu coba periksa lagi.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final email = auth.pendingEmailForVerification ?? auth.session.email;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Verifikasi Email'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 16),
              BlastCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.mark_email_unread_outlined,
                        color: AppColors.primary,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Verifikasi Email Anda',
                      style: AppTypography.headlineM,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Kami telah mengirim tautan verifikasi ke ${_maskEmail(email)}. Verifikasi email diperlukan untuk mengirim laporan dan berinteraksi di Forum Warga.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyM.copyWith(
                        color: AppColors.onSurfaceSecondary,
                      ),
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _isError
                              ? AppColors.bahayaSoft
                              : AppColors.infoSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _statusMessage!,
                          style: AppTypography.bodyS.copyWith(
                            color: _isError
                                ? AppColors.bahayaText
                                : AppColors.infoText,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    BlastPrimaryButton(
                      label: 'Saya Sudah Verifikasi',
                      isLoading: auth.isLoading,
                      onPressed: _checkStatus,
                    ),
                    const SizedBox(height: 10),
                    BlastSecondaryButton(
                      label: _cooldownSeconds > 0
                          ? 'Kirim Ulang Tautan (00:${_cooldownSeconds.toString().padLeft(2, '0')})'
                          : 'Kirim Ulang Tautan',
                      onPressed:
                          (_cooldownSeconds > 0 || auth.isLoading) ? null : _resend,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.waspadaSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.statusWaspada.withOpacity(0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: AppColors.waspadaText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Belum menerima email? Periksa folder Spam atau Promosi, lalu kirim ulang tautan verifikasi.',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.waspadaText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil(
                  AppRoutes.wargaRoot,
                  (_) => false,
                ),
                child: Text(
                  'Lewati sementara & jelajahi sebagai Tamu',
                  style: AppTypography.labelM.copyWith(
                    color: AppColors.onSurfaceSecondary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
