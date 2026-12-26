// lib/features/home/home_screen.dart
// Implementasi Beranda 2.0 (Fase 10B.2): flat social feed terintegrasi,
// status kecamatan resmi Admin, prakiraan BMKG resmi, akses cepat, pengumuman resmi,
// dan tombol Buat Laporan (Light & Dark Mode).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../app/router/app_router.dart';
import '../../app/router/auth_guard.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/blast_feed_post.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../../models/app_models.dart';
import '../auth/auth_controller.dart';
import '../district_status/district_status_detail_screen.dart';
import '../forum/forum_controller.dart';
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

    // Gabungkan observasi warga & laporan terkini secara terintegrasi dari sumber kanonik.
    final feedItems = pub.publicReports.take(6).toList();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'home_create_report',
        onPressed: () => _openCreateReport(context),
        backgroundColor: AppColors.primaryOf(context),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_a_photo_outlined, size: 20),
        label: const Text('Lapor'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await pub.refreshAll();
            if (mounted && forum != null) {
              await forum.loadFeed(currentUserId: auth.session.userId);
            }
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              // ── HEADER MODERN & RINGKAS ──────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.primaryOf(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.shield_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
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
                  weatherDescription: pub.weatherUnavailable
                      ? (pub.weatherError ?? 'Data BMKG belum tersedia')
                      : (pub.weather?.description ?? 'Memuat cuaca BMKG...'),
                  updatedAtText: pub.weather != null
                      ? '${pub.weather!.humidity}% RH'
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
                          'Status banjir ditentukan Admin · Cuaca dari BMKG Resmi',
                          style: AppTypography.bodyS.copyWith(
                            fontSize: 11,
                            color: AppColors.textMutedOf(context),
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
              ],

              // ── AKSES CEPAT (IKON KONSISTEN & >=48DP) ─────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    _QuickShortcutCircle(
                      icon: Icons.home_work_outlined,
                      label: 'Shelter',
                      badge: '${pub.availableShelters}',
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
                      badge: pub.activeCctvCount > 0
                          ? '${pub.activeCctvCount}'
                          : null,
                      color: AppColors.cctv,
                      onTap: () {
                        pub.setMapLayer(MapLayerFilter.cctv);
                        if (widget.onSwitchTab != null) {
                          widget.onSwitchTab!(1);
                        } else {
                          Navigator.of(context).pushNamed(AppRoutes.wargaPeta);
                        }
                      },
                    ),
                    _QuickShortcutCircle(
                      icon: Icons.menu_book_outlined,
                      label: 'Panduan',
                      color: AppColors.primaryOf(context),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.guides),
                    ),
                    _QuickShortcutCircle(
                      icon: Icons.emergency_outlined,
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

              // ── PENGUMUMAN RESMI (SELALU TERLIHAT, TANPA CARD BESAR) ──────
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

              const BlastHairlineDivider(),

              // ── HEADER FEED OBSERVASI & LAPORAN WARGA ────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Observasi & Laporan Warga',
                            style: AppTypography.titleM.copyWith(
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                          Text(
                            'Laporan komunitas, terpisah dari sensor BMKG',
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
              ),

              if (feedItems.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: BlastEmptyState(
                    icon: Icons.article_outlined,
                    title: 'Belum Ada Laporan Publik',
                    description:
                        'Laporan kondisi lapangan yang telah lolos pemeriksaan akan muncul di sini.',
                  ),
                )
              else
                ...feedItems.map((r) {
                  // Sinkronkan counter like/comment dari ForumController jika tersedia.
                  final matchingForumPost = forum?.allPublicPosts
                      .where((p) => p.id == r.id)
                      .cast<ForumPost?>()
                      .firstOrElse(() => null);
                  final post =
                      matchingForumPost ?? ForumPost.fromPublicReport(r);

                  return BlastFeedPost(
                    authorName: post.authorName,
                    authorUsername: post.authorUsername,
                    authorAvatarUrl: post.authorAvatarUrl,
                    relativeTime: _formatRelative(post.createdAt),
                    description: post.description,
                    locationLabel: post.location,
                    category: post.category,
                    publicationState: post.publicationState,
                    publicationSource: post.publicationSource,
                    officialVerification: post.officialVerification,
                    mediaUrl: post.mediaUrl,
                    isVideo: post.isVideo,
                    likeCount: post.likeCount,
                    commentCount: post.commentCount,
                    isLikedByMe: post.isLikedByMe,
                    isBookmarkedByMe: post.isBookmarkedByMe,
                    hasMapCoordinates: post.lat != null && post.lng != null,
                    onTapPost: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ReportDetailScreen(post: post),
                      ),
                    ),
                    onTapLike: () async {
                      final ok =
                          await _guardCitizen(context, 'menyukai laporan');
                      if (!ok || !context.mounted || forum == null) return;
                      await forum.toggleLike(post, auth.session);
                    },
                    onTapComment: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ReportDetailScreen(post: post),
                      ),
                    ),
                    onTapBookmark: () async {
                      final ok =
                          await _guardCitizen(context, 'menyimpan laporan');
                      if (!ok || !context.mounted || forum == null) return;
                      await forum.toggleBookmark(post, auth.session);
                    },
                    onTapMap: () {
                      if (post.lat == null || post.lng == null) return;
                      pub.focusReportOnMap(r);
                      widget.onSwitchTab?.call(1);
                    },
                    onTapShare: () async {
                      final ok =
                          await _guardCitizen(context, 'membagikan laporan');
                      if (!ok) return;
                      await Share.share(
                        'Laporan ${post.category.label} di ${post.location} via BlastSafe:\n${post.description}',
                      );
                    },
                  );
                }),
            ],
          ),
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
