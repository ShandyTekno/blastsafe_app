// lib/features/public_data/public_data_controller.dart
// State controller tunggal untuk modul publik (Beranda, Peta, Shelter, CCTV, Cuaca).
// Memastikan angka shelter, status kecamatan, laporan publik, dan CCTV konsisten di seluruh layar.

import 'dart:async';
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
    if (_districts.isEmpty) {
      return const DistrictInfo(
        id: '18.71.05',
        name: 'Tanjung Karang Timur',
        bmkgAdm4Code: '18.71.05.1002',
        floodLevel: DistrictFloodLevel.unknown,
      );
    }
    return _districts.firstWhere(
      (d) => d.id == _selectedDistrictId,
      orElse: () => _districts.first,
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

    // Pulihkan kecamatan terakhir yang tersimpan agar cuaca langsung dimuat tanpa menunggu GPS.
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDistrict = prefs.getString(_prefSelectedDistrictKey);
      if (savedDistrict != null && savedDistrict.trim().isNotEmpty) {
        _selectedDistrictId = savedDistrict.trim();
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

      _districts = results[0] as List<DistrictInfo>;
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
    if (_weather == null &&
        selectedDistrict.bmkgAdm4Code != null &&
        !_weatherLoading) {
      await fetchWeatherForSelectedDistrict().timeout(
        const Duration(seconds: 10),
        onTimeout: () {},
      );
    }
    unawaited(refreshGpsAndWeather());
    unawaited(refreshAllDistrictWeatherStatuses());
  }

  Future<void> refreshGpsAndWeather() {
    if (_inFlightGpsWeather != null) return _inFlightGpsWeather!;
    final f = _refreshGpsAndWeatherInternal()
        .timeout(const Duration(seconds: 12), onTimeout: () {})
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
      }
      _recalculateShelterDistances();
    }

    if (_weather == null || _selectedDistrictId != previousDistrictId) {
      await fetchWeatherForSelectedDistrict();
    } else {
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

      // Jalankan Open-Meteo dan BMKG secara independen agar kegagalan satu API
      // tidak menghalangi hasil API lainnya.
      final Future<OpenMeteoForecast?> openMeteoFuture =
          (_repo is SupabasePublicDataRepository
                  ? OpenMeteoService().fetchForecast(lat: lat, lng: lng)
                  : Future<OpenMeteoForecast?>.value(null))
              .timeout(const Duration(seconds: 9), onTimeout: () => null)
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

      final Future<WeatherFetchResult> bmkgFuture = _repo
          .fetchWeatherForAdm4(adm4)
          .timeout(
            const Duration(seconds: 10),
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

      final results = await Future.wait<Object?>([bmkgFuture, openMeteoFuture]);
      if (_weatherRequestSeq != seq) return;

      final res = results[0] as WeatherFetchResult;
      final nextOpenMeteo = results[1] as OpenMeteoForecast?;
      if (nextOpenMeteo != null) {
        _openMeteo = nextOpenMeteo;
      }

      if (res.weather != null) {
        _weather = res.weather;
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
  }

  /// Pembaruan status otomatis 20 kecamatan dari BMKG dengan batching terbatas (maks 4 paralel)
  /// dan cache 5 menit agar tidak mengirim request berulang saat widget rebuild.
  Future<void> refreshAllDistrictWeatherStatuses({bool force = false}) {
    if (_inFlightDistrictBatch != null) return _inFlightDistrictBatch!;
    if (!force &&
        _lastDistrictBatchAt != null &&
        DateTime.now().difference(_lastDistrictBatchAt!) <
            const Duration(minutes: 5)) {
      return Future.value();
    }
    final f = _refreshAllDistrictWeatherStatusesInternal()
        .timeout(const Duration(seconds: 35), onTimeout: () {})
        .whenComplete(() => _inFlightDistrictBatch = null);
    _inFlightDistrictBatch = f;
    return f;
  }

  Future<void> _refreshAllDistrictWeatherStatusesInternal() async {
    if (_districts.isEmpty) return;
    final snapshot = List<DistrictInfo>.from(_districts);
    final updated = <String, DistrictInfo>{};

    for (var i = 0; i < snapshot.length; i += 4) {
      final chunk = snapshot.skip(i).take(4).toList();
      await Future.wait(
        chunk.map((d) async {
          final adm4 = d.bmkgAdm4Code;
          if (adm4 == null || adm4.trim().isEmpty) {
            updated[d.id] = BmkgDistrictStatusResolver.applyBmkgWeather(
              d,
              bmkgFailed: true,
            );
            return;
          }
          try {
            final res = await _repo
                .fetchWeatherForAdm4(adm4)
                .timeout(const Duration(seconds: 6));
            if (res.weather != null) {
              updated[d.id] = BmkgDistrictStatusResolver.applyBmkgWeather(
                d,
                weatherCode: res.weather!.weatherCode,
                weatherDesc: res.weather!.description,
                bmkgUpdatedAt: res.weather!.lastUpdated,
              );
            } else {
              updated[d.id] = BmkgDistrictStatusResolver.applyBmkgWeather(
                d,
                bmkgFailed: true,
              );
            }
          } catch (_) {
            updated[d.id] = BmkgDistrictStatusResolver.applyBmkgWeather(
              d,
              bmkgFailed: true,
            );
          }
        }),
      );
      _districts = _districts.map((d) => updated[d.id] ?? d).toList();
      notifyListeners();
    }

    _lastDistrictBatchAt = DateTime.now();
    notifyListeners();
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

  Future<String?> _resolveDistrictIdFromReverseGeocode(
    double lat,
    double lng,
  ) async {
    final geo = await const ReverseGeocodingService().lookup(lat: lat, lng: lng);
    if (!geo.success) return null;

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
      for (final d in _districts) {
        final dn = normalize(d.name);
        if (dn.isNotEmpty && (c == dn || c.contains(dn))) {
          return d.id;
        }
      }
    }
    return null;
  }
}
