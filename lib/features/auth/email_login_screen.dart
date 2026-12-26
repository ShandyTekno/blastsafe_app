// lib/features/auth/email_login_screen.dart
// Implementasi layar 07_masuk_email_warga_admin (satu gerbang login warga & admin).
// Tidak menyediakan selector role publik; role selalu ditentukan server.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/blast_brand_logo.dart';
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

  Future<bool> _ensureAdminMfaVerifiedIfEnrolled() async {
    try {
      final sbAuth = Supabase.instance.client.auth;
      final aal = sbAuth.mfa.getAuthenticatorAssuranceLevel();
      if (aal.nextLevel != AuthenticatorAssuranceLevels.aal2 ||
          aal.currentLevel == AuthenticatorAssuranceLevels.aal2) {
        return true;
      }
      final factors = await sbAuth.mfa.listFactors();
      final verified = factors.totp
          .where((f) => f.status == FactorStatus.verified)
          .toList();
      if (verified.isEmpty || !mounted) return true;

      final codeCtrl = TextEditingController();
      String? err;
      bool verifying = false;
      bool verifiedOk = false;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (dCtx, setDState) => AlertDialog(
            title: const Text('Verifikasi MFA Administrator'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Masukkan 6 digit kode TOTP dari aplikasi Authenticator Anda.',
                  style: AppTypography.bodyS,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: codeCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Kode OTP 6 digit',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (err != null)
                  Text(
                    err!,
                    style: AppTypography.bodyS
                        .copyWith(color: AppColors.statusBahaya),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: verifying ? null : () => Navigator.of(dCtx).pop(),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: verifying
                    ? null
                    : () async {
                        setDState(() {
                          verifying = true;
                          err = null;
                        });
                        try {
                          await sbAuth.mfa.challengeAndVerify(
                            factorId: verified.first.id,
                            code: codeCtrl.text.trim(),
                          );
                          verifiedOk = true;
                          if (!dCtx.mounted) return;
                          Navigator.of(dCtx).pop();
                        } catch (_) {
                          setDState(() {
                            verifying = false;
                            err = 'Kode OTP tidak valid.';
                          });
                        }
                      },
                child: Text(verifying ? 'Memverifikasi...' : 'Verifikasi'),
              ),
            ],
          ),
        ),
      );
      codeCtrl.dispose();
      return verifiedOk;
    } catch (_) {
      return true;
    }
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
      final mfaOk = await _ensureAdminMfaVerifiedIfEnrolled();
      if (!mounted) return;
      if (!mfaOk) {
        await auth.signOut();
        if (!mounted) return;
        setState(() => _errorText = 'Verifikasi MFA TOTP wajib untuk masuk sebagai Administrator.');
        return;
      }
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
      backgroundColor: AppColors.canvasOf(context),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          foregroundColor: AppColors.textPrimaryOf(context),
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 40),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const BlastBrandLogo(
                      size: 28,
                      showWordmark: true,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Selamat Datang Kembali',
                  style: AppTypography.headlineL.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Masuk ke akun BlastSafe Anda untuk melanjutkan.',
                  style: AppTypography.bodyM.copyWith(
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 24),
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
                    Text(
                      'Kata Sandi',
                      style: AppTypography.labelM.copyWith(
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.authForgotPassword),
                      child: Text(
                        'Lupa Kata Sandi?',
                        style: AppTypography.labelM.copyWith(
                          color: AppColors.primaryOf(context),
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
                  style: AppTypography.bodyM.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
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
                      onPressed: () => setState(() => _obscure = !_obscure),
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
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: BlastSecondaryButton(
                        label: AppConfig.phoneOtpEnabled
                            ? 'Google'
                            : 'Lanjutkan dengan Google',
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
                    if (AppConfig.phoneOtpEnabled) ...[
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
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.of(context)
                            .pushReplacementNamed(AppRoutes.authRegister),
                        child: Text(
                          'Buat Akun',
                          style: AppTypography.labelL.copyWith(
                            color: AppColors.primaryOf(context),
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
                        color: AppColors.textSecondaryOf(context),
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
