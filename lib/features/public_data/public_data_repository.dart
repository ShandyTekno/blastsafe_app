// lib/features/public_data/public_data_repository.dart
// Sumber data kanonik publik untuk Beranda, Peta, Shelter, CCTV, Cuaca, dan Laporan Publik.
// Memisahkan kontrak repository agar unit/widget test dapat memakai mock secara eksplisit.

import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/configuration/app_config.dart';
import '../../core/models/blast_models.dart';
import '../../models/app_models.dart';
import '../../services/bmkg_service.dart';
import '../../services/database_service.dart';
import '../../services/location_service.dart';

class PublicReportItem {
  final String id;
  final String description;
  final String location;
  final DateTime createdAt;
  final String reporterName;
  final String? reporterUsername;
  final String? reporterAvatarUrl;
  final ReportCategory category;
  final PublicationState publicationState;
  final PublicationSource publicationSource;
  final OfficialVerification officialVerification;
  final String? mediaUrl;
  final bool isVideo;
  final double? lat;
  final double? lng;
  final String? districtId;
  final RoadAccessStatus roadAccessStatus;
  final DateTime? roadAccessResolvedAt;

  const PublicReportItem({
    required this.id,
    required this.description,
    required this.location,
    required this.createdAt,
    required this.reporterName,
    this.reporterUsername,
    this.reporterAvatarUrl,
    this.category = ReportCategory.banjir,
    this.publicationState = PublicationState.published,
    this.publicationSource = PublicationSource.legacy,
    this.officialVerification = OfficialVerification.unverified,
    this.mediaUrl,
    this.isVideo = false,
    this.lat,
    this.lng,
    this.districtId,
    this.roadAccessStatus = RoadAccessStatus.unknown,
    this.roadAccessResolvedAt,
  });

  bool get isPublic => publicationState.isPublic;

  bool get isActiveRoadDisruption {
    if (!isPublic || !roadAccessStatus.isDisruption) return false;
    if (roadAccessResolvedAt != null) return false;
    return DateTime.now().difference(createdAt).inHours < 24;
  }

  RoadAccessFreshness get roadAccessFreshness => RoadAccessFreshness.evaluate(
        status: roadAccessStatus,
        createdAt: createdAt,
        resolvedAt: roadAccessResolvedAt,
      );

  bool get isWeatherObservation =>
      category == ReportCategory.hujan ||
      category == ReportCategory.cuacaEkstrem;

  /// Laporan banjir dan hujan hanya tampil di peta aktif selama 24 jam.
  bool get isTimeLimitedMapCategory =>
      category == ReportCategory.banjir || category == ReportCategory.hujan;

  bool isExpiredForActiveMap({DateTime? now}) {
    if (!isTimeLimitedMapCategory) return false;
    final ref = now ?? DateTime.now();
    return ref.difference(createdAt).inHours >= 24;
  }

  bool isStaleWeather({DateTime? now}) {
    if (!isWeatherObservation) return false;
    final ref = now ?? DateTime.now();
    return ref.difference(createdAt).inHours >=
        AppConfig.staleWeatherReportHours;
  }

  factory PublicReportItem.fromLegacy(WargaReport r) {
    final coords = _extractCoords(r.location);
    final lower = r.description.toLowerCase();
    ReportCategory cat = ReportCategory.banjir;
    if (lower.contains('hujan') && lower.contains('deras')) {
      cat = ReportCategory.cuacaEkstrem;
    } else if (lower.contains('hujan')) {
      cat = ReportCategory.hujan;
    } else if (lower.contains('jalan') || lower.contains('macet')) {
      cat = ReportCategory.gangguanJalan;
    } else if (lower.contains('surut') || lower.contains('pulih')) {
      cat = ReportCategory.kondisiPulih;
    }

    return PublicReportItem(
      id: r.id,
      description: r.description,
      location: r.location,
      createdAt: r.time,
      reporterName: r.reporterName,
      category: cat,
      publicationState: PublicationState.published,
      publicationSource: PublicationSource.legacy,
      officialVerification: r.isVerified
          ? OfficialVerification.verified
          : OfficialVerification.unverified,
      mediaUrl: r.imagePath,
      lat: coords?.$1,
      lng: coords?.$2,
    );
  }

  static (double, double)? _extractCoords(String text) {
    final reg = RegExp(r'(-?\d+\.\d+)\s*,\s*(?:Lng:\s*)?(-?\d+\.\d+)');
    final match = reg.firstMatch(text);
    if (match == null) return null;
    final lat = double.tryParse(match.group(1) ?? '');
    final lng = double.tryParse(match.group(2) ?? '');
    if (lat == null || lng == null) return null;
    return (lat, lng);
  }
}

class WeatherFetchResult {
  final BmkgWeather? weather;
  final bool isFromCache;
  final bool isUnavailable;
  final String? errorMessage;

  const WeatherFetchResult({
    this.weather,
    this.isFromCache = false,
    this.isUnavailable = false,
    this.errorMessage,
  });
}

class GpsLocationResult {
  final Position? position;
  final bool permissionDenied;
  final bool serviceDisabled;

  const GpsLocationResult({
    this.position,
    this.permissionDenied = false,
    this.serviceDisabled = false,
  });
}

abstract class PublicDataRepository {
  Future<List<DistrictInfo>> fetchDistricts();
  Future<List<Shelter>> fetchShelters();
  Future<List<CctvCamera>> fetchCctvCameras();
  Future<List<PublicReportItem>> fetchPublicReports();
  Future<List<PublicReportItem>> fetchActiveMapReports();
  Future<List<AdminNotification>> fetchAnnouncements();
  Future<WeatherFetchResult> fetchWeatherForAdm4(String adm4Code);
  Future<GpsLocationResult> fetchCurrentGps();
}

class SupabasePublicDataRepository implements PublicDataRepository {
  final DatabaseService _db;
  final BmkgService _bmkg;

  SupabasePublicDataRepository({
    DatabaseService? db,
    BmkgService? bmkg,
  })  : _db = db ?? DatabaseService(),
        _bmkg = bmkg ?? BmkgService();

  SupabaseClient get _client => Supabase.instance.client;

  /// Daftar 20 kecamatan Kota Bandar Lampung sesuai Kode Wilayah Kemendagri 18.71
  /// beserta kode ADM4 kelurahan resmi BMKG dan koordinat pusat yang telah diverifikasi
  /// langsung terhadap API terbuka BMKG (`api.bmkg.go.id/publik/prakiraan-cuaca`).
  /// Status banjir selalu default `DistrictFloodLevel.unknown` agar tidak memalsukan status Aman.
  static const List<DistrictInfo> defaultBandarLampungDistricts = [
    DistrictInfo(id: '18.71.01', name: 'Kedaton', bmkgAdm4Code: '18.71.01.1003'),
    DistrictInfo(id: '18.71.02', name: 'Sukarame', bmkgAdm4Code: '18.71.02.1003'),
    DistrictInfo(id: '18.71.03', name: 'Tanjung Karang Barat', bmkgAdm4Code: '18.71.03.1001'),
    DistrictInfo(id: '18.71.04', name: 'Panjang', bmkgAdm4Code: '18.71.04.1001'),
    DistrictInfo(id: '18.71.05', name: 'Tanjung Karang Timur', bmkgAdm4Code: '18.71.05.1002'),
    DistrictInfo(id: '18.71.06', name: 'Tanjung Karang Pusat', bmkgAdm4Code: '18.71.06.1001'),
    DistrictInfo(id: '18.71.07', name: 'Teluk Betung Selatan', bmkgAdm4Code: '18.71.07.1001'),
    DistrictInfo(id: '18.71.08', name: 'Teluk Betung Barat', bmkgAdm4Code: '18.71.08.1005'),
    DistrictInfo(id: '18.71.09', name: 'Teluk Betung Utara', bmkgAdm4Code: '18.71.09.1001'),
    DistrictInfo(id: '18.71.10', name: 'Rajabasa', bmkgAdm4Code: '18.71.10.1001'),
    DistrictInfo(id: '18.71.11', name: 'Tanjung Senang', bmkgAdm4Code: '18.71.11.1001'),
    DistrictInfo(id: '18.71.12', name: 'Sukabumi', bmkgAdm4Code: '18.71.12.1002'),
    DistrictInfo(id: '18.71.13', name: 'Kemiling', bmkgAdm4Code: '18.71.13.1001'),
    DistrictInfo(id: '18.71.14', name: 'Labuhan Ratu', bmkgAdm4Code: '18.71.14.1001'),
    DistrictInfo(id: '18.71.15', name: 'Way Halim', bmkgAdm4Code: '18.71.15.1001'),
    DistrictInfo(id: '18.71.16', name: 'Langkapura', bmkgAdm4Code: '18.71.16.1001'),
    DistrictInfo(id: '18.71.17', name: 'Enggal', bmkgAdm4Code: '18.71.17.1001'),
    DistrictInfo(id: '18.71.18', name: 'Kedamaian', bmkgAdm4Code: '18.71.18.1001'),
    DistrictInfo(id: '18.71.19', name: 'Teluk Betung Timur', bmkgAdm4Code: '18.71.19.1001'),
    DistrictInfo(id: '18.71.20', name: 'Bumi Waras', bmkgAdm4Code: '18.71.20.1001'),
  ];

  @override
  Future<List<DistrictInfo>> fetchDistricts() async {
    final baseList = List<DistrictInfo>.from(defaultBandarLampungDistricts);
    try {
      final statusRows = await _client
          .from('district_statuses')
          .select('district_id, level, note, updated_at');
      final byId = <String, Map<String, dynamic>>{};
      for (final row in (statusRows as List)) {
        final id = row['district_id']?.toString();
        if (id != null) byId[id] = Map<String, dynamic>.from(row as Map);
      }

      if (byId.isNotEmpty) {
        return baseList.map((d) {
          final row = byId[d.id];
          if (row == null) return d;
          final level =
              DistrictFloodLevel.fromString(row['level']?.toString());
          // Hanya status Siaga & Darurat (bahaya) yang merupakan override manual Admin;
          // status Normal/Waspada disinkronkan otomatis dari BMKG agar tidak menampilkan data lama.
          final isManualOverride = level == DistrictFloodLevel.bahaya ||
              level == DistrictFloodLevel.siaga;
          if (!isManualOverride) return d;
          return d.copyWith(
            floodLevel: level,
            statusSource: DistrictStatusSource.adminManual,
            statusNote: row['note']?.toString(),
            updatedAt: DateTime.tryParse(row['updated_at']?.toString() ?? ''),
          );
        }).toList();
      }
    } catch (_) {
      // Tabel district_statuses belum dimigrasikan; fallback ke app_status global jika ada.
    }

    try {
      final globalStatus = await _db.getAppStatus();
      if (globalStatus != null) {
        final level =
            DistrictFloodLevel.fromString(globalStatus['status']?.toString());
        final isManualOverride = level == DistrictFloodLevel.bahaya ||
            level == DistrictFloodLevel.siaga;
        if (isManualOverride) {
          final note = globalStatus['message']?.toString();
          final updatedAt =
              DateTime.tryParse(globalStatus['updated_at']?.toString() ?? '');
          return baseList
              .map(
                (d) => d.copyWith(
                  floodLevel: level,
                  statusSource: DistrictStatusSource.adminManual,
                  statusNote: note,
                  updatedAt: updatedAt,
                ),
              )
              .toList();
        }
      }
    } catch (_) {}

    return baseList;
  }

  @override
  Future<List<Shelter>> fetchShelters() async {
    try {
      final list = await _db.getShelters();
      if (list.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'cached_shelters',
          json.encode(list.map((s) => s.toJson()).toList()),
        );
        return list;
      }
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('cached_shelters');
      if (cached != null) {
        final decoded = json.decode(cached) as List<dynamic>;
        return decoded
            .map((e) => Shelter.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {}

    return [];
  }

  @override
  Future<List<CctvCamera>> fetchCctvCameras() async {
    try {
      final res = await _client
          .from('cctv_cameras')
          .select()
          .eq('is_active', true)
          .order('name', ascending: true);

      return (res as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        return CctvCamera(
          id: m['id']?.toString() ?? '',
          name: m['name']?.toString() ?? 'Kamera Publik',
          districtId: m['district_id']?.toString() ?? '',
          address: m['address']?.toString() ?? '',
          lat: double.tryParse(m['lat']?.toString() ?? '0') ?? 0,
          lng: double.tryParse(m['lng']?.toString() ?? '0') ?? 0,
          streamUrl: m['stream_url']?.toString(),
          officialPortalUrl: m['official_portal_url']?.toString(),
          providerName: m['provider_name']?.toString() ?? 'Penyedia Resmi',
          streamType: m['stream_type']?.toString() ?? 'external',
          isActive: m['is_active'] == true,
          healthStatus: _parseCctvStatus(m['health_status']?.toString()),
          lastCheckedAt:
              DateTime.tryParse(m['last_checked_at']?.toString() ?? ''),
        );
      }).toList();
    } catch (_) {
      // Tabel cctv_cameras belum dimigrasikan atau kosong — jujur kembalikan kosong.
      return [];
    }
  }

  CctvStreamStatus _parseCctvStatus(String? val) {
    switch (val?.toLowerCase()) {
      case 'live':
        return CctvStreamStatus.live;
      case 'snapshot':
        return CctvStreamStatus.snapshot;
      case 'unsupported':
        return CctvStreamStatus.unsupported;
      case 'restricted':
        return CctvStreamStatus.restricted;
      case 'error':
        return CctvStreamStatus.error;
      case 'inactive':
        return CctvStreamStatus.inactive;
      default:
        return CctvStreamStatus.offline;
    }
  }

  static final Map<String, ({String url, DateTime expiresAt})> _signedUrlCache =
      {};

  /// Bersihkan cache signed URL privat (wajib dipanggil saat logout).
  static void clearSignedUrlCache() {
    _signedUrlCache.clear();
  }

  Future<String?> _resolveSignedUrl(String? rawKey) async {
    if (rawKey == null || rawKey.isEmpty) return null;
    if (rawKey.startsWith('http')) return rawKey;
    final cached = _signedUrlCache[rawKey];
    // Pastikan URL tidak pernah dipakai mendekati/melampaui waktu kedaluwarsa (TTL cache 30 mnt utk signed URL 60 mnt).
    if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
      return cached.url;
    }
    _signedUrlCache.remove(rawKey);
    try {
      final url = await _client.storage
          .from('report_media_private')
          .createSignedUrl(rawKey, 3600)
          .timeout(const Duration(seconds: 6));
      _signedUrlCache[rawKey] = (
        url: url,
        expiresAt: DateTime.now().add(const Duration(minutes: 30)),
      );
      return url;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<PublicReportItem>> fetchPublicReports() async {
    final result = <PublicReportItem>[];
    try {
      final rows = await _client
          .rpc('get_public_reports', params: {'p_limit': 60})
          .timeout(const Duration(seconds: 10));
      final list = (rows as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final mediaUrls = await Future.wait(
        list.map((m) => _resolveSignedUrl(m['media_object_key']?.toString())),
      );
      for (var i = 0; i < list.length; i++) {
        final m = list[i];
        result.add(
          PublicReportItem(
            id: m['report_id'].toString(),
            description: m['description']?.toString() ?? '',
            location: m['location_label']?.toString() ?? 'Bandar Lampung',
            createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ??
                DateTime.now(),
            reporterName: m['author_name']?.toString() ?? 'Warga',
            reporterUsername: m['author_username']?.toString(),
            reporterAvatarUrl: m['author_avatar_url']?.toString(),
            category: ReportCategory.fromString(m['category']?.toString()),
            publicationState: PublicationState.published,
            publicationSource: switch (m['publication_source']?.toString()) {
              'ai' => PublicationSource.ai,
              'admin' => PublicationSource.admin,
              _ => PublicationSource.none,
            },
            officialVerification:
                m['official_verification']?.toString() == 'verified'
                    ? OfficialVerification.verified
                    : OfficialVerification.unverified,
            mediaUrl: mediaUrls[i],
            isVideo: m['is_video'] == true,
            lat: (m['incident_lat'] as num?)?.toDouble(),
            lng: (m['incident_lng'] as num?)?.toDouble(),
            districtId: m['district_id']?.toString(),
            roadAccessStatus:
                RoadAccessStatus.fromDb(m['road_access_status']?.toString()),
            roadAccessResolvedAt: DateTime.tryParse(
              m['road_access_resolved_at']?.toString() ?? '',
            ),
          ),
        );
      }
    } catch (_) {}

    final existingIds = result.map((e) => e.id).toSet();
    final reports = await _db.getReports();
    for (final r in reports) {
      final item = PublicReportItem.fromLegacy(r);
      if (item.isPublic && !existingIds.contains(item.id)) {
        result.add(item);
      }
    }
    return result;
  }

  @override
  Future<List<PublicReportItem>> fetchActiveMapReports() async {
    final result = <PublicReportItem>[];
    var rpcSucceeded = false;
    try {
      final rows = await _client
          .rpc('get_active_map_reports', params: {'p_limit': 100})
          .timeout(const Duration(seconds: 10));
      rpcSucceeded = true;
      final list = (rows as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final mediaUrls = await Future.wait(
        list.map((m) => _resolveSignedUrl(m['media_object_key']?.toString())),
      );
      for (var i = 0; i < list.length; i++) {
        final m = list[i];
        result.add(
          PublicReportItem(
            id: m['report_id'].toString(),
            description: m['description']?.toString() ?? '',
            location: m['location_label']?.toString() ?? 'Bandar Lampung',
            createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ??
                DateTime.now(),
            reporterName: m['author_name']?.toString() ?? 'Warga',
            reporterUsername: m['author_username']?.toString(),
            reporterAvatarUrl: m['author_avatar_url']?.toString(),
            category: ReportCategory.fromString(m['category']?.toString()),
            publicationState: PublicationState.published,
            publicationSource: switch (m['publication_source']?.toString()) {
              'ai' => PublicationSource.ai,
              'admin' => PublicationSource.admin,
              _ => PublicationSource.none,
            },
            officialVerification:
                m['official_verification']?.toString() == 'verified'
                    ? OfficialVerification.verified
                    : OfficialVerification.unverified,
            mediaUrl: mediaUrls[i],
            isVideo: m['is_video'] == true,
            lat: (m['incident_lat'] as num?)?.toDouble(),
            lng: (m['incident_lng'] as num?)?.toDouble(),
            districtId: m['district_id']?.toString(),
            roadAccessStatus:
                RoadAccessStatus.fromDb(m['road_access_status']?.toString()),
            roadAccessResolvedAt: DateTime.tryParse(
              m['road_access_resolved_at']?.toString() ?? '',
            ),
          ),
        );
      }
    } catch (_) {
      // Fallback aman sebelum Migrasi 010 diterapkan di Cloud.
      if (!rpcSucceeded) {
        final all = await fetchPublicReports();
        return all.where((r) => !r.isExpiredForActiveMap()).toList();
      }
    }

    // Gabungkan laporan legacy yang masih aktif (<24 jam utk banjir/hujan) agar kompatibel.
    final existingIds = result.map((e) => e.id).toSet();
    final legacyReports = await _db.getReports();
    for (final r in legacyReports) {
      final item = PublicReportItem.fromLegacy(r);
      if (item.isPublic &&
          !existingIds.contains(item.id) &&
          !item.isExpiredForActiveMap()) {
        result.add(item);
      }
    }
    return result;
  }

  @override
  Future<List<AdminNotification>> fetchAnnouncements() async {
    try {
      final rows = await _client
          .from('notifications')
          .select('id, title, body, priority, created_at')
          .eq('is_public_broadcast', true)
          .order('created_at', ascending: false)
          .limit(20);
      final broadcasts = (rows as List)
          .whereType<Map<String, dynamic>>()
          .map(
            (m) => AdminNotification(
              id: m['id']?.toString() ?? '',
              title: m['title']?.toString() ?? '',
              message: m['body']?.toString() ?? '',
              time: DateTime.tryParse(m['created_at']?.toString() ?? '') ??
                  DateTime.now(),
              priority: m['priority']?.toString() ?? 'normal',
            ),
          )
          .where((n) => n.title.isNotEmpty)
          .toList();
      if (broadcasts.isNotEmpty) {
        return broadcasts;
      }
    } catch (_) {
      // Fallback ke tabel notifikasi legacy jika query notifications gagal
    }
    return _db.getNotifications();
  }

  @override
  Future<WeatherFetchResult> fetchWeatherForAdm4(String adm4Code) async {
    try {
      final w = await _bmkg.fetchWeather(adm4Code, true);
      final isUnavailable = w.description.toLowerCase().contains('tidak ada jaringan');
      final isCache = w.description.toLowerCase().contains('(offline)');
      if (isUnavailable) {
        return const WeatherFetchResult(
          isUnavailable: true,
          errorMessage: 'Data prakiraan BMKG tidak tersedia saat offline.',
        );
      }
      return WeatherFetchResult(
        weather: w,
        isFromCache: isCache,
      );
    } catch (_) {
      return const WeatherFetchResult(
        isUnavailable: true,
        errorMessage: 'Gagal mengambil data cuaca BMKG.',
      );
    }
  }

  @override
  Future<GpsLocationResult> fetchCurrentGps() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        return const GpsLocationResult(serviceDisabled: true);
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return const GpsLocationResult(permissionDenied: true);
      }
      Position? pos;
      try {
        pos = await LocationService.getCurrentPosition()
            .timeout(const Duration(seconds: 10));
      } catch (_) {}
      pos ??= await Geolocator.getLastKnownPosition();
      return GpsLocationResult(position: pos);
    } catch (_) {
      return const GpsLocationResult(permissionDenied: true);
    }
  }
}
