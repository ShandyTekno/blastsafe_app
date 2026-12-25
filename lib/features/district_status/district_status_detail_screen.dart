// lib/features/district_status/district_status_detail_screen.dart
// Implementasi layar b1_detail_status_banjir_kecamatan.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/status_badges.dart';
import '../public_data/public_data_controller.dart';

class DistrictStatusDetailScreen extends StatelessWidget {
  final DistrictInfo district;

  const DistrictStatusDetailScreen({super.key, required this.district});

  String _recommendationFor(DistrictFloodLevel level) {
    switch (level) {
      case DistrictFloodLevel.aman:
        return 'Tetap pantau informasi cuaca BMKG dan siapkan dokumen penting di tempat aman.';
      case DistrictFloodLevel.waspada:
        return 'Bersihkan saluran air sekitar, amankan barang elektronik ke tempat lebih tinggi, dan pantau ketinggian air.';
      case DistrictFloodLevel.siaga:
        return 'Siapkan tas darurat, matikan peralatan listrik berisiko, dan ketahui lokasi shelter terdekat.';
      case DistrictFloodLevel.bahaya:
        return 'Segera lakukan evakuasi ke shelter terdekat atau titik aman yang lebih tinggi. Utamakan keselamatan jiwa.';
      case DistrictFloodLevel.unknown:
        return 'Belum ada pembaruan status resmi dari admin untuk kecamatan ini. Pantau cuaca dan laporan warga sekitar secara berkala.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final allDistricts = context.watch<PublicDataController>().districts;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BlastAppBar(
        title: 'Status Banjir Wilayah',
        subtitle: 'Kec. ${district.name}',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          BlastCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FloodStatusBadge(level: district.floodLevel, showPrefix: true),
                const SizedBox(height: 10),
                Text('Kec. ${district.name}', style: AppTypography.headlineM),
                const SizedBox(height: 8),
                Text(
                  (district.statusNote != null &&
                          district.statusNote!.isNotEmpty)
                      ? district.statusNote!
                      : 'Tidak ada catatan tambahan dari petugas admin.',
                  style: AppTypography.bodyM,
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),
                SourceLabel(
                  sourceText: 'Ditetapkan resmi oleh Admin',
                  timestampText: district.updatedAt != null
                      ? DateFormat('dd MMM yyyy, HH:mm', 'id_ID')
                          .format(district.updatedAt!)
                      : 'Waktu belum tercatat',
                  icon: Icons.verified_user_outlined,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          BlastCard(
            color: AppColors.infoSoft.withOpacity(0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Rekomendasi Keselamatan',
                  style: AppTypography.titleS,
                ),
                const SizedBox(height: 6),
                Text(
                  _recommendationFor(district.floodLevel),
                  style: AppTypography.bodyM,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: BlastPrimaryButton(
                  label: 'Lihat Peta Wilayah',
                  icon: Icons.map_outlined,
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.wargaPeta),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BlastSecondaryButton(
                  label: 'Panduan Banjir',
                  icon: Icons.menu_book_outlined,
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.guides),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const BlastSectionHeader(
            title: 'Status Kecamatan Lainnya',
            subtitle: 'Bandar Lampung',
          ),
          const SizedBox(height: 10),
          BlastCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: allDistricts.map((d) {
                return Column(
                  children: [
                    ListTile(
                      title: Text('Kec. ${d.name}', style: AppTypography.titleS),
                      trailing: FloodStatusBadge(level: d.floodLevel),
                    ),
                    if (d.id != allDistricts.last.id) const Divider(height: 1),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
