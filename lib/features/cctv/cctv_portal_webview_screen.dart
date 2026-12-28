// lib/features/cctv/cctv_portal_webview_screen.dart
// WebView terintegrasi untuk portal resmi Seribu Wajah Kota Bandar Lampung.
// Mengisi pencarian dan memilih kamera secara otomatis melalui interaksi DOM normal
// tanpa memodifikasi autentikasi atau mengakali proteksi Cloudflare.

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_header.dart';

class SeribuWajahTarget {
  final String officialName;
  final int? sourceId;
  final String portalUrl;

  const SeribuWajahTarget({
    required this.officialName,
    required this.sourceId,
    required this.portalUrl,
  });

  factory SeribuWajahTarget.fromCamera(CctvCamera camera) {
    final trimmed = camera.name.trim();
    final upper = trimmed.toUpperCase();

    // Pemetaan kamera existing Jembatan Millenial ke nama & ID resmi Seribu Wajah.
    final isLegacyMillenial = upper == 'JEMBATAN MILLENIAL';
    final officialName =
        isLegacyMillenial ? 'JEMBATAN MILLENIAL 1 (PTZ)' : trimmed;

    int? sourceId = isLegacyMillenial ? 22 : null;
    final stream = camera.streamUrl ?? '';
    final match = RegExp(r'cctv_(\d+)', caseSensitive: false).firstMatch(stream);
    if (match != null) {
      sourceId = int.tryParse(match.group(1) ?? '');
    }

    final rawPortal = camera.officialPortalUrl?.trim() ?? '';
    final isRawStream = rawPortal.toLowerCase().contains('.m3u8') ||
        rawPortal.toLowerCase().contains('.mp4');
    final portalUrl = (rawPortal.isEmpty || isRawStream)
        ? 'https://seribuwajah.bandarlampungkota.go.id/list'
        : rawPortal;

    return SeribuWajahTarget(
      officialName: officialName,
      sourceId: sourceId,
      portalUrl: portalUrl,
    );
  }
}

class CctvPortalWebViewScreen extends StatefulWidget {
  final CctvCamera camera;

  const CctvPortalWebViewScreen({
    super.key,
    required this.camera,
  });

  @override
  State<CctvPortalWebViewScreen> createState() =>
      _CctvPortalWebViewScreenState();
}

class _CctvPortalWebViewScreenState extends State<CctvPortalWebViewScreen> {
  late final SeribuWajahTarget _target;
  late final WebViewController _controller;

  String _statusText = 'Menyiapkan tayangan CCTV...';
  Color _statusColor = AppColors.primary;
  bool _isLoading = true;
  bool _isLivePlaying = false;
  bool _hasWebViewFailure = false;
  bool _scriptInjected = false;
  Timer? _playbackTimeoutTimer;

  void _startPlaybackTimeout({Duration duration = const Duration(seconds: 25)}) {
    _playbackTimeoutTimer?.cancel();
    _playbackTimeoutTimer = Timer(duration, () {
      if (!mounted || _isLivePlaying || _hasWebViewFailure) return;
      setState(() {
        _isLoading = false;
        _hasWebViewFailure = true;
        _statusText =
            'Tayangan CCTV belum merespons. Coba muat ulang atau buka di browser.';
        _statusColor = AppColors.statusWaspada;
      });
    });
  }

  @override
  void initState() {
    super.initState();
    _target = SeribuWajahTarget.fromCamera(widget.camera);
    _startPlaybackTimeout(duration: const Duration(seconds: 30));
    final targetUri = Uri.tryParse(_target.portalUrl) ??
        Uri.parse('https://seribuwajah.bandarlampungkota.go.id/list');

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'BlastSafePortal',
        onMessageReceived: (JavaScriptMessage msg) {
          if (!mounted) return;
          _handlePortalEvent(msg.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            _startPlaybackTimeout(duration: const Duration(seconds: 30));
            setState(() {
              _isLoading = true;
              _isLivePlaying = false;
              _hasWebViewFailure = false;
              _statusText = 'Menyiapkan tayangan CCTV...';
              _statusColor = AppColors.primary;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            _startPlaybackTimeout(duration: const Duration(seconds: 25));
            setState(() => _isLoading = false);
            if (!_scriptInjected) {
              _scriptInjected = true;
              _runSearchAndSelectAutomation();
            }
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            if (error.isForMainFrame ?? false) {
              _playbackTimeoutTimer?.cancel();
              setState(() {
                _isLoading = false;
                _isLivePlaying = false;
                _hasWebViewFailure = true;
                _statusText = 'Portal tidak dapat dimuat di dalam aplikasi.';
                _statusColor = AppColors.statusBahaya;
              });
            }
          },
        ),
      )
      ..loadRequest(targetUri);
  }

  void _handlePortalEvent(String message) {
    if (message == 'VIDEO_PLAYING' ||
        message == 'VIDEO_ERROR' ||
        message == 'NOT_FOUND' ||
        message == 'CLOUDFLARE_CHALLENGE') {
      _playbackTimeoutTimer?.cancel();
    }
    setState(() {
      switch (message) {
        case 'CLOUDFLARE_CHALLENGE':
          _isLivePlaying = false;
          _hasWebViewFailure = true;
          _statusText =
              'Portal meminta verifikasi keamanan. Selesaikan di layar atau buka di browser eksternal.';
          _statusColor = AppColors.statusWaspada;
          break;
        case 'SEARCH_FILLED':
          _isLivePlaying = false;
          _statusText = 'Mencari kamera "${_target.officialName}"...';
          _statusColor = AppColors.primary;
          break;
        case 'CAMERA_CLICKED':
          _isLivePlaying = false;
          _statusText = 'Memuat tayangan "${_target.officialName}"...';
          _statusColor = AppColors.primary;
          break;
        case 'VIDEO_PLAYING':
          _isLivePlaying = true;
          _hasWebViewFailure = false;
          _statusText = 'LIVE · ${_target.officialName}';
          _statusColor = AppColors.statusAman;
          break;
        case 'VIDEO_ERROR':
          _isLivePlaying = false;
          _hasWebViewFailure = true;
          _statusText =
              'Pemutar portal mengalami gangguan. Coba muat ulang atau buka di browser eksternal.';
          _statusColor = AppColors.statusBahaya;
          break;
        case 'NOT_FOUND':
          _isLivePlaying = false;
          _hasWebViewFailure = true;
          _statusText =
              'Kamera tidak ditemukan otomatis. Coba muat ulang atau buka di browser eksternal.';
          _statusColor = AppColors.statusWaspada;
          break;
      }
    });
  }

  Future<void> _runSearchAndSelectAutomation() async {
    final encodedName = jsonEncode(_target.officialName);
    final cleanedSearch = _target.officialName
        .replaceAll(RegExp(r'\(PTZ\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final encodedSearch = jsonEncode(cleanedSearch);
    final sourceId = _target.sourceId;
    final js = '''
(function() {
  if (window.__blastSafePortalStarted) return;
  window.__blastSafePortalStarted = true;

  var targetName = $encodedName;
  var searchQuery = $encodedSearch;
  var targetSourceId = ${sourceId == null ? 'null' : sourceId};
  var normTarget = targetName.toUpperCase().replace(/\\s+/g, ' ').trim();
  var normBase = searchQuery.toUpperCase().replace(/\\s+/g, ' ').trim();
  var post = function(msg) {
    if (window.BlastSafePortal && window.BlastSafePortal.postMessage) {
      window.BlastSafePortal.postMessage(msg);
    }
  };

  if (document.title.indexOf('Just a moment') !== -1 ||
      document.querySelector('iframe[src*="challenges.cloudflare.com"]')) {
    post('CLOUDFLARE_CHALLENGE');
    return;
  }

  var setNativeValue = function(el, val) {
    var setter = Object.getOwnPropertyDescriptor(
      window.HTMLInputElement.prototype,
      'value'
    ).set;
    setter.call(el, val);
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
    el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }));
  };

  var findSearchInput = function() {
    var visible = document.querySelectorAll(
      'input[placeholder*="Cari" i], input[type="search"], input[type="text"]'
    );
    for (var i = 0; i < visible.length; i++) {
      var rect = visible[i].getBoundingClientRect();
      if (rect.width > 40 && rect.right > 0) {
        return visible[i];
      }
    }
    return (
      document.querySelector('input[placeholder*="Cari nama kamera"]') ||
      document.querySelector('input[placeholder*="Cari" i]') ||
      document.querySelector('input[type="search"]') ||
      document.querySelector('input[type="text"]')
    );
  };

  var drawerClicked = false;
  var tryOpenFilterDrawer = function() {
    if (drawerClicked) return false;
    var btns = document.querySelectorAll('button, [role="button"]');
    for (var i = 0; i < btns.length; i++) {
      if (btns[i].disabled) continue;
      var r = btns[i].getBoundingClientRect();
      if (r.left >= -4 && r.left <= 16 && r.width > 12 && r.width <= 64 && r.top > 120) {
        drawerClicked = true;
        btns[i].click();
        return true;
      }
    }
    return false;
  };

  var findMatchingCard = function() {
    var cards = document.querySelectorAll('div.cursor-pointer');
    for (var i = 0; i < cards.length; i++) {
      var rawTxt = (cards[i].innerText || '').toUpperCase();
      var lines = rawTxt.split(/\\r?\\n/).map(function(s) {
        return s.replace(/\\s+/g, ' ').trim();
      });
      if (lines.indexOf(normTarget) !== -1) {
        return cards[i];
      }
    }
    if (targetSourceId !== null) {
      for (var j = 0; j < cards.length; j++) {
        if ((cards[j].innerHTML || '').indexOf('cctv_' + targetSourceId) !== -1) {
          return cards[j];
        }
      }
    }
    for (var k = 0; k < cards.length; k++) {
      var cardLines = (cards[k].innerText || '').toUpperCase().split(/\\r?\\n/).map(function(s) {
        return s.replace(/\\s+/g, ' ').trim();
      });
      if (normBase.length > 4 && cardLines.indexOf(normBase) !== -1) {
        return cards[k];
      }
    }
    return null;
  };

  var injectCleanPlayerCss = function() {
    if (document.getElementById('blastsafe-portal-cleanup')) return;
    var style = document.createElement('style');
    style.id = 'blastsafe-portal-cleanup';
    style.textContent = [
      'header:not(.fixed header):not([role="dialog"] header), nav, footer { display: none !important; }',
      'body { background: #0B1220 !important; overflow: hidden !important; }',
      'video { max-width: 100% !important; max-height: 100% !important; object-fit: contain !important; }'
    ].join(' ');
    (document.head || document.documentElement).appendChild(style);
  };

  var step = 0; // 0=tunggu daftar kamera & isi pencarian, 1=pilih kartu persis, 2=verifikasi video berjalan
  var ticks = 0;
  var searchTicks = 0;
  var clearedOnce = false;
  var maxTicks = 65; // ~26 detik

  var timer = setInterval(function() {
    ticks++;
    if (ticks > maxTicks) {
      clearInterval(timer);
      if (step < 2) {
        post('NOT_FOUND');
      } else {
        post('VIDEO_ERROR');
      }
      return;
    }

    if (step === 0) {
      var cardsReady = document.querySelectorAll('div.cursor-pointer').length > 0;
      var directCard = cardsReady ? findMatchingCard() : null;
      if (directCard) {
        directCard.scrollIntoView({ block: 'center' });
        directCard.click();
        step = 2;
        post('CAMERA_CLICKED');
        return;
      }
      var input = findSearchInput();
      if (!input && cardsReady) {
        tryOpenFilterDrawer();
        return;
      }
      if (input && cardsReady) {
        setNativeValue(input, searchQuery);
        step = 1;
        searchTicks = 0;
        post('SEARCH_FILLED');
      }
    } else if (step === 1) {
      searchTicks++;
      var matchedCard = findMatchingCard();
      if (matchedCard) {
        matchedCard.scrollIntoView({ block: 'center' });
        matchedCard.click();
        step = 2;
        post('CAMERA_CLICKED');
      } else if (!clearedOnce && searchTicks >= 8) {
        // Jika filter portal tidak cocok karena spasi ganda/tanda kurung, reset pencarian sekali dan cari langsung di daftar.
        var inputEl = findSearchInput();
        if (inputEl) {
          setNativeValue(inputEl, '');
        }
        clearedOnce = true;
      }
    } else if (step === 2) {
      var video = document.querySelector('video');
      if (video) {
        if (video.paused) {
          try {
            var p = video.play();
            if (p && p.catch) p.catch(function() {});
          } catch (_) {}
        }
        if (video.error) {
          clearInterval(timer);
          post('VIDEO_ERROR');
        } else if (!video.paused && video.readyState >= 2 && video.currentTime > 0.1) {
          clearInterval(timer);
          injectCleanPlayerCss();
          post('VIDEO_PLAYING');
        }
      }
    }
  }, 400);
})();
''';
    try {
      await _controller.runJavaScript(js);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _hasWebViewFailure = true;
        _statusText =
            'Otomasi portal tidak tersedia. Gunakan browser eksternal.';
        _statusColor = AppColors.statusWaspada;
      });
    }
  }

  void _reloadPortal() {
    _startPlaybackTimeout();
    setState(() {
      _scriptInjected = false;
      _isLoading = true;
      _isLivePlaying = false;
      _hasWebViewFailure = false;
      _statusText = 'Menyiapkan tayangan CCTV...';
      _statusColor = AppColors.primary;
    });
    _controller.reload();
  }

  Future<void> _openExternalBrowser() async {
    await Clipboard.setData(ClipboardData(text: _target.officialName));
    final uri = Uri.tryParse(_target.portalUrl) ??
        Uri.parse('https://seribuwajah.bandarlampungkota.go.id/list');
    if (await canLaunchUrl(uri)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Nama kamera "${_target.officialName}" disalin untuk pencarian di browser.',
            ),
          ),
        );
      }
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void dispose() {
    _playbackTimeoutTimer?.cancel();
    // Hentikan seluruh playback video/HLS saat pengguna meninggalkan halaman.
    _controller
        .runJavaScript(
          "document.querySelectorAll('video').forEach(function(v){try{v.pause();v.removeAttribute('src');v.load();}catch(_){}});",
        )
        .catchError((_) {});
    _controller.loadRequest(Uri.parse('about:blank')).catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final canBack = await _controller.canGoBack();
        if (canBack) {
          await _controller.goBack();
          return;
        }
        if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
      appBar: BlastAppBar(
        title: widget.camera.name,
        subtitle: widget.camera.providerName.isNotEmpty
            ? 'Portal Resmi · ${widget.camera.providerName}'
            : 'Portal Resmi Seribu Wajah',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _reloadPortal,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: _statusColor.withOpacity(0.12),
            child: Row(
              children: [
                if (_isLoading)
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _statusColor,
                    ),
                  )
                else if (_isLivePlaying)
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: AppColors.statusAman,
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  Icon(
                    _hasWebViewFailure
                        ? Icons.warning_amber_rounded
                        : Icons.videocam_outlined,
                    size: 18,
                    color: _statusColor,
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _statusText,
                    style: AppTypography.bodyS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_hasWebViewFailure)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              color: AppColors.surfaceSubtleOf(context),
              child: Row(
                children: [
                  Expanded(
                    child: BlastSecondaryButton(
                      label: 'Coba Lagi',
                      icon: Icons.refresh_rounded,
                      onPressed: _reloadPortal,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: BlastPrimaryButton(
                      label: 'Buka di Browser',
                      icon: Icons.open_in_browser_outlined,
                      onPressed: _openExternalBrowser,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                WebViewWidget(controller: _controller),
                IgnorePointer(
                  ignoring: _isLivePlaying || _hasWebViewFailure,
                  child: AnimatedOpacity(
                    opacity: (!_isLivePlaying && !_hasWebViewFailure) ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 300),
                    child: Container(
                      width: double.infinity,
                      height: double.infinity,
                      color: AppColors.canvasOf(context),
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Image.asset(
                            'assets/images/logo/icon.png',
                            width: 72,
                            height: 72,
                          ),
                          const SizedBox(height: 18),
                          const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _target.officialName,
                            textAlign: TextAlign.center,
                            style: AppTypography.titleS.copyWith(
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _statusText,
                            textAlign: TextAlign.center,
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
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.canvasOf(context),
              border: Border(
                top: BorderSide(color: AppColors.hairlineOf(context)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sumber resmi: Seribu Wajah · ${widget.camera.providerName.isNotEmpty ? widget.camera.providerName : 'Diskominfo Bandar Lampung'}',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textSecondaryOf(context),
                  ),
                  textAlign: TextAlign.center,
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
