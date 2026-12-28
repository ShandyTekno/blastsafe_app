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
import '../../cctv/cctv_screens.dart';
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
  String _statusFilter = 'all'; // all | active | situational | inactive

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final shelters = pub.shelters.where((s) {
      if (_statusFilter == 'active' && !s.isOperational) return false;
      if (_statusFilter == 'situational' && !s.isUnconfirmed) return false;
      if (_statusFilter == 'inactive' &&
          (s.isOperational || s.isUnconfirmed)) {
        return false;
      }

      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          s.address.toLowerCase().contains(q) ||
          (s.districtName?.toLowerCase().contains(q) ?? false);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: AppBar(title: const Text('Lokasi Evakuasi')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdminShelterFormScreen(),
          ),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Lokasi'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari nama, kecamatan, atau alamat...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                _buildFilterChip('all', 'Semua'),
                const SizedBox(width: 8),
                _buildFilterChip('active', 'Operasional'),
                const SizedBox(width: 8),
                _buildFilterChip('situational', 'Belum terkonfirmasi'),
                const SizedBox(width: 8),
                _buildFilterChip('inactive', 'Nonaktif'),
              ],
            ),
          ),
          const BlastHairlineDivider(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => pub.refreshAll(),
              child: shelters.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 80),
                        Center(
                          child: Text('Belum ada lokasi evakuasi yang sesuai.'),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: shelters.length,
                      separatorBuilder: (_, __) =>
                          const BlastHairlineDivider(indent: 80),
                      itemBuilder: (_, idx) {
                        final s = shelters[idx];
                        final hasDistrict =
                            (s.districtName?.trim().isNotEmpty ?? false);
                        final subtitleParts = <String>[
                          if (hasDistrict) 'Kec. ${s.districtName!.trim()}',
                          s.address,
                        ];
                        final verifiedText = s.verifiedAt != null
                            ? 'Terverifikasi ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(s.verifiedAt!.toLocal())} WIB'
                            : null;

                        return InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  AdminShelterDetailScreen(shelter: s),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    width: 52,
                                    height: 52,
                                    child: (s.imageUrl != null &&
                                            s.imageUrl!.startsWith('http'))
                                        ? CachedNetworkImage(
                                            imageUrl: s.imageUrl!,
                                            fit: BoxFit.cover,
                                            placeholder: (_, __) => Container(
                                              color: AppColors.surfaceSubtleOf(
                                                context,
                                              ),
                                              child: const Center(
                                                child: SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            errorWidget: (_, __, ___) =>
                                                const _ShelterThumbPlaceholder(),
                                          )
                                        : const _ShelterThumbPlaceholder(),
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
                                        style: AppTypography.titleS.copyWith(
                                          color: AppColors.textPrimaryOf(
                                            context,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        subtitleParts.join(' · '),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.bodyS.copyWith(
                                          color: AppColors.textSecondaryOf(
                                            context,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          _ShelterStatusBadge(shelter: s),
                                          if (verifiedText != null)
                                            Text(
                                              verifiedText,
                                              style:
                                                  AppTypography.bodyS.copyWith(
                                                color: AppColors.textMutedOf(
                                                  context,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'Tindakan',
                                  onSelected: (action) =>
                                      _handleAction(context, s, action),
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'detail',
                                      child: Text('Lihat Detail'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: Text('Edit Lokasi'),
                                    ),
                                    if (s.isOperational || s.isUnconfirmed)
                                      const PopupMenuItem(
                                        value: 'archive',
                                        child: Text('Arsipkan (Nonaktifkan)'),
                                      ),
                                  ],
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

  Widget _buildFilterChip(String value, String label) {
    final selected = _statusFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _statusFilter = value),
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    Shelter shelter,
    String action,
  ) async {
    if (action == 'detail') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AdminShelterDetailScreen(shelter: shelter),
        ),
      );
      return;
    }
    if (action == 'edit') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AdminShelterFormScreen(initialShelter: shelter),
        ),
      );
      return;
    }
    if (action == 'archive') {
      final admin = context.read<AuthController>().session;
      final mgmt = context.read<AdminManagementController>();
      final pub = context.read<PublicDataController>();
      final messenger = ScaffoldMessenger.of(context);
      final ok = await mgmt.saveShelter(
        shelter: shelter.copyWith(
          operationalStatus: 'inactive',
          isVerifiedActive: false,
        ),
        admin: admin,
      );
      if (ok) await pub.refreshAll();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? '${shelter.name} dinonaktifkan.'
                : 'Gagal menonaktifkan lokasi.',
          ),
        ),
      );
    }
  }
}

class _ShelterThumbPlaceholder extends StatelessWidget {
  const _ShelterThumbPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceSubtleOf(context),
      child: Icon(
        Icons.location_on_outlined,
        color: AppColors.textSecondaryOf(context),
      ),
    );
  }
}

class _ShelterStatusBadge extends StatelessWidget {
  final Shelter shelter;
  const _ShelterStatusBadge({required this.shelter});

  @override
  Widget build(BuildContext context) {
    return BlastBadge(
      label: shelter.statusLabel,
      backgroundColor: shelter.isOperational
          ? AppColors.amanSoft
          : shelter.isUnconfirmed
              ? AppColors.siagaSoft
              : AppColors.outdatedSoft,
      foregroundColor: shelter.isOperational
          ? AppColors.statusAman
          : shelter.isUnconfirmed
              ? AppColors.statusSiaga
              : AppColors.outdatedText,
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
      backgroundColor: AppColors.canvasOf(context),
      appBar: AppBar(title: const Text('Detail Lokasi Evakuasi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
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
                    color: AppColors.surfaceSubtleOf(context),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    color: AppColors.surfaceSubtleOf(context),
                    child: Icon(
                      Icons.location_on_outlined,
                      size: 48,
                      color: AppColors.textSecondaryOf(context),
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
              color: AppColors.surfaceElevatedOf(context),
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
              border: Border.all(color: AppColors.hairlineOf(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        current.name,
                        style: AppTypography.headlineM.copyWith(
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ShelterStatusBadge(shelter: current),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  current.address,
                  style: AppTypography.bodyM.copyWith(
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 12),
                if (current.districtName != null &&
                    current.districtName!.trim().isNotEmpty)
                  _DetailRow(
                    label: 'Kecamatan',
                    value: current.districtName!.trim(),
                  ),
                _DetailRow(label: 'Tipe Lokasi', value: current.type),
                _DetailRow(
                  label: 'Status Operasional',
                  value: current.statusLabel,
                ),
                if (current.verifiedAt != null)
                  _DetailRow(
                    label: 'Terverifikasi',
                    value:
                        '${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(current.verifiedAt!.toLocal())} WIB',
                  ),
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
            label: 'Edit Lokasi',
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
            label: const Text('Hapus Lokasi'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Shelter s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Lokasi Evakuasi?'),
        content: Text(
          'Lokasi "${s.name}" akan dihapus permanen dari daftar evakuasi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.statusBahaya,
            ),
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
      const SnackBar(content: Text('Lokasi evakuasi berhasil dihapus.')),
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
  static const List<String> _standardFacilities = [
    'Mushola',
    'Toilet / MCK',
    'Dapur Umum',
    'Listrik',
    'Air Bersih',
    'Posko Medis',
    'Ruang Laktasi',
    'Parkir',
  ];

  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _typeCtrl;
  late final TextEditingController _otherFacilitiesCtrl;
  late final TextEditingController _sourceCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;
  final MapController _miniMapController = MapController();
  final ImagePicker _picker = ImagePicker();
  final ReverseGeocodingService _geocoding = const ReverseGeocodingService();

  File? _pickedImageFile;
  String? _existingImageUrl;
  String? _selectedDistrict;
  final Set<String> _selectedFacilities = {};
  late double _lat;
  late double _lng;
  bool _saving = false;
  bool _loadingAddress = false;
  String? _addressError;
  String? _coordError;
  bool _userEditedAddress = false;
  late String _operationalStatus; // active | situational | inactive
  bool _isDirty = false;

  @override
  void initState() {
    super.initState();
    final s = widget.initialShelter;
    _nameCtrl = TextEditingController(text: s?.name ?? '');
    _addressCtrl = TextEditingController(text: s?.address ?? '');
    _typeCtrl = TextEditingController(text: s?.type ?? 'Gedung Serbaguna');
    _sourceCtrl = TextEditingController(text: s?.sourceInfo ?? '');
    _phoneCtrl = TextEditingController(text: s?.phone ?? '');
    _selectedDistrict = s?.districtName?.trim().isNotEmpty == true
        ? s!.districtName!.trim()
        : null;

    // Parse fasilitas eksisting tanpa memilih opsi yang tidak diketahui.
    final extras = <String>[];
    if (s?.facilities != null && s!.facilities!.trim().isNotEmpty) {
      for (final item in s.facilities!.split(',')) {
        final trimmed = item.trim();
        if (trimmed.isEmpty) continue;
        final matched = _standardFacilities.firstWhere(
          (f) => f.toLowerCase() == trimmed.toLowerCase(),
          orElse: () => '',
        );
        if (matched.isNotEmpty) {
          _selectedFacilities.add(matched);
        } else {
          extras.add(trimmed);
        }
      }
    }
    _otherFacilitiesCtrl = TextEditingController(text: extras.join(', '));

    _operationalStatus = s != null
        ? (s.isOperational
            ? 'active'
            : (s.isUnconfirmed ? 'situational' : 'inactive'))
        : 'situational';
    _existingImageUrl = s?.imageUrl;
    _lat = s?.lat ?? -5.4294;
    _lng = s?.lng ?? 105.2619;
    _latCtrl = TextEditingController(text: _lat.toStringAsFixed(5));
    _lngCtrl = TextEditingController(text: _lng.toStringAsFixed(5));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _typeCtrl.dispose();
    _otherFacilitiesCtrl.dispose();
    _sourceCtrl.dispose();
    _phoneCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _miniMapController.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
  }

  void _updateCoordinates(double lat, double lng, {bool moveMap = true}) {
    setState(() {
      _lat = lat;
      _lng = lng;
      _coordError = null;
      _isDirty = true;
      _latCtrl.text = lat.toStringAsFixed(5);
      _lngCtrl.text = lng.toStringAsFixed(5);
    });
    if (moveMap) {
      try {
        _miniMapController.move(LatLng(lat, lng), 15);
      } catch (_) {}
    }
  }

  void _onManualCoordChanged() {
    _markDirty();
    final parsedLat = double.tryParse(_latCtrl.text.trim().replaceAll(',', '.'));
    final parsedLng = double.tryParse(_lngCtrl.text.trim().replaceAll(',', '.'));
    if (parsedLat == null ||
        parsedLng == null ||
        parsedLat < -90 ||
        parsedLat > 90 ||
        parsedLng < -180 ||
        parsedLng > 180) {
      setState(() {
        _coordError =
            'Koordinat tidak valid (Latitude -90..90, Longitude -180..180).';
      });
      return;
    }
    setState(() {
      _lat = parsedLat;
      _lng = parsedLng;
      _coordError = null;
    });
    try {
      _miniMapController.move(LatLng(parsedLat, parsedLng), 15);
    } catch (_) {}
  }

  String? _buildFacilitiesString() {
    final all = <String>[
      ..._standardFacilities.where(_selectedFacilities.contains),
      ..._otherFacilitiesCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty),
    ];
    if (all.isEmpty) return null;
    return all.join(', ');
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
        _isDirty = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memilih gambar: $e')),
      );
    }
  }

  Future<void> _showPhotoSourceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Ambil Foto dari Kamera'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih Foto dari Galeri'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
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
          _isDirty = true;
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
          title: 'Pilih Titik Lokasi Evakuasi',
        ),
      ),
    );
    if (picked != null) {
      _updateCoordinates(picked.latitude, picked.longitude);
      await _lookupAddress(force: true);
    }
  }

  Future<void> _save({String? overrideStatus}) async {
    if (_saving) return;
    final mgmt = context.read<AdminManagementController>();
    final pub = context.read<PublicDataController>();
    final admin = context.read<AuthController>().session;

    final parsedLat = double.tryParse(_latCtrl.text.trim().replaceAll(',', '.'));
    final parsedLng = double.tryParse(_lngCtrl.text.trim().replaceAll(',', '.'));
    if (parsedLat == null || parsedLng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Latitude dan Longitude wajib berupa angka valid.'),
        ),
      );
      return;
    }

    final error = mgmt.validateShelterInput(
      name: _nameCtrl.text,
      address: _addressCtrl.text,
      lat: parsedLat,
      lng: parsedLng,
    );
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    final effectiveStatus = overrideStatus ?? _operationalStatus;
    final isVerifiedActive = effectiveStatus == 'active';

    setState(() => _saving = true);
    try {
      final shelter = Shelter(
        id: widget.initialShelter?.id ??
            'shl_${DateTime.now().millisecondsSinceEpoch}',
        name: _nameCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        districtName: _selectedDistrict,
        capacity: widget.initialShelter?.capacity ?? 1,
        currentOccupancy: widget.initialShelter?.currentOccupancy ?? 0,
        type: _typeCtrl.text.trim().isEmpty
            ? 'Gedung Serbaguna'
            : _typeCtrl.text.trim(),
        lat: parsedLat,
        lng: parsedLng,
        phone: _phoneCtrl.text.trim(),
        facilities: _buildFacilitiesString(),
        sourceInfo:
            _sourceCtrl.text.trim().isEmpty ? null : _sourceCtrl.text.trim(),
        verifiedAt: isVerifiedActive
            ? DateTime.now()
            : widget.initialShelter?.verifiedAt,
        imageUrl: _existingImageUrl,
        operationalStatus: effectiveStatus,
        isVerifiedActive: isVerifiedActive,
      );

      final ok = await mgmt.saveShelter(
        shelter: shelter,
        admin: admin,
        imageFile: _pickedImageFile,
      );
      if (ok) await pub.refreshAll();
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (ok) _isDirty = false;
      });

      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              overrideStatus == 'inactive'
                  ? 'Lokasi evakuasi diarsipkan.'
                  : 'Data lokasi evakuasi berhasil disimpan.',
            ),
          ),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan lokasi evakuasi.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan lokasi evakuasi: $e')),
      );
    }
  }

  Future<void> _confirmArchive() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arsipkan Lokasi Evakuasi?'),
        content: const Text(
          'Lokasi akan diubah menjadi Nonaktif dan tidak ditampilkan sebagai tujuan evakuasi aktif.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Arsipkan'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      setState(() => _operationalStatus = 'inactive');
      await _save(overrideStatus: 'inactive');
    }
  }

  Future<void> _confirmDelete() async {
    final s = widget.initialShelter;
    if (s == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Lokasi Evakuasi?'),
        content: Text(
          'Lokasi "${s.name}" akan dihapus permanen. Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.statusBahaya,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    final admin = context.read<AuthController>().session;
    final mgmt = context.read<AdminManagementController>();
    final pub = context.read<PublicDataController>();
    final err = await mgmt.deleteShelter(shelter: s, admin: admin);
    if (!mounted) return;
    setState(() => _saving = false);

    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    await pub.refreshAll();
    if (!mounted) return;
    setState(() => _isDirty = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Lokasi evakuasi berhasil dihapus.')),
    );
    Navigator.of(context).pop();
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buang Perubahan?'),
        content: const Text(
          'Perubahan yang belum disimpan akan hilang jika Anda keluar sekarang.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Lanjutkan Mengedit'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.statusBahaya,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Buang'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _isDirty = false);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initialShelter != null;
    final pub = context.watch<PublicDataController>();
    final districtNames = pub.districts.map((d) => d.name).toSet().toList()
      ..sort();
    if (_selectedDistrict != null &&
        !districtNames.contains(_selectedDistrict)) {
      districtNames.insert(0, _selectedDistrict!);
    }

    final hasPreview =
        _pickedImageFile != null ||
        (_existingImageUrl != null && _existingImageUrl!.startsWith('http'));

    return PopScope(
      canPop: !_isDirty || _saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isDirty && !_saving) {
          _confirmDiscard();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.canvasOf(context),
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: Text(
            isEdit ? 'Edit Lokasi Evakuasi' : 'Tambah Lokasi Evakuasi',
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          children: [
            // ── 1. Foto Lokasi ────────────────────────────────────────────
            const _FormSectionHeader(
              title: 'Foto Lokasi',
              subtitle: 'Opsional · Dokumentasi tampak depan lokasi evakuasi',
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceElevatedOf(context),
                borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasPreview)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        height: 176,
                        child: _pickedImageFile != null
                            ? Image.file(_pickedImageFile!, fit: BoxFit.cover)
                            : CachedNetworkImage(
                                imageUrl: _existingImageUrl!,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => const Center(
                                  child: CircularProgressIndicator(),
                                ),
                                errorWidget: (_, __, ___) => const Center(
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    size: 40,
                                  ),
                                ),
                              ),
                      ),
                    )
                  else
                    Container(
                      height: 112,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtleOf(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.hairlineOf(context),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            color: AppColors.textSecondaryOf(context),
                            size: 28,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Belum ada foto lokasi (opsional)',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  if (hasPreview)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _saving ? null : _showPhotoSourceSheet,
                            icon: const Icon(Icons.photo_camera_outlined, size: 18),
                            label: const Text('Ganti Foto'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.statusBahaya,
                            side: const BorderSide(
                              color: AppColors.statusBahaya,
                            ),
                          ),
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                    _pickedImageFile = null;
                                    _existingImageUrl = null;
                                    _isDirty = true;
                                  }),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Hapus'),
                        ),
                      ],
                    )
                  else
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
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 18,
                            ),
                            label: const Text('Galeri'),
                          ),
                        ),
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

            // ── 2. Informasi Lokasi ───────────────────────────────────────
            const _FormSectionHeader(
              title: 'Informasi Lokasi',
              subtitle: 'Nama resmi, kecamatan, dan alamat lengkap',
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _nameCtrl,
              onChanged: (_) => _markDirty(),
              decoration: const InputDecoration(
                labelText: 'Nama Lokasi Evakuasi',
                hintText: 'Contoh: GSG Karya Bhakti',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _selectedDistrict,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Kecamatan (Bandar Lampung)',
              ),
              hint: const Text('Pilih kecamatan'),
              items: districtNames
                  .map(
                    (name) => DropdownMenuItem<String>(
                      value: name,
                      child: Text(name, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                setState(() {
                  _selectedDistrict = v;
                  _isDirty = true;
                });
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _addressCtrl,
              maxLines: 2,
              onChanged: (_) {
                _userEditedAddress = true;
                _markDirty();
              },
              decoration: InputDecoration(
                labelText: 'Alamat Lengkap',
                suffixIcon: IconButton(
                  tooltip: 'Isi alamat dari koordinat',
                  onPressed:
                      _loadingAddress ? null : () => _lookupAddress(force: true),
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
                  Text(
                    'Mencari alamat dari koordinat...',
                    style: AppTypography.bodyS,
                  ),
                ],
              ),
            ] else if (_addressError != null) ...[
              const SizedBox(height: 6),
              Text(
                _addressError!,
                style: AppTypography.bodyS.copyWith(
                  color: AppColors.statusWaspada,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _typeCtrl,
              onChanged: (_) => _markDirty(),
              decoration: const InputDecoration(
                labelText: 'Tipe Lokasi (mis. GSG, Masjid, Sekolah)',
              ),
            ),

            const SizedBox(height: 20),

            // ── 3. Titik Lokasi ───────────────────────────────────────────
            const _FormSectionHeader(
              title: 'Titik Lokasi',
              subtitle: 'Pilih titik pada peta atau isi koordinat manual',
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceElevatedOf(context),
                borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GestureDetector(
                    onTap: _saving ? null : _pickCoord,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        height: 148,
                        child: RepaintBoundary(
                          child: AbsorbPointer(
                            child: FlutterMap(
                              mapController: _miniMapController,
                              options: MapOptions(
                                initialCenter: LatLng(_lat, _lng),
                                initialZoom: 15,
                                interactionOptions: const InteractionOptions(
                                  flags: InteractiveFlag.none,
                                ),
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.blastsafe.app',
                                ),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: LatLng(_lat, _lng),
                                      width: 36,
                                      height: 36,
                                      child: const Icon(
                                        Icons.location_pin,
                                        color: AppColors.statusBahaya,
                                        size: 36,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _saving ? null : _pickCoord,
                          icon: const Icon(Icons.map_outlined, size: 18),
                          label: const Text('Pilih Titik pada Peta'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Gunakan GPS Saat Ini',
                        onPressed: _saving
                            ? null
                            : () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final pubCtrl =
                                    context.read<PublicDataController>();
                                await pubCtrl.refreshGpsAndWeather();
                                if (!mounted) return;
                                final pos = pubCtrl.gpsPosition;
                                if (pos != null) {
                                  _updateCoordinates(
                                    pos.latitude,
                                    pos.longitude,
                                  );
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
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _latCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          onChanged: (_) => _onManualCoordChanged(),
                          decoration: const InputDecoration(
                            labelText: 'Latitude',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _lngCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          onChanged: (_) => _onManualCoordChanged(),
                          decoration: const InputDecoration(
                            labelText: 'Longitude',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_coordError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _coordError!,
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.statusBahaya,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ── 4. Status Operasional ─────────────────────────────────────
            _FormSectionHeader(
              title: 'Status Operasional',
              subtitle: widget.initialShelter?.verifiedAt != null
                  ? 'Terverifikasi ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(widget.initialShelter!.verifiedAt!.toLocal())} WIB'
                  : 'Default lokasi baru adalah Belum terkonfirmasi',
            ),
            const SizedBox(height: 8),
            Column(
              children: [
                _OperationalStatusOption(
                  value: 'active',
                  groupValue: _operationalStatus,
                  title: 'Operasional',
                  subtitle: 'Terkonfirmasi siap menerima warga saat banjir',
                  accentColor: AppColors.statusAman,
                  softColor: AppColors.amanSoft,
                  onTap: () => setState(() {
                    _operationalStatus = 'active';
                    _isDirty = true;
                  }),
                ),
                const SizedBox(height: 8),
                _OperationalStatusOption(
                  value: 'situational',
                  groupValue: _operationalStatus,
                  title: 'Belum terkonfirmasi',
                  subtitle:
                      'Terdata sebagai lokasi evakuasi, menunggu verifikasi lapangan',
                  accentColor: AppColors.statusSiaga,
                  softColor: AppColors.siagaSoft,
                  onTap: () => setState(() {
                    _operationalStatus = 'situational';
                    _isDirty = true;
                  }),
                ),
                const SizedBox(height: 8),
                _OperationalStatusOption(
                  value: 'inactive',
                  groupValue: _operationalStatus,
                  title: 'Nonaktif',
                  subtitle: 'Tidak digunakan / diarsipkan sementara',
                  accentColor: AppColors.outdatedText,
                  softColor: AppColors.outdatedSoft,
                  onTap: () => setState(() {
                    _operationalStatus = 'inactive';
                    _isDirty = true;
                  }),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // ── 5. Fasilitas & Kontak ─────────────────────────────────────
            const _FormSectionHeader(
              title: 'Fasilitas & Kontak',
              subtitle: 'Pilih fasilitas yang tersedia bila sudah diketahui',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _standardFacilities.map((facility) {
                final selected = _selectedFacilities.contains(facility);
                return FilterChip(
                  label: Text(facility),
                  selected: selected,
                  onSelected: _saving
                      ? null
                      : (v) {
                          setState(() {
                            if (v) {
                              _selectedFacilities.add(facility);
                            } else {
                              _selectedFacilities.remove(facility);
                            }
                            _isDirty = true;
                          });
                        },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _otherFacilitiesCtrl,
              onChanged: (_) => _markDirty(),
              decoration: const InputDecoration(
                labelText: 'Fasilitas Lainnya (opsional, pisahkan koma)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              onChanged: (_) => _markDirty(),
              decoration: const InputDecoration(
                labelText: 'Kontak Pengelola (opsional)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _sourceCtrl,
              onChanged: (_) => _markDirty(),
              decoration: const InputDecoration(
                labelText: 'Sumber Informasi / Catatan (BPBD / Pemkot / Pengelola)',
              ),
            ),

            const SizedBox(height: 24),

            // ── 6. Tombol Aksi ────────────────────────────────────────────
            BlastPrimaryButton(
              label: isEdit ? 'Simpan Perubahan' : 'Simpan Lokasi Evakuasi',
              isLoading: _saving,
              onPressed: _saving ? null : () => _save(),
            ),
            if (isEdit) ...[
              if (_operationalStatus != 'inactive') ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  onPressed: _saving ? null : _confirmArchive,
                  icon: const Icon(Icons.archive_outlined),
                  label: const Text('Arsipkan Lokasi'),
                ),
              ],
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.statusBahaya,
                  side: const BorderSide(color: AppColors.statusBahaya),
                  minimumSize: const Size(double.infinity, 48),
                ),
                onPressed: _saving ? null : _confirmDelete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Hapus Lokasi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FormSectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _FormSectionHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.titleS.copyWith(
            color: AppColors.textPrimaryOf(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: AppTypography.bodyS.copyWith(
            color: AppColors.textSecondaryOf(context),
          ),
        ),
      ],
    );
  }
}

class _OperationalStatusOption extends StatelessWidget {
  final String value;
  final String groupValue;
  final String title;
  final String subtitle;
  final Color accentColor;
  final Color softColor;
  final VoidCallback onTap;

  const _OperationalStatusOption({
    required this.value,
    required this.groupValue,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.softColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    return InkWell(
      borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? softColor.withOpacity(AppColors.isDark(context) ? 0.16 : 0.7)
              : AppColors.surfaceElevatedOf(context),
          borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
          border: Border.all(
            color: selected ? accentColor : AppColors.hairlineOf(context),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? accentColor : AppColors.textMutedOf(context),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.labelM.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textSecondaryOf(context),
                    ),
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
                          CctvStatusBadge(
                            status: c.healthStatus,
                            isPortalAvailable:
                                c.isActive && hasOfficialPortalUrl(c),
                          ),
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
                      isPortalAvailable: _probeResult == null &&
                          current.isActive &&
                          hasOfficialPortalUrl(current),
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
          BlastPrimaryButton(
            label: 'Buka Tayangan CCTV',
            icon: Icons.videocam_outlined,
            onPressed: () => openCctvCameraScreen(context, current),
          ),
          const SizedBox(height: 10),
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
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;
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
    _portalUrlCtrl = TextEditingController(
      text: c?.officialPortalUrl ??
          'https://seribuwajah.bandarlampungkota.go.id/list',
    );
    _districtId = c?.districtId ?? '18.71.05';
    _streamType = c?.streamType ?? 'external';
    _isActive = c?.isActive ?? true;
    _lat = c?.lat ?? -5.4294;
    _lng = c?.lng ?? 105.2619;
    _latCtrl = TextEditingController(text: _lat.toStringAsFixed(6));
    _lngCtrl = TextEditingController(text: _lng.toStringAsFixed(6));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _providerCtrl.dispose();
    _streamUrlCtrl.dispose();
    _portalUrlCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  double? _parseCoord(String raw) =>
      double.tryParse(raw.trim().replaceAll(',', '.'));

  Future<void> _pickCoord() async {
    final initLat = _parseCoord(_latCtrl.text) ?? _lat;
    final initLng = _parseCoord(_lngCtrl.text) ?? _lng;
    final safeLat = (initLat >= -90 && initLat <= 90) ? initLat : -5.4294;
    final safeLng = (initLng >= -180 && initLng <= 180) ? initLng : 105.2619;

    final picked = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(
        builder: (_) => _CoordinatePickerScreen(
          initial: LatLng(safeLat, safeLng),
          title: 'Pilih Titik Kamera CCTV',
        ),
      ),
    );
    if (picked != null) {
      setState(() {
        _lat = picked.latitude;
        _lng = picked.longitude;
        _latCtrl.text = _lat.toStringAsFixed(6);
        _lngCtrl.text = _lng.toStringAsFixed(6);
      });
    }
  }

  Future<void> _save() async {
    final mgmt = context.read<AdminManagementController>();
    final pub = context.read<PublicDataController>();
    final admin = context.read<AuthController>().session;

    final parsedLat = _parseCoord(_latCtrl.text);
    final parsedLng = _parseCoord(_lngCtrl.text);
    if (parsedLat == null ||
        parsedLng == null ||
        parsedLat < -90 ||
        parsedLat > 90 ||
        parsedLng < -180 ||
        parsedLng > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Koordinat Latitude/Longitude tidak valid. Gunakan contoh -5.4294 dan 105.2619.',
          ),
        ),
      );
      return;
    }
    _lat = parsedLat;
    _lng = parsedLng;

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
            decoration: const InputDecoration(
              labelText: 'Nama Kamera CCTV',
              helperText:
                  'Isi persis sesuai nama di portal Seribu Wajah agar WebView mencari otomatis.',
            ),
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
              labelText: 'URL Sumber Resmi (Portal WebView)',
              helperText:
                  'Default portal Seribu Wajah; otomatis dibuka lewat WebView di dalam aplikasi.',
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _isActive,
            onChanged: (v) => setState(() => _isActive = v),
            title: const Text('Kamera Aktif'),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 8),
          Text(
            'Titik Lokasi Kamera (Pilih Peta atau Isi Koordinat)',
            style: AppTypography.titleS.copyWith(
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _pickCoord,
            icon: const Icon(Icons.map_outlined),
            label: const Text('Pilih / Geser Titik pada Peta'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _latCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Latitude',
                    hintText: '-5.429400',
                  ),
                  onChanged: (v) {
                    final parsed = _parseCoord(v);
                    if (parsed != null) _lat = parsed;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _lngCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Longitude',
                    hintText: '105.261900',
                  ),
                  onChanged: (v) {
                    final parsed = _parseCoord(v);
                    if (parsed != null) _lng = parsed;
                  },
                ),
              ),
            ],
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
              initialZoom: 15,
              onTap: (_, point) {
                setState(() => _selected = point);
                _mapController.move(point, 15);
              },
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture) {
                  setState(() => _selected = camera.center);
                }
              },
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
                    width: 44,
                    height: 44,
                    child: const Icon(
                      Icons.location_pin,
                      color: AppColors.statusBahaya,
                      size: 42,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            top: 12,
            left: 16,
            right: 16,
            child: Material(
              elevation: 2,
              borderRadius: BorderRadius.circular(10),
              color: AppColors.surfaceElevatedOf(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  'Ketuk atau geser peta untuk memindahkan pin titik lokasi',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
              ),
            ),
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
