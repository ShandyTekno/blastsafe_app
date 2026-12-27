// lib/features/admin/dashboard/admin_dashboard_screen.dart
// Dashboard Administrator BlastSafe 2.0 (admin_dashboard).
// Seluruh statistik berasal dari sumber data kanonik (tanpa angka hardcoded).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../app/shells/admin_shell.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/models/blast_models.dart';
import '../../../core/widgets/blast_brand_logo.dart';
import '../../../core/widgets/blast_design_widgets.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badges.dart';
import '../../auth/auth_controller.dart';
import '../../public_data/public_data_controller.dart';
import '../broadcasts/admin_broadcast_screens.dart';
import '../management/admin_crud_screens.dart';
import '../management/admin_management_controller.dart';
import '../moderation/admin_moderation_controller.dart';

class AdminDashboardScreen extends StatefulWidget {
  final void Function(int tabIndex)? onSwitchTab;

  const AdminDashboardScreen({super.key, this.onSwitchTab});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshAll();
    });
  }

  Future<void> _refreshAll() async {
    if (!mounted) return;
    final pub = context.read<PublicDataController>();
    final mod = context.read<AdminModerationController>();
    final mgmt = context.read<AdminManagementController>();
    await Future.wait([
      pub.refreshAll(),
      mod.loadAll(),
      mgmt.loadAll(),
    ]);
    await pub.refreshAllDistrictWeatherStatuses();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AuthController>().session;
    final pub = context.watch<PublicDataController>();
    final mod = context.watch<AdminModerationController>();
    final mgmt = context.watch<AdminManagementController>();

    final totalUsers = mgmt.users.length;
    final totalReports = mod.allItems.length;
    final publishedCount = mod.publishedItems.length;
    final pendingCount = mod.manualReviewQueue.length;
    final rejectedCount = mod.rejectedItems.length;
    final aiPublishedCount = mod.aiPublishedItems.length;
    final verifiedCount = mod.verifiedItems.length;

    final districts = pub.districts;
    final daruratCount = districts
        .where((d) => d.floodLevel == DistrictFloodLevel.bahaya)
        .length;
    final siagaCount = districts
        .where((d) => d.floodLevel == DistrictFloodLevel.siaga)
        .length;
    final waspadaCount = districts
        .where((d) => d.floodLevel == DistrictFloodLevel.waspada)
        .length;
    final normalCount = districts
        .where((d) => d.floodLevel == DistrictFloodLevel.aman)
        .length;
    final unknownCount = districts
        .where((d) => d.floodLevel == DistrictFloodLevel.unknown)
        .length;

    final liveCctvCount = pub.cctvCameras
        .where((c) => c.isActive && c.healthStatus == CctvStreamStatus.live)
        .length;
    final offlineCctvCount = pub.cctvCameras
        .where((c) => !c.isActive || c.healthStatus != CctvStreamStatus.live)
        .length;
    final unconfirmedShelters = pub.unconfirmedShelters;

    final trendCounts = _computeLast7DaysTrend(mod);
    final recentActivities = _combineActivities(mgmt, mod);

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              pub.refreshAll(),
              mod.loadAll(),
              mgmt.loadAll(),
            ]);
          },
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              AdminShell.overlayBottomClearance(context) + 24,
            ),
            children: [
              // Header Command Center
              Row(
                children: [
                  (session.avatarUrl != null &&
                          session.avatarUrl!.startsWith('http'))
                      ? CircleAvatar(
                          radius: 22,
                          backgroundColor: AppColors.primaryDark,
                          backgroundImage:
                              CachedNetworkImageProvider(session.avatarUrl!),
                        )
                      : const BlastBrandLogo(size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pusat Kendali Admin',
                          style: AppTypography.headlineM.copyWith(
                            fontSize: 20,
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                        Text(
                          'Halo, ${session.displayName ?? "Administrator"} · Bandar Lampung',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Muat ulang data',
                    onPressed: _refreshAll,
                    icon: Icon(
                      Icons.refresh_rounded,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              if (mgmt.errorMessage != null || mod.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.bahayaSoft,
                    borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          mgmt.errorMessage ??
                              mod.errorMessage ??
                              'Gagal memuat data admin.',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.bahayaText,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _refreshAll,
                        child: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                ),
              ],

              if ((pub.isLoading || mod.isLoading || mgmt.isLoading) &&
                  totalReports == 0 &&
                  totalUsers == 0)
                const BlastLoadingSkeleton(itemCount: 3, itemHeight: 100),

              // Unified Ringkasan Operasional (2 kolom × 3 baris)
              _UnifiedOpsSummaryCard(
                rows: [
                  (
                    _OpsStatSpec(
                      value: '$totalUsers',
                      title: 'Pengguna Terdaftar',
                      subtitle:
                          '${mgmt.users.where((u) => u.emailVerified).length} terverifikasi',
                      icon: Icons.people_alt_outlined,
                      color: AppColors.primary,
                    ),
                    _OpsStatSpec(
                      value: '$totalReports',
                      title: 'Total Laporan Masuk',
                      subtitle: '$publishedCount tayang · $rejectedCount ditolak',
                      icon: Icons.article_outlined,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  (
                    _OpsStatSpec(
                      value: '$pendingCount',
                      title: 'Menunggu Validasi',
                      subtitle: 'Antrean moderasi manual',
                      icon: Icons.hourglass_top_rounded,
                      color: pendingCount > 0
                          ? AppColors.statusWaspada
                          : AppColors.statusAman,
                    ),
                    _OpsStatSpec(
                      value: '$aiPublishedCount',
                      title: 'Publikasi AI',
                      subtitle: '$verifiedCount terverifikasi resmi',
                      icon: Icons.auto_awesome_outlined,
                      color: AppColors.cctv,
                    ),
                  ),
                  (
                    _OpsStatSpec(
                      value: '${pub.totalShelters}',
                      title: 'Lokasi Evakuasi',
                      subtitle:
                          '${pub.operationalShelters} operasional · ${pub.unconfirmedShelters} belum terkonfirmasi',
                      icon: Icons.home_work_outlined,
                      color: AppColors.statusAman,
                    ),
                    _OpsStatSpec(
                      value: '${pub.cctvCameras.length}',
                      title: 'CCTV Terdaftar',
                      subtitle:
                          '${pub.activeCctvCount} aktif Admin · $liveCctvCount LIVE terkonfirmasi',
                      icon: Icons.videocam_outlined,
                      color: AppColors.cctv,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Ringkasan Status 20 Kecamatan (Semi-Otomatis BMKG + Override Admin)
              _SectionCard(
                title: 'Status Wilayah (${districts.length} Kecamatan)',
                trailing: TextButton(
                  onPressed: () => widget.onSwitchTab?.call(1),
                  child: const Text('Monitoring'),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (districts.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 8,
                          child: Row(
                            children: [
                              if (daruratCount > 0)
                                Expanded(
                                  flex: daruratCount,
                                  child: Container(color: AppColors.statusBahaya),
                                ),
                              if (siagaCount > 0)
                                Expanded(
                                  flex: siagaCount,
                                  child: Container(color: AppColors.statusSiaga),
                                ),
                              if (waspadaCount > 0)
                                Expanded(
                                  flex: waspadaCount,
                                  child: Container(color: AppColors.statusWaspada),
                                ),
                              if (normalCount > 0)
                                Expanded(
                                  flex: normalCount,
                                  child: Container(color: AppColors.statusAman),
                                ),
                              if (unknownCount > 0)
                                Expanded(
                                  flex: unknownCount,
                                  child: Container(color: AppColors.outdated),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _LevelCountChip(
                          label: 'Normal',
                          count: normalCount,
                          bg: AppColors.amanSoft,
                          fg: AppColors.statusAman,
                        ),
                        _LevelCountChip(
                          label: 'Waspada',
                          count: waspadaCount,
                          bg: AppColors.waspadaSoft,
                          fg: AppColors.statusWaspada,
                        ),
                        _LevelCountChip(
                          label: 'Siaga',
                          count: siagaCount,
                          bg: AppColors.siagaSoft,
                          fg: AppColors.statusSiaga,
                        ),
                        _LevelCountChip(
                          label: 'Darurat',
                          count: daruratCount,
                          bg: AppColors.bahayaSoft,
                          fg: AppColors.statusBahaya,
                        ),
                        _LevelCountChip(
                          label: 'Belum Ada Info',
                          count: unknownCount,
                          bg: AppColors.outdatedSoft,
                          fg: AppColors.outdated,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Grafik Tren Laporan 7 Hari Terakhir
              _SectionCard(
                title: 'Tren Laporan (7 Hari Terakhir)',
                child: SizedBox(
                  height: 106,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: trendCounts.map((entry) {
                      final maxCount = trendCounts
                          .map((e) => e.count)
                          .fold<int>(1, (a, b) => a > b ? a : b);
                      final ratio = entry.count / maxCount;
                      return Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${entry.count}',
                              style: AppTypography.bodyS.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimaryOf(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: 18,
                              height: (56 * ratio).clamp(6.0, 56.0),
                              decoration: BoxDecoration(
                                color: entry.count > 0
                                    ? AppColors.primary
                                    : AppColors.hairlineOf(context),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              entry.dayLabel,
                              style: AppTypography.bodyS.copyWith(
                                fontSize: 11,
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Tindakan yang Membutuhkan Perhatian
              _SectionCard(
                title: 'Membutuhkan Perhatian',
                child: Column(
                  children: [
                    _AttentionTile(
                      icon: Icons.assignment_late_outlined,
                      color: pendingCount > 0 ? AppColors.statusWaspada : AppColors.statusAman,
                      title: '$pendingCount laporan menunggu tinjauan manual',
                      subtitle: 'Periksa bukti foto & keputusan AI',
                      onTap: () => widget.onSwitchTab?.call(2),
                    ),
                    const Divider(height: 16),
                    _AttentionTile(
                      icon: Icons.flag_outlined,
                      color: mod.reportedComments.isNotEmpty
                          ? AppColors.statusBahaya
                          : AppColors.statusAman,
                      title:
                          '${mod.reportedComments.length} komentar dilaporkan warga',
                      subtitle: 'Tinjau & hapus komentar melanggar aturan',
                      onTap: () => widget.onSwitchTab?.call(2),
                    ),
                    const Divider(height: 16),
                    _AttentionTile(
                      icon: Icons.videocam_off_outlined,
                      color: offlineCctvCount > 0
                          ? AppColors.statusWaspada
                          : AppColors.statusAman,
                      title: '$offlineCctvCount CCTV belum berstatus LIVE',
                      subtitle: 'Jalankan tes koneksi stream di Kelola CCTV',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AdminCctvListScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 16),
                    _AttentionTile(
                      icon: Icons.home_work_outlined,
                      color: unconfirmedShelters > 0
                          ? AppColors.statusWaspada
                          : AppColors.statusAman,
                      title:
                          '$unconfirmedShelters lokasi evakuasi belum terkonfirmasi',
                      subtitle:
                          'Periksa status operasional di Kelola Lokasi Evakuasi',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AdminShelterListScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Pintasan Pengelolaan
              Text(
                'Pintasan Pengelolaan',
                style: AppTypography.titleL.copyWith(
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _ShortcutPill(
                    icon: Icons.map_outlined,
                    label: 'Status Kecamatan',
                    onTap: () => widget.onSwitchTab?.call(1),
                  ),
                  _ShortcutPill(
                    icon: Icons.home_work_outlined,
                    label: 'Kelola Shelter',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminShelterListScreen(),
                      ),
                    ),
                  ),
                  _ShortcutPill(
                    icon: Icons.videocam_outlined,
                    label: 'Kelola CCTV',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminCctvListScreen(),
                      ),
                    ),
                  ),
                  _ShortcutPill(
                    icon: Icons.manage_accounts_outlined,
                    label: 'Kelola Pengguna',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminUserListScreen(),
                      ),
                    ),
                  ),
                  _ShortcutPill(
                    icon: Icons.campaign_outlined,
                    label: 'Pengumuman Resmi',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AdminBroadcastHubScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Riwayat Aktivitas Admin Terbaru
              _SectionCard(
                title: 'Riwayat Aktivitas Administrator',
                child: recentActivities.isEmpty
                    ? Text(
                        'Belum ada aktivitas administrator yang tercatat pada sesi ini.',
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      )
                    : Column(
                        children: [
                          for (var i = 0;
                              i < recentActivities.take(6).length;
                              i++) ...[
                            if (i > 0)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                                child: BlastHairlineDivider(indent: 48),
                              ),
                            Builder(
                              builder: (ctx) {
                                final act = recentActivities[i];
                                final isDark = AppColors.isDark(ctx);
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? act.color.withOpacity(0.18)
                                            : act.softColor,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        act.icon,
                                        size: 18,
                                        color: act.color,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            act.label,
                                            style:
                                                AppTypography.titleS.copyWith(
                                              color:
                                                  AppColors.textPrimaryOf(ctx),
                                            ),
                                          ),
                                          if (act.reason.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              act.reason,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  AppTypography.bodyS.copyWith(
                                                color:
                                                    AppColors.textSecondaryOf(
                                                  ctx,
                                                ),
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 3),
                                          Text(
                                            '${act.actor} · ${DateFormat('dd MMM, HH:mm', 'id_ID').format(act.time.toUtc().add(const Duration(hours: 7)))} WIB',
                                            style:
                                                AppTypography.bodyS.copyWith(
                                              fontSize: 11,
                                              color: AppColors.textMutedOf(ctx),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_DayTrend> _computeLast7DaysTrend(AdminModerationController mod) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final fmt = DateFormat('E', 'id_ID');
    return List.generate(7, (idx) {
      final day = today.subtract(Duration(days: 6 - idx));
      final count = mod.allItems.where((item) {
        final d = item.post.createdAt;
        return d.year == day.year &&
            d.month == day.month &&
            d.day == day.day;
      }).length;
      return _DayTrend(dayLabel: fmt.format(day), count: count);
    });
  }

  List<_ActivityPreview> _combineActivities(
    AdminManagementController mgmt,
    AdminModerationController mod,
  ) {
    final raw = <_ActivityPreview>[
      ...mgmt.auditLogs.map(
        (l) => _formatActivity(
          action: l.action,
          reason: l.reason,
          actor: l.actorName,
          time: l.createdAt,
        ),
      ),
      ...mod.history.map(
        (h) => _formatActivity(
          action: h.action,
          reason: h.reason,
          actor: h.actorName,
          time: h.createdAt,
        ),
      ),
    ];
    raw.sort((a, b) => b.time.compareTo(a.time));

    final seen = <String>{};
    final deduped = <_ActivityPreview>[];
    for (final item in raw) {
      final minuteBucket = item.time.millisecondsSinceEpoch ~/ 60000;
      final key = '${item.label}|${item.reason}|$minuteBucket';
      if (seen.add(key)) {
        deduped.add(item);
      }
    }
    return deduped;
  }

  _ActivityPreview _formatActivity({
    required String action,
    required String reason,
    required String actor,
    required DateTime time,
  }) {
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(actor.trim());
    final cleanActor =
        (actor.trim().isEmpty || isUuid) ? 'Admin BlastSafe' : actor.trim();

    final meta = switch (action.trim()) {
      'remove_comment' => (
          label: 'Komentar Dihapus',
          icon: Icons.chat_bubble_outline_rounded,
          color: AppColors.statusBahaya,
          soft: AppColors.bahayaSoft,
        ),
      'keep_comment' => (
          label: 'Komentar Dipertahankan',
          icon: Icons.check_circle_outline_rounded,
          color: AppColors.statusAman,
          soft: AppColors.amanSoft,
        ),
      'remove' || 'remove_report' => (
          label: 'Laporan Dihapus',
          icon: Icons.delete_outline_rounded,
          color: AppColors.statusBahaya,
          soft: AppColors.bahayaSoft,
        ),
      'dismiss_abuse_report' => (
          label: 'Aduan Ditolak',
          icon: Icons.shield_outlined,
          color: AppColors.outdatedText,
          soft: AppColors.outdatedSoft,
        ),
      'publish_manual' || 'approve_publication' => (
          label: 'Laporan Dipublikasikan',
          icon: Icons.publish_rounded,
          color: AppColors.statusAman,
          soft: AppColors.amanSoft,
        ),
      'official_verify' => (
          label: 'Laporan Terverifikasi Resmi',
          icon: Icons.verified_outlined,
          color: AppColors.primary,
          soft: AppColors.infoSoft,
        ),
      'reject' => (
          label: 'Laporan Ditolak',
          icon: Icons.block_outlined,
          color: AppColors.statusSiaga,
          soft: AppColors.siagaSoft,
        ),
      'update_district_status' => (
          label: 'Status Kecamatan Diperbarui',
          icon: Icons.map_outlined,
          color: AppColors.primary,
          soft: AppColors.infoSoft,
        ),
      'save_shelter' => (
          label: 'Lokasi Evakuasi Diperbarui',
          icon: Icons.home_work_outlined,
          color: AppColors.statusAman,
          soft: AppColors.amanSoft,
        ),
      'delete_shelter' => (
          label: 'Lokasi Evakuasi Dihapus',
          icon: Icons.delete_outline_rounded,
          color: AppColors.statusBahaya,
          soft: AppColors.bahayaSoft,
        ),
      'save_cctv' || 'delete_cctv' => (
          label: 'Kamera CCTV Diperbarui',
          icon: Icons.videocam_outlined,
          color: AppColors.cctv,
          soft: AppColors.purpleSoft,
        ),
      'block_user' || 'unblock_user' => (
          label: 'Status Akun Pengguna Diubah',
          icon: Icons.manage_accounts_outlined,
          color: AppColors.statusWaspada,
          soft: AppColors.waspadaSoft,
        ),
      _ => (
          label: 'Aktivitas Moderasi',
          icon: Icons.history_rounded,
          color: AppColors.primary,
          soft: AppColors.infoSoft,
        ),
    };

    return _ActivityPreview(
      label: meta.label,
      reason: reason.trim(),
      actor: cleanActor,
      time: time,
      icon: meta.icon,
      color: meta.color,
      softColor: meta.soft,
    );
  }
}

class _DayTrend {
  final String dayLabel;
  final int count;
  const _DayTrend({required this.dayLabel, required this.count});
}

class _ActivityPreview {
  final String label;
  final String reason;
  final String actor;
  final DateTime time;
  final IconData icon;
  final Color color;
  final Color softColor;

  const _ActivityPreview({
    required this.label,
    required this.reason,
    required this.actor,
    required this.time,
    required this.icon,
    required this.color,
    required this.softColor,
  });
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
        border: Border.all(color: AppColors.hairlineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textSecondaryOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Text(
            value,
            style: AppTypography.headlineL.copyWith(fontSize: 24, color: color),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyS.copyWith(
              color: AppColors.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactStatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String value;

  const _CompactStatCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
        border: Border.all(color: AppColors.hairlineOf(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
                Text(
                  value,
                  style: AppTypography.titleL.copyWith(
                    fontSize: 16,
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OpsStatSpec {
  final String value;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _OpsStatSpec({
    required this.value,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
  });
}

class _UnifiedOpsSummaryCard extends StatelessWidget {
  final List<(_OpsStatSpec, _OpsStatSpec)> rows;

  const _UnifiedOpsSummaryCard({required this.rows});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceElevatedOf(context),
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
        border: Border.all(color: AppColors.hairlineOf(context)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const BlastHairlineDivider(),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _OpsStatCell(spec: rows[i].$1)),
                  VerticalDivider(
                    width: 1,
                    thickness: 0.75,
                    color: AppColors.hairlineOf(context),
                  ),
                  Expanded(child: _OpsStatCell(spec: rows[i].$2)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OpsStatCell extends StatelessWidget {
  final _OpsStatSpec spec;
  const _OpsStatCell({required this.spec});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  spec.value,
                  style: AppTypography.headlineM.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  spec.title,
                  style: AppTypography.labelM.copyWith(
                    color: AppColors.textPrimaryOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  spec.subtitle,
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
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: spec.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(spec.icon, color: spec.color, size: 28),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.title,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
        border: Border.all(color: AppColors.hairlineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.titleL.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _LevelCountChip extends StatelessWidget {
  final String label;
  final int count;
  final Color bg;
  final Color fg;

  const _LevelCountChip({
    required this.label,
    required this.count,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$label: $count',
        style: AppTypography.bodyS.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AttentionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _AttentionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.bodyM.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.onSurfaceSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.onSurfaceSecondary),
        ],
      ),
    );
  }
}

class _ShortcutPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ShortcutPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 18, color: AppColors.primary),
      label: Text(label),
            onPressed: onTap,
      backgroundColor: AppColors.surfaceElevatedOf(context),
      side: BorderSide(color: AppColors.hairlineOf(context)),
      labelStyle: AppTypography.labelM.copyWith(
        color: AppColors.textPrimaryOf(context),
      ),
    );
  }
}
