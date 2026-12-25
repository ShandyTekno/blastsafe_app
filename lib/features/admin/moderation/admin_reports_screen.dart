// lib/features/admin/moderation/admin_reports_screen.dart
// Implementasi admin_laporan, b5_ai_moderation_center, b5_antrean_pemeriksaan_manual,
// b5_moderasi_komentar, dan b5_riwayat_moderasi.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../app/configuration/app_config.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_form_field.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/blast_bottom_sheet.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badges.dart';
import '../../auth/auth_controller.dart';
import 'admin_moderation_controller.dart';
import 'report_ai_review_detail_screen.dart';

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  int _filterIdx = 0; // 0: Antrean Manual, 1: Semua, 2: Terpublikasi, 3: Ditolak

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctrl = context.read<AdminModerationController>();
      if (ctrl.allItems.isEmpty && !ctrl.isLoading) {
        ctrl.loadAll();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mod = context.watch<AdminModerationController>();
    final items = switch (_filterIdx) {
      0 => mod.manualReviewQueue,
      1 => mod.allItems,
      2 => mod.publishedItems,
      _ => mod.rejectedItems,
    };

    return Scaffold(
      backgroundColor: AppColors.surface,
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
                label: AppConfig.aiModerationEnabled
                    ? 'AI Aktif'
                    : 'AI Belum Aktif',
                backgroundColor: AppConfig.aiModerationEnabled
                    ? AppColors.amanSoft
                    : AppColors.waspadaSoft,
                foregroundColor: AppConfig.aiModerationEnabled
                    ? AppColors.amanText
                    : AppColors.waspadaText,
                showDot: true,
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: mod.loadAll,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            BlastCard(
              color: AppColors.infoSoft.withOpacity(0.55),
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.infoText,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Lolos Pemeriksaan AI mempublikasikan laporan tanpa mengonfirmasi kebenaran lapangan. Terverifikasi Admin adalah tindakan verifikasi resmi terpisah.',
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.infoText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.75,
              children: [
                _StatCard(
                  label: 'Antrean Manual',
                  value: '${mod.manualReviewQueue.length}',
                  color: AppColors.statusWaspada,
                ),
                _StatCard(
                  label: 'Publikasi AI',
                  value: '${mod.aiPublishedItems.length}',
                  color: AppColors.primary,
                ),
                _StatCard(
                  label: 'Terverifikasi Admin',
                  value: '${mod.verifiedItems.length}',
                  color: AppColors.statusAman,
                ),
                _StatCard(
                  label: 'Ditolak / Dihapus',
                  value: '${mod.rejectedItems.length}',
                  color: AppColors.statusBahaya,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: BlastSecondaryButton(
                    label: 'Komentar (${mod.reportedComments.length})',
                    icon: Icons.chat_bubble_outline_rounded,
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
            const SizedBox(height: 16),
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
            const SizedBox(height: 14),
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
              ...items.map(
                (item) => Padding(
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
                            PublicationBadge(
                              state: item.post.publicationState,
                              source: item.post.publicationSource,
                              verification: item.post.officialVerification,
                            ),
                            const Spacer(),
                            Text(
                              DateFormat('dd MMM, HH:mm', 'id_ID')
                                  .format(item.post.createdAt),
                              style: AppTypography.bodyS,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.post.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleS,
                        ),
                        const SizedBox(height: 4),
                        SourceLabel(
                          sourceText:
                              '${item.post.authorName} · ${item.post.location}',
                          icon: Icons.location_on_outlined,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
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
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Moderasi Komentar'),
      body: mod.reportedComments.isEmpty
          ? const BlastEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'Tidak Ada Komentar Dilaporkan',
              description: 'Semua komentar yang dilaporkan telah ditinjau.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: mod.reportedComments.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (ctx, i) {
                final c = mod.reportedComments[i];
                return BlastCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(c.commentAuthorName, style: AppTypography.titleS),
                          const Spacer(),
                          BlastBadge(
                            label: c.state,
                            backgroundColor: AppColors.waspadaSoft,
                            foregroundColor: AppColors.waspadaText,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(c.commentBody, style: AppTypography.bodyM),
                      const SizedBox(height: 6),
                      Text(
                        'Alasan laporan: ${c.abuseReason}',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.statusBahaya,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: BlastSecondaryButton(
                              label: 'Pertahankan',
                              onPressed: () async {
                                await mod.moderateComment(
                                  comment: c,
                                  admin: auth.session,
                                  remove: false,
                                  reason: 'Tidak melanggar kebijakan',
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: BlastDestructiveButton(
                              label: 'Hapus Komentar',
                              onPressed: () async {
                                final ok = await showBlastConfirmDialog(
                                  context: context,
                                  title: 'Hapus Komentar?',
                                  message:
                                      'Komentar akan disembunyikan dari publik dan dicatat ke audit log.',
                                  confirmLabel: 'Hapus',
                                  isDestructive: true,
                                );
                                if (!ok) return;
                                await mod.moderateComment(
                                  comment: c,
                                  admin: auth.session,
                                  remove: true,
                                  reason: 'Melanggar pedoman komunitas',
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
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
                            DateFormat('dd MMM, HH:mm', 'id_ID')
                                .format(h.createdAt),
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
