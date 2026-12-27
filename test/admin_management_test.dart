// test/admin_management_test.dart
// Pengujian Fase 6 (ADM-01 s/d ADM-05): Dashboard kanonik, Monitoring Wilayah,
// Shelter CRUD + proteksi okupansi, CCTV validasi & probe jujur, Manajemen User, & Keamanan Admin.

import 'dart:io';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/admin/dashboard/admin_dashboard_screen.dart';
import 'package:blastsafe/features/admin/management/admin_management_controller.dart';
import 'package:blastsafe/features/admin/management/admin_management_models.dart';
import 'package:blastsafe/features/admin/management/admin_management_repository.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_controller.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_repository.dart';
import 'package:blastsafe/features/admin/settings/admin_profile_screen.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/moderation_status/moderation_models.dart';
import 'package:blastsafe/features/public_data/public_data_controller.dart';
import 'package:blastsafe/features/public_data/public_data_repository.dart';
import 'package:blastsafe/models/app_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAuthRepo implements AuthRepository {
  @override
  Future<bool> checkUsernameAvailability(String username) async => true;

  UserSession _session;
  _MockAuthRepo(this._session);

  @override
  Future<UserSession> restoreSession() async => _session;
  @override
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> resendVerificationEmail(String email) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> updatePassword(String newPassword) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> signInWithGoogle() async =>
      AuthResult.fail('Belum dikonfigurasi');
  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async =>
      AuthResult.fail('Belum dikonfigurasi');
  @override
  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async =>
      AuthResult.fail('Belum dikonfigurasi');
  @override
  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  }) async {
    _session = _session.copyWith(
      displayName: displayName,
      username: username,
    );
    return AuthResult.ok(_session);
  }

  @override
  Future<void> signOut() async {
    _session = const UserSession.guest();
  }
}

class _MockPublicRepo implements PublicDataRepository {
  @override
  Future<List<PublicReportItem>> fetchActiveMapReports() async => [];

  List<DistrictInfo> districtsData = [
    const DistrictInfo(
      id: '18.71.05',
      name: 'Tanjung Karang Pusat',
      floodLevel: DistrictFloodLevel.aman,
    ),
    const DistrictInfo(
      id: '18.71.06',
      name: 'Way Halim',
      floodLevel: DistrictFloodLevel.waspada,
    ),
  ];

  List<Shelter> sheltersData = [
    Shelter(
      id: 'shl_1',
      name: 'GOR Saburai',
      address: 'Jl. Sriwijaya',
      capacity: 150,
      currentOccupancy: 40,
      type: 'GOR',
      lat: -5.42,
      lng: 105.26,
      phone: '0721-111',
    ),
    Shelter(
      id: 'shl_2',
      name: 'Posko Kosong',
      address: 'Jl. Pramuka',
      capacity: 80,
      currentOccupancy: 0,
      type: 'Posko',
      lat: -5.41,
      lng: 105.25,
      phone: '0721-222',
    ),
  ];

  List<CctvCamera> cctvsData = [
    const CctvCamera(
      id: 'cctv_1',
      name: 'Simpang Pahoman',
      districtId: '18.71.05',
      address: 'Jl. Way Lubuk',
      lat: -5.43,
      lng: 105.27,
      providerName: 'Diskominfo',
      streamType: 'external',
      isActive: false,
      healthStatus: CctvStreamStatus.inactive,
    ),
  ];

  @override
  Future<List<DistrictInfo>> fetchDistricts() async => List.from(districtsData);
  @override
  Future<List<Shelter>> fetchShelters() async => List.from(sheltersData);
  @override
  Future<List<CctvCamera>> fetchCctvCameras() async => List.from(cctvsData);
  @override
  Future<List<PublicReportItem>> fetchPublicReports() async => const [];
  @override
  Future<List<AdminNotification>> fetchAnnouncements() async => const [];
  @override
  Future<WeatherFetchResult> fetchWeatherForAdm4(String adm4Code) async =>
      const WeatherFetchResult(isUnavailable: true);
  @override
  Future<GpsLocationResult> fetchCurrentGps() async =>
      const GpsLocationResult(permissionDenied: true);
}

class _MockModRepo implements AdminModerationRepository {
  @override
  Future<List<ModerationQueueItem>> fetchModerationQueue() async => const [];
  @override
  Future<List<ReportedCommentItem>> fetchReportedComments() async => const [];
  @override
  Future<List<ModerationActionRecord>> fetchModerationHistory() async =>
      const [];
  @override
  Future<ModerationQueueItem> runAiEvaluation({
    required ModerationQueueItem item,
  }) async =>
      item;
  @override
  Future<void> approvePublication({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {}
  @override
  Future<void> officialVerify({
    required String reportId,
    required String actorId,
    required String evidenceNote,
  }) async {}
  @override
  Future<void> rejectReport({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {}
  @override
  Future<void> removeReport({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {}
  @override
  Future<void> moderateComment({
    required ReportedCommentItem comment,
    required bool remove,
    required String actorId,
    required String reason,
  }) async {}
}

class _MockAdminMgmtRepo implements AdminManagementRepository {
  final _MockPublicRepo publicRepo;
  _MockAdminMgmtRepo(this.publicRepo);

  final List<ManagedUserItem> usersData = [
    ManagedUserItem(
      userId: 'u_1',
      displayName: 'Budi Warga',
      username: 'budiwarga',
      email: 'budi@example.com',
      emailVerified: true,
      accountStatus: AccountStatus.active,
      role: AccessRole.citizen,
      createdAt: DateTime(2026, 1, 10),
    ),
  ];

  final Map<String, List<DistrictStatusHistoryItem>> historyMap = {};
  final List<AdminAuditLogItem> logs = [];

  @override
  Future<List<ManagedUserItem>> fetchUsers() async => List.from(usersData);

  @override
  Future<List<AdminAuditLogItem>> fetchAuditLogs() async => List.from(logs);

  @override
  Future<List<DistrictStatusHistoryItem>> fetchDistrictHistory(
    String districtId,
  ) async =>
      List.from(historyMap[districtId] ?? const []);

  @override
  Future<void> updateDistrictStatus({
    required String districtId,
    required DistrictFloodLevel previousLevel,
    required DistrictFloodLevel newLevel,
    required String reason,
    required UserSession admin,
  }) async {
    publicRepo.districtsData = publicRepo.districtsData.map((d) {
      if (d.id != districtId) return d;
      return d.copyWith(
        floodLevel: newLevel,
        statusNote: reason,
        updatedByName: admin.displayName,
        updatedAt: DateTime.now(),
      );
    }).toList();
  }

  @override
  Future<void> saveShelter(Shelter shelter, {File? imageFile}) async {
    final idx = publicRepo.sheltersData.indexWhere((s) => s.id == shelter.id);
    if (idx >= 0) {
      publicRepo.sheltersData[idx] = shelter;
    } else {
      publicRepo.sheltersData.add(shelter);
    }
  }

  @override
  Future<void> deleteShelter(String shelterId) async {
    publicRepo.sheltersData.removeWhere((s) => s.id == shelterId);
  }

  @override
  Future<void> saveCctvCamera(CctvCamera camera) async {
    final idx = publicRepo.cctvsData.indexWhere((c) => c.id == camera.id);
    if (idx >= 0) {
      publicRepo.cctvsData[idx] = camera;
    } else {
      publicRepo.cctvsData.add(camera);
    }
  }

  @override
  Future<void> deleteCctvCamera(String cameraId) async {
    publicRepo.cctvsData.removeWhere((c) => c.id == cameraId);
  }

  @override
  Future<CctvConnectionProbeResult> probeCctvConnection(
    CctvCamera camera,
  ) async {
    if (!camera.isActive) {
      return CctvConnectionProbeResult(
        status: CctvStreamStatus.inactive,
        message: 'Kamera berstatus nonaktif.',
        checkedAt: DateTime.now(),
      );
    }
    if ((camera.streamUrl ?? '').trim().isEmpty) {
      return CctvConnectionProbeResult(
        status: CctvStreamStatus.offline,
        message: 'URL stream kosong.',
        checkedAt: DateTime.now(),
      );
    }
    return CctvConnectionProbeResult(
      status: CctvStreamStatus.live,
      message: 'HTTP 200 OK',
      checkedAt: DateTime.now(),
    );
  }

  @override
  Future<void> setUserAccountStatus({
    required String userId,
    required AccountStatus newStatus,
    required String reason,
    required UserSession admin,
  }) async {
    final idx = usersData.indexWhere((u) => u.userId == userId);
    if (idx >= 0) {
      usersData[idx] = usersData[idx].copyWith(accountStatus: newStatus);
    }
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const adminSession = UserSession(
    role: AccessRole.admin,
    userId: 'admin_1',
    displayName: 'Admin BPBD',
    username: 'adminbpbd',
    email: 'admin@blastsafe.id',
    emailVerified: true,
    accountStatus: AccountStatus.active,
  );

  const citizenSession = UserSession(
    role: AccessRole.citizen,
    userId: 'u_1',
    displayName: 'Budi Warga',
    username: 'budiwarga',
    email: 'budi@example.com',
    emailVerified: true,
    accountStatus: AccountStatus.active,
  );

  test(
    'ADM-01: Update status banjir kecamatan hanya untuk Admin & sinkron ke PublicDataController',
    () async {
      final pubRepo = _MockPublicRepo();
      final pubCtrl = PublicDataController(repository: pubRepo);
      final mgmtRepo = _MockAdminMgmtRepo(pubRepo);
      final mgmtCtrl = AdminManagementController(repository: mgmtRepo);

      await pubCtrl.refreshAll();
      final target = pubCtrl.districts.first;

      final denied = await mgmtCtrl.updateDistrictStatus(
        district: target,
        newLevel: DistrictFloodLevel.bahaya,
        reason: 'Percobaan warga biasa',
        admin: citizenSession,
      );
      expect(denied, isFalse);

      final allowed = await mgmtCtrl.updateDistrictStatus(
        district: target,
        newLevel: DistrictFloodLevel.siaga,
        reason: 'Debit air Way Kandis meningkat',
        admin: adminSession,
      );
      expect(allowed, isTrue);
      await pubCtrl.refreshAll();

      expect(pubCtrl.districts.first.floodLevel, DistrictFloodLevel.siaga);
      expect(mgmtCtrl.historyForDistrict(target.id), isNotEmpty);
      expect(mgmtCtrl.auditLogs.first.action, 'update_district_status');
    },
  );

  test(
    'ADM-02: Validasi nama/alamat lokasi evakuasi & penghapusan oleh Admin tanpa blokir okupansi',
    () async {
      final pubRepo = _MockPublicRepo();
      final mgmtCtrl =
          AdminManagementController(repository: _MockAdminMgmtRepo(pubRepo));

      expect(
        mgmtCtrl.validateShelterInput(
          name: 'GO',
          address: 'Jl. A',
        ),
        contains('minimal 3 karakter'),
      );
      expect(
        mgmtCtrl.validateShelterInput(
          name: 'GOR Saburai',
          address: 'Jl.',
        ),
        contains('Alamat lengkap'),
      );

      final nonAdminErr = await mgmtCtrl.deleteShelter(
        shelter: pubRepo.sheltersData.first,
        admin: const UserSession(role: AccessRole.citizen, userId: 'u_1'),
      );
      expect(nonAdminErr, contains('Hanya administrator'));
      expect(pubRepo.sheltersData.length, 2);

      final okErr = await mgmtCtrl.deleteShelter(
        shelter: pubRepo.sheltersData.last,
        admin: adminSession,
      );
      expect(okErr, isNull);
      expect(pubRepo.sheltersData.length, 1);
    },
  );

  test(
    'ADM-03: Validasi input CCTV & tes koneksi aktual tidak memalsukan LIVE',
    () async {
      final pubRepo = _MockPublicRepo();
      final mgmtCtrl =
          AdminManagementController(repository: _MockAdminMgmtRepo(pubRepo));

      expect(
        mgmtCtrl.validateCctvInput(
          name: 'Cam 1',
          streamUrl: '',
          officialPortalUrl: '',
          streamType: 'hls',
        ),
        contains('URL stream publik wajib diisi'),
      );
      expect(
        mgmtCtrl.validateCctvInput(
          name: 'Cam 1',
          streamUrl: 'ftp://invalid.example',
          officialPortalUrl: '',
          streamType: 'hls',
        ),
        contains('http:// atau https://'),
      );

      final probeInactive =
          await mgmtCtrl.probeCctvConnection(pubRepo.cctvsData.first);
      expect(probeInactive.status, CctvStreamStatus.inactive);
    },
  );

  test(
    'ADM-04: Blokir & buka blokir akun pengguna membutuhkan alasan dan mencatat audit log',
    () async {
      final pubRepo = _MockPublicRepo();
      final mgmtCtrl =
          AdminManagementController(repository: _MockAdminMgmtRepo(pubRepo));
      await mgmtCtrl.loadAll();

      final targetUser = mgmtCtrl.users.first;
      final emptyReasonOk = await mgmtCtrl.setUserAccountStatus(
        user: targetUser,
        newStatus: AccountStatus.blocked,
        reason: '   ',
        admin: adminSession,
      );
      expect(emptyReasonOk, isFalse);

      final blockedOk = await mgmtCtrl.setUserAccountStatus(
        user: targetUser,
        newStatus: AccountStatus.blocked,
        reason: 'Mengunggah laporan palsu berulang',
        admin: adminSession,
      );
      expect(blockedOk, isTrue);
      expect(mgmtCtrl.users.first.accountStatus, AccountStatus.blocked);
      expect(mgmtCtrl.auditLogs.first.action, 'block_user');
    },
  );

  testWidgets(
    'ADM-05: AdminDashboard menampilkan statistik kanonik & AdminSecuritySettings jujur soal MFA',
    (tester) async {
      final pubRepo = _MockPublicRepo();
      final authCtrl = AuthController(repository: _MockAuthRepo(adminSession));
      await authCtrl.initialize();
      final pubCtrl = PublicDataController(repository: pubRepo);
      await pubCtrl.refreshAll();
      final modCtrl = AdminModerationController(repository: _MockModRepo());
      await modCtrl.loadAll();
      final mgmtCtrl =
          AdminManagementController(repository: _MockAdminMgmtRepo(pubRepo));
      await mgmtCtrl.loadAll();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: authCtrl),
            ChangeNotifierProvider.value(value: pubCtrl),
            ChangeNotifierProvider.value(value: modCtrl),
            ChangeNotifierProvider.value(value: mgmtCtrl),
          ],
          child: const MaterialApp(
            home: AdminDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pusat Kendali Admin'), findsOneWidget);
      expect(find.text('Lokasi Evakuasi'), findsOneWidget);
      expect(find.textContaining('2 operasional'), findsOneWidget);
      expect(find.text('CCTV Terdaftar'), findsOneWidget);
      expect(find.textContaining('0 aktif Admin'), findsOneWidget);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: authCtrl),
          ],
          child: const MaterialApp(
            home: AdminSecuritySettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum Dikonfigurasi'), findsOneWidget);
      expect(find.textContaining('MFA/2FA belum dikonfigurasi'), findsOneWidget);
    },
  );
}
