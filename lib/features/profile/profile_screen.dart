// lib/features/profile/profile_screen.dart
// Implementasi Profil Warga 2.0 (Fase 10B.3): header modern terinspirasi Instagram
// dengan identitas BlastSafe, BlastStatStrip, tab Laporan Saya & Tersimpan,
// serta akses ke Pengaturan bergaya Meta Settings (Light & Dark Mode).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../app/shells/warga_shell.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/theme_controller.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../auth/auth_controller.dart';
import '../forum/forum_controller.dart';
import '../forum/forum_models.dart';
import '../forum/report_detail_screen.dart';
import '../public_data/public_data_controller.dart';
import 'settings_screens.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    if (auth.session.isGuest) {
      return const _GuestProfileView();
    }
    return _AuthenticatedProfileView(session: auth.session);
  }
}

class _GuestProfileView extends StatelessWidget {
  const _GuestProfileView();

  @override
  Widget build(BuildContext context) {
    final themeCtrl = context.watch<ThemeController>();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.only(
            bottom: WargaShell.overlayBottomClearance(context) + 24,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Row(
                children: [
                  Text(
                    'Profil Tamu',
                    style: AppTypography.headlineM.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const Spacer(),
                  BlastBadge(
                    label: 'Mode Tamu',
                    backgroundColor: AppColors.surfaceSubtleOf(context),
                    foregroundColor: AppColors.textSecondaryOf(context),
                  ),
                ],
              ),
            ),
            const BlastHairlineDivider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Image.asset(
                      'assets/images/logo/icon.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Masuk ke Akun BlastSafe',
                    style: AppTypography.titleL.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Anda sedang menjelajah sebagai Tamu. Masuk atau buat akun untuk berkontribusi laporan dan berdiskusi.',
                    style: AppTypography.bodyM.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: BlastPrimaryButton(
                          label: 'Masuk',
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.authEmailLogin),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BlastSecondaryButton(
                          label: 'Buat Akun',
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.authRegister),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  BlastSecondaryButton(
                    label: 'Lanjutkan dengan Google',
                    icon: Icons.g_mobiledata_rounded,
                    onPressed: () async {
                      final res =
                          await context.read<AuthController>().signInWithGoogle();
                      if (!context.mounted) return;
                      if (!res.success) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res.errorMessage ??
                                  'Google Sign-In belum tersedia.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  if (AppConfig.phoneOtpEnabled) ...[
                    const SizedBox(height: 10),
                    BlastSecondaryButton(
                      label: 'Masuk dengan Nomor HP',
                      icon: Icons.smartphone_outlined,
                      onPressed: () => Navigator.of(context)
                          .pushNamed(AppRoutes.authPhoneLogin),
                    ),
                  ],
                ],
              ),
            ),
            const BlastHairlineDivider(),
            BlastSettingsGroup(
              title: 'Preferensi & Bantuan',
              children: [
                BlastSettingsTile(
                  icon: themeCtrl.isDark
                      ? Icons.dark_mode_outlined
                      : Icons.light_mode_outlined,
                  title: 'Tampilan & Aksesibilitas',
                  subtitle:
                      '${themeCtrl.preference.label} · ${themeCtrl.fontFamily.label}',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DisplayAccessibilityScreen(),
                    ),
                  ),
                ),
                BlastSettingsTile(
                  icon: Icons.help_outline_rounded,
                  title: 'Bantuan & Panduan',
                  onTap: () => Navigator.of(context).pushNamed(AppRoutes.guides),
                ),
                BlastSettingsTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Kebijakan Privasi',
                  onTap: () => Navigator.of(context)
                      .pushNamed(AppRoutes.profilePrivacySettings),
                ),
                const BlastSettingsTile(
                  icon: Icons.info_outline_rounded,
                  title: 'Informasi Aplikasi',
                  subtitle: 'BlastSafe v2.0',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthenticatedProfileView extends StatefulWidget {
  final UserSession session;
  const _AuthenticatedProfileView({required this.session});

  @override
  State<_AuthenticatedProfileView> createState() =>
      _AuthenticatedProfileViewState();
}

class _AuthenticatedProfileViewState extends State<_AuthenticatedProfileView> {
  int _activeTab = 0; // 0: Laporan Saya, 1: Tersimpan

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final forum = context.read<ForumController>();
      forum.loadMyReports(widget.session);
      forum.loadSavedReports(widget.session);
    });
  }

  Future<void> _refresh() async {
    final forum = context.read<ForumController>();
    await Future.wait([
      forum.loadMyReports(widget.session),
      forum.loadSavedReports(widget.session),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final forum = context.watch<ForumController>();
    final pub = context.watch<PublicDataController>();
    final myReports = forum.myReports;
    final savedReports = forum.savedReports;

    final totalCount = myReports.length;
    final publishedCount = myReports
        .where((r) => r.publicationState == PublicationState.published)
        .length;
    final verifiedCount = myReports
        .where(
          (r) =>
              r.publicationState == PublicationState.published &&
              r.officialVerification == OfficialVerification.verified,
        )
        .length;
    final rejectedCount = myReports
        .where(
          (r) =>
              r.publicationState == PublicationState.rejected ||
              r.publicationState == PublicationState.removed,
        )
        .length;

    String? domicileName;
    if (session.domicileDistrictId != null) {
      for (final d in pub.districts) {
        if (d.id == session.domicileDistrictId) {
          domicileName = d.name;
          break;
        }
      }
    }

    final activeList = _activeTab == 0 ? myReports : savedReports;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              // ── TOP BAR (@username + Pengaturan) ─────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              '@${session.username ?? 'warga'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.titleL.copyWith(
                                color: AppColors.textPrimaryOf(context),
                              ),
                            ),
                          ),
                          if (session.emailVerified) ...[
                            const SizedBox(width: 6),
                            Tooltip(
                              message: 'Akun warga dengan email terverifikasi',
                              child: Icon(
                                Icons.verified_rounded,
                                size: 18,
                                color: AppColors.primaryOf(context),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.settings_outlined,
                        color: AppColors.textPrimaryOf(context),
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      tooltip: 'Pengaturan',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsHubScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (!session.emailVerified)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.waspadaSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.mark_email_unread_outlined,
                          color: AppColors.waspadaText,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Email belum diverifikasi. Verifikasi email untuk mengirim laporan & berkomentar.',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.waspadaText,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.authVerifyEmail),
                          child: const Text('Verifikasi'),
                        ),
                      ],
                    ),
                  ),
                ),

              // ── HEADER PROFIL INSTAGRAM-INSPIRED ─────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        BlastAvatar(
                          name: session.displayName ?? 'Warga',
                          imageUrl: session.avatarUrl,
                          radius: 38,
                          showRing: session.emailVerified,
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                session.displayName ?? 'Warga BlastSafe',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.headlineM.copyWith(
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              const SizedBox(height: 4),
                              if (domicileName != null)
                                Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_outlined,
                                      size: 14,
                                      color: AppColors.textSecondaryOf(context),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'Kec. $domicileName',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.bodyS.copyWith(
                                          color: AppColors.textSecondaryOf(
                                            context,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: BlastSecondaryButton(
                            label: 'Edit Profil',
                            icon: Icons.edit_outlined,
                            onPressed: () => Navigator.of(context)
                                .pushNamed(AppRoutes.profileEdit),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: BlastSecondaryButton(
                            label: 'Pengaturan',
                            icon: Icons.tune_rounded,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SettingsHubScreen(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── STATISTIK FLAT STAT STRIP ────────────────────────────────
              BlastStatStrip(
                items: [
                  BlastStatItem(label: 'Dikirim', value: '$totalCount'),
                  BlastStatItem(
                    label: 'Publik',
                    value: '$publishedCount',
                    valueColor: AppColors.primaryOf(context),
                  ),
                  BlastStatItem(
                    label: 'Resmi Admin',
                    value: '$verifiedCount',
                    valueColor: AppColors.statusAman,
                  ),
                  BlastStatItem(
                    label: 'Ditolak',
                    value: '$rejectedCount',
                    valueColor: AppColors.statusBahaya,
                  ),
                ],
              ),

              // ── TAB LAPORAN SAYA & TERSIMPAN ─────────────────────────────
              Row(
                children: [
                  _ProfileSegmentTab(
                    label: 'Laporan Saya ($totalCount)',
                    icon: Icons.assignment_outlined,
                    selected: _activeTab == 0,
                    onTap: () => setState(() => _activeTab = 0),
                  ),
                  _ProfileSegmentTab(
                    label: 'Tersimpan (${savedReports.length})',
                    icon: Icons.bookmark_border_rounded,
                    selected: _activeTab == 1,
                    onTap: () => setState(() => _activeTab = 1),
                  ),
                ],
              ),
              const BlastHairlineDivider(),

              if (activeList.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: BlastEmptyState(
                    icon: _activeTab == 0
                        ? Icons.assignment_outlined
                        : Icons.bookmark_border_rounded,
                    title: _activeTab == 0
                        ? 'Belum Ada Laporan'
                        : 'Belum Ada Laporan Tersimpan',
                    description: _activeTab == 0
                        ? 'Laporan kondisi lapangan yang Anda kirim akan tampil di sini.'
                        : 'Simpan laporan penting dari Forum untuk diakses kembali di sini.',
                  ),
                )
              else
                ...activeList.map((post) {
                  return _CompactProfileReportRow(
                    post: post,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ReportDetailScreen(post: post),
                      ),
                    ),
                  );
                }),
              SizedBox(
                height: WargaShell.overlayBottomClearance(context) + 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSegmentTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ProfileSegmentTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? AppColors.primaryOf(context)
        : AppColors.textSecondaryOf(context);

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected
                    ? AppColors.primaryOf(context)
                    : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelM.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactProfileReportRow extends StatelessWidget {
  final ForumPost post;
  final VoidCallback onTap;

  const _CompactProfileReportRow({
    required this.post,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasMedia = post.mediaUrl != null && post.mediaUrl!.trim().isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          BlastBadge(
                            label: post.category.label,
                            backgroundColor: AppColors.siagaSoft,
                            foregroundColor: AppColors.siagaText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(
                                post.createdAt
                                    .toUtc()
                                    .add(const Duration(hours: 7)),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textMutedOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        post.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyM.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: AppColors.textSecondaryOf(context),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              post.location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      PublicationBadge(
                        state: post.publicationState,
                        source: post.publicationSource,
                        verification: post.officialVerification,
                      ),
                    ],
                  ),
                ),
                if (hasMedia) ...[
                  const SizedBox(width: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 72,
                      height: 72,
                      color: AppColors.surfaceSubtleOf(context),
                      child: post.isVideo
                          ? Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  color: Colors.black87,
                                  child: const Center(
                                    child: Icon(
                                      Icons.videocam_outlined,
                                      color: Colors.white70,
                                      size: 24,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ],
                            )
                          : Image.network(
                              post.mediaUrl!,
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.broken_image_outlined,
                                color: AppColors.textMutedOf(context),
                              ),
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const BlastHairlineDivider(),
      ],
    );
  }
}
