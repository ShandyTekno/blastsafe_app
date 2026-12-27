// lib/features/profile/settings_screens.dart
// Implementasi Meta Settings-inspired Pengaturan, Pengaturan Akun, Notifikasi
// (radius tetap 5 km), Tampilan (Mode Terang/Gelap mandiri), dan Privasi & Izin.

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/theme_controller.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/blast_brand_logo.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/status_badges.dart';
import '../admin/management/admin_management_controller.dart';
import '../admin/moderation/admin_moderation_controller.dart';
import '../auth/auth_controller.dart';
import '../forum/forum_controller.dart';
import '../notifications/notification_controller.dart';

/// Pusat Pengaturan bergaya Meta Settings (flat, terkelompok, tanpa card bertumpuk).
class SettingsHubScreen extends StatelessWidget {
  const SettingsHubScreen({super.key});

  void _showThemePicker(BuildContext context, ThemeController themeCtrl) {
    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pilih Tampilan',
              style: AppTypography.titleL.copyWith(
                color: AppColors.textPrimaryOf(ctx),
              ),
            ),
            const SizedBox(height: 8),
            ...BlastThemePreference.values.map((pref) {
              return RadioListTile<BlastThemePreference>(
                value: pref,
                groupValue: themeCtrl.preference,
                title: Text(pref.label),
                onChanged: (val) {
                  if (val != null) {
                    themeCtrl.setPreference(val);
                  }
                  Navigator.of(ctx).pop();
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final themeCtrl = context.watch<ThemeController>();
    final session = auth.session;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Pengaturan'),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          BlastSettingsGroup(
            title: 'Akun & Informasi Pribadi',
            children: [
              BlastSettingsTile(
                icon: Icons.person_outline_rounded,
                title: 'Edit Profil & Foto',
                subtitle: '@${session.username ?? 'warga'}',
                onTap: () =>
                    Navigator.of(context).pushNamed(AppRoutes.profileEdit),
              ),
              BlastSettingsTile(
                icon: Icons.manage_accounts_outlined,
                title: 'Informasi Akun',
                subtitle: session.email ?? 'Kelola email & penghapusan akun',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.profileAccountSettings),
              ),
            ],
          ),
          BlastSettingsGroup(
            title: 'Keamanan & Privasi',
            children: [
              BlastSettingsTile(
                icon: Icons.lock_reset_rounded,
                title: 'Ubah Kata Sandi',
                subtitle: 'Atur ulang kata sandi akun Anda',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.authResetPassword),
              ),
              BlastSettingsTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privasi & Data Pribadi',
                subtitle: 'Aturan visibilitas data & izin aplikasi',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.profilePrivacySettings),
              ),
            ],
          ),
          BlastSettingsGroup(
            title: 'Preferensi',
            children: [
              BlastSettingsTile(
                icon: Icons.notifications_outlined,
                title: 'Notifikasi',
                subtitle: 'Peringatan resmi, kejadian 5 km & aktivitas',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.profileNotificationSettings),
              ),
              BlastSettingsTile(
                icon: themeCtrl.preference == BlastThemePreference.system
                    ? Icons.brightness_auto_outlined
                    : (themeCtrl.isDark
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined),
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
                subtitle: 'Bersihkan cache gambar & prakiraan cuaca lokal',
                onTap: () async {
                  final ok = await showBlastConfirmDialog(
                    context: context,
                    title: 'Bersihkan Cache Lokal?',
                    message:
                        'Cache gambar dan data cuaca sementara akan dihapus. Akun dan laporan Anda tetap aman.',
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
          BlastSettingsGroup(
            title: 'Bantuan & Informasi Aplikasi',
            children: [
              BlastSettingsTile(
                icon: Icons.menu_book_outlined,
                title: 'Panduan Mitigasi Banjir',
                subtitle: 'Langkah sebelum, saat, dan setelah banjir',
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.guides),
              ),
              BlastSettingsTile(
                icon: Icons.help_outline_rounded,
                title: 'Bantuan & Masukan',
                subtitle: 'Cara penggunaan & informasi proyek resmi',
                onTap: () => showBlastBottomSheet<void>(
                  context: context,
                  builder: (ctx) => Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bantuan & Masukan',
                          style: AppTypography.titleL.copyWith(
                            color: AppColors.textPrimaryOf(ctx),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'BlastSafe dikembangkan untuk pemantauan kondisi banjir, akses jalan, shelter evakuasi, dan CCTV publik Kota Bandar Lampung.\n\n'
                          '• Gunakan menu Forum untuk melaporkan genangan atau gangguan jalan dengan foto/video langsung.\n'
                          '• Gunakan menu Darurat untuk menghubungi instansi resmi atau membuka kanal SP4N-LAPOR!.\n'
                          '• Untuk kondisi darurat mendesak, segera hubungi Call Center 112/117 atau BPBD setempat.',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.textSecondaryOf(ctx),
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 14),
                        BlastPrimaryButton(
                          label: 'Buka Panduan Banjir',
                          icon: Icons.menu_book_outlined,
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            Navigator.of(context).pushNamed(AppRoutes.guides);
                          },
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
          if (!session.isGuest) ...[
            const SizedBox(height: 12),
            BlastSettingsTile(
              icon: Icons.logout_rounded,
              iconColor: AppColors.statusBahaya,
              title: 'Keluar dari Akun',
              titleColor: AppColors.statusBahaya,
              onTap: () async {
                final ok = await showBlastConfirmDialog(
                  context: context,
                  title: 'Keluar dari Akun?',
                  message:
                      'Anda akan kembali ke Mode Tamu. Informasi publik, peta, panduan, dan kontak darurat tetap dapat diakses.',
                  confirmLabel: 'Keluar',
                  isDestructive: true,
                );
                if (!ok || !context.mounted) return;
                await context.read<NotificationController>().onLogout(session);
                if (!context.mounted) return;
                context.read<ForumController>().clearSessionState();
                context.read<AdminModerationController>().clearSessionState();
                context.read<AdminManagementController>().clearSessionState();
                await auth.signOut(deferNotify: true);
                AppRouter.navigatorKey.currentState?.pushNamedAndRemoveUntil(
                  AppRoutes.wargaRoot,
                  (_) => false,
                );
                auth.notifySessionChanged();
              },
            ),
            const BlastHairlineDivider(),
          ],
        ],
      ),
    );
  }
}

class AccountSettingsScreen extends StatelessWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final session = auth.session;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Pengaturan Akun'),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Email Terdaftar',
                  style: AppTypography.labelM.copyWith(
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  session.email ?? 'Belum ada email tertaut',
                  style: AppTypography.bodyL.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 10),
                BlastBadge(
                  label: session.emailVerified
                      ? 'Email Terverifikasi'
                      : 'Email Belum Terverifikasi',
                  backgroundColor: session.emailVerified
                      ? AppColors.amanSoft
                      : AppColors.waspadaSoft,
                  foregroundColor: session.emailVerified
                      ? AppColors.amanText
                      : AppColors.waspadaText,
                  icon: session.emailVerified
                      ? Icons.check_circle_outline_rounded
                      : Icons.mark_email_unread_outlined,
                ),
              ],
            ),
          ),
          const BlastHairlineDivider(),
          BlastSettingsGroup(
            title: 'Keamanan Akun',
            children: [
              BlastSettingsTile(
                icon: Icons.lock_reset_rounded,
                title: 'Ubah Kata Sandi',
                onTap: () => Navigator.of(context)
                    .pushNamed(AppRoutes.authResetPassword),
              ),
              BlastSettingsTile(
                icon: Icons.delete_forever_outlined,
                iconColor: AppColors.statusBahaya,
                title: 'Hapus Akun',
                titleColor: AppColors.statusBahaya,
                subtitle: 'Hapus permanen akun, profil, laporan, & media Anda',
                onTap: () => _showDeleteAccountDialog(context, session.email),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showDeleteAccountDialog(
    BuildContext context,
    String? userEmail,
  ) async {
    final confirmCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool submitting = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Hapus Akun Permanen?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tindakan ini akan menghapus permanen akun, profil, laporan, komentar, dan media Anda dari server. Data tidak dapat dipulihkan.',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textSecondaryOf(ctx),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ketik HAPUS AKUN untuk konfirmasi',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (userEmail != null) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Kata sandi saat ini (kosongkan jika login Google)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.statusBahaya,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.statusBahaya,
              ),
              onPressed: submitting
                  ? null
                  : () async {
                      if (confirmCtrl.text.trim() != 'HAPUS AKUN') {
                        setDialogState(() {
                          errorMsg = 'Ketik HAPUS AKUN secara persis.';
                        });
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        errorMsg = null;
                      });
                      final res = await context
                          .read<AuthController>()
                          .deleteOwnAccount(
                            confirmText: confirmCtrl.text.trim(),
                            currentPassword: passCtrl.text.trim().isEmpty
                                ? null
                                : passCtrl.text,
                          );
                      if (!ctx.mounted) return;
                      if (res.success) {
                        Navigator.of(ctx).pop();
                        AppRouter.navigatorKey.currentState
                            ?.pushNamedAndRemoveUntil(
                          AppRoutes.wargaRoot,
                          (_) => false,
                        );
                      } else {
                        setDialogState(() {
                          submitting = false;
                          errorMsg = res.errorMessage ??
                              'Penghapusan akun gagal diproses.';
                        });
                      }
                    },
              child: Text(submitting ? 'Menghapus...' : 'Hapus Permanen'),
            ),
          ],
        ),
      ),
    );
    confirmCtrl.dispose();
    passCtrl.dispose();
  }
}

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  static const _kPrefPrefix = 'blastsafe_notif_pref_';

  bool _floodAlerts = true;
  bool _nearbyIncidents = true;
  bool _officialAnnouncements = true;
  bool _reportActivity = true;
  bool _forumInteractions = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _floodAlerts = prefs.getBool('${_kPrefPrefix}flood_alerts') ?? true;
      _nearbyIncidents =
          prefs.getBool('${_kPrefPrefix}nearby_incidents') ?? true;
      _officialAnnouncements =
          prefs.getBool('${_kPrefPrefix}official_announcements') ?? true;
      _reportActivity =
          prefs.getBool('${_kPrefPrefix}report_activity') ?? true;
      _forumInteractions =
          prefs.getBool('${_kPrefPrefix}forum_interactions') ?? true;
    });
  }

  Future<void> _savePreference(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_kPrefPrefix$key', value);
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid != null && uid.isNotEmpty) {
        await client.from('user_notification_preferences').upsert({
          'user_id': uid,
          'official_alerts': _floodAlerts || _officialAnnouncements,
          'flood_alerts': _floodAlerts,
          'nearby_incidents': _nearbyIncidents,
          'official_announcements': _officialAnnouncements,
          'report_activity': _reportActivity,
          'forum_interactions': _forumInteractions,
          'social_activity': _reportActivity || _forumInteractions,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Pengaturan Notifikasi'),
      body: ListView(
        children: [
          if (!AppConfig.pushFcmEnabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.infoSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Push notification latar belakang (FCM) belum diaktifkan di konfigurasi server. Preferensi Anda tetap disimpan untuk inbox in-app dan kesiapan FCM.',
                  style: AppTypography.bodyS.copyWith(color: AppColors.infoText),
                ),
              ),
            ),
          SwitchListTile(
            value: _floodAlerts,
            onChanged: (v) {
              setState(() => _floodAlerts = v);
              _savePreference('flood_alerts', v);
            },
            title: Text(
              'Peringatan Banjir',
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            subtitle: Text(
              'Peringatan resmi banjir dan perubahan status siaga wilayah',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 16),
          SwitchListTile(
            value: _nearbyIncidents,
            onChanged: (v) {
              setState(() => _nearbyIncidents = v);
              _savePreference('nearby_incidents', v);
            },
            title: Text(
              'Kejadian Sekitar',
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            subtitle: Text(
              'Laporan publik dalam radius tetap ${AppConfig.nearbyNotificationRadiusKm.toInt()} km dari lokasi GPS Anda',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 16),
          SwitchListTile(
            value: _officialAnnouncements,
            onChanged: (v) {
              setState(() => _officialAnnouncements = v);
              _savePreference('official_announcements', v);
            },
            title: Text(
              'Pengumuman Resmi',
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            subtitle: Text(
              'Informasi resmi dari pengelola wilayah & BPBD',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 16),
          SwitchListTile(
            value: _reportActivity,
            onChanged: (v) {
              setState(() => _reportActivity = v);
              _savePreference('report_activity', v);
            },
            title: Text(
              'Aktivitas Laporan',
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            subtitle: Text(
              'Status moderasi, publikasi, dan verifikasi resmi laporan Anda',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 16),
          SwitchListTile(
            value: _forumInteractions,
            onChanged: (v) {
              setState(() => _forumInteractions = v);
              _savePreference('forum_interactions', v);
            },
            title: Text(
              'Interaksi Forum',
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            subtitle: Text(
              'Komentar, balasan, dan suka pada laporan Anda',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ),
          const BlastHairlineDivider(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.radar_rounded,
                  color: AppColors.primaryOf(context),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Radius Kejadian Sekitar',
                        style: AppTypography.titleS.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      Text(
                        'Ditetapkan tetap sebesar ${AppConfig.nearbyNotificationRadiusKm.toInt()} km agar peringatan tetap relevan dan tidak memicu spam.',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                BlastBadge(
                  label: '${AppConfig.nearbyNotificationRadiusKm.toInt()} km',
                  backgroundColor: AppColors.primaryContainer,
                  foregroundColor: AppColors.onPrimaryContainer,
                ),
              ],
            ),
          ),
          const BlastHairlineDivider(),
        ],
      ),
    );
  }
}

class PrivacySettingsScreen extends StatelessWidget {
  const PrivacySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Pengaturan Privasi & Izin'),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Prinsip Privasi BlastSafe',
                  style: AppTypography.titleS.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '• Email, nomor HP, laporan tersimpan, dan laporan belum dipublikasikan tidak pernah ditampilkan ke publik.\n'
                  '• Lokasi GPS hanya digunakan saat Anda mengizinkan dan tidak pernah dibagikan tanpa persetujuan eksplisit.\n'
                  '• Anda dapat mengatur izin Lokasi, Kamera, dan Notifikasi kapan saja melalui pengaturan perangkat.',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textSecondaryOf(context),
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
          const BlastHairlineDivider(),
          BlastSettingsTile(
            icon: Icons.app_settings_alt_outlined,
            iconColor: AppColors.primaryOf(context),
            title: 'Buka Pengaturan Izin Perangkat',
            subtitle: 'Kelola izin Lokasi (GPS), Kamera, dan Notifikasi',
            onTap: openAppSettings,
          ),
          const BlastHairlineDivider(),
        ],
      ),
    );
  }
}

class AboutBlastSafeScreen extends StatelessWidget {
  const AboutBlastSafeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Tentang BlastSafe'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Column(
              children: [
                const BlastBrandLogo(size: 72),
                const SizedBox(height: 12),
                Text(
                  'BlastSafe',
                  style: AppTypography.headlineM.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Versi 2.0.0+3 · Bandar Lampung',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _aboutBlock(
            context,
            'Deskripsi Aplikasi',
            'BlastSafe adalah aplikasi informasi kebencanaan, pemantauan kondisi banjir, akses jalan, shelter evakuasi, CCTV publik, dan kesiapsiagaan warga untuk wilayah Kota Bandar Lampung.',
          ),
          _aboutBlock(
            context,
            'Sumber Data & Atribusi',
            '• Prakiraan cuaca resmi: BMKG (api.bmkg.go.id)\n'
                '• Peluang hujan & prakiraan 3 hari: Open-Meteo (paket nonkomersial)\n'
                '• Peta & rute: OpenStreetMap & OpenRouteService\n'
                '• Direktori CCTV jalan: Portal Seribu Wajah Diskominfo Bandar Lampung',
          ),
          _aboutBlock(
            context,
            'Teknologi',
            'Dibangun menggunakan Flutter, Supabase (Auth, Postgres RLS, Storage, Edge Functions), dan Firebase Cloud Messaging.',
          ),
          _aboutBlock(
            context,
            'Privasi & Keterbatasan Aplikasi',
            '• BlastSafe tidak mengirim tim penyelamat atau meneruskan pengaduan pemerintah secara otomatis.\n'
                '• Laporan warga dipisahkan secara tegas dari status wilayah resmi Admin dan prakiraan BMKG.\n'
                '• Ketersediaan fitur tertentu bergantung pada koneksi internet, izin GPS, dan status layanan penyedia eksternal.',
          ),
        ],
      ),
    );
  }

  Widget _aboutBlock(BuildContext context, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.titleS.copyWith(
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: AppTypography.bodyS.copyWith(
              color: AppColors.textSecondaryOf(context),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class DisplayAccessibilityScreen extends StatelessWidget {
  const DisplayAccessibilityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeCtrl = context.watch<ThemeController>();
    final fontFamily = themeCtrl.fontFamily.fontFamily;
    final previewScale = themeCtrl.textScaleFactor;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Tampilan & Aksesibilitas'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // ── PRATINJAU LANGSUNG ───────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevatedOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.hairlineOf(context)),
            ),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(previewScale),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const BlastBadge(
                        label: 'PRATINJAU',
                        backgroundColor: AppColors.primaryContainer,
                        foregroundColor: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${themeCtrl.fontFamily.label} · ${themeCtrl.textSize.label}',
                          style: AppTypography.bodyS.copyWith(
                            fontFamily: fontFamily,
                            color: AppColors.textSecondaryOf(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Peringatan Kesiapsiagaan Banjir',
                    style: AppTypography.titleM.copyWith(
                      fontFamily: fontFamily,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Pantau kondisi genangan, akses jalan, dan lokasi evakuasi resmi di Bandar Lampung dengan jelas.',
                    style: AppTypography.bodyS.copyWith(
                      fontFamily: fontFamily,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // ── PILIHAN TEMA ─────────────────────────────────────────────────
          Text(
            'Tema Aplikasi',
            style: AppTypography.titleS.copyWith(
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 8),
          ...BlastThemePreference.values.map((pref) {
            return RadioListTile<BlastThemePreference>(
              contentPadding: EdgeInsets.zero,
              value: pref,
              groupValue: themeCtrl.preference,
              title: Text(pref.label),
              onChanged: (val) {
                if (val != null) themeCtrl.setPreference(val);
              },
            );
          }),
          const BlastHairlineDivider(),
          const SizedBox(height: 16),

          // ── PILIHAN JENIS FONT ───────────────────────────────────────────
          Text(
            'Jenis Font',
            style: AppTypography.titleS.copyWith(
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Menggunakan aset lokal & font sistem tanpa unduhan ulang.',
            style: AppTypography.bodyS.copyWith(
              color: AppColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 8),
          ...BlastFontFamilyPreference.values.map((f) {
            return RadioListTile<BlastFontFamilyPreference>(
              contentPadding: EdgeInsets.zero,
              value: f,
              groupValue: themeCtrl.fontFamily,
              title: Text(
                f == BlastFontFamilyPreference.plusJakartaSans
                    ? '${f.label} (Default)'
                    : f.label,
                style: TextStyle(fontFamily: f.fontFamily),
              ),
              onChanged: (val) {
                if (val != null) themeCtrl.setFontFamily(val);
              },
            );
          }),
          const BlastHairlineDivider(),
          const SizedBox(height: 16),

          // ── PILIHAN UKURAN TEKS ──────────────────────────────────────────
          Text(
            'Ukuran Teks',
            style: AppTypography.titleS.copyWith(
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: BlastTextSizePreference.values.map((sz) {
              final selected = themeCtrl.textSize == sz;
              return ChoiceChip(
                label: Text(sz.label),
                selected: selected,
                onSelected: (_) => themeCtrl.setTextSize(sz),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),

          // ── KEMBALIKAN KE PENGATURAN DEFAULT ─────────────────────────────
          BlastSecondaryButton(
            label: 'Kembalikan ke Pengaturan Default',
            icon: Icons.restart_alt_rounded,
            onPressed: () async {
              await themeCtrl.resetToDefaults();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Tampilan dikembalikan ke default (Mode Terang, Plus Jakarta Sans, Standar).',
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
