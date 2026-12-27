// lib/features/forum/forum_screen.dart
// Implementasi Forum Warga 2.0 (warga_forum_warga & forum_pencarian_filter).
// Feed editorial bersih tanpa form di atas feed; tombol Buat Laporan menuju halaman terpisah.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../app/router/app_router.dart';
import '../../app/router/auth_guard.dart';
import '../../app/shells/warga_shell.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/blast_feed_post.dart';
import '../../core/widgets/state_views.dart';
import '../auth/auth_controller.dart';
import '../profile/profile_sub_screens.dart';
import '../public_data/public_data_controller.dart';
import '../public_data/public_data_repository.dart';
import 'forum_controller.dart';
import 'report_detail_screen.dart';

class ForumScreenV2 extends StatefulWidget {
  final ValueChanged<int>? onSwitchTab;

  const ForumScreenV2({super.key, this.onSwitchTab});

  @override
  State<ForumScreenV2> createState() => _ForumScreenV2State();
}

class _ForumScreenV2State extends State<ForumScreenV2> {
  final _searchCtrl = TextEditingController();
  bool _showSearch = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final forum = context.read<ForumController>();
      final auth = context.read<AuthController>();
      if (forum.allPublicPosts.isEmpty && !forum.isLoading) {
        forum.loadFeed(currentUserId: auth.session.userId);
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<bool> _ensureAuthenticatedCitizen(
    BuildContext context,
    String actionDescription,
  ) {
    final auth = context.read<AuthController>();
    return AuthGuard.guardCitizenAction(
      context: context,
      session: auth.session,
      actionDescription: actionDescription,
      onRequestLogin: () {
        auth.setPendingContext(
          returnRoute: AppRoutes.wargaForum,
          actionLabel: actionDescription,
        );
        Navigator.of(context).pushNamed(AppRoutes.authEmailLogin);
      },
      onRequestRegister: () {
        auth.setPendingContext(
          returnRoute: AppRoutes.wargaForum,
          actionLabel: actionDescription,
        );
        Navigator.of(context).pushNamed(AppRoutes.authRegister);
      },
      onRequestVerifyEmail: () =>
          Navigator.of(context).pushNamed(AppRoutes.authVerifyEmail),
    );
  }

  Future<void> _openCreateReport(BuildContext context) async {
    final allowed = await _ensureAuthenticatedCitizen(
      context,
      'membuat laporan kondisi lapangan',
    );
    if (!allowed || !context.mounted) return;
    Navigator.of(context).pushNamed(AppRoutes.createReport);
  }

  void _openCategorySheet(ForumController forum) {
    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Filter Kategori Laporan', style: AppTypography.titleL),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                BlastFilterChip(
                  label: 'Semua Kategori',
                  selected: forum.selectedCategory == null,
                  onTap: () {
                    forum.setCategoryFilter(null);
                    Navigator.of(ctx).pop();
                  },
                ),
                ...ReportCategory.values.map(
                  (c) => BlastFilterChip(
                    label: c.label,
                    selected: forum.selectedCategory == c,
                    onTap: () {
                      forum.setCategoryFilter(c);
                      Navigator.of(ctx).pop();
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

  @override
  Widget build(BuildContext context) {
    final forum = context.watch<ForumController>();
    final auth = context.watch<AuthController>();
    final posts = forum.filteredPosts;
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final navClearance = WargaShell.overlayBottomClearance(context);

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: isKeyboardOpen ? 8 : navClearance + 14,
        ),
        child: FloatingActionButton.extended(
          heroTag: 'forum_create_report',
          onPressed: () => _openCreateReport(context),
          backgroundColor: AppColors.primaryOf(context),
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_a_photo_outlined, size: 20),
          label: const Text('Buat Laporan'),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ── HEADER FORUM ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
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
                              'Forum Warga',
                              style: AppTypography.headlineM.copyWith(
                                color: AppColors.textPrimaryOf(context),
                              ),
                            ),
                            Text(
                              'Diskusi & laporan lapangan Bandar Lampung',
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _showSearch
                              ? Icons.close_rounded
                              : Icons.search_rounded,
                          color: AppColors.textPrimaryOf(context),
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        tooltip: 'Cari Laporan',
                        onPressed: () {
                          setState(() {
                            _showSearch = !_showSearch;
                            if (!_showSearch) {
                              _searchCtrl.clear();
                              forum.setSearchQuery('');
                            }
                          });
                        },
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
                          color: AppColors.primaryOf(context),
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        tooltip: 'Buat Laporan',
                        onPressed: () => _openCreateReport(context),
                      ),
                    ],
                  ),
                  if (_showSearch) ...[
                    const SizedBox(height: 10),
                    BlastSearchField(
                      controller: _searchCtrl,
                      hint: 'Cari deskripsi, lokasi, atau pelapor...',
                      onChanged: forum.setSearchQuery,
                      onClear: () => forum.setSearchQuery(''),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        ...ForumStatusFilter.values.map((f) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: BlastFilterChip(
                              label: f.label,
                              selected: forum.statusFilter == f,
                              onTap: () => forum.setStatusFilter(f),
                            ),
                          );
                        }),
                        BlastFilterChip(
                          label: forum.selectedCategory?.label ?? 'Kategori',
                          icon: Icons.tune_rounded,
                          selected: forum.selectedCategory != null,
                          onTap: () => _openCategorySheet(forum),
                        ),
                        const SizedBox(width: 8),
                        BlastFilterChip(
                          label: 'Akses Jalan',
                          icon: Icons.alt_route_rounded,
                          selected: forum.roadAccessOnly,
                          onTap: forum.toggleRoadAccessFilter,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const BlastHairlineDivider(),

            // ── FEED LIST ─────────────────────────────────────────────────
            Expanded(
              child: RefreshIndicator(
                onRefresh: () =>
                    forum.loadFeed(currentUserId: auth.session.userId),
                child: forum.isLoading && posts.isEmpty
                    ? const BlastLoadingSkeleton(itemCount: 4, itemHeight: 150)
                    : forum.errorMessage != null && posts.isEmpty
                        ? BlastErrorState(
                            message: forum.errorMessage!,
                            onRetry: () => forum.loadFeed(
                              currentUserId: auth.session.userId,
                            ),
                          )
                        : posts.isEmpty
                            ? const BlastEmptyState(
                                icon: Icons.forum_outlined,
                                title: 'Belum Ada Laporan Publik',
                                description:
                                    'Belum ada laporan yang sesuai dengan filter saat ini.',
                              )
                            : ListView.builder(
                                padding: EdgeInsets.only(
                                  bottom: navClearance + 88,
                                ),
                                itemCount: posts.length,
                                itemBuilder: (ctx, i) {
                                  final post = posts[i];
                                  return BlastFeedPost(
                                    authorName: post.authorName,
                                    authorUsername: post.authorUsername,
                                    authorAvatarUrl: post.authorAvatarUrl,
                                    relativeTime: _relativeTime(post.createdAt),
                                    description: post.description,
                                    locationLabel: post.location,
                                    category: post.category,
                                    publicationState: post.publicationState,
                                    publicationSource: post.publicationSource,
                                    officialVerification:
                                        post.officialVerification,
                                    mediaUrl: post.mediaUrl,
                                    isVideo: post.isVideo,
                                    likeCount: post.likeCount,
                                    commentCount: post.commentCount,
                                    isLikedByMe: post.isLikedByMe,
                                    isBookmarkedByMe: post.isBookmarkedByMe,
                                    hasMapCoordinates:
                                        post.lat != null && post.lng != null,
                                    onTapPost: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            ReportDetailScreen(post: post),
                                      ),
                                    ),
                                    onTapAuthor: () async {
                                      final ok =
                                          await _ensureAuthenticatedCitizen(
                                        context,
                                        'melihat profil pengguna lain',
                                      );
                                      if (!ok || !context.mounted) return;
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              PublicUserProfileScreen(
                                            displayName: post.authorName,
                                            username: post.authorUsername,
                                            avatarUrl: post.authorAvatarUrl,
                                          ),
                                        ),
                                      );
                                    },
                                    onTapMap: () {
                                      if (post.lat == null ||
                                          post.lng == null) {
                                        return;
                                      }
                                      context
                                          .read<PublicDataController>()
                                          .focusReportOnMap(
                                            PublicReportItem(
                                              id: post.id,
                                              category: post.category,
                                              description: post.description,
                                              location: post.location,
                                              reporterName: post.authorName,
                                              reporterUsername:
                                                  post.authorUsername,
                                              reporterAvatarUrl:
                                                  post.authorAvatarUrl,
                                              createdAt: post.createdAt,
                                              publicationState:
                                                  post.publicationState,
                                              officialVerification:
                                                  post.officialVerification,
                                              lat: post.lat,
                                              lng: post.lng,
                                              mediaUrl: post.mediaUrl,
                                              isVideo: post.isVideo,
                                              publicationSource:
                                                  post.publicationSource,
                                            ),
                                          );
                                      widget.onSwitchTab?.call(1);
                                    },
                                    onTapLike: () async {
                                      final ok =
                                          await _ensureAuthenticatedCitizen(
                                        context,
                                        'menyukai laporan ini',
                                      );
                                      if (!ok || !context.mounted) return;
                                      await forum.toggleLike(
                                        post,
                                        auth.session,
                                      );
                                    },
                                    onTapComment: () =>
                                        Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            ReportDetailScreen(post: post),
                                      ),
                                    ),
                                    onTapShare: () async {
                                      final ok =
                                          await _ensureAuthenticatedCitizen(
                                        context,
                                        'membagikan laporan ini',
                                      );
                                      if (!ok) return;
                                      await Share.share(
                                        'Laporan ${post.category.label} di ${post.location} via BlastSafe:\n${post.description}',
                                      );
                                    },
                                    onTapBookmark: () async {
                                      final ok =
                                          await _ensureAuthenticatedCitizen(
                                        context,
                                        'menyimpan laporan ini',
                                      );
                                      if (!ok || !context.mounted) return;
                                      await forum.toggleBookmark(
                                        post,
                                        auth.session,
                                      );
                                    },
                                    onTapMore: () async {
                                      final ok =
                                          await _ensureAuthenticatedCitizen(
                                        context,
                                        'melaporkan konten yang melanggar',
                                      );
                                      if (!ok || !context.mounted) return;
                                      showAbuseReportSheet(
                                        context,
                                        targetType: 'report',
                                        targetId: post.id,
                                      );
                                    },
                                  );
                                },
                              ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _relativeTime(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    return DateFormat('dd MMM', 'id_ID').format(t);
  }
}
