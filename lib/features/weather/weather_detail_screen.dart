// lib/features/weather/weather_detail_screen.dart
// Implementasi layar b1_detail_cuaca_bmkg dengan integrasi Open-Meteo (peluang hujan & prakiraan 3 hari).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/state_views.dart';
import '../../services/open_meteo_service.dart';
import '../public_data/public_data_controller.dart';

class WeatherDetailScreen extends StatefulWidget {
  const WeatherDetailScreen({super.key});

  @override
  State<WeatherDetailScreen> createState() => _WeatherDetailScreenState();
}

class _WeatherDetailScreenState extends State<WeatherDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pub = context.read<PublicDataController>();
      if (pub.weather == null && !pub.isWeatherLoading) {
        pub.fetchWeatherForSelectedDistrict();
      }
    });
  }

  String _openMeteoWeatherLabel(int code) {
    if (code == 0) return 'Cerah';
    if (code <= 2) return 'Cerah Berawan';
    if (code == 3) return 'Berawan';
    if (code == 45 || code == 48) return 'Berkabut';
    if (code >= 51 && code <= 57) return 'Gerimis';
    if (code >= 61 && code <= 67) return 'Hujan';
    if (code >= 80 && code <= 82) return 'Hujan Lokal';
    if (code >= 95) return 'Hujan Petir';
    return 'Berawan';
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final district = pub.selectedDistrict;
    final w = pub.weather;
    final om = pub.openMeteo;
    final peak = om?.peakRainHour;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: 'Detail Cuaca',
        subtitle: 'Kec. ${district.name}',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Perbarui Data Cuaca',
            onPressed: pub.fetchWeatherForSelectedDistrict,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: pub.fetchWeatherForSelectedDistrict,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (pub.isWeatherLoading && w == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (pub.weatherUnavailable || w == null)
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
                            label: 'Angin',
                            value: '${w.windSpeed.toInt()} km/j',
                          ),
                          _DetailMetric(
                            label: 'Jarak Pandang',
                            value: w.visibility.isNotEmpty
                                ? w.visibility
                                : w.windDirection,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Diperbarui BMKG: ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(w.lastUpdated)} WIB',
                      style: AppTypography.bodyS.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              if (district.floodLevel == DistrictFloodLevel.siaga ||
                  district.floodLevel == DistrictFloodLevel.bahaya ||
                  w.weatherCode >= 63) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.siagaSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.statusSiaga.withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.siagaText,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Peringatan Dini / Status Wilayah: Kec. ${district.name} berstatus ${district.floodLevel.label} (${w.description}). Pantau kondisi drainase dan ikuti arahan BMKG/BPBD.',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.siagaText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (om != null && om.hourly.isNotEmpty) ...[
                const SizedBox(height: 18),
                const BlastSectionHeader(
                  title: 'Prakiraan Per Jam & Peluang Hujan',
                  subtitle: 'Sumber pelengkap Open-Meteo (nonkomersial)',
                ),
                const SizedBox(height: 10),
                if (peak != null) ...[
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
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.infoSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.water_drop_outlined,
                            color: AppColors.infoText,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Puncak Peluang Hujan: ${DateFormat('HH:mm', 'id_ID').format(peak.time)} WIB (${peak.precipitationProbability}%)',
                                style: AppTypography.titleS.copyWith(
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              Text(
                                'Peluang hujan merupakan prakiraan meteorologi dan tidak sama dengan peluang banjir.',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.textSecondaryOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  height: 128,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: om.hourly.take(12).length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (ctx, i) {
                      final h = om.hourly[i];
                      return _HourlyRainBarCard(point: h);
                    },
                  ),
                ),
              ],
              if (om != null && om.daily.isNotEmpty) ...[
                const SizedBox(height: 18),
                const BlastSectionHeader(
                  title: 'Prakiraan 3 Hari',
                  subtitle: 'Sumber: Open-Meteo',
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtleOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.hairlineOf(context)),
                  ),
                  child: Column(
                    children: om.daily.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final d = entry.value;
                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    DateFormat('EEE, dd MMM', 'id_ID')
                                        .format(d.date),
                                    style: AppTypography.titleS.copyWith(
                                      color: AppColors.textPrimaryOf(context),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    _openMeteoWeatherLabel(d.weatherCode),
                                    style: AppTypography.bodyS.copyWith(
                                      color: AppColors.textSecondaryOf(context),
                                    ),
                                  ),
                                ),
                                Text(
                                  '${d.precipitationProbabilityMax}%',
                                  style: AppTypography.labelM.copyWith(
                                    color: AppColors.primaryOf(context),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '${d.tempMinC.toInt()}° / ${d.tempMaxC.toInt()}°',
                                  style: AppTypography.titleS.copyWith(
                                    color: AppColors.textPrimaryOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (idx < om.daily.length - 1)
                            const BlastHairlineDivider(),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.infoSoft.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(14),
                ),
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
                        'Prakiraan resmi berasal dari BMKG (level kecamatan) dan peluang hujan per jam/3 hari berasal dari Open-Meteo. Keduanya terpisah dari observasi warga.',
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
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtleOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              child: Column(
                children: pub.districts.map((d) {
                  final selected = d.id == district.id;
                  return Column(
                    children: [
                      ListTile(
                        onTap: () => pub.selectDistrict(d.id),
                        title: Text(
                          'Kec. ${d.name}',
                          style: AppTypography.titleS.copyWith(
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                        subtitle: Text(
                          'Kode wilayah BMKG: ${d.bmkgAdm4Code ?? '-'}',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                        trailing: selected
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.primaryOf(context),
                              )
                            : const Icon(Icons.chevron_right_rounded),
                      ),
                      if (d.id != pub.districts.last.id)
                        const BlastHairlineDivider(),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HourlyRainBarCard extends StatelessWidget {
  final OpenMeteoHourlyPoint point;
  const _HourlyRainBarCard({required this.point});

  @override
  Widget build(BuildContext context) {
    final prob = point.precipitationProbability;
    return Container(
      width: 68,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.hairlineOf(context)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            DateFormat('HH:mm', 'id_ID').format(point.time),
            style: AppTypography.caption.copyWith(
              color: AppColors.textSecondaryOf(context),
            ),
          ),
          Text(
            '${point.temperatureC.toInt()}°',
            style: AppTypography.titleS.copyWith(
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          SizedBox(
            height: 32,
            width: 10,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                height: (32 * (prob / 100.0)).clamp(4.0, 32.0),
                decoration: BoxDecoration(
                  color: prob >= 60
                      ? AppColors.statusSiaga
                      : AppColors.primaryOf(context),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
          Text(
            '$prob%',
            style: AppTypography.labelS.copyWith(
              color: AppColors.primaryOf(context),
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
