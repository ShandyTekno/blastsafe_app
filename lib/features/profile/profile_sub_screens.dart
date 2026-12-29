// lib/features/profile/profile_sub_screens.dart
// Implementasi b4_edit_profil_pribadi, b4_riwayat_laporan_saya,
// b4_laporan_tersimpan, dan b4_profil_pengguna_lain (tanpa follow/follower).

import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../auth/auth_controller.dart';
import '../auth/username_availability_field.dart';
import '../forum/forum_controller.dart';
import '../forum/report_detail_screen.dart';
import '../public_data/public_data_controller.dart';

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
  final ImagePicker _picker = ImagePicker();
  File? _pickedAvatar;
  String? _existingAvatarUrl;
  String? _externalAvatarUrl;
  bool _removeAvatar = false;
  bool _usernameValidAndAvailable = true;
  String? _selectedDistrictId;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final session = context.read<AuthController>().session;
    _nameCtrl.text = session.displayName ?? '';
    _usernameCtrl.text = session.username ?? '';
    _existingAvatarUrl = session.avatarUrl;
    _selectedDistrictId = session.domicileDistrictId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 78,
        maxWidth: 800,
        maxHeight: 800,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _pickedAvatar = File(picked.path);
        _externalAvatarUrl = null;
        _removeAvatar = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = 'Gagal memilih foto profil: $e');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _errorText = null);

    final res = await context.read<AuthController>().updateProfile(
          displayName: _nameCtrl.text,
          username: _usernameCtrl.text,
          bio: _bioCtrl.text,
          domicileDistrictId: _selectedDistrictId,
          avatarFile: _pickedAvatar,
          externalAvatarUrl: _externalAvatarUrl,
          removeAvatar: _removeAvatar,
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
    final auth = context.watch<AuthController>();
    final isLoading = auth.isLoading;
    final googlePhoto = auth.session.googleAvatarUrl;
    final districts = context.watch<PublicDataController>().districts;
    final previewRemoteUrl = _externalAvatarUrl ?? _existingAvatarUrl;
    final hasAvatar = _pickedAvatar != null ||
        (!_removeAvatar &&
            previewRemoteUrl != null &&
            previewRemoteUrl.startsWith('http'));

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(title: 'Edit Profil'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: AppColors.primaryContainer,
                    backgroundImage: _pickedAvatar != null
                        ? FileImage(_pickedAvatar!) as ImageProvider
                        : (!_removeAvatar &&
                                previewRemoteUrl != null &&
                                previewRemoteUrl.startsWith('http'))
                            ? CachedNetworkImageProvider(previewRemoteUrl)
                            : null,
                    child: !hasAvatar
                        ? const Icon(
                            Icons.person_rounded,
                            size: 40,
                            color: AppColors.primary,
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  BlastSecondaryButton(
                    label: 'Ubah Foto Profil',
                    icon: Icons.photo_camera_outlined,
                    onPressed: isLoading
                        ? null
                        : () => showBlastBottomSheet<void>(
                              context: context,
                              builder: (ctx) => Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  20,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Ubah Foto Profil',
                                      style: AppTypography.titleL.copyWith(
                                        color: AppColors.textPrimaryOf(ctx),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    ListTile(
                                      leading: Icon(
                                        Icons.camera_alt_outlined,
                                        color: AppColors.primaryOf(ctx),
                                      ),
                                      title: const Text('Ambil Foto dari Kamera'),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        _pickAvatar(ImageSource.camera);
                                      },
                                    ),
                                    ListTile(
                                      leading: Icon(
                                        Icons.photo_library_outlined,
                                        color: AppColors.primaryOf(ctx),
                                      ),
                                      title: const Text('Pilih dari Galeri'),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        _pickAvatar(ImageSource.gallery);
                                      },
                                    ),
                                    if (googlePhoto != null)
                                      ListTile(
                                        leading: Icon(
                                          Icons.g_mobiledata_rounded,
                                          color: AppColors.primaryOf(ctx),
                                        ),
                                        title: const Text('Gunakan Foto Google'),
                                        onTap: () {
                                          Navigator.pop(ctx);
                                          setState(() {
                                            _pickedAvatar = null;
                                            _externalAvatarUrl = googlePhoto;
                                            _removeAvatar = false;
                                          });
                                        },
                                      ),
                                    if (hasAvatar)
                                      ListTile(
                                        leading: const Icon(
                                          Icons.delete_outline,
                                          color: AppColors.statusBahaya,
                                        ),
                                        title: const Text(
                                          'Hapus Foto Profil',
                                          style: TextStyle(
                                            color: AppColors.statusBahaya,
                                          ),
                                        ),
                                        onTap: () {
                                          Navigator.pop(ctx);
                                          setState(() {
                                            _pickedAvatar = null;
                                            _externalAvatarUrl = null;
                                            _removeAvatar = true;
                                          });
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ),
                  ),
                  const SizedBox(height: 16),
                  BlastTextField(
                    label: 'Nama Lengkap',
                    controller: _nameCtrl,
                    requiredField: true,
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Nama minimal 2 karakter'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  UsernameAvailabilityField(
                    controller: _usernameCtrl,
                    currentUsername: auth.session.username,
                    enabled: !isLoading,
                    onValidityChanged: (ok) {
                      if (_usernameValidAndAvailable != ok) {
                        setState(() => _usernameValidAndAvailable = ok);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    value: districts.any((d) => d.id == _selectedDistrictId)
                        ? _selectedDistrictId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Kecamatan Domisili (Opsional)',
                    ),
                    items: districts
                        .map(
                          (d) => DropdownMenuItem<String>(
                            value: d.id,
                            child: Text(d.name),
                          ),
                        )
                        .toList(),
                    onChanged: isLoading
                        ? null
                        : (v) => setState(() => _selectedDistrictId = v),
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
                    onPressed: _usernameValidAndAvailable ? _save : null,
                  ),
                ],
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
  final String? avatarUrl;
  final String bio;
  final int totalPublicReports;
  final int verifiedPublicReports;

  const PublicUserProfileScreen({
    super.key,
    required this.displayName,
    required this.username,
    this.avatarUrl,
    this.bio = '',
    this.totalPublicReports = 0,
    this.verifiedPublicReports = 0,
  });

  void _openAvatarPreview(BuildContext context) {
    if (avatarUrl == null || !avatarUrl!.startsWith('http')) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: CachedNetworkImage(
                    imageUrl: avatarUrl!,
                    fit: BoxFit.contain,
                    placeholder: (_, __) => const CircularProgressIndicator(
                      color: Colors.white,
                    ),
                    errorWidget: (_, __, ___) => const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white70,
                      size: 48,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 16,
                right: 8,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.titleM.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          if (username.isNotEmpty)
                            Text(
                              '@$username',
                              style: AppTypography.bodyS.copyWith(
                                color: Colors.white70,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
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

  @override
  Widget build(BuildContext context) {
    ForumController? forumCtrl;
    try {
      forumCtrl = context.watch<ForumController>();
    } on ProviderNotFoundException {
      forumCtrl = null;
    }
    final feed = forumCtrl?.allPublicPosts ?? const [];
    final userPosts = feed
        .where(
          (p) =>
              (username.isNotEmpty && p.authorUsername == username) ||
              (displayName.isNotEmpty && p.authorName == displayName),
        )
        .toList();
    final effectiveTotal =
        totalPublicReports > 0 ? totalPublicReports : userPosts.length;
    final effectiveVerified = verifiedPublicReports > 0
        ? verifiedPublicReports
        : userPosts
            .where(
              (p) => p.officialVerification == OfficialVerification.verified,
            )
            .length;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: username.isNotEmpty ? '@$username' : displayName,
      ),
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
                    GestureDetector(
                      onTap: (avatarUrl != null &&
                              avatarUrl!.startsWith('http'))
                          ? () => _openAvatarPreview(context)
                          : null,
                      child: CircleAvatar(
                        radius: 28,
                        backgroundColor: AppColors.primaryContainer,
                        backgroundImage: (avatarUrl != null &&
                                avatarUrl!.startsWith('http'))
                            ? CachedNetworkImageProvider(avatarUrl!)
                            : null,
                        child: (avatarUrl == null ||
                                !avatarUrl!.startsWith('http'))
                            ? Text(
                                displayName.isNotEmpty
                                    ? displayName[0].toUpperCase()
                                    : 'W',
                                style: AppTypography.headlineM.copyWith(
                                  color: AppColors.primary,
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: AppTypography.titleL.copyWith(
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                          if (username.isNotEmpty)
                            Text(
                              '@$username',
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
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
                            '$effectiveTotal',
                            style: AppTypography.titleL.copyWith(
                              color: AppColors.textPrimaryOf(context),
                            ),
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
                            '$effectiveVerified',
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
          if (userPosts.isEmpty)
            const BlastEmptyState(
              icon: Icons.article_outlined,
              title: 'Riwayat Laporan Publik',
              description:
                  'Hanya laporan berstatus publik milik pengguna ini yang ditampilkan di sini.',
            )
          else
            ...userPosts.map(
              (p) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: BlastCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyM.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        p.location,
                        style: AppTypography.bodyS.copyWith(
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
