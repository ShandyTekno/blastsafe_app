// lib/features/shelters/shelter_list_screen.dart
// Implementasi layar b2_daftar_shelter_evakuasi, b2_detail_shelter, dan b2_rute_evakuasi.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../../models/app_models.dart';
import '../../services/location_service.dart';
import '../public_data/public_data_controller.dart';

class ShelterListScreen extends StatefulWidget {
  const ShelterListScreen({super.key});

  @override
  State<ShelterListScreen> createState() => _ShelterListScreenState();
}

class _ShelterListScreenState extends State<ShelterListScreen> {
  final _searchCtrl = TextEditingController();
  String _filter = 'Semua';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Shelter> _filtered(List<Shelter> source) {
    final q = _searchCtrl.text.trim().toLowerCase();
    var list = source.where((s) {
      if (q.isNotEmpty &&
          !s.name.toLowerCase().contains(q) &&
          !s.address.toLowerCase().contains(q)) {
        return false;
      }
      if (_filter == 'Tersedia') return s.isAvailable;
      return true;
    }).toList();

    if (_filter == 'Terdekat') {
      list.sort((a, b) => a.distance.compareTo(b.distance));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final items = _filtered(pub.shelters);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(
        title: 'Daftar Shelter Evakuasi',
        subtitle: 'Data kapasitas terhitung dari sumber kanonik',
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.surfaceCard,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    _KpiMiniCard(
                      label: 'Total',
                      value: '${pub.totalShelters}',
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    _KpiMiniCard(
                      label: 'Tersedia',
                      value: '${pub.availableShelters}',
                      color: AppColors.statusAman,
                    ),
                    const SizedBox(width: 8),
                    _KpiMiniCard(
                      label: 'Sisa Kapasitas',
                      value: '${pub.remainingShelterCapacity}',
                      color: AppColors.infoText,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                BlastSearchField(
                  controller: _searchCtrl,
                  hint: 'Cari nama atau alamat shelter...',
                  onChanged: (_) => setState(() {}),
                  onClear: () => setState(() {}),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['Semua', 'Tersedia', 'Terdekat'].map((f) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: BlastFilterChip(
                          label: f,
                          selected: _filter == f,
                          onTap: () => setState(() => _filter = f),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: pub.isLoading && pub.shelters.isEmpty
                ? const BlastLoadingSkeleton()
                : items.isEmpty
                    ? const BlastEmptyState(
                        icon: Icons.home_work_outlined,
                        title: 'Tidak Ada Shelter',
                        description:
                            'Belum ada shelter yang sesuai dengan filter atau pencarian Anda.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (ctx, i) {
                          final s = items[i];
                          return _ShelterCard(
                            shelter: s,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ShelterDetailScreen(shelter: s),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _KpiMiniCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _KpiMiniCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.outline),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: AppTypography.titleL.copyWith(color: color),
            ),
            Text(label, style: AppTypography.bodyS),
          ],
        ),
      ),
    );
  }
}

class _ShelterCard extends StatelessWidget {
  final Shelter shelter;
  final VoidCallback onTap;

  const _ShelterCard({required this.shelter, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final remaining = (shelter.capacity - shelter.currentOccupancy).clamp(0, 99999);
    final (bg, fg) = shelter.statusLabel == 'Penuh'
        ? (AppColors.bahayaSoft, AppColors.bahayaText)
        : shelter.statusLabel == 'Hampir Penuh'
            ? (AppColors.waspadaSoft, AppColors.waspadaText)
            : (AppColors.amanSoft, AppColors.amanText);

    return BlastCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 58,
              height: 58,
              child: (shelter.imageUrl != null &&
                      shelter.imageUrl!.startsWith('http'))
                  ? CachedNetworkImage(
                      imageUrl: shelter.imageUrl!,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const _ShelterPlaceholder(),
                    )
                  : const _ShelterPlaceholder(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shelter.name,
                  style: AppTypography.titleS,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  shelter.address,
                  style: AppTypography.bodyS,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    BlastBadge(
                      label: shelter.statusLabel,
                      backgroundColor: bg,
                      foregroundColor: fg,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Sisa $remaining / ${shelter.capacity} jiwa',
                      style: AppTypography.bodyS,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.onSurfaceMuted,
          ),
        ],
      ),
    );
  }
}

class _ShelterPlaceholder extends StatelessWidget {
  const _ShelterPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.primaryContainer,
      child: const Icon(
        Icons.home_work_outlined,
        color: AppColors.primary,
        size: 26,
      ),
    );
  }
}

class ShelterDetailScreen extends StatelessWidget {
  final Shelter shelter;
  const ShelterDetailScreen({super.key, required this.shelter});

  Future<void> _confirmAndCall(BuildContext context) async {
    if (shelter.phone.trim().isEmpty || shelter.phone == '-') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor kontak shelter tidak tersedia.')),
      );
      return;
    }
    final ok = await showBlastConfirmDialog(
      context: context,
      title: 'Hubungi ${shelter.name}?',
      message:
          'Panggilan akan dibuka melalui aplikasi telepon perangkat ke nomor ${shelter.phone}.',
      confirmLabel: 'Panggil',
    );
    if (!ok) return;
    final uri = Uri(scheme: 'tel', path: shelter.phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final remaining = (shelter.capacity - shelter.currentOccupancy).clamp(0, 99999);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BlastAppBar(
        title: shelter.name,
        subtitle: shelter.type,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(BlastSafeTheme.radiusXl),
            child: SizedBox(
              height: 190,
              width: double.infinity,
              child: (shelter.imageUrl != null &&
                      shelter.imageUrl!.startsWith('http'))
                  ? CachedNetworkImage(
                      imageUrl: shelter.imageUrl!,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const _ShelterPlaceholder(),
                    )
                  : const _ShelterPlaceholder(),
            ),
          ),
          const SizedBox(height: 16),
          BlastCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(shelter.name, style: AppTypography.headlineM),
                const SizedBox(height: 6),
                SourceLabel(
                  sourceText: shelter.address,
                  icon: Icons.location_on_outlined,
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _KpiMiniCard(
                      label: 'Kapasitas',
                      value: '${shelter.capacity}',
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    _KpiMiniCard(
                      label: 'Terisi',
                      value: '${shelter.currentOccupancy}',
                      color: AppColors.statusWaspada,
                    ),
                    const SizedBox(width: 8),
                    _KpiMiniCard(
                      label: 'Sisa',
                      value: '$remaining',
                      color: AppColors.statusAman,
                    ),
                  ],
                ),
                if (shelter.distance > 0) ...[
                  const SizedBox(height: 12),
                  SourceLabel(
                    sourceText:
                        'Perkiraan jarak garis lurus: ${shelter.distance.toStringAsFixed(1)} km',
                    icon: Icons.straighten_rounded,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: BlastPrimaryButton(
                  label: 'Petunjuk Arah',
                  icon: Icons.directions_outlined,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => EvacuationRouteScreen(shelter: shelter),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BlastSecondaryButton(
                  label: 'Hubungi',
                  icon: Icons.phone_outlined,
                  onPressed: () => _confirmAndCall(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RouteStep {
  final String instruction;
  final double distanceMeters;
  final double durationSeconds;

  const _RouteStep({
    required this.instruction,
    required this.distanceMeters,
    required this.durationSeconds,
  });
}

class EvacuationRouteScreen extends StatefulWidget {
  final Shelter? shelter;
  final String? customTitle;
  final double? customLat;
  final double? customLng;
  final bool isHazardLocation;

  const EvacuationRouteScreen({
    super.key,
    required Shelter this.shelter,
  })  : customTitle = null,
        customLat = null,
        customLng = null,
        isHazardLocation = false;

  const EvacuationRouteScreen.toLocation({
    super.key,
    required String title,
    required double lat,
    required double lng,
    this.isHazardLocation = false,
  })  : shelter = null,
        customTitle = title,
        customLat = lat,
        customLng = lng;

  String get targetName => shelter?.name ?? customTitle ?? 'Lokasi Tujuan';
  double get targetLat => shelter?.lat ?? customLat ?? -5.4292;
  double get targetLng => shelter?.lng ?? customLng ?? 105.2610;

  @override
  State<EvacuationRouteScreen> createState() => _EvacuationRouteScreenState();
}

class _EvacuationRouteScreenState extends State<EvacuationRouteScreen> {
  final MapController _mapController = MapController();

  LatLng? _origin;
  List<LatLng> _polylinePoints = [];
  List<_RouteStep> _steps = [];
  double? _distanceMeters;
  double? _durationSeconds;
  String _profile = 'driving-car';
  bool _loadingRoute = true;
  bool _showSteps = false;
  String? _routeNotice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoute());
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadRoute() async {
    setState(() {
      _loadingRoute = true;
      _routeNotice = null;
    });

    final pub = context.read<PublicDataController>();
    var pos = pub.gpsPosition;
    pos ??= await LocationService.getCurrentPosition();

    if (!mounted) return;
    if (pos == null) {
      setState(() {
        _loadingRoute = false;
        _polylinePoints = [];
        _steps = [];
        _distanceMeters = null;
        _durationSeconds = null;
        _routeNotice =
            'Lokasi GPS Anda belum tersedia. Aktifkan GPS untuk menghitung rute, atau gunakan Google Maps eksternal.';
      });
      return;
    }

    final origin = LatLng(pos.latitude, pos.longitude);
    setState(() => _origin = origin);

    // Pengguna tamu langsung diberikan informasi jelas dan alternatif navigasi eksternal Google Maps.
    final currentSession = Supabase.instance.client.auth.currentSession;
    if (currentSession == null) {
      setState(() {
        _loadingRoute = false;
        _polylinePoints = [];
        _steps = [];
        _distanceMeters = null;
        _durationSeconds = null;
        _routeNotice =
            'Pratinjau rute jalan di dalam aplikasi memerlukan akun BlastSafe. Anda dapat langsung menggunakan tombol Google Maps di bawah untuk navigasi eksternal.';
      });
      return;
    }

    try {
      final resp = await Supabase.instance.client.functions
          .invoke(
            'route-directions',
            body: {
              'origin': {'lat': origin.latitude, 'lng': origin.longitude},
              'destination': {
                'lat': widget.targetLat,
                'lng': widget.targetLng,
              },
              'profile': _profile,
            },
          )
          .timeout(const Duration(seconds: 12));

      if (!mounted) return;
      final data = resp.data;
      if (data is Map && data['ok'] == true) {
        final rawCoords = (data['coordinates'] as List?) ?? const [];
        final pts = <LatLng>[];
        for (final c in rawCoords) {
          if (c is List && c.length >= 2) {
            final lat = (c[0] as num?)?.toDouble();
            final lng = (c[1] as num?)?.toDouble();
            if (lat != null && lng != null) pts.add(LatLng(lat, lng));
          }
        }
        final rawSteps = (data['steps'] as List?) ?? const [];
        final steps = rawSteps
            .whereType<Map>()
            .map(
              (s) => _RouteStep(
                instruction: s['instruction']?.toString() ?? '',
                distanceMeters:
                    (s['distanceMeters'] as num?)?.toDouble() ?? 0,
                durationSeconds:
                    (s['durationSeconds'] as num?)?.toDouble() ?? 0,
              ),
            )
            .where((s) => s.instruction.isNotEmpty)
            .toList();

        setState(() {
          _loadingRoute = false;
          _polylinePoints = pts;
          _steps = steps;
          _distanceMeters = (data['distanceMeters'] as num?)?.toDouble();
          _durationSeconds = (data['durationSeconds'] as num?)?.toDouble();
          _routeNotice = null;
        });

        if (pts.length >= 2) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            try {
              final bounds = LatLngBounds.fromPoints([
                origin,
                LatLng(widget.targetLat, widget.targetLng),
                ...pts,
              ]);
              _mapController.fitCamera(
                CameraFit.bounds(
                  bounds: bounds,
                  padding: const EdgeInsets.all(48),
                ),
              );
            } catch (_) {}
          });
        }
      } else {
        final msg = (data is Map ? data['message']?.toString() : null) ??
            'Layanan rute di dalam aplikasi belum tersedia saat ini.';
        setState(() {
          _loadingRoute = false;
          _polylinePoints = [];
          _steps = [];
          _distanceMeters = null;
          _durationSeconds = null;
          _routeNotice = msg;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingRoute = false;
        _polylinePoints = [];
        _steps = [];
        _distanceMeters = null;
        _durationSeconds = null;
        _routeNotice =
            'Layanan rute jalan di dalam aplikasi belum aktif atau tidak dapat dijangkau. Gunakan tombol Google Maps di bawah untuk navigasi eksternal.';
      });
    }
  }

  Future<void> _openExternalMaps(BuildContext context) async {
    final modeFlag = _profile == 'foot-walking' ? 'w' : 'd';
    final candidates = [
      Uri.parse(
        'google.navigation:q=${widget.targetLat},${widget.targetLng}&mode=$modeFlag',
      ),
      Uri.parse(
        'geo:${widget.targetLat},${widget.targetLng}?q=${widget.targetLat},${widget.targetLng}(${Uri.encodeComponent(widget.targetName)})',
      ),
      Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${widget.targetLat},${widget.targetLng}',
      ),
    ];

    for (final uri in candidates) {
      try {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok) return;
      } catch (_) {}
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tidak dapat membuka Google Maps atau browser navigasi di perangkat ini.',
          ),
        ),
      );
    }
  }

  String _formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  String _formatDuration(double seconds) {
    final mins = (seconds / 60).ceil();
    if (mins < 60) return '$mins mnt';
    final hrs = mins ~/ 60;
    final rem = mins % 60;
    return rem == 0 ? '$hrs jam' : '$hrs jam $rem mnt';
  }

  @override
  Widget build(BuildContext context) {
    final target = LatLng(widget.targetLat, widget.targetLng);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BlastAppBar(
        title: widget.isHazardLocation
            ? 'Rute ke Lokasi Laporan'
            : 'Petunjuk Arah Evakuasi',
        subtitle: widget.targetName,
        actions: [
          IconButton(
            tooltip: 'Muat Ulang Rute',
            onPressed: _loadingRoute ? null : _loadRoute,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(initialCenter: target, initialZoom: 15),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.group.blastsafe',
                    ),
                    if (_polylinePoints.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _polylinePoints,
                            strokeWidth: 5,
                            color: AppColors.primary,
                            borderStrokeWidth: 2,
                            borderColor: Colors.white,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        if (_origin != null)
                          Marker(
                            point: _origin!,
                            width: 24,
                            height: 24,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                              ),
                            ),
                          ),
                        Marker(
                          point: target,
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.location_on_rounded,
                            color: widget.isHazardLocation
                                ? AppColors.statusSiaga
                                : AppColors.statusAman,
                            size: 40,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      BlastFilterChip(
                        label: 'Kendaraan',
                        selected: _profile == 'driving-car',
                        onTap: () {
                          if (_profile != 'driving-car') {
                            setState(() => _profile = 'driving-car');
                            _loadRoute();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      BlastFilterChip(
                        label: 'Jalan Kaki',
                        selected: _profile == 'foot-walking',
                        onTap: () {
                          if (_profile != 'foot-walking') {
                            setState(() => _profile = 'foot-walking');
                            _loadRoute();
                          }
                        },
                      ),
                    ],
                  ),
                ),
                if (_loadingRoute)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: Card(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 10),
                                Text('Menghitung rute jalan...'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: AppColors.surfaceCard,
                border: Border(top: BorderSide(color: AppColors.outline)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_distanceMeters != null && _durationSeconds != null) ...[
                    Row(
                      children: [
                        BlastBadge(
                          label: _formatDistance(_distanceMeters!),
                          backgroundColor: AppColors.infoSoft,
                          foregroundColor: AppColors.infoText,
                          icon: Icons.straighten_rounded,
                        ),
                        const SizedBox(width: 8),
                        BlastBadge(
                          label: '± ${_formatDuration(_durationSeconds!)}',
                          backgroundColor: AppColors.amanSoft,
                          foregroundColor: AppColors.amanText,
                          icon: Icons.schedule_rounded,
                        ),
                        const Spacer(),
                        if (_steps.isNotEmpty)
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => _showSteps = !_showSteps),
                            icon: Icon(
                              _showSteps
                                  ? Icons.expand_more_rounded
                                  : Icons.directions_outlined,
                              size: 18,
                            ),
                            label: Text(
                              _showSteps ? 'Tutup Arahan' : 'Langkah (${_steps.length})',
                            ),
                          ),
                      ],
                    ),
                    if (_showSteps && _steps.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 140),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: _steps.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final st = _steps[idx];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      st.instruction,
                                      style: AppTypography.bodyS,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _formatDistance(st.distanceMeters),
                                    style: AppTypography.labelS.copyWith(
                                      color: AppColors.onSurfaceMuted,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                  ],
                  if (_routeNotice != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.waspadaSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _routeNotice!,
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.waspadaText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: widget.isHazardLocation
                          ? AppColors.bahayaSoft
                          : AppColors.infoSoft.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      widget.isHazardLocation
                          ? 'Peringatan: Tujuan merupakan lokasi laporan kejadian/banjir. Pratinjau rute tidak memetakan ketinggian genangan real-time; hindari jalur banjir.'
                          : 'Pratinjau rute jalan raya — sistem belum memetakan kondisi genangan real-time. Selalu utamakan jalur aman & ikuti arahan petugas.',
                      style: AppTypography.bodyS.copyWith(
                        color: widget.isHazardLocation
                            ? AppColors.bahayaText
                            : AppColors.infoText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  BlastPrimaryButton(
                    label: 'Buka Navigasi di Google Maps',
                    icon: Icons.open_in_new_rounded,
                    onPressed: () => _openExternalMaps(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
