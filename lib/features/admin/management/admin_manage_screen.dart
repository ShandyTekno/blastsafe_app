// lib/features/admin/management/admin_manage_screen.dart
// Tab Kelola Administrator (admin_kelola): Shelter, CCTV, Pengguna, dan Pengumuman.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_typography.dart';
import '../../public_data/public_data_controller.dart';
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

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Kelola Data & Pengguna')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Pengelolaan Operasional',
            style: AppTypography.labelL.copyWith(color: AppColors.onSurfaceSecondary),
          ),
          const SizedBox(height: 12),
          _ManageHubCard(
            icon: Icons.home_work_outlined,
            color: AppColors.statusAman,
            title: 'Kelola Shelter',
            subtitle:
                '${pub.totalShelters} shelter terdaftar · ${pub.availableShelters} tersedia',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminShelterListScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _ManageHubCard(
            icon: Icons.videocam_outlined,
            color: AppColors.cctv,
            title: 'Kelola CCTV Publik',
            subtitle:
                '${pub.cctvCameras.length} kamera terdaftar · ${pub.activeCctvCount} aktif',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminCctvListScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _ManageHubCard(
            icon: Icons.people_outline_rounded,
            color: AppColors.primary,
            title: 'Kelola Pengguna & Akun',
            subtitle:
                '${mgmt.users.length} akun terdaftar · Blokir / buka blokir akun',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AdminUserListScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _ManageHubCard(
            icon: Icons.campaign_outlined,
            color: AppColors.statusWaspada,
            title: 'Pusat Pengumuman & Notifikasi',
            subtitle: 'Broadcast peringatan & riwayat notifikasi (Fase 7)',
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Pengumuman broadcast & FCM terintegrasi pada Fase 7 (Notifications & Broadcast).',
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

class _ManageHubCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ManageHubCard({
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
      borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
          border: Border.all(color: AppColors.outline),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.titleL),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.onSurfaceSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.onSurfaceSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
