// lib/features/cctv/cctv_screens.dart
// Implementasi b2_daftar_cctv_publik, b2_detail_tayangan_cctv, b2_cctv_layar_penuh,
// b2_cctv_offline_gagal, dan b2_cctv_buka_di_browser.
// Tidak pernah mengklaim tayangan demo/offline sebagai LIVE.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../public_data/public_data_controller.dart';

class CctvListScreen extends StatefulWidget {
  const CctvListScreen({super.key});

  @override
  State<CctvListScreen> createState() => _CctvListScreenState();
}

class _CctvListScreenState extends State<CctvListScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final q = _searchCtrl.text.trim().toLowerCase();
    final cams = pub.cctvCameras.where((c) {
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.address.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const BlastAppBar(
        title: 'Daftar CCTV Publik',
        subtitle: 'Kamera resmi terhubung ke pusat data BlastSafe',
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.surfaceCard,
            padding: const EdgeInsets.all(16),
            child: BlastSearchField(
              controller: _searchCtrl,
              hint: 'Cari lokasi atau nama CCTV...',
              onChanged: (_) => setState(() {}),
              onClear: () => setState(() {}),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: pub.isLoading && pub.cctvCameras.isEmpty
                ? const BlastLoadingSkeleton()
                : cams.isEmpty
                    ? const BlastEmptyState(
                        icon: Icons.videocam_off_outlined,
                        title: 'Belum Ada CCTV Publik Aktif',
                        description:
                            'Daftar URL kamera CCTV resmi dari instansi belum dikonfigurasi oleh administrator. Kami tidak menampilkan tayangan simulasi palsu.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: cams.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (ctx, i) {
                          final cam = cams[i];
                          return BlastCard(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CctvDetailScreen(camera: cam),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(cam.name, style: AppTypography.titleS),
                                      const SizedBox(height: 2),
                                      Text(
                                        cam.address,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.bodyS,
                                      ),
                                      const SizedBox(height: 6),
                                      CctvStatusBadge(status: cam.healthStatus),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.onSurfaceMuted,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class CctvDetailScreen extends StatefulWidget {
  final CctvCamera camera;
  const CctvDetailScreen({super.key, required this.camera});

  @override
  State<CctvDetailScreen> createState() => _CctvDetailScreenState();
}

class _CctvDetailScreenState extends State<CctvDetailScreen> {
  VideoPlayerController? _controller;
  bool _loadingPlayer = false;
  bool _playbackError = false;
  late CctvStreamStatus _effectiveStatus;

  @override
  void initState() {
    super.initState();
    _effectiveStatus = widget.camera.healthStatus;
    _initStream();
  }

  Future<void> _initStream() async {
    final cam = widget.camera;
    final url = cam.streamUrl?.trim() ?? '';
    final isExternal = cam.streamType == 'external' || url.isEmpty;

    if (!cam.isActive) {
      setState(() => _effectiveStatus = CctvStreamStatus.inactive);
      return;
    }
    if (isExternal) {
      setState(() => _effectiveStatus = CctvStreamStatus.unsupported);
      return;
    }

    setState(() {
      _loadingPlayer = true;
      _playbackError = false;
    });

    try {
      await _controller?.dispose();
      final ctrl = VideoPlayerController.networkUrl(Uri.parse(url));
      await ctrl.initialize().timeout(const Duration(seconds: 10));
      await ctrl.play();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _loadingPlayer = false;
        _effectiveStatus = CctvStreamStatus.live;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingPlayer = false;
        _playbackError = true;
        _effectiveStatus = CctvStreamStatus.error;
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _openOfficialBrowser() async {
    final raw = widget.camera.officialPortalUrl ?? widget.camera.streamUrl;
    if (raw == null || raw.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('URL portal resmi CCTV belum tersedia.'),
        ),
      );
      return;
    }
    final uri = Uri.tryParse(raw.trim());
    if (uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka portal CCTV.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cam = widget.camera;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: BlastAppBar(
        title: 'Tayangan CCTV',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(child: CctvStatusBadge(status: _effectiveStatus)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_effectiveStatus == CctvStreamStatus.unsupported)
            _BrowserFallbackCard(
              camera: cam,
              onOpenBrowser: _openOfficialBrowser,
              onRetryInApp: _initStream,
            )
          else if (_playbackError ||
              _effectiveStatus == CctvStreamStatus.offline ||
              _effectiveStatus == CctvStreamStatus.error ||
              _effectiveStatus == CctvStreamStatus.inactive)
            _OfflineCctvCard(
              camera: cam,
              onRetry: _initStream,
              onOpenBrowser: _openOfficialBrowser,
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(BlastSafeTheme.radiusXl),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  color: AppColors.primaryDark,
                  child: _loadingPlayer || _controller == null
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white,
                          ),
                        )
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            VideoPlayer(_controller!),
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: IconButton.filled(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => CctvFullscreenScreen(
                                        cameraName: cam.name,
                                        controller: _controller!,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.fullscreen_rounded),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          BlastCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cam.name, style: AppTypography.titleL),
                const SizedBox(height: 4),
                Text(cam.address, style: AppTypography.bodyS),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Status Koneksi', style: AppTypography.bodyS),
                            Text(_effectiveStatus.label, style: AppTypography.titleS),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Penyedia Resmi', style: AppTypography.bodyS),
                            Text(cam.providerName, style: AppTypography.titleS),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (cam.lastCheckedAt != null) ...[
                  const SizedBox(height: 10),
                  SourceLabel(
                    sourceText: 'Pemeriksaan terakhir',
                    timestampText: DateFormat('dd MMM, HH:mm', 'id_ID')
                        .format(cam.lastCheckedAt!),
                  ),
                ],
              ],
            ),
          ),
          if (cam.officialPortalUrl != null &&
              cam.officialPortalUrl!.isNotEmpty) ...[
            const SizedBox(height: 14),
            BlastSecondaryButton(
              label: 'Buka di Browser Eksternal (Cadangan)',
              icon: Icons.open_in_browser_outlined,
              onPressed: _openOfficialBrowser,
            ),
          ],
        ],
      ),
    );
  }
}

/// Layar state b2_cctv_buka_di_browser
class _BrowserFallbackCard extends StatelessWidget {
  final CctvCamera camera;
  final VoidCallback onOpenBrowser;
  final VoidCallback onRetryInApp;

  const _BrowserFallbackCard({
    required this.camera,
    required this.onOpenBrowser,
    required this.onRetryInApp,
  });

  @override
  Widget build(BuildContext context) {
    return BlastCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: AppColors.waspadaSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.open_in_browser_rounded,
              color: AppColors.waspadaText,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Tayangan ini belum dapat diputar langsung di aplikasi.',
            textAlign: TextAlign.center,
            style: AppTypography.titleL,
          ),
          const SizedBox(height: 8),
          Text(
            'Format aliran video dari portal penyedia resmi (${camera.providerName}) memerlukan pemutar peramban eksternal untuk ditampilkan.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyM.copyWith(
              color: AppColors.onSurfaceSecondary,
            ),
          ),
          const SizedBox(height: 18),
          BlastPrimaryButton(
            label: 'Buka di Browser',
            icon: Icons.open_in_new_rounded,
            onPressed: onOpenBrowser,
          ),
          const SizedBox(height: 10),
          BlastSecondaryButton(
            label: 'Coba Lagi di Aplikasi',
            onPressed: onRetryInApp,
          ),
        ],
      ),
    );
  }
}

/// Layar state b2_cctv_offline_gagal
class _OfflineCctvCard extends StatelessWidget {
  final CctvCamera camera;
  final VoidCallback onRetry;
  final VoidCallback onOpenBrowser;

  const _OfflineCctvCard({
    required this.camera,
    required this.onRetry,
    required this.onOpenBrowser,
  });

  @override
  Widget build(BuildContext context) {
    return BlastCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: AppColors.bahayaSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.videocam_off_outlined,
              color: AppColors.statusBahaya,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Kamera CCTV Sedang Offline / Gagal Memuat',
            textAlign: TextAlign.center,
            style: AppTypography.titleL,
          ),
          const SizedBox(height: 8),
          Text(
            'Aliran video tidak merespons saat ini. Periksa koneksi Anda atau buka portal resmi penyedia jika tersedia.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyM.copyWith(
              color: AppColors.onSurfaceSecondary,
            ),
          ),
          const SizedBox(height: 18),
          BlastPrimaryButton(
            label: 'Coba Lagi',
            icon: Icons.refresh_rounded,
            onPressed: onRetry,
          ),
          if (camera.officialPortalUrl != null &&
              camera.officialPortalUrl!.isNotEmpty) ...[
            const SizedBox(height: 10),
            BlastSecondaryButton(
              label: 'Buka Portal Resmi',
              icon: Icons.open_in_browser_outlined,
              onPressed: onOpenBrowser,
            ),
          ],
        ],
      ),
    );
  }
}

/// Layar b2_cctv_layar_penuh
class CctvFullscreenScreen extends StatelessWidget {
  final String cameraName;
  final VideoPlayerController controller;

  const CctvFullscreenScreen({
    super.key,
    required this.cameraName,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(cameraName),
      ),
      body: Center(
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}
