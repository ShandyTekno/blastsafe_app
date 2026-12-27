// lib/features/report_submission/create_report_screen.dart
// Implementasi laporan_buat_laporan, laporan_pilih_kategori, laporan_konfirmasi_gps,
// serta state pasca-upload (ai_proses_upload / Menunggu Validasi privat).

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_bottom_sheet.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/status_badges.dart';
import '../../services/reverse_geocoding_service.dart';
import '../auth/auth_controller.dart';
import '../forum/forum_controller.dart';
import '../forum/forum_models.dart';
import '../moderation_status/report_moderation_status_screen.dart';
import '../public_data/public_data_controller.dart';
import 'camera_capture_screen.dart';

class CreateReportScreen extends StatefulWidget {
  const CreateReportScreen({super.key});

  @override
  State<CreateReportScreen> createState() => _CreateReportScreenState();
}

class _CreateReportScreenState extends State<CreateReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descCtrl = TextEditingController();
  final _locationLabelCtrl = TextEditingController();

  ReportCategory _category = ReportCategory.banjir;
  RoadAccessStatus _roadAccessStatus = RoadAccessStatus.unknown;
  CapturedMediaResult? _capturedMedia;

  double? _captureLat;
  double? _captureLng;
  double _captureAccuracy = 0;
  double? _incidentLat;
  double? _incidentLng;
  bool _isPinAdjusted = false;
  bool _loadingGps = false;
  bool _loadingAddress = false;
  bool _userEditedAddress = false;
  bool _isApproximateAddress = false;
  String? _gpsError;
  String? _addressError;
  final ReverseGeocodingService _geocoding = const ReverseGeocodingService();

  late final String _idempotencyKey;
  bool _isUploading = false;
  double _uploadProgress = 0;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _idempotencyKey = 'rep_${DateTime.now().millisecondsSinceEpoch}';
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchGps());
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _locationLabelCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchGps({bool forceMoveIncidentPin = false}) async {
    setState(() {
      _loadingGps = true;
      _gpsError = null;
    });
    try {
      final pub = context.read<PublicDataController>();
      await pub.refreshGpsAndWeather();
      if (!mounted) return;

      if (pub.gpsServiceDisabled) {
        setState(
          () => _gpsError = 'Layanan GPS mati. Aktifkan GPS perangkat Anda.',
        );
        return;
      }
      if (pub.gpsPermissionDenied || pub.gpsPosition == null) {
        setState(
          () => _gpsError =
              'Izin lokasi ditolak atau koordinat tidak tersedia. Laporan wajib menyertakan koordinat GPS asli.',
        );
        return;
      }

      final pos = pub.gpsPosition!;
      final targetLat = forceMoveIncidentPin
          ? pos.latitude
          : (_incidentLat ?? pos.latitude);
      final targetLng = forceMoveIncidentPin
          ? pos.longitude
          : (_incidentLng ?? pos.longitude);
      setState(() {
        _captureLat = pos.latitude;
        _captureLng = pos.longitude;
        _captureAccuracy = pos.accuracy;
        if (forceMoveIncidentPin) {
          _incidentLat = pos.latitude;
          _incidentLng = pos.longitude;
          _isPinAdjusted = false;
        } else {
          _incidentLat ??= pos.latitude;
          _incidentLng ??= pos.longitude;
        }
      });
      if (forceMoveIncidentPin ||
          (!_userEditedAddress && _locationLabelCtrl.text.trim().isEmpty)) {
        await _lookupAddress(targetLat, targetLng, force: forceMoveIncidentPin);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _gpsError = 'Gagal memperoleh titik GPS. Coba ulangi.',
        );
      }
    } finally {
      if (mounted) setState(() => _loadingGps = false);
    }
  }

  Future<void> _openCamera({required bool video}) async {
    final result = await Navigator.of(context).push<CapturedMediaResult>(
      MaterialPageRoute<CapturedMediaResult>(
        builder: (_) => CameraCaptureScreen(
          initialVideoMode: video,
          gpsLat: _captureLat,
          gpsLng: _captureLng,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() => _capturedMedia = result);
    }
  }

  void _openCategorySheet() {
    showBlastBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pilih Kategori Kejadian', style: AppTypography.titleL),
            const SizedBox(height: 12),
            ...ReportCategory.values.map(
              (c) => ListTile(
                onTap: () {
                  setState(() => _category = c);
                  Navigator.of(ctx).pop();
                },
                leading: const Icon(
                  Icons.category_outlined,
                  color: AppColors.primary,
                ),
                title: Text(c.label, style: AppTypography.titleS),
                trailing: _category == c
                    ? const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.primary,
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPinConfirmation() async {
    if (_incidentLat == null || _incidentLng == null) {
      await _fetchGps();
      return;
    }
    final adjusted = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(
        builder: (_) => GpsConfirmationScreen(
          initialPoint: LatLng(_incidentLat!, _incidentLng!),
          accuracyMeters: _captureAccuracy,
        ),
      ),
    );
    if (adjusted != null && mounted) {
      setState(() {
        _incidentLat = adjusted.latitude;
        _incidentLng = adjusted.longitude;
        _isPinAdjusted = true;
      });
      await _lookupAddress(
        adjusted.latitude,
        adjusted.longitude,
        force: true,
      );
    }
  }

  Future<void> _lookupAddress(
    double lat,
    double lng, {
    bool force = false,
  }) async {
    if (!force && _userEditedAddress) return;
    setState(() {
      _loadingAddress = true;
      _addressError = null;
    });
    final res = await _geocoding.lookup(lat: lat, lng: lng);
    if (!mounted) return;
    setState(() {
      _loadingAddress = false;
      _isApproximateAddress = res.isApproximate;
      if (res.success && res.formattedAddress.isNotEmpty) {
        if (force || !_userEditedAddress) {
          _locationLabelCtrl.text = res.formattedAddress;
          _userEditedAddress = false;
        }
      } else {
        _addressError = res.errorMessage;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_capturedMedia == null) {
      setState(
        () => _submitError =
            'Dokumentasi foto atau video dari kamera langsung wajib dilampirkan.',
      );
      return;
    }
    if (_captureLat == null ||
        _captureLng == null ||
        _incidentLat == null ||
        _incidentLng == null) {
      setState(
        () => _submitError =
            'Koordinat GPS wajib tersedia. Aktifkan lokasi lalu coba lagi.',
      );
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.05;
      _submitError = null;
    });

    final auth = context.read<AuthController>();
    final forum = context.read<ForumController>();

    final draft = ReportSubmissionDraft(
      idempotencyKey: _idempotencyKey,
      category: _category,
      description: _descCtrl.text.trim(),
      locationLabel: _locationLabelCtrl.text.trim(),
      mediaFilePath: _capturedMedia!.filePath,
      isVideo: _capturedMedia!.isVideo,
      captureLat: _captureLat!,
      captureLng: _captureLng!,
      captureAccuracyMeters: _captureAccuracy,
      capturedAt: _capturedMedia!.capturedAt,
      incidentLat: _incidentLat!,
      incidentLng: _incidentLng!,
      isPinAdjusted: _isPinAdjusted,
      roadAccessStatus: (_category == ReportCategory.banjir ||
              _category == ReportCategory.potensiBanjir)
          ? _roadAccessStatus
          : RoadAccessStatus.unknown,
    );

    final res = await forum.submitNewReport(
      draft: draft,
      session: auth.session,
      onProgress: (p) {
        if (mounted) setState(() => _uploadProgress = p);
      },
    );

    if (!mounted) return;
    setState(() => _isUploading = false);

    if (!res.success || res.createdPost == null) {
      setState(() => _submitError = res.errorMessage);
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ReportModerationStatusScreen(post: res.createdPost!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: 'Buat Laporan',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: BlastBadge(
                label: auth.session.canPerformCitizenActions
                    ? 'Warga Terverifikasi'
                    : 'Akses Terbatas',
                backgroundColor: AppColors.infoSoft,
                foregroundColor: AppColors.infoText,
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          SafeArea(
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  // ── COMPOSER HEADER (AVATAR + KATEGORI PILLS) ───────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Row(
                      children: [
                        BlastAvatar(
                          name: auth.session.displayName ?? 'Warga',
                          imageUrl: auth.session.avatarUrl,
                          radius: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                auth.session.displayName ?? 'Warga',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.titleS.copyWith(
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              Text(
                                '@${auth.session.username ?? 'warga'} · Laporan Publik',
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.textMutedOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _openCategorySheet,
                          icon: const Icon(Icons.category_outlined, size: 16),
                          label: Text(_category.label),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: ReportCategory.values.map((c) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: BlastFilterChip(
                            label: c.label,
                            selected: _category == c,
                            onTap: () => setState(() => _category = c),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_category == ReportCategory.banjir ||
                      _category == ReportCategory.potensiBanjir) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                      child: Row(
                        children: [
                          Text(
                            'Kondisi Akses Jalan (Opsional)',
                            style: AppTypography.labelM.copyWith(
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: RoadAccessStatus.values.map((s) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: BlastFilterChip(
                              label: s.label,
                              selected: _roadAccessStatus == s,
                              onTap: () =>
                                  setState(() => _roadAccessStatus = s),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // ── DESKRIPSI COMPOSER ──────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: BlastTextField(
                      label: 'Kondisi Lapangan',
                      hint:
                          'Ceritakan ketinggian genangan, arus air, akses jalan, atau cuaca di sekitar Anda...',
                      controller: _descCtrl,
                      maxLines: 4,
                      requiredField: true,
                      validator: (v) {
                        if (v == null || v.trim().length < 10) {
                          return 'Deskripsi minimal 10 karakter agar informatif.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  const BlastHairlineDivider(),

                  // ── DOKUMENTASI KAMERA LANGSUNG (TANPA GALERI) ──────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Dokumentasi Kamera Langsung',
                                style: AppTypography.titleS.copyWith(
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                            ),
                            const BlastBadge(
                              label: 'Wajib',
                              backgroundColor: AppColors.amanSoft,
                              foregroundColor: AppColors.amanText,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Unggahan dari galeri dinonaktifkan untuk membantu menjaga keaslian laporan.',
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_capturedMedia != null) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox(
                              height: 190,
                              width: double.infinity,
                              child: _capturedMedia!.isVideo
                                  ? Container(
                                      color: AppColors.primaryDark,
                                      child: const Center(
                                        child: Icon(
                                          Icons.videocam_rounded,
                                          color: Colors.white,
                                          size: 42,
                                        ),
                                      ),
                                    )
                                  : Image.file(
                                      File(_capturedMedia!.filePath),
                                      fit: BoxFit.cover,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Diambil langsung: ${DateFormat('HH:mm', 'id_ID').format(_capturedMedia!.capturedAt)} WIB',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: BlastSecondaryButton(
                                label: _capturedMedia == null
                                    ? 'Ambil Foto'
                                    : 'Foto Ulang',
                                icon: Icons.camera_alt_outlined,
                                onPressed: () => _openCamera(video: false),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: BlastSecondaryButton(
                                label: 'Rekam Video',
                                icon: Icons.videocam_outlined,
                                onPressed: () => _openCamera(video: true),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const BlastHairlineDivider(),

                  // ── LOKASI GPS & WAKTU ──────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Lokasi GPS & Waktu',
                              style: AppTypography.titleS.copyWith(
                                color: AppColors.textPrimaryOf(context),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Gunakan Lokasi Saya',
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  onPressed: _loadingGps
                                      ? null
                                      : () => _fetchGps(
                                            forceMoveIncidentPin: true,
                                          ),
                                  icon: _loadingGps
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Icon(
                                          Icons.my_location_rounded,
                                          size: 20,
                                          color: AppColors.primaryOf(context),
                                        ),
                                ),
                                InkWell(
                                  onTap: _openPinConfirmation,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      _incidentLat == null
                                          ? 'Ambil GPS'
                                          : 'Sesuaikan Pin',
                                      style: AppTypography.labelM.copyWith(
                                        color: AppColors.primaryOf(context),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        BlastTextField(
                          label: 'Nama Lokasi / Jalan',
                          hint: 'Contoh: Jl. Yos Sudarso, Teluk Betung Selatan',
                          controller: _locationLabelCtrl,
                          requiredField: true,
                          onChanged: (_) => _userEditedAddress = true,
                          validator: (v) => (v == null || v.trim().length < 3)
                              ? 'Nama lokasi wajib diisi'
                              : null,
                        ),
                        if (_loadingAddress) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Mencari alamat dari koordinat GPS...',
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.textSecondaryOf(context),
                                ),
                              ),
                            ],
                          ),
                        ] else if (_addressError != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _addressError!,
                                  style: AppTypography.bodyS.copyWith(
                                    color: AppColors.statusWaspada,
                                  ),
                                ),
                              ),
                              if (_incidentLat != null && _incidentLng != null)
                                TextButton(
                                  onPressed: () => _lookupAddress(
                                    _incidentLat!,
                                    _incidentLng!,
                                    force: true,
                                  ),
                                  child: const Text('Coba lagi'),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (_loadingGps)
                          Text(
                            'Mengambil koordinat GPS...',
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.textSecondaryOf(context),
                            ),
                          )
                        else if (_gpsError != null)
                          Text(
                            _gpsError!,
                            style: AppTypography.bodyS.copyWith(
                              color: AppColors.statusBahaya,
                            ),
                          )
                        else if (_incidentLat != null) ...[
                          SourceLabel(
                            sourceText:
                                'Koordinat: ${_incidentLat!.toStringAsFixed(5)}, ${_incidentLng!.toStringAsFixed(5)} · Akurasi ±${_captureAccuracy.toInt()} m',
                            icon: Icons.my_location_rounded,
                          ),
                          if (_captureAccuracy > 30 ||
                              _isApproximateAddress) ...[
                            const SizedBox(height: 6),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.waspadaSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Perkiraan lokasi (${_captureAccuracy > 30 ? 'akurasi GPS ±${_captureAccuracy.toInt()} m' : 'nama jalan/kelurahan belum lengkap'}). Anda dapat mengoreksi nama alamat atau menggeser pin secara manual tanpa mengubah koordinat asli pengambilan media.',
                                style: AppTypography.bodyS.copyWith(
                                  color: AppColors.waspadaText,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),

                  // ── PERINGATAN KESELAMATAN ──────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.waspadaSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.shield_outlined,
                            size: 18,
                            color: AppColors.waspadaText,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Utamakan keselamatan: Ambil dokumentasi dari jarak aman dan jangan memasuki area genangan berarus deras atau berbahaya.',
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.waspadaText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (_submitError != null) ...[
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.bahayaSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _submitError!,
                          style: AppTypography.bodyS.copyWith(
                            color: AppColors.bahayaText,
                          ),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: BlastPrimaryButton(
                      label: 'Kirim Laporan',
                      icon: Icons.send_rounded,
                      isLoading: _isUploading,
                      onPressed: _submit,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
                ),
              ),
            ),
          ),
          if (_isUploading)
            Container(
              color: Colors.black.withOpacity(0.55),
              child: Center(
                child: BlastCard(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(value: _uploadProgress),
                      const SizedBox(height: 14),
                      Text(
                        'Mengunggah Dokumentasi Privat (${(_uploadProgress * 100).toInt()}%)',
                        style: AppTypography.titleS,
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

class GpsConfirmationScreen extends StatefulWidget {
  final LatLng initialPoint;
  final double accuracyMeters;

  const GpsConfirmationScreen({
    super.key,
    required this.initialPoint,
    required this.accuracyMeters,
  });

  @override
  State<GpsConfirmationScreen> createState() => _GpsConfirmationScreenState();
}

class _GpsConfirmationScreenState extends State<GpsConfirmationScreen> {
  final MapController _mapController = MapController();
  late LatLng _pin;
  late double _accuracy;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _pin = widget.initialPoint;
    _accuracy = widget.accuracyMeters;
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
        setState(() {
          _pin = next;
          _accuracy = pos.accuracy;
        });
        _mapController.move(next, 16.5);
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
      appBar: const BlastAppBar(
        title: 'Konfirmasi Titik Kejadian',
        subtitle: 'Ketuk peta atau tekan tombol lokasi untuk mengatur pin',
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _pin,
                    initialZoom: 16,
                    onTap: (_, point) => setState(() => _pin = point),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.group.blastsafe',
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _pin,
                          width: 44,
                          height: 44,
                          child: const Icon(
                            Icons.location_on_rounded,
                            color: AppColors.statusBahaya,
                            size: 40,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: FloatingActionButton.small(
                    heroTag: 'pin_confirm_my_location',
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
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Pin Kejadian: ${_pin.latitude.toStringAsFixed(5)}, ${_pin.longitude.toStringAsFixed(5)} (Akurasi GPS ±${_accuracy.toInt()} m)',
                    style: AppTypography.bodyS,
                  ),
                  const SizedBox(height: 12),
                  BlastPrimaryButton(
                    label: 'Gunakan Titik Ini',
                    onPressed: () => Navigator.of(context).pop(_pin),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Layar pasca-upload Fase 4 (fail-closed: Menunggu Validasi, belum terbit publik).
class ReportUploadStatusScreen extends StatelessWidget {
  const ReportUploadStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(title: 'Status Pengiriman Laporan'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: BlastCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: AppColors.waspadaSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.schedule_outlined,
                      size: 32,
                      color: AppColors.waspadaText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const PublicationBadge(
                    state: PublicationState.pendingValidation,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Laporan Tersimpan Secara Privat',
                    style: AppTypography.headlineM,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Dokumentasi Anda telah diunggah dengan aman. Karena pemeriksaan otomatis AI belum aktif pada tahap ini, laporan berstatus Menunggu Validasi dan hanya dapat dilihat oleh Anda dan Administrator sampai disetujui untuk publik.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyM.copyWith(
                      color: AppColors.onSurfaceSecondary,
                    ),
                  ),
                  const SizedBox(height: 22),
                  BlastPrimaryButton(
                    label: 'Lihat di Laporan Saya',
                    onPressed: () => Navigator.of(context)
                        .pushReplacementNamed(AppRoutes.profileMyReports),
                  ),
                  const SizedBox(height: 10),
                  BlastSecondaryButton(
                    label: 'Kembali ke Forum',
                    onPressed: () => Navigator.of(context)
                        .pushNamedAndRemoveUntil(
                          AppRoutes.wargaForum,
                          (_) => false,
                        ),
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
