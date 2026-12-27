// lib/core/models/blast_models.dart
// Model kanonik & enum BlastSafe 2.0 sesuai APP_REQUIREMENTS.md dan IMPLEMENTATION_PLAN.md.
// Tidak menghapus model legacy di lib/models/app_models.dart; keduanya dapat berdampingan selama migrasi.

import 'package:flutter/foundation.dart';

/// Dua role akun server + state tamu (unauthenticated, bukan role database).
enum AccessRole {
  guest,
  citizen,
  admin,
}

enum AccountStatus {
  active,
  blocked,
}

/// Level status banjir resmi per kecamatan (hanya ditetapkan Admin).
/// `unknown` wajib dibedakan dari `aman` agar ketiadaan data tidak dianggap aman.
enum DistrictFloodLevel {
  aman,
  waspada,
  siaga,
  bahaya,
  unknown;

  String get label {
    switch (this) {
      case DistrictFloodLevel.aman:
        return 'Normal';
      case DistrictFloodLevel.waspada:
        return 'Waspada';
      case DistrictFloodLevel.siaga:
        return 'Siaga';
      case DistrictFloodLevel.bahaya:
        return 'Darurat';
      case DistrictFloodLevel.unknown:
        return 'Belum Ada Informasi';
    }
  }

  static DistrictFloodLevel fromString(String? value) {
    switch (value?.toLowerCase().trim()) {
      case 'aman':
      case 'normal':
        return DistrictFloodLevel.aman;
      case 'waspada':
        return DistrictFloodLevel.waspada;
      case 'siaga':
        return DistrictFloodLevel.siaga;
      case 'bahaya':
      case 'darurat':
        return DistrictFloodLevel.bahaya;
      default:
        return DistrictFloodLevel.unknown;
    }
  }
}

/// 6 kategori resmi laporan warga sesuai desain final & APP_REQUIREMENTS.md.
enum ReportCategory {
  banjir,
  hujan,
  potensiBanjir,
  cuacaEkstrem,
  gangguanJalan,
  kondisiPulih;

  String get label {
    switch (this) {
      case ReportCategory.banjir:
        return 'Banjir';
      case ReportCategory.hujan:
        return 'Hujan';
      case ReportCategory.potensiBanjir:
        return 'Potensi Banjir';
      case ReportCategory.cuacaEkstrem:
        return 'Cuaca Ekstrem';
      case ReportCategory.gangguanJalan:
        return 'Gangguan Jalan';
      case ReportCategory.kondisiPulih:
        return 'Kondisi Pulih';
    }
  }

  String get dbValue {
    switch (this) {
      case ReportCategory.banjir:
        return 'banjir';
      case ReportCategory.hujan:
        return 'hujan';
      case ReportCategory.potensiBanjir:
        return 'potensi_banjir';
      case ReportCategory.cuacaEkstrem:
        return 'cuaca_ekstrem';
      case ReportCategory.gangguanJalan:
        return 'gangguan_jalan';
      case ReportCategory.kondisiPulih:
        return 'kondisi_pulih';
    }
  }

  static ReportCategory fromString(String? value) {
    switch (value?.toLowerCase().trim()) {
      case 'banjir':
        return ReportCategory.banjir;
      case 'hujan':
        return ReportCategory.hujan;
      case 'potensi_banjir':
      case 'potensi banjir':
        return ReportCategory.potensiBanjir;
      case 'cuaca_ekstrem':
      case 'cuaca ekstrem':
        return ReportCategory.cuacaEkstrem;
      case 'gangguan_jalan':
      case 'gangguan jalan':
        return ReportCategory.gangguanJalan;
      case 'kondisi_pulih':
      case 'kondisi pulih':
        return ReportCategory.kondisiPulih;
      default:
        return ReportCategory.banjir;
    }
  }
}

/// Dimensi 1: State publikasi laporan.
enum PublicationState {
  draft,
  uploading,
  reviewingAi,
  pendingValidation,
  pendingAdmin,
  published,
  rejected,
  removed;

  bool get isPublic => this == PublicationState.published;
}

/// Dimensi 2: Sumber publikasi laporan (tidak sama dengan verifikasi fakta).
enum PublicationSource {
  none,
  ai,
  admin,
  legacy,
}

/// Dimensi 3: Verifikasi resmi oleh Admin berdasar bukti.
enum OfficialVerification {
  unverified,
  verified,
}

/// Kondisi akses jalan pada laporan banjir / potensi banjir (Fase 14D).
enum RoadAccessStatus {
  normal,
  disrupted,
  impassable,
  unknown;

  String get label {
    switch (this) {
      case RoadAccessStatus.normal:
        return 'Normal';
      case RoadAccessStatus.disrupted:
        return 'Terganggu';
      case RoadAccessStatus.impassable:
        return 'Tidak dapat dilalui';
      case RoadAccessStatus.unknown:
        return 'Tidak diketahui';
    }
  }

  String get dbValue {
    switch (this) {
      case RoadAccessStatus.normal:
        return 'normal';
      case RoadAccessStatus.disrupted:
        return 'disrupted';
      case RoadAccessStatus.impassable:
        return 'impassable';
      case RoadAccessStatus.unknown:
        return 'unknown';
    }
  }

  bool get isDisruption =>
      this == RoadAccessStatus.disrupted ||
      this == RoadAccessStatus.impassable;

  static RoadAccessStatus fromDb(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'normal':
        return RoadAccessStatus.normal;
      case 'disrupted':
        return RoadAccessStatus.disrupted;
      case 'impassable':
        return RoadAccessStatus.impassable;
      default:
        return RoadAccessStatus.unknown;
    }
  }
}

enum RoadAccessFreshness {
  latest,
  stale,
  expired,
  resolved;

  String get label {
    switch (this) {
      case RoadAccessFreshness.latest:
        return 'Laporan terbaru';
      case RoadAccessFreshness.stale:
        return 'Belum diperbarui';
      case RoadAccessFreshness.expired:
        return 'Kedaluwarsa';
      case RoadAccessFreshness.resolved:
        return 'Selesai';
    }
  }

  static RoadAccessFreshness evaluate({
    required RoadAccessStatus status,
    required DateTime createdAt,
    DateTime? resolvedAt,
    DateTime? now,
  }) {
    if (resolvedAt != null || status == RoadAccessStatus.normal) {
      return RoadAccessFreshness.resolved;
    }
    final age = (now ?? DateTime.now()).difference(createdAt);
    if (age.inHours >= 24) return RoadAccessFreshness.expired;
    if (age.inHours >= 3) return RoadAccessFreshness.stale;
    return RoadAccessFreshness.latest;
  }
}

enum CctvStreamStatus {
  live,
  snapshot,
  offline,
  restricted,
  error,
  unsupported,
  inactive;

  String get label {
    switch (this) {
      case CctvStreamStatus.live:
        return 'LIVE';
      case CctvStreamStatus.snapshot:
        return 'Snapshot';
      case CctvStreamStatus.offline:
        return 'Offline';
      case CctvStreamStatus.restricted:
        return 'Akses Terbatas';
      case CctvStreamStatus.error:
        return 'Gangguan';
      case CctvStreamStatus.unsupported:
        return 'Buka di Browser';
      case CctvStreamStatus.inactive:
        return 'Nonaktif';
    }
  }
}

enum NotificationCategory {
  peringatan,
  kejadianSekitar,
  aktivitas;

  String get label {
    switch (this) {
      case NotificationCategory.peringatan:
        return 'Peringatan';
      case NotificationCategory.kejadianSekitar:
        return 'Kejadian Sekitar';
      case NotificationCategory.aktivitas:
        return 'Aktivitas';
    }
  }
}

@immutable
class UserSession {
  final AccessRole role;
  final String? userId;
  final String? displayName;
  final String? username;
  final String? email;
  final bool emailVerified;
  final AccountStatus accountStatus;
  final String? avatarUrl;
  final String? googleAvatarUrl;
  final String? domicileDistrictId;

  const UserSession({
    this.role = AccessRole.guest,
    this.userId,
    this.displayName,
    this.username,
    this.email,
    this.emailVerified = false,
    this.accountStatus = AccountStatus.active,
    this.avatarUrl,
    this.googleAvatarUrl,
    this.domicileDistrictId,
  });

  const UserSession.guest()
      : role = AccessRole.guest,
        userId = null,
        displayName = null,
        username = null,
        email = null,
        emailVerified = false,
        accountStatus = AccountStatus.active,
        avatarUrl = null,
        googleAvatarUrl = null,
        domicileDistrictId = null;

  bool get isGuest => role == AccessRole.guest || userId == null;
  bool get isAdmin =>
      role == AccessRole.admin && accountStatus == AccountStatus.active;
  bool get isBlocked => accountStatus == AccountStatus.blocked;

  /// Syarat interaksi forum & buat laporan: aktif + email terverifikasi.
  bool get canPerformCitizenActions =>
      !isGuest && !isBlocked && emailVerified;

  UserSession copyWith({
    AccessRole? role,
    String? userId,
    String? displayName,
    String? username,
    String? email,
    bool? emailVerified,
    AccountStatus? accountStatus,
    String? avatarUrl,
    String? googleAvatarUrl,
    String? domicileDistrictId,
  }) {
    return UserSession(
      role: role ?? this.role,
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      email: email ?? this.email,
      emailVerified: emailVerified ?? this.emailVerified,
      accountStatus: accountStatus ?? this.accountStatus,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      googleAvatarUrl: googleAvatarUrl ?? this.googleAvatarUrl,
      domicileDistrictId: domicileDistrictId ?? this.domicileDistrictId,
    );
  }
}

enum DistrictStatusSource {
  adminManual,
  bmkgAuto,
  unavailable;

  String get label {
    switch (this) {
      case DistrictStatusSource.adminManual:
        return 'Ditetapkan Admin';
      case DistrictStatusSource.bmkgAuto:
        return 'Otomatis · BMKG';
      case DistrictStatusSource.unavailable:
        return 'Data Tidak Tersedia';
    }
  }
}

class BmkgDistrictStatusResolver {
  const BmkgDistrictStatusResolver._();

  /// Pemetaan kode cuaca resmi BMKG -> status kewaspadaan otomatis.
  /// Normal bukan jaminan bebas banjir; hanya indikator kewaspadaan cuaca.
  static DistrictFloodLevel levelFromBmkgCode(
    String? rawCode, {
    bool hasActiveWarning = false,
  }) {
    if (hasActiveWarning) return DistrictFloodLevel.waspada;
    final code = rawCode?.trim();
    if (code == null || code.isEmpty) return DistrictFloodLevel.unknown;
    switch (code) {
      case '0':
      case '1':
      case '2':
      case '3':
      case '4':
      case '5':
      case '10':
      case '45':
        return DistrictFloodLevel.aman;
      case '17':
      case '60':
      case '61':
      case '63':
      case '65':
      case '95':
      case '96':
      case '99':
        return DistrictFloodLevel.waspada;
      default:
        return DistrictFloodLevel.unknown;
    }
  }

  /// Prioritas tunggal:
  /// 1. Darurat (Admin)
  /// 2. Siaga (Admin)
  /// 3. Waspada (BMKG / Peringatan Dini)
  /// 4. Normal (BMKG)
  /// 5. Belum Ada Informasi
  static DistrictInfo applyBmkgWeather(
    DistrictInfo base, {
    String? weatherCode,
    String? weatherDesc,
    bool hasActiveWarning = false,
    DateTime? bmkgUpdatedAt,
    bool bmkgFailed = false,
  }) {
    final isManualPriority = base.floodLevel == DistrictFloodLevel.bahaya ||
        base.floodLevel == DistrictFloodLevel.siaga;
    if (isManualPriority) {
      return base.copyWith(
        statusSource: DistrictStatusSource.adminManual,
        bmkgWeatherCode: weatherCode ?? base.bmkgWeatherCode,
        bmkgWeatherDesc: weatherDesc ?? base.bmkgWeatherDesc,
      );
    }

    if (bmkgFailed) {
      return base.copyWith(
        floodLevel: DistrictFloodLevel.unknown,
        statusSource: DistrictStatusSource.unavailable,
        statusNote: 'Data prakiraan BMKG gagal dimuat atau kedaluwarsa.',
      );
    }

    final autoLevel = levelFromBmkgCode(
      weatherCode,
      hasActiveWarning: hasActiveWarning,
    );
    if (autoLevel == DistrictFloodLevel.unknown) {
      return base.copyWith(
        floodLevel: DistrictFloodLevel.unknown,
        statusSource: DistrictStatusSource.unavailable,
        bmkgWeatherCode: weatherCode,
        bmkgWeatherDesc: weatherDesc,
      );
    }

    return base.copyWith(
      floodLevel: autoLevel,
      statusSource: DistrictStatusSource.bmkgAuto,
      bmkgWeatherCode: weatherCode,
      bmkgWeatherDesc: weatherDesc,
      updatedAt: bmkgUpdatedAt ?? base.updatedAt,
      statusNote: hasActiveWarning
          ? 'Peringatan dini BMKG aktif ($weatherDesc)'
          : (weatherDesc != null && weatherDesc.isNotEmpty
              ? 'Prakiraan BMKG: $weatherDesc (kode $weatherCode)'
              : base.statusNote),
    );
  }
}

@immutable
class DistrictInfo {
  final String id;
  final String name;
  final String city;
  final String? bmkgAdm4Code;
  final DistrictFloodLevel floodLevel;
  final DistrictStatusSource statusSource;
  final String? bmkgWeatherCode;
  final String? bmkgWeatherDesc;
  final String? statusNote;
  final String? updatedByName;
  final DateTime? updatedAt;

  const DistrictInfo({
    required this.id,
    required this.name,
    this.city = 'Bandar Lampung',
    this.bmkgAdm4Code,
    this.floodLevel = DistrictFloodLevel.unknown,
    this.statusSource = DistrictStatusSource.unavailable,
    this.bmkgWeatherCode,
    this.bmkgWeatherDesc,
    this.statusNote,
    this.updatedByName,
    this.updatedAt,
  });

  bool get isManualOverride =>
      statusSource == DistrictStatusSource.adminManual ||
      floodLevel == DistrictFloodLevel.siaga ||
      floodLevel == DistrictFloodLevel.bahaya;

  bool get manualNeedsReview =>
      isManualOverride &&
      updatedAt != null &&
      DateTime.now().difference(updatedAt!).inHours >= 24;

  DistrictInfo copyWith({
    DistrictFloodLevel? floodLevel,
    DistrictStatusSource? statusSource,
    String? bmkgWeatherCode,
    String? bmkgWeatherDesc,
    String? statusNote,
    String? updatedByName,
    DateTime? updatedAt,
  }) {
    return DistrictInfo(
      id: id,
      name: name,
      city: city,
      bmkgAdm4Code: bmkgAdm4Code,
      floodLevel: floodLevel ?? this.floodLevel,
      statusSource: statusSource ?? this.statusSource,
      bmkgWeatherCode: bmkgWeatherCode ?? this.bmkgWeatherCode,
      bmkgWeatherDesc: bmkgWeatherDesc ?? this.bmkgWeatherDesc,
      statusNote: statusNote ?? this.statusNote,
      updatedByName: updatedByName ?? this.updatedByName,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

@immutable
class CctvCamera {
  final String id;
  final String name;
  final String districtId;
  final String address;
  final double lat;
  final double lng;
  final String? streamUrl;
  final String? officialPortalUrl;
  final String providerName;
  final String streamType; // hls | mjpeg | external
  final bool isActive;
  final CctvStreamStatus healthStatus;
  final DateTime? lastCheckedAt;

  const CctvCamera({
    required this.id,
    required this.name,
    required this.districtId,
    required this.address,
    required this.lat,
    required this.lng,
    this.streamUrl,
    this.officialPortalUrl,
    required this.providerName,
    this.streamType = 'external',
    this.isActive = true,
    this.healthStatus = CctvStreamStatus.offline,
    this.lastCheckedAt,
  });
}

enum FloodProneZoneStatus {
  riwayatRawanBanjir,
  banjirAktifTerkonfirmasi,
  surutTerkendali;

  String get label {
    switch (this) {
      case FloodProneZoneStatus.riwayatRawanBanjir:
        return 'Riwayat Rawan Banjir';
      case FloodProneZoneStatus.banjirAktifTerkonfirmasi:
        return 'Banjir Aktif Terkonfirmasi';
      case FloodProneZoneStatus.surutTerkendali:
        return 'Surut / Terkendali';
    }
  }
}

@immutable
class FloodProneZone {
  final String id;
  final String name;
  final String locationDetail;
  final String districtName;
  final String historySummary;
  final DateTime incidentDate;
  final String sourceName;
  final String sourceUrl;
  final double lat;
  final double lng;
  final bool hasApproximateCoordinates;
  final FloodProneZoneStatus status;
  final String verificationStatus;

  const FloodProneZone({
    required this.id,
    required this.name,
    required this.locationDetail,
    required this.districtName,
    required this.historySummary,
    required this.incidentDate,
    required this.sourceName,
    required this.sourceUrl,
    required this.lat,
    required this.lng,
    this.hasApproximateCoordinates = true,
    this.status = FloodProneZoneStatus.riwayatRawanBanjir,
    this.verificationStatus = 'Terverifikasi Sumber Berita',
  });

  FloodProneZone copyWith({
    FloodProneZoneStatus? status,
    String? verificationStatus,
  }) {
    return FloodProneZone(
      id: id,
      name: name,
      locationDetail: locationDetail,
      districtName: districtName,
      historySummary: historySummary,
      incidentDate: incidentDate,
      sourceName: sourceName,
      sourceUrl: sourceUrl,
      lat: lat,
      lng: lng,
      hasApproximateCoordinates: hasApproximateCoordinates,
      status: status ?? this.status,
      verificationStatus: verificationStatus ?? this.verificationStatus,
    );
  }
}
