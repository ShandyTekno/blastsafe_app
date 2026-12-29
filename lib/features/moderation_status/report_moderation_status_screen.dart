// lib/features/moderation_status/report_moderation_status_screen.dart
// Implementasi 6 layar status upload & pemeriksaan AI sesuai Stitch:
// ai_proses_upload, ai_proses_pemeriksaan_ai, ai_laporan_dipublikasikan,
// ai_menunggu_peninjauan, ai_pemeriksaan_ai_tidak_tersedia, dan ai_laporan_ditolak.

import 'package:flutter/material.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/status_badges.dart';
import '../forum/forum_models.dart';
import '../forum/report_detail_screen.dart';

class ReportModerationStatusScreen extends StatelessWidget {
  final ForumPost post;
  final double uploadProgress;
  final VoidCallback? onRetryAi;
  final VoidCallback? onRequestManualReview;

  const ReportModerationStatusScreen({
    super.key,
    required this.post,
    this.uploadProgress = 1.0,
    this.onRetryAi,
    this.onRequestManualReview,
  });

  @override
  Widget build(BuildContext context) {
    final state = post.publicationState;
    final canViewPublicPost = state == PublicationState.published;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Status Pemeriksaan Laporan'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            BlastCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  _buildStatusIcon(state),
                  const SizedBox(height: 14),
                  PublicationBadge(
                    state: post.publicationState,
                    source: post.publicationSource,
                    verification: post.officialVerification,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _titleFor(state),
                    style: AppTypography.headlineM,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _descriptionFor(state, post),
                    style: AppTypography.bodyM.copyWith(
                      color: AppColors.onSurfaceSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (state == PublicationState.uploading) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(value: uploadProgress),
                    const SizedBox(height: 6),
                    Text(
                      '${(uploadProgress * 100).toInt()}% terunggah',
                      style: AppTypography.bodyS,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            BlastCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      BlastBadge(
                        label: post.category.label,
                        backgroundColor: AppColors.siagaSoft,
                        foregroundColor: AppColors.siagaText,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(post.description, style: AppTypography.bodyM),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: AppColors.onSurfaceSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          post.location,
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.onSurfaceSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (post.lat != null && post.lng != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Koordinat: ${post.lat!.toStringAsFixed(5)}, ${post.lng!.toStringAsFixed(5)}',
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.onSurfaceMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            BlastCard(
              color: AppColors.infoSoft.withOpacity(0.5),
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
                      state == PublicationState.published &&
                              post.publicationSource == PublicationSource.ai
                          ? 'Catatan Transparansi: Status Lolos Pemeriksaan AI menandakan laporan memenuhi kelayakan konten otomatis, bukan konfirmasi resmi kejadian di lapangan. Admin tetap dapat meninjau dan memverifikasi laporan ini.'
                          : (state == PublicationState.published
                              ? 'Catatan Transparansi: Laporan ini dipublikasikan setelah pemeriksaan administrator. Status verifikasi resmi kejadian di lapangan dicatat secara terpisah.'
                              : 'Laporan yang belum dipublikasikan bersifat privat dan tidak tampil di Forum Warga maupun Peta publik. Apabila layanan analisis AI tidak tersedia, laporan tetap tersimpan dan dapat diperiksa oleh admin.'),
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.infoText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // CTA menuju posting publik HANYA aktif jika benar-benar `published`.
            if (canViewPublicPost) ...[
              BlastPrimaryButton(
                label: 'Lihat Postingan Dipublikasikan',
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => ReportDetailScreen(post: post),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            if (state == PublicationState.pendingValidation) ...[
              if (onRetryAi != null) ...[
                BlastPrimaryButton(
                  label: 'Coba Periksa Ulang',
                  icon: Icons.refresh_rounded,
                  onPressed: onRetryAi,
                ),
                const SizedBox(height: 10),
              ],
              if (onRequestManualReview != null) ...[
                BlastSecondaryButton(
                  label: 'Ajukan Peninjauan Manual Admin',
                  onPressed: onRequestManualReview,
                ),
                const SizedBox(height: 10),
              ],
            ],

            if (state == PublicationState.rejected) ...[
              BlastPrimaryButton(
                label: 'Buat Laporan Baru',
                icon: Icons.add_rounded,
                onPressed: () => Navigator.of(context)
                    .pushReplacementNamed(AppRoutes.createReport),
              ),
              const SizedBox(height: 10),
            ],

            BlastSecondaryButton(
              label: 'Lihat di Laporan Saya',
              onPressed: () => Navigator.of(context)
                  .pushReplacementNamed(AppRoutes.profileMyReports),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil(
                AppRoutes.wargaForum,
                (_) => false,
              ),
              child: const Text('Kembali ke Forum Warga'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusIcon(PublicationState state) {
    final (bg, fg, icon) = switch (state) {
      PublicationState.published => (
          AppColors.amanSoft,
          AppColors.statusAman,
          Icons.check_circle_outline_rounded,
        ),
      PublicationState.reviewingAi => (
          AppColors.purpleSoft,
          AppColors.cctv,
          Icons.auto_awesome_outlined,
        ),
      PublicationState.uploading || PublicationState.draft => (
          AppColors.infoSoft,
          AppColors.primary,
          Icons.cloud_upload_outlined,
        ),
      PublicationState.pendingAdmin || PublicationState.pendingValidation => (
          AppColors.waspadaSoft,
          AppColors.statusWaspada,
          Icons.schedule_outlined,
        ),
      PublicationState.rejected || PublicationState.removed => (
          AppColors.bahayaSoft,
          AppColors.statusBahaya,
          Icons.cancel_outlined,
        ),
    };

    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Icon(icon, size: 32, color: fg),
    );
  }

  String _titleFor(PublicationState state) {
    switch (state) {
      case PublicationState.draft:
      case PublicationState.uploading:
        return 'Media Sedang Diunggah';
      case PublicationState.reviewingAi:
        return 'Menunggu Analisis Laporan';
      case PublicationState.published:
        return 'Laporan Berhasil Dipublikasikan';
      case PublicationState.pendingAdmin:
        return 'Menunggu Pemeriksaan Admin';
      case PublicationState.pendingValidation:
        return 'Menunggu Pemeriksaan';
      case PublicationState.rejected:
        return 'Laporan Ditolak';
      case PublicationState.removed:
        return 'Laporan Dihapus dari Publik';
    }
  }

  String _descriptionFor(PublicationState state, ForumPost post) {
    switch (state) {
      case PublicationState.draft:
      case PublicationState.uploading:
        return 'Media sedang diunggah.';
      case PublicationState.reviewingAi:
        return 'Laporan menunggu analisis atau pemeriksaan sebelum ditinjau lebih lanjut.';
      case PublicationState.published:
        return post.publicationSource == PublicationSource.admin
            ? 'Laporan Anda telah diperiksa oleh admin dan kini tampil di Forum Warga serta Peta Interaktif.'
            : 'Laporan Anda kini tampil di Forum Warga dan Peta Interaktif untuk membantu warga sekitar.';
      case PublicationState.pendingAdmin:
        return 'Laporan sedang menunggu pemeriksaan admin.';
      case PublicationState.pendingValidation:
        return AppConfig.aiModerationEnabled
            ? 'Laporan menunggu analisis atau pemeriksaan. Jika layanan analisis AI belum tersedia, laporan tetap tersimpan dan dapat diperiksa oleh admin.'
            : 'Laporan menunggu analisis atau pemeriksaan. Laporan tetap tersimpan dan dapat diperiksa oleh admin.';
      case PublicationState.rejected:
        return (post.rejectionReason != null &&
                post.rejectionReason!.isNotEmpty)
            ? 'Alasan penolakan: ${post.rejectionReason}'
            : 'Laporan tidak memenuhi syarat publikasi dan tetap bersifat privat.';
      case PublicationState.removed:
        return 'Laporan ini telah dihapus dari tampilan publik oleh administrator.';
    }
  }
}
