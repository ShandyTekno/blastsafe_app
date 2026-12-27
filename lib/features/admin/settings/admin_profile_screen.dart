// lib/features/admin/settings/admin_profile_screen.dart
// Profil Administrator, Edit Profil, Ubah Kata Sandi, Pengaturan Keamanan (MFA jujur),
// Riwayat Aktivitas Admin, Pratinjau Tampilan Warga, dan Logout.

import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../app/router/app_router.dart';
import '../../../app/shells/admin_shell.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_typography.dart';
import '../../../app/theme/theme_controller.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/blast_bottom_sheet.dart';
import '../../../core/widgets/blast_design_widgets.dart';
import '../../../core/widgets/status_badges.dart';
import '../../auth/auth_controller.dart';
import '../../auth/username_availability_field.dart';
import '../../forum/forum_controller.dart';
import '../../notifications/notification_controller.dart';
import '../../profile/settings_screens.dart';
import '../management/admin_management_controller.dart';
import '../moderation/admin_moderation_controller.dart';

class AdminProfileScreen extends StatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
  bool _isLoggingOut = false;

  Future<void> _handleLogout() async {
    if (_isLoggingOut) return;
    final confirmed = await showBlastConfirmDialog(
      context: context,
      title: 'Keluar dari Akun Admin?',
      message:
          'Anda akan keluar dari Dashboard Administrator dan kembali ke Mode Tamu. Sesi, cache profil, dan hak akses admin akan dibersihkan.',
      confirmLabel: 'Ya, Keluar',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isLoggingOut = true);
    try {
      final auth = context.read<AuthController>();
      final session = auth.session;
      await context.read<NotificationController>().onLogout(session);
      if (!mounted) return;
      context.read<ForumController>().clearSessionState();
      context.read<AdminModerationController>().clearSessionState();
      context.read<AdminManagementController>().clearSessionState();
      await auth.signOut(deferNotify: true);
      AppRouter.navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.wargaRoot,
        (_) => false,
      );
      auth.notifySessionChanged();
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final themeCtrl = context.watch<ThemeController>();
    final session = auth.session;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(
        title: 'Profil Administrator',
        showBack: false,
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: AdminShell.overlayBottomClearance(context) + 24,
        ),
        children: [
          // A. Identitas Administrator (Modern Flat Header)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Row(
              children: [
                BlastAvatar(
                  name: session.displayName ?? 'Administrator',
                  imageUrl: session.avatarUrl,
                  radius: 30,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.displayName ?? 'Administrator BlastSafe',
                        style: AppTypography.titleL.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      Text(
                        '@${session.username ?? "admin"}',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const BlastBadge(
                        label: 'Administrator Berwenang',
                        backgroundColor: AppColors.primaryContainer,
                        foregroundColor: AppColors.primary,
                        icon: Icons.verified_user_outlined,
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AdminEditProfileScreen(),
                    ),
                  ),
                  child: const Text('Edit'),
                ),
              ],
            ),
          ),
          const BlastHairlineDivider(),

          // B. Akun & Keamanan
          BlastSettingsGroup(
            title: 'Akun & Keamanan',
            children: [
              BlastSettingsTile(
                icon: Icons.alternate_email_rounded,
                title: 'Informasi Akun',
                subtitle: session.email ?? '-',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.profileAccountSettings),
              ),
              BlastSettingsTile(
                icon: Icons.lock_reset_outlined,
                title: 'Ubah Kata Sandi',
                subtitle: 'Perbarui kata sandi akun administrator',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminChangePasswordScreen(),
                  ),
                ),
              ),
              BlastSettingsTile(
                icon: Icons.security_outlined,
                title: 'Keamanan Akun & MFA',
                subtitle: 'Status TOTP MFA & keamanan sesi admin',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminSecuritySettingsScreen(),
                  ),
                ),
              ),
              BlastSettingsTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privasi & Data',
                subtitle: 'Aturan visibilitas & pengelolaan data',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.profilePrivacySettings),
              ),
            ],
          ),

          // C. Preferensi Aplikasi
          BlastSettingsGroup(
            title: 'Preferensi Aplikasi',
            children: [
              BlastSettingsTile(
                icon: Icons.notifications_outlined,
                title: 'Notifikasi',
                subtitle: 'Preferensi notifikasi operasional',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.profileNotificationSettings),
              ),
              BlastSettingsTile(
                icon: themeCtrl.isDark
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
                title: 'Tampilan & Aksesibilitas',
                subtitle:
                    '${themeCtrl.preference.label} · ${themeCtrl.fontFamily.label} · ${themeCtrl.textSize.label}',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DisplayAccessibilityScreen(),
                  ),
                ),
              ),
              BlastSettingsTile(
                icon: Icons.location_on_outlined,
                title: 'Lokasi & Izin Perangkat',
                subtitle: 'Atur izin GPS, Kamera & Notifikasi di sistem',
                onTap: openAppSettings,
              ),
              BlastSettingsTile(
                icon: Icons.cleaning_services_outlined,
                title: 'Penyimpanan & Cache',
                subtitle: 'Bersihkan cache gambar & data cuaca lokal',
                onTap: () async {
                  final ok = await showBlastConfirmDialog(
                    context: context,
                    title: 'Bersihkan Cache Lokal?',
                    message:
                        'Cache gambar dan data cuaca sementara akan dihapus. Sesi admin tetap aman.',
                    confirmLabel: 'Bersihkan',
                  );
                  if (!ok || !context.mounted) return;
                  PaintingBinding.instance.imageCache.clear();
                  PaintingBinding.instance.imageCache.clearLiveImages();
                  try {
                    final prefs = await SharedPreferences.getInstance();
                    final keys = prefs
                        .getKeys()
                        .where((k) => k.startsWith('bmkg_cache_'))
                        .toList();
                    for (final k in keys) {
                      await prefs.remove(k);
                    }
                  } catch (_) {}
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Cache lokal berhasil dibersihkan.'),
                    ),
                  );
                },
              ),
            ],
          ),

          // D. Administrasi
          BlastSettingsGroup(
            title: 'Administrasi',
            children: [
              BlastSettingsTile(
                icon: Icons.history_rounded,
                title: 'Riwayat Aktivitas Administrator',
                subtitle: 'Audit perubahan status, moderasi, dan CRUD',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminActivityHistoryScreen(),
                  ),
                ),
              ),
              BlastSettingsTile(
                icon: Icons.visibility_outlined,
                title: 'Pratinjau Tampilan Warga',
                subtitle: 'Lihat aplikasi dari sudut pandang masyarakat',
                onTap: () {
                  auth.enterAdminWargaPreview();
                  Navigator.of(context).pushNamedAndRemoveUntil(
                    AppRoutes.wargaRoot,
                    (_) => false,
                  );
                },
              ),
              BlastSettingsTile(
                icon: Icons.admin_panel_settings_outlined,
                title: 'Informasi Hak Akses Admin',
                subtitle: 'Role dikelola server-side melalui RLS & MFA',
                onTap: () => showBlastBottomSheet<void>(
                  context: context,
                  builder: (ctx) => Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hak Akses Administrator',
                          style: AppTypography.titleL.copyWith(
                            color: AppColors.textPrimaryOf(ctx),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Hak akses administrator ditentukan oleh tabel user_roles di Supabase dan diverifikasi oleh fungsi is_active_admin() beserta Row-Level Security.\n\n'
                          'Pengguna tidak dapat menaikkan perannya sendiri dari aplikasi.',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.textSecondaryOf(ctx),
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),

          // E. Bantuan & Informasi
          BlastSettingsGroup(
            title: 'Bantuan & Informasi',
            children: [
              BlastSettingsTile(
                icon: Icons.menu_book_outlined,
                title: 'Panduan Administrator',
                subtitle: 'Alur moderasi, status wilayah & lokasi evakuasi',
                onTap: () => showBlastBottomSheet<void>(
                  context: context,
                  builder: (ctx) => Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Panduan Singkat Administrator',
                          style: AppTypography.titleL.copyWith(
                            color: AppColors.textPrimaryOf(ctx),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '• Status Normal & Waspada kecamatan mengikuti data resmi BMKG secara otomatis.\n'
                          '• Gunakan status Siaga atau Darurat hanya saat kondisi lapangan terkonfirmasi.\n'
                          '• Publikasi AI dan Verifikasi Admin adalah dua tindakan terpisah.\n'
                          '• Aktifkan Lokasi Evakuasi hanya jika sudah terkonfirmasi operasional.',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.textSecondaryOf(ctx),
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              BlastSettingsTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Kebijakan Privasi',
                subtitle: 'Perlindungan lokasi, media & data akun',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.profilePrivacySettings),
              ),
              BlastSettingsTile(
                icon: Icons.info_outline_rounded,
                title: 'Tentang BlastSafe',
                subtitle: 'Versi 2.0.0+3 · Bandar Lampung',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AboutBlastSafeScreen(),
                  ),
                ),
              ),
            ],
          ),

          // F. Keluar dari Akun
          const SizedBox(height: 8),
          BlastSettingsTile(
            icon: Icons.logout_rounded,
            iconColor: AppColors.statusBahaya,
            title: (_isLoggingOut || auth.isLoading)
                ? 'Keluar...'
                : 'Keluar dari Akun Admin',
            titleColor: AppColors.statusBahaya,
            onTap: (_isLoggingOut || auth.isLoading) ? null : _handleLogout,
          ),
          const BlastHairlineDivider(),
        ],
      ),
    );
  }
}

class AdminEditProfileScreen extends StatefulWidget {
  const AdminEditProfileScreen({super.key});

  @override
  State<AdminEditProfileScreen> createState() => _AdminEditProfileScreenState();
}

class _AdminEditProfileScreenState extends State<AdminEditProfileScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _usernameCtrl;
  final ImagePicker _picker = ImagePicker();
  File? _pickedAvatar;
  String? _existingAvatarUrl;
  String? _externalAvatarUrl;
  bool _removeAvatar = false;
  bool _usernameValidAndAvailable = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final session = context.read<AuthController>().session;
    _nameCtrl = TextEditingController(text: session.displayName ?? '');
    _usernameCtrl = TextEditingController(text: session.username ?? '');
    _existingAvatarUrl = session.avatarUrl;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 78,
        maxWidth: 800,
        maxHeight: 800,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _pickedAvatar = File(picked.path);
        _externalAvatarUrl = null;
        _removeAvatar = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memilih foto profil: $e')),
      );
    }
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().length < 2 ||
        _usernameCtrl.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama dan username wajib diisi dengan benar.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    final res = await context.read<AuthController>().updateProfile(
          displayName: _nameCtrl.text.trim(),
          username: _usernameCtrl.text.trim(),
          avatarFile: _pickedAvatar,
          externalAvatarUrl: _externalAvatarUrl,
          removeAvatar: _removeAvatar,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.success
              ? 'Profil administrator diperbarui.'
              : (res.errorMessage ?? 'Gagal memperbarui profil.'),
        ),
      ),
    );
    if (res.success) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final googlePhoto = auth.session.googleAvatarUrl;
    final previewRemoteUrl = _externalAvatarUrl ?? _existingAvatarUrl;
    final hasAvatar = _pickedAvatar != null ||
        (!_removeAvatar &&
            previewRemoteUrl != null &&
            previewRemoteUrl.startsWith('http'));

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Edit Profil Admin')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: CircleAvatar(
              radius: 44,
              backgroundColor: AppColors.primaryContainer,
              backgroundImage: _pickedAvatar != null
                  ? FileImage(_pickedAvatar!) as ImageProvider
                  : (!_removeAvatar &&
                          previewRemoteUrl != null &&
                          previewRemoteUrl.startsWith('http'))
                      ? CachedNetworkImageProvider(previewRemoteUrl)
                      : null,
              child: !hasAvatar
                  ? const Icon(
                      Icons.admin_panel_settings_rounded,
                      size: 40,
                      color: AppColors.primary,
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed:
                    _saving ? null : () => _pickAvatar(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined, size: 16),
                label: const Text('Kamera'),
              ),
              OutlinedButton.icon(
                onPressed:
                    _saving ? null : () => _pickAvatar(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined, size: 16),
                label: const Text('Galeri'),
              ),
              if (googlePhoto != null)
                OutlinedButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            _pickedAvatar = null;
                            _externalAvatarUrl = googlePhoto;
                            _removeAvatar = false;
                          }),
                  icon: const Icon(Icons.g_mobiledata_rounded, size: 18),
                  label: const Text('Gunakan Foto Google'),
                ),
              if (hasAvatar)
                TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            _pickedAvatar = null;
                            _externalAvatarUrl = null;
                            _removeAvatar = true;
                          }),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 16,
                    color: AppColors.statusBahaya,
                  ),
                  label: const Text(
                    'Hapus',
                    style: TextStyle(color: AppColors.statusBahaya),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Nama Tampilan'),
          ),
          const SizedBox(height: 12),
          UsernameAvailabilityField(
            controller: _usernameCtrl,
            currentUsername: auth.session.username,
            enabled: !_saving,
            onValidityChanged: (ok) {
              if (_usernameValidAndAvailable != ok) {
                setState(() => _usernameValidAndAvailable = ok);
              }
            },
          ),
          const SizedBox(height: 20),
          BlastPrimaryButton(
            label: 'Simpan Profil',
            isLoading: _saving,
            onPressed: _usernameValidAndAvailable ? _save : null,
          ),
        ],
      ),
    );
  }
}

class AdminChangePasswordScreen extends StatefulWidget {
  const AdminChangePasswordScreen({super.key});

  @override
  State<AdminChangePasswordScreen> createState() =>
      _AdminChangePasswordScreenState();
}

class _AdminChangePasswordScreenState extends State<AdminChangePasswordScreen> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final p1 = _passCtrl.text;
    final p2 = _confirmCtrl.text;
    if (p1.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kata sandi minimal 8 karakter.')),
      );
      return;
    }
    if (p1 != p2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konfirmasi kata sandi tidak cocok.')),
      );
      return;
    }
    setState(() => _saving = true);
    final res = await context.read<AuthController>().updatePassword(p1);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.success
              ? 'Kata sandi berhasil diperbarui.'
              : (res.errorMessage ?? 'Gagal memperbarui kata sandi.'),
        ),
      ),
    );
    if (res.success) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Ubah Kata Sandi Admin')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _passCtrl,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Kata Sandi Baru'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Konfirmasi Kata Sandi Baru',
            ),
          ),
          const SizedBox(height: 20),
          BlastPrimaryButton(
            label: 'Simpan Kata Sandi',
            isLoading: _saving,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class AdminSecuritySettingsScreen extends StatefulWidget {
  const AdminSecuritySettingsScreen({super.key});

  @override
  State<AdminSecuritySettingsScreen> createState() =>
      _AdminSecuritySettingsScreenState();
}

class _AdminSecuritySettingsScreenState
    extends State<AdminSecuritySettingsScreen> {
  bool _loadingMfa = false;
  bool _hasVerifiedTotp = false;
  String? _totpFactorId;
  String? _aalLabel;
  String? _mfaError;

  @override
  void initState() {
    super.initState();
    _loadMfaStatus();
  }

  Future<void> _loadMfaStatus() async {
    try {
      final auth = Supabase.instance.client.auth;
      if (auth.currentUser == null) return;
      setState(() {
        _loadingMfa = true;
        _mfaError = null;
      });
      final factors = await auth.mfa.listFactors();
      final verified = factors.totp
          .where((f) => f.status == FactorStatus.verified)
          .toList();
      final aal = auth.mfa.getAuthenticatorAssuranceLevel();
      if (!mounted) return;
      setState(() {
        _hasVerifiedTotp = verified.isNotEmpty;
        _totpFactorId = verified.isNotEmpty ? verified.first.id : null;
        _aalLabel = aal.currentLevel?.name;
        _loadingMfa = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMfa = false);
    }
  }

  Future<void> _enrollTotp() async {
    try {
      final auth = Supabase.instance.client.auth;
      final enrollResp = await auth.mfa.enroll(
        factorType: FactorType.totp,
        issuer: 'BlastSafe',
      );
      if (!mounted) return;
      final secret = enrollResp.totp?.secret ?? '';
      final codeCtrl = TextEditingController();
      String? err;
      bool verifying = false;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (dCtx, setDState) => AlertDialog(
            title: const Text('Aktifkan TOTP MFA'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '1. Salin secret key ini ke aplikasi Authenticator (Google Authenticator / Authy):',
                    style: AppTypography.bodyS,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    secret,
                    style: AppTypography.titleS,
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: secret));
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Salin Secret'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: codeCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Masukkan 6 digit kode OTP',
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
                          await auth.mfa.challengeAndVerify(
                            factorId: enrollResp.id,
                            code: codeCtrl.text.trim(),
                          );
                          if (!dCtx.mounted) return;
                          Navigator.of(dCtx).pop();
                          await _loadMfaStatus();
                        } catch (_) {
                          setDState(() {
                            verifying = false;
                            err = 'Kode OTP tidak valid. Coba lagi.';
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
    } catch (_) {
      if (!mounted) return;
      setState(() => _mfaError = 'Gagal memulai pendaftaran TOTP MFA.');
    }
  }

  Future<void> _unenrollTotp() async {
    final fid = _totpFactorId;
    if (fid == null) return;
    try {
      await Supabase.instance.client.auth.mfa.unenroll(fid);
      await _loadMfaStatus();
    } catch (_) {
      if (!mounted) return;
      setState(() => _mfaError = 'Gagal menonaktifkan MFA.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AuthController>().session;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Pengaturan Keamanan')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Autentikasi Dua Faktor (MFA / 2FA)',
                    style: AppTypography.titleL),
                const SizedBox(height: 8),
                BlastBadge(
                  label: _hasVerifiedTotp
                      ? 'Aktif (TOTP Terverifikasi)'
                      : 'Belum Dikonfigurasi',
                  backgroundColor: _hasVerifiedTotp
                      ? AppColors.amanSoft
                      : AppColors.waspadaSoft,
                  foregroundColor: _hasVerifiedTotp
                      ? AppColors.amanText
                      : AppColors.statusWaspada,
                  icon: _hasVerifiedTotp
                      ? Icons.verified_user_rounded
                      : Icons.info_outline_rounded,
                ),
                const SizedBox(height: 10),
                Text(
                  _hasVerifiedTotp
                      ? 'TOTP MFA aktif pada akun ini (tingkat sesi: ${_aalLabel ?? "aal2"}). Kebijakan database mewajibkan verifikasi TOTP untuk seluruh tindakan administrator.'
                      : 'MFA/2FA belum dikonfigurasi pada proyek Supabase saat ini. Jangan menganggap fitur MFA aktif sebelum TOTP/MFA diaktifkan di dashboard autentikasi Supabase.',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.onSurfaceSecondary,
                  ),
                ),
                if (_mfaError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _mfaError!,
                    style: AppTypography.bodyS
                        .copyWith(color: AppColors.statusBahaya),
                  ),
                ],
                const SizedBox(height: 12),
                if (!_loadingMfa)
                  _hasVerifiedTotp
                      ? OutlinedButton.icon(
                          onPressed: _unenrollTotp,
                          icon: const Icon(Icons.link_off_rounded),
                          label: const Text('Nonaktifkan TOTP MFA'),
                        )
                      : FilledButton.icon(
                          onPressed: _enrollTotp,
                          icon: const Icon(Icons.qr_code_2_rounded),
                          label: const Text('Aktifkan TOTP MFA'),
                        ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sesi, Otorisasi & Pemulihan Admin',
                    style: AppTypography.titleL),
                const SizedBox(height: 8),
                Text(
                  'Email Terverifikasi: ${session.emailVerified ? "Ya" : "Belum"}\n'
                  'Role Server: Administrator\n'
                  'Proteksi: Row Level Security (RLS) + Conditional MFA aal2\n'
                  'Pemulihan MFA: Jika perangkat Authenticator hilang, reset faktor TOTP melalui Supabase Dashboard > Authentication > Users > MFA Factors.',
                  style: AppTypography.bodyS,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AdminActivityHistoryScreen extends StatelessWidget {
  const AdminActivityHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final mgmt = context.watch<AdminManagementController>();
    final mod = context.watch<AdminModerationController>();

    final entries = [
      ...mgmt.auditLogs.map(
        (l) => (
          title: '${l.action} · ${l.targetId}',
          reason: l.reason,
          actor: l.actorName,
          time: l.createdAt,
        ),
      ),
      ...mod.history.map(
        (h) => (
          title: '${h.action} · ${h.reportId}',
          reason: h.reason,
          actor: h.actorName,
          time: h.createdAt,
        ),
      ),
    ]..sort((a, b) => b.time.compareTo(a.time));

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Riwayat Aktivitas Admin')),
      body: entries.isEmpty
          ? const Center(
              child: Text('Belum ada aktivitas administrator yang tercatat.'),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, idx) {
                final e = entries[idx];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        style: AppTypography.bodyM.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(e.reason, style: AppTypography.bodyS),
                      const SizedBox(height: 6),
                      Text(
                        '${e.actor} · ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(e.time.toUtc().add(const Duration(hours: 7)))} WIB',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.onSurfaceSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _ProfileActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ProfileActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtleOf(context),
            borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
            border: Border.all(color: AppColors.hairlineOf(context)),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primaryOf(context)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.bodyL.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMutedOf(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
