// lib/features/notifications/notification_center_screen.dart
// Pusat Notifikasi Warga 2.0 (notifikasi_center & notifikasi_detail).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../auth/auth_controller.dart';
import 'notification_controller.dart';
import 'notification_models.dart';

class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({super.key});

  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  NotificationCategory? _selectedCategory;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final session = context.read<AuthController>().session;
      context.read<NotificationController>().initializeForSession(session);
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final session = auth.session;
    final ctrl = context.watch<NotificationController>();

    final allVisible = ctrl.visibleNotifications(session);
    final filtered = _selectedCategory == null
        ? allVisible
        : allVisible.where((n) => n.category == _selectedCategory).toList();
    final unread = ctrl.unreadCount(session);

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: 'Pusat Notifikasi',
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () => ctrl.markAllAsRead(session),
              child: const Text('Tandai Dibaca'),
            ),
          IconButton(
            tooltip: 'Pengaturan Notifikasi',
            onPressed: () => Navigator.of(context).pushNamed(
              AppRoutes.profileNotificationSettings,
            ),
            icon: Icon(
              Icons.tune_rounded,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (ctrl.isOffline)
            Container(
              width: double.infinity,
              color: AppColors.waspadaSoft,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                'Mode Offline: menampilkan notifikasi yang tersimpan.',
                style: AppTypography.bodyS.copyWith(color: AppColors.waspadaText),
              ),
            ),
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: BlastFilterChip(
                    label: 'Semua',
                    selected: _selectedCategory == null,
                    onTap: () => setState(() => _selectedCategory = null),
                  ),
                ),
                ...NotificationCategory.values.map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: BlastFilterChip(
                      label: c.label,
                      selected: _selectedCategory == c,
                      onTap: () => setState(() => _selectedCategory = c),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const BlastHairlineDivider(),
          Expanded(
            child: _buildBody(
              context: context,
              ctrl: ctrl,
              session: session,
              items: filtered,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required NotificationController ctrl,
    required UserSession session,
    required List<BlastNotificationItem> items,
  }) {
    if (ctrl.isLoading && items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (ctrl.errorMessage != null && items.isEmpty && !ctrl.isOffline) {
      return BlastErrorState(
        title: 'Gagal Memuat Notifikasi',
        message: ctrl.errorMessage!,
        onRetry: () => ctrl.loadInbox(session),
      );
    }

    if (_selectedCategory == NotificationCategory.aktivitas && session.isGuest) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const BlastEmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Aktivitas Memerlukan Akun Warga',
              description:
                  'Masuk ke akun Anda untuk melihat notifikasi like, komentar, dan status moderasi laporan Anda. Pengumuman resmi dan kejadian sekitar tetap terbuka untuk tamu.',
            ),
            const SizedBox(height: 16),
            BlastPrimaryButton(
              label: 'Masuk / Daftar',
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.authGateway),
            ),
          ],
        ),
      );
    }

    if (items.isEmpty) {
      return const BlastEmptyState(
        icon: Icons.notifications_none_rounded,
        title: 'Belum Ada Notifikasi',
        description:
            'Peringatan resmi, kejadian sekitar dalam radius 5 km, dan aktivitas laporan Anda akan muncul di sini.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => ctrl.loadInbox(session),
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: items.length,
        separatorBuilder: (_, __) => const BlastHairlineDivider(indent: 16),
        itemBuilder: (_, idx) {
          final item = items[idx];
          return _NotificationTile(
            item: item,
            onTap: () async {
              await ctrl.markAsRead(item.id);
              if (!context.mounted) return;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => NotificationDetailScreen(item: item),
                ),
              );
            },
            onDelete: () => ctrl.deleteNotification(item.id),
          );
        },
      ),
    );
  }
}

class NotificationDetailScreen extends StatelessWidget {
  final BlastNotificationItem item;
  const NotificationDetailScreen({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Detail Notifikasi'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  BlastBadge(
                    label: item.category.label,
                    backgroundColor: AppColors.infoSoft,
                    foregroundColor: AppColors.infoText,
                  ),
                  if (item.priority == 'darurat')
                    const BlastBadge(
                      label: 'Darurat',
                      backgroundColor: AppColors.bahayaSoft,
                      foregroundColor: AppColors.bahayaText,
                    )
                  else if (item.priority == 'penting')
                    const BlastBadge(
                      label: 'Penting',
                      backgroundColor: AppColors.waspadaSoft,
                      foregroundColor: AppColors.waspadaText,
                    ),
                  if (item.reportVerification == OfficialVerification.verified)
                    const BlastBadge(
                      label: 'Terverifikasi Resmi',
                      backgroundColor: AppColors.amanSoft,
                      foregroundColor: AppColors.amanText,
                    )
                  else if (item.reportPublicationSource == PublicationSource.ai)
                    const BlastBadge(
                      label: 'Lolos Pemeriksaan AI',
                      backgroundColor: AppColors.purpleSoft,
                      foregroundColor: AppColors.purpleText,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                item.title,
                style: AppTypography.headlineM.copyWith(
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                DateFormat('dd MMM yyyy · HH:mm', 'id_ID')
                    .format(item.createdAt),
                style: AppTypography.bodyS.copyWith(
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 16),
              const BlastHairlineDivider(),
              const SizedBox(height: 16),
              Text(
                item.body,
                style: AppTypography.bodyL.copyWith(
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          BlastPrimaryButton(
            label: _deepLinkLabel(item.deepLinkType),
            icon: Icons.open_in_new_rounded,
            onPressed: () => _openDeepLink(context, item),
          ),
        ],
      ),
    );
  }

  String _deepLinkLabel(NotificationDeepLinkType type) {
    switch (type) {
      case NotificationDeepLinkType.report:
        return 'Lihat Laporan di Forum';
      case NotificationDeepLinkType.comment:
        return 'Buka Komentar Laporan';
      case NotificationDeepLinkType.shelter:
        return 'Lihat Lokasi Shelter di Peta';
      case NotificationDeepLinkType.district:
        return 'Lihat Status Kecamatan';
      case NotificationDeepLinkType.announcement:
        return 'Kembali ke Beranda';
    }
  }

  void _openDeepLink(BuildContext context, BlastNotificationItem item) {
    switch (item.deepLinkType) {
      case NotificationDeepLinkType.report:
      case NotificationDeepLinkType.comment:
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.wargaForum,
          (_) => false,
        );
        break;
      case NotificationDeepLinkType.shelter:
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.wargaPeta,
          (_) => false,
        );
        break;
      case NotificationDeepLinkType.district:
      case NotificationDeepLinkType.announcement:
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.wargaBeranda,
          (_) => false,
        );
        break;
    }
  }
}

class _NotificationTile extends StatelessWidget {
  final BlastNotificationItem item;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _NotificationTile({
    required this.item,
    required this.onTap,
    required this.onDelete,
  });

  IconData _categoryIcon(NotificationCategory cat) {
    switch (cat) {
      case NotificationCategory.peringatan:
        return Icons.campaign_outlined;
      case NotificationCategory.kejadianSekitar:
        return Icons.water_drop_outlined;
      case NotificationCategory.aktivitas:
        return Icons.notifications_active_outlined;
    }
  }

  Color _categoryColor(BuildContext context, NotificationCategory cat) {
    switch (cat) {
      case NotificationCategory.peringatan:
        return AppColors.statusSiaga;
      case NotificationCategory.kejadianSekitar:
        return AppColors.primaryOf(context);
      case NotificationCategory.aktivitas:
        return AppColors.statusAman;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _categoryColor(context, item.category);
    return InkWell(
      onTap: onTap,
      child: Container(
        color: item.isRead
            ? Colors.transparent
            : AppColors.primaryOf(context).withOpacity(0.06),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(_categoryIcon(item.category), color: accent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (!item.isRead) ...[
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: AppColors.primaryOf(context),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyL.copyWith(
                            color: AppColors.textPrimaryOf(context),
                            fontWeight:
                                item.isRead ? FontWeight.w500 : FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${item.category.label} · ${DateFormat('dd MMM HH:mm', 'id_ID').format(item.createdAt)}',
                    style: AppTypography.bodyS.copyWith(
                      fontSize: 11.5,
                      color: AppColors.textMutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Hapus dari inbox',
              onPressed: onDelete,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: AppColors.textMutedOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
