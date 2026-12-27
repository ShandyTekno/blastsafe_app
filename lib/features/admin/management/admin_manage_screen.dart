// lib/features/admin/management/admin_manage_screen.dart
// Tab Kelola Administrator (admin_kelola): Wilayah, Shelter, CCTV, Pengumuman, Pengguna, Darurat & Panduan.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/blast_design_widgets.dart';
import '../../emergency/emergency_screen.dart';
import '../../guides/guides_screen.dart';
import '../../public_data/public_data_controller.dart';
import '../broadcasts/admin_broadcast_screens.dart';
import '../monitoring/admin_monitoring_screen.dart';
import '../settings/admin_profile_screen.dart';
import 'admin_crud_screens.dart';
import 'admin_management_controller.dart';

class AdminManageScreen extends StatefulWidget {
  const AdminManageScreen({super.key});

  @override
  State<AdminManageScreen> createState() => _AdminManageScreenState();
}

class _AdminManageScreenState extends State<AdminManageScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final mgmt = context.read<AdminManagementController>();
      if (mgmt.users.isEmpty && !mgmt.isLoading) {
        mgmt.loadAll();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final mgmt = context.watch<AdminManagementController>();
    final liveCctv = pub.cctvCameras
        .where((c) => c.isActive && c.healthStatus.name == 'live')
        .length;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(
        title: 'Kelola Data & Operasional',
        showBack: false,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'PENGELOLAAN OPERASIONAL',
              style: AppTypography.labelS.copyWith(
                color: AppColors.textMutedOf(context),
                letterSpacing: 0.7,
              ),
            ),
          ),
          _ManageHubRow(
            icon: Icons.map_outlined,
            color: AppColors.primaryOf(context),
            title: 'Wilayah & Status Banjir',
            subtitle: '${pub.districts.length} kecamatan Bandar Lampung',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminMonitoringScreen(),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 76),
          _ManageHubRow(
            icon: Icons.home_work_outlined,
            color: AppColors.statusAman,
            title: 'Kelola Lokasi Evakuasi',
            subtitle:
                '${pub.totalShelters} tercatat · ${pub.operationalShelters} operasional · ${pub.unconfirmedShelters} belum terkonfirmasi',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminShelterListScreen(),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 76),
          _ManageHubRow(
            icon: Icons.videocam_outlined,
            color: AppColors.cctv,
            title: 'Kelola CCTV Publik',
            subtitle:
                '${pub.cctvCameras.length} terdaftar · ${pub.activeCctvCount} aktif · $liveCctv live',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminCctvListScreen(),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 76),
          _ManageHubRow(
            icon: Icons.campaign_outlined,
            color: AppColors.statusWaspada,
            title: 'Pusat Pengumuman & Notifikasi',
            subtitle: 'Broadcast peringatan resmi & riwayat pengiriman',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminBroadcastHubScreen(),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 76),
          _ManageHubRow(
            icon: Icons.people_outline_rounded,
            color: AppColors.primaryOf(context),
            title: 'Kelola Pengguna & Akun',
            subtitle:
                '${mgmt.users.length} akun terdaftar · Blokir / buka blokir akun',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminUserListScreen(),
              ),
            ),
          ),
          const BlastHairlineDivider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'INFORMASI PUBLIK & AUDIT',
              style: AppTypography.labelS.copyWith(
                color: AppColors.textMutedOf(context),
                letterSpacing: 0.7,
              ),
            ),
          ),
          _ManageHubRow(
            icon: Icons.emergency_outlined,
            color: AppColors.statusBahaya,
            title: 'Kontak Darurat Wilayah',
            subtitle:
                '${pub.emergencyContacts.length} kontak resmi (wajib validasi berkala)',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const EmergencyScreenV2(),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 76),
          _ManageHubRow(
            icon: Icons.menu_book_outlined,
            color: AppColors.primaryOf(context),
            title: 'Panduan Mitigasi Banjir',
            subtitle: 'Materi sebelum, saat, dan setelah banjir',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const GuidesScreenV2(),
              ),
            ),
          ),
          const BlastHairlineDivider(indent: 76),
          _ManageHubRow(
            icon: Icons.history_rounded,
            color: AppColors.textSecondaryOf(context),
            title: 'Riwayat Aktivitas Administrator',
            subtitle: 'Audit perubahan status, moderasi, dan CRUD',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminActivityHistoryScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ManageHubRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ManageHubRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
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
