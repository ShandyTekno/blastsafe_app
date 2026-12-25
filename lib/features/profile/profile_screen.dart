// lib/features/profile/profile_screen.dart
// Implementasi layar warga_profil & b4_profil_pengguna_tamu sesuai desain Stitch final.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/status_badges.dart';
import '../admin/management/admin_management_controller.dart';
import '../admin/moderation/admin_moderation_controller.dart';
import '../auth/auth_controller.dart';
import '../forum/forum_controller.dart';
import '../notifications/notification_controller.dart';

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
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            Row(
              children: [
                const Text('Profil Tamu', style: AppTypography.headlineM),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: Text(
                    'Mode Tamu',
                    style: AppTypography.labelM.copyWith(
                      color: AppColors.onSurfaceSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            BlastCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: AppColors.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_outline_rounded,
                      size: 32,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Masuk ke Akun BlastSafe',
                    style: AppTypography.titleL,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Anda sedang menjelajah sebagai Tamu. Masuk atau buat akun untuk berkontribusi laporan dan berdiskusi.',
                    style: AppTypography.bodyM.copyWith(
                      color: AppColors.onSurfaceSecondary,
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
                  const SizedBox(height: 10),
                  BlastSecondaryButton(
                    label: 'Masuk dengan Nomor HP',
                    icon: Icons.smartphone_outlined,
                    onPressed: () => Navigator.of(context)
                        .pushNamed(AppRoutes.authPhoneLogin),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            BlastCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Keuntungan Akun Warga', style: AppTypography.titleS),
                  const SizedBox(height: 12),
                  const _BenefitRow(
                    text:
                        'Kirim laporan banjir dan cuaca langsung dari kamera dengan koordinat GPS akurat.',
                  ),
                  const SizedBox(height: 10),
                  const _BenefitRow(
                    text:
                        'Sukai, komentari, dan simpan informasi penting di Forum Warga.',
                  ),
                  const SizedBox(height: 10),
                  const _BenefitRow(
                    text:
                        'Pantau riwayat verifikasi laporan dan terima notifikasi moderasi.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            BlastCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _ProfileMenuTile(
                    icon: Icons.help_outline_rounded,
                    iconColor: AppColors.primary,
                    title: 'Bantuan & Panduan',
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.guides),
                  ),
                  const Divider(height: 1),
                  const _ProfileMenuTile(
                    icon: Icons.info_outline_rounded,
                    iconColor: AppColors.primary,
                    title: 'Informasi Aplikasi',
                    trailingText: 'BlastSafe v2.0',
                  ),
                  const Divider(height: 1),
                  _ProfileMenuTile(
                    icon: Icons.privacy_tip_outlined,
                    iconColor: AppColors.primary,
                    title: 'Kebijakan Privasi',
                    onTap: () => Navigator.of(context)
                        .pushNamed(AppRoutes.profilePrivacySettings),
                  ),
                ],
              ),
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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ForumController>().loadMyReports(widget.session);
    });
  }

  Future<void> _refresh() async {
    await context.read<ForumController>().loadMyReports(widget.session);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final forum = context.watch<ForumController>();
    final myReports = forum.myReports;
    final totalCount = myReports.length;
    final pendingCount = myReports
        .where(
          (r) =>
              r.publicationState == PublicationState.pendingValidation ||
              r.publicationState == PublicationState.pendingAdmin ||
              r.publicationState == PublicationState.reviewingAi ||
              r.publicationState == PublicationState.uploading,
        )
        .length;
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

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            Row(
              children: [
                const Text('Profil Saya', style: AppTypography.headlineM),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: 'Pengaturan Akun',
                  onPressed: () => Navigator.of(context)
                      .pushNamed(AppRoutes.profileAccountSettings),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!session.emailVerified) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.waspadaSoft,
                  borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
                  border: Border.all(
                    color: AppColors.statusWaspada.withOpacity(0.35),
                  ),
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
                        'Email belum diverifikasi. Verifikasi email untuk mengirim laporan dan berinteraksi di forum.',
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
            ],
            BlastCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    session.displayName ?? 'Warga BlastSafe',
                                    style: AppTypography.headlineM,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (session.emailVerified) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.verified_outlined,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '@${session.username ?? 'warga'}',
                              style: AppTypography.bodyS,
                            ),
                            const SizedBox(height: 8),
                            if (session.emailVerified)
                              const BlastBadge(
                                label: 'Email Terverifikasi',
                                backgroundColor: AppColors.infoSoft,
                                foregroundColor: AppColors.infoText,
                                icon: Icons.mark_email_read_outlined,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: AppColors.primaryContainer,
                        child: Text(
                          (session.displayName?.isNotEmpty ?? false)
                              ? session.displayName![0].toUpperCase()
                              : 'W',
                          style: AppTypography.headlineM.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.outline),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '$totalCount',
                                style: AppTypography.headlineL,
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Total Laporan',
                                style: AppTypography.bodyS,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.outline),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '$verifiedCount',
                                style: AppTypography.headlineL.copyWith(
                                  color: AppColors.statusAman,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Terverifikasi Admin',
                                style: AppTypography.bodyS,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      BlastBadge(
                        label: 'Menunggu Validasi: $pendingCount',
                        backgroundColor: AppColors.waspadaSoft,
                        foregroundColor: AppColors.waspadaText,
                      ),
                      BlastBadge(
                        label: 'Terpublikasi: $publishedCount',
                        backgroundColor: AppColors.primaryContainer,
                        foregroundColor: AppColors.primary,
                      ),
                      BlastBadge(
                        label: 'Ditolak: $rejectedCount',
                        backgroundColor: AppColors.bahayaSoft,
                        foregroundColor: AppColors.bahayaText,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  BlastSecondaryButton(
                    label: 'Edit Profil',
                    onPressed: () => Navigator.of(context)
                        .pushNamed(AppRoutes.profileEdit),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            BlastCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _ProfileMenuTile(
                    icon: Icons.assignment_outlined,
                    iconColor: AppColors.primary,
                    iconBg: AppColors.infoSoft,
                    title: 'Laporan Saya',
                    subtitle: 'Riwayat & status pemeriksaan laporan',
                    onTap: () => Navigator.of(context)
                        .pushNamed(AppRoutes.profileMyReports),
                  ),
                  const Divider(height: 1),
                  _ProfileMenuTile(
                    icon: Icons.bookmark_outline_rounded,
                    iconColor: AppColors.statusAman,
                    iconBg: AppColors.amanSoft,
                    title: 'Tersimpan',
                    subtitle: 'Laporan & informasi penting tersimpan',
                    onTap: () => Navigator.of(context)
                        .pushNamed(AppRoutes.profileSavedReports),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            BlastCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _ProfileMenuTile(
                    icon: Icons.manage_accounts_outlined,
                    iconColor: AppColors.primary,
                    title: 'Pengaturan Akun',
                    onTap: () => Navigator.of(context)
                        .pushNamed(AppRoutes.profileAccountSettings),
                  ),
                  const Divider(height: 1),
                  _ProfileMenuTile(
                    icon: Icons.notifications_outlined,
                    iconColor: AppColors.primary,
                    title: 'Pengaturan Notifikasi',
                    onTap: () => Navigator.of(context)
                        .pushNamed(AppRoutes.profileNotificationSettings),
                  ),
                  const Divider(height: 1),
                  _ProfileMenuTile(
                    icon: Icons.lock_outline_rounded,
                    iconColor: AppColors.primary,
                    title: 'Pengaturan Privasi',
                    onTap: () => Navigator.of(context)
                        .pushNamed(AppRoutes.profilePrivacySettings),
                  ),
                  const Divider(height: 1),
                  _ProfileMenuTile(
                    icon: Icons.logout_rounded,
                    iconColor: AppColors.statusBahaya,
                    title: 'Keluar',
                    titleColor: AppColors.statusBahaya,
                    showChevron: false,
                    onTap: () async {
                      final ok = await showBlastConfirmDialog(
                        context: context,
                        title: 'Keluar dari Akun?',
                        message:
                            'Anda akan kembali ke Mode Tamu. Informasi publik, peta, panduan, dan kontak darurat tetap dapat diakses.',
                        confirmLabel: 'Keluar',
                        isDestructive: true,
                      );
                      if (!ok || !context.mounted) return;
                      final auth = context.read<AuthController>();
                      final session = auth.session;
                      await context
                          .read<NotificationController>()
                          .onLogout(session);
                      if (!context.mounted) return;
                      context.read<ForumController>().clearSessionState();
                      context
                          .read<AdminModerationController>()
                          .clearSessionState();
                      context
                          .read<AdminManagementController>()
                          .clearSessionState();
                      await auth.signOut(deferNotify: true);
                      AppRouter.navigatorKey.currentState
                          ?.pushNamedAndRemoveUntil(
                        AppRoutes.wargaRoot,
                        (_) => false,
                      );
                      auth.notifySessionChanged();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  final String text;
  const _BenefitRow({required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.check_circle_outline_rounded,
          size: 18,
          color: AppColors.statusAman,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: AppTypography.bodyS.copyWith(color: AppColors.onSurface),
          ),
        ),
      ],
    );
  }
}

class _ProfileMenuTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color? iconBg;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Color? titleColor;
  final bool showChevron;
  final VoidCallback? onTap;

  const _ProfileMenuTile({
    required this.icon,
    required this.iconColor,
    this.iconBg,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.titleColor,
    this.showChevron = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: iconBg != null
          ? Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            )
          : Icon(icon, size: 22, color: iconColor),
      title: Text(
        title,
        style: AppTypography.titleS.copyWith(
          color: titleColor ?? AppColors.onSurface,
        ),
      ),
      subtitle: subtitle != null
          ? Text(subtitle!, style: AppTypography.bodyS)
          : null,
      trailing: trailingText != null
          ? Text(
              trailingText!,
              style: AppTypography.bodyS.copyWith(
                color: AppColors.onSurfaceSecondary,
              ),
            )
          : (showChevron
              ? const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.onSurfaceMuted,
                )
              : null),
    );
  }
}
