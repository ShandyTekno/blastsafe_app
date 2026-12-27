// lib/features/public_data/public_data_controller.dart
// State controller tunggal untuk modul publik (Beranda, Peta, Shelter, CCTV, Cuaca).
// Memastikan angka shelter, status kecamatan, laporan publik, dan CCTV konsisten di seluruh layar.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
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
      case MapLayerFilter.cctv:
        return 'CCTV';
    }
  }
}

class PublicDataController extends ChangeNotifier {
  final PublicDataRepository _repo;

  List<DistrictInfo> _districts = [];
  String _selectedDistrictId = '18.71.05'; // Default Tanjung Karang Pusat

  List<Shelter> _shelters = [];
  List<CctvCamera> _cctvCameras = [];
  List<PublicReportItem> _publicReports = [];
  List<PublicReportItem> _activeMapReports = [];
  List<AdminNotification> _announcements = [];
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

  PublicDataController({PublicDataRepository? repository})
      : _repo = repository ?? SupabasePublicDataRepository();

  List<DistrictInfo> get districts => List.unmodifiable(_districts);
  String get selectedDistrictId => _selectedDistrictId;

  DistrictInfo get selectedDistrict {
    if (_districts.isEmpty) {
      return const DistrictInfo(
        id: '18.71.05',
        name: 'Tanjung Karang Pusat',
        bmkgAdm4Code: '18.71.05.1001',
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

  // Canonical Shelter KPIs (hanya menghitung shelter operasional terverifikasi)
  int get totalShelters => _shelters.where((s) => s.isOperational).length;
  int get availableShelters => _shelters.where((s) => s.isAvailable).length;
  int get totalShelterCapacity => _shelters
      .where((s) => s.isOperational)
      .fold<int>(0, (sum, s) => sum + s.capacity);
  int get totalShelterOccupancy => _shelters
      .where((s) => s.isOperational)
      .fold<int>(0, (sum, s) => sum + s.currentOccupancy);
  int get remainingShelterCapacity => _shelters
      .where((s) => s.isOperational)
      .fold<int>(
        0,
        (sum, s) => sum + (s.capacity - s.currentOccupancy).clamp(0, 999999),
      );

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
    notifyListeners();

    try {
      final results = await Future.wait([
        _repo.fetchDistricts(),
        _repo.fetchShelters(),
        _repo.fetchCctvCameras(),
        _repo.fetchPublicReports(),
        _repo.fetchActiveMapReports(),
        _repo.fetchAnnouncements(),
      ]).timeout(const Duration(seconds: 15));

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

    // Segera muat cuaca untuk wilayah terpilih agar Beranda tidak menunggu GPS selesai.
    unawaited(fetchWeatherForSelectedDistrict());
    unawaited(refreshGpsAndWeather());
  }

  Future<void> refreshGpsAndWeather() {
    if (_inFlightGpsWeather != null) return _inFlightGpsWeather!;
    final f = _refreshGpsAndWeatherInternal()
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
    await fetchWeatherForSelectedDistrict();
  }

  Future<void> fetchWeatherForSelectedDistrict() async {
    final adm4 = selectedDistrict.bmkgAdm4Code;
    _weatherLoading = true;
    notifyListeners();

    try {
      final lat = _gpsPosition?.latitude ?? -5.4292;
      final lng = _gpsPosition?.longitude ?? 105.2615;
      final openMeteoFuture = _repo is SupabasePublicDataRepository
          ? OpenMeteoService().fetchForecast(lat: lat, lng: lng)
          : Future<OpenMeteoForecast?>.value(null);

      if (adm4 == null || adm4.trim().isEmpty) {
        _weather = null;
        _weatherFromCache = false;
        _weatherUnavailable = true;
        _weatherError =
            'Kode wilayah ADM4 BMKG untuk ${selectedDistrict.name} belum tersedia.';
        _openMeteo = await openMeteoFuture;
        return;
      }

      final results = await Future.wait([
        _repo.fetchWeatherForAdm4(adm4),
        openMeteoFuture,
      ]);
      final res = results[0] as WeatherFetchResult;
      _openMeteo = results[1] as OpenMeteoForecast?;
      _weather = res.weather;
      _weatherFromCache = res.isFromCache;
      _weatherUnavailable = res.isUnavailable;
      _weatherError = res.errorMessage;
    } catch (_) {
      _weatherUnavailable = _weather == null;
      _weatherError = 'Gagal memuat data cuaca saat ini.';
    } finally {
      _weatherLoading = false;
      notifyListeners();
    }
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
