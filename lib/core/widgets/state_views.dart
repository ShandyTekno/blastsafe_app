// lib/core/widgets/state_views.dart
// Komponen state standar BlastSafe 2.0: loading skeleton, empty, error, offline, dan permission denied.

import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import 'app_buttons.dart';

class BlastLoadingSkeleton extends StatelessWidget {
  final int itemCount;
  final double itemHeight;

  const BlastLoadingSkeleton({
    super.key,
    this.itemCount = 3,
    this.itemHeight = 96,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return Shimmer.fromColors(
      baseColor: isDark ? AppColors.hairlineDark : AppColors.outline,
      highlightColor:
          isDark ? AppColors.surfaceElevatedDark : AppColors.outlineSubtle,
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(BlastSafeTheme.spaceLg),
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => Container(
          height: itemHeight,
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceSubtleDark : Colors.white,
            borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
          ),
        ),
      ),
    );
  }
}

class BlastEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  const BlastEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BlastSafeTheme.space2xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.primaryContainer.withOpacity(0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 30, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.titleM.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              textAlign: TextAlign.center,
              style: AppTypography.bodyM.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              BlastPrimaryButton(
                label: actionLabel!,
                onPressed: onAction,
                fullWidth: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class BlastErrorState extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  const BlastErrorState({
    super.key,
    this.title = 'Gagal Memuat Data',
    required this.message,
    this.onRetry,
    this.retryLabel = 'Coba Lagi',
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BlastSafeTheme.space2xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: AppColors.bahayaSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 30,
                color: AppColors.statusBahaya,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.titleM.copyWith(
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.bodyM.copyWith(
                color: AppColors.textSecondaryOf(context),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              BlastPrimaryButton(
                label: retryLabel,
                icon: Icons.refresh_rounded,
                onPressed: onRetry,
                fullWidth: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class BlastOfflineBanner extends StatelessWidget {
  final String? lastUpdatedLabel;
  final VoidCallback? onRetry;

  const BlastOfflineBanner({
    super.key,
    this.lastUpdatedLabel,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.waspadaSoft,
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
        border: Border.all(color: AppColors.statusWaspada.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 18,
            color: AppColors.waspadaText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              lastUpdatedLabel != null
                  ? 'Mode offline · Data terakhir $lastUpdatedLabel'
                  : 'Koneksi terputus · Menampilkan data tersimpan jika tersedia',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.waspadaText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.waspadaText,
                minimumSize: const Size(48, 36),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Muat Ulang'),
            ),
        ],
      ),
    );
  }
}

class BlastPermissionState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String primaryLabel;
  final VoidCallback onRequestPermission;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  const BlastPermissionState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.primaryLabel,
    required this.onRequestPermission,
    this.secondaryLabel,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BlastSafeTheme.space2xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(
                color: AppColors.infoSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.titleL,
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: AppTypography.bodyM.copyWith(
                color: AppColors.onSurfaceSecondary,
              ),
            ),
            const SizedBox(height: 20),
            BlastPrimaryButton(
              label: primaryLabel,
              onPressed: onRequestPermission,
            ),
            if (secondaryLabel != null && onSecondary != null) ...[
              const SizedBox(height: 10),
              BlastSecondaryButton(
                label: secondaryLabel!,
                onPressed: onSecondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
