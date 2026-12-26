// lib/features/forum/report_detail_screen.dart
// Implementasi forum_detail_postingan, forum_fullscreen_media,
// forum_komentar_balasan, dan forum_laporkan_konten.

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
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/status_badges.dart';
import '../../widgets/video_player_widget.dart';
import '../auth/auth_controller.dart';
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
  ForumComment? _replyingTo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ForumController>().loadComments(widget.post.id);
    });
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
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
    final ok = await _guardCitizen('menulis komentar atau balasan');
    if (!ok || !mounted) return;
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;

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
      setState(() => _replyingTo = null);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal mengirim komentar.')),
      );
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
      backgroundColor: AppColors.surface,
      appBar: BlastAppBar(
        title: 'Detail Laporan',
        actions: [
          IconButton(
            icon: const Icon(Icons.flag_outlined),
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
              padding: const EdgeInsets.all(16),
              children: [
                BlastCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: AppColors.primaryContainer,
                            child: Text(
                              currentPost.authorName.isNotEmpty
                                  ? currentPost.authorName[0].toUpperCase()
                                  : 'W',
                              style: AppTypography.titleS.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  currentPost.authorName,
                                  style: AppTypography.titleS,
                                ),
                                Text(
                                  '${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(currentPost.createdAt.toUtc().add(const Duration(hours: 7)))} WIB',
                                  style: AppTypography.bodyS,
                                ),
                              ],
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
                      Text(currentPost.description, style: AppTypography.bodyL),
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
                            borderRadius: BorderRadius.circular(
                              BlastSafeTheme.radiusLg,
                            ),
                            child: Stack(
                              alignment: Alignment.bottomRight,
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
                      BlastCard(
                        color: AppColors.surface,
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SourceLabel(
                              sourceText: currentPost.location,
                              icon: Icons.location_on_outlined,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Catatan: Lolos Pemeriksaan AI berarti konten layak tampil (belum tentu terkonfirmasi fakta). Terverifikasi Admin menandakan konfirmasi resmi administrator.',
                              style: AppTypography.bodyS,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          IconButton(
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
                                  : AppColors.onSurfaceSecondary,
                            ),
                          ),
                          Text('${currentPost.likeCount}'),
                          const SizedBox(width: 16),
                          const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 20,
                            color: AppColors.onSurfaceSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text('${comments.length} Komentar'),
                          const Spacer(),
                          IconButton(
                            onPressed: () async {
                              if (!await _guardCitizen('membagikan laporan')) {
                                return;
                              }
                              await Share.share(
                                'Laporan ${currentPost.category.label} di ${currentPost.location} via BlastSafe:\n${currentPost.description}',
                              );
                            },
                            icon: const Icon(Icons.share_outlined),
                          ),
                          IconButton(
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
                                  ? AppColors.primary
                                  : AppColors.onSurfaceSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text('Komentar & Balasan', style: AppTypography.titleM),
                const SizedBox(height: 10),
                if (topLevelComments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'Belum ada komentar. Jadilah yang pertama memberikan tanggapan yang membantu.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.onSurfaceMuted,
                        ),
                      ),
                    ),
                  )
                else
                  ...topLevelComments.map((c) {
                    final replies =
                        comments.where((r) => r.parentId == c.id).toList();
                    final hasAvatar = c.authorAvatarUrl != null &&
                        c.authorAvatarUrl!.startsWith('http');

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: AppColors.primaryContainer,
                                backgroundImage: hasAvatar
                                    ? CachedNetworkImageProvider(
                                        c.authorAvatarUrl!,
                                      )
                                    : null,
                                child: !hasAvatar
                                    ? Text(
                                        c.authorName.trim().isNotEmpty
                                            ? c.authorName
                                                .trim()[0]
                                                .toUpperCase()
                                            : 'W',
                                        style: AppTypography.labelM.copyWith(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      )
                                    : null,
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
                                            style: AppTypography.titleS,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _formatRelativeTime(c.createdAt),
                                          style: AppTypography.bodyS.copyWith(
                                            color: AppColors.onSurfaceMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(c.body, style: AppTypography.bodyM),
                                    const SizedBox(height: 6),
                                    GestureDetector(
                                      onTap: () =>
                                          setState(() => _replyingTo = c),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                        child: Text(
                                          'Balas',
                                          style: AppTypography.labelM.copyWith(
                                            color: AppColors.onSurfaceSecondary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (replies.isNotEmpty)
                                      Container(
                                        margin: const EdgeInsets.only(top: 10),
                                        padding: const EdgeInsets.only(left: 12),
                                        decoration: const BoxDecoration(
                                          border: Border(
                                            left: BorderSide(
                                              color: AppColors.outline,
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: replies.map((rep) {
                                            final repHasAvatar =
                                                rep.authorAvatarUrl != null &&
                                                    rep.authorAvatarUrl!
                                                        .startsWith('http');
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 10,
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  CircleAvatar(
                                                    radius: 13,
                                                    backgroundColor: AppColors
                                                        .primaryContainer,
                                                    backgroundImage: repHasAvatar
                                                        ? CachedNetworkImageProvider(
                                                            rep.authorAvatarUrl!,
                                                          )
                                                        : null,
                                                    child: !repHasAvatar
                                                        ? Text(
                                                            rep.authorName
                                                                    .trim()
                                                                    .isNotEmpty
                                                                ? rep.authorName
                                                                    .trim()[0]
                                                                    .toUpperCase()
                                                                : 'W',
                                                            style: AppTypography
                                                                .bodyS
                                                                .copyWith(
                                                              color: AppColors
                                                                  .primary,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                          )
                                                        : null,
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
                                                                    .onSurfaceMuted,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(height: 2),
                                                        Text(
                                                          rep.body,
                                                          style:
                                                              AppTypography
                                                                  .bodyM,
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
                        const Divider(height: 1, color: AppColors.outline),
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
              decoration: const BoxDecoration(
                color: AppColors.surfaceCard,
                border: Border(top: BorderSide(color: AppColors.outline)),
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
                        onPressed: _sendComment,
                        icon: const Icon(Icons.send_rounded),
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

String _formatRelativeTime(DateTime t) {
  final diff = DateTime.now().difference(t.toLocal());
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  return DateFormat('dd MMM', 'id_ID').format(t.toLocal());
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
