// lib/features/profile/settings_screens.dart
// Implementasi Meta Settings-inspired Pengaturan, Pengaturan Akun, Notifikasi
// (radius tetap 5 km), Tampilan (Mode Terang/Gelap mandiri), dan Privasi & Izin.

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/theme_controller.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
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
                icon: themeCtrl.isDark
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
                title: 'Tampilan',
                subtitle: themeCtrl.preference.label,
                trailing: Switch(
                  value: themeCtrl.isDark,
                  onChanged: (v) => themeCtrl.toggleDarkMode(v),
                ),
                onTap: () => themeCtrl.toggleDarkMode(!themeCtrl.isDark),
              ),
              BlastSettingsTile(
                icon: Icons.location_on_outlined,
                title: 'Lokasi & Izin Perangkat',
                subtitle: 'Atur izin GPS, Kamera & Notifikasi di sistem',
                onTap: openAppSettings,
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
              const BlastSettingsTile(
                icon: Icons.info_outline_rounded,
                title: 'Tentang BlastSafe',
                subtitle: 'BlastSafe 2.0 · Bandar Lampung',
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
  bool _officialAlerts = true;
  bool _nearbyIncidents = true;
  bool _socialActivity = true;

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
                  'Push notification latar belakang (FCM) belum dikonfigurasi. Notifikasi saat ini berjalan melalui inbox in-app dan notifikasi lokal saat aplikasi aktif.',
                  style: AppTypography.bodyS.copyWith(color: AppColors.infoText),
                ),
              ),
            ),
          SwitchListTile(
            value: _officialAlerts,
            onChanged: (v) => setState(() => _officialAlerts = v),
            title: Text(
              'Peringatan Resmi & Status Banjir',
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            subtitle: Text(
              'Pengumuman admin dan perubahan status kecamatan',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 16),
          SwitchListTile(
            value: _nearbyIncidents,
            onChanged: (v) => setState(() => _nearbyIncidents = v),
            title: Text(
              'Kejadian Sekitar',
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            subtitle: Text(
              AppConfig.pushFcmEnabled
                  ? 'Laporan publik dalam radius tetap ${AppConfig.nearbyNotificationRadiusKm.toInt()} km dari lokasi GPS Anda'
                  : 'Radius tetap ${AppConfig.nearbyNotificationRadiusKm.toInt()} km (notifikasi push latar belakang belum aktif)',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 16),
          SwitchListTile(
            value: _socialActivity,
            onChanged: (v) => setState(() => _socialActivity = v),
            title: Text(
              'Aktivitas & Moderasi',
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            subtitle: Text(
              'Suka, komentar, balasan, dan hasil pemeriksaan laporan Anda',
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
