// lib/features/home/home_screen.dart
// Implementasi Beranda 2.0 (warga_beranda) + DistrictSelectorSheet (b1_pemilihan_lokasi_kecamatan).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../../models/app_models.dart';
import '../auth/auth_controller.dart';
import '../district_status/district_status_detail_screen.dart';
import '../forum/forum_models.dart';
import '../forum/report_detail_screen.dart';
import '../notifications/notification_controller.dart';
import '../public_data/public_data_controller.dart';
import '../public_data/public_data_repository.dart';
import '../shelters/shelter_list_screen.dart';
import '../weather/weather_detail_screen.dart';

class HomeScreenV2 extends StatefulWidget {
  final ValueChanged<int>? onSwitchTab;

  const HomeScreenV2({super.key, this.onSwitchTab});

  @override
  State<HomeScreenV2> createState() => _HomeScreenV2State();
}

class _HomeScreenV2State extends State<HomeScreenV2> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pub = context.read<PublicDataController>();
      if (pub.districts.isEmpty && !pub.isLoading) {
        pub.initialize();
      }
    });
  }

  void _openDistrictSelector(BuildContext context, PublicDataController pub) {
    showBlastBottomSheet<void>(
      context: context,
      builder: (_) => _DistrictSelectorSheet(
        districts: pub.districts,
        selectedId: pub.selectedDistrictId,
        onSelected: (id) {
          Navigator.of(context).pop();
          pub.selectDistrict(id);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final pub = context.watch<PublicDataController>();
    final notifCtrl = Provider.of<NotificationController?>(context);
    final district = pub.selectedDistrict;
    final unreadCount = notifCtrl != null
        ? notifCtrl.unreadCount(auth.session)
        : pub.unreadAnnouncementCount;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: pub.refreshAll,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              // ── TOP BAR ──────────────────────────────────────────────────
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.shield_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('BlastSafe', style: AppTypography.titleM),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '2.0',
                                style: AppTypography.labelS.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        InkWell(
                          onTap: () => _openDistrictSelector(context, pub),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 13,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  'Kec. ${district.name}',
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodyS.copyWith(
                                    color: AppColors.onSurface,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: AppColors.onSurfaceSecondary,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.my_location_rounded, size: 20),
                    tooltip: 'Perbarui Lokasi GPS',
                    onPressed: pub.refreshGpsAndWeather,
                  ),
                  Stack(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.notifications_outlined,
                          size: 22,
                        ),
                        tooltip: 'Pusat Notifikasi',
                        onPressed: () => Navigator.of(context)
                            .pushNamed(AppRoutes.notifications),
                      ),
                      if (unreadCount > 0)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            decoration: const BoxDecoration(
                              color: AppColors.statusBahaya,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              unreadCount > 9 ? '9+' : '$unreadCount',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── GREETING & SUBTITLE ──────────────────────────────────────
              if (!auth.session.isGuest) ...[
                Text(
                  'Halo, ${auth.session.displayName ?? 'Warga'}',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Pantauan Terkini',
                      style: AppTypography.headlineM,
                    ),
                  ),
                  if (pub.lastSyncedAt != null)
                    SourceLabel(
                      sourceText: DateFormat('HH:mm').format(pub.lastSyncedAt!),
                      icon: Icons.schedule_rounded,
                    ),
                ],
              ),

              if (pub.gpsPermissionDenied || pub.gpsServiceDisabled) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.outdatedSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_off_outlined,
                        size: 18,
                        color: AppColors.outdatedText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'GPS tidak aktif/ditolak. Anda tetap bisa memilih kecamatan secara manual di atas.',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.outdatedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (pub.loadError != null) ...[
                const SizedBox(height: 12),
                BlastOfflineBanner(
                  onRetry: pub.refreshAll,
                ),
              ],

              const SizedBox(height: 14),

              // ── KARTU STATUS BANJIR RESMI KECAMATAN ──────────────────────
              if (pub.isLoading && pub.districts.isEmpty)
                const BlastLoadingSkeleton(itemCount: 2, itemHeight: 120)
              else ...[
                _DistrictStatusCard(
                  district: district,
                  onDetail: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            DistrictStatusDetailScreen(district: district),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),

                // ── KARTU CUACA BMKG ───────────────────────────────────────
                _BmkgWeatherCard(
                  districtName: district.name,
                  pub: pub,
                  onDetail: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const WeatherDetailScreen(),
                      ),
                    );
                  },
                ),
              ],

              const SizedBox(height: 22),

              // ── AKSES CEPAT ──────────────────────────────────────────────
              const BlastSectionHeader(
                title: 'Akses Cepat',
                subtitle: 'Layanan & mitigasi darurat',
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 2.1,
                children: [
                  BlastQuickActionTile(
                    icon: Icons.home_work_outlined,
                    title: 'Shelter',
                    subtitle: '${pub.availableShelters} tersedia',
                    iconColor: AppColors.statusAman,
                    iconBgColor: AppColors.amanSoft,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ShelterListScreen(),
                      ),
                    ),
                  ),
                  BlastQuickActionTile(
                    icon: Icons.videocam_outlined,
                    title: 'CCTV Publik',
                    subtitle: pub.activeCctvCount > 0
                        ? '${pub.activeCctvCount} kamera'
                        : 'Pantau peta CCTV',
                    iconColor: AppColors.cctv,
                    iconBgColor: AppColors.purpleSoft,
                    onTap: () {
                      pub.setMapLayer(MapLayerFilter.cctv);
                      if (widget.onSwitchTab != null) {
                        widget.onSwitchTab!(1);
                      } else {
                        Navigator.of(context).pushNamed(AppRoutes.wargaPeta);
                      }
                    },
                  ),
                  BlastQuickActionTile(
                    icon: Icons.menu_book_outlined,
                    title: 'Panduan Banjir',
                    subtitle: 'Pra, saat & pasca',
                    iconColor: AppColors.primary,
                    iconBgColor: AppColors.infoSoft,
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.guides),
                  ),
                  BlastQuickActionTile(
                    icon: Icons.emergency_outlined,
                    title: 'Kontak Darurat',
                    subtitle: 'BPBD, SAR & 112',
                    iconColor: AppColors.statusBahaya,
                    iconBgColor: AppColors.bahayaSoft,
                    onTap: () {
                      if (widget.onSwitchTab != null) {
                        widget.onSwitchTab!(3);
                      } else {
                        Navigator.of(context).pushNamed(AppRoutes.wargaDarurat);
                      }
                    },
                  ),
                ],
              ),

              // ── PENGUMUMAN RESMI ─────────────────────────────────────────
              if (pub.announcements.isNotEmpty) ...[
                const SizedBox(height: 22),
                BlastSectionHeader(
                  title: 'Pengumuman Resmi',
                  actionLabel: 'Semua',
                  onAction: () =>
                      Navigator.of(context).pushNamed(AppRoutes.notifications),
                ),
                const SizedBox(height: 10),
                _AnnouncementBannerCard(
                  announcement: pub.announcements.first,
                  onTap: () =>
                      Navigator.of(context).pushNamed(AppRoutes.notifications),
                ),
              ],

              // ── OBSERVASI WARGA TERDEKAT (TERPISAH DARI BMKG) ────────────
              const SizedBox(height: 22),
              const BlastSectionHeader(
                title: 'Observasi Warga Terdekat',
                subtitle: 'Laporan komunitas, bukan sensor resmi BMKG',
              ),
              const SizedBox(height: 10),
              if (pub.nearbyCommunityObservations.isEmpty)
                const BlastCard(
                  child: Text(
                    'Belum ada observasi warga terbaru di sekitar wilayah Anda.',
                    style: AppTypography.bodyS,
                  ),
                )
              else
                SizedBox(
                  height: 274,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: pub.nearbyCommunityObservations.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (ctx, i) {
                      final obs = pub.nearbyCommunityObservations[i];
                      return SizedBox(
                        width: 280,
                        child: _ObservationCard(
                          report: obs,
                          relativeTime: _formatRelative(obs.createdAt),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReportDetailScreen(
                                post: ForumPost.fromPublicReport(obs),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

              // ── LAPORAN TERKINI ──────────────────────────────────────────
              const SizedBox(height: 22),
              BlastSectionHeader(
                title: 'Laporan Terkini',
                actionLabel: 'Lihat Semua',
                onAction: () {
                  if (widget.onSwitchTab != null) {
                    widget.onSwitchTab!(2);
                  } else {
                    Navigator.of(context).pushNamed(AppRoutes.wargaForum);
                  }
                },
              ),
              const SizedBox(height: 10),
              if (pub.publicReports.isEmpty)
                const BlastEmptyState(
                  icon: Icons.article_outlined,
                  title: 'Belum Ada Laporan Publik',
                  description:
                      'Laporan kondisi lapangan yang telah lolos pemeriksaan akan muncul di sini.',
                )
              else
                ...pub.publicReports.take(3).map(
                      (r) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _CompactReportCard(
                          report: r,
                          relativeTime: _formatRelative(r.createdAt),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReportDetailScreen(
                                post: ForumPost.fromPublicReport(r),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatRelative(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    return DateFormat('dd MMM', 'id_ID').format(t);
  }
}

class _DistrictStatusCard extends StatelessWidget {
  final DistrictInfo district;
  final VoidCallback onDetail;

  const _DistrictStatusCard({
    required this.district,
    required this.onDetail,
  });

  @override
  Widget build(BuildContext context) {
    final borderAccent = switch (district.floodLevel) {
      DistrictFloodLevel.aman => AppColors.statusAman,
      DistrictFloodLevel.waspada => AppColors.statusWaspada,
      DistrictFloodLevel.siaga => AppColors.statusSiaga,
      DistrictFloodLevel.bahaya => AppColors.statusBahaya,
      DistrictFloodLevel.unknown => AppColors.outdated,
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusXl),
        border: Border.all(color: borderAccent.withOpacity(0.45), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FloodStatusBadge(
                      level: district.floodLevel,
                      showPrefix: true,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Kec. ${district.name}',
                      style: AppTypography.titleL,
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: onDetail,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('Detail'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            (district.statusNote != null && district.statusNote!.isNotEmpty)
                ? district.statusNote!
                : (district.floodLevel == DistrictFloodLevel.unknown
                    ? 'Status resmi kecamatan ini belum diperbarui oleh admin. Tetap pantau informasi cuaca dan laporan sekitar.'
                    : 'Pantau terus pembaruan resmi dari admin daerah dan ikuti panduan keselamatan.'),
            style: AppTypography.bodyM.copyWith(
              color: AppColors.onSurfaceSecondary,
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              const SourceLabel(
                sourceText: 'Status Resmi Admin',
                icon: Icons.verified_user_outlined,
              ),
              const Spacer(),
              if (district.updatedAt != null)
                Text(
                  DateFormat('dd MMM, HH:mm', 'id_ID')
                      .format(district.updatedAt!),
                  style: AppTypography.bodyS,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BmkgWeatherCard extends StatelessWidget {
  final String districtName;
  final PublicDataController pub;
  final VoidCallback onDetail;

  const _BmkgWeatherCard({
    required this.districtName,
    required this.pub,
    required this.onDetail,
  });

  @override
  Widget build(BuildContext context) {
    final w = pub.weather;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, Color(0xFF132F63)],
        ),
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusXl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_outlined,
                      size: 14,
                      color: AppColors.accentCyan,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      pub.weatherFromCache
                          ? 'BMKG · Data Cache Offline'
                          : 'Sumber Resmi BMKG',
                      style: AppTypography.labelS.copyWith(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: onDetail,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 36),
                ),
                child: const Text('Detail Cuaca →'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (w == null || pub.weatherUnavailable)
            Row(
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  color: Colors.white70,
                  size: 32,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    pub.weatherError ??
                        'Data prakiraan cuaca BMKG untuk $districtName belum tersedia saat ini.',
                    style: AppTypography.bodyM.copyWith(color: Colors.white70),
                  ),
                ),
              ],
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '${w.temperature.toInt()}°',
                  style: AppTypography.displayMobile.copyWith(
                    color: Colors.white,
                    fontSize: 40,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        w.description,
                        style: AppTypography.titleM.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '$districtName · Prakiraan wilayah grid BMKG',
                        style: AppTypography.bodyS.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _WeatherMiniStat(
                    label: 'Kelembapan',
                    value: '${w.humidity.toInt()}%',
                  ),
                  _WeatherMiniStat(
                    label: 'Angin',
                    value: '${w.windSpeed.toInt()} km/jam',
                  ),
                  _WeatherMiniStat(
                    label: 'Arah',
                    value: w.windDirection,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeatherMiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _WeatherMiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.bodyS.copyWith(color: Colors.white60),
        ),
        Text(
          value,
          style: AppTypography.titleS.copyWith(color: Colors.white),
        ),
      ],
    );
  }
}

class _AnnouncementBannerCard extends StatelessWidget {
  final AdminNotification announcement;
  final VoidCallback onTap;

  const _AnnouncementBannerCard({
    required this.announcement,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return BlastCard(
      color: AppColors.infoSoft.withOpacity(0.55),
      border: Border.all(color: AppColors.primary.withOpacity(0.25)),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.campaign_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(announcement.title, style: AppTypography.titleS),
                const SizedBox(height: 4),
                Text(
                  announcement.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.onSurface,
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

class _ObservationCard extends StatelessWidget {
  final PublicReportItem report;
  final String relativeTime;
  final VoidCallback onTap;

  const _ObservationCard({
    required this.report,
    required this.relativeTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasMedia =
        report.mediaUrl != null && report.mediaUrl!.startsWith('http');
    final hasAvatar = report.reporterAvatarUrl != null &&
        report.reporterAvatarUrl!.startsWith('http');

    return BlastCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── MEDIA THUMBNAIL ───────────────────────────────────────
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            child: SizedBox(
              height: 112,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasMedia && !report.isVideo)
                    CachedNetworkImage(
                      imageUrl: report.mediaUrl!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        color: AppColors.outlineSubtle,
                        child: const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                      errorWidget: (_, __, ___) => _mediaFallback(),
                    )
                  else if (hasMedia && report.isVideo)
                    Container(
                      color: AppColors.primaryDark,
                      child: const Center(
                        child: Icon(
                          Icons.play_circle_fill_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                    )
                  else
                    _mediaFallback(),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: BlastBadge(
                      label: report.category.label,
                      backgroundColor: AppColors.infoSoft.withOpacity(0.95),
                      foregroundColor: AppColors.infoText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ── CONTENT ───────────────────────────────────────────────
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: AppColors.primaryContainer,
                        backgroundImage: hasAvatar
                            ? CachedNetworkImageProvider(
                                report.reporterAvatarUrl!,
                              )
                            : null,
                        child: !hasAvatar
                            ? Text(
                                report.reporterName.trim().isNotEmpty
                                    ? report.reporterName
                                        .trim()[0]
                                        .toUpperCase()
                                    : 'W',
                                style: AppTypography.labelS.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              report.reporterName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.labelM.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${report.reporterUsername != null ? '@${report.reporterUsername} · ' : ''}$relativeTime',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyS.copyWith(
                                fontSize: 11,
                                color: AppColors.onSurfaceMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    report.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.onSurface,
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 13,
                        color: AppColors.onSurfaceMuted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          report.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyS.copyWith(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  PublicationBadge(
                    state: report.publicationState,
                    source: report.publicationSource,
                    verification: report.officialVerification,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mediaFallback() {
    return Container(
      color: AppColors.outlineSubtle,
      child: const Center(
        child: Icon(
          Icons.image_outlined,
          color: AppColors.onSurfaceMuted,
          size: 28,
        ),
      ),
    );
  }
}

class _CompactReportCard extends StatelessWidget {
  final PublicReportItem report;
  final String relativeTime;
  final VoidCallback onTap;

  const _CompactReportCard({
    required this.report,
    required this.relativeTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasMedia =
        report.mediaUrl != null && report.mediaUrl!.startsWith('http');
    final hasAvatar = report.reporterAvatarUrl != null &&
        report.reporterAvatarUrl!.startsWith('http');

    return BlastCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: AppColors.primaryContainer,
                backgroundImage: hasAvatar
                    ? CachedNetworkImageProvider(report.reporterAvatarUrl!)
                    : null,
                child: !hasAvatar
                    ? Text(
                        report.reporterName.trim().isNotEmpty
                            ? report.reporterName.trim()[0].toUpperCase()
                            : 'W',
                        style: AppTypography.labelM.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.reporterName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleS,
                    ),
                    Text(
                      '${report.reporterUsername != null ? '@${report.reporterUsername} · ' : ''}$relativeTime',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.onSurfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              BlastBadge(
                label: report.category.label,
                backgroundColor: AppColors.siagaSoft,
                foregroundColor: AppColors.siagaText,
              ),
            ],
          ),
          if (hasMedia) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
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
                        placeholder: (_, __) => Container(
                          color: AppColors.outlineSubtle,
                          child: const Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          color: AppColors.outlineSubtle,
                          child: const Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: AppColors.onSurfaceMuted,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            report.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyM,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 14,
                color: AppColors.onSurfaceMuted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  report.location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyS,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: PublicationBadge(
                  state: report.publicationState,
                  source: report.publicationSource,
                  verification: report.officialVerification,
                ),
              ),
              Text(
                'Detail →',
                style: AppTypography.labelM.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DistrictSelectorSheet extends StatefulWidget {
  final List<DistrictInfo> districts;
  final String selectedId;
  final ValueChanged<String> onSelected;

  const _DistrictSelectorSheet({
    required this.districts,
    required this.selectedId,
    required this.onSelected,
  });

  @override
  State<_DistrictSelectorSheet> createState() => _DistrictSelectorSheetState();
}

class _DistrictSelectorSheetState extends State<_DistrictSelectorSheet> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = widget.districts
        .where((d) => d.name.toLowerCase().contains(q))
        .toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Pilih Kecamatan Pantauan', style: AppTypography.titleL),
          const SizedBox(height: 4),
          const Text(
            'Memilih kecamatan hanya mengubah tampilan pantauan, bukan lokasi GPS Anda.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyS,
          ),
          const SizedBox(height: 12),
          BlastSearchField(
            controller: _searchCtrl,
            hint: 'Cari nama kecamatan...',
            onChanged: (_) => setState(() {}),
            onClear: () => setState(() {}),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (ctx, i) {
                final d = filtered[i];
                final isSelected = d.id == widget.selectedId;
                return ListTile(
                  onTap: () => widget.onSelected(d.id),
                  title: Text('Kec. ${d.name}', style: AppTypography.titleS),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FloodStatusBadge(level: d.floodLevel),
                      if (isSelected) ...[
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.primary,
                        ),
                      ],
                    ],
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
