// lib/features/forum/report_detail_screen.dart
// Implementasi forum_detail_postingan, forum_fullscreen_media,
// forum_komentar_balasan, dan forum_laporkan_konten.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/router/auth_guard.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/status_badges.dart';
import '../../widgets/video_player_widget.dart';
import '../auth/auth_controller.dart';
import '../profile/profile_sub_screens.dart';
import 'forum_controller.dart';
import 'forum_models.dart';

class ReportDetailScreen extends StatefulWidget {
  final ForumPost post;
  const ReportDetailScreen({super.key, required this.post});

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  final _commentCtrl = TextEditingController();
  final _commentsKey = GlobalKey();
  ForumComment? _replyingTo;
  bool _isSendingComment = false;
  bool _hasCommentText = false;

  @override
  void initState() {
    super.initState();
    _commentCtrl.addListener(_onCommentChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ForumController>().loadComments(widget.post.id);
    });
  }

  void _onCommentChanged() {
    final hasText = _commentCtrl.text.trim().isNotEmpty;
    if (hasText != _hasCommentText) {
      setState(() => _hasCommentText = hasText);
    }
  }

  @override
  void dispose() {
    _commentCtrl.removeListener(_onCommentChanged);
    _commentCtrl.dispose();
    super.dispose();
  }

  void _scrollToComments() {
    final ctx = _commentsKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<bool> _guardCitizen(String actionDescription) {
    final auth = context.read<AuthController>();
    return AuthGuard.guardCitizenAction(
      context: context,
      session: auth.session,
      actionDescription: actionDescription,
      onRequestLogin: () =>
          Navigator.of(context).pushNamed(AppRoutes.authEmailLogin),
      onRequestRegister: () =>
          Navigator.of(context).pushNamed(AppRoutes.authRegister),
      onRequestVerifyEmail: () =>
          Navigator.of(context).pushNamed(AppRoutes.authVerifyEmail),
    );
  }

  Future<void> _sendComment() async {
    if (_isSendingComment) return;
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;

    final ok = await _guardCitizen('menulis komentar atau balasan');
    if (!ok || !mounted) return;

    setState(() => _isSendingComment = true);
    try {
      final auth = context.read<AuthController>();
      final sent = await context.read<ForumController>().addComment(
            reportId: widget.post.id,
            session: auth.session,
            body: text,
            parentId: _replyingTo?.id,
          );
      if (!mounted) return;
      if (sent) {
        _commentCtrl.clear();
        setState(() {
          _replyingTo = null;
          _hasCommentText = false;
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengirim komentar.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingComment = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final forum = context.watch<ForumController>();
    final auth = context.watch<AuthController>();
    final currentPost = forum.allPublicPosts.firstWhere(
      (p) => p.id == widget.post.id,
      orElse: () => widget.post,
    );
    final comments = forum.commentsFor(widget.post.id);
    final topLevelComments =
        comments.where((c) => c.parentId == null).toList();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: 'Detail Laporan',
        actions: [
          IconButton(
            icon: const Icon(Icons.flag_outlined),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: 'Laporkan Konten',
            onPressed: () async {
              final ok = await _guardCitizen('melaporkan konten ini');
              if (!ok || !context.mounted) return;
              showAbuseReportSheet(
                context,
                targetType: 'report',
                targetId: currentPost.id,
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                // ── POSTINGAN UTAMA (FLAT LAYOUT) ─────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          BlastAvatar(
                            name: currentPost.authorName,
                            imageUrl: currentPost.authorAvatarUrl,
                            radius: 21,
                            onTap: () async {
                              if (!await _guardCitizen(
                                'melihat profil pengguna lain',
                              )) {
                                return;
                              }
                              if (!context.mounted) return;
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => PublicUserProfileScreen(
                                    displayName: currentPost.authorName,
                                    username: currentPost.authorUsername,
                                    avatarUrl: currentPost.authorAvatarUrl,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: () async {
                                if (!await _guardCitizen(
                                  'melihat profil pengguna lain',
                                )) {
                                  return;
                                }
                                if (!context.mounted) return;
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => PublicUserProfileScreen(
                                      displayName: currentPost.authorName,
                                      username: currentPost.authorUsername,
                                      avatarUrl: currentPost.authorAvatarUrl,
                                    ),
                                  ),
                                );
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentPost.authorName,
                                    style: AppTypography.titleS.copyWith(
                                      color: AppColors.textPrimaryOf(context),
                                    ),
                                  ),
                                  Text(
                                    '@${currentPost.authorUsername} · ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(currentPost.createdAt.toUtc().add(const Duration(hours: 7)))} WIB',
                                    style: AppTypography.bodyS.copyWith(
                                      color: AppColors.textSecondaryOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          BlastBadge(
                            label: currentPost.category.label,
                            backgroundColor: AppColors.siagaSoft,
                            foregroundColor: AppColors.siagaText,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      PublicationBadge(
                        state: currentPost.publicationState,
                        source: currentPost.publicationSource,
                        verification: currentPost.officialVerification,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        currentPost.description,
                        style: AppTypography.bodyL.copyWith(
                          height: 1.48,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      if (currentPost.mediaUrl != null &&
                          currentPost.mediaUrl!.startsWith('http')) ...[
                        const SizedBox(height: 12),
                        GestureDetector(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => FullscreenMediaScreen(
                                mediaUrl: currentPost.mediaUrl!,
                                isVideo: currentPost.isVideo,
                              ),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Stack(
                              alignment: currentPost.isVideo
                                  ? Alignment.bottomLeft
                                  : Alignment.bottomRight,
                              children: [
                                AspectRatio(
                                  aspectRatio: 16 / 9,
                                  child: currentPost.isVideo
                                      ? AppVideoPlayer(url: currentPost.mediaUrl)
                                      : CachedNetworkImage(
                                          imageUrl: currentPost.mediaUrl!,
                                          fit: BoxFit.cover,
                                        ),
                                ),
                                Container(
                                  margin: const EdgeInsets.all(10),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.65),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.fullscreen_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Perbesar',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 15,
                            color: AppColors.textSecondaryOf(context),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              currentPost.location,
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        AppConfig.aiModerationEnabled
                            ? 'Lolos Pemeriksaan AI berarti konten layak tampil. Terverifikasi Admin menandakan konfirmasi resmi administrator.'
                            : 'Laporan ini telah dipublikasikan. Terverifikasi Admin menandakan konfirmasi resmi administrator.',
                        style: AppTypography.bodyS.copyWith(
                          fontSize: 11.5,
                          color: AppColors.textMutedOf(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: () async {
                              if (!await _guardCitizen('menyukai laporan')) {
                                return;
                              }
                              await forum.toggleLike(currentPost, auth.session);
                            },
                            icon: Icon(
                              currentPost.isLikedByMe
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: currentPost.isLikedByMe
                                  ? AppColors.statusBahaya
                                  : AppColors.textSecondaryOf(context),
                            ),
                          ),
                          Text(
                            '${currentPost.likeCount}',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: _scrollToComments,
                            borderRadius: BorderRadius.circular(10),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 20,
                                      color: AppColors.textSecondaryOf(context),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${comments.length} Komentar',
                                      style: AppTypography.bodyS.copyWith(
                                        color:
                                            AppColors.textSecondaryOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: () async {
                              if (!await _guardCitizen('membagikan laporan')) {
                                return;
                              }
                              await Share.share(
                                'Laporan ${currentPost.category.label} di ${currentPost.location} via BlastSafe:\n${currentPost.description}',
                              );
                            },
                            icon: Icon(
                              Icons.share_outlined,
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: () async {
                              if (!await _guardCitizen('menyimpan laporan')) {
                                return;
                              }
                              await forum.toggleBookmark(
                                currentPost,
                                auth.session,
                              );
                            },
                            icon: Icon(
                              currentPost.isBookmarkedByMe
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              color: currentPost.isBookmarkedByMe
                                  ? AppColors.primaryOf(context)
                                  : AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const BlastHairlineDivider(),
                Padding(
                  key: _commentsKey,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Text(
                    'Komentar & Balasan',
                    style: AppTypography.titleM.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                ),
                if (topLevelComments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 20,
                    ),
                    child: Center(
                      child: Text(
                        'Belum ada komentar. Jadilah yang pertama memberikan tanggapan yang membantu.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textMutedOf(context),
                        ),
                      ),
                    ),
                  )
                else
                  ...topLevelComments.map((c) {
                    final replies =
                        comments.where((r) => r.parentId == c.id).toList();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              BlastAvatar(
                                name: c.authorName,
                                imageUrl: c.authorAvatarUrl,
                                radius: 18,
                                onTap: () async {
                                  if (!await _guardCitizen(
                                    'melihat profil pengguna lain',
                                  )) {
                                    return;
                                  }
                                  if (!context.mounted) return;
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => PublicUserProfileScreen(
                                        displayName: c.authorName,
                                        username: c.authorName
                                            .toLowerCase()
                                            .replaceAll(' ', ''),
                                        avatarUrl: c.authorAvatarUrl,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            c.authorName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.titleS.copyWith(
                                              color: AppColors.textPrimaryOf(
                                                context,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _formatRelativeTime(c.createdAt),
                                          style: AppTypography.bodyS.copyWith(
                                            color: AppColors.textMutedOf(
                                              context,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      c.body,
                                      style: AppTypography.bodyM.copyWith(
                                        color:
                                            AppColors.textPrimaryOf(context),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        InkWell(
                                          onTap: () =>
                                              setState(() => _replyingTo = c),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minHeight: 36,
                                            ),
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              widthFactor: 1,
                                              child: Text(
                                                'Balas',
                                                style: AppTypography.labelM
                                                    .copyWith(
                                                  color:
                                                      AppColors.textSecondaryOf(
                                                    context,
                                                  ),
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        InkWell(
                                          onTap: () async {
                                            if (!await _guardCitizen(
                                              'melaporkan komentar ini',
                                            )) {
                                              return;
                                            }
                                            if (!context.mounted) return;
                                            showAbuseReportSheet(
                                              context,
                                              targetType: 'comment',
                                              targetId: c.id,
                                            );
                                          },
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minHeight: 36,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.flag_outlined,
                                                  size: 14,
                                                  color: AppColors.textMutedOf(
                                                    context,
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Laporkan',
                                                  style: AppTypography.labelM
                                                      .copyWith(
                                                    color:
                                                        AppColors.textMutedOf(
                                                      context,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (replies.isNotEmpty)
                                      Container(
                                        margin: const EdgeInsets.only(top: 8),
                                        padding:
                                            const EdgeInsets.only(left: 12),
                                        decoration: BoxDecoration(
                                          border: Border(
                                            left: BorderSide(
                                              color:
                                                  AppColors.hairlineOf(context),
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: replies.map((rep) {
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 10,
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  BlastAvatar(
                                                    name: rep.authorName,
                                                    imageUrl:
                                                        rep.authorAvatarUrl,
                                                    radius: 13,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Flexible(
                                                              child: Text(
                                                                rep.authorName,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: AppTypography
                                                                    .labelM
                                                                    .copyWith(
                                                                  color: AppColors
                                                                      .textPrimaryOf(
                                                                    context,
                                                                  ),
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              width: 6,
                                                            ),
                                                            Text(
                                                              _formatRelativeTime(
                                                                rep.createdAt,
                                                              ),
                                                              style: AppTypography
                                                                  .bodyS
                                                                  .copyWith(
                                                                color: AppColors
                                                                    .textMutedOf(
                                                                  context,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(
                                                          height: 2,
                                                        ),
                                                        Text(
                                                          rep.body,
                                                          style: AppTypography
                                                              .bodyM
                                                              .copyWith(
                                                            color: AppColors
                                                                .textPrimaryOf(
                                                              context,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          height: 2,
                                                        ),
                                                        InkWell(
                                                          onTap: () async {
                                                            if (!await _guardCitizen(
                                                              'melaporkan komentar ini',
                                                            )) {
                                                              return;
                                                            }
                                                            if (!context
                                                                .mounted) {
                                                              return;
                                                            }
                                                            showAbuseReportSheet(
                                                              context,
                                                              targetType:
                                                                  'comment',
                                                              targetId: rep.id,
                                                            );
                                                          },
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              vertical: 4,
                                                            ),
                                                            child: Row(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Icon(
                                                                  Icons
                                                                      .flag_outlined,
                                                                  size: 13,
                                                                  color: AppColors
                                                                      .textMutedOf(
                                                                    context,
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 4,
                                                                ),
                                                                Text(
                                                                  'Laporkan',
                                                                  style: AppTypography
                                                                      .bodyS
                                                                      .copyWith(
                                                                    color: AppColors
                                                                        .textMutedOf(
                                                                      context,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const BlastHairlineDivider(),
                      ],
                    );
                  }),
              ],
            ),
          ),

          // ── COMMENT COMPOSER ────────────────────────────────────────────
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              decoration: BoxDecoration(
                color: AppColors.canvasOf(context),
                border: Border(
                  top: BorderSide(color: AppColors.hairlineOf(context)),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyingTo != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Text(
                            'Membalas ${_replyingTo!.authorName}',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () => setState(() => _replyingTo = null),
                            child: const Icon(Icons.close_rounded, size: 16),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _commentCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Tulis komentar...',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: (_isSendingComment || !_hasCommentText)
                            ? null
                            : _sendComment,
                        icon: _isSendingComment
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatRelativeTime(DateTime t) {
    final diff = DateTime.now().difference(t.toLocal());
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    return DateFormat('dd MMM', 'id_ID').format(t.toLocal());
  }
}

class FullscreenMediaScreen extends StatelessWidget {
  final String mediaUrl;
  final bool isVideo;

  const FullscreenMediaScreen({
    super.key,
    required this.mediaUrl,
    this.isVideo = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Dokumentasi Laporan'),
      ),
      body: Center(
        child: isVideo
            ? AppVideoPlayer(url: mediaUrl)
            : InteractiveViewer(
                child: CachedNetworkImage(imageUrl: mediaUrl),
              ),
      ),
    );
  }
}

Future<void> showAbuseReportSheet(
  BuildContext context, {
  required String targetType,
  required String targetId,
}) async {
  String selectedReason = 'Informasi tidak akurat / menyesatkan';
  const reasons = [
    'Informasi tidak akurat / menyesatkan',
    'Spam atau laporan duplikat',
    'Konten tidak pantas / melanggar privasi',
    'Foto/video tidak relevan dengan kondisi banjir',
  ];

  await showBlastBottomSheet<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Laporkan Konten', style: AppTypography.titleL),
            const SizedBox(height: 6),
            const Text(
              'Pilih alasan pelaporan agar ditinjau oleh administrator.',
              style: AppTypography.bodyS,
            ),
            const SizedBox(height: 12),
            ...reasons.map(
              (r) => RadioListTile<String>(
                value: r,
                groupValue: selectedReason,
                onChanged: (v) {
                  if (v != null) setModalState(() => selectedReason = v);
                },
                title: Text(r, style: AppTypography.bodyM),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: 12),
            BlastPrimaryButton(
              label: 'Kirim Laporan Konten',
              onPressed: () async {
                final auth = context.read<AuthController>();
                await context.read<ForumController>().submitAbuseReport(
                      session: auth.session,
                      targetType: targetType,
                      targetId: targetId,
                      reason: selectedReason,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Laporan konten dikirim untuk ditinjau admin.'),
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    ),
  );
}
