// lib/features/cctv/cctv_screens.dart
// Implementasi b2_daftar_cctv_publik, b2_detail_tayangan_cctv, b2_cctv_layar_penuh,
// b2_cctv_offline_gagal, dan b2_cctv_buka_di_browser.
// Tidak pernah mengklaim tayangan demo/offline sebagai LIVE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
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
import '../../core/widgets/blast_design_widgets.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/status_badges.dart';
import '../public_data/public_data_controller.dart';

class CctvListScreen extends StatefulWidget {
  const CctvListScreen({super.key});

  @override
  State<CctvListScreen> createState() => _CctvListScreenState();
}

class _CctvListScreenState extends State<CctvListScreen> {
  static const String _portalHomeUrl =
      'https://seribuwajah.bandarlampungkota.go.id/';
  static const String _portalListUrl =
      'https://seribuwajah.bandarlampungkota.go.id/list';
  static const String _portalMapUrl =
      'https://seribuwajah.bandarlampungkota.go.id/map';

  final _searchCtrl = TextEditingController();
  String? _selectedDistrictId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openOfficialPortal(String url) async {
    final uri = Uri.parse(url);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak dapat membuka portal resmi Seribu Wajah.'),
        ),
      );
    }
  }

  Widget _buildOfficialPortalBanner() {
    final isDark = AppColors.isDark(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.cctv.withOpacity(0.14)
            : AppColors.purpleSoft,
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusMd),
        border: Border.all(color: AppColors.cctv.withOpacity(0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.public_rounded, color: AppColors.cctv, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Portal Resmi CCTV Seribu Wajah',
                  style: AppTypography.titleS.copyWith(
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.purpleText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Sumber resmi Pemerintah Kota Bandar Lampung. Buka daftar atau peta kamera resmi langsung di browser.',
            style: AppTypography.bodyS.copyWith(
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.purpleText,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _openOfficialPortal(_portalListUrl),
                icon: const Icon(Icons.list_alt_rounded, size: 16),
                label: const Text('Daftar Resmi'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openOfficialPortal(_portalMapUrl),
                icon: const Icon(Icons.map_outlined, size: 16),
                label: const Text('Peta CCTV'),
              ),
              TextButton.icon(
                onPressed: () => _openOfficialPortal(_portalHomeUrl),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Portal Utama'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pub = context.watch<PublicDataController>();
    final q = _searchCtrl.text.trim().toLowerCase();
    final cams = pub.cctvCameras.where((c) {
      if (_selectedDistrictId != null && c.districtId != _selectedDistrictId) {
        return false;
      }
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.address.toLowerCase().contains(q) ||
          c.providerName.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: const BlastAppBar(
        title: 'Daftar CCTV Publik',
        subtitle: 'CCTV Seribu Wajah & kamera resmi Pemkot Bandar Lampung',
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                BlastSearchField(
                  controller: _searchCtrl,
                  hint: 'Cari lokasi atau nama CCTV...',
                  onChanged: (_) => setState(() {}),
                  onClear: () => setState(() {}),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: BlastFilterChip(
                          label: 'Semua Kecamatan',
                          selected: _selectedDistrictId == null,
                          onTap: () => setState(() => _selectedDistrictId = null),
                        ),
                      ),
                      ...pub.districts.map(
                        (d) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: BlastFilterChip(
                            label: d.name,
                            selected: _selectedDistrictId == d.id,
                            onTap: () =>
                                setState(() => _selectedDistrictId = d.id),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const BlastHairlineDivider(),
          _buildOfficialPortalBanner(),
          Expanded(
            child: pub.isLoading && pub.cctvCameras.isEmpty
                ? const BlastLoadingSkeleton()
                : cams.isEmpty
                    ? const BlastEmptyState(
                        icon: Icons.videocam_off_outlined,
                        title: 'Belum Ada Kamera Terdaftar di Aplikasi',
                        description:
                            'Administrator dapat menambahkan kamera CCTV resmi ke tabel cctv_cameras. Anda tetap dapat memantau langsung melalui tombol Portal Resmi Seribu Wajah di atas.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: cams.length,
                        separatorBuilder: (_, __) =>
                            const BlastHairlineDivider(indent: 16),
                        itemBuilder: (ctx, i) {
                          final cam = cams[i];
                          final isOnline =
                              cam.healthStatus == CctvStreamStatus.live ||
                                  cam.healthStatus == CctvStreamStatus.snapshot;
                          final isRestricted =
                              cam.healthStatus == CctvStreamStatus.restricted;
                          return InkWell(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CctvDetailScreen(camera: cam),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: isOnline
                                          ? AppColors.cctv.withOpacity(0.14)
                                          : isRestricted
                                              ? AppColors.statusWaspada
                                                  .withOpacity(0.14)
                                              : AppColors.surfaceSubtleOf(
                                                  context,
                                                ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      isRestricted
                                          ? Icons.lock_outline_rounded
                                          : isOnline
                                              ? Icons.videocam_outlined
                                              : Icons.videocam_off_outlined,
                                      color: isOnline
                                          ? AppColors.cctv
                                          : isRestricted
                                              ? AppColors.statusWaspada
                                              : AppColors.textMutedOf(context),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cam.name,
                                          style: AppTypography.titleS.copyWith(
                                            color: AppColors.textPrimaryOf(
                                              context,
                                            ),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          cam.address,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.bodyS.copyWith(
                                            color: AppColors.textSecondaryOf(
                                              context,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            CctvStatusBadge(
                                              status: cam.healthStatus,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                cam.providerName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.bodyS
                                                    .copyWith(
                                                  color: AppColors.textMutedOf(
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
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.textMutedOf(context),
                                  ),
                                ],
                              ),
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
    if (cam.healthStatus == CctvStreamStatus.restricted) {
      setState(() {
        _loadingPlayer = false;
        _playbackError = false;
        _effectiveStatus = CctvStreamStatus.restricted;
      });
      return;
    }

    setState(() {
      _loadingPlayer = true;
      _playbackError = false;
    });

    // Pra-cek HTTP HEAD cepat agar 401/403 langsung berhenti tanpa loading tanpa batas.
    final parsedUri = Uri.tryParse(url);
    if (parsedUri != null &&
        (parsedUri.scheme == 'http' || parsedUri.scheme == 'https')) {
      try {
        final headResp =
            await http.head(parsedUri).timeout(const Duration(seconds: 5));
        if (headResp.statusCode == 401 || headResp.statusCode == 403) {
          if (!mounted) return;
          setState(() {
            _loadingPlayer = false;
            _playbackError = false;
            _effectiveStatus = CctvStreamStatus.restricted;
          });
          return;
        }
      } catch (_) {
        // Lanjut ke video player jika HEAD tidak didukung server stream.
      }
    }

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
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().toLowerCase();
      final isRestricted =
          msg.contains('403') || msg.contains('401') || msg.contains('forbidden');
      setState(() {
        _loadingPlayer = false;
        _playbackError = !isRestricted;
        _effectiveStatus = isRestricted
            ? CctvStreamStatus.restricted
            : CctvStreamStatus.error;
      });
    }
  }

  @override
  void dispose() {
    _controller?.pause();
    _controller?.dispose();
    super.dispose();
  }

  static const String _defaultOfficialPortalUrl =
      'https://seribuwajah.bandarlampungkota.go.id/list';

  Future<void> _openOfficialBrowser() async {
    final candidate = widget.camera.officialPortalUrl?.trim() ?? '';
    // Pastikan tidak pernah membuka URL mentah .m3u8/.mp4/stream sebagai portal resmi.
    final isRawStream = candidate.toLowerCase().contains('.m3u8') ||
        candidate.toLowerCase().contains('.mp4');
    final usesDirectoryFallback = candidate.isEmpty || isRawStream;
    final raw = usesDirectoryFallback ? _defaultOfficialPortalUrl : candidate;
    if (usesDirectoryFallback) {
      await Clipboard.setData(ClipboardData(text: widget.camera.name));
    }
    final uri = Uri.tryParse(raw);
    if (uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        await canLaunchUrl(uri)) {
      if (usesDirectoryFallback && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Nama kamera "${widget.camera.name}" disalin untuk pencarian di Daftar Resmi.',
            ),
          ),
        );
      }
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
      backgroundColor: AppColors.canvasOf(context),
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
          if (_effectiveStatus == CctvStreamStatus.restricted)
            BlastCard(
              color: AppColors.waspadaSoft.withOpacity(0.5),
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 44,
                    color: AppColors.waspadaText,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Akses Terbatas oleh Server Penyedia',
                    style: AppTypography.titleM,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Tayangan CCTV tidak dapat diputar langsung karena dibatasi oleh server penyedia (HTTP 403 / Akses Terbatas). Portal Seribu Wajah belum menyediakan tautan langsung per kamera; ketuk tombol di bawah untuk menyalin nama kamera dan membuka Daftar Resmi.',
                    style: AppTypography.bodyS,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  BlastPrimaryButton(
                    label: 'Salin Nama & Buka Daftar Resmi',
                    icon: Icons.open_in_browser_rounded,
                    onPressed: _openOfficialBrowser,
                  ),
                  const SizedBox(height: 8),
                  BlastSecondaryButton(
                    label: 'Coba Periksa Ulang',
                    icon: Icons.refresh_rounded,
                    onPressed: _initStream,
                  ),
                ],
              ),
            )
          else if (_effectiveStatus == CctvStreamStatus.unsupported)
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
              effectiveStatus: _effectiveStatus,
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
                      : ValueListenableBuilder<VideoPlayerValue>(
                          valueListenable: _controller!,
                          builder: (_, val, __) => Stack(
                            fit: StackFit.expand,
                            children: [
                              VideoPlayer(_controller!),
                              if (val.isBuffering)
                                const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                ),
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
                          color: AppColors.surfaceSubtleOf(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Status Koneksi',
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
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
                          color: AppColors.surfaceSubtleOf(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Penyedia Resmi',
                              style: AppTypography.bodyS.copyWith(
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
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
  final CctvStreamStatus effectiveStatus;
  final VoidCallback onRetry;
  final VoidCallback onOpenBrowser;

  const _OfflineCctvCard({
    required this.camera,
    required this.effectiveStatus,
    required this.onRetry,
    required this.onOpenBrowser,
  });

  @override
  Widget build(BuildContext context) {
    final isStreamError = effectiveStatus == CctvStreamStatus.error;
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
            child: Icon(
              isStreamError
                  ? Icons.error_outline_rounded
                  : Icons.videocam_off_outlined,
              color: AppColors.statusBahaya,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isStreamError
                ? 'Akses Stream CCTV Mengalami Gangguan'
                : 'Kamera CCTV Sedang Offline / Nonaktif',
            textAlign: TextAlign.center,
            style: AppTypography.titleL,
          ),
          const SizedBox(height: 8),
          Text(
            isStreamError
                ? 'Koneksi ke server stream penyedia gagal (misalnya kendala SSL/TLS atau akses langsung dibatasi). Kondisi ini bukan bukti kamera fisik mati. Buka portal resmi untuk melihat tayangan.'
                : 'Aliran video tidak merespons saat ini. Periksa koneksi Anda atau buka portal resmi penyedia jika tersedia.',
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

/// Layar b2_cctv_layar_penuh (mode landscape penuh)
class CctvFullscreenScreen extends StatefulWidget {
  final String cameraName;
  final VideoPlayerController controller;

  const CctvFullscreenScreen({
    super.key,
    required this.cameraName,
    required this.controller,
  });

  @override
  State<CctvFullscreenScreen> createState() => _CctvFullscreenScreenState();
}

class _CctvFullscreenScreenState extends State<CctvFullscreenScreen> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.cameraName),
      ),
      body: Center(
        child: AspectRatio(
          aspectRatio: widget.controller.value.aspectRatio > 0
              ? widget.controller.value.aspectRatio
              : 16 / 9,
          child: VideoPlayer(widget.controller),
        ),
      ),
    );
  }
}
