// lib/features/auth/email_login_screen.dart
// Implementasi layar 07_masuk_email_warga_admin (satu gerbang login warga & admin).
// Tidak menyediakan selector role publik; role selalu ditentukan server.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import 'auth_controller.dart';

class EmailLoginScreen extends StatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  State<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends State<EmailLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  String? _errorText;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _errorText = null);

    final auth = context.read<AuthController>();
    final res = await auth.signInWithEmail(
      email: _emailCtrl.text,
      password: _passwordCtrl.text,
    );
    if (!mounted) return;

    if (!res.success) {
      setState(() => _errorText = res.errorMessage);
      if (res.requiresEmailVerification) {
        Navigator.of(context).pushNamed(AppRoutes.authVerifyEmail);
      }
      return;
    }

    if (res.requiresEmailVerification) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.authVerifyEmail);
      return;
    }

    if (auth.session.isAdmin) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.adminRoot,
        (_) => false,
      );
      return;
    }

    if (res.requiresProfileCompletion) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.authCompleteProfile);
      return;
    }

    final pendingRoute = auth.pendingReturnRoute;
    auth.clearPendingContext();
    if (pendingRoute != null) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        pendingRoute,
        (_) => false,
      );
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: TextButton.icon(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text(
                          'Kembali',
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.onSurface,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.shield_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'BlastSafe',
                      style: AppTypography.titleS.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                const Text(
                  'Selamat Datang Kembali',
                  style: AppTypography.headlineL,
                ),
                const SizedBox(height: 6),
                Text(
                  'Masuk ke akun BlastSafe Anda untuk melanjutkan.',
                  style: AppTypography.bodyM.copyWith(
                    color: AppColors.onSurfaceSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                BlastCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BlastTextField(
                        label: 'Alamat Email',
                        hint: 'nama@email.com',
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        requiredField: true,
                        prefixIcon: const Icon(Icons.mail_outline_rounded),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (val.isEmpty) return 'Email wajib diisi';
                          if (!val.contains('@')) return 'Format email tidak valid';
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          const Text('Kata Sandi', style: AppTypography.labelM),
                          GestureDetector(
                            onTap: () => Navigator.of(context)
                                .pushNamed(AppRoutes.authForgotPassword),
                            child: Text(
                              'Lupa Kata Sandi?',
                              style: AppTypography.labelM.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscure,
                        onFieldSubmitted: (_) => _submit(),
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'Kata sandi wajib diisi';
                          }
                          if (v.length < 6) {
                            return 'Kata sandi minimal 6 karakter';
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          hintText: 'Masukkan kata sandi',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                          ),
                        ),
                      ),
                      if (_errorText != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.bahayaSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: AppColors.statusBahaya,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorText!,
                                  style: AppTypography.bodyS.copyWith(
                                    color: AppColors.bahayaText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      BlastPrimaryButton(
                        label: 'Masuk',
                        isLoading: isLoading,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: BlastSecondaryButton(
                        label: 'Google',
                        icon: Icons.g_mobiledata_rounded,
                        onPressed: isLoading
                            ? null
                            : () async {
                                final auth = context.read<AuthController>();
                                final res = await auth.signInWithGoogle();
                                if (!context.mounted) return;
                                if (!res.success) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        res.errorMessage ??
                                            'Google Sign-In belum tersedia.',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                if (res.requiresEmailVerification) {
                                  Navigator.of(context).pushReplacementNamed(
                                    AppRoutes.authVerifyEmail,
                                  );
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
                              },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BlastSecondaryButton(
                        label: 'Nomor HP',
                        icon: Icons.smartphone_outlined,
                        onPressed: isLoading
                            ? null
                            : () => Navigator.of(context)
                                .pushNamed(AppRoutes.authPhoneLogin),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Belum punya akun? ',
                        style: AppTypography.bodyM.copyWith(
                          color: AppColors.onSurfaceSecondary,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.of(context)
                            .pushReplacementNamed(AppRoutes.authRegister),
                        child: Text(
                          'Buat Akun',
                          style: AppTypography.labelL.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context)
                        .pushNamedAndRemoveUntil(
                          AppRoutes.wargaRoot,
                          (_) => false,
                        ),
                    child: Text(
                      'Lanjutkan sebagai Tamu',
                      style: AppTypography.labelM.copyWith(
                        color: AppColors.onSurfaceSecondary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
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
