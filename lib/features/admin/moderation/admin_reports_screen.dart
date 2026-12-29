// lib/features/admin/moderation/admin_reports_screen.dart
// Implementasi admin_laporan, b5_ai_moderation_center, b5_antrean_pemeriksaan_manual,
// b5_moderasi_komentar, dan b5_riwayat_moderasi.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../app/configuration/app_config.dart';
import '../../../app/shells/admin_shell.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_form_field.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/blast_bottom_sheet.dart';
import '../../../core/widgets/blast_design_widgets.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badges.dart';
import '../../auth/auth_controller.dart';
import '../../forum/forum_controller.dart';
import '../../moderation_status/moderation_models.dart';
import '../../public_data/public_data_controller.dart';
import 'admin_moderation_controller.dart';
import 'report_ai_review_detail_screen.dart';

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  final _searchCtrl = TextEditingController();
  int _filterIdx = 0; // 0: Antrean Manual, 1: Semua, 2: Terpublikasi, 3: Ditolak
  int _aiFilterIdx = 0; // 0: Semua AI, 1: RELEVANT, 2: NEEDS_REVIEW, 3: IRRELEVANT, 4: Belum/Fallback

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AdminModerationController>().loadAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final mod = context.watch<AdminModerationController>();
    final rawItems = switch (_filterIdx) {
      0 => mod.manualReviewQueue,
      1 => mod.allItems,
      2 => mod.publishedItems,
      _ => mod.rejectedItems,
    };
    final q = _searchCtrl.text.trim().toLowerCase();
    final items = rawItems.where((item) {
      if (_aiFilterIdx != 0) {
        final ai = item.aiAssessment;
        final decision = ai?.decision?.toUpperCase();
        final matchesAi = switch (_aiFilterIdx) {
          1 => !((ai?.isHybridProvider) ?? false) && decision == 'RELEVANT',
          2 => decision == 'NEEDS_REVIEW' ||
              (ai?.hybridAssessment != null &&
                  ai?.hybridAssessment?.reviewRoute != 'engine_error_review'),
          3 => decision == 'IRRELEVANT',
          _ => ai == null || ai.status != 'completed' || ai.isAiUnavailable,
        };
        if (!matchesAi) return false;
      }
      if (q.isEmpty) return true;
      final p = item.post;
      return p.authorName.toLowerCase().contains(q) ||
          p.authorUsername.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q) ||
          p.location.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: 'AI Moderation Center',
        subtitle: 'Moderasi laporan & antrean manual',
        showBack: false,
        darkSurface: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: BlastBadge(
                label: mod.isAiDemoMode
                    ? 'Mode Pengujian AI'
                    : (AppConfig.aiModerationEnabled
                        ? 'AI Aktif'
                        : 'AI Belum Aktif'),
                backgroundColor: mod.isAiDemoMode
                    ? AppColors.purpleSoft
                    : (AppConfig.aiModerationEnabled
                        ? AppColors.amanSoft
                        : AppColors.waspadaSoft),
                foregroundColor: mod.isAiDemoMode
                    ? AppColors.purpleText
                    : (AppConfig.aiModerationEnabled
                        ? AppColors.amanText
                        : AppColors.waspadaText),
                showDot: true,
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: mod.loadAll,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            AdminShell.overlayBottomClearance(context) + 24,
          ),
          children: [
            if (kDebugMode) ...[
              BlastCard(
                color: mod.isAiDemoMode
                    ? AppColors.purpleSoft.withOpacity(0.55)
                    : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: mod.isAiDemoMode,
                  onChanged: mod.toggleAiDemoMode,
                  title: const Text(
                    'Mode Pengujian AI (Fixture 11D)',
                    style: AppTypography.titleS,
                  ),
                  subtitle: Text(
                    mod.isAiDemoMode
                        ? 'Aktif lokal: 4 hasil uji Gemini tanpa data warga nyata.'
                        : 'Aktifkan untuk menguji panel rekomendasi secara lokal.',
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.infoSoft.withOpacity(0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: AppColors.infoText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Publikasi AI bukan verifikasi resmi lapangan. Verifikasi Admin tetap terpisah.',
                      style: AppTypography.bodyS.copyWith(
                        fontSize: 12,
                        color: AppColors.infoText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Unified Summary Compact 2×2
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceElevatedOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              child: Column(
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _CompactReportStatCell(
                            label: 'Antrean Manual',
                            value: '${mod.manualReviewQueue.length}',
                            icon: Icons.hourglass_top_rounded,
                            color: AppColors.statusWaspada,
                          ),
                        ),
                        VerticalDivider(
                          width: 1,
                          thickness: 0.75,
                          color: AppColors.hairlineOf(context),
                        ),
                        Expanded(
                          child: _CompactReportStatCell(
                            label: 'Publikasi AI',
                            value: '${mod.aiPublishedItems.length}',
                            icon: Icons.auto_awesome_outlined,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const BlastHairlineDivider(),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _CompactReportStatCell(
                            label: 'Terverifikasi Admin',
                            value: '${mod.verifiedItems.length}',
                            icon: Icons.verified_outlined,
                            color: AppColors.statusAman,
                          ),
                        ),
                        VerticalDivider(
                          width: 1,
                          thickness: 0.75,
                          color: AppColors.hairlineOf(context),
                        ),
                        Expanded(
                          child: _CompactReportStatCell(
                            label: 'Ditolak / Dihapus',
                            value: '${mod.rejectedItems.length}',
                            icon: Icons.block_outlined,
                            color: AppColors.statusBahaya,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: BlastSecondaryButton(
                    label: 'Aduan (${mod.reportedComments.length})',
                    icon: Icons.flag_outlined,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CommentModerationScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: BlastSecondaryButton(
                    label: 'Riwayat (${mod.history.length})',
                    icon: Icons.history_rounded,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ModerationHistoryScreen(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            BlastSearchField(
              controller: _searchCtrl,
              hint: 'Cari pelapor, deskripsi, atau lokasi...',
              onChanged: (_) => setState(() {}),
              onClear: () => setState(() {}),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ('Antrean Manual', 0),
                  ('Semua Laporan', 1),
                  ('Terpublikasi', 2),
                  ('Ditolak / Dihapus', 3),
                ].map((e) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: BlastFilterChip(
                      label: e.$1,
                      selected: _filterIdx == e.$2,
                      onTap: () => setState(() => _filterIdx = e.$2),
                    ),
                  );
                }).toList(),
              ),
            ),
            if (mod.isAiPanelActive ||
                mod.allItems.any((i) => i.aiAssessment != null)) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    ('Semua AI', 0),
                    ('Relevan', 1),
                    ('Perlu Ditinjau', 2),
                    ('Tidak Relevan', 3),
                    ('Belum / Fallback', 4),
                  ].map((e) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: BlastFilterChip(
                        label: e.$1,
                        selected: _aiFilterIdx == e.$2,
                        onTap: () => setState(() => _aiFilterIdx = e.$2),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (mod.errorMessage != null) ...[
              BlastCard(
                color: AppColors.bahayaSoft.withValues(alpha: 0.65),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppColors.bahayaText,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        mod.errorMessage!,
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.bahayaText,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: mod.loadAll,
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (mod.isLoading && items.isEmpty)
              const BlastLoadingSkeleton(itemCount: 3, itemHeight: 110)
            else if (items.isEmpty)
              const BlastEmptyState(
                icon: Icons.assignment_turned_in_outlined,
                title: 'Antrean Kosong',
                description:
                    'Belum ada laporan pada kategori filter ini.',
              )
            else
              ...items.map((item) {
                final post = item.post;
                final hasAvatar = post.authorAvatarUrl != null &&
                    post.authorAvatarUrl!.startsWith('http');
                final hasMedia = post.mediaUrl != null &&
                    (post.mediaUrl!.startsWith('http') ||
                        post.mediaUrl!.startsWith('asset:'));
                final wibTime =
                    post.createdAt.toUtc().add(const Duration(hours: 7));

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: BlastCard(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ReportAiReviewDetailScreen(item: item),
                      ),
                    ),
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
                                  ? CachedNetworkImageProvider(
                                      post.authorAvatarUrl!,
                                    )
                                  : null,
                              child: !hasAvatar
                                  ? Text(
                                      post.authorName.trim().isNotEmpty
                                          ? post.authorName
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
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    post.authorName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.titleS,
                                  ),
                                  Text(
                                    '@${post.authorUsername} · ${DateFormat('dd MMM, HH:mm', 'id_ID').format(wibTime)} WIB',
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
                              label: post.category.label,
                              backgroundColor: AppColors.siagaSoft,
                              foregroundColor: AppColors.siagaText,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (hasMedia) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 64,
                                  height: 64,
                                  child: post.isVideo
                                      ? Container(
                                          color: AppColors.primaryDark,
                                          child: const Icon(
                                            Icons.play_circle_fill_rounded,
                                            color: Colors.white,
                                            size: 28,
                                          ),
                                        )
                                      : post.mediaUrl!.startsWith('asset:')
                                          ? Image.asset(
                                              post.mediaUrl!.substring(6),
                                              fit: BoxFit.cover,
                                            )
                                          : CachedNetworkImage(
                                              imageUrl: post.mediaUrl!,
                                              fit: BoxFit.cover,
                                              errorWidget: (_, __, ___) =>
                                                  Container(
                                                color: AppColors.outlineSubtle,
                                                child: const Icon(
                                                  Icons
                                                      .image_not_supported_outlined,
                                                  size: 20,
                                                ),
                                              ),
                                            ),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    post.description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.bodyM,
                                  ),
                                  const SizedBox(height: 4),
                                  SourceLabel(
                                    sourceText: post.location,
                                    icon: Icons.location_on_outlined,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            PublicationBadge(
                              state: post.publicationState,
                              source: post.publicationSource,
                              verification: post.officialVerification,
                            ),
                            if (item.aiAssessment != null)
                              _buildAiDecisionBadge(item.aiAssessment!),
                          ],
                        ),
                        if (item.aiAssessment?.hybridAssessment != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Perlu pemeriksaan admin · ${item.aiAssessment!.hybridAssessment!.criteriaNotAssessed}/${item.aiAssessment!.hybridAssessment!.criteriaTotal} kriteria belum dinilai',
                            style: AppTypography.bodyS.copyWith(
                              fontSize: 11.5,
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ] else if (item.aiAssessment?.isAiUnavailable ==
                            true) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Analisis AI belum tersedia · tetap siap ditinjau admin',
                            style: AppTypography.bodyS.copyWith(
                              fontSize: 11.5,
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildAiDecisionBadge(AiAssessmentSummary ai) {
    final hybrid = ai.hybridAssessment;
    if (hybrid != null) {
      if (hybrid.safetyPolicyViolated) {
        return const BlastBadge(
          label: 'AI: Peringatan Kebijakan',
          backgroundColor: AppColors.bahayaSoft,
          foregroundColor: AppColors.bahayaText,
          icon: Icons.gpp_bad_outlined,
        );
      }
      final route = hybrid.reviewRoute?.trim().toLowerCase();
      final (bg, fg, icon) = switch (route) {
        'standard_review' => (
            AppColors.infoSoft,
            AppColors.infoText,
            Icons.fact_check_outlined,
          ),
        'discrepancy_review' => (
            AppColors.waspadaSoft,
            AppColors.waspadaText,
            Icons.warning_amber_rounded,
          ),
        'evidence_review' || 'context_review' || 'input_review' => (
            AppColors.siagaSoft,
            AppColors.siagaText,
            Icons.manage_search_rounded,
          ),
        'engine_error_review' => (
            AppColors.outdatedSoft,
            AppColors.outdatedText,
            Icons.cloud_off_outlined,
          ),
        _ => (
            AppColors.waspadaSoft,
            AppColors.waspadaText,
            Icons.rate_review_outlined,
          ),
      };
      return BlastBadge(
        label: 'AI: ${hybrid.reviewRouteLabel}',
        backgroundColor: bg,
        foregroundColor: fg,
        icon: icon,
      );
    }

    if (ai.isAiUnavailable) {
      return const BlastBadge(
        label: 'AI: Belum Tersedia',
        backgroundColor: AppColors.outdatedSoft,
        foregroundColor: AppColors.outdatedText,
        icon: Icons.cloud_off_outlined,
      );
    }

    final decision = (ai.decision ?? '').toUpperCase();
    final (label, bg, fg, icon) = switch (decision) {
      'RELEVANT' => (
          'AI: Relevan',
          AppColors.amanSoft,
          AppColors.amanText,
          Icons.check_circle_outline_rounded,
        ),
      'NEEDS_REVIEW' => (
          'AI: Perlu Ditinjau',
          AppColors.waspadaSoft,
          AppColors.waspadaText,
          Icons.rate_review_outlined,
        ),
      'IRRELEVANT' => (
          'AI: Tidak Relevan',
          AppColors.bahayaSoft,
          AppColors.bahayaText,
          Icons.cancel_outlined,
        ),
      _ => (
          'AI: Fallback Manual',
          AppColors.infoSoft,
          AppColors.infoText,
          Icons.info_outline_rounded,
        ),
    };
    return BlastBadge(
      label: label,
      backgroundColor: bg,
      foregroundColor: fg,
      icon: icon,
    );
  }
}

class _CompactReportStatCell extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _CompactReportStatCell({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: AppTypography.titleL.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                Text(
                  label,
                  style: AppTypography.bodyS.copyWith(
                    fontSize: 11,
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return BlastCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: AppTypography.bodyS),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTypography.headlineL.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class CommentModerationScreen extends StatelessWidget {
  const CommentModerationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final mod = context.watch<AdminModerationController>();
    final auth = context.watch<AuthController>();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Aduan Konten & Komentar'),
      body: mod.reportedComments.isEmpty
          ? const BlastEmptyState(
              icon: Icons.flag_outlined,
              title: 'Tidak Ada Aduan Terbuka',
              description: 'Semua aduan postingan dan komentar telah ditinjau.',
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: mod.reportedComments.length,
              separatorBuilder: (_, __) => const BlastHairlineDivider(indent: 16),
              itemBuilder: (ctx, i) {
                final c = mod.reportedComments[i];
                final isPostReport = c.reportId.isNotEmpty;
                final matchedQueueItem = isPostReport
                    ? mod.allItems.cast<ModerationQueueItem?>().firstWhere(
                          (item) => item?.post.id == c.reportId,
                          orElse: () => null,
                        )
                    : null;

                Future<void> handleDismiss() async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await mod.moderateComment(
                    comment: c,
                    admin: auth.session,
                    remove: false,
                    reason: 'Tidak melanggar kebijakan',
                  );
                  if (!context.mounted) return;
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? 'Aduan ditolak; konten tetap dipertahankan.'
                            : (mod.errorMessage ?? 'Gagal memproses aduan.'),
                      ),
                    ),
                  );
                }

                Future<void> handleRemove() async {
                  final okConfirm = await showBlastConfirmDialog(
                    context: context,
                    title: isPostReport
                        ? 'Hapus Postingan?'
                        : 'Hapus Komentar?',
                    message: isPostReport
                        ? 'Postingan akan disembunyikan dari publik dan dicatat ke audit log.'
                        : 'Komentar akan disembunyikan dari publik dan dicatat ke audit log.',
                    confirmLabel: 'Hapus',
                    isDestructive: true,
                  );
                  if (!okConfirm || !context.mounted) return;
                  final messenger = ScaffoldMessenger.of(context);
                  final pub = context.read<PublicDataController>();
                  final forum = context.read<ForumController>();
                  final ok = await mod.moderateComment(
                    comment: c,
                    admin: auth.session,
                    remove: true,
                    reason: 'Melanggar pedoman komunitas',
                  );
                  if (ok && isPostReport) {
                    await Future.wait([
                      pub.refreshAll(),
                      forum.loadFeed(currentUserId: auth.session.userId),
                    ]);
                  }
                  if (!context.mounted) return;
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? (isPostReport
                                ? 'Postingan disembunyikan dari publik & dicatat ke audit log.'
                                : 'Komentar disembunyikan dari publik & dicatat ke audit log.')
                            : (mod.errorMessage ?? 'Gagal menghapus konten.'),
                      ),
                    ),
                  );
                }

                void openDetail() {
                  if (matchedQueueItem != null) {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ReportAiReviewDetailScreen(item: matchedQueueItem),
                      ),
                    );
                    return;
                  }
                  showBlastBottomSheet<void>(
                    context: context,
                    builder: (sCtx) => Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              BlastBadge(
                                label: isPostReport ? 'Postingan' : 'Komentar',
                                backgroundColor: AppColors.infoSoft,
                                foregroundColor: AppColors.infoText,
                              ),
                              const SizedBox(width: 8),
                              BlastBadge(
                                label: 'Menunggu Tinjauan',
                                backgroundColor: AppColors.waspadaSoft,
                                foregroundColor: AppColors.waspadaText,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isPostReport
                                ? 'Detail Aduan Postingan'
                                : 'Detail Aduan Komentar',
                            style: AppTypography.titleL.copyWith(
                              color: AppColors.textPrimaryOf(sCtx),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ID: ${isPostReport ? c.reportId : c.commentId}',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.textMutedOf(sCtx),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSubtleOf(sCtx),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.hairlineOf(sCtx),
                              ),
                            ),
                            child: Text(
                              c.commentBody,
                              style: AppTypography.bodyM.copyWith(
                                color: AppColors.textPrimaryOf(sCtx),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.bahayaSoft.withOpacity(
                                AppColors.isDark(sCtx) ? 0.16 : 0.7,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.flag_outlined,
                                  size: 16,
                                  color: AppColors.statusBahaya,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Alasan: ${c.abuseReason}',
                                    style: AppTypography.bodyS.copyWith(
                                      color: AppColors.statusBahaya,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: BlastSecondaryButton(
                                  label: 'Pertahankan',
                                  onPressed: () {
                                    Navigator.of(sCtx).pop();
                                    handleDismiss();
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: BlastDestructiveButton(
                                  label: isPostReport
                                      ? 'Hapus Postingan'
                                      : 'Hapus Komentar',
                                  onPressed: () {
                                    Navigator.of(sCtx).pop();
                                    handleRemove();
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

                return InkWell(
                  onTap: openDetail,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            BlastBadge(
                              label: isPostReport ? 'Postingan' : 'Komentar',
                              backgroundColor: AppColors.infoSoft,
                              foregroundColor: AppColors.infoText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                DateFormat('dd MMM, HH:mm', 'id_ID')
                                    .format(c.createdAt.toLocal()),
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.textMutedOf(context),
                                ),
                              ),
                            ),
                            const BlastBadge(
                              label: 'Terbuka',
                              backgroundColor: AppColors.waspadaSoft,
                              foregroundColor: AppColors.waspadaText,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtleOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border(
                              left: BorderSide(
                                color: AppColors.primaryOf(context),
                                width: 3,
                              ),
                            ),
                          ),
                          child: Text(
                            c.commentBody,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyM.copyWith(
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.flag_outlined,
                              size: 14,
                              color: AppColors.statusBahaya,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                c.abuseReason,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.statusBahaya,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: openDetail,
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Lihat Detail'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: BlastSecondaryButton(
                                label: 'Pertahankan',
                                onPressed: handleDismiss,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: BlastDestructiveButton(
                                label: isPostReport
                                    ? 'Hapus Postingan'
                                    : 'Hapus Komentar',
                                onPressed: handleRemove,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class ModerationHistoryScreen extends StatelessWidget {
  const ModerationHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final history = context.watch<AdminModerationController>().history;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Riwayat Tindakan Moderasi'),
      body: history.isEmpty
          ? const BlastEmptyState(
              icon: Icons.history_rounded,
              title: 'Belum Ada Riwayat Moderasi',
              description:
                  'Setiap keputusan publikasi, verifikasi resmi, dan penolakan akan tercatat di sini.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: history.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final h = history[i];
                return BlastCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(h.actionLabel, style: AppTypography.titleS),
                          const Spacer(),
                          Text(
                            '${DateFormat('dd MMM, HH:mm', 'id_ID').format(h.createdAt.toUtc().add(const Duration(hours: 7)))} WIB',
                            style: AppTypography.bodyS,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Target: ${h.reportId} · Oleh: ${h.actorName}',
                        style: AppTypography.bodyS,
                      ),
                      if (h.reason.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text('Catatan: ${h.reason}', style: AppTypography.bodyM),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}
