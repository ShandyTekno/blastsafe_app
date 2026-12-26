// lib/features/shelters/shelter_list_screen.dart
// Implementasi layar b2_daftar_shelter_evakuasi, b2_detail_shelter, dan b2_rute_evakuasi.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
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

class EvacuationRouteScreen extends StatelessWidget {
  final Shelter shelter;
  const EvacuationRouteScreen({super.key, required this.shelter});

  Future<void> _openExternalMaps(BuildContext context) async {
    final candidates = [
      Uri.parse(
        'google.navigation:q=${shelter.lat},${shelter.lng}&mode=d',
      ),
      Uri.parse(
        'geo:${shelter.lat},${shelter.lng}?q=${shelter.lat},${shelter.lng}(${Uri.encodeComponent(shelter.name)})',
      ),
      Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${shelter.lat},${shelter.lng}',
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

  @override
  Widget build(BuildContext context) {
    final target = LatLng(shelter.lat, shelter.lng);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BlastAppBar(
        title: 'Petunjuk Arah Evakuasi',
        subtitle: shelter.name,
      ),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              options: MapOptions(initialCenter: target, initialZoom: 15),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.group.blastsafe',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: target,
                      width: 44,
                      height: 44,
                      child: const Icon(
                        Icons.location_on_rounded,
                        color: AppColors.statusAman,
                        size: 40,
                      ),
                    ),
                  ],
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
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.waspadaSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Rute perjalanan di dalam aplikasi belum tersedia (peta hanya menampilkan titik tujuan). Gunakan tombol Google Maps di bawah untuk navigasi eksternal, dan tetap waspadai kondisi genangan.',
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.waspadaText,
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
