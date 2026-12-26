// lib/features/forum/forum_screen.dart
// Implementasi Forum Warga 2.0 (warga_forum_warga & forum_pencarian_filter).
// Feed editorial bersih tanpa form di atas feed; tombol Buat Laporan menuju halaman terpisah.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../app/router/app_router.dart';
import '../../app/router/auth_guard.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../auth/auth_controller.dart';
import '../profile/profile_sub_screens.dart';
import '../public_data/public_data_controller.dart';
import '../public_data/public_data_repository.dart';
import 'forum_controller.dart';
import 'forum_models.dart';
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

    return Scaffold(
      backgroundColor: AppColors.surfaceCard,
      body: SafeArea(
        child: Column(
          children: [
            // ── HEADER FORUM ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Forum Warga', style: AppTypography.headlineM),
                            Text(
                              'Laporan langsung & kondisi lapangan Bandar Lampung',
                              style: AppTypography.bodyS,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _showSearch ? Icons.close_rounded : Icons.search_rounded,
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
                      const SizedBox(width: 4),
                      ElevatedButton.icon(
                        onPressed: () => _openCreateReport(context),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Buat Laporan'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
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
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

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
                            : ListView.separated(
                                itemCount: posts.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (ctx, i) {
                                  final post = posts[i];
                                  return _ForumPostItem(
                                    post: post,
                                    onTapDetail: () => Navigator.of(context).push(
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
                                          ),
                                        ),
                                      );
                                    },
                                    onTapLocation: () {
                                      if (post.lat == null ||
                                          post.lng == null) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Lokasi peta tidak tersedia untuk laporan ini.',
                                            ),
                                          ),
                                        );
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
                                              createdAt: post.createdAt,
                                              publicationState:
                                                  post.publicationState,
                                              officialVerification:
                                                  post.officialVerification,
                                              lat: post.lat,
                                              lng: post.lng,
                                              mediaUrl: post.mediaUrl,
                                              publicationSource:
                                                  post.publicationSource,
                                            ),
                                          );
                                      widget.onSwitchTab?.call(1);
                                    },
                                    onLike: () async {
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
                                    onComment: () async {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              ReportDetailScreen(post: post),
                                        ),
                                      );
                                    },
                                    onShare: () async {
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
                                    onBookmark: () async {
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
                                    onReportAbuse: () async {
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
}

class _ForumPostItem extends StatelessWidget {
  final ForumPost post;
  final VoidCallback onTapDetail;
  final VoidCallback onTapAuthor;
  final VoidCallback onTapLocation;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onShare;
  final VoidCallback onBookmark;
  final VoidCallback onReportAbuse;

  const _ForumPostItem({
    required this.post,
    required this.onTapDetail,
    required this.onTapAuthor,
    required this.onTapLocation,
    required this.onLike,
    required this.onComment,
    required this.onShare,
    required this.onBookmark,
    required this.onReportAbuse,
  });

  String _relativeTime(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    return DateFormat('dd MMM', 'id_ID').format(t);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTapDetail,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onTapAuthor,
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: AppColors.primaryContainer,
                    child: Text(
                      post.authorName.isNotEmpty
                          ? post.authorName[0].toUpperCase()
                          : 'W',
                      style: AppTypography.titleS.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: onTapAuthor,
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                post.authorName,
                                style: AppTypography.titleS,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (post.authorEmailVerified) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_outlined,
                                size: 15,
                                color: AppColors.primary,
                              ),
                            ],
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '@${post.authorUsername} · ${_relativeTime(post.createdAt)}',
                                style: AppTypography.bodyS,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          BlastBadge(
                            label: post.category.label,
                            backgroundColor: AppColors.siagaSoft,
                            foregroundColor: AppColors.siagaText,
                          ),
                          PublicationBadge(
                            state: post.publicationState,
                            source: post.publicationSource,
                            verification: post.officialVerification,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: AppColors.onSurfaceSecondary,
                  ),
                  tooltip: 'Opsi lainnya',
                  onPressed: onReportAbuse,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(post.description, style: AppTypography.bodyM),
            const SizedBox(height: 8),
            InkWell(
              onTap: onTapLocation,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      post.location,
                      style: AppTypography.labelM.copyWith(
                        color: AppColors.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            if (post.mediaUrl != null &&
                post.mediaUrl!.startsWith('http') &&
                !post.isVideo) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CachedNetworkImage(
                    imageUrl: post.mediaUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(
                      color: AppColors.surface,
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
            Row(
              children: [
                _ActionCounterButton(
                  icon: post.isLikedByMe
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: post.isLikedByMe
                      ? AppColors.statusBahaya
                      : AppColors.onSurfaceSecondary,
                  countText: '${post.likeCount}',
                  onTap: onLike,
                ),
                const SizedBox(width: 18),
                _ActionCounterButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  color: AppColors.onSurfaceSecondary,
                  countText: '${post.commentCount}',
                  onTap: onComment,
                ),
                const SizedBox(width: 18),
                _ActionCounterButton(
                  icon: Icons.share_outlined,
                  color: AppColors.onSurfaceSecondary,
                  onTap: onShare,
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    post.isBookmarkedByMe
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: post.isBookmarkedByMe
                        ? AppColors.primary
                        : AppColors.onSurfaceSecondary,
                    size: 20,
                  ),
                  tooltip: 'Simpan',
                  onPressed: onBookmark,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionCounterButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String? countText;
  final VoidCallback onTap;

  const _ActionCounterButton({
    required this.icon,
    required this.color,
    this.countText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: color),
            if (countText != null) ...[
              const SizedBox(width: 5),
              Text(countText!, style: AppTypography.bodyS.copyWith(color: color)),
            ],
          ],
        ),
      ),
    );
  }
}
