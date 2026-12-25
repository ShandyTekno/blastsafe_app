// lib/features/profile/profile_sub_screens.dart
// Implementasi b4_edit_profil_pribadi, b4_riwayat_laporan_saya,
// b4_laporan_tersimpan, dan b4_profil_pengguna_lain (tanpa follow/follower).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../auth/auth_controller.dart';
import '../forum/forum_controller.dart';
import '../forum/report_detail_screen.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final session = context.read<AuthController>().session;
    _nameCtrl.text = session.displayName ?? '';
    _usernameCtrl.text = session.username ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _errorText = null);

    final res = await context.read<AuthController>().updateProfile(
          displayName: _nameCtrl.text,
          username: _usernameCtrl.text,
          bio: _bioCtrl.text,
        );
    if (!mounted) return;
    if (!res.success) {
      setState(() => _errorText = res.errorMessage);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profil berhasil diperbarui.')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthController>().isLoading;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Edit Profil'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: BlastCard(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  BlastTextField(
                    label: 'Nama Lengkap',
                    controller: _nameCtrl,
                    requiredField: true,
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Nama minimal 2 karakter'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  BlastTextField(
                    label: 'Username',
                    controller: _usernameCtrl,
                    requiredField: true,
                    validator: (v) => (v == null || v.trim().length < 3)
                        ? 'Username minimal 3 karakter'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  BlastTextField(
                    label: 'Bio',
                    hint: 'Ceritakan singkat tentang Anda (opsional)',
                    controller: _bioCtrl,
                    maxLines: 3,
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _errorText!,
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.statusBahaya,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  BlastPrimaryButton(
                    label: 'Simpan Perubahan',
                    isLoading: isLoading,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthController>();
      context.read<ForumController>().loadMyReports(auth.session);
    });
  }

  @override
  Widget build(BuildContext context) {
    final reports = context.watch<ForumController>().myReports;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(
        title: 'Laporan Saya',
        subtitle: 'Riwayat & status pemeriksaan laporan Anda',
      ),
      body: reports.isEmpty
          ? const BlastEmptyState(
              icon: Icons.assignment_outlined,
              title: 'Belum Ada Laporan',
              description:
                  'Laporan yang Anda kirim melalui kamera langsung akan muncul di sini beserta status pemeriksaannya.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: reports.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (ctx, i) {
                final r = reports[i];
                return BlastCard(
                  padding: const EdgeInsets.all(16),
                  onTap: r.isPublic
                      ? () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReportDetailScreen(post: r),
                            ),
                          )
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PublicationBadge(
                        state: r.publicationState,
                        source: r.publicationSource,
                        verification: r.officialVerification,
                      ),
                      const SizedBox(height: 10),
                      Text(r.description, style: AppTypography.titleS),
                      const SizedBox(height: 6),
                      SourceLabel(
                        sourceText: r.location,
                        icon: Icons.location_on_outlined,
                      ),
                      if (r.rejectionReason != null &&
                          r.rejectionReason!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Alasan: ${r.rejectionReason}',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.statusBahaya,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class SavedReportsScreen extends StatefulWidget {
  const SavedReportsScreen({super.key});

  @override
  State<SavedReportsScreen> createState() => _SavedReportsScreenState();
}

class _SavedReportsScreenState extends State<SavedReportsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthController>();
      context.read<ForumController>().loadSavedReports(auth.session);
    });
  }

  @override
  Widget build(BuildContext context) {
    final saved = context.watch<ForumController>().savedReports;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(
        title: 'Tersimpan',
        subtitle: 'Daftar tersimpan bersifat privat hanya untuk Anda',
      ),
      body: saved.isEmpty
          ? const BlastEmptyState(
              icon: Icons.bookmark_outline_rounded,
              title: 'Belum Ada Laporan Tersimpan',
              description:
                  'Simpan laporan penting dari Forum Warga agar mudah ditemukan kembali saat dibutuhkan.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: saved.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (ctx, i) {
                final r = saved[i];
                return BlastCard(
                  padding: const EdgeInsets.all(16),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ReportDetailScreen(post: r),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PublicationBadge(
                        state: r.publicationState,
                        source: r.publicationSource,
                        verification: r.officialVerification,
                      ),
                      const SizedBox(height: 8),
                      Text(r.description, style: AppTypography.titleS),
                      const SizedBox(height: 6),
                      SourceLabel(
                        sourceText: '${r.authorName} · ${r.location}',
                        icon: Icons.location_on_outlined,
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// Profil publik pengguna lain (b4_profil_pengguna_lain).
/// Strictly public: tidak menampilkan email, HP, simpanan, atau fitur follow/follower.
class PublicUserProfileScreen extends StatelessWidget {
  final String displayName;
  final String username;
  final String bio;
  final int totalPublicReports;
  final int verifiedPublicReports;

  const PublicUserProfileScreen({
    super.key,
    required this.displayName,
    required this.username,
    this.bio = '',
    this.totalPublicReports = 0,
    this.verifiedPublicReports = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BlastAppBar(title: '@$username'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          BlastCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: AppColors.primaryContainer,
                      child: Text(
                        displayName.isNotEmpty
                            ? displayName[0].toUpperCase()
                            : 'W',
                        style: AppTypography.headlineM.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(displayName, style: AppTypography.titleL),
                          Text('@$username', style: AppTypography.bodyS),
                        ],
                      ),
                    ),
                  ],
                ),
                if (bio.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(bio, style: AppTypography.bodyM),
                ],
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '$totalPublicReports',
                            style: AppTypography.titleL,
                          ),
                          const Text(
                            'Laporan Publik',
                            style: AppTypography.bodyS,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '$verifiedPublicReports',
                            style: AppTypography.titleL.copyWith(
                              color: AppColors.statusAman,
                            ),
                          ),
                          const Text(
                            'Terverifikasi Admin',
                            style: AppTypography.bodyS,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const BlastEmptyState(
            icon: Icons.article_outlined,
            title: 'Riwayat Laporan Publik',
            description:
                'Hanya laporan berstatus publik milik pengguna ini yang ditampilkan di sini.',
          ),
        ],
      ),
    );
  }
}
