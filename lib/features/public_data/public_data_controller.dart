// lib/features/public_data/public_data_controller.dart
// State controller tunggal untuk modul publik (Beranda, Peta, Shelter, CCTV, Cuaca).
// Memastikan angka shelter, status kecamatan, laporan publik, dan CCTV konsisten di seluruh layar.

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/models/blast_models.dart';
import '../../models/app_models.dart';
import '../../services/location_service.dart';
import '../../services/open_meteo_service.dart';
import '../../services/reverse_geocoding_service.dart';
import 'public_data_repository.dart';

enum MapLayerFilter {
  all,
  shelter,
  banjir,
  hujan,
  potensiBanjir,
  cuacaEkstrem,
  gangguanJalan,
  kondisiPulih,
  rawanBanjir,
  cctv;

  String get label {
    switch (this) {
      case MapLayerFilter.all:
        return 'Semua';
      case MapLayerFilter.shelter:
        return 'Shelter';
      case MapLayerFilter.banjir:
        return 'Banjir';
      case MapLayerFilter.hujan:
        return 'Hujan';
      case MapLayerFilter.potensiBanjir:
        return 'Potensi Banjir';
      case MapLayerFilter.cuacaEkstrem:
        return 'Cuaca Ekstrem';
      case MapLayerFilter.gangguanJalan:
        return 'Gangguan Jalan';
      case MapLayerFilter.kondisiPulih:
        return 'Kondisi Pulih';
      case MapLayerFilter.rawanBanjir:
        return 'Rawan Banjir';
      case MapLayerFilter.cctv:
        return 'CCTV';
    }
  }
}

class PublicDataController extends ChangeNotifier {
  static const String _prefSelectedDistrictKey =
      'blastsafe_selected_district_v1';
  static const String _prefDistrictBmkgCacheKey =
      'blastsafe_district_bmkg_cache_v1';
  static const Duration _districtBmkgCacheMaxAge = Duration(hours: 6);

  final PublicDataRepository _repo;

  List<DistrictInfo> _districts = [];
  String _selectedDistrictId = '18.71.05'; // Default Tanjung Karang Timur

  List<Shelter> _shelters = [];
  List<CctvCamera> _cctvCameras = [];
  List<PublicReportItem> _publicReports = [];
  List<PublicReportItem> _activeMapReports = [];
  List<AdminNotification> _announcements = [];
  List<FloodProneZone> _floodProneZones = _initialVerifiedFloodProneZones();
  PublicReportItem? _focusedReport;

  BmkgWeather? _weather;
  String? _weatherAdm4;
  OpenMeteoForecast? _openMeteo;
  bool _weatherLoading = false;
  bool _weatherFromCache = false;
  bool _weatherUnavailable = false;
  String? _weatherError;

  Position? _gpsPosition;
  bool _gpsPermissionDenied = false;
  bool _gpsServiceDisabled = false;

  bool _isLoading = false;
  String? _loadError;
  DateTime? _lastSyncedAt;

  MapLayerFilter _activeMapLayer = MapLayerFilter.all;
  Future<void>? _inFlightRefresh;
  Future<void>? _inFlightGpsWeather;
  final Map<String, Future<void>> _inFlightWeatherByAdm4 = {};
  int _weatherRequestSeq = 0;

  PublicDataController({PublicDataRepository? repository})
      : _repo = repository ?? SupabasePublicDataRepository();

  List<DistrictInfo> get districts => List.unmodifiable(_districts);
  String get selectedDistrictId => _selectedDistrictId;

  DistrictInfo get selectedDistrict {
    final source = _districts.isNotEmpty
        ? _districts
        : SupabasePublicDataRepository.defaultBandarLampungDistricts;
    return source.firstWhere(
      (d) => d.id == _selectedDistrictId,
      orElse: () => source.first,
    );
  }

  List<Shelter> get shelters => List.unmodifiable(_shelters);
  List<CctvCamera> get cctvCameras => List.unmodifiable(_cctvCameras);
  List<PublicReportItem> get publicReports => List.unmodifiable(_publicReports);
  List<PublicReportItem> get activeRoadDisruptions => List.unmodifiable(
        _publicReports.where((r) => r.isActiveRoadDisruption),
      );
  List<PublicReportItem> get activeMapReports =>
      List.unmodifiable(_activeMapReports);
  List<AdminNotification> get announcements => List.unmodifiable(_announcements);
  List<FloodProneZone> get floodProneZones =>
      List.unmodifiable(_floodProneZones);

  static List<FloodProneZone> _initialVerifiedFloodProneZones() => [
        FloodProneZone(
          id: 'fpz_yos_sudarso_panjang_20261224',
          name: 'Jalan Yos Sudarso',
          locationDetail: 'Depan dealer Honda Trio, Panjang Utara',
          districtName: 'Panjang',
          historySummary:
              'Genangan menutupi sebagian badan jalan dan memperlambat lalu lintas.',
          incidentDate: DateTime(2026, 12, 24),
          sourceName: 'Sinar Lampung',
          sourceUrl:
              'https://sinarlampung.co/2026/12/26/tiap-hujan-deras-sejumlah-ruas-jalan-bandarlampung-langganan-banjir/',
          lat: -5.4685,
          lng: 105.3182,
        ),
        FloodProneZone(
          id: 'fpz_bypass_panjang_20261224',
          name: 'Jalan Baru Bypass Panjang',
          locationDetail: 'Koridor Jalan Bypass Soekarno-Hatta, Panjang',
          districtName: 'Panjang',
          historySummary:
              'Genangan menghambat perjalanan dan menyebabkan kemacetan kendaraan.',
          incidentDate: DateTime(2026, 12, 24),
          sourceName: 'Kupas Tuntas',
          sourceUrl:
              'https://kupastuntas.co/2026/12/24/hujan-deras-guyur-bandar-lampung-jalan-bypass-panjang-digenangi-banjir',
          lat: -5.4628,
          lng: 105.3245,
        ),
        FloodProneZone(
          id: 'fpz_jalan_pramuka_rajabasa_20261224',
          name: 'Jalan Pramuka',
          locationDetail: 'Koridor Jalan Pramuka, Rajabasa',
          districtName: 'Rajabasa',
          historySummary:
              'Genangan jalan menghambat pengguna jalan dan menyebabkan kendaraan mogok.',
          incidentDate: DateTime(2026, 12, 24),
          sourceName: 'Lidik.id',
          sourceUrl:
              'https://lidik.id/lampung/hujan-deras-rendam-jalan-pramuka-rajabasa-pengendara-motor-mogok',
          lat: -5.3775,
          lng: 105.2368,
        ),
        FloodProneZone(
          id: 'fpz_jalinsum_campang_raya_20261224',
          name: 'Jalan Lintas Sumatera, Campang Raya',
          locationDetail: 'Koridor Jalan Lintas Sumatera, Campang Raya',
          districtName: 'Sukabumi',
          historySummary: 'Genangan menghambat akses jalan utama.',
          incidentDate: DateTime(2026, 12, 24),
          sourceName: 'Helo Indonesia',
          sourceUrl:
              'https://www.heloindonesia.com/peristiwa/53776/jalan-utama-banjir-di-tiga-kecamatan-bandarlampung-motor-mogok-dan-mobil-merayap',
          lat: -5.4320,
          lng: 105.3030,
        ),
        FloodProneZone(
          id: 'fpz_sodetan_pelindo_panjang_20261224',
          name: 'Kawasan Sodetan Pelindo',
          locationDetail: 'Saluran drainase ke arah Pelindo, Panjang',
          districtName: 'Panjang',
          historySummary:
              'Penyumbatan saluran air oleh sampah menyebabkan genangan. Pembersihan kemudian dilakukan oleh petugas dan masyarakat.',
          incidentDate: DateTime(2026, 12, 24),
          sourceName: 'Helo Indonesia',
          sourceUrl:
              'https://www.heloindonesia.com/peristiwa/53770/bersihkan-sampah-codetan-drainase-ke-pelindo-tim-satgas-berhasil-lancarkan-kendaraan-di-panjang',
          lat: -5.4730,
          lng: 105.3175,
        ),
      ];

  void updateFloodProneZoneStatus(String id, FloodProneZoneStatus status) {
    _floodProneZones = _floodProneZones
        .map((z) => z.id == id ? z.copyWith(status: status) : z)
        .toList();
    notifyListeners();
  }

  BmkgWeather? get weather => _weather;
  OpenMeteoForecast? get openMeteo => _openMeteo;
  bool get isWeatherLoading => _weatherLoading;
  bool get weatherFromCache => _weatherFromCache;
  bool get weatherUnavailable => _weatherUnavailable;
  String? get weatherError => _weatherError;

  Position? get gpsPosition => _gpsPosition;
  bool get gpsPermissionDenied => _gpsPermissionDenied;
  bool get gpsServiceDisabled => _gpsServiceDisabled;

  bool get isLoading => _isLoading;
  String? get loadError => _loadError;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  MapLayerFilter get activeMapLayer => _activeMapLayer;
  PublicReportItem? get focusedReport => _focusedReport;

  void focusReportOnMap(PublicReportItem report) {
    _focusedReport = report;
    if (_activeMapLayer != MapLayerFilter.all) {
      _activeMapLayer = MapLayerFilter.all;
    }
    notifyListeners();
  }

  void clearFocusedReport() {
    _focusedReport = null;
  }

  // Canonical Shelter KPIs (berbasis status operasional terverifikasi, tanpa kapasitas/okupansi)
  int get totalShelters => _shelters.length;
  int get operationalShelters =>
      _shelters.where((s) => s.isOperational).length;
  int get unconfirmedShelters =>
      _shelters.where((s) => s.isUnconfirmed).length;
  int get availableShelters => operationalShelters;

  int get activeCctvCount => _cctvCameras.where((c) => c.isActive).length;

  int get unreadAnnouncementCount =>
      _announcements.where((a) => !a.isRead).length;

  List<EmergencyContact> get emergencyContacts => const [
        EmergencyContact(
          name: 'BPBD Bandar Lampung',
          phone: '0721252741',
          icon: '🚒',
          description: 'Badan Penanggulangan Bencana Daerah',
        ),
        EmergencyContact(
          name: 'BASARNAS (SAR Lampung)',
          phone: '0721771002',
          icon: '🚁',
          description: 'Pencarian & Penyelamatan Banjir',
        ),
        EmergencyContact(
          name: 'Layanan Medis PSC 119',
          phone: '0811721119',
          icon: '🚑',
          description: 'Gawat Darurat Medis 24 Jam',
        ),
        EmergencyContact(
          name: 'Pemadam Kebakaran',
          phone: '113',
          icon: '🔥',
          description: 'Dinas Pemadam Kebakaran & Penyelamatan',
        ),
        EmergencyContact(
          name: 'Polresta Bandar Lampung',
          phone: '110',
          icon: '👮',
          description: 'Kepolisian Resor Kota Bandar Lampung',
        ),
      ];

  /// Observasi warga terdekat (hujan, banjir, jalan, pulih) terpisah dari BMKG.
  List<PublicReportItem> get nearbyCommunityObservations =>
      _publicReports.take(5).toList();

  Future<void> initialize() async {
    await refreshAll();
  }

  Future<void> refreshAll() {
    if (_inFlightRefresh != null) return _inFlightRefresh!;
    final f = _refreshAllInternal().whenComplete(() => _inFlightRefresh = null);
    _inFlightRefresh = f;
    return f;
  }

  Future<void> _refreshAllInternal() async {
    _isLoading = true;
    _loadError = null;

    // Pulihkan kecamatan terakhir & cache status BMKG 20 kecamatan agar Beranda
    // dan Monitoring Wilayah langsung terisi serta sinkron sejak frame pertama.
    var cachedDistrictMap = <String, Map<String, dynamic>>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDistrict = prefs.getString(_prefSelectedDistrictKey);
      if (savedDistrict != null && savedDistrict.trim().isNotEmpty) {
        _selectedDistrictId = savedDistrict.trim();
      }
      cachedDistrictMap = _loadDistrictBmkgCacheWithPerAdm4Fallback(prefs);
      if (_districts.isEmpty && _repo is SupabasePublicDataRepository) {
        _districts = _mergeCachedBmkgIntoDistricts(
          SupabasePublicDataRepository.defaultBandarLampungDistricts,
          cachedDistrictMap,
        );
      } else if (_districts.isEmpty && cachedDistrictMap.isNotEmpty) {
        _districts = _mergeCachedBmkgIntoDistricts(
          SupabasePublicDataRepository.defaultBandarLampungDistricts,
          cachedDistrictMap,
        );
      }

      // Hydrate cuaca kecamatan terpilih secara instan dari cache lokal jika masih segar (< 6 jam).
      final selectedAdm4 = selectedDistrict.bmkgAdm4Code;
      if (_weather == null &&
          selectedAdm4 != null &&
          selectedAdm4.isNotEmpty) {
        final rawWeather = prefs.getString('weather_$selectedAdm4');
        if (rawWeather != null) {
          final parsed = BmkgWeather.fromJson(
            Map<String, dynamic>.from(json.decode(rawWeather) as Map),
          );
          if (DateTime.now().difference(parsed.lastUpdated) <
              _districtBmkgCacheMaxAge) {
            _weather = parsed;
            _weatherAdm4 = selectedAdm4;
            _weatherFromCache = true;
            _weatherUnavailable = false;
            _applyWeatherToDistrict(adm4: selectedAdm4, weather: parsed);
          }
        }
      }
    } catch (_) {}

    notifyListeners();

    // Jalankan pemuatan cuaca paralel dengan data publik agar Beranda tidak terjebak "--°".
    final weatherEarlyFuture = fetchWeatherForSelectedDistrict().timeout(
      const Duration(seconds: 12),
      onTimeout: () {},
    );

    try {
      final results = await Future.wait([
        _repo.fetchDistricts(),
        _repo.fetchShelters(),
        _repo.fetchCctvCameras(),
        _repo.fetchPublicReports(),
        _repo.fetchActiveMapReports(),
        _repo.fetchAnnouncements(),
      ]).timeout(const Duration(seconds: 12));

      _districts = _mergeCachedBmkgIntoDistricts(
        results[0] as List<DistrictInfo>,
        cachedDistrictMap,
        previous: _districts,
      );
      if (_weather != null && _weatherAdm4 != null) {
        _applyWeatherToDistrict(adm4: _weatherAdm4!, weather: _weather!);
      }
      _shelters = results[1] as List<Shelter>;
      _cctvCameras = results[2] as List<CctvCamera>;
      _publicReports = results[3] as List<PublicReportItem>;
      _activeMapReports = results[4] as List<PublicReportItem>;
      _announcements = results[5] as List<AdminNotification>;
      _lastSyncedAt = DateTime.now();
    } catch (e) {
      _loadError = 'Gagal memuat data publik. Periksa koneksi internet Anda.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    await weatherEarlyFuture;
    final currentAdm4 = selectedDistrict.bmkgAdm4Code;
    if ((_weather == null || _weatherAdm4 != currentAdm4) &&
        currentAdm4 != null &&
        !_weatherLoading) {
      await fetchWeatherForSelectedDistrict().timeout(
        const Duration(seconds: 10),
        onTimeout: () {},
      );
    } else if (_weather != null && _weatherAdm4 != null) {
      _applyWeatherToDistrict(adm4: _weatherAdm4!, weather: _weather!);
      notifyListeners();
    }
    unawaited(refreshGpsAndWeather());
    unawaited(refreshAllDistrictWeatherStatuses());
  }

  Future<void> refreshGpsAndWeather() {
    if (_inFlightGpsWeather != null) return _inFlightGpsWeather!;
    final f = _refreshGpsAndWeatherInternal()
        .timeout(const Duration(seconds: 22), onTimeout: () {})
        .whenComplete(() => _inFlightGpsWeather = null);
    _inFlightGpsWeather = f;
    return f;
  }

  Future<void> _refreshGpsAndWeatherInternal() async {
    final previousDistrictId = _selectedDistrictId;
    final gps = await _repo.fetchCurrentGps();
    _gpsPosition = gps.position;
    _gpsPermissionDenied = gps.permissionDenied;
    _gpsServiceDisabled = gps.serviceDisabled;

    if (_gpsPosition != null) {
      final matchedId = await _resolveDistrictIdFromReverseGeocode(
        _gpsPosition!.latitude,
        _gpsPosition!.longitude,
      );
      if (matchedId != null) {
        _selectedDistrictId = matchedId;
        if (matchedId != previousDistrictId) {
          notifyListeners();
          SharedPreferences.getInstance()
              .then((p) => p.setString(_prefSelectedDistrictKey, matchedId))
              .catchError((_) => false);
        }
      }
      _recalculateShelterDistances();
    }

    final targetAdm4 = selectedDistrict.bmkgAdm4Code;
    if (_weather == null ||
        _weatherAdm4 != targetAdm4 ||
        _selectedDistrictId != previousDistrictId) {
      await fetchWeatherForSelectedDistrict();
    } else {
      if (_weatherAdm4 != null) {
        _applyWeatherToDistrict(adm4: _weatherAdm4!, weather: _weather!);
      }
      notifyListeners();
    }
  }

  Future<void> selectDistrict(String districtId) async {
    if (_selectedDistrictId == districtId) return;
    _selectedDistrictId = districtId;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefSelectedDistrictKey, districtId);
    } catch (_) {}
    await fetchWeatherForSelectedDistrict();
  }

  Future<void> fetchWeatherForSelectedDistrict() {
    final adm4 = selectedDistrict.bmkgAdm4Code ?? '';
    final existing = _inFlightWeatherByAdm4[adm4];
    if (existing != null) return existing;

    final seq = ++_weatherRequestSeq;
    late final Future<void> f;
    f = _fetchWeatherForSelectedDistrictInternal(adm4: adm4, seq: seq)
        .timeout(
          const Duration(seconds: 12),
          onTimeout: () {
            if (_weatherRequestSeq == seq && _weather == null) {
              _weatherUnavailable = true;
              _weatherError = 'Waktu permintaan cuaca habis. Silakan coba lagi.';
            }
          },
        )
        .whenComplete(() {
          if (_inFlightWeatherByAdm4[adm4] == f) {
            _inFlightWeatherByAdm4.remove(adm4);
          }
          if (_weatherRequestSeq == seq && _weatherLoading) {
            _weatherLoading = false;
            notifyListeners();
          }
        });
    _inFlightWeatherByAdm4[adm4] = f;
    return f;
  }

  Future<void> _fetchWeatherForSelectedDistrictInternal({
    required String adm4,
    required int seq,
  }) async {
    _weatherLoading = true;
    notifyListeners();

    try {
      final lat = _gpsPosition?.latitude ?? -5.4292;
      final lng = _gpsPosition?.longitude ?? 105.2615;

      // Jalankan Open-Meteo dan BMKG secara independen agar BMKG langsung
      // memperbarui cuaca + status kecamatan tanpa menunggu Open-Meteo selesai.
      final Future<OpenMeteoForecast?> openMeteoFuture =
          (_repo is SupabasePublicDataRepository
                  ? OpenMeteoService().fetchForecast(lat: lat, lng: lng)
                  : Future<OpenMeteoForecast?>.value(null))
              .timeout(const Duration(seconds: 6), onTimeout: () => null)
              .catchError((_) => null);

      if (adm4.trim().isEmpty) {
        final nextOpenMeteo = await openMeteoFuture;
        if (_weatherRequestSeq != seq) return;
        if (nextOpenMeteo != null) {
          _openMeteo = nextOpenMeteo;
        }
        if (_weather == null) {
          _weatherFromCache = false;
          _weatherUnavailable = true;
          _weatherError =
              'Kode wilayah ADM4 BMKG untuk ${selectedDistrict.name} belum tersedia.';
        }
        return;
      }

      final res = await _repo
          .fetchWeatherForAdm4(adm4)
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () => const WeatherFetchResult(
              isUnavailable: true,
              errorMessage: 'Permintaan prakiraan BMKG melebihi batas waktu.',
            ),
          )
          .catchError(
            (_) => const WeatherFetchResult(
              isUnavailable: true,
              errorMessage: 'Gagal menghubungi layanan BMKG.',
            ),
          );

      if (_weatherRequestSeq != seq) return;

      if (res.weather != null) {
        _weather = res.weather;
        _weatherAdm4 = adm4;
        _weatherFromCache = res.isFromCache;
        _weatherUnavailable = false;
        _weatherError = null;
        _applyWeatherToDistrict(adm4: adm4, weather: res.weather!);
      } else if (_weather == null) {
        _weatherFromCache = false;
        _weatherUnavailable = true;
        _weatherError = res.errorMessage ?? 'Data prakiraan BMKG belum tersedia.';
      } else {
        // Pertahankan data valid terakhir ketika pembaruan gagal.
        _weatherFromCache = true;
        _weatherUnavailable = false;
        _weatherError = res.errorMessage;
      }

      // Lepaskan loading cuaca segera setelah BMKG selesai agar kartu cuaca & status langsung sinkron.
      _weatherLoading = false;
      notifyListeners();

      final nextOpenMeteo = await openMeteoFuture;
      if (_weatherRequestSeq != seq) return;
      if (nextOpenMeteo != null) {
        _openMeteo = nextOpenMeteo;
        notifyListeners();
      }
    } catch (_) {
      if (_weatherRequestSeq != seq) return;
      if (_weather == null) {
        _weatherUnavailable = true;
        _weatherError = 'Gagal memuat data cuaca saat ini.';
      } else {
        _weatherFromCache = true;
      }
    } finally {
      if (_weatherRequestSeq == seq) {
        _weatherLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void>? _inFlightDistrictBatch;
  DateTime? _lastDistrictBatchAt;

  void _applyWeatherToDistrict({
    required String adm4,
    required BmkgWeather weather,
  }) {
    if (_districts.isEmpty) return;
    _districts = _districts.map((d) {
      if (d.bmkgAdm4Code == adm4) {
        return BmkgDistrictStatusResolver.applyBmkgWeather(
          d,
          weatherCode: weather.weatherCode,
          weatherDesc: weather.description,
          bmkgUpdatedAt: weather.lastUpdated,
        );
      }
      return d;
    }).toList();
    unawaited(_saveDistrictBmkgCache(_districts));
  }

  /// Pembaruan status otomatis 20 kecamatan dari BMKG dengan batching terbatas (maks 5 paralel)
  /// dan cache persisten agar status wilayah tetap tersedia saat aplikasi dibuka ulang.
  Future<void> refreshAllDistrictWeatherStatuses({bool force = false}) {
    if (_inFlightDistrictBatch != null) return _inFlightDistrictBatch!;
    if (!force &&
        _lastDistrictBatchAt != null &&
        DateTime.now().difference(_lastDistrictBatchAt!) <
            const Duration(minutes: 5)) {
      return Future.value();
    }
    final f = _refreshAllDistrictWeatherStatusesInternal(force: force)
        .timeout(const Duration(seconds: 55), onTimeout: () {})
        .whenComplete(() => _inFlightDistrictBatch = null);
    _inFlightDistrictBatch = f;
    return f;
  }

  Future<void> _refreshAllDistrictWeatherStatusesInternal({
    bool force = false,
  }) async {
    if (_districts.isEmpty) return;
    // Prioritaskan kecamatan yang sedang dipilih pengguna di urutan pertama.
    final snapshot = List<DistrictInfo>.from(_districts)
      ..sort((a, b) {
        final aSel = a.id == _selectedDistrictId ? 0 : 1;
        final bSel = b.id == _selectedDistrictId ? 0 : 1;
        return aSel.compareTo(bSel);
      });
    final updated = <String, DistrictInfo>{};

    for (var i = 0; i < snapshot.length; i += 5) {
      final chunk = snapshot.skip(i).take(5).toList();
      await Future.wait(
        chunk.map((d) async {
          if (!force && _hasFreshBmkgStatus(d, const Duration(minutes: 5))) {
            return;
          }
          final adm4 = d.bmkgAdm4Code;
          if (adm4 == null || adm4.trim().isEmpty) {
            if (!_hasFreshBmkgStatus(d, _districtBmkgCacheMaxAge)) {
              updated[d.id] = BmkgDistrictStatusResolver.applyBmkgWeather(
                d,
                bmkgFailed: true,
              );
            }
            return;
          }
          try {
            final res = await _repo
                .fetchWeatherForAdm4(adm4)
                .timeout(const Duration(seconds: 7));
            if (res.weather != null) {
              updated[d.id] = BmkgDistrictStatusResolver.applyBmkgWeather(
                d,
                weatherCode: res.weather!.weatherCode,
                weatherDesc: res.weather!.description,
                bmkgUpdatedAt: res.weather!.lastUpdated,
              );
            } else if (!_hasFreshBmkgStatus(d, _districtBmkgCacheMaxAge)) {
              updated[d.id] = BmkgDistrictStatusResolver.applyBmkgWeather(
                d,
                bmkgFailed: true,
              );
            }
          } catch (_) {
            if (!_hasFreshBmkgStatus(d, _districtBmkgCacheMaxAge)) {
              updated[d.id] = BmkgDistrictStatusResolver.applyBmkgWeather(
                d,
                bmkgFailed: true,
              );
            }
          }
        }),
      );
      if (updated.isNotEmpty) {
        _districts = _districts.map((d) => updated[d.id] ?? d).toList();
        notifyListeners();
      }
    }

    _lastDistrictBatchAt = DateTime.now();
    unawaited(_saveDistrictBmkgCache(_districts));
    notifyListeners();
  }

  bool _hasFreshBmkgStatus(DistrictInfo d, Duration maxAge) {
    if (d.statusSource != DistrictStatusSource.bmkgAuto) return false;
    final updatedAt = d.updatedAt;
    if (updatedAt == null) return false;
    return DateTime.now().difference(updatedAt) < maxAge;
  }

  Map<String, Map<String, dynamic>> _loadDistrictBmkgCacheWithPerAdm4Fallback(
    SharedPreferences prefs,
  ) {
    final map = _decodeDistrictBmkgCache(
      prefs.getString(_prefDistrictBmkgCacheKey),
    );
    for (final d in SupabasePublicDataRepository.defaultBandarLampungDistricts) {
      if (map.containsKey(d.id)) continue;
      final adm4 = d.bmkgAdm4Code;
      if (adm4 == null || adm4.isEmpty) continue;
      final raw = prefs.getString('weather_$adm4');
      if (raw == null) continue;
      try {
        final parsed = BmkgWeather.fromJson(
          Map<String, dynamic>.from(json.decode(raw) as Map),
        );
        if (DateTime.now().difference(parsed.lastUpdated) <
            _districtBmkgCacheMaxAge) {
          map[d.id] = {
            'code': parsed.weatherCode,
            'desc': parsed.description.replaceAll(' (Offline)', '').trim(),
            'updatedAt': parsed.lastUpdated.toIso8601String(),
          };
        }
      } catch (_) {}
    }
    return map;
  }

  Map<String, Map<String, dynamic>> _decodeDistrictBmkgCache(String? raw) {
    if (raw == null || raw.trim().isEmpty) return {};
    try {
      final decoded = json.decode(raw);
      if (decoded is! Map) return {};
      final out = <String, Map<String, dynamic>>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map) {
          out[entry.key.toString()] =
              Map<String, dynamic>.from(entry.value as Map);
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveDistrictBmkgCache(List<DistrictInfo> districts) async {
    try {
      final payload = <String, dynamic>{};
      for (final d in districts) {
        if (d.statusSource == DistrictStatusSource.bmkgAuto &&
            d.bmkgWeatherCode != null &&
            d.updatedAt != null) {
          payload[d.id] = {
            'code': d.bmkgWeatherCode,
            'desc': d.bmkgWeatherDesc,
            'updatedAt': d.updatedAt!.toIso8601String(),
          };
        }
      }
      if (payload.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefDistrictBmkgCacheKey, json.encode(payload));
    } catch (_) {}
  }

  List<DistrictInfo> _mergeCachedBmkgIntoDistricts(
    List<DistrictInfo> base,
    Map<String, Map<String, dynamic>> cache, {
    List<DistrictInfo> previous = const [],
  }) {
    final prevById = {for (final d in previous) d.id: d};
    return base.map((d) {
      if (d.floodLevel == DistrictFloodLevel.bahaya ||
          d.floodLevel == DistrictFloodLevel.siaga) {
        return d.copyWith(statusSource: DistrictStatusSource.adminManual);
      }
      final prev = prevById[d.id];
      if (prev != null && _hasFreshBmkgStatus(prev, _districtBmkgCacheMaxAge)) {
        return BmkgDistrictStatusResolver.applyBmkgWeather(
          d,
          weatherCode: prev.bmkgWeatherCode,
          weatherDesc: prev.bmkgWeatherDesc,
          bmkgUpdatedAt: prev.updatedAt,
        );
      }
      final cached = cache[d.id];
      if (cached != null) {
        final code = cached['code']?.toString();
        final desc = cached['desc']?.toString();
        final updatedAt =
            DateTime.tryParse(cached['updatedAt']?.toString() ?? '');
        if (code != null &&
            updatedAt != null &&
            DateTime.now().difference(updatedAt) < _districtBmkgCacheMaxAge) {
          return BmkgDistrictStatusResolver.applyBmkgWeather(
            d,
            weatherCode: code,
            weatherDesc: desc,
            bmkgUpdatedAt: updatedAt,
          );
        }
      }
      return d;
    }).toList();
  }

  void setMapLayer(MapLayerFilter layer) {
    if (_activeMapLayer == layer) return;
    _activeMapLayer = layer;
    notifyListeners();
  }

  void _recalculateShelterDistances() {
    final pos = _gpsPosition;
    if (pos == null) return;
    for (final s in _shelters) {
      s.distance = LocationService.distanceInKm(
        fromLat: pos.latitude,
        fromLng: pos.longitude,
        toLat: s.lat,
        toLng: s.lng,
      );
    }
  }

  /// Koordinat pusat 20 kecamatan Kota Bandar Lampung sebagai fallback
  /// ketika reverse geocoding Nominatim lambat atau tidak mengembalikan nama kecamatan.
  static const Map<String, (double, double)> _districtCenters = {
    '18.71.01': (-5.3836, 105.2583), // Kedaton
    '18.71.02': (-5.3881, 105.2974), // Sukarame
    '18.71.03': (-5.4105, 105.2371), // Tanjung Karang Barat
    '18.71.04': (-5.4682, 105.3186), // Panjang
    '18.71.05': (-5.4150, 105.2764), // Tanjung Karang Timur
    '18.71.06': (-5.4167, 105.2588), // Tanjung Karang Pusat
    '18.71.07': (-5.4480, 105.2687), // Teluk Betung Selatan
    '18.71.08': (-5.4418, 105.2359), // Teluk Betung Barat
    '18.71.09': (-5.4368, 105.2610), // Teluk Betung Utara
    '18.71.10': (-5.3676, 105.2422), // Rajabasa
    '18.71.11': (-5.3663, 105.2804), // Tanjung Senang
    '18.71.12': (-5.4139, 105.3105), // Sukabumi
    '18.71.13': (-5.3970, 105.2116), // Kemiling
    '18.71.14': (-5.3746, 105.2591), // Labuhan Ratu
    '18.71.15': (-5.3894, 105.2766), // Way Halim
    '18.71.16': (-5.4071, 105.2179), // Langkapura
    '18.71.17': (-5.4263, 105.2633), // Enggal
    '18.71.18': (-5.4063, 105.2886), // Kedamaian
    '18.71.19': (-5.4622, 105.2557), // Teluk Betung Timur
    '18.71.20': (-5.4441, 105.2788), // Bumi Waras
  };

  Future<String?> _resolveDistrictIdFromReverseGeocode(
    double lat,
    double lng,
  ) async {
    final districtList = _districts.isNotEmpty
        ? _districts
        : SupabasePublicDataRepository.defaultBandarLampungDistricts;

    try {
      final geo = await const ReverseGeocodingService()
          .lookup(lat: lat, lng: lng)
          .timeout(const Duration(seconds: 6));
      if (geo.success) {
        String normalize(String raw) => raw
            .toLowerCase()
            .replaceAll('kecamatan', '')
            .replaceAll('kec.', '')
            .replaceAll(RegExp(r'[^a-z0-9]'), '');

        final candidates = [
          if (geo.kecamatan.isNotEmpty) normalize(geo.kecamatan),
          if (geo.formattedAddress.isNotEmpty) normalize(geo.formattedAddress),
        ].where((s) => s.isNotEmpty).toList();

        for (final c in candidates) {
          for (final d in districtList) {
            final dn = normalize(d.name);
            if (dn.isNotEmpty && (c == dn || c.contains(dn))) {
              return d.id;
            }
          }
        }
      }
    } catch (_) {}

    // Fallback berbasis jarak terdekat ke pusat 20 kecamatan Bandar Lampung (maks 20 km).
    String? nearestId;
    var minKm = double.infinity;
    for (final entry in _districtCenters.entries) {
      final km = LocationService.distanceInKm(
        fromLat: lat,
        fromLng: lng,
        toLat: entry.value.$1,
        toLng: entry.value.$2,
      );
      if (km < minKm) {
        minKm = km;
        nearestId = entry.key;
      }
    }
    if (nearestId != null && minKm <= 20.0) {
      return nearestId;
    }
    return null;
  }
}
