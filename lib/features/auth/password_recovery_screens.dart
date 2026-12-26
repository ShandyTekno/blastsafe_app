// lib/features/auth/password_recovery_screens.dart
// Implementasi layar 13_lupa_kata_sandi, 14_reset_kata_sandi, dan 12_lengkapi_profil.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import 'auth_controller.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  bool _sent = false;
  String? _errorText;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _errorText = null);
    final res = await context
        .read<AuthController>()
        .sendPasswordResetEmail(_emailCtrl.text);
    if (!mounted) return;
    if (res.success) {
      setState(() => _sent = true);
    } else {
      setState(() => _errorText = res.errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthController>().isLoading;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Lupa Kata Sandi'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: _sent
              ? Column(
                  children: [
                    const Icon(
                      Icons.mark_email_read_outlined,
                      size: 48,
                      color: AppColors.statusAman,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Permintaan Terkirim',
                      style: AppTypography.titleL.copyWith(
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Jika alamat email terdaftar di BlastSafe, tautan untuk mengatur ulang kata sandi telah dikirimkan. Periksa kotak masuk atau folder Spam Anda.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyM.copyWith(
                        color: AppColors.textSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 20),
                    BlastPrimaryButton(
                      label: 'Kembali ke Masuk',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                )
              : Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pulihkan Akses Akun',
                        style: AppTypography.titleL.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Masukkan email akun BlastSafe Anda untuk menerima tautan pemulihan kata sandi.',
                        style: AppTypography.bodyM.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 18),
                      BlastTextField(
                        label: 'Alamat Email',
                        hint: 'nama@email.com',
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        requiredField: true,
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (val.isEmpty || !val.contains('@')) {
                            return 'Masukkan email yang valid';
                          }
                          return null;
                        },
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
                        label: 'Kirim Tautan Reset',
                        isLoading: isLoading,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _errorText = null);
    final res =
        await context.read<AuthController>().updatePassword(_passCtrl.text);
    if (!mounted) return;
    if (!res.success) {
      setState(() => _errorText = res.errorMessage);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kata sandi berhasil diperbarui.')),
    );
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.authEmailLogin,
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthController>().isLoading;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Atur Kata Sandi Baru'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kata Sandi Baru',
                  style: AppTypography.titleL.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 16),
                  BlastTextField(
                    label: 'Kata Sandi Baru',
                    hint: 'Minimal 8 karakter',
                    controller: _passCtrl,
                    obscureText: true,
                    requiredField: true,
                    validator: (v) => (v == null || v.length < 8)
                        ? 'Kata sandi minimal 8 karakter'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  BlastTextField(
                    label: 'Konfirmasi Kata Sandi Baru',
                    hint: 'Ulangi kata sandi baru',
                    controller: _confirmCtrl,
                    obscureText: true,
                    requiredField: true,
                    validator: (v) => v != _passCtrl.text
                        ? 'Konfirmasi kata sandi tidak cocok'
                        : null,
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
                    label: 'Simpan Kata Sandi Baru',
                    isLoading: isLoading,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
        ),
      ),
    );
  }
}

class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final session = context.read<AuthController>().session;
    _nameCtrl.text = session.displayName ?? '';
    _usernameCtrl.text = session.username ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _errorText = null);

    final auth = context.read<AuthController>();
    final res = await auth.updateProfile(
      displayName: _nameCtrl.text,
      username: _usernameCtrl.text,
      bio: _bioCtrl.text,
    );
    if (!mounted) return;
    if (!res.success) {
      setState(() => _errorText = res.errorMessage);
      return;
    }

    if (!auth.session.emailVerified) {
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
      appBar: const BlastAppBar(title: 'Lengkapi Profil'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: BlastCard(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Identitas Profil Warga',
                    style: AppTypography.titleL,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Nama dan username akan ditampilkan pada laporan publik Anda di Forum Warga.',
                    style: AppTypography.bodyM.copyWith(
                      color: AppColors.onSurfaceSecondary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  BlastTextField(
                    label: 'Nama Lengkap',
                    controller: _nameCtrl,
                    requiredField: true,
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Nama minimal 2 karakter'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  BlastTextField(
                    label: 'Username',
                    controller: _usernameCtrl,
                    requiredField: true,
                    validator: (v) => (v == null || v.trim().length < 3)
                        ? 'Username minimal 3 karakter'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  BlastTextField(
                    label: 'Bio Singkat (Opsional)',
                    hint: 'Contoh: Warga Bandar Lampung',
                    controller: _bioCtrl,
                    maxLines: 3,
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
                    label: 'Simpan & Lanjutkan',
                    isLoading: isLoading,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
