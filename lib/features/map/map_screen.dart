// lib/features/map/map_screen.dart
// Implementasi Peta Interaktif 2.0 (warga_peta_interaktif + b2_filter_lapisan_peta
// + b2_peta_*_terpilih) menggunakan flutter_map.

import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/shells/warga_shell.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/status_badges.dart';
import '../../models/app_models.dart';
import '../cctv/cctv_screens.dart';
import '../forum/forum_models.dart';
import '../forum/report_detail_screen.dart';
import '../public_data/public_data_controller.dart';
import '../public_data/public_data_repository.dart';
import '../shelters/shelter_list_screen.dart';

class MapScreenV2 extends StatefulWidget {
  final ValueChanged<int>? onSwitchTab;

  const MapScreenV2({super.key, this.onSwitchTab});

  @override
  State<MapScreenV2> createState() => _MapScreenV2State();
}

class _MapScreenV2State extends State<MapScreenV2>
    with WidgetsBindingObserver {
  final MapController _mapController = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  // Default Bandar Lampung center
  static const LatLng _defaultCenter = LatLng(-5.4292, 105.2610);
  double _currentZoom = 13.0;
  bool _locatingUser = false;
  String? _highlightedReportId;
  PublicReportItem? _highlightedReportItem;
  Timer? _expiryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Timer lokal ringan (tanpa polling jaringan) untuk menyembunyikan marker
    // banjir/hujan yang melewati batas 24 jam secara real-time saat layar Peta terbuka.
    _expiryTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      final pub = context.read<PublicDataController>();
      final hasNewlyExpired =
          pub.activeMapReports.any((r) => r.isExpiredForActiveMap());
      if (hasNewlyExpired) {
        setState(() {});
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Evaluasi ulang masa berlaku marker banjir/hujan 24 jam saat kembali ke aplikasi.
      setState(() {});
    }
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _recenterToUserOrDefault(PublicDataController pub) async {
    if (_locatingUser) return;
    setState(() => _locatingUser = true);
    try {
      await pub.refreshGpsAndWeather();
      if (!mounted) return;
      final pos = pub.gpsPosition;
      if (pos != null) {
        _mapController.move(LatLng(pos.latitude, pos.longitude), 15.5);
        setState(() => _currentZoom = 15.5);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Lokasi diperbarui (${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)} · ±${pos.accuracy.toInt()} m)',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        _mapController.move(_defaultCenter, 13.5);
        setState(() => _currentZoom = 13.5);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              pub.gpsServiceDisabled
                  ? 'Layanan GPS mati. Aktifkan GPS perangkat Anda.'
                  : 'Izin lokasi belum diberikan atau GPS belum tersedia.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locatingUser = false);
    }
  }

  void _zoomBy(double delta) {
    final next = (_currentZoom + delta).clamp(10.0, 18.0);
    _mapController.move(_mapController.camera.center, next);
    setState(() => _currentZoom = next);
  }

  void _showFloodProneSheet(FloodProneZone z) {
    final isConfirmedActive =
        z.status == FloodProneZoneStatus.banjirAktifTerkonfirmasi;
    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                BlastBadge(
                  label: z.status.label,
                  backgroundColor: isConfirmedActive
                      ? AppColors.bahayaSoft
                      : AppColors.siagaSoft,
                  foregroundColor: isConfirmedActive
                      ? AppColors.statusBahaya
                      : AppColors.statusSiaga,
                ),
                const SizedBox(width: 8),
                Text(
                  '24 Des 2026',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textMutedOf(ctx),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              z.name,
              style: AppTypography.titleL.copyWith(
                color: AppColors.textPrimaryOf(ctx),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${z.locationDetail} · Kec. ${z.districtName}',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(ctx),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              z.historySummary,
              style: AppTypography.bodyM.copyWith(
                color: AppColors.textPrimaryOf(ctx),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              z.hasApproximateCoordinates
                  ? 'Titik koridor jalan (perkiraan) · Riwayat genangan terdokumentasi (${z.sourceName}), bukan kejadian aktif saat ini.'
                  : 'Sumber: ${z.sourceName}',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textMutedOf(ctx),
              ),
            ),
            const SizedBox(height: 14),
            BlastSecondaryButton(
              label: 'Buka Sumber Berita (${z.sourceName})',
              icon: Icons.open_in_new_rounded,
              onPressed: () {
                final uri = Uri.tryParse(z.sourceUrl);
                if (uri != null) {
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openLegendSheet() {
    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Legenda Peta BlastSafe', style: AppTypography.titleL),
            SizedBox(height: 14),
            _LegendRow(
              color: AppColors.statusAman,
              icon: Icons.home_work_outlined,
              label: 'Lokasi Evakuasi (foto lokasi + status operasional)',
            ),
            _LegendRow(
              color: AppColors.statusSiaga,
              icon: Icons.water_drop_outlined,
              label: 'Laporan Banjir / Potensi Banjir',
            ),
            _LegendRow(
              color: AppColors.primary,
              icon: Icons.cloud_outlined,
              label: 'Observasi Hujan / Cuaca Ekstrem (Laporan Warga)',
            ),
            _LegendRow(
              color: AppColors.outdated,
              icon: Icons.history_toggle_off_rounded,
              label: 'Laporan Cuaca Lama (>3 jam, belum diperbarui)',
            ),
            _LegendRow(
              color: AppColors.cctv,
              icon: Icons.videocam_outlined,
              label: 'Kamera CCTV Publik Resmi',
            ),
          ],
        ),
      ),
    );
  }

  void _openLayerFilterSheet(PublicDataController pub) {
    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Filter Lapisan Peta', style: AppTypography.titleL),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: MapLayerFilter.values.map((layer) {
                return BlastFilterChip(
                  label: layer.label,
                  selected: pub.activeMapLayer == layer,
                  onTap: () {
                    pub.setMapLayer(layer);
                    Navigator.of(ctx).pop();
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _showShelterSheet(Shelter shelter) {
    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: (shelter.imageUrl != null &&
                            shelter.imageUrl!.startsWith('http'))
                        ? CachedNetworkImage(
                            imageUrl: shelter.imageUrl!,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) =>
                                _shelterFallbackIcon(),
                          )
                        : _shelterFallbackIcon(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(shelter.name, style: AppTypography.titleM),
                      Text(
                        shelter.address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyS,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Status: ${shelter.statusLabel}${shelter.facilities != null && shelter.facilities!.isNotEmpty ? ' · ${shelter.facilities}' : ''}',
              style: AppTypography.labelM.copyWith(color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: BlastPrimaryButton(
                    label: 'Detail Shelter',
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ShelterDetailScreen(shelter: shelter),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: BlastSecondaryButton(
                    label: 'Petunjuk Arah',
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              EvacuationRouteScreen(shelter: shelter),
                        ),
                      );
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

  void _showReportSheet(PublicReportItem report) {
    final pub = context.read<PublicDataController>();
    final isStale = report.isStaleWeather();
    final isExpired24h = report.isExpiredForActiveMap();
    final isHazard = report.category == ReportCategory.banjir ||
        report.category == ReportCategory.potensiBanjir ||
        report.category == ReportCategory.cuacaEkstrem;
    final hasMedia =
        report.mediaUrl != null && report.mediaUrl!.startsWith('http');
    final wibTime = report.createdAt.toUtc().add(const Duration(hours: 7));

    String? distanceText;
    final gps = pub.gpsPosition;
    if (gps != null && report.lat != null && report.lng != null) {
      final meters = Geolocator.distanceBetween(
        gps.latitude,
        gps.longitude,
        report.lat!,
        report.lng!,
      );
      distanceText = meters < 1000
          ? '${meters.round()} m dari lokasi Anda'
          : '${(meters / 1000).toStringAsFixed(1)} km dari lokasi Anda';
    }

    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                BlastBadge(
                  label: report.category.label,
                  backgroundColor: isExpired24h || isStale
                      ? AppColors.outdatedSoft
                      : AppColors.siagaSoft,
                  foregroundColor: isExpired24h || isStale
                      ? AppColors.outdatedText
                      : AppColors.siagaText,
                ),
                if (isExpired24h)
                  const BlastBadge(
                    label: 'Riwayat Kejadian (>24 jam)',
                    backgroundColor: AppColors.outdatedSoft,
                    foregroundColor: AppColors.outdatedText,
                    icon: Icons.history_rounded,
                  )
                else if (isStale)
                  const BlastBadge(
                    label: 'Belum Diperbarui',
                    backgroundColor: AppColors.outdatedSoft,
                    foregroundColor: AppColors.outdatedText,
                    icon: Icons.history_toggle_off_rounded,
                  ),
                if (distanceText != null)
                  BlastBadge(
                    label: distanceText,
                    backgroundColor: AppColors.infoSoft,
                    foregroundColor: AppColors.infoText,
                    icon: Icons.near_me_outlined,
                  ),
              ],
            ),
            if (hasMedia) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: report.isVideo
                      ? Container(
                          color: AppColors.primaryDark,
                          child: const Center(
                            child: Icon(
                              Icons.play_circle_fill_rounded,
                              color: Colors.white,
                              size: 44,
                            ),
                          ),
                        )
                      : CachedNetworkImage(
                          imageUrl: report.mediaUrl!,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => Container(
                            color: AppColors.outlineSubtle,
                            child: const Center(
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              report.description,
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(ctx),
              ),
            ),
            const SizedBox(height: 6),
            SourceLabel(
              sourceText: '${report.reporterName} · ${report.location}',
              timestampText:
                  '${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(wibTime)} WIB',
            ),
            if (isHazard && !isExpired24h) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.bahayaSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.bahayaText,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Area berpotensi genangan/cuaca ekstrem. Waspadai jalur saat melintas.',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.bahayaText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (isExpired24h || isStale) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.outdatedSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isExpired24h
                      ? 'Laporan lama (>24 jam). Tidak lagi ditampilkan sebagai titik aktif pada peta, tetapi tetap tersimpan di Forum.'
                      : 'Informasi belum diperbarui; kondisi saat ini belum diketahui.',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.outdatedText,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            PublicationBadge(
              state: report.publicationState,
              source: report.publicationSource,
              verification: report.officialVerification,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: BlastPrimaryButton(
                    label: 'Lihat Detail',
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ReportDetailScreen(
                            post: ForumPost.fromPublicReport(report),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (report.lat != null && report.lng != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: BlastSecondaryButton(
                      label: 'Lihat Rute',
                      icon: Icons.directions_outlined,
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => EvacuationRouteScreen.toLocation(
                              title: report.location,
                              lat: report.lat!,
                              lng: report.lng!,
                              isHazardLocation: isHazard,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showCctvSheet(CctvCamera cam) {
    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(cam.name, style: AppTypography.titleM)),
                CctvStatusBadge(status: cam.healthStatus),
              ],
            ),
            const SizedBox(height: 4),
            Text(cam.address, style: AppTypography.bodyS),
            const SizedBox(height: 6),
            SourceLabel(sourceText: 'Penyedia: ${cam.providerName}'),
            const SizedBox(height: 16),
            BlastPrimaryButton(
              label: 'Buka Tayangan CCTV',
              icon: Icons.videocam_outlined,
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CctvDetailScreen(camera: cam),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _shelterFallbackIcon() {
    return Container(
      color: AppColors.amanSoft,
      child: const Icon(Icons.home_work_outlined, color: AppColors.statusAman),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final focused = pub.focusedReport;
    if (focused != null && focused.lat != null && focused.lng != null) {
      pub.clearFocusedReport();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _highlightedReportId = focused.id;
          _highlightedReportItem = focused;
          _currentZoom = 16.5;
        });
        _mapController.move(LatLng(focused.lat!, focused.lng!), 16.5);
        _showReportSheet(focused);
      });
    }
    final layer = pub.activeMapLayer;
    final query = _searchCtrl.text.trim().toLowerCase();

    final showShelters =
        layer == MapLayerFilter.all || layer == MapLayerFilter.shelter;
    final showFloodProne =
        layer == MapLayerFilter.all || layer == MapLayerFilter.rawanBanjir;
    final showCctv =
        layer == MapLayerFilter.all || layer == MapLayerFilter.cctv;

    final markers = <Marker>[];
    final seenCoords = <String, int>{};

    LatLng deconflictPoint(double lat, double lng) {
      final key = '${lat.toStringAsFixed(4)}_${lng.toStringAsFixed(4)}';
      final count = seenCoords[key] ?? 0;
      seenCoords[key] = count + 1;
      if (count == 0) return LatLng(lat, lng);
      // Offset deterministik ringan (~18m) agar marker bertumpuk tetap bisa ditekan.
      const offset = 0.00018;
      final dx = (count % 2 == 1 ? 1 : -1) * offset * ((count + 1) ~/ 2);
      final dy = (count % 4 < 2 ? 1 : -1) * offset * ((count + 1) ~/ 2);
      return LatLng(lat + dy, lng + dx);
    }

    if (showShelters) {
      for (final s
          in pub.shelters.where((s) => s.isOperational || s.isUnconfirmed)) {
        if (s.lat.isNaN ||
            s.lng.isNaN ||
            (s.lat.abs() < 0.001 && s.lng.abs() < 0.001)) {
          continue;
        }
        if (query.isNotEmpty &&
            !s.name.toLowerCase().contains(query) &&
            !s.address.toLowerCase().contains(query)) {
          continue;
        }
        final shelterColor = s.isOperational
            ? AppColors.statusAman
            : s.isUnconfirmed
                ? AppColors.statusWaspada
                : AppColors.textMutedOf(context);
        markers.add(
          Marker(
            point: deconflictPoint(s.lat, s.lng),
            width: 46,
            height: 46,
            child: GestureDetector(
              onTap: () => _showShelterSheet(s),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: shelterColor,
                    width: 2.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.18),
                      blurRadius: 6,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: (s.imageUrl != null && s.imageUrl!.startsWith('http'))
                      ? CachedNetworkImage(
                          imageUrl: s.imageUrl!,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => _shelterFallbackIcon(),
                        )
                      : _shelterFallbackIcon(),
                ),
              ),
            ),
          ),
        );
      }
    }

    final mapReports = <PublicReportItem>[...pub.activeMapReports];
    if (_highlightedReportItem != null &&
        !mapReports.any((e) => e.id == _highlightedReportItem!.id)) {
      mapReports.add(_highlightedReportItem!);
    }

    for (final r in mapReports) {
      if (r.lat == null || r.lng == null) continue;
      final isHighlighted = r.id == _highlightedReportId;
      final isExpired24h = r.isExpiredForActiveMap();

      // Lifecycle 24 jam: laporan banjir & hujan >24 jam tidak tampil di peta aktif,
      // kecuali sedang dibuka khusus dari Forum sebagai pin Riwayat Kejadian.
      if (isExpired24h && !isHighlighted) continue;

      if (!isHighlighted &&
          query.isNotEmpty &&
          !r.description.toLowerCase().contains(query) &&
          !r.location.toLowerCase().contains(query)) {
        continue;
      }
      final matchesLayer = isHighlighted ||
          switch (layer) {
            MapLayerFilter.all => true,
            MapLayerFilter.banjir => r.category == ReportCategory.banjir,
            MapLayerFilter.hujan => r.category == ReportCategory.hujan,
            MapLayerFilter.potensiBanjir =>
              r.category == ReportCategory.potensiBanjir,
            MapLayerFilter.cuacaEkstrem =>
              r.category == ReportCategory.cuacaEkstrem,
            MapLayerFilter.gangguanJalan =>
              r.category == ReportCategory.gangguanJalan ||
                  r.isActiveRoadDisruption,
            MapLayerFilter.kondisiPulih =>
              r.category == ReportCategory.kondisiPulih,
            _ => false,
          };
      if (!matchesLayer) continue;

      final isStale = r.isStaleWeather();
      final color = (isExpired24h || isStale)
          ? AppColors.outdated
          : (r.isActiveRoadDisruption
              ? (r.roadAccessStatus == RoadAccessStatus.impassable
                  ? AppColors.statusBahaya
                  : AppColors.statusSiaga)
              : (r.category == ReportCategory.banjir
                  ? AppColors.statusSiaga
                  : AppColors.primary));

      markers.add(
        Marker(
          point: deconflictPoint(r.lat!, r.lng!),
          width: isHighlighted ? 48 : 40,
          height: isHighlighted ? 48 : 40,
          child: GestureDetector(
            onTap: () {
              setState(() => _highlightedReportId = r.id);
              _showReportSheet(r);
            },
            child: Container(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isHighlighted ? Colors.amberAccent : Colors.white,
                  width: isHighlighted ? 3.5 : 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isHighlighted ? 0.35 : 0.18),
                    blurRadius: isHighlighted ? 10 : 6,
                  ),
                ],
              ),
              child: Icon(
                isExpired24h
                    ? Icons.history_rounded
                    : (isStale
                        ? Icons.history_toggle_off_rounded
                        : Icons.water_drop_outlined),
                color: Colors.white,
                size: isHighlighted ? 22 : 18,
              ),
            ),
          ),
        ),
      );
    }

    if (showFloodProne) {
      for (final z in pub.floodProneZones) {
        if (query.isNotEmpty &&
            !z.name.toLowerCase().contains(query) &&
            !z.districtName.toLowerCase().contains(query)) {
          continue;
        }
        final isConfirmedActive =
            z.status == FloodProneZoneStatus.banjirAktifTerkonfirmasi;
        final color = isConfirmedActive
            ? AppColors.statusBahaya
            : AppColors.statusSiaga;
        markers.add(
          Marker(
            point: deconflictPoint(z.lat, z.lng),
            width: 38,
            height: 38,
            child: GestureDetector(
              onTap: () => _showFloodProneSheet(z),
              child: Container(
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.18),
                      blurRadius: 6,
                    ),
                  ],
                ),
                child: Icon(
                  isConfirmedActive
                      ? Icons.warning_rounded
                      : Icons.history_toggle_off_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
        );
      }
    }

    if (showCctv) {
      for (final c in pub.cctvCameras) {
        if (query.isNotEmpty && !c.name.toLowerCase().contains(query)) continue;
        markers.add(
          Marker(
            point: deconflictPoint(c.lat, c.lng),
            width: 42,
            height: 42,
            child: GestureDetector(
              onTap: () => _showCctvSheet(c),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.cctv,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.18),
                      blurRadius: 6,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.videocam_outlined,
                  color: Colors.white,
                  size: 19,
                ),
              ),
            ),
          ),
        );
      }
    }

    if (pub.gpsPosition != null) {
      markers.add(
        Marker(
          point: LatLng(pub.gpsPosition!.latitude, pub.gpsPosition!.longitude),
          width: 24,
          height: 24,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: pub.gpsPosition != null
                  ? LatLng(
                      pub.gpsPosition!.latitude,
                      pub.gpsPosition!.longitude,
                    )
                  : _defaultCenter,
              initialZoom: _currentZoom,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.group.blastsafe',
                keepBuffer: 2,
                panBuffer: 1,
              ),
              MarkerLayer(markers: markers),
            ],
          ),

          // ── TOP SEARCH & LAYER CHIPS ─────────────────────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevatedOf(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.hairlineOf(context),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.10),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                          child: BlastSearchField(
                            controller: _searchCtrl,
                            hint: 'Cari shelter, laporan, atau CCTV...',
                            onChanged: (_) => setState(() {}),
                            onClear: () => setState(() {}),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: AppColors.surfaceElevatedOf(context),
                        borderRadius: BorderRadius.circular(14),
                        elevation: 2,
                        child: IconButton(
                          icon: Icon(
                            Icons.layers_outlined,
                            color: AppColors.textPrimaryOf(context),
                          ),
                          tooltip: 'Filter Lapisan',
                          onPressed: () => _openLayerFilterSheet(pub),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        MapLayerFilter.all,
                        MapLayerFilter.shelter,
                        MapLayerFilter.banjir,
                        MapLayerFilter.rawanBanjir,
                        MapLayerFilter.hujan,
                        MapLayerFilter.cctv,
                      ].map((f) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: BlastFilterChip(
                            label: f.label,
                            selected: pub.activeMapLayer == f,
                            onTap: () => pub.setMapLayer(f),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── RIGHT MAP CONTROLS ───────────────────────────────────────────
          Positioned(
            right: 16,
            bottom: WargaShell.overlayBottomClearance(context) + 12,
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'map_refresh',
                  backgroundColor: AppColors.surfaceElevatedOf(context),
                  foregroundColor: AppColors.primaryOf(context),
                  tooltip: 'Segarkan Data Peta',
                  onPressed: () => pub.refreshAll(),
                  child: const Icon(Icons.refresh_rounded),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'map_legend',
                  backgroundColor: AppColors.surfaceElevatedOf(context),
                  foregroundColor: AppColors.textPrimaryOf(context),
                  onPressed: _openLegendSheet,
                  child: const Icon(Icons.info_outline_rounded),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'map_zoom_in',
                  backgroundColor: AppColors.surfaceElevatedOf(context),
                  foregroundColor: AppColors.textPrimaryOf(context),
                  onPressed: () => _zoomBy(1),
                  child: const Icon(Icons.add_rounded),
                ),
                const SizedBox(height: 6),
                FloatingActionButton.small(
                  heroTag: 'map_zoom_out',
                  backgroundColor: AppColors.surfaceElevatedOf(context),
                  foregroundColor: AppColors.textPrimaryOf(context),
                  onPressed: () => _zoomBy(-1),
                  child: const Icon(Icons.remove_rounded),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'map_recenter',
                  backgroundColor: AppColors.surfaceElevatedOf(context),
                  foregroundColor: AppColors.primaryOf(context),
                  tooltip: 'Gunakan Lokasi Saya',
                  onPressed: _locatingUser
                      ? null
                      : () => _recenterToUserOrDefault(pub),
                  child: _locatingUser
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_rounded),
                ),
              ],
            ),
          ),

          // ── ATTRIBUTION PILL ─────────────────────────────────────────────
          Positioned(
            left: 16,
            bottom: WargaShell.overlayBottomClearance(context) + 66,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevatedOf(context).withOpacity(0.88),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              child: Text(
                'Peta: © OpenStreetMap',
                style: AppTypography.labelS.copyWith(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 10,
                ),
              ),
            ),
          ),

          // ── BOTTOM SHORTCUTS (DAFTAR SHELTER & DAFTAR CCTV) ──────────────
          Positioned(
            left: 16,
            right: 76,
            bottom: WargaShell.overlayBottomClearance(context) + 12,
            child: Row(
              children: [
                Expanded(
                  child: BlastSecondaryButton(
                    label: 'Daftar Shelter',
                    icon: Icons.home_work_outlined,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ShelterListScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: BlastSecondaryButton(
                    label: 'Daftar CCTV',
                    icon: Icons.videocam_outlined,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CctvListScreen(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;

  const _LegendRow({
    required this.color,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: AppTypography.bodyM)),
        ],
      ),
    );
  }
}
