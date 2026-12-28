// lib/features/home/home_screen.dart
// Implementasi Beranda 2.0 (Fase 10B.2): flat social feed terintegrasi,
// status kecamatan resmi Admin, prakiraan BMKG resmi, akses cepat, pengumuman resmi,
// dan tombol Buat Laporan (Light & Dark Mode).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/router/app_router.dart';
import '../../app/router/auth_guard.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/blast_brand_logo.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../../models/app_models.dart';
import '../../services/open_meteo_service.dart';
import '../auth/auth_controller.dart';
import '../cctv/cctv_screens.dart';
import '../district_status/district_status_detail_screen.dart';
import '../forum/forum_controller.dart';
import '../forum/forum_models.dart';
import '../forum/report_detail_screen.dart';
import '../guides/guides_screen.dart';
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
      } else if (pub.weather == null && !pub.isWeatherLoading) {
        pub.fetchWeatherForSelectedDistrict();
      }
      final forum = Provider.of<ForumController?>(context, listen: false);
      final auth = context.read<AuthController>();
      if (forum != null && forum.allPublicPosts.isEmpty && !forum.isLoading) {
        forum.loadFeed(currentUserId: auth.session.userId);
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

  Future<bool> _guardCitizen(BuildContext context, String actionDesc) {
    final auth = context.read<AuthController>();
    return AuthGuard.guardCitizenAction(
      context: context,
      session: auth.session,
      actionDescription: actionDesc,
      onRequestLogin: () {
        auth.setPendingContext(
          returnRoute: AppRoutes.wargaRoot,
          actionLabel: actionDesc,
        );
        Navigator.of(context).pushNamed(AppRoutes.authEmailLogin);
      },
      onRequestRegister: () {
        auth.setPendingContext(
          returnRoute: AppRoutes.wargaRoot,
          actionLabel: actionDesc,
        );
        Navigator.of(context).pushNamed(AppRoutes.authRegister);
      },
      onRequestVerifyEmail: () =>
          Navigator.of(context).pushNamed(AppRoutes.authVerifyEmail),
    );
  }

  Future<void> _openCreateReport(BuildContext context) async {
    final ok = await _guardCitizen(context, 'membuat laporan kondisi lapangan');
    if (!ok || !context.mounted) return;
    Navigator.of(context).pushNamed(AppRoutes.createReport);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final pub = context.watch<PublicDataController>();
    final forum = Provider.of<ForumController?>(context);
    final notifCtrl = Provider.of<NotificationController?>(context);
    final district = pub.selectedDistrict;
    final unreadCount = notifCtrl != null
        ? notifCtrl.unreadCount(auth.session)
        : pub.unreadAnnouncementCount;

    // Maksimal 3 update warga ringkas di Beranda (Forum tetap menjadi pusat feed lengkap).
    final compactUpdates = pub.publicReports.take(3).toList();
    final availableSheltersList = pub.shelters.where((s) => s.isAvailable).toList()
      ..sort((a, b) => a.distance.compareTo(b.distance));
    final nearestShelter =
        availableSheltersList.isNotEmpty ? availableSheltersList.first : null;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              pub.refreshAll(),
              if (forum != null)
                forum.loadFeed(currentUserId: auth.session.userId),
            ]).timeout(
              const Duration(seconds: 15),
              onTimeout: () => <void>[],
            );
          },
          child: ListView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 96,
            ),
            children: [
              // ── HEADER MODERN & RINGKAS ──────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                child: Row(
                  children: [
                    const BlastBrandLogo(size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'BlastSafe',
                            style: AppTypography.titleL.copyWith(
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                          InkWell(
                            onTap: () => _openDistrictSelector(context, pub),
                            borderRadius: BorderRadius.circular(6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 13,
                                  color: AppColors.primaryOf(context),
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    'Kec. ${district.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.bodyS.copyWith(
                                      color: AppColors.textSecondaryOf(context),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: AppColors.textMutedOf(context),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.my_location_rounded,
                        size: 21,
                        color: AppColors.textPrimaryOf(context),
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      tooltip: 'Perbarui Lokasi GPS',
                      onPressed: pub.refreshGpsAndWeather,
                    ),
                    Stack(
                      children: [
                        IconButton(
                          icon: Icon(
                            Icons.notifications_outlined,
                            size: 23,
                            color: AppColors.textPrimaryOf(context),
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          tooltip: 'Pusat Notifikasi',
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.notifications),
                        ),
                        if (unreadCount > 0)
                          Positioned(
                            right: 8,
                            top: 8,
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
              ),

              if (pub.gpsPermissionDenied || pub.gpsServiceDisabled)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtleOf(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_off_outlined,
                          size: 16,
                          color: AppColors.textSecondaryOf(context),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'GPS tidak aktif. Pilih kecamatan pantauan secara manual di atas.',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              if (pub.loadError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                  child: BlastOfflineBanner(onRetry: pub.refreshAll),
                ),

              // ── HERO CUACA BMKG & STATUS RESMI KECAMATAN ──────────────────
              if (pub.isLoading && pub.districts.isEmpty)
                const BlastLoadingSkeleton(itemCount: 2, itemHeight: 110)
              else ...[
                BlastHeroWeatherBanner(
                  districtName: district.name,
                  floodLevel: district.floodLevel,
                  temperatureText: pub.weather != null
                      ? '${pub.weather!.temperature.round()}°'
                      : '--°',
                  weatherDescription: pub.weather != null
                      ? pub.weather!.description
                      : (pub.isWeatherLoading && !pub.weatherUnavailable
                          ? 'Memuat cuaca BMKG...'
                          : (pub.weatherError ?? 'Data BMKG belum tersedia')),
                  updatedAtText: pub.weather != null
                      ? '${pub.weather!.humidity.toInt()}% RH · ${DateFormat('HH:mm').format(pub.weather!.lastUpdated.toUtc().add(const Duration(hours: 7)))} WIB'
                      : null,
                  weatherUnavailable: pub.weatherUnavailable,
                  onTapDistrict: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            DistrictStatusDetailScreen(district: district),
                      ),
                    );
                  },
                  onTapWeather: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const WeatherDetailScreen(),
                      ),
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          district.isManualOverride
                              ? 'Status wilayah ditetapkan Admin · Cuaca dari BMKG Resmi'
                              : 'Status wilayah & cuaca disinkronkan otomatis dari BMKG Resmi',
                          style: AppTypography.bodyS.copyWith(
                            fontSize: 11,
                            color: AppColors.textMutedOf(context),
                          ),
                        ),
                      ),
                      if (pub.weatherUnavailable ||
                          (pub.weather == null && !pub.isWeatherLoading))
                        InkWell(
                          onTap: pub.fetchWeatherForSelectedDistrict,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 4,
                              horizontal: 6,
                            ),
                            child: Text(
                              'Coba Lagi',
                              style: AppTypography.labelS.copyWith(
                                color: AppColors.primaryOf(context),
                              ),
                            ),
                          ),
                        ),
                      InkWell(
                        onTap: () => _openDistrictSelector(context, pub),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 4,
                          ),
                          child: Text(
                            'Ganti Kec.',
                            style: AppTypography.labelS.copyWith(
                              color: AppColors.primaryOf(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (pub.openMeteo != null && pub.openMeteo!.hourly.isNotEmpty)
                  _HomeHourlyForecastStrip(
                    forecast: pub.openMeteo!,
                    onTapDetail: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const WeatherDetailScreen(),
                        ),
                      );
                    },
                  ),
              ],

              // ── PERINGATAN RESMI BMKG & PENGUMUMAN PENTING ADMIN ───────────
              if (pub.announcements.isNotEmpty) ...[
                const BlastHairlineDivider(),
                InkWell(
                  onTap: () =>
                      Navigator.of(context).pushNamed(AppRoutes.notifications),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    color: AppColors.isDark(context)
                        ? AppColors.primaryDarkMode.withOpacity(0.12)
                        : AppColors.infoSoft.withOpacity(0.45),
                    child: Row(
                      children: [
                        Icon(
                          Icons.campaign_outlined,
                          size: 20,
                          color: AppColors.primaryOf(context),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                pub.announcements.first.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.titleS.copyWith(
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              Text(
                                pub.announcements.first.message,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.textSecondaryOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMutedOf(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // ── MENU AKSES CEPAT (4 IKON, TANPA BADGE ANGKA) ───────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    _QuickShortcutCircle(
                      icon: Icons.home_work_outlined,
                      label: 'Shelter',
                      color: AppColors.statusAman,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ShelterListScreen(),
                        ),
                      ),
                    ),
                    _QuickShortcutCircle(
                      icon: Icons.videocam_outlined,
                      label: 'CCTV',
                      color: AppColors.cctv,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CctvListScreen(),
                        ),
                      ),
                    ),
                    _QuickShortcutCircle(
                      icon: Icons.menu_book_outlined,
                      label: 'Panduan',
                      color: AppColors.primaryOf(context),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.guides),
                    ),
                    _QuickShortcutCircle(
                      icon: Icons.crisis_alert_rounded,
                      label: 'Darurat',
                      color: AppColors.statusBahaya,
                      onTap: () {
                        if (widget.onSwitchTab != null) {
                          widget.onSwitchTab!(3);
                        } else {
                          Navigator.of(context)
                              .pushNamed(AppRoutes.wargaDarurat);
                        }
                      },
                    ),
                  ],
                ),
              ),

              // ── RINGKASAN SITUASI WILAYAH (UNIFIED 2×2 CARD) ───────────────
              const BlastHairlineDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ringkasan Situasi Wilayah',
                      style: AppTypography.titleM.copyWith(
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                    Text(
                      'Cakupan data: Kota Bandar Lampung',
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _HomeUnifiedSummaryCard(
                  activeReportsCount: pub.activeMapReports.length,
                  disruptedRoadCount: pub.activeRoadDisruptions.length,
                  availableSheltersCount: pub.totalShelters,
                  registeredCctvCount: pub.activeCctvCount,
                ),
              ),

              // ── PETA SITUASI SEKITAR ──────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Peta Situasi Sekitar',
                        style: AppTypography.titleM.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        if (widget.onSwitchTab != null) {
                          widget.onSwitchTab!(1);
                        } else {
                          Navigator.of(context).pushNamed(AppRoutes.wargaPeta);
                        }
                      },
                      icon: const Icon(Icons.map_outlined, size: 16),
                      label: const Text('Buka Peta'),
                    ),
                  ],
                ),
              ),
              _HomeMiniMapPreview(
                pub: pub,
                onOpenMap: () {
                  if (widget.onSwitchTab != null) {
                    widget.onSwitchTab!(1);
                  } else {
                    Navigator.of(context).pushNamed(AppRoutes.wargaPeta);
                  }
                },
              ),

              // ── KONDISI AKSES JALAN ───────────────────────────────────────
              const SizedBox(height: 16),
              const BlastHairlineDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kondisi Akses Jalan',
                            style: AppTypography.titleM.copyWith(
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                          Text(
                            'Gangguan lalu lintas terkait banjir (maks. 24 jam)',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (pub.activeRoadDisruptions.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtleOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.hairlineOf(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          color: AppColors.statusAman,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Belum ada laporan gangguan akses jalan.',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...pub.activeRoadDisruptions.take(3).map(
                      (r) => _HomeRoadDisruptionTile(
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

              // ── WILAYAH RAWAN BANJIR (RIWAYAT TERDOKUMENTASI) ───────────────
              if (pub.floodProneZones.isNotEmpty) ...[
                const SizedBox(height: 12),
                const BlastHairlineDivider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Wilayah Rawan Banjir',
                              style: AppTypography.titleM.copyWith(
                                color: AppColors.textPrimaryOf(context),
                              ),
                            ),
                            Text(
                              'Riwayat genangan terdokumentasi (bukan status banjir aktif)',
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          pub.setMapLayer(MapLayerFilter.rawanBanjir);
                          if (widget.onSwitchTab != null) {
                            widget.onSwitchTab!(1);
                          } else {
                            Navigator.of(context)
                                .pushNamed(AppRoutes.wargaPeta);
                          }
                        },
                        child: const Text('Lihat Peta'),
                      ),
                    ],
                  ),
                ),
                ...pub.floodProneZones.map(
                  (z) => _HomeFloodProneTile(
                    zone: z,
                    onTap: () => _openFloodProneDetail(context, z),
                  ),
                ),
              ],

              // ── PANTAUAN CCTV (TANPA AUTOPLAY) ────────────────────────────
              if (pub.cctvCameras.isNotEmpty) ...[
                const SizedBox(height: 12),
                const BlastHairlineDivider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pantauan CCTV',
                              style: AppTypography.titleM.copyWith(
                                color: AppColors.textPrimaryOf(context),
                              ),
                            ),
                            Text(
                              'Kamera jalan resmi · Ketuk untuk membuka tayangan',
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CctvListScreen(),
                          ),
                        ),
                        child: const Text('Semua CCTV'),
                      ),
                    ],
                  ),
                ),
                ...pub.cctvCameras.where((c) => c.isActive).take(3).map(
                      (cam) => _HomeCctvQuickTile(
                        camera: cam,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CctvDetailScreen(camera: cam),
                          ),
                        ),
                      ),
                    ),
              ],

              // ── SHELTER TERDEKAT YANG TERSEDIA ───────────────────────────
              if (nearestShelter != null) ...[
                const SizedBox(height: 16),
                const BlastHairlineDivider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lokasi Evakuasi Terdekat',
                          style: AppTypography.titleM.copyWith(
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ShelterListScreen(),
                          ),
                        ),
                        child: const Text('Semua Shelter'),
                      ),
                    ],
                  ),
                ),
                _HomeNearestShelterTile(
                  shelter: nearestShelter,
                  hasGps: pub.gpsPosition != null,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ShelterDetailScreen(shelter: nearestShelter),
                    ),
                  ),
                  onDirections: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          EvacuationRouteScreen(shelter: nearestShelter),
                    ),
                  ),
                ),
              ],

              // ── UPDATE WARGA TERBARU (COMPACT PREVIEW MAKS 3) ────────────
              const SizedBox(height: 8),
              const BlastHairlineDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Update Warga Terbaru',
                                style: AppTypography.titleM.copyWith(
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              Text(
                                'Ringkasan laporan komunitas, terpisah dari BMKG',
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.textSecondaryOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            if (widget.onSwitchTab != null) {
                              widget.onSwitchTab!(2);
                            } else {
                              Navigator.of(context)
                                  .pushNamed(AppRoutes.wargaForum);
                            }
                          },
                          child: const Text('Lihat Semua'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => _openCreateReport(context),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtleOf(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.hairlineOf(context),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.add_a_photo_outlined,
                              size: 18,
                              color: AppColors.primaryOf(context),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Laporkan kondisi banjir atau hujan di sekitar Anda...',
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.textSecondaryOf(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Lapor',
                              style: AppTypography.labelM.copyWith(
                                color: AppColors.primaryOf(context),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (compactUpdates.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: BlastEmptyState(
                    icon: Icons.article_outlined,
                    title: 'Belum Ada Laporan Publik',
                    description:
                        'Laporan kondisi lapangan yang telah dipublikasikan akan tampil di sini.',
                  ),
                )
              else
                ...compactUpdates.map((r) {
                  final matchingForumPost = forum?.allPublicPosts
                      .where((p) => p.id == r.id)
                      .cast<ForumPost?>()
                      .firstOrElse(() => null);
                  final post =
                      matchingForumPost ?? ForumPost.fromPublicReport(r);
                  return _CompactCitizenUpdateRow(
                    post: post,
                    relativeTime: _formatRelative(post.createdAt),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ReportDetailScreen(post: post),
                      ),
                    ),
                  );
                }),

              // ── PANDUAN KESIAPSIAGAAN RELEVAN ────────────────────────────
              const SizedBox(height: 8),
              _RelevantPreparednessTile(
                floodLevel: district.floodLevel,
                onTap: () {
                  final initialTab =
                      (district.floodLevel == DistrictFloodLevel.siaga ||
                              district.floodLevel == DistrictFloodLevel.bahaya)
                          ? 1
                          : 0;
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => GuidesScreenV2(initialTab: initialTab),
                    ),
                  );
                },
              ),
              const SizedBox(height: 108),
            ],
          ),
        ),
      ),
    );
  }

  void _openFloodProneDetail(BuildContext context, FloodProneZone z) {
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
                  DateFormat('dd MMM yyyy', 'id_ID').format(z.incidentDate),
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
              'Sumber: ${z.sourceName} · ${z.verificationStatus}',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textMutedOf(ctx),
              ),
            ),
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: () {
                final uri = Uri.tryParse(z.sourceUrl);
                if (uri != null) {
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text('Buka Sumber Berita (${z.sourceName})'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatRelative(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    return DateFormat('dd MMM', 'id_ID').format(t);
  }
}

class _QuickShortcutCircle extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? badge;
  final Color color;
  final VoidCallback onTap;

  const _QuickShortcutCircle({
    required this.icon,
    required this.label,
    this.badge,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withOpacity(
                        AppColors.isDark(context) ? 0.18 : 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  if (badge != null)
                    Positioned(
                      right: -4,
                      top: -2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelS.copyWith(
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension _FirstOrElseExt<E> on Iterable<E> {
  E firstOrElse(E Function() orElse) {
    final it = iterator;
    if (it.moveNext()) return it.current;
    return orElse();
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

class _HomeFloodProneTile extends StatelessWidget {
  final FloodProneZone zone;
  final VoidCallback onTap;

  const _HomeFloodProneTile({
    required this.zone,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isActive =
        zone.status == FloodProneZoneStatus.banjirAktifTerkonfirmasi;
    final badgeColor =
        isActive ? AppColors.statusBahaya : AppColors.statusSiaga;
    final softColor = isActive ? AppColors.bahayaSoft : AppColors.siagaSoft;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: softColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isActive
                    ? Icons.warning_rounded
                    : Icons.history_toggle_off_rounded,
                color: badgeColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    zone.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    'Kec. ${zone.districtName} · 24 Des 2026 · ${zone.sourceName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            BlastBadge(
              label: isActive ? 'Aktif' : 'Riwayat',
              backgroundColor: softColor,
              foregroundColor: badgeColor,
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeHourlyForecastStrip extends StatelessWidget {
  final OpenMeteoForecast forecast;
  final VoidCallback onTapDetail;

  const _HomeHourlyForecastStrip({
    required this.forecast,
    required this.onTapDetail,
  });

  IconData _weatherIcon(int code) {
    if (code == 0) return Icons.wb_sunny_outlined;
    if (code <= 2) return Icons.wb_cloudy_outlined;
    if (code == 3 || code == 45 || code == 48) return Icons.cloud_outlined;
    if (code >= 51 && code <= 67) return Icons.grain_rounded;
    if (code >= 80 && code <= 82) return Icons.umbrella_outlined;
    if (code >= 95) return Icons.thunderstorm_outlined;
    return Icons.cloud_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final peak = forecast.peakRainHour;
    final items = forecast.hourly.take(12).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtleOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairlineOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.water_drop_outlined,
                  size: 15,
                  color: AppColors.primaryOf(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    peak != null
                        ? 'Puncak peluang hujan: ${DateFormat('HH.mm').format(peak.time)} WIB (${peak.precipitationProbability}%)'
                        : 'Prakiraan per jam & peluang hujan (WIB)',
                    style: AppTypography.labelS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: onTapDetail,
                  child: Text(
                    'Detail',
                    style: AppTypography.labelS.copyWith(
                      color: AppColors.primaryOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final h = items[i];
                  return Container(
                    width: 62,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevatedOf(ctx),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.hairlineOf(ctx)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          DateFormat('HH.mm').format(h.time),
                          style: AppTypography.bodyS.copyWith(
                            fontSize: 11,
                            color: AppColors.textSecondaryOf(ctx),
                          ),
                        ),
                        Icon(
                          _weatherIcon(h.weatherCode),
                          size: 18,
                          color: h.precipitationProbability >= 60
                              ? AppColors.primaryOf(ctx)
                              : AppColors.textSecondaryOf(ctx),
                        ),
                        Text(
                          '${h.temperatureC.round()}°C',
                          style: AppTypography.labelS.copyWith(
                            fontSize: 11,
                            color: AppColors.textPrimaryOf(ctx),
                          ),
                        ),
                        Text(
                          '${h.precipitationProbability}%',
                          style: AppTypography.bodyS.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: h.precipitationProbability >= 60
                                ? AppColors.primaryOf(ctx)
                                : AppColors.textMutedOf(ctx),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeMiniMapPreview extends StatelessWidget {
  final PublicDataController pub;
  final VoidCallback onOpenMap;

  const _HomeMiniMapPreview({
    required this.pub,
    required this.onOpenMap,
  });

  @override
  Widget build(BuildContext context) {
    final center = pub.gpsPosition != null
        ? LatLng(pub.gpsPosition!.latitude, pub.gpsPosition!.longitude)
        : const LatLng(-5.4292, 105.2610);

    final markers = <Marker>[
      ...pub.shelters
          .where((s) =>
              (s.isOperational || s.isUnconfirmed) && s.lat != 0 && s.lng != 0)
          .take(8)
          .map(
            (s) => Marker(
              point: LatLng(s.lat, s.lng),
              width: 24,
              height: 24,
              child: Container(
                decoration: BoxDecoration(
                  color: s.isOperational
                      ? AppColors.statusAman
                      : AppColors.statusWaspada,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Icon(
                  Icons.home_work_outlined,
                  color: Colors.white,
                  size: 13,
                ),
              ),
            ),
          ),
      ...pub.activeMapReports
          .where((r) => r.lat != null && r.lng != null && !r.isExpiredForActiveMap())
          .take(8)
          .map(
            (r) => Marker(
              point: LatLng(r.lat!, r.lng!),
              width: 22,
              height: 22,
              child: Container(
                decoration: BoxDecoration(
                  color: r.category == ReportCategory.banjir
                      ? AppColors.statusSiaga
                      : AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Icon(
                  Icons.water_drop_outlined,
                  color: Colors.white,
                  size: 12,
                ),
              ),
            ),
          ),
      if (pub.gpsPosition != null)
        Marker(
          point: center,
          width: 18,
          height: 18,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
          ),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 164,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.hairlineOf(context)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Stack(
            children: [
              RepaintBoundary(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: 12.2,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.group.blastsafe',
                      keepBuffer: 1,
                      panBuffer: 0,
                    ),
                    MarkerLayer(markers: markers),
                  ],
                ),
              ),
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(onTap: onOpenMap),
                ),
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
                    color: AppColors.surfaceElevatedOf(context).withOpacity(0.9),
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
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryOf(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Ketuk untuk Peta Penuh',
                    style: AppTypography.labelS.copyWith(color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 108),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeNearestShelterTile extends StatelessWidget {
  final Shelter shelter;
  final bool hasGps;
  final VoidCallback onTap;
  final VoidCallback onDirections;

  const _HomeNearestShelterTile({
    required this.shelter,
    required this.hasGps,
    required this.onTap,
    required this.onDirections,
  });

  @override
  Widget build(BuildContext context) {
    final distanceLabel = !hasGps
        ? 'Lokasi belum aktif'
        : shelter.distance <= 0.05
            ? '< 50 m'
            : '${shelter.distance.toStringAsFixed(1)} km';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 64,
                height: 64,
                child: (shelter.imageUrl != null &&
                        shelter.imageUrl!.startsWith('http'))
                    ? CachedNetworkImage(
                        imageUrl: shelter.imageUrl!,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Container(
                          color: AppColors.surfaceSubtleOf(context),
                          child: Icon(
                            Icons.home_work_outlined,
                            color: AppColors.primaryOf(context),
                          ),
                        ),
                      )
                    : Container(
                        color: AppColors.surfaceSubtleOf(context),
                        child: Icon(
                          Icons.home_work_outlined,
                          color: AppColors.primaryOf(context),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shelter.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$distanceLabel · ${shelter.summaryDisplayLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(
                Icons.directions_outlined,
                color: AppColors.primaryOf(context),
              ),
              tooltip: 'Petunjuk Arah',
              onPressed: onDirections,
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactCitizenUpdateRow extends StatelessWidget {
  final ForumPost post;
  final String relativeTime;
  final VoidCallback onTap;

  const _CompactCitizenUpdateRow({
    required this.post,
    required this.relativeTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasMedia = post.mediaUrl != null && post.mediaUrl!.startsWith('http');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                if (hasMedia) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: post.isVideo
                          ? Container(
                              color: Colors.black87,
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                              ),
                            )
                          : CachedNetworkImage(
                              imageUrl: post.mediaUrl!,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Container(
                                color: AppColors.surfaceSubtleOf(context),
                                child: Icon(
                                  Icons.image_outlined,
                                  color: AppColors.textMutedOf(context),
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          BlastBadge(
                            label: post.category.label,
                            backgroundColor: AppColors.siagaSoft,
                            foregroundColor: AppColors.siagaText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              relativeTime,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textMutedOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        post.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyM.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        post.location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMutedOf(context),
                ),
              ],
            ),
          ),
        ),
        const BlastHairlineDivider(indent: 16),
      ],
    );
  }
}

class _RelevantPreparednessTile extends StatelessWidget {
  final DistrictFloodLevel floodLevel;
  final VoidCallback onTap;

  const _RelevantPreparednessTile({
    required this.floodLevel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isUrgent = floodLevel == DistrictFloodLevel.siaga ||
        floodLevel == DistrictFloodLevel.bahaya;
    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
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
                color: (isUrgent
                        ? AppColors.statusSiaga
                        : AppColors.primaryOf(context))
                    .withOpacity(0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isUrgent
                    ? Icons.warning_amber_rounded
                    : Icons.menu_book_outlined,
                color: isUrgent
                    ? AppColors.statusSiaga
                    : AppColors.primaryOf(context),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isUrgent
                        ? 'Panduan Keselamatan Saat Banjir'
                        : 'Panduan Kesiapsiagaan Banjir',
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    isUrgent
                        ? 'Matikan listrik, amankan keluarga, dan cek jalur evakuasi.'
                        : 'Siapkan tas siaga darurat dan kenali shelter terdekat.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textMutedOf(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeUnifiedSummaryCard extends StatelessWidget {
  final int activeReportsCount;
  final int disruptedRoadCount;
  final int availableSheltersCount;
  final int registeredCctvCount;

  const _HomeUnifiedSummaryCard({
    required this.activeReportsCount,
    required this.disruptedRoadCount,
    required this.availableSheltersCount,
    required this.registeredCctvCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairlineOf(context)),
      ),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _SummaryQuadCell(
                    icon: Icons.warning_amber_rounded,
                    accent: AppColors.statusSiaga,
                    value: '$activeReportsCount',
                    title: 'Laporan Aktif',
                    subtitle: 'Laporan warga terkini',
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AppColors.hairlineOf(context),
                ),
                Expanded(
                  child: _SummaryQuadCell(
                    icon: Icons.alt_route_rounded,
                    accent: AppColors.statusBahaya,
                    value: '$disruptedRoadCount',
                    title: 'Akses Terganggu',
                    subtitle: '24 jam terakhir',
                  ),
                ),
              ],
            ),
          ),
          const BlastHairlineDivider(),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _SummaryQuadCell(
                    icon: Icons.home_work_outlined,
                    accent: AppColors.statusAman,
                    value: '$availableSheltersCount',
                    title: 'Lokasi Evakuasi',
                    subtitle: 'Lokasi evakuasi tercatat',
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AppColors.hairlineOf(context),
                ),
                Expanded(
                  child: _SummaryQuadCell(
                    icon: Icons.videocam_outlined,
                    accent: AppColors.cctv,
                    value: '$registeredCctvCount',
                    title: 'CCTV Terdaftar',
                    subtitle: 'Pantauan jalan publik',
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

class _SummaryQuadCell extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String value;
  final String title;
  final String subtitle;

  const _SummaryQuadCell({
    required this.icon,
    required this.accent,
    required this.value,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 17, color: accent),
              ),
              const SizedBox(width: 10),
              Text(
                value,
                style: AppTypography.headlineM.copyWith(
                  color: AppColors.textPrimaryOf(context),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.titleS.copyWith(
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyS.copyWith(
              color: AppColors.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeRoadDisruptionTile extends StatelessWidget {
  final PublicReportItem report;
  final String relativeTime;
  final VoidCallback onTap;

  const _HomeRoadDisruptionTile({
    required this.report,
    required this.relativeTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isImpassable =
        report.roadAccessStatus == RoadAccessStatus.impassable;
    final badgeColor =
        isImpassable ? AppColors.statusBahaya : AppColors.statusSiaga;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: badgeColor.withOpacity(0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.alt_route_rounded,
                size: 20,
                color: badgeColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          report.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleS.copyWith(
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          report.roadAccessStatus.label,
                          style: AppTypography.bodyS.copyWith(
                            color: badgeColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    report.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$relativeTime · ${report.roadAccessFreshness.label}',
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textMutedOf(context),
                    ),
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

class _HomeCctvQuickTile extends StatelessWidget {
  final CctvCamera camera;
  final VoidCallback onTap;

  const _HomeCctvQuickTile({
    required this.camera,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isLive = camera.healthStatus == CctvStreamStatus.live;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.cctv.withOpacity(0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.videocam_outlined,
                color: AppColors.cctv,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    camera.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    camera.address.isNotEmpty
                        ? camera.address
                        : camera.providerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isLive
                    ? AppColors.amanSoft
                    : AppColors.surfaceSubtleOf(context),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                isLive ? 'LIVE' : 'Portal Resmi',
                style: AppTypography.bodyS.copyWith(
                  color: isLive
                      ? AppColors.amanText
                      : AppColors.textSecondaryOf(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
