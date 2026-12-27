// lib/features/emergency/emergency_screen.dart
// Implementasi warga_darurat_sos, b4_konfirmasi_panggilan_darurat, dan b4_bagikan_lokasi_saat_ini.
// Tetap dapat diakses penuh tanpa login dan tanpa izin GPS.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../models/app_models.dart';
import '../public_data/public_data_controller.dart';
import '../shelters/shelter_list_screen.dart';

class EmergencyScreenV2 extends StatelessWidget {
  const EmergencyScreenV2({super.key});

  Future<void> _confirmCall(
    BuildContext context, {
    required String name,
    required String phone,
    required String description,
  }) async {
    await showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: AppColors.bahayaSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.phone_in_talk_rounded,
                color: AppColors.statusBahaya,
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Hubungi $name?',
              style: AppTypography.titleL.copyWith(
                color: AppColors.textPrimaryOf(ctx),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              '$description · Nomor: $phone',
              style: AppTypography.bodyM.copyWith(
                color: AppColors.textSecondaryOf(ctx),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Aplikasi akan membuka aplikasi telepon perangkat Anda untuk melakukan panggilan. Ini bukan pengiriman tim penyelamat otomatis.',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textMutedOf(ctx),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: BlastSecondaryButton(
                    label: 'Batal',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: BlastDestructiveButton(
                    label: 'Panggil $phone',
                    icon: Icons.phone_outlined,
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
                      final uri = Uri(scheme: 'tel', path: clean);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Tidak dapat membuka aplikasi telepon. Hubungi $clean secara manual.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openShareLocationSheet(
    BuildContext context,
    PublicDataController pub,
  ) async {
    final pos = pub.gpsPosition;
    if (pos == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Koordinat GPS tidak tersedia. Aktifkan izin lokasi untuk membagikan titik lokasi Anda.',
          ),
        ),
      );
      return;
    }

    final capturedAt = DateFormat('dd MMM yyyy, HH:mm', 'id_ID')
        .format(DateTime.now());
    final noteController = TextEditingController(
      text: 'Mohon bantuan darurat di lokasi saya saat ini.',
    );

    String buildShareMessage() {
      final note = noteController.text.trim();
      final prefix = note.isNotEmpty ? '$note\n\n' : '';
      return '${prefix}Lokasi darurat via BlastSafe:\n'
          'Koordinat: ${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}\n'
          'Akurasi: ±${pos.accuracy.toInt()} m\n'
          'Waktu pengambilan: $capturedAt WIB\n'
          'Peta: https://www.google.com/maps/search/?api=1&query=${pos.latitude},${pos.longitude}';
    }

    await showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final preview = buildShareMessage();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              24 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Konfirmasi Bagikan Lokasi Darurat',
                    style: AppTypography.titleL.copyWith(
                      color: AppColors.textPrimaryOf(ctx),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Periksa atau ubah pesan bantuan sebelum dibagikan. Koordinat hanya dikirim jika Anda menekan Bagikan atau Salin.',
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(ctx),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    maxLines: 2,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Pesan Permintaan Bantuan',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtleOf(ctx),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.hairlineOf(ctx)),
                    ),
                    child: Text(
                      preview,
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.textPrimaryOf(ctx),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: BlastSecondaryButton(
                          label: 'Salin',
                          icon: Icons.copy_rounded,
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: preview),
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Pesan & koordinat lokasi disalin.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BlastPrimaryButton(
                          label: 'Bagikan',
                          icon: Icons.share_outlined,
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await Share.share(preview);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    noteController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final contacts = pub.emergencyContacts;
    final pos = pub.gpsPosition;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pusat Darurat',
                        style: AppTypography.headlineM.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tersedia tanpa login & tanpa izin lokasi',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.infoSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Akses Cepat',
                    style: AppTypography.labelM.copyWith(
                      color: AppColors.infoText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ── LOKASI SAAT INI ────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtleOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.primaryOf(context).withOpacity(0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      pos != null
                          ? Icons.my_location_rounded
                          : Icons.location_off_outlined,
                      color: AppColors.primaryOf(context),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Lokasi Anda Saat Ini',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                        Text(
                          pos != null
                              ? '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)} (±${pos.accuracy.toInt()} m)'
                              : 'GPS tidak aktif / izin lokasi ditolak',
                          style: AppTypography.titleS.copyWith(
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: pos != null
                        ? () => _openShareLocationSheet(context, pub)
                        : pub.refreshGpsAndWeather,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: Text(pos != null ? 'Bagikan' : 'Aktifkan'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── HERO SOS 112 ───────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.bahayaSoft,
                borderRadius: BorderRadius.circular(BlastSafeTheme.radiusXl),
                border: Border.all(
                  color: AppColors.statusBahaya.withOpacity(0.28),
                ),
              ),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () => _confirmCall(
                      context,
                      name: 'Layanan Darurat Nasional 112',
                      phone: '112',
                      description: 'Call Center Darurat Terpadu',
                    ),
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: AppColors.statusBahaya,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.statusBahaya.withOpacity(0.32),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'SOS',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 20,
                            ),
                          ),
                          Text(
                            '112',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Layanan Darurat Nasional 112',
                    style: AppTypography.titleL.copyWith(
                      color: AppColors.bahayaText,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Membuka konfirmasi panggilan ke operator 112 melalui aplikasi telepon perangkat Anda (bukan pengiriman tim otomatis).',
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.bahayaText,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── NOMOR DARURAT RESMI ────────────────────────────────────────
            const BlastSectionHeader(
              title: 'Nomor Darurat Resmi',
              subtitle: 'Ketuk untuk konfirmasi panggilan',
            ),
            const SizedBox(height: 10),
            ...contacts.map(
              (c) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _EmergencyContactTile(
                    contact: c,
                    onTap: () => _confirmCall(
                      context,
                      name: c.name,
                      phone: c.phone,
                      description: c.description,
                    ),
                  ),
                  const BlastHairlineDivider(indent: 56),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Catatan: Nomor kontak darurat wajib diverifikasi kembali oleh pengelola wilayah sebelum rilis produksi; gunakan hanya dalam keadaan darurat nyata.',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textMutedOf(context),
              ),
            ),
            const SizedBox(height: 16),

            // ── PENGADUAN INFRASTRUKTUR & LINGKUNGAN (NON-DARURAT) ─────────
            const BlastSectionHeader(
              title: 'Pengaduan Infrastruktur & Lingkungan',
              subtitle: 'Layanan non-darurat · Terpisah dari SOS 112',
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtleOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              child: Text(
                'BlastSafe membantu membuka kanal resmi pemerintah daerah/SP4N-LAPOR! dan tidak mengirim petugas atau meneruskan pengaduan secara otomatis.',
                style: AppTypography.bodyS.copyWith(
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _InfrastructureComplaintTile(
              icon: Icons.engineering_outlined,
              title: 'Dinas Pekerjaan Umum Bandar Lampung',
              scope: 'Drainase tersumbat, saluran rusak, kerusakan jalan',
              address: 'Jl. Pulau Sebesi No. 68, Sukarame',
              actionLabel: '(0721) 7620300',
              onTap: () => _confirmCall(
                context,
                name: 'Dinas PU Kota Bandar Lampung',
                phone: '07217620300',
                description:
                    'Pengaduan drainase tersumbat, saluran rusak, & jalan',
              ),
            ),
            const BlastHairlineDivider(indent: 56),
            _InfrastructureComplaintTile(
              icon: Icons.delete_sweep_outlined,
              title: 'Dinas Lingkungan Hidup Bandar Lampung',
              scope: 'Penumpukan sampah & penyumbatan saluran air',
              address: 'Jl. Pulau Sebesi No. 89, Sukarame',
              actionLabel: '(0721) 7620289',
              onTap: () => _confirmCall(
                context,
                name: 'Dinas Lingkungan Hidup Bandar Lampung',
                phone: '07217620289',
                description:
                    'Pengaduan sampah & penyumbatan saluran lingkungan',
              ),
            ),
            const BlastHairlineDivider(indent: 56),
            _InfrastructureComplaintTile(
              icon: Icons.flood_outlined,
              title: 'BPBD Kota Bandar Lampung',
              scope: 'Keadaan darurat banjir, evakuasi & bantuan bencana',
              address: 'Call Center Nasional 117 / Pusdalops Kota',
              actionLabel: '0821-8099-2105',
              onTap: () => _confirmCall(
                context,
                name: 'BPBD Kota Bandar Lampung',
                phone: '082180992105',
                description: 'Keadaan darurat banjir & evakuasi',
              ),
            ),
            const BlastHairlineDivider(indent: 56),
            _InfrastructureComplaintTile(
              icon: Icons.public_outlined,
              title: 'SP4N-LAPOR!',
              scope: 'Kanal resmi pengaduan pelayanan publik pemerintah',
              address: 'https://www.lapor.go.id',
              actionLabel: 'Buka Portal',
              isExternalLink: true,
              onTap: () async {
                final uri = Uri.parse('https://www.lapor.go.id');
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),
            const SizedBox(height: 18),

            // ── SHORTCUT SHELTER & PANDUAN ─────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: BlastQuickActionTile(
                    icon: Icons.home_work_outlined,
                    title: 'Shelter Terdekat',
                    subtitle: '${pub.availableShelters} tersedia',
                    iconColor: AppColors.statusAman,
                    iconBgColor: AppColors.amanSoft,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ShelterListScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: BlastQuickActionTile(
                    icon: Icons.menu_book_outlined,
                    title: 'Panduan Banjir',
                    subtitle: 'Langkah aman',
                    iconColor: AppColors.primary,
                    iconBgColor: AppColors.infoSoft,
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.guides),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfrastructureComplaintTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String scope;
  final String address;
  final String actionLabel;
  final bool isExternalLink;
  final VoidCallback onTap;

  const _InfrastructureComplaintTile({
    required this.icon,
    required this.title,
    required this.scope,
    required this.address,
    required this.actionLabel,
    this.isExternalLink = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.infoSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.infoText, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    scope,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address,
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textMutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtleOf(context),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isExternalLink
                        ? Icons.open_in_new_rounded
                        : Icons.phone_outlined,
                    size: 13,
                    color: AppColors.primaryOf(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    actionLabel,
                    style: AppTypography.labelS.copyWith(
                      color: AppColors.primaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmergencyContactTile extends StatelessWidget {
  final EmergencyContact contact;
  final VoidCallback onTap;

  const _EmergencyContactTile({
    required this.contact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryOf(context).withOpacity(0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.support_agent_rounded,
                color: AppColors.primaryOf(context),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.name,
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    contact.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primaryOf(context).withOpacity(0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.phone_outlined,
                    size: 14,
                    color: AppColors.primaryOf(context),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    contact.phone,
                    style: AppTypography.labelM.copyWith(
                      color: AppColors.primaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfrastructureComplaintTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String scope;
  final String address;
  final String actionLabel;
  final bool isExternalLink;
  final VoidCallback onTap;

  const _InfrastructureComplaintTile({
    required this.icon,
    required this.title,
    required this.scope,
    required this.address,
    required this.actionLabel,
    this.isExternalLink = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.infoSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.infoText, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    scope,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address,
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textMutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtleOf(context),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isExternalLink
                        ? Icons.open_in_new_rounded
                        : Icons.phone_outlined,
                    size: 13,
                    color: AppColors.primaryOf(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    actionLabel,
                    style: AppTypography.labelS.copyWith(
                      color: AppColors.primaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
