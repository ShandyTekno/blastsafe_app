// lib/features/profile/settings_screens.dart
// Implementasi b4_pengaturan_akun, b4_pengaturan_notifikasi (radius tetap 5 km),
// dan b4_pengaturan_privasi.

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/status_badges.dart';
import '../auth/auth_controller.dart';

class AccountSettingsScreen extends StatelessWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final session = auth.session;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Pengaturan Akun'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          BlastCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Informasi Akun', style: AppTypography.titleS),
                const SizedBox(height: 10),
                Text(
                  session.email ?? 'Belum ada email tertaut',
                  style: AppTypography.bodyM,
                ),
                const SizedBox(height: 8),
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
          const SizedBox(height: 14),
          BlastCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.lock_reset_rounded,
                    color: AppColors.primary,
                  ),
                  title: const Text('Ubah Kata Sandi', style: AppTypography.titleS),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context)
                      .pushNamed(AppRoutes.authResetPassword),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.delete_forever_outlined,
                    color: AppColors.statusBahaya,
                  ),
                  title: Text(
                    'Hapus Akun',
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.statusBahaya,
                    ),
                  ),
                  subtitle: const Text(
                    'Memerlukan konfirmasi & endpoint penghapusan server',
                    style: AppTypography.bodyS,
                  ),
                  onTap: () async {
                    final confirmed = await showBlastConfirmDialog(
                      context: context,
                      title: 'Hapus Akun Permanen?',
                      message:
                          'Penghapusan akun memerlukan proses reautentikasi dan layanan penghapusan akun di server yang saat ini belum diaktifkan. Hubungi admin apabila Anda memerlukan penghapusan akun segera.',
                      confirmLabel: 'Mengerti',
                      cancelLabel: 'Tutup',
                      isDestructive: true,
                    );
                    if (confirmed && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Penghapusan akun otomatis belum aktif di server. Data akun tidak diubah.',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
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
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Pengaturan Notifikasi'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!AppConfig.pushFcmEnabled) ...[
            Container(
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
            const SizedBox(height: 14),
          ],
          BlastCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  value: _officialAlerts,
                  onChanged: (v) => setState(() => _officialAlerts = v),
                  title: const Text(
                    'Peringatan Resmi & Status Banjir',
                    style: AppTypography.titleS,
                  ),
                  subtitle: const Text(
                    'Pengumuman admin dan perubahan status kecamatan',
                    style: AppTypography.bodyS,
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: _nearbyIncidents,
                  onChanged: (v) => setState(() => _nearbyIncidents = v),
                  title: const Text(
                    'Kejadian Sekitar',
                    style: AppTypography.titleS,
                  ),
                  subtitle: Text(
                    'Laporan publik dalam radius tetap ${AppConfig.nearbyNotificationRadiusKm.toInt()} km dari lokasi GPS Anda',
                    style: AppTypography.bodyS,
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: _socialActivity,
                  onChanged: (v) => setState(() => _socialActivity = v),
                  title: const Text(
                    'Aktivitas & Moderasi',
                    style: AppTypography.titleS,
                  ),
                  subtitle: const Text(
                    'Suka, komentar, balasan, dan hasil pemeriksaan laporan Anda',
                    style: AppTypography.bodyS,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          BlastCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(
                  Icons.radar_rounded,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Radius Kejadian Sekitar',
                        style: AppTypography.titleS,
                      ),
                      Text(
                        'Ditetapkan tetap sebesar ${AppConfig.nearbyNotificationRadiusKm.toInt()} km agar peringatan tetap relevan dan tidak memicu spam.',
                        style: AppTypography.bodyS,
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
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Pengaturan Privasi & Izin'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          BlastCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Prinsip Privasi BlastSafe', style: AppTypography.titleS),
                const SizedBox(height: 8),
                Text(
                  '• Email, nomor HP, laporan tersimpan, dan laporan belum dipublikasikan tidak pernah ditampilkan ke publik.\n'
                  '• Lokasi GPS hanya digunakan saat Anda mengizinkan dan tidak pernah dibagikan tanpa persetujuan eksplisit.\n'
                  '• Anda dapat mengatur izin Lokasi, Kamera, dan Notifikasi kapan saja melalui pengaturan perangkat.',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.onSurface,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          BlastCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(
                Icons.app_settings_alt_outlined,
                color: AppColors.primary,
              ),
              title: const Text(
                'Buka Pengaturan Izin Perangkat',
                style: AppTypography.titleS,
              ),
              subtitle: const Text(
                'Kelola izin Lokasi (GPS), Kamera, dan Notifikasi',
                style: AppTypography.bodyS,
              ),
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: openAppSettings,
            ),
          ),
        ],
      ),
    );
  }
}
