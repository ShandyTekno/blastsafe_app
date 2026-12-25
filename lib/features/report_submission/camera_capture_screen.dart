// lib/features/report_submission/camera_capture_screen.dart
// Implementasi laporan_kamera_foto, laporan_kamera_video, dan laporan_preview_dokumentasi.
// STRICT: Kamera langsung saja; tidak ada galeri atau pemilih berkas.

import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/state_views.dart';
import '../../widgets/video_player_widget.dart';

class CapturedMediaResult {
  final String filePath;
  final bool isVideo;
  final DateTime capturedAt;

  const CapturedMediaResult({
    required this.filePath,
    required this.isVideo,
    required this.capturedAt,
  });
}

class CameraCaptureScreen extends StatefulWidget {
  final bool initialVideoMode;
  final double? gpsLat;
  final double? gpsLng;

  const CameraCaptureScreen({
    super.key,
    this.initialVideoMode = false,
    this.gpsLat,
    this.gpsLng,
  });

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen> {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  int _cameraIdx = 0;
  bool _isVideoMode = false;
  bool _isRecording = false;
  bool _permissionDenied = false;
  String? _cameraError;
  FlashMode _flashMode = FlashMode.auto;

  @override
  void initState() {
    super.initState();
    _isVideoMode = widget.initialVideoMode;
    _initCamera();
  }

  Future<void> _initCamera() async {
    setState(() {
      _permissionDenied = false;
      _cameraError = null;
    });

    final camStatus = await Permission.camera.request();
    if (!camStatus.isGranted) {
      if (mounted) setState(() => _permissionDenied = true);
      return;
    }

    if (_isVideoMode) {
      await Permission.microphone.request();
    }

    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) {
          setState(
            () => _cameraError = 'Kamera tidak ditemukan pada perangkat ini.',
          );
        }
        return;
      }
      await _startController(_cameras[_cameraIdx]);
    } catch (_) {
      if (mounted) {
        setState(
          () => _cameraError =
              'Gagal menginisialisasi kamera perangkat. Pastikan kamera tidak dipakai aplikasi lain.',
        );
      }
    }
  }

  Future<void> _startController(CameraDescription desc) async {
    await _controller?.dispose();
    final ctrl = CameraController(
      desc,
      ResolutionPreset.high,
      enableAudio: _isVideoMode,
    );
    await ctrl.initialize();
    if (!mounted) {
      await ctrl.dispose();
      return;
    }
    setState(() => _controller = ctrl);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _capturePhoto() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    try {
      final file = await ctrl.takePicture();
      if (!mounted) return;
      _openPreview(file.path, isVideo: false);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal mengambil foto.')),
      );
    }
  }

  Future<void> _toggleVideoRecording() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    try {
      if (_isRecording) {
        final file = await ctrl.stopVideoRecording();
        setState(() => _isRecording = false);
        if (!mounted) return;
        _openPreview(file.path, isVideo: true);
      } else {
        await ctrl.startVideoRecording();
        setState(() => _isRecording = true);
      }
    } catch (_) {
      setState(() => _isRecording = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal merekam video.')),
      );
    }
  }

  Future<void> _openPreview(String path, {required bool isVideo}) async {
    final capturedAt = DateTime.now();
    final accepted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => MediaPreviewScreen(
          filePath: path,
          isVideo: isVideo,
          capturedAt: capturedAt,
        ),
      ),
    );
    if (accepted == true && mounted) {
      Navigator.of(context).pop(
        CapturedMediaResult(
          filePath: path,
          isVideo: isVideo,
          capturedAt: capturedAt,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_permissionDenied) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: const BlastAppBar(title: 'Kamera Langsung'),
        body: BlastPermissionState(
          icon: Icons.camera_alt_outlined,
          title: 'Izin Kamera Diperlukan',
          description:
              'BlastSafe mewajibkan pengambilan foto atau video langsung dari kamera untuk menjaga keaslian laporan. Unggahan dari galeri tidak tersedia.',
          primaryLabel: 'Izinkan Kamera',
          onRequestPermission: _initCamera,
          secondaryLabel: 'Buka Pengaturan Perangkat',
          onSecondary: openAppSettings,
        ),
      );
    }

    if (_cameraError != null) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: const BlastAppBar(title: 'Kamera Langsung'),
        body: BlastErrorState(
          title: 'Kamera Tidak Tersedia',
          message: _cameraError!,
          onRetry: _initCamera,
        ),
      );
    }

    final ctrl = _controller;

    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fiber_manual_record,
                          size: 10,
                          color: Color(0xFF22C55E),
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Kamera Langsung · Tanpa Galeri',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      _flashMode == FlashMode.torch
                          ? Icons.flash_on_rounded
                          : Icons.flash_auto_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () async {
                      if (ctrl == null) return;
                      final next = _flashMode == FlashMode.auto
                          ? FlashMode.torch
                          : FlashMode.auto;
                      await ctrl.setFlashMode(next);
                      setState(() => _flashMode = next);
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (ctrl == null || !ctrl.value.isInitialized)
                      const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      )
                    else
                      CameraPreview(ctrl),
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              color: Colors.amberAccent,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Ambil dokumentasi dari jarak aman, jangan masuk ke arus deras.',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 12,
                      left: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              color: AppColors.accentCyan,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                (widget.gpsLat != null && widget.gpsLng != null)
                                    ? '${widget.gpsLat!.toStringAsFixed(4)}, ${widget.gpsLng!.toStringAsFixed(4)}'
                                    : 'Koordinat GPS aktif',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                            Text(
                              DateFormat('HH:mm').format(DateTime.now()),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: _isRecording
                            ? null
                            : () => setState(() => _isVideoMode = false),
                        child: Text(
                          'Foto',
                          style: TextStyle(
                            color: !_isVideoMode
                                ? AppColors.accentCyan
                                : Colors.white54,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      TextButton(
                        onPressed: _isRecording
                            ? null
                            : () => setState(() => _isVideoMode = true),
                        child: Text(
                          'Video',
                          style: TextStyle(
                            color: _isVideoMode
                                ? AppColors.accentCyan
                                : Colors.white54,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Ikon galeri sengaja dinonaktifkan sesuai desain & aturan kamera-only
                      IconButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Galeri dinonaktifkan. Dokumentasi wajib diambil langsung dari kamera.',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          color: Colors.white30,
                        ),
                      ),
                      GestureDetector(
                        onTap: _isVideoMode
                            ? _toggleVideoRecording
                            : _capturePhoto,
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 4),
                          ),
                          child: Center(
                            child: Container(
                              width: _isRecording ? 28 : 56,
                              height: _isRecording ? 28 : 56,
                              decoration: BoxDecoration(
                                color: _isVideoMode
                                    ? AppColors.statusBahaya
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(
                                  _isRecording ? 6 : 999,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _cameras.length < 2 || _isRecording
                            ? null
                            : () {
                                _cameraIdx = (_cameraIdx + 1) % _cameras.length;
                                _startController(_cameras[_cameraIdx]);
                              },
                        icon: const Icon(
                          Icons.cameraswitch_outlined,
                          color: Colors.white,
                        ),
                      ),
                    ],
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

class MediaPreviewScreen extends StatelessWidget {
  final String filePath;
  final bool isVideo;
  final DateTime capturedAt;

  const MediaPreviewScreen({
    super.key,
    required this.filePath,
    required this.isVideo,
    required this.capturedAt,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Pratinjau Dokumentasi'),
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: isVideo
                  ? AppVideoPlayer(file: File(filePath))
                  : Image.file(File(filePath), fit: BoxFit.contain),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.all(16),
              color: AppColors.primaryDark,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Kamera Langsung · ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(capturedAt)} WIB',
                    style: AppTypography.bodyS.copyWith(color: Colors.white70),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: BlastSecondaryButton(
                          label: 'Ambil Ulang',
                          onPressed: () => Navigator.of(context).pop(false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BlastPrimaryButton(
                          label: 'Gunakan Ini',
                          onPressed: () => Navigator.of(context).pop(true),
                        ),
                      ),
                    ],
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
