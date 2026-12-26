// lib/core/widgets/blast_bottom_sheet.dart
// Bottom sheet & dialog konfirmasi standar BlastSafe 2.0 dengan SafeArea & drag handle.

import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import 'app_buttons.dart';

Future<T?> showBlastBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool isDismissible = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    useSafeArea: true,
    backgroundColor: AppColors.surfaceElevatedOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(BlastSafeTheme.radius2xl),
      ),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.hairlineOf(ctx),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(child: builder(ctx)),
          ],
        ),
      ),
    ),
  );
}

Future<bool> showBlastConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Konfirmasi',
  String cancelLabel = 'Batal',
  bool isDestructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surfaceElevatedOf(ctx),
      title: Text(
        title,
        style: AppTypography.titleL.copyWith(
          color: AppColors.textPrimaryOf(ctx),
        ),
      ),
      content: Text(
        message,
        style: AppTypography.bodyM.copyWith(
          color: AppColors.textSecondaryOf(ctx),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actions: [
        Row(
          children: [
            Expanded(
              child: BlastSecondaryButton(
                label: cancelLabel,
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: isDestructive
                  ? BlastDestructiveButton(
                      label: confirmLabel,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    )
                  : BlastPrimaryButton(
                      label: confirmLabel,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    ),
            ),
          ],
        ),
      ],
    ),
  );
  return result ?? false;
}
