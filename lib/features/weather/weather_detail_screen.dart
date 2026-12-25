// lib/features/weather/weather_detail_screen.dart
// Implementasi layar b1_detail_cuaca_bmkg.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/state_views.dart';
import '../public_data/public_data_controller.dart';

class WeatherDetailScreen extends StatelessWidget {
  const WeatherDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final district = pub.selectedDistrict;
    final w = pub.weather;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BlastAppBar(
        title: 'Detail Cuaca',
        subtitle: 'Kec. ${district.name}',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Perbarui Data BMKG',
            onPressed: pub.fetchWeatherForSelectedDistrict,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (pub.weatherUnavailable || w == null)
            BlastErrorState(
              title: 'Data Cuaca BMKG Tidak Tersedia',
              message: pub.weatherError ??
                  'Tidak dapat mengambil prakiraan BMKG saat ini.',
              onRetry: pub.fetchWeatherForSelectedDistrict,
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primaryDark, Color(0xFF1D4ED8)],
                ),
                borderRadius: BorderRadius.circular(BlastSafeTheme.radiusXl),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      pub.weatherFromCache
                          ? 'Sumber Resmi BMKG (Data Cache Offline)'
                          : 'Sumber Resmi BMKG',
                      style: AppTypography.labelS.copyWith(color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        '${w.temperature.toInt()}°C',
                        style: AppTypography.displayDesktop.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.description,
                              style: AppTypography.titleL.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              'Kec. ${district.name}, ${w.provinsi}',
                              style: AppTypography.bodyS.copyWith(
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _DetailMetric(
                          label: 'Kelembapan',
                          value: '${w.humidity.toInt()}%',
                        ),
                        _DetailMetric(
                          label: 'Kecepatan Angin',
                          value: '${w.windSpeed.toInt()} km/jam',
                        ),
                        _DetailMetric(
                          label: 'Arah Angin',
                          value: w.windDirection,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Diperbarui: ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(w.lastUpdated)} WIB',
                    style: AppTypography.bodyS.copyWith(color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            BlastCard(
              color: AppColors.infoSoft.withOpacity(0.5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.infoText,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Prakiraan BMKG mewakili data grid wilayah kecamatan (bukan sensor tepat di titik GPS Anda) dan terpisah dari observasi cuaca laporan warga.',
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.infoText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          const BlastSectionHeader(
            title: 'Pilih Kecamatan Lain',
            subtitle: 'Lihat prakiraan BMKG untuk wilayah Bandar Lampung',
          ),
          const SizedBox(height: 10),
          BlastCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: pub.districts.map((d) {
                final selected = d.id == district.id;
                return Column(
                  children: [
                    ListTile(
                      onTap: () => pub.selectDistrict(d.id),
                      title: Text('Kec. ${d.name}', style: AppTypography.titleS),
                      subtitle: Text(
                        'Kode wilayah BMKG: ${d.bmkgAdm4Code ?? '-'}',
                        style: AppTypography.bodyS,
                      ),
                      trailing: selected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.primary,
                            )
                          : const Icon(Icons.chevron_right_rounded),
                    ),
                    if (d.id != pub.districts.last.id) const Divider(height: 1),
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

class _DetailMetric extends StatelessWidget {
  final String label;
  final String value;
  const _DetailMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.bodyS.copyWith(color: Colors.white70),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.titleS.copyWith(color: Colors.white),
        ),
      ],
    );
  }
}
