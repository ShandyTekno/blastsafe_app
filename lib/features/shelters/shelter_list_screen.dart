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
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/blast_design_widgets.dart';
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
    final items = _filtered(
      pub.shelters.where((s) => s.isOperational).toList(),
    );

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(
        title: 'Daftar Shelter Evakuasi',
        subtitle: 'Data kapasitas terhitung dari sumber kanonik',
      ),
      body: Column(
        children: [
          BlastStatStrip(
            items: [
              BlastStatItem(
                label: 'Total',
                value: '${pub.totalShelters}',
                valueColor: AppColors.primaryOf(context),
              ),
              BlastStatItem(
                label: 'Tersedia',
                value: '${pub.availableShelters}',
                valueColor: AppColors.statusAman,
              ),
              BlastStatItem(
                label: 'Sisa Kapasitas',
                value: '${pub.remainingShelterCapacity}',
                valueColor: AppColors.textPrimaryOf(context),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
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
          const BlastHairlineDivider(),
          Expanded(
            child: pub.isLoading && pub.shelters.isEmpty
                ? const BlastLoadingSkeleton()
                : pub.loadError != null && pub.shelters.isEmpty
                    ? BlastErrorState(
                        title: 'Gagal Memuat Data Shelter',
                        message: pub.loadError!,
                        onRetry: pub.refreshAll,
                      )
                    : items.isEmpty
                        ? BlastEmptyState(
                            icon: Icons.home_work_outlined,
                            title: pub.totalShelters == 0
                                ? 'Belum Ada Shelter Operasional'
                                : 'Tidak Ada Shelter',
                            description: pub.totalShelters == 0
                                ? 'Saat ini belum ada lokasi pengungsian yang terverifikasi beroperasi oleh Admin/BPBD.'
                                : 'Belum ada shelter yang sesuai dengan filter atau pencarian Anda.',
                          )
                        : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: items.length,
                        separatorBuilder: (_, __) =>
                            const BlastHairlineDivider(indent: 16),
                        itemBuilder: (ctx, i) {
                          final s = items[i];
                          return _ShelterRow(
                            shelter: s,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ShelterDetailScreen(shelter: s),
                              ),
                            ),
                            onDirections: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    EvacuationRouteScreen(shelter: s),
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

class _ShelterRow extends StatelessWidget {
  final Shelter shelter;
  final VoidCallback onTap;
  final VoidCallback onDirections;

  const _ShelterRow({
    required this.shelter,
    required this.onTap,
    required this.onDirections,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = (shelter.capacity - shelter.currentOccupancy).clamp(0, 99999);
    final ratio = shelter.capacity > 0
        ? (shelter.currentOccupancy / shelter.capacity).clamp(0.0, 1.0)
        : 0.0;
    final (bg, fg, barColor) = shelter.statusLabel == 'Penuh'
        ? (AppColors.bahayaSoft, AppColors.bahayaText, AppColors.statusBahaya)
        : shelter.statusLabel == 'Hampir Penuh'
            ? (
                AppColors.waspadaSoft,
                AppColors.waspadaText,
                AppColors.statusWaspada,
              )
            : (AppColors.amanSoft, AppColors.amanText, AppColors.statusAman);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 72,
                height: 72,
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
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          shelter.name,
                          style: AppTypography.titleS.copyWith(
                            color: AppColors.textPrimaryOf(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (shelter.distance > 0) ...[
                        const SizedBox(width: 6),
                        Text(
                          shelter.distance <= 0.05
                              ? '< 50 m'
                              : '${shelter.distance.toStringAsFixed(1)} km',
                          style: AppTypography.labelS.copyWith(
                            color: AppColors.primaryOf(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    shelter.address,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 5,
                      backgroundColor: AppColors.hairlineOf(context),
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      BlastBadge(
                        label: shelter.statusLabel,
                        backgroundColor: bg,
                        foregroundColor: fg,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Sisa $remaining / ${shelter.capacity} jiwa',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.directions_outlined,
                          color: AppColors.primaryOf(context),
                          size: 20,
                        ),
                        tooltip: 'Petunjuk Arah',
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: onDirections,
                      ),
                    ],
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
    final overage = (shelter.currentOccupancy - shelter.capacity).clamp(0, 99999);
    final pct = shelter.capacity > 0
        ? ((shelter.currentOccupancy / shelter.capacity) * 100).round()
        : 0;
    final ratio = shelter.capacity > 0
        ? (shelter.currentOccupancy / shelter.capacity).clamp(0.0, 1.0)
        : 0.0;
    final pub = context.watch<PublicDataController>();
    final alternatives = pub.shelters
        .where((s) => s.id != shelter.id && s.isAvailable)
        .toList()
      ..sort((a, b) => a.distance.compareTo(b.distance));

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: shelter.name,
        subtitle: shelter.type,
      ),
      body: ListView(
        children: [
          SizedBox(
            height: 220,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shelter.name,
                  style: AppTypography.headlineM.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 6),
                SourceLabel(
                  sourceText: shelter.address,
                  icon: Icons.location_on_outlined,
                ),
                const SizedBox(height: 6),
                SourceLabel(
                  sourceText: pub.gpsPosition == null
                      ? 'Jarak menunggu lokasi GPS aktif'
                      : shelter.distance <= 0.05
                          ? 'Jarak garis lurus < 50 m (±${pub.gpsPosition!.accuracy.toInt()} m)'
                          : 'Perkiraan jarak garis lurus: ${shelter.distance.toStringAsFixed(1)} km (±${pub.gpsPosition!.accuracy.toInt()} m)',
                  icon: Icons.straighten_rounded,
                ),
                SourceLabel(
                  sourceText: (shelter.phone.trim().isNotEmpty &&
                          shelter.phone != '-')
                      ? 'Kontak posko: ${shelter.phone}'
                      : 'Kontak posko belum tersedia',
                  icon: Icons.phone_outlined,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      'Keterisian: $pct%',
                      style: AppTypography.labelM.copyWith(
                        color: overage > 0
                            ? AppColors.statusBahaya
                            : AppColors.textPrimaryOf(context),
                      ),
                    ),
                    if (overage > 0) ...[
                      const SizedBox(width: 8),
                      BlastBadge(
                        label: 'Kelebihan $overage jiwa',
                        backgroundColor: AppColors.bahayaSoft,
                        foregroundColor: AppColors.bahayaText,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 7,
                    backgroundColor: AppColors.hairlineOf(context),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      shelter.statusLabel == 'Penuh'
                          ? AppColors.statusBahaya
                          : shelter.statusLabel == 'Hampir Penuh'
                              ? AppColors.statusWaspada
                              : AppColors.statusAman,
                    ),
                  ),
                ),
              ],
            ),
          ),
          BlastStatStrip(
            items: [
              BlastStatItem(
                label: 'Kapasitas',
                value: '${shelter.capacity}',
                valueColor: AppColors.primaryOf(context),
              ),
              BlastStatItem(
                label: 'Terisi',
                value: '${shelter.currentOccupancy}',
                valueColor: AppColors.statusWaspada,
              ),
              BlastStatItem(
                label: 'Sisa',
                value: '$remaining',
                valueColor: AppColors.statusAman,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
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
                    label: (shelter.phone.trim().isNotEmpty &&
                            shelter.phone != '-')
                        ? 'Hubungi'
                        : 'Kontak Kosong',
                    icon: Icons.phone_outlined,
                    onPressed: (shelter.phone.trim().isNotEmpty &&
                            shelter.phone != '-')
                        ? () => _confirmAndCall(context)
                        : null,
                  ),
                ),
              ],
            ),
          ),
          if (shelter.lat != 0 && shelter.lng != 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 148,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.hairlineOf(context)),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Stack(
                    children: [
                      FlutterMap(
                        options: MapOptions(
                          initialCenter: LatLng(shelter.lat, shelter.lng),
                          initialZoom: 15.0,
                          interactionOptions: const InteractionOptions(
                            flags: InteractiveFlag.none,
                          ),
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.group.blastsafe',
                          ),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: LatLng(shelter.lat, shelter.lng),
                                width: 36,
                                height: 36,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: shelter.isAvailable
                                        ? AppColors.statusAman
                                        : AppColors.statusBahaya,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.home_work_outlined,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevatedOf(context)
                                .withOpacity(0.9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '© OpenStreetMap',
                            style: AppTypography.labelS.copyWith(
                              fontSize: 10,
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (alternatives.isNotEmpty) ...[
            const BlastHairlineDivider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                'Rekomendasi Shelter Alternatif Tersedia',
                style: AppTypography.titleS.copyWith(
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
            ),
            ...alternatives.take(2).map(
                  (alt) => _ShelterRow(
                    shelter: alt,
                    onTap: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => ShelterDetailScreen(shelter: alt),
                      ),
                    ),
                    onDirections: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EvacuationRouteScreen(shelter: alt),
                      ),
                    ),
                  ),
                ),
          ],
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
              decoration: BoxDecoration(
                color: AppColors.surfaceElevatedOf(context),
                border: Border(
                  top: BorderSide(color: AppColors.hairlineOf(context)),
                ),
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
                                      style: AppTypography.bodyS.copyWith(
                                        color: AppColors.textPrimaryOf(context),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _formatDistance(st.distanceMeters),
                                    style: AppTypography.labelS.copyWith(
                                      color: AppColors.textSecondaryOf(context),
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
