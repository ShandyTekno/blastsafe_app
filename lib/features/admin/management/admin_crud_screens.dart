// lib/features/admin/management/admin_crud_screens.dart
// Layar CRUD Shelter, CCTV (+ tes koneksi aktual), dan Manajemen Pengguna (Blokir/Buka Blokir).

import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/models/blast_models.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/blast_design_widgets.dart';
import '../../../core/widgets/status_badges.dart';
import '../../../models/app_models.dart';
import '../../../services/reverse_geocoding_service.dart';
import '../../auth/auth_controller.dart';
import '../../public_data/public_data_controller.dart';
import '../moderation/admin_moderation_controller.dart';
import 'admin_management_controller.dart';
import 'admin_management_models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// 1. MANAJEMEN SHELTER
// ─────────────────────────────────────────────────────────────────────────────

class AdminShelterListScreen extends StatefulWidget {
  const AdminShelterListScreen({super.key});

  @override
  State<AdminShelterListScreen> createState() => _AdminShelterListScreenState();
}

class _AdminShelterListScreenState extends State<AdminShelterListScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final shelters = pub.shelters.where((s) {
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          s.address.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: AppBar(title: const Text('Kelola Shelter')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminShelterFormScreen(),
          ),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Shelter'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari nama atau alamat shelter...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => pub.refreshAll(),
              child: shelters.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 80),
                        Center(child: Text('Belum ada data shelter.')),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                      itemCount: shelters.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final s = shelters[idx];
                        return InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AdminShelterDetailScreen(shelter: s),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(
                            BlastSafeTheme.radiusMd,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSubtleOf(context),
                              borderRadius: BorderRadius.circular(
                                BlastSafeTheme.radiusMd,
                              ),
                              border: Border.all(
                                color: AppColors.hairlineOf(context),
                              ),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    width: 52,
                                    height: 52,
                                    child: (s.imageUrl != null &&
                                            s.imageUrl!.startsWith('http'))
                                        ? CachedNetworkImage(
                                            imageUrl: s.imageUrl!,
                                            fit: BoxFit.cover,
                                            placeholder: (_, __) => Container(
                                              color: AppColors.amanSoft,
                                              child: const Center(
                                                child: SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            errorWidget: (_, __, ___) =>
                                                Container(
                                              color: AppColors.amanSoft,
                                              child: const Icon(
                                                Icons.home_work_outlined,
                                                color: AppColors.statusAman,
                                              ),
                                            ),
                                          )
                                        : Container(
                                            color: AppColors.amanSoft,
                                            child: const Icon(
                                              Icons.home_work_outlined,
                                              color: AppColors.statusAman,
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.name,
                                        style: AppTypography.bodyL.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimaryOf(
                                            context,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${s.address} · ${s.type}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.bodyS.copyWith(
                                          color: AppColors.textSecondaryOf(
                                            context,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                BlastBadge(
                                  label: s.statusLabel,
                                  backgroundColor: s.isOperational
                                      ? AppColors.amanSoft
                                      : s.isUnconfirmed
                                          ? AppColors.waspadaSoft
                                          : AppColors.outdatedSoft,
                                  foregroundColor: s.isOperational
                                      ? AppColors.statusAman
                                      : s.isUnconfirmed
                                          ? AppColors.waspadaText
                                          : AppColors.outdatedText,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminShelterDetailScreen extends StatelessWidget {
  final Shelter shelter;
  const AdminShelterDetailScreen({super.key, required this.shelter});

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final current = pub.shelters.firstWhere(
      (s) => s.id == shelter.id,
      orElse: () => shelter,
    );

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text(current.name)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (current.imageUrl != null && current.imageUrl!.startsWith('http')) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              child: SizedBox(
                height: 200,
                width: double.infinity,
                child: CachedNetworkImage(
                  imageUrl: current.imageUrl!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(
                    color: AppColors.surfaceCard,
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    color: AppColors.amanSoft,
                    child: const Center(
                      child: Icon(
                        Icons.home_work_outlined,
                        size: 48,
                        color: AppColors.statusAman,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(current.name, style: AppTypography.headlineM),
                const SizedBox(height: 6),
                Text(current.address, style: AppTypography.bodyM),
                const SizedBox(height: 12),
                _DetailRow(label: 'Tipe Lokasi', value: current.type),
                _DetailRow(label: 'Status Operasional', value: current.statusLabel),
                if (current.facilities != null &&
                    current.facilities!.trim().isNotEmpty)
                  _DetailRow(label: 'Fasilitas', value: current.facilities!),
                if (current.sourceInfo != null &&
                    current.sourceInfo!.trim().isNotEmpty)
                  _DetailRow(label: 'Sumber', value: current.sourceInfo!),
                _DetailRow(
                  label: 'Kontak Pengelola',
                  value: current.phone.isEmpty ? '-' : current.phone,
                ),
                _DetailRow(
                  label: 'Koordinat',
                  value:
                      '${current.lat.toStringAsFixed(5)}, ${current.lng.toStringAsFixed(5)}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          BlastPrimaryButton(
            label: 'Edit Shelter',
            icon: Icons.edit_outlined,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AdminShelterFormScreen(initialShelter: current),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.statusBahaya,
              side: const BorderSide(color: AppColors.statusBahaya),
              minimumSize: const Size(double.infinity, 48),
            ),
            onPressed: () => _confirmDelete(context, current),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Hapus Shelter'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Shelter s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Shelter?'),
        content: Text(
          'Shelter "${s.name}" akan dihapus permanen. Penghapusan otomatis ditolak jika masih menampung pengungsi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.statusBahaya),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final admin = context.read<AuthController>().session;
    final mgmt = context.read<AdminManagementController>();
    final pub = context.read<PublicDataController>();
    final err = await mgmt.deleteShelter(shelter: s, admin: admin);
    if (!context.mounted) return;

    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    await pub.refreshAll();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Shelter berhasil dihapus.')),
    );
    Navigator.of(context).pop();
  }
}

class AdminShelterFormScreen extends StatefulWidget {
  final Shelter? initialShelter;
  const AdminShelterFormScreen({super.key, this.initialShelter});

  @override
  State<AdminShelterFormScreen> createState() => _AdminShelterFormScreenState();
}

class _AdminShelterFormScreenState extends State<AdminShelterFormScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _typeCtrl;
  late final TextEditingController _facilitiesCtrl;
  late final TextEditingController _sourceCtrl;
  late final TextEditingController _phoneCtrl;
  final ImagePicker _picker = ImagePicker();
  final ReverseGeocodingService _geocoding = const ReverseGeocodingService();
  File? _pickedImageFile;
  String? _existingImageUrl;
  late double _lat;
  late double _lng;
  bool _saving = false;
  bool _loadingAddress = false;
  String? _addressError;
  bool _userEditedAddress = false;
  late String _operationalStatus; // active | situational | inactive

  @override
  void initState() {
    super.initState();
    final s = widget.initialShelter;
    _nameCtrl = TextEditingController(text: s?.name ?? '');
    _addressCtrl = TextEditingController(text: s?.address ?? '');
    _typeCtrl = TextEditingController(text: s?.type ?? 'Gedung Serbaguna');
    _facilitiesCtrl = TextEditingController(text: s?.facilities ?? '');
    _sourceCtrl = TextEditingController(text: s?.sourceInfo ?? '');
    _operationalStatus = s != null
        ? (s.isOperational
            ? 'active'
            : (s.isUnconfirmed ? 'situational' : 'inactive'))
        : 'situational';
    _phoneCtrl = TextEditingController(text: s?.phone ?? '');
    _existingImageUrl = s?.imageUrl;
    _lat = s?.lat ?? -5.4294;
    _lng = s?.lng ?? 105.2619;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _typeCtrl.dispose();
    _facilitiesCtrl.dispose();
    _sourceCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 78,
        maxWidth: 1280,
        maxHeight: 1280,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _pickedImageFile = File(picked.path);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memilih gambar: $e')),
      );
    }
  }

  Future<void> _lookupAddress({bool force = false}) async {
    if (!force && _userEditedAddress) return;
    setState(() {
      _loadingAddress = true;
      _addressError = null;
    });
    final res = await _geocoding.lookup(lat: _lat, lng: _lng);
    if (!mounted) return;
    setState(() {
      _loadingAddress = false;
      if (res.success && res.formattedAddress.isNotEmpty) {
        if (force || !_userEditedAddress) {
          _addressCtrl.text = res.formattedAddress;
          _userEditedAddress = false;
        }
      } else {
        _addressError = res.errorMessage;
      }
    });
  }

  Future<void> _pickCoord() async {
    final picked = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(
        builder: (_) => _CoordinatePickerScreen(
          initial: LatLng(_lat, _lng),
          title: 'Pilih Titik Shelter',
        ),
      ),
    );
    if (picked != null) {
      setState(() {
        _lat = picked.latitude;
        _lng = picked.longitude;
      });
      await _lookupAddress(force: true);
    }
  }

  Future<void> _save() async {
    final mgmt = context.read<AdminManagementController>();
    final pub = context.read<PublicDataController>();
    final admin = context.read<AuthController>().session;

    final error = mgmt.validateShelterInput(
      name: _nameCtrl.text,
      address: _addressCtrl.text,
    );
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    final isVerifiedActive = _operationalStatus == 'active';

    setState(() => _saving = true);
    try {
      final shelter = Shelter(
        id: widget.initialShelter?.id ??
            'shl_${DateTime.now().millisecondsSinceEpoch}',
        name: _nameCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        capacity: widget.initialShelter?.capacity ?? 1,
        currentOccupancy: widget.initialShelter?.currentOccupancy ?? 0,
        type: _typeCtrl.text.trim().isEmpty ? 'Gedung' : _typeCtrl.text.trim(),
        lat: _lat,
        lng: _lng,
        phone: _phoneCtrl.text.trim(),
        facilities: _facilitiesCtrl.text.trim().isEmpty
            ? null
            : _facilitiesCtrl.text.trim(),
        sourceInfo:
            _sourceCtrl.text.trim().isEmpty ? null : _sourceCtrl.text.trim(),
        verifiedAt: isVerifiedActive
            ? DateTime.now()
            : widget.initialShelter?.verifiedAt,
        imageUrl: _existingImageUrl,
        operationalStatus: _operationalStatus,
        isVerifiedActive: isVerifiedActive,
      );

      final ok = await mgmt.saveShelter(
        shelter: shelter,
        admin: admin,
        imageFile: _pickedImageFile,
      );
      if (ok) await pub.refreshAll();
      if (!mounted) return;
      setState(() => _saving = false);

      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Data shelter berhasil disimpan.')),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan shelter.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan shelter: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initialShelter != null;
    final hasPreview =
        _pickedImageFile != null ||
        (_existingImageUrl != null && _existingImageUrl!.startsWith('http'));

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text(isEdit ? 'Edit Shelter' : 'Tambah Shelter')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Nama Shelter'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _pickCoord,
                  icon: const Icon(Icons.location_on_outlined),
                  label: Text(
                    'Pin: ${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)}',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Gunakan Lokasi Saya',
                onPressed: (_saving || _loadingAddress)
                    ? null
                    : () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final pub = context.read<PublicDataController>();
                        await pub.refreshGpsAndWeather();
                        if (!mounted) return;
                        final pos = pub.gpsPosition;
                        if (pos != null) {
                          setState(() {
                            _lat = pos.latitude;
                            _lng = pos.longitude;
                          });
                          await _lookupAddress(force: true);
                        } else {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'GPS tidak tersedia atau izin lokasi ditolak.',
                              ),
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.my_location_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addressCtrl,
            maxLines: 2,
            onChanged: (_) => _userEditedAddress = true,
            decoration: InputDecoration(
              labelText: 'Alamat Lengkap',
              suffixIcon: IconButton(
                tooltip: 'Cari alamat dari koordinat',
                onPressed: _loadingAddress ? null : () => _lookupAddress(force: true),
                icon: const Icon(Icons.my_location_rounded),
              ),
            ),
          ),
          if (_loadingAddress) ...[
            const SizedBox(height: 6),
            const Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text('Mencari alamat dari koordinat...', style: AppTypography.bodyS),
              ],
            ),
          ] else if (_addressError != null) ...[
            const SizedBox(height: 6),
            Text(
              _addressError!,
              style: AppTypography.bodyS.copyWith(color: AppColors.statusWaspada),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _typeCtrl,
            decoration: const InputDecoration(
              labelText: 'Tipe Lokasi (mis. GSG, Masjid, Kantor)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _facilitiesCtrl,
            decoration: const InputDecoration(
              labelText: 'Fasilitas (opsional, jika diketahui)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Kontak Pengelola (opsional)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _sourceCtrl,
            decoration: const InputDecoration(
              labelText: 'Sumber Informasi (BPBD / Pemkot / Pengelola)',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _operationalStatus,
            decoration: const InputDecoration(
              labelText: 'Status Operasional Lokasi Evakuasi',
            ),
            items: const [
              DropdownMenuItem(
                value: 'active',
                child: Text('Operasional (terkonfirmasi)'),
              ),
              DropdownMenuItem(
                value: 'situational',
                child: Text('Belum terkonfirmasi'),
              ),
              DropdownMenuItem(
                value: 'inactive',
                child: Text('Nonaktif'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _operationalStatus = v);
            },
          ),
          const SizedBox(height: 16),
          Text('Foto Bangunan Shelter', style: AppTypography.labelM),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
              border: Border.all(color: AppColors.outline),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasPreview)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 170,
                      child: _pickedImageFile != null
                          ? Image.file(_pickedImageFile!, fit: BoxFit.cover)
                          : CachedNetworkImage(
                              imageUrl: _existingImageUrl!,
                              fit: BoxFit.cover,
                              placeholder: (_, __) => const Center(
                                child: CircularProgressIndicator(),
                              ),
                              errorWidget: (_, __, ___) => const Center(
                                child: Icon(Icons.broken_image_outlined, size: 40),
                              ),
                            ),
                    ),
                  )
                else
                  Container(
                    height: 110,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined,
                            color: AppColors.onSurfaceSecondary, size: 30),
                        SizedBox(height: 6),
                        Text('Belum ada foto bangunan', style: AppTypography.bodyS),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () => _pickImage(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined, size: 18),
                        label: const Text('Kamera'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () => _pickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Galeri'),
                      ),
                    ),
                    if (hasPreview) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Hapus Foto',
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                  _pickedImageFile = null;
                                  _existingImageUrl = null;
                                }),
                        icon: const Icon(Icons.delete_outline,
                            color: AppColors.statusBahaya),
                      ),
                    ],
                  ],
                ),
                if (_saving && _pickedImageFile != null) ...[
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 4),
                  const Text(
                    'Mengunggah foto ke shelter_images...',
                    style: AppTypography.bodyS,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          BlastPrimaryButton(
            label: isEdit ? 'Simpan Perubahan' : 'Simpan Shelter Baru',
            isLoading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. MANAJEMEN CCTV (+ TES KONEKSI AKTUAL)
// ─────────────────────────────────────────────────────────────────────────────

class AdminCctvListScreen extends StatelessWidget {
  const AdminCctvListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final cameras = pub.cctvCameras;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Kelola CCTV Publik')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminCctvFormScreen(),
          ),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah CCTV'),
      ),
      body: RefreshIndicator(
        onRefresh: () => pub.refreshAll(),
        child: cameras.isEmpty
            ? ListView(
                children: const [
                  SizedBox(height: 80),
                  Center(child: Text('Belum ada kamera CCTV terdaftar.')),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                itemCount: cameras.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final c = cameras[idx];
                  return InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AdminCctvDetailScreen(camera: c),
                      ),
                    ),
                    borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceCard,
                        borderRadius: BorderRadius.circular(
                          BlastSafeTheme.radiusMd,
                        ),
                        border: Border.all(color: AppColors.outline),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.purpleSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.videocam_outlined,
                              color: AppColors.cctv,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.name,
                                  style: AppTypography.bodyL.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${c.providerName} · ${c.streamType.toUpperCase()} · ${c.isActive ? "Aktif" : "Nonaktif"}',
                                  style: AppTypography.bodyS.copyWith(
                                    color: AppColors.onSurfaceSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          CctvStatusBadge(status: c.healthStatus),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class AdminCctvDetailScreen extends StatefulWidget {
  final CctvCamera camera;
  const AdminCctvDetailScreen({super.key, required this.camera});

  @override
  State<AdminCctvDetailScreen> createState() => _AdminCctvDetailScreenState();
}

class _AdminCctvDetailScreenState extends State<AdminCctvDetailScreen> {
  CctvConnectionProbeResult? _probeResult;
  bool _probing = false;

  Future<void> _runProbe(CctvCamera camera) async {
    setState(() => _probing = true);
    final res = await context
        .read<AdminManagementController>()
        .probeCctvConnection(camera);
    if (!mounted) return;
    setState(() {
      _probing = false;
      _probeResult = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final current = pub.cctvCameras.firstWhere(
      (c) => c.id == widget.camera.id,
      orElse: () => widget.camera,
    );

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text(current.name)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(current.name, style: AppTypography.headlineM),
                    ),
                    CctvStatusBadge(
                      status: _probeResult?.status ?? current.healthStatus,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _DetailRow(label: 'Alamat', value: current.address),
                _DetailRow(label: 'Penyedia', value: current.providerName),
                _DetailRow(
                  label: 'Tipe Stream',
                  value: current.streamType.toUpperCase(),
                ),
                _DetailRow(
                  label: 'Status Kamera',
                  value: current.isActive ? 'Aktif' : 'Nonaktif',
                ),
                _DetailRow(
                  label: 'URL Stream',
                  value: current.streamUrl ?? '-',
                ),
                _DetailRow(
                  label: 'Portal Resmi',
                  value: current.officialPortalUrl ?? '-',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_probeResult != null)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: _probeResult!.status == CctvStreamStatus.live
                    ? AppColors.amanSoft
                    : AppColors.waspadaSoft,
                borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
              ),
              child: Text(
                'Hasil Tes Koneksi (${_probeResult!.status.label}): ${_probeResult!.message}',
                style: AppTypography.bodyS,
              ),
            ),
          BlastSecondaryButton(
            label: 'Tes Koneksi Aktual',
            icon: Icons.network_check_rounded,
            isLoading: _probing,
            onPressed: () => _runProbe(current),
          ),
          const SizedBox(height: 10),
          BlastPrimaryButton(
            label: 'Edit Kamera CCTV',
            icon: Icons.edit_outlined,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AdminCctvFormScreen(initialCamera: current),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.statusBahaya,
              side: const BorderSide(color: AppColors.statusBahaya),
              minimumSize: const Size(double.infinity, 48),
            ),
            onPressed: () => _confirmDelete(context, current),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Hapus CCTV'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, CctvCamera camera) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Kamera CCTV?'),
        content: Text('Kamera "${camera.name}" akan dihapus dari sistem.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.statusBahaya),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final admin = context.read<AuthController>().session;
    final mgmt = context.read<AdminManagementController>();
    final pub = context.read<PublicDataController>();
    final ok = await mgmt.deleteCctvCamera(camera: camera, admin: admin);
    if (ok) await pub.refreshAll();
    if (!context.mounted) return;
    Navigator.of(context).pop();
  }
}

class AdminCctvFormScreen extends StatefulWidget {
  final CctvCamera? initialCamera;
  const AdminCctvFormScreen({super.key, this.initialCamera});

  @override
  State<AdminCctvFormScreen> createState() => _AdminCctvFormScreenState();
}

class _AdminCctvFormScreenState extends State<AdminCctvFormScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _providerCtrl;
  late final TextEditingController _streamUrlCtrl;
  late final TextEditingController _portalUrlCtrl;
  late String _districtId;
  late String _streamType;
  late bool _isActive;
  late double _lat;
  late double _lng;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.initialCamera;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _addressCtrl = TextEditingController(text: c?.address ?? '');
    _providerCtrl = TextEditingController(
      text: c?.providerName ?? 'Diskominfo Bandar Lampung',
    );
    _streamUrlCtrl = TextEditingController(text: c?.streamUrl ?? '');
    _portalUrlCtrl = TextEditingController(text: c?.officialPortalUrl ?? '');
    _districtId = c?.districtId ?? '18.71.05';
    _streamType = c?.streamType ?? 'hls';
    _isActive = c?.isActive ?? true;
    _lat = c?.lat ?? -5.4294;
    _lng = c?.lng ?? 105.2619;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _providerCtrl.dispose();
    _streamUrlCtrl.dispose();
    _portalUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCoord() async {
    final picked = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(
        builder: (_) => _CoordinatePickerScreen(
          initial: LatLng(_lat, _lng),
          title: 'Pilih Titik Kamera CCTV',
        ),
      ),
    );
    if (picked != null) {
      setState(() {
        _lat = picked.latitude;
        _lng = picked.longitude;
      });
    }
  }

  Future<void> _save() async {
    final mgmt = context.read<AdminManagementController>();
    final pub = context.read<PublicDataController>();
    final admin = context.read<AuthController>().session;

    final err = mgmt.validateCctvInput(
      name: _nameCtrl.text,
      streamUrl: _streamUrlCtrl.text,
      officialPortalUrl: _portalUrlCtrl.text,
      streamType: _streamType,
    );
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }

    setState(() => _saving = true);
    try {
      final cam = CctvCamera(
        id: widget.initialCamera?.id ?? '',
        name: _nameCtrl.text.trim(),
        districtId: _districtId,
        address: _addressCtrl.text.trim(),
        lat: _lat,
        lng: _lng,
        streamUrl: _streamUrlCtrl.text.trim().isEmpty
            ? null
            : _streamUrlCtrl.text.trim(),
        officialPortalUrl: _portalUrlCtrl.text.trim().isEmpty
            ? null
            : _portalUrlCtrl.text.trim(),
        providerName: _providerCtrl.text.trim().isEmpty
            ? 'Diskominfo'
            : _providerCtrl.text.trim(),
        streamType: _streamType,
        isActive: _isActive,
        healthStatus: _isActive
            ? (widget.initialCamera?.healthStatus ?? CctvStreamStatus.offline)
            : CctvStreamStatus.inactive,
      );

      final ok = await mgmt
          .saveCctvCamera(camera: cam, admin: admin)
          .timeout(const Duration(seconds: 25));
      if (ok) {
        await pub.refreshAll().timeout(const Duration(seconds: 15));
      }
      if (!mounted) return;

      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kamera CCTV berhasil disimpan.')),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Hanya administrator aktif yang dapat menyimpan CCTV.'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan data CCTV: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initialCamera != null;
    final districts = context.watch<PublicDataController>().districts;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text(isEdit ? 'Edit CCTV' : 'Tambah CCTV')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Nama Kamera CCTV'),
          ),
          const SizedBox(height: 12),
          if (districts.isNotEmpty)
            DropdownButtonFormField<String>(
              value: districts.any((d) => d.id == _districtId)
                  ? _districtId
                  : districts.first.id,
              decoration: const InputDecoration(labelText: 'Kecamatan'),
              items: districts
                  .map(
                    (d) => DropdownMenuItem<String>(
                      value: d.id,
                      child: Text(d.name),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _districtId = v);
              },
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _addressCtrl,
            decoration: const InputDecoration(labelText: 'Alamat / Lokasi'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _providerCtrl,
            decoration: const InputDecoration(labelText: 'Penyedia CCTV'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _streamType,
            decoration: const InputDecoration(labelText: 'Jenis Stream'),
            items: const [
              DropdownMenuItem(value: 'hls', child: Text('HLS (.m3u8)')),
              DropdownMenuItem(value: 'mjpeg', child: Text('MJPEG')),
              DropdownMenuItem(
                value: 'external',
                child: Text('Portal Browser Resmi'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _streamType = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _streamUrlCtrl,
            decoration: const InputDecoration(labelText: 'URL Stream Publik'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _portalUrlCtrl,
            decoration: const InputDecoration(
              labelText: 'URL Sumber Resmi (Fallback Browser)',
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _isActive,
            onChanged: (v) => setState(() => _isActive = v),
            title: const Text('Kamera Aktif'),
            contentPadding: EdgeInsets.zero,
          ),
          OutlinedButton.icon(
            onPressed: _pickCoord,
            icon: const Icon(Icons.location_on_outlined),
            label: Text(
              'Koordinat Peta: ${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)}',
            ),
          ),
          const SizedBox(height: 20),
          BlastPrimaryButton(
            label: isEdit ? 'Simpan Perubahan CCTV' : 'Simpan CCTV Baru',
            isLoading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. MANAJEMEN PENGGUNA
// ─────────────────────────────────────────────────────────────────────────────

class AdminUserListScreen extends StatefulWidget {
  const AdminUserListScreen({super.key});

  @override
  State<AdminUserListScreen> createState() => _AdminUserListScreenState();
}

class _AdminUserListScreenState extends State<AdminUserListScreen> {
  String _query = '';
  AccountStatus? _statusFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final mgmt = context.read<AdminManagementController>();
      if (mgmt.users.isEmpty && !mgmt.isLoading) mgmt.loadAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final mgmt = context.watch<AdminManagementController>();
    final filtered = mgmt.users.where((u) {
      final matchesQ = _query.trim().isEmpty ||
          u.displayName.toLowerCase().contains(_query.trim().toLowerCase()) ||
          u.username.toLowerCase().contains(_query.trim().toLowerCase());
      final matchesStatus =
          _statusFilter == null || u.accountStatus == _statusFilter;
      return matchesQ && matchesStatus;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Kelola Pengguna')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari nama atau @username...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Semua'),
                  selected: _statusFilter == null,
                  onSelected: (_) => setState(() => _statusFilter = null),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Aktif'),
                  selected: _statusFilter == AccountStatus.active,
                  onSelected: (_) =>
                      setState(() => _statusFilter = AccountStatus.active),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Diblokir'),
                  selected: _statusFilter == AccountStatus.blocked,
                  onSelected: (_) =>
                      setState(() => _statusFilter = AccountStatus.blocked),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => mgmt.loadAll(),
              child: filtered.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 80),
                        Center(child: Text('Tidak ada pengguna sesuai filter.')),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final user = filtered[idx];
                        final blocked =
                            user.accountStatus == AccountStatus.blocked;
                        return InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AdminUserDetailScreen(user: user),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(
                            BlastSafeTheme.radiusMd,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSubtleOf(context),
                              borderRadius: BorderRadius.circular(
                                BlastSafeTheme.radiusMd,
                              ),
                              border: Border.all(
                                color: AppColors.hairlineOf(context),
                              ),
                            ),
                            child: Row(
                              children: [
                                BlastAvatar(
                                  name: user.displayName,
                                  imageUrl: user.avatarUrl,
                                  radius: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        user.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.titleS.copyWith(
                                          color: AppColors.textPrimaryOf(
                                            context,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '@${user.username} · ${user.emailVerified ? "Terverifikasi" : "Belum Verifikasi"}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.bodyS.copyWith(
                                          color: AppColors.textSecondaryOf(
                                            context,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                BlastBadge(
                                  label: blocked ? 'Diblokir' : 'Aktif',
                                  backgroundColor: blocked
                                      ? AppColors.bahayaSoft
                                      : AppColors.amanSoft,
                                  foregroundColor: blocked
                                      ? AppColors.statusBahaya
                                      : AppColors.statusAman,
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textMutedOf(context),
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminUserDetailScreen extends StatelessWidget {
  final ManagedUserItem user;
  const AdminUserDetailScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final mgmt = context.watch<AdminManagementController>();
    final mod = context.watch<AdminModerationController>();
    final current = mgmt.users.firstWhere(
      (u) => u.userId == user.userId,
      orElse: () => user,
    );
    final blocked = current.accountStatus == AccountStatus.blocked;
    final userReports = mod.allItems
        .where((i) => i.post.authorId == current.userId)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text('@${current.username}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    BlastAvatar(
                      name: current.displayName,
                      imageUrl: current.avatarUrl,
                      radius: 26,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(current.displayName,
                              style: AppTypography.headlineM),
                          Text(
                            '@${current.username}',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.onSurfaceSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _DetailRow(
                  label: 'Verifikasi Email',
                  value: current.emailVerified
                      ? 'Terverifikasi'
                      : 'Belum Terverifikasi',
                ),
                _DetailRow(
                  label: 'Status Akun',
                  value: blocked ? 'Diblokir' : 'Aktif',
                ),
                _DetailRow(
                  label: 'Role',
                  value: current.role == AccessRole.admin
                      ? 'Administrator'
                      : 'Warga',
                ),
                _DetailRow(
                  label: 'Bergabung',
                  value: DateFormat('dd MMM yyyy', 'id_ID')
                      .format(current.createdAt),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (current.role != AccessRole.admin)
            BlastPrimaryButton(
              label: blocked ? 'Buka Blokir Akun' : 'Blokir Akun',
              icon: blocked ? Icons.lock_open_rounded : Icons.block_rounded,
              onPressed: () => _confirmStatusChange(context, current, blocked),
            ),
          const SizedBox(height: 20),
          Text(
            'Riwayat Laporan Pengguna (${userReports.length})',
            style: AppTypography.titleL,
          ),
          const SizedBox(height: 10),
          if (userReports.isEmpty)
            Text(
              'Pengguna ini belum memiliki laporan.',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.onSurfaceSecondary,
              ),
            )
          else
            ...userReports.map(
              (item) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.post.category.label,
                      style: AppTypography.labelM.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(item.post.description, style: AppTypography.bodyS),
                    const SizedBox(height: 6),
                    Text(
                      '${item.post.location} · ${item.post.publicationState.name}',
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.onSurfaceSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmStatusChange(
    BuildContext context,
    ManagedUserItem user,
    bool currentlyBlocked,
  ) async {
    final reasonCtrl = TextEditingController();
    final targetStatus =
        currentlyBlocked ? AccountStatus.active : AccountStatus.blocked;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          currentlyBlocked ? 'Buka Blokir Akun?' : 'Blokir Akun Warga?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              currentlyBlocked
                  ? 'Akun @${user.username} akan diaktifkan kembali.'
                  : 'Akun yang diblokir tidak dapat melakukan interaksi forum, namun tetap dapat mengakses info darurat & peta publik.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Alasan Tindakan (Wajib)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(currentlyBlocked ? 'Buka Blokir' : 'Blokir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    if (reasonCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alasan tindakan wajib diisi.')),
      );
      return;
    }

    final admin = context.read<AuthController>().session;
    final ok = await context.read<AdminManagementController>().setUserAccountStatus(
          user: user,
          newStatus: targetStatus,
          reason: reasonCtrl.text.trim(),
          admin: admin,
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Status akun @${user.username} diperbarui.'
              : 'Gagal memperbarui status akun.',
        ),
      ),
    );
  }
}

class _CoordinatePickerScreen extends StatefulWidget {
  final LatLng initial;
  final String title;

  const _CoordinatePickerScreen({
    required this.initial,
    required this.title,
  });

  @override
  State<_CoordinatePickerScreen> createState() =>
      _CoordinatePickerScreenState();
}

class _CoordinatePickerScreenState extends State<_CoordinatePickerScreen> {
  final MapController _mapController = MapController();
  late LatLng _selected;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final pub = context.read<PublicDataController>();
      await pub.refreshGpsAndWeather();
      if (!mounted) return;
      final pos = pub.gpsPosition;
      if (pos != null) {
        final next = LatLng(pos.latitude, pos.longitude);
        setState(() => _selected = next);
        _mapController.move(next, 16);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('GPS tidak tersedia atau izin lokasi ditolak.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _selected,
              initialZoom: 14,
              onTap: (_, point) => setState(() => _selected = point),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.blastsafe.app',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _selected,
                    width: 40,
                    height: 40,
                    child: const Icon(
                      Icons.location_pin,
                      color: AppColors.statusBahaya,
                      size: 38,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: 84,
            child: FloatingActionButton.small(
              heroTag: 'coord_picker_my_location',
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              tooltip: 'Gunakan Lokasi Saya',
              onPressed: _locating ? null : _useCurrentLocation,
              child: _locating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.my_location_rounded),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: BlastPrimaryButton(
              label:
                  'Gunakan Titik (${_selected.latitude.toStringAsFixed(4)}, ${_selected.longitude.toStringAsFixed(4)})',
              onPressed: () => Navigator.of(context).pop(_selected),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: AppTypography.bodyS.copyWith(
                color: AppColors.onSurfaceSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.bodyS.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminFloodProneListScreen extends StatelessWidget {
  const AdminFloodProneListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final zones = pub.floodProneZones;

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: AppBar(title: const Text('Wilayah Rawan Banjir')),
      body: ListView.separated(
        padding: const EdgeInsets.only(bottom: 28),
        itemCount: zones.length,
        separatorBuilder: (_, __) => const BlastHairlineDivider(indent: 16),
        itemBuilder: (ctx, i) {
          final z = zones[i];
          final isActive =
              z.status == FloodProneZoneStatus.banjirAktifTerkonfirmasi;
          final badgeColor = isActive
              ? AppColors.statusBahaya
              : z.status == FloodProneZoneStatus.surutTerkendali
                  ? AppColors.statusAman
                  : AppColors.statusSiaga;
          final softColor = isActive
              ? AppColors.bahayaSoft
              : z.status == FloodProneZoneStatus.surutTerkendali
                  ? AppColors.amanSoft
                  : AppColors.siagaSoft;

          return ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            title: Text(
              z.name,
              style: AppTypography.titleS.copyWith(
                color: AppColors.textPrimaryOf(ctx),
              ),
            ),
            subtitle: Text(
              'Kec. ${z.districtName} · 24 Des 2026 · ${z.sourceName}\n${z.historySummary}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyS.copyWith(
                color: AppColors.textSecondaryOf(ctx),
              ),
            ),
            trailing: PopupMenuButton<FloodProneZoneStatus>(
              onSelected: (next) {
                pub.updateFloodProneZoneStatus(z.id, next);
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text('${z.name} diperbarui ke ${next.label}.'),
                  ),
                );
              },
              itemBuilder: (_) => FloodProneZoneStatus.values
                  .map(
                    (st) => PopupMenuItem<FloodProneZoneStatus>(
                      value: st,
                      child: Text(st.label),
                    ),
                  )
                  .toList(),
              child: BlastBadge(
                label: z.status.label,
                backgroundColor: softColor,
                foregroundColor: badgeColor,
              ),
            ),
          );
        },
      ),
    );
  }
}
