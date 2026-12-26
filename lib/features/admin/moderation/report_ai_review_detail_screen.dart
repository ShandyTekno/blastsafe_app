// lib/features/admin/moderation/report_ai_review_detail_screen.dart
// Implementasi b5_detail_hasil_analisis_ai, b5_konfirmasi_persetujuan_laporan,
// dan b5_konfirmasi_penolakan_laporan.
// Memisahkan persetujuan publikasi manual dan verifikasi resmi dengan bukti.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../app/configuration/app_config.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/models/blast_models.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_form_field.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/blast_bottom_sheet.dart';
import '../../../core/widgets/status_badges.dart';
import '../../../widgets/video_player_widget.dart';
import '../../auth/auth_controller.dart';
import '../../moderation_status/moderation_models.dart';
import 'admin_moderation_controller.dart';

class ReportAiReviewDetailScreen extends StatelessWidget {
  final ModerationQueueItem item;

  const ReportAiReviewDetailScreen({super.key, required this.item});

  Future<void> _promptReasonAndRun(
    BuildContext context, {
    required String title,
    required String fieldLabel,
    required String confirmLabel,
    bool isDestructive = false,
    required Future<bool> Function(String reason) onConfirm,
  }) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevatedOf(ctx),
        title: Text(
          title,
          style: AppTypography.titleL.copyWith(
            color: AppColors.textPrimaryOf(ctx),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BlastTextField(
              label: fieldLabel,
              hint: 'Tulis catatan atau alasan yang jelas...',
              controller: ctrl,
              maxLines: 3,
              requiredField: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isDestructive ? AppColors.statusBahaya : AppColors.primary,
            ),
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.of(ctx).pop(true);
            },
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final done = await onConfirm(ctrl.text.trim());
    if (!context.mounted) return;
    if (done) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$title berhasil dicatat.')),
      );
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.read<AdminModerationController>().errorMessage ??
                'Tindakan $title gagal dilakukan.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mod = context.watch<AdminModerationController>();
    final auth = context.watch<AuthController>();
    final current = mod.allItems.firstWhere(
      (i) => i.post.id == item.post.id,
      orElse: () => item,
    );
    final post = current.post;
    final ai = current.aiAssessment;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: 'Detail Analisis & Moderasi',
        subtitle: post.id,
      ),
      body: ListView(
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
                      backgroundImage: (post.authorAvatarUrl != null &&
                              post.authorAvatarUrl!.startsWith('http'))
                          ? CachedNetworkImageProvider(post.authorAvatarUrl!)
                          : null,
                      child: (post.authorAvatarUrl == null ||
                              !post.authorAvatarUrl!.startsWith('http'))
                          ? Text(
                              post.authorName.trim().isNotEmpty
                                  ? post.authorName.trim()[0].toUpperCase()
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
                          Text(post.authorName, style: AppTypography.titleS),
                          Text(
                            '@${post.authorUsername} · ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(post.createdAt.toUtc().add(const Duration(hours: 7)))} WIB',
                            style: AppTypography.bodyS,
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
                PublicationBadge(
                  state: post.publicationState,
                  source: post.publicationSource,
                  verification: post.officialVerification,
                ),
                if (post.mediaUrl != null &&
                    (post.mediaUrl!.startsWith('http') ||
                        post.mediaUrl!.startsWith('asset:'))) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: post.isVideo
                          ? AppVideoPlayer(url: post.mediaUrl)
                          : (post.mediaUrl!.startsWith('asset:')
                              ? Image.asset(
                                  post.mediaUrl!.substring(6),
                                  fit: BoxFit.cover,
                                )
                              : CachedNetworkImage(
                                  imageUrl: post.mediaUrl!,
                                  fit: BoxFit.cover,
                                )),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(post.description, style: AppTypography.bodyM),
                const SizedBox(height: 10),
                SourceLabel(
                  sourceText: post.location,
                  icon: Icons.location_on_outlined,
                ),
                if (current.captureLat != null &&
                    current.captureLng != null) ...[
                  const SizedBox(height: 4),
                  SourceLabel(
                    sourceText:
                        'GPS Tangkap: ${current.captureLat!.toStringAsFixed(5)}, ${current.captureLng!.toStringAsFixed(5)}${current.isPinAdjusted ? ' (Pin Disesuaikan)' : ''}',
                    icon: Icons.my_location_rounded,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── HASIL ANALISIS AI ──────────────────────────────────────────
          BlastCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome_outlined,
                      color: AppColors.cctv,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Hasil Analisis Pemeriksaan AI',
                        style: AppTypography.titleM,
                      ),
                    ),
                    BlastBadge(
                      label: mod.isAiDemoMode &&
                              post.id.startsWith('demo_11d_')
                          ? 'Mode Pengujian'
                          : (!mod.isAiPanelActive
                              ? 'AI Belum Aktif'
                              : (ai == null
                                  ? 'Belum Dianalisis'
                                  : 'Indikasi Awal AI')),
                      backgroundColor: AppColors.purpleSoft,
                      foregroundColor: AppColors.purpleText,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if ((!mod.isAiPanelActive && ai == null) ||
                    (!AppConfig.aiModerationEnabled &&
                        !post.id.startsWith('demo_11d_') &&
                        ai == null))
                  Text(
                    'Pemeriksaan AI otomatis belum diaktifkan untuk laporan warga nyata. Keputusan publikasi dan verifikasi resmi sepenuhnya berada di tangan administrator.',
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  )
                else if (ai == null)
                  Text(
                    'Belum ada catatan evaluasi AI otomatis untuk laporan ini. Keputusan publikasi dan verifikasi berada di tangan administrator.',
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  )
                else ...[
                  Builder(
                    builder: (context) {
                      final rawDecision = (ai.decision ??
                              (ai.outcome == AiAssessmentOutcome.pass
                                  ? 'RELEVANT'
                                  : 'NEEDS_REVIEW'))
                          .toUpperCase();
                      final (recLabel, recBg, recFg, recColor) =
                          switch (rawDecision) {
                        'RELEVANT' => (
                            'Relevan',
                            AppColors.amanSoft,
                            AppColors.amanText,
                            AppColors.statusAman,
                          ),
                        'IRRELEVANT' => (
                            'Tidak Relevan',
                            AppColors.bahayaSoft,
                            AppColors.bahayaText,
                            AppColors.statusBahaya,
                          ),
                        _ => (
                            'Perlu Ditinjau',
                            AppColors.waspadaSoft,
                            AppColors.waspadaText,
                            AppColors.statusWaspada,
                          ),
                      };
                      final statusLabel = switch (ai.status) {
                        'completed' => 'Pemeriksaan Selesai',
                        'fallback_manual' => 'Dialihkan ke Admin',
                        'timeout' => 'Batas Waktu Terlampaui',
                        'error' => 'Gagal Sementara',
                        _ => ai.status,
                      };
                      final timeLabel = ai.policyVersion
                              .contains('Hasil Live Gemini')
                          ? 'Waktu Pengujian Gemini'
                          : (ai.policyVersion.contains('Simulasi Lokal')
                              ? 'Waktu Simulasi Lokal'
                              : 'Waktu Pemeriksaan');
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Rekomendasi AI',
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.textSecondaryOf(context),
                                ),
                              ),
                              BlastBadge(
                                label: recLabel,
                                backgroundColor: recBg,
                                foregroundColor: recFg,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _AiRow('Status Pemeriksaan', statusLabel),
                          if (ai.detectedCategory != null)
                            _AiRow('Kategori Terdeteksi', ai.detectedCategory!),
                          if (ai.confidence != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Keyakinan Model',
                                  style: AppTypography.bodyS.copyWith(
                                    color: AppColors.textSecondaryOf(context),
                                  ),
                                ),
                                Text(
                                  '${(ai.confidence! * 100).round()}%',
                                  style: AppTypography.labelM.copyWith(
                                    color: recColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: ai.confidence!.clamp(0.0, 1.0),
                                minHeight: 8,
                                backgroundColor: AppColors.outlineSubtle,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(recColor),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Skor keyakinan model, bukan probabilitas kebenaran kejadian.',
                              style: AppTypography.bodyS.copyWith(
                                fontSize: 11.5,
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ],
                          if (ai.analysisReason != null &&
                              ai.analysisReason!.trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Alasan Analisis',
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ai.analysisReason!,
                              textAlign: TextAlign.left,
                              style: AppTypography.bodyM,
                            ),
                          ],
                          const SizedBox(height: 8),
                          _AiRow(
                            timeLabel,
                            '${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(ai.evaluatedAt.toUtc().add(const Duration(hours: 7)))} WIB',
                          ),
                          _AiRow(
                            'Versi Model / Prompt',
                            '${ai.modelVersion} / ${ai.policyVersion}',
                          ),
                        ],
                      );
                    },
                  ),
                ],
                if ((AppConfig.aiModerationEnabled ||
                        (mod.isAiDemoMode &&
                            post.id.startsWith('demo_11d_'))) &&
                    (post.publicationState ==
                            PublicationState.pendingValidation ||
                        post.publicationState ==
                            PublicationState.pendingAdmin)) ...[
                  const SizedBox(height: 12),
                  BlastSecondaryButton(
                    label: mod.isAiDemoMode
                        ? 'Periksa Ulang dengan AI (Mode Pengujian)'
                        : (ai == null
                            ? 'Jalankan Pemeriksaan AI'
                            : 'Periksa Ulang dengan AI'),
                    icon: Icons.refresh_rounded,
                    onPressed: () async {
                      final modCtrl =
                          context.read<AdminModerationController>();
                      final updated = await modCtrl.evaluateWithAi(current);
                      if (!context.mounted) return;
                      if (modCtrl.errorMessage != null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(modCtrl.errorMessage!),
                          ),
                        );
                        return;
                      }
                      final reason =
                          updated.aiAssessment?.reasonCodes.firstOrNull ??
                              updated.aiAssessment?.decision ??
                              'Belum tersedia';
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Pemeriksaan AI diperbarui ($reason).',
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── TINDAKAN PUBLIKASI & VERIFIKASI (STATE MACHINE KETAT) ──────
          BlastCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tindakan Publikasi & Verifikasi',
                  style: AppTypography.titleS,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Persetujuan publikasi dan verifikasi resmi adalah dua tindakan terpisah.',
                  style: AppTypography.bodyS,
                ),
                const SizedBox(height: 14),
                if (post.publicationState == PublicationState.pendingValidation ||
                    post.publicationState == PublicationState.pendingAdmin) ...[
                  BlastPrimaryButton(
                    label: 'Setujui & Publikasikan (Sumber Admin)',
                    onPressed: () async {
                      final ok = await showBlastConfirmDialog(
                        context: context,
                        title: 'Setujui Publikasi Laporan?',
                        message:
                            'Laporan akan tampil ke publik dengan label Dipublikasikan oleh Admin (belum berstatus Terverifikasi Resmi).',
                        confirmLabel: 'Publikasikan',
                      );
                      if (!ok || !context.mounted) return;
                      final done = await mod.approvePublication(
                        item: current,
                        admin: auth.session,
                        reason: 'Disetujui untuk publikasi oleh admin',
                      );
                      if (!context.mounted) return;
                      if (done) {
                        Navigator.of(context).pop();
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              mod.errorMessage ?? 'Gagal menyetujui publikasi.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Verifikasi Resmi Admin hanya tersedia setelah laporan berstatus Dipublikasikan.',
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.onSurfaceSecondary,
                    ),
                  ),
                ] else if (post.publicationState == PublicationState.published &&
                    post.officialVerification ==
                        OfficialVerification.unverified) ...[
                  BlastSecondaryButton(
                    label: 'Verifikasi Resmi Admin (Wajib Bukti)',
                    icon: Icons.verified_outlined,
                    onPressed: () => _promptReasonAndRun(
                      context,
                      title: 'Verifikasi Resmi Laporan',
                      fieldLabel: 'Bukti / Catatan Verifikasi Lapangan',
                      confirmLabel: 'Verifikasi Resmi',
                      onConfirm: (evidence) => mod.officialVerify(
                        item: current,
                        admin: auth.session,
                        evidenceNote: evidence,
                      ),
                    ),
                  ),
                ] else if (post.publicationState == PublicationState.published &&
                    post.officialVerification ==
                        OfficialVerification.verified) ...[
                  const BlastBadge(
                    label: 'Sudah Terverifikasi Resmi Admin',
                    backgroundColor: AppColors.amanSoft,
                    foregroundColor: AppColors.amanText,
                    icon: Icons.verified_rounded,
                  ),
                ] else ...[
                  Text(
                    'Laporan berstatus ${post.publicationState.name} dan tidak dapat dipublikasikan ulang.',
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.statusBahaya,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── PENOLAKAN & PENGHAPUSAN (STATE MACHINE KETAT) ──────────────
          if (post.publicationState == PublicationState.pendingValidation ||
              post.publicationState == PublicationState.pendingAdmin)
            BlastCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Penolakan Laporan',
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.statusBahaya,
                    ),
                  ),
                  const SizedBox(height: 12),
                  BlastDestructiveButton(
                    label: 'Tolak Laporan',
                    onPressed: () => _promptReasonAndRun(
                      context,
                      title: 'Tolak Laporan',
                      fieldLabel: 'Alasan Penolakan (Privat ke Pelapor)',
                      confirmLabel: 'Tolak',
                      isDestructive: true,
                      onConfirm: (reason) => mod.rejectReport(
                        item: current,
                        admin: auth.session,
                        reason: reason,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (post.publicationState == PublicationState.published)
            BlastCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Penghapusan dari Publik',
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.statusBahaya,
                    ),
                  ),
                  const SizedBox(height: 12),
                  BlastDestructiveButton(
                    label: 'Hapus Publik',
                    onPressed: () => _promptReasonAndRun(
                      context,
                      title: 'Hapus dari Publik',
                      fieldLabel: 'Alasan Penghapusan Konten',
                      confirmLabel: 'Hapus',
                      isDestructive: true,
                      onConfirm: (reason) => mod.removeReport(
                        item: current,
                        admin: auth.session,
                        reason: reason,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _AiRow extends StatelessWidget {
  final String label;
  final String value;
  const _AiRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: Text(label, style: AppTypography.bodyS)),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: AppTypography.labelM,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
