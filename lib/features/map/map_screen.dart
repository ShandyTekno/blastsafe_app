// lib/features/map/map_screen.dart
// Implementasi Peta Interaktif 2.0 (warga_peta_interaktif + b2_filter_lapisan_peta
// + b2_peta_*_terpilih) menggunakan flutter_map.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/status_badges.dart';
import '../../models/app_models.dart';
import '../cctv/cctv_screens.dart';
import '../public_data/public_data_controller.dart';
import '../public_data/public_data_repository.dart';
import '../shelters/shelter_list_screen.dart';

class MapScreenV2 extends StatefulWidget {
  final ValueChanged<int>? onSwitchTab;

  const MapScreenV2({super.key, this.onSwitchTab});

  @override
  State<MapScreenV2> createState() => _MapScreenV2State();
}

class _MapScreenV2State extends State<MapScreenV2> {
  final MapController _mapController = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  // Default Bandar Lampung center
  static const LatLng _defaultCenter = LatLng(-5.4292, 105.2610);
  double _currentZoom = 13.0;
  bool _locatingUser = false;
  String? _highlightedReportId;

  @override
  void dispose() {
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
              label: 'Shelter Evakuasi (foto bangunan + status kapasitas)',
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
    final remaining = (shelter.capacity - shelter.currentOccupancy).clamp(0, 99999);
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
              'Status: ${shelter.statusLabel} · Sisa $remaining / ${shelter.capacity} jiwa',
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
    final isStale = report.isStaleWeather();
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
                  label: report.category.label,
                  backgroundColor: isStale
                      ? AppColors.outdatedSoft
                      : AppColors.siagaSoft,
                  foregroundColor:
                      isStale ? AppColors.outdatedText : AppColors.siagaText,
                ),
                const SizedBox(width: 8),
                if (isStale)
                  const BlastBadge(
                    label: 'Belum Diperbarui',
                    backgroundColor: AppColors.outdatedSoft,
                    foregroundColor: AppColors.outdatedText,
                    icon: Icons.history_toggle_off_rounded,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(report.description, style: AppTypography.titleS),
            const SizedBox(height: 6),
            SourceLabel(
              sourceText: '${report.reporterName} · ${report.location}',
              timestampText: DateFormat('dd MMM, HH:mm', 'id_ID')
                  .format(report.createdAt),
            ),
            if (isStale) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.outdatedSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Informasi belum diperbarui; kondisi saat ini belum diketahui.',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.outdatedText,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            PublicationBadge(
              state: report.publicationState,
              source: report.publicationSource,
              verification: report.officialVerification,
            ),
            const SizedBox(height: 16),
            BlastPrimaryButton(
              label: 'Lihat Laporan di Forum',
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.onSwitchTab?.call(2);
              },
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
      for (final s in pub.shelters) {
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
        final shelterColor = s.statusLabel == 'Penuh'
            ? AppColors.statusBahaya
            : s.statusLabel == 'Hampir Penuh'
                ? AppColors.statusWaspada
                : AppColors.statusAman;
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

    for (final r in pub.publicReports) {
      if (r.lat == null || r.lng == null) continue;
      if (query.isNotEmpty &&
          !r.description.toLowerCase().contains(query) &&
          !r.location.toLowerCase().contains(query)) {
        continue;
      }
      final matchesLayer = switch (layer) {
        MapLayerFilter.all => true,
        MapLayerFilter.banjir => r.category == ReportCategory.banjir,
        MapLayerFilter.hujan => r.category == ReportCategory.hujan,
        MapLayerFilter.potensiBanjir =>
          r.category == ReportCategory.potensiBanjir,
        MapLayerFilter.cuacaEkstrem =>
          r.category == ReportCategory.cuacaEkstrem,
        MapLayerFilter.gangguanJalan =>
          r.category == ReportCategory.gangguanJalan,
        MapLayerFilter.kondisiPulih =>
          r.category == ReportCategory.kondisiPulih,
        _ => false,
      };
      if (!matchesLayer) continue;

      final isStale = r.isStaleWeather();
      final isHighlighted = r.id == _highlightedReportId;
      final color = isStale
          ? AppColors.outdated
          : (r.category == ReportCategory.banjir
              ? AppColors.statusSiaga
              : AppColors.primary);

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
                isStale
                    ? Icons.history_toggle_off_rounded
                    : Icons.water_drop_outlined,
                color: Colors.white,
                size: isHighlighted ? 22 : 18,
              ),
            ),
          ),
        ),
      );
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
      backgroundColor: AppColors.surface,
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
                            color: AppColors.surfaceCard,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.08),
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
                        color: AppColors.surfaceCard,
                        borderRadius: BorderRadius.circular(14),
                        elevation: 2,
                        child: IconButton(
                          icon: const Icon(Icons.layers_outlined),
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
            bottom: 84,
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'map_refresh',
                  backgroundColor: AppColors.surfaceCard,
                  foregroundColor: AppColors.primary,
                  tooltip: 'Segarkan Data Peta',
                  onPressed: () => pub.refreshAll(),
                  child: const Icon(Icons.refresh_rounded),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'map_legend',
                  backgroundColor: AppColors.surfaceCard,
                  foregroundColor: AppColors.onSurface,
                  onPressed: _openLegendSheet,
                  child: const Icon(Icons.info_outline_rounded),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'map_zoom_in',
                  backgroundColor: AppColors.surfaceCard,
                  foregroundColor: AppColors.onSurface,
                  onPressed: () => _zoomBy(1),
                  child: const Icon(Icons.add_rounded),
                ),
                const SizedBox(height: 6),
                FloatingActionButton.small(
                  heroTag: 'map_zoom_out',
                  backgroundColor: AppColors.surfaceCard,
                  foregroundColor: AppColors.onSurface,
                  onPressed: () => _zoomBy(-1),
                  child: const Icon(Icons.remove_rounded),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'map_recenter',
                  backgroundColor: AppColors.surfaceCard,
                  foregroundColor: AppColors.primary,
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

          // ── BOTTOM SHORTCUTS (DAFTAR SHELTER & DAFTAR CCTV) ──────────────
          Positioned(
            left: 16,
            right: 76,
            bottom: 18,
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
