// lib/features/auth/register_screen.dart
// Implementasi layar 08_daftar_akun (hanya membuat akun warga; tidak ada pilihan role admin).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import 'auth_controller.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _obscureConfirm = true;
  bool _agreeTerms = false;
  String? _errorText;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agreeTerms) {
      setState(
        () => _errorText =
            'Anda perlu menyetujui Syarat & Ketentuan serta Kebijakan Privasi.',
      );
      return;
    }

    setState(() => _errorText = null);
    final res = await context.read<AuthController>().registerWithEmail(
          fullName: _nameCtrl.text,
          username: _usernameCtrl.text,
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
    if (!mounted) return;

    if (!res.success) {
      setState(() => _errorText = res.errorMessage);
      return;
    }

    Navigator.of(context).pushReplacementNamed(AppRoutes.authVerifyEmail);
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthController>().isLoading;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Buat Akun Warga'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Daftar Akun BlastSafe', style: AppTypography.headlineM),
                const SizedBox(height: 6),
                Text(
                  'Buat akun warga untuk melapor kondisi lapangan dan berinteraksi di Forum Warga.',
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
                        label: 'Nama Lengkap',
                        hint: 'Contoh: Andi Pratama',
                        controller: _nameCtrl,
                        requiredField: true,
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? 'Nama minimal 2 karakter'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      BlastTextField(
                        label: 'Username',
                        hint: 'tanpa spasi, mis. andipratama',
                        controller: _usernameCtrl,
                        requiredField: true,
                        prefixIcon: const Icon(Icons.alternate_email_rounded),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (val.length < 3) return 'Username minimal 3 karakter';
                          if (!RegExp(r'^[a-zA-Z0-9._]+$').hasMatch(val)) {
                            return 'Hanya huruf, angka, titik, dan garis bawah';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      BlastTextField(
                        label: 'Alamat Email',
                        hint: 'nama@email.com',
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        requiredField: true,
                        prefixIcon: const Icon(Icons.mail_outline_rounded),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (val.isEmpty || !val.contains('@')) {
                            return 'Masukkan alamat email yang valid';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      BlastTextField(
                        label: 'Kata Sandi',
                        hint: 'Minimal 8 karakter',
                        controller: _passwordCtrl,
                        obscureText: _obscurePass,
                        requiredField: true,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePass
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePass = !_obscurePass),
                        ),
                        validator: (v) => (v == null || v.length < 8)
                            ? 'Kata sandi minimal 8 karakter'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      BlastTextField(
                        label: 'Konfirmasi Kata Sandi',
                        hint: 'Ulangi kata sandi',
                        controller: _confirmCtrl,
                        obscureText: _obscureConfirm,
                        requiredField: true,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                        ),
                        validator: (v) => v != _passwordCtrl.text
                            ? 'Konfirmasi kata sandi tidak cocok'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      CheckboxListTile(
                        value: _agreeTerms,
                        onChanged: (v) =>
                            setState(() => _agreeTerms = v ?? false),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          'Saya menyetujui Syarat & Ketentuan serta Kebijakan Privasi BlastSafe.',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.onSurface,
                          ),
                        ),
                      ),
                      if (_errorText != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.bahayaSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _errorText!,
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.bahayaText,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      BlastPrimaryButton(
                        label: 'Daftar Akun',
                        isLoading: isLoading,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 12),
                      BlastSecondaryButton(
                        label: 'Lanjutkan dengan Google',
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
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context)
                        .pushReplacementNamed(AppRoutes.authEmailLogin),
                    child: const Text('Sudah punya akun? Masuk di sini'),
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
