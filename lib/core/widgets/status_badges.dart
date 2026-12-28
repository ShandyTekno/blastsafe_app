// lib/core/widgets/status_badges.dart
// Badge semantik BlastSafe 2.0 (warna + ikon + teks; memisahkan AI vs Publikasi Admin vs Verifikasi Resmi).

import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../models/blast_models.dart';

class BlastBadge extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;
  final bool showDot;

  const BlastBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
    this.showDot = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: foregroundColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelM.copyWith(
                color: foregroundColor,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Badge status banjir resmi per kecamatan.
class FloodStatusBadge extends StatelessWidget {
  final DistrictFloodLevel level;
  final bool showPrefix;

  const FloodStatusBadge({
    super.key,
    required this.level,
    this.showPrefix = false,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (level) {
      DistrictFloodLevel.aman => (
          AppColors.amanSoft,
          AppColors.amanText,
          Icons.check_circle_outline_rounded,
        ),
      DistrictFloodLevel.waspada => (
          AppColors.waspadaSoft,
          AppColors.waspadaText,
          Icons.warning_amber_rounded,
        ),
      DistrictFloodLevel.siaga => (
          AppColors.siagaSoft,
          AppColors.siagaText,
          Icons.error_outline_rounded,
        ),
      DistrictFloodLevel.bahaya => (
          AppColors.bahayaSoft,
          AppColors.bahayaText,
          Icons.dangerous_outlined,
        ),
      DistrictFloodLevel.unknown => (
          AppColors.outdatedSoft,
          AppColors.outdatedText,
          Icons.help_outline_rounded,
        ),
    };

    return BlastBadge(
      label: showPrefix ? 'Status ${level.label}' : level.label,
      backgroundColor: bg,
      foregroundColor: fg,
      icon: icon,
    );
  }
}

/// Badge sumber publikasi & verifikasi yang TIDAK BOLEH disamakan sesuai DESIGN_SYSTEM.md §7.
class PublicationBadge extends StatelessWidget {
  final PublicationState state;
  final PublicationSource source;
  final OfficialVerification verification;

  const PublicationBadge({
    super.key,
    required this.state,
    this.source = PublicationSource.none,
    this.verification = OfficialVerification.unverified,
  });

  @override
  Widget build(BuildContext context) {
    if (state == PublicationState.published) {
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (source == PublicationSource.ai)
            const BlastBadge(
              label: 'Lolos Pemeriksaan AI',
              backgroundColor: AppColors.purpleSoft,
              foregroundColor: AppColors.purpleText,
              icon: Icons.auto_awesome_outlined,
            )
          else if (source == PublicationSource.admin)
            const BlastBadge(
              label: 'Dipublikasikan oleh Admin',
              backgroundColor: AppColors.infoSoft,
              foregroundColor: AppColors.infoText,
              icon: Icons.admin_panel_settings_outlined,
            ),
          if (verification == OfficialVerification.verified)
            const BlastBadge(
              label: 'Terverifikasi Admin',
              backgroundColor: AppColors.amanSoft,
              foregroundColor: AppColors.amanText,
              icon: Icons.verified_outlined,
            ),
        ],
      );
    }

    final (label, bg, fg, icon) = switch (state) {
      PublicationState.draft || PublicationState.uploading => (
          'Mengunggah',
          AppColors.outdatedSoft,
          AppColors.outdatedText,
          Icons.cloud_upload_outlined,
        ),
      PublicationState.reviewingAi => (
          'Memeriksa AI',
          AppColors.purpleSoft,
          AppColors.purpleText,
          Icons.auto_awesome_outlined,
        ),
      PublicationState.pendingValidation => (
          'Menunggu Validasi',
          AppColors.waspadaSoft,
          AppColors.waspadaText,
          Icons.schedule_outlined,
        ),
      PublicationState.pendingAdmin => (
          'Menunggu Peninjauan',
          AppColors.waspadaSoft,
          AppColors.waspadaText,
          Icons.rate_review_outlined,
        ),
      PublicationState.rejected => (
          'Ditolak',
          AppColors.bahayaSoft,
          AppColors.bahayaText,
          Icons.cancel_outlined,
        ),
      PublicationState.removed => (
          'Dihapus',
          AppColors.bahayaSoft,
          AppColors.bahayaText,
          Icons.delete_outline_rounded,
        ),
      PublicationState.published => (
          'Dipublikasikan',
          AppColors.infoSoft,
          AppColors.infoText,
          Icons.public_outlined,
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

/// Badge status CCTV yang jujur (LIVE hanya jika stream benar-benar aktif & tervalidasi).
class CctvStatusBadge extends StatelessWidget {
  final CctvStreamStatus status;
  final bool isPortalAvailable;

  const CctvStatusBadge({
    super.key,
    required this.status,
    this.isPortalAvailable = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isPortalAvailable &&
        status != CctvStreamStatus.live &&
        status != CctvStreamStatus.snapshot &&
        status != CctvStreamStatus.inactive) {
      return const BlastBadge(
        label: 'Portal WebView',
        backgroundColor: AppColors.infoSoft,
        foregroundColor: AppColors.infoText,
        icon: Icons.videocam_outlined,
      );
    }

    final (bg, fg, icon) = switch (status) {
      CctvStreamStatus.live => (
          AppColors.amanSoft,
          AppColors.amanText,
          Icons.videocam_outlined,
        ),
      CctvStreamStatus.snapshot => (
          AppColors.infoSoft,
          AppColors.infoText,
          Icons.photo_camera_outlined,
        ),
      CctvStreamStatus.unsupported => (
          AppColors.purpleSoft,
          AppColors.purpleText,
          Icons.open_in_browser_outlined,
        ),
      CctvStreamStatus.offline || CctvStreamStatus.inactive => (
          AppColors.outdatedSoft,
          AppColors.outdatedText,
          Icons.videocam_off_outlined,
        ),
      CctvStreamStatus.restricted => (
          AppColors.waspadaSoft,
          AppColors.waspadaText,
          Icons.lock_outline_rounded,
        ),
      CctvStreamStatus.error => (
          AppColors.bahayaSoft,
          AppColors.bahayaText,
          Icons.error_outline_rounded,
        ),
    };

    return BlastBadge(
      label: status.label,
      backgroundColor: bg,
      foregroundColor: fg,
      icon: icon,
    );
  }
}

/// Label sumber data untuk membedakan BMKG resmi, Admin, Penyedia CCTV, atau Laporan Warga.
class SourceLabel extends StatelessWidget {
  final String sourceText;
  final String? timestampText;
  final IconData icon;
  final bool isOutdated;

  const SourceLabel({
    super.key,
    required this.sourceText,
    this.timestampText,
    this.icon = Icons.info_outline_rounded,
    this.isOutdated = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isOutdated ? AppColors.outdatedText : AppColors.onSurfaceSecondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: fg),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            timestampText != null ? '$sourceText · $timestampText' : sourceText,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyS.copyWith(color: fg),
          ),
        ),
      ],
    );
  }
}
