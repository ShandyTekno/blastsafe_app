// test/fase_15d1_evacuation_form_test.dart
// Pengujian Fase 15D.1: Compact Evacuation List & Modern Reusable Evacuation Location Form.

import 'dart:io';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/admin/management/admin_crud_screens.dart';
import 'package:blastsafe/features/admin/management/admin_management_controller.dart';
import 'package:blastsafe/features/admin/management/admin_management_models.dart';
import 'package:blastsafe/features/admin/management/admin_management_repository.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_controller.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_repository.dart';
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

class _FakeAuthRepo implements AuthRepository {
  UserSession _session;
  _FakeAuthRepo(this._session);

  @override
  Future<bool> checkUsernameAvailability(String username) async => true;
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
      AuthResult.fail('Not configured');
  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async =>
      AuthResult.fail('Not configured');
  @override
  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async =>
      AuthResult.fail('Not configured');
  @override
  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  }) async =>
      AuthResult.ok(_session);
  @override
  Future<void> signOut() async {
    _session = const UserSession.guest();
  }
}

class _FakePublicRepo implements PublicDataRepository {
  List<DistrictInfo> districtsData = [
    const DistrictInfo(
      id: '18.71.01',
      name: 'Kedaton',
      floodLevel: DistrictFloodLevel.aman,
    ),
    const DistrictInfo(
      id: '18.71.06',
      name: 'Way Halim',
      floodLevel: DistrictFloodLevel.waspada,
    ),
    const DistrictInfo(
      id: '18.71.10',
      name: 'Rajabasa',
      floodLevel: DistrictFloodLevel.aman,
    ),
  ];

  List<Shelter> sheltersData = [
    Shelter(
      id: 'shl_op_1',
      name: 'GSG Karya Bhakti',
      address: 'Jl. Sultan Agung No. 12',
      districtName: 'Way Halim',
      type: 'Gedung Serbaguna',
      lat: -5.3821,
      lng: 105.2745,
      phone: '081234567890',
      facilities: 'Mushola, Toilet / MCK, Genset Darurat',
      sourceInfo: 'BPBD Kota Bandar Lampung',
      verifiedAt: DateTime(2026, 12, 26, 10, 30),
      operationalStatus: 'active',
      isVerifiedActive: true,
    ),
    Shelter(
      id: 'shl_unc_1',
      name: 'Masjid Al-Ikhlas',
      address: 'Jl. Pramuka No. 45',
      districtName: 'Rajabasa',
      type: 'Masjid',
      lat: -5.3711,
      lng: 105.2421,
      phone: '',
      operationalStatus: 'situational',
      isVerifiedActive: false,
    ),
  ];

  @override
  Future<List<DistrictInfo>> fetchDistricts() async => List.from(districtsData);
  @override
  Future<List<Shelter>> fetchShelters() async => List.from(sheltersData);
  @override
  Future<List<CctvCamera>> fetchCctvCameras() async => const [];
  @override
  Future<List<PublicReportItem>> fetchPublicReports() async => const [];
  @override
  Future<List<PublicReportItem>> fetchActiveMapReports() async => const [];
  @override
  Future<List<AdminNotification>> fetchAnnouncements() async => const [];
  @override
  Future<WeatherFetchResult> fetchWeatherForAdm4(String adm4Code) async =>
      const WeatherFetchResult(isUnavailable: true);
  @override
  Future<GpsLocationResult> fetchCurrentGps() async =>
      const GpsLocationResult(permissionDenied: true);
}

class _FakeModRepo implements AdminModerationRepository {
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

class _FakeMgmtRepo implements AdminManagementRepository {
  final _FakePublicRepo publicRepo;
  _FakeMgmtRepo(this.publicRepo);

  @override
  Future<List<ManagedUserItem>> fetchUsers() async => const [];
  @override
  Future<List<AdminAuditLogItem>> fetchAuditLogs() async => const [];
  @override
  Future<List<DistrictStatusHistoryItem>> fetchDistrictHistory(
    String districtId,
  ) async =>
      const [];
  @override
  Future<void> updateDistrictStatus({
    required String districtId,
    required DistrictFloodLevel previousLevel,
    required DistrictFloodLevel newLevel,
    required String reason,
    required UserSession admin,
  }) async {}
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
  Future<void> saveCctvCamera(CctvCamera camera) async {}
  @override
  Future<void> deleteCctvCamera(String cameraId) async {}
  @override
  Future<CctvConnectionProbeResult> probeCctvConnection(
    CctvCamera camera,
  ) async =>
      CctvConnectionProbeResult(
        status: CctvStreamStatus.inactive,
        message: 'Inactive',
        checkedAt: DateTime.now(),
      );
  @override
  Future<void> setUserAccountStatus({
    required String userId,
    required AccountStatus newStatus,
    required String reason,
    required UserSession admin,
  }) async {}
}

Future<Widget> _buildApp({
  required Widget home,
  required _FakePublicRepo pubRepo,
  required _FakeMgmtRepo mgmtRepo,
  bool darkMode = false,
  double textScale = 1.0,
}) async {
  SharedPreferences.setMockInitialValues({});
  final authCtrl = AuthController(
    repository: _FakeAuthRepo(
      const UserSession(
        userId: 'adm_1',
        role: AccessRole.admin,
        displayName: 'Admin Uji',
        email: 'admin@blastsafe.id',
        accountStatus: AccountStatus.active,
        emailVerified: true,
      ),
    ),
  );
  await authCtrl.initialize();

  final pubCtrl = PublicDataController(repository: pubRepo);
  await pubCtrl.refreshAll();

  final modCtrl = AdminModerationController(repository: _FakeModRepo());
  final mgmtCtrl = AdminManagementController(repository: mgmtRepo);

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthController>.value(value: authCtrl),
      ChangeNotifierProvider<PublicDataController>.value(value: pubCtrl),
      ChangeNotifierProvider<AdminModerationController>.value(value: modCtrl),
      ChangeNotifierProvider<AdminManagementController>.value(value: mgmtCtrl),
    ],
    child: MaterialApp(
      theme: BlastSafeTheme.lightTheme,
      darkTheme: BlastSafeTheme.darkTheme,
      themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  group('Fase 15D.1 — Modern Evacuation Location List & Form', () {
    testWidgets('Compact list shows kecamatan, status badge, filter & no capacity',
        (tester) async {
      final pubRepo = _FakePublicRepo();
      final mgmtRepo = _FakeMgmtRepo(pubRepo);

      await tester.pumpWidget(
        await _buildApp(
          home: const AdminShelterListScreen(),
          pubRepo: pubRepo,
          mgmtRepo: mgmtRepo,
        ),
      );
      await tester.pump();

      expect(find.text('Lokasi Evakuasi'), findsOneWidget);
      expect(find.text('GSG Karya Bhakti'), findsOneWidget);
      expect(find.text('Masjid Al-Ikhlas'), findsOneWidget);
      expect(find.textContaining('Kec. Way Halim'), findsOneWidget);
      expect(find.text('Operasional'), findsWidgets);
      expect(find.text('Belum terkonfirmasi'), findsWidgets);
      // Tidak ada informasi kapasitas/okupansi
      expect(find.textContaining('kapasitas', findRichText: true), findsNothing);
      expect(find.textContaining('penghuni', findRichText: true), findsNothing);

      // Filter Operasional menyembunyikan yang Belum terkonfirmasi
      await tester.tap(find.widgetWithText(ChoiceChip, 'Operasional'));
      await tester.pump();
      expect(find.text('GSG Karya Bhakti'), findsOneWidget);
      expect(find.text('Masjid Al-Ikhlas'), findsNothing);
    });

    testWidgets('Add form defaults to Belum terkonfirmasi & validates coordinates',
        (tester) async {
      final pubRepo = _FakePublicRepo();
      final mgmtRepo = _FakeMgmtRepo(pubRepo);

      await tester.pumpWidget(
        await _buildApp(
          home: const AdminShelterFormScreen(),
          pubRepo: pubRepo,
          mgmtRepo: mgmtRepo,
        ),
      );
      await tester.pump();

      expect(find.text('Tambah Lokasi Evakuasi'), findsOneWidget);
      expect(find.text('Foto Lokasi'), findsOneWidget);
      expect(find.text('Kamera'), findsOneWidget);
      expect(find.text('Galeri'), findsOneWidget);
      // Scroll ke bagian Titik Lokasi dan Fasilitas
      await tester.scrollUntilVisible(
        find.text('Pilih Titik pada Peta'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('Pilih Titik pada Peta'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.widgetWithText(FilterChip, 'Mushola'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      // Tidak ada fasilitas terpilih otomatis
      final musholaChip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Mushola'),
      );
      expect(musholaChip.selected, isFalse);

      // Pilih chip Mushola
      await tester.tap(find.widgetWithText(FilterChip, 'Mushola'));
      await tester.pump();

      // Scroll kembali ke Latitude dan uji validasi koordinat
      await tester.scrollUntilVisible(
        find.widgetWithText(TextField, 'Latitude'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      // Validasi koordinat tidak valid
      await tester.enterText(
        find.widgetWithText(TextField, 'Latitude'),
        '95.0',
      );
      await tester.pump();
      expect(
        find.text(
          'Koordinat tidak valid (Latitude -90..90, Longitude -180..180).',
        ),
        findsOneWidget,
      );

      // Perbaiki koordinat menjadi valid
      await tester.enterText(
        find.widgetWithText(TextField, 'Latitude'),
        '-5.40000',
      );
      await tester.pump();
      expect(
        find.text(
          'Koordinat tidak valid (Latitude -90..90, Longitude -180..180).',
        ),
        findsNothing,
      );

      // Scroll ke atas untuk isi Nama dan Alamat
      await tester.scrollUntilVisible(
        find.widgetWithText(TextField, 'Nama Lokasi Evakuasi'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Lokasi Evakuasi'),
        'Balai Pertemuan Kedaton',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Alamat Lengkap'),
        'Jl. Teuku Umar No. 88',
      );

      // Scroll ke tombol Simpan dan simpan lokasi baru (default status = situational)
      final saveBtn = find.text('Simpan Lokasi Evakuasi');
      await tester.scrollUntilVisible(
        saveBtn,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(pubRepo.sheltersData.length, 3);
      final saved = pubRepo.sheltersData.last;
      expect(saved.name, 'Balai Pertemuan Kedaton');
      expect(saved.operationalStatus, 'situational');
      expect(saved.isVerifiedActive, isFalse);
      expect(saved.facilities, contains('Mushola'));
    });

    testWidgets('Edit form pre-populates existing shelter & renders Dark Mode + large text without overflow',
        (tester) async {
      final pubRepo = _FakePublicRepo();
      final mgmtRepo = _FakeMgmtRepo(pubRepo);
      final existing = pubRepo.sheltersData.first;

      await tester.pumpWidget(
        await _buildApp(
          home: AdminShelterFormScreen(initialShelter: existing),
          pubRepo: pubRepo,
          mgmtRepo: mgmtRepo,
          darkMode: true,
          textScale: 1.35,
        ),
      );
      await tester.pump();

      expect(find.text('Edit Lokasi Evakuasi'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('GSG Karya Bhakti'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('GSG Karya Bhakti'), findsOneWidget);
      expect(find.text('Way Halim'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.widgetWithText(FilterChip, 'Mushola'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      // Fasilitas yang ada terpilih, sisanya masuk Fasilitas Lainnya
      final musholaChip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Mushola'),
      );
      final toiletChip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Toilet / MCK'),
      );
      final dapurChip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Dapur Umum'),
      );
      expect(musholaChip.selected, isTrue);
      expect(toiletChip.selected, isTrue);
      expect(dapurChip.selected, isFalse);

      await tester.scrollUntilVisible(
        find.text('Hapus Lokasi'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('Genset Darurat'), findsOneWidget);
      expect(find.text('Simpan Perubahan'), findsOneWidget);
      expect(find.text('Arsipkan Lokasi'), findsOneWidget);
      expect(find.text('Hapus Lokasi'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
