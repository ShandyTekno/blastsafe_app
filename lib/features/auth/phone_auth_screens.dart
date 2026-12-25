// lib/features/auth/phone_auth_screens.dart
// Implementasi layar 10_masuk_nomor_hp & 11_verifikasi_otp.
// Menampilkan state unavailable jujur jika OTP provider belum dikonfigurasi,
// serta menegaskan bahwa OTP HP tidak menggantikan verifikasi email.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import 'auth_controller.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _errorText = null);

    final raw = _phoneCtrl.text.trim();
    final normalized = raw.startsWith('0')
        ? '+62${raw.substring(1)}'
        : (raw.startsWith('+62') ? raw : '+62$raw');

    final res = await context.read<AuthController>().sendPhoneOtp(normalized);
    if (!mounted) return;
    if (!res.success) {
      setState(() => _errorText = res.errorMessage);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OtpVerificationScreen(phoneNumber: normalized),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthController>().isLoading;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Masuk dengan Nomor HP'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!AppConfig.phoneOtpEnabled) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.waspadaSoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.statusWaspada.withOpacity(0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.sms_failed_outlined,
                          size: 20,
                          color: AppColors.waspadaText,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Layanan SMS OTP belum dikonfigurasi pada server saat ini. Gunakan masuk dengan Email atau lanjutkan sebagai Tamu.',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.waspadaText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                const Text('Verifikasi Nomor HP', style: AppTypography.headlineM),
                const SizedBox(height: 6),
                Text(
                  'Masukkan nomor HP aktif Anda untuk menerima kode OTP. Setelah masuk, Anda tetap perlu menautkan dan memverifikasi email sebelum berinteraksi di forum.',
                  style: AppTypography.bodyM.copyWith(
                    color: AppColors.onSurfaceSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                BlastCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      BlastTextField(
                        label: 'Nomor HP (Indonesia)',
                        hint: '0812xxxxxxxx',
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        requiredField: true,
                        prefixIcon: const Icon(Icons.smartphone_outlined),
                        validator: (v) {
                          final digits =
                              (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                          if (digits.length < 9 || digits.length > 14) {
                            return 'Masukkan nomor HP yang valid';
                          }
                          return null;
                        },
                      ),
                      if (_errorText != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _errorText!,
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.statusBahaya,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      BlastPrimaryButton(
                        label: 'Kirim Kode OTP',
                        isLoading: isLoading,
                        onPressed:
                            AppConfig.phoneOtpEnabled ? _sendOtp : null,
                      ),
                      const SizedBox(height: 10),
                      BlastSecondaryButton(
                        label: 'Gunakan Masuk dengan Email',
                        onPressed: () => Navigator.of(context)
                            .pushReplacementNamed(AppRoutes.authEmailLogin),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class OtpVerificationScreen extends StatefulWidget {
  final String phoneNumber;

  const OtpVerificationScreen({super.key, required this.phoneNumber});

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _otpCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_otpCtrl.text.trim().length < 6) {
      setState(() => _errorText = 'Masukkan 6 digit kode OTP');
      return;
    }
    setState(() => _errorText = null);

    final auth = context.read<AuthController>();
    final res = await auth.verifyPhoneOtp(
      phoneNumber: widget.phoneNumber,
      otpCode: _otpCtrl.text.trim(),
    );
    if (!mounted) return;
    if (!res.success) {
      setState(() => _errorText = res.errorMessage);
      return;
    }

    if (res.requiresProfileCompletion) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.authCompleteProfile);
    } else if (res.requiresEmailVerification) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.authVerifyEmail);
    } else {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.wargaRoot,
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthController>().isLoading;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Verifikasi OTP'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: BlastCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Masukkan Kode OTP', style: AppTypography.titleL),
                const SizedBox(height: 6),
                Text(
                  'Kode 6 digit dikirim ke ${widget.phoneNumber}. OTP hanya memverifikasi nomor HP, bukan alamat email.',
                  style: AppTypography.bodyM.copyWith(
                    color: AppColors.onSurfaceSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                BlastTextField(
                  label: 'Kode OTP 6 Digit',
                  hint: '123456',
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  requiredField: true,
                ),
                if (_errorText != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorText!,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.statusBahaya,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                BlastPrimaryButton(
                  label: 'Verifikasi Kode',
                  isLoading: isLoading,
                  onPressed: _verify,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
