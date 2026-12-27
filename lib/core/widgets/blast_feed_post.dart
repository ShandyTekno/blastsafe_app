// lib/core/widgets/blast_feed_post.dart
// Komponen flat feed post terinspirasi Threads/Instagram (Fase 10B.1)
// dengan target sentuh >=48dp, badge sumber/verifikasi terpisah, dan dukungan Light/Dark Mode.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../widgets/video_player_widget.dart';
import '../models/blast_models.dart';
import 'blast_design_widgets.dart';
import 'status_badges.dart';

class BlastFeedPost extends StatelessWidget {
  final String authorName;
  final String authorUsername;
  final String? authorAvatarUrl;
  final String relativeTime;
  final String description;
  final String locationLabel;
  final ReportCategory category;
  final PublicationState publicationState;
  final PublicationSource publicationSource;
  final OfficialVerification officialVerification;
  final String? mediaUrl;
  final bool isVideo;
  final int likeCount;
  final int commentCount;
  final bool isLikedByMe;
  final bool isBookmarkedByMe;
  final bool hasMapCoordinates;
  final VoidCallback? onTapPost;
  final VoidCallback? onTapAuthor;
  final VoidCallback? onTapLike;
  final VoidCallback? onTapComment;
  final VoidCallback? onTapBookmark;
  final VoidCallback? onTapMap;
  final VoidCallback? onTapShare;
  final VoidCallback? onTapMore;

  const BlastFeedPost({
    super.key,
    required this.authorName,
    required this.authorUsername,
    this.authorAvatarUrl,
    required this.relativeTime,
    required this.description,
    required this.locationLabel,
    required this.category,
    required this.publicationState,
    required this.publicationSource,
    required this.officialVerification,
    this.mediaUrl,
    this.isVideo = false,
    this.likeCount = 0,
    this.commentCount = 0,
    this.isLikedByMe = false,
    this.isBookmarkedByMe = false,
    this.hasMapCoordinates = false,
    this.onTapPost,
    this.onTapAuthor,
    this.onTapLike,
    this.onTapComment,
    this.onTapBookmark,
    this.onTapMap,
    this.onTapShare,
    this.onTapMore,
  });

  @override
  Widget build(BuildContext context) {
    final hasMedia = mediaUrl != null && mediaUrl!.trim().startsWith('http');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTapPost,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BlastAvatar(
                  name: authorName,
                  imageUrl: authorAvatarUrl,
                  radius: 20,
                  onTap: onTapAuthor,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── HEADER: NAMA, HANDLE, WAKTU, KATEGORI ───────────
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: onTapAuthor,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    authorName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.titleS.copyWith(
                                      color: AppColors.textPrimaryOf(context),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    '@$authorUsername · $relativeTime',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.bodyS.copyWith(
                                      color: AppColors.textSecondaryOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (onTapMore != null)
                            IconButton(
                              onPressed: onTapMore,
                              icon: Icon(
                                Icons.more_horiz_rounded,
                                size: 20,
                                color: AppColors.textMutedOf(context),
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              padding: EdgeInsets.zero,
                              tooltip: 'Opsi laporan',
                            ),
                        ],
                      ),

                      // ── TEKS LAPORAN ─────────────────────────────────────
                      Text(
                        description,
                        style: AppTypography.bodyM.copyWith(
                          height: 1.45,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),

                      // ── MEDIA ROUNDED 14PX ───────────────────────────────
                      if (hasMedia) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: isVideo
                                ? VideoThumbnailWidget(url: mediaUrl!)
                                : CachedNetworkImage(
                                    imageUrl: mediaUrl!,
                                    fit: BoxFit.cover,
                                    memCacheWidth: 960,
                                    placeholder: (_, __) => Container(
                                      color: AppColors.surfaceSubtleOf(context),
                                    ),
                                    errorWidget: (_, __, ___) => Container(
                                      color: AppColors.surfaceSubtleOf(context),
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        color: AppColors.textMutedOf(context),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ],

                      // ── LOKASI & BADGE SUMBER/VERIFIKASI TERPISAH ────────
                      const SizedBox(height: 10),
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: hasMapCoordinates ? onTapMap : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: hasMapCoordinates
                                    ? AppColors.primaryOf(context)
                                    : AppColors.textSecondaryOf(context),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  locationLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodyS.copyWith(
                                    color: hasMapCoordinates
                                        ? AppColors.primaryOf(context)
                                        : AppColors.textSecondaryOf(context),
                                    fontWeight: hasMapCoordinates
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (hasMapCoordinates)
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: AppColors.primaryOf(context),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          BlastBadge(
                            label: category.label,
                            backgroundColor: AppColors.siagaSoft,
                            foregroundColor: AppColors.siagaText,
                          ),
                          PublicationBadge(
                            state: publicationState,
                            source: publicationSource,
                            verification: officialVerification,
                          ),
                        ],
                      ),

                      // ── BAR AKSI (MIN TARGET SENTUH 48DP) ────────────────
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _ActionPill(
                            icon: isLikedByMe
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            label: '$likeCount',
                            active: isLikedByMe,
                            activeColor: AppColors.statusBahaya,
                            onTap: onTapLike,
                            tooltip: 'Sukai laporan',
                          ),
                          _ActionPill(
                            icon: Icons.chat_bubble_outline_rounded,
                            label: '$commentCount',
                            onTap: onTapComment ?? onTapPost,
                            tooltip: 'Komentar',
                          ),
                          _ActionPill(
                            icon: isBookmarkedByMe
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            active: isBookmarkedByMe,
                            activeColor: AppColors.primaryOf(context),
                            onTap: onTapBookmark,
                            tooltip: 'Simpan laporan',
                          ),
                          if (hasMapCoordinates)
                            _ActionPill(
                              icon: Icons.map_outlined,
                              onTap: onTapMap,
                              tooltip: 'Lihat di Peta',
                            ),
                          const Spacer(),
                          _ActionPill(
                            icon: Icons.share_outlined,
                            onTap: onTapShare,
                            tooltip: 'Bagikan',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const BlastHairlineDivider(),
      ],
    );
  }
}

class _ActionPill extends StatelessWidget {
  final IconData icon;
  final String? label;
  final bool active;
  final Color? activeColor;
  final VoidCallback? onTap;
  final String tooltip;

  const _ActionPill({
    required this.icon,
    this.label,
    this.active = false,
    this.activeColor,
    this.onTap,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final color = active
        ? (activeColor ?? AppColors.primaryOf(context))
        : AppColors.textSecondaryOf(context);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  scale: active ? 1.1 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  child: Icon(icon, size: 20, color: color),
                ),
                if (label != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    label!,
                    style: AppTypography.bodyS.copyWith(
                      color: color,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
