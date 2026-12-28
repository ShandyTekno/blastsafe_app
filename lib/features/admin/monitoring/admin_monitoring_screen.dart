// lib/features/admin/monitoring/admin_monitoring_screen.dart
// Monitoring Wilayah Admin: Peta Monitoring, Daftar Status Kecamatan, Detail Kecamatan, & Ubah Status Banjir.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../../app/shells/admin_shell.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/models/blast_models.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/blast_bottom_sheet.dart';
import '../../../core/widgets/blast_design_widgets.dart';
import '../../../core/widgets/status_badges.dart';
import '../../../models/app_models.dart';
import '../../auth/auth_controller.dart';
import '../../cctv/cctv_screens.dart';
import '../../public_data/public_data_controller.dart';
import '../../shelters/shelter_list_screen.dart';
import '../management/admin_management_controller.dart';

class AdminMonitoringScreen extends StatefulWidget {
  const AdminMonitoringScreen({super.key});

  @override
  State<AdminMonitoringScreen> createState() => _AdminMonitoringScreenState();
}

class _AdminMonitoringScreenState extends State<AdminMonitoringScreen> {
  int _modeIndex = 0; // 0 = Daftar Kecamatan, 1 = Peta Monitoring
  String _query = '';
  DistrictFloodLevel? _filterLevel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PublicDataController>().refreshAllDistrictWeatherStatuses();
    });
  }

  int _priorityRank(DistrictFloodLevel lvl) {
    switch (lvl) {
      case DistrictFloodLevel.bahaya:
        return 0;
      case DistrictFloodLevel.siaga:
        return 1;
      case DistrictFloodLevel.waspada:
        return 2;
      case DistrictFloodLevel.aman:
        return 3;
      case DistrictFloodLevel.unknown:
        return 4;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final districts = pub.districts.where((d) {
      final matchesQuery = _query.trim().isEmpty ||
          d.name.toLowerCase().contains(_query.trim().toLowerCase());
      final matchesLevel =
          _filterLevel == null || d.floodLevel == _filterLevel;
      return matchesQuery && matchesLevel;
    }).toList()
      ..sort((a, b) {
        final rankCmp =
            _priorityRank(a.floodLevel).compareTo(_priorityRank(b.floodLevel));
        if (rankCmp != 0) return rankCmp;
        return a.name.compareTo(b.name);
      });

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: AppBar(
        title: const Text('Monitoring Wilayah'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang data wilayah & BMKG',
            onPressed: () async {
              await pub.refreshAll();
              await pub.refreshAllDistrictWeatherStatuses(force: true);
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment<int>(
                  value: 0,
                  icon: Icon(Icons.list_alt_rounded),
                  label: Text('Status Kecamatan'),
                ),
                ButtonSegment<int>(
                  value: 1,
                  icon: Icon(Icons.map_outlined),
                  label: Text('Peta Monitoring'),
                ),
              ],
              selected: {_modeIndex},
              onSelectionChanged: (v) => setState(() => _modeIndex = v.first),
            ),
          ),
          if (_modeIndex == 0) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Cari kecamatan di Bandar Lampung...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _FilterPill(
                    label: 'Semua',
                    selected: _filterLevel == null,
                    onTap: () => setState(() => _filterLevel = null),
                  ),
                  ...DistrictFloodLevel.values.map(
                    (lvl) => _FilterPill(
                      label: lvl.label,
                      selected: _filterLevel == lvl,
                      onTap: () => setState(() => _filterLevel = lvl),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await pub.refreshAll();
                  await pub.refreshAllDistrictWeatherStatuses(force: true);
                },
                child: districts.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 80),
                          Center(
                            child: Text('Tidak ada kecamatan sesuai filter.'),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: EdgeInsets.only(
                          bottom: AdminShell.overlayBottomClearance(context) + 24,
                        ),
                        itemCount: districts.length,
                        separatorBuilder: (_, __) =>
                            const BlastHairlineDivider(indent: 68),
                        itemBuilder: (_, index) {
                          final d = districts[index];
                          return _DistrictTile(
                            district: d,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    DistrictMonitoringDetailScreen(district: d),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ] else
            Expanded(
              child: _AdminMonitoringMap(pub: pub),
            ),
        ],
      ),
    );
  }
}

class _AdminMonitoringMap extends StatelessWidget {
  final PublicDataController pub;
  const _AdminMonitoringMap({required this.pub});

  Widget _shelterFallbackIcon() {
    return Container(
      color: AppColors.amanSoft,
      child: const Icon(
        Icons.home_work_outlined,
        size: 20,
        color: AppColors.statusAman,
      ),
    );
  }

  void _openShelterSheet(BuildContext context, Shelter shelter) {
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
                            errorWidget: (_, __, ___) => _shelterFallbackIcon(),
                          )
                        : _shelterFallbackIcon(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shelter.name,
                        style: AppTypography.titleL.copyWith(
                          color: AppColors.textPrimaryOf(ctx),
                        ),
                      ),
                      const SizedBox(height: 4),
                      BlastBadge(
                        label: shelter.isOperational
                            ? 'Operasional'
                            : (shelter.isUnconfirmed
                                ? 'Belum terkonfirmasi'
                                : 'Nonaktif'),
                        backgroundColor: shelter.isOperational
                            ? AppColors.amanSoft
                            : (shelter.isUnconfirmed
                                ? AppColors.waspadaSoft
                                : AppColors.surfaceSubtleOf(ctx)),
                        foregroundColor: shelter.isOperational
                            ? AppColors.statusAman
                            : (shelter.isUnconfirmed
                                ? AppColors.statusWaspada
                                : AppColors.textSecondaryOf(ctx)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              shelter.address,
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(ctx),
              ),
            ),
            const SizedBox(height: 16),
            BlastPrimaryButton(
              label: 'Buka Detail Lokasi Evakuasi',
              icon: Icons.home_work_outlined,
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ShelterDetailScreen(shelter: shelter),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openCctvSheet(BuildContext context, CctvCamera cam) {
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
                Expanded(
                  child: Text(
                    cam.name,
                    style: AppTypography.titleL.copyWith(
                      color: AppColors.textPrimaryOf(ctx),
                    ),
                  ),
                ),
                CctvStatusBadge(
                  status: cam.healthStatus,
                  isPortalAvailable: cam.isActive && hasOfficialPortalUrl(cam),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              cam.address,
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(ctx),
              ),
            ),
            const SizedBox(height: 6),
            SourceLabel(sourceText: 'Penyedia: ${cam.providerName}'),
            const SizedBox(height: 16),
            BlastPrimaryButton(
              label: 'Buka Tayangan CCTV',
              icon: Icons.videocam_outlined,
              onPressed: () {
                Navigator.of(ctx).pop();
                openCctvCameraScreen(context, cam);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final center = const LatLng(-5.4294, 105.2619);
    final markers = <Marker>[
      ...pub.shelters.map(
        (s) {
          final shelterColor = s.isOperational
              ? AppColors.statusAman
              : (s.isUnconfirmed
                  ? AppColors.statusWaspada
                  : AppColors.textMutedOf(context));
          return Marker(
            point: LatLng(s.lat, s.lng),
            width: 44,
            height: 44,
            child: GestureDetector(
              onTap: () => _openShelterSheet(context, s),
              child: Tooltip(
                message: 'Lokasi Evakuasi: ${s.name}',
                child: Container(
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
                    child: (s.imageUrl != null &&
                            s.imageUrl!.startsWith('http'))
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
        },
      ),
      ...pub.cctvCameras.map(
        (c) => Marker(
          point: LatLng(c.lat, c.lng),
          width: 40,
          height: 40,
          child: GestureDetector(
            onTap: () => _openCctvSheet(context, c),
            child: Tooltip(
              message: 'CCTV: ${c.name}',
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
                  Icons.videocam,
                  size: 18,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
      ...pub.publicReports
          .where((r) => r.lat != null && r.lng != null)
          .map(
            (r) => Marker(
              point: LatLng(r.lat!, r.lng!),
              width: 36,
              height: 36,
              child: Tooltip(
                message: '${r.category.label}: ${r.location}',
                child: CircleAvatar(
                  backgroundColor: r.category == ReportCategory.banjir
                      ? AppColors.statusBahaya
                      : AppColors.statusWaspada,
                  child: const Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
    ];

    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: 12.4,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.blastsafe.app',
            ),
            MarkerLayer(markers: markers),
          ],
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: MediaQuery.paddingOf(context).bottom + 84,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.canvasOf(context),
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
              border: Border.all(color: AppColors.hairlineOf(context)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _LegendDot(
                  color: AppColors.statusAman,
                  label: 'Evakuasi (${pub.shelters.length})',
                ),
                _LegendDot(
                  color: AppColors.cctv,
                  label: 'CCTV (${pub.cctvCameras.length})',
                ),
                _LegendDot(
                  color: AppColors.statusBahaya,
                  label: 'Laporan (${pub.publicReports.length})',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: AppTypography.bodyS),
      ],
    );
  }
}

class DistrictMonitoringDetailScreen extends StatefulWidget {
  final DistrictInfo district;
  const DistrictMonitoringDetailScreen({super.key, required this.district});

  @override
  State<DistrictMonitoringDetailScreen> createState() =>
      _DistrictMonitoringDetailScreenState();
}

class _DistrictMonitoringDetailScreenState
    extends State<DistrictMonitoringDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context
          .read<AdminManagementController>()
          .loadDistrictHistory(widget.district.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final mgmt = context.watch<AdminManagementController>();

    final district = pub.districts.firstWhere(
      (d) => d.id == widget.district.id,
      orElse: () => widget.district,
    );
    final history = mgmt.historyForDistrict(district.id);
    final nearbyReports = pub.publicReports
        .where(
          (r) => r.location
              .toLowerCase()
              .contains(district.name.toLowerCase()),
        )
        .toList();
    final districtCctvs =
        pub.cctvCameras.where((c) => c.districtId == district.id).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text(district.name)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Status Resmi Saat Ini',
                        style: AppTypography.labelM.copyWith(
                          color: AppColors.onSurfaceSecondary,
                        ),
                      ),
                    ),
                    FloodStatusBadge(level: district.floodLevel),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  district.statusNote ??
                      'Belum ada catatan status tambahan untuk kecamatan ini.',
                  style: AppTypography.bodyM,
                ),
                const SizedBox(height: 8),
                Text(
                  'Diperbarui oleh: ${district.updatedByName ?? "Sistem"}'
                  '${district.updatedAt != null ? " · ${DateFormat('dd MMM yyyy HH:mm', 'id_ID').format(district.updatedAt!)}" : ""}',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.onSurfaceSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                BlastPrimaryButton(
                  label: 'Ubah Status Banjir Kecamatan',
                  icon: Icons.edit_location_alt_outlined,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          DistrictStatusEditScreen(district: district),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MiniInfoBox(
                  title: 'Laporan Terkait',
                  value: '${nearbyReports.length}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniInfoBox(
                  title: 'CCTV Wilayah',
                  value: '${districtCctvs.length}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Riwayat Perubahan Status', style: AppTypography.titleL),
          const SizedBox(height: 10),
          if (history.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                border: Border.all(color: AppColors.outline),
              ),
              child: Text(
                'Belum ada riwayat perubahan status yang tercatat.',
                style: AppTypography.bodyS.copyWith(
                  color: AppColors.onSurfaceSecondary,
                ),
              ),
            )
          else
            ...history.map(
              (h) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${h.previousLevel.label} → ${h.newLevel.label}',
                      style: AppTypography.bodyM.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(h.reason, style: AppTypography.bodyS),
                    const SizedBox(height: 6),
                    Text(
                      '${h.actorName} · ${DateFormat('dd MMM yyyy HH:mm', 'id_ID').format(h.createdAt)}',
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.onSurfaceSecondary,
                      ),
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

class DistrictStatusEditScreen extends StatefulWidget {
  final DistrictInfo district;
  const DistrictStatusEditScreen({super.key, required this.district});

  @override
  State<DistrictStatusEditScreen> createState() =>
      _DistrictStatusEditScreenState();
}

class _DistrictStatusEditScreenState extends State<DistrictStatusEditScreen> {
  late DistrictFloodLevel _selectedLevel;
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;

  static const _editableLevels = [
    DistrictFloodLevel.aman,
    DistrictFloodLevel.waspada,
    DistrictFloodLevel.siaga,
    DistrictFloodLevel.bahaya,
  ];

  @override
  void initState() {
    super.initState();
    _selectedLevel = _editableLevels.contains(widget.district.floodLevel)
        ? widget.district.floodLevel
        : DistrictFloodLevel.aman;
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Alasan perubahan status wajib diisi.'),
        ),
      );
      return;
    }

    final admin = context.read<AuthController>().session;
    final mgmt = context.read<AdminManagementController>();
    final pub = context.read<PublicDataController>();

    setState(() => _submitting = true);
    final ok = await mgmt.updateDistrictStatus(
      district: widget.district,
      newLevel: _selectedLevel,
      reason: reason,
      admin: admin,
    );
    if (ok) {
      await pub.refreshAll();
      if (_selectedLevel == DistrictFloodLevel.aman) {
        await pub.refreshAllDistrictWeatherStatuses(force: true);
      }
    }
    if (!mounted) return;
    setState(() => _submitting = false);

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Status ${widget.district.name} diperbarui ke ${_selectedLevel.label}.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal mengubah status. Pastikan Anda masuk sebagai Admin.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text('Ubah Status · ${widget.district.name}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
            ),
            child: Text(
              'Penetapan status banjir resmi hanya dapat dilakukan oleh Administrator. Perubahan akan langsung tampil pada Beranda dan Peta Warga.',
              style: AppTypography.bodyS.copyWith(color: AppColors.primaryDark),
            ),
          ),
          const SizedBox(height: 16),
          Text('Pilih Level Status Banjir', style: AppTypography.titleL),
          const SizedBox(height: 10),
          ..._editableLevels.map(
            (lvl) => RadioListTile<DistrictFloodLevel>(
              value: lvl,
              groupValue: _selectedLevel,
              onChanged: (v) {
                if (v != null) setState(() => _selectedLevel = v);
              },
              title: Row(
                children: [
                  FloodStatusBadge(level: lvl),
                  if (lvl == DistrictFloodLevel.aman) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Akhiri status manual (kembali ke BMKG)',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 12),
          Text('Alasan & Catatan Lapangan (Wajib)', style: AppTypography.titleL),
          const SizedBox(height: 8),
          TextField(
            controller: _reasonCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText:
                  'Contoh: Ketinggian air di Way Halim naik 40 cm berdasarkan pantauan CCTV dan laporan warga terverifikasi.',
            ),
          ),
          const SizedBox(height: 20),
          BlastPrimaryButton(
            label: 'Simpan Status Resmi',
            isLoading: _submitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _DistrictTile extends StatelessWidget {
  final DistrictInfo district;
  final VoidCallback onTap;

  const _DistrictTile({required this.district, required this.onTap});

  IconData _weatherIcon(String? code, DistrictFloodLevel level) {
    if (level == DistrictFloodLevel.bahaya ||
        level == DistrictFloodLevel.siaga) {
      return Icons.warning_amber_rounded;
    }
    switch (code?.trim()) {
      case '0':
        return Icons.wb_sunny_outlined;
      case '1':
      case '2':
        return Icons.wb_cloudy_outlined;
      case '60':
      case '61':
      case '63':
      case '65':
        return Icons.grain_rounded;
      case '17':
      case '95':
      case '96':
      case '99':
        return Icons.thunderstorm_outlined;
      default:
        return Icons.cloud_outlined;
    }
  }

  Color _accent(DistrictFloodLevel level) {
    switch (level) {
      case DistrictFloodLevel.bahaya:
        return AppColors.statusBahaya;
      case DistrictFloodLevel.siaga:
        return AppColors.statusSiaga;
      case DistrictFloodLevel.waspada:
        return AppColors.statusWaspada;
      case DistrictFloodLevel.aman:
        return AppColors.statusAman;
      case DistrictFloodLevel.unknown:
        return AppColors.outdated;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _accent(district.floodLevel);
    final updatedLabel = district.updatedAt != null
        ? '${DateFormat('HH:mm').format(district.updatedAt!.toUtc().add(const Duration(hours: 7)))} WIB'
        : null;
    final metaLine = [
      district.statusSource.label,
      if (updatedLabel != null) updatedLabel,
      if (district.manualNeedsReview) 'Perlu ditinjau',
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _weatherIcon(district.bmkgWeatherCode, district.floodLevel),
                color: color,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    district.name,
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    district.statusNote ??
                        district.bmkgWeatherDesc ??
                        'Belum ada catatan lapangan.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    metaLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      fontSize: 11,
                      color: district.manualNeedsReview
                          ? AppColors.statusWaspada
                          : AppColors.textMutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FloodStatusBadge(level: district.floodLevel),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _MiniInfoBox extends StatelessWidget {
  final String title;
  final String value;
  const _MiniInfoBox({required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.bodyS.copyWith(
              color: AppColors.onSurfaceSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(value, style: AppTypography.headlineM),
        ],
      ),
    );
  }
}
