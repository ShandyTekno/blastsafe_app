// test/public_core_test.dart
// Pengujian Fase 3 (Public Core): Beranda, Cuaca BMKG, Status Kecamatan,
// Peta Interaktif, Shelter, CCTV fallback browser, Panduan, dan Darurat.
// Menggunakan MockPublicDataRepository (terpisah dari integrasi live Supabase/BMKG).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/cctv/cctv_screens.dart';
import 'package:blastsafe/features/emergency/emergency_screen.dart';
import 'package:blastsafe/features/guides/guides_screen.dart';
import 'package:blastsafe/features/home/home_screen.dart';
import 'package:blastsafe/features/public_data/public_data_controller.dart';
import 'package:blastsafe/features/public_data/public_data_repository.dart';
import 'package:blastsafe/features/shelters/shelter_list_screen.dart';
import 'package:blastsafe/models/app_models.dart';

class MockPublicDataRepository implements PublicDataRepository {
  @override
  Future<List<PublicReportItem>> fetchActiveMapReports() async =>
      (await fetchPublicReports())
          .where((r) => !r.isExpiredForActiveMap())
          .toList();

  bool simulateError = false;
  bool simulateGpsDenied = false;
  bool simulateWeatherUnavailable = false;
  bool simulateEmptyData = false;

  @override
  Future<List<DistrictInfo>> fetchDistricts() async {
    if (simulateError) throw Exception('Network error');
    return const [
      DistrictInfo(
        id: '18.71.05',
        name: 'Tanjung Karang Pusat',
        bmkgAdm4Code: '18.71.05.1001',
        floodLevel: DistrictFloodLevel.unknown,
      ),
      DistrictInfo(
        id: '18.71.01',
        name: 'Teluk Betung Selatan',
        bmkgAdm4Code: '18.71.01.1001',
        floodLevel: DistrictFloodLevel.siaga,
        statusNote: 'Tinggi muka air Way Kuala meningkat.',
      ),
    ];
  }

  @override
  Future<List<Shelter>> fetchShelters() async {
    if (simulateEmptyData) return [];
    return [
      Shelter(
        id: 's1',
        name: 'Masjid Agung Al-Furqon',
        address: 'Jl. Diponegoro',
        capacity: 300,
        currentOccupancy: 120,
        type: 'Masjid',
        lat: -5.4292,
        lng: 105.2610,
        phone: '0721123456',
      ),
    ];
  }

  @override
  Future<List<CctvCamera>> fetchCctvCameras() async {
    if (simulateEmptyData) return [];
    return const [
      CctvCamera(
        id: 'c1',
        name: 'CCTV Simpang Tugu Adipura',
        districtId: '18.71.05',
        address: 'Tanjung Karang Pusat',
        lat: -5.42,
        lng: 105.26,
        providerName: 'Dishub Bandar Lampung',
        streamType: 'external',
        officialPortalUrl: 'https://dishub.example.go.id/cctv/1',
        healthStatus: CctvStreamStatus.unsupported,
      ),
    ];
  }

  @override
  Future<List<PublicReportItem>> fetchPublicReports() async {
    if (simulateEmptyData) return [];
    return [
      PublicReportItem(
        id: 'r1',
        description: 'Genangan air di Jl. Yos Sudarso',
        location: 'Teluk Betung Selatan',
        createdAt: DateTime.now().subtract(const Duration(minutes: 15)),
        reporterName: 'Andi Pratama',
        category: ReportCategory.banjir,
        publicationState: PublicationState.published,
        publicationSource: PublicationSource.ai,
      ),
      PublicReportItem(
        id: 'r2',
        description: 'Hujan sedang sejak pagi',
        location: 'Kedaton',
        createdAt: DateTime.now().subtract(const Duration(hours: 5)),
        reporterName: 'Siti',
        category: ReportCategory.hujan,
        publicationState: PublicationState.published,
        publicationSource: PublicationSource.admin,
      ),
      // Pending report MUST NOT be returned as public
      PublicReportItem(
        id: 'r3',
        description: 'Laporan tertahan',
        location: 'Rajabasa',
        createdAt: DateTime.now(),
        reporterName: 'Budi',
        category: ReportCategory.banjir,
        publicationState: PublicationState.pendingAdmin,
      ),
    ].where((r) => r.isPublic).toList();
  }

  @override
  Future<List<AdminNotification>> fetchAnnouncements() async => [];

  @override
  Future<WeatherFetchResult> fetchWeatherForAdm4(String adm4Code) async {
    if (simulateWeatherUnavailable) {
      return const WeatherFetchResult(
        isUnavailable: true,
        errorMessage: 'Data cuaca BMKG tidak tersedia saat offline.',
      );
    }
    return WeatherFetchResult(
      weather: BmkgWeather(
        lokasi: 'Tanjung Karang Pusat',
        provinsi: 'Lampung',
        description: 'Hujan Ringan',
        temperature: 27,
        humidity: 84,
        windDirection: 'Tenggara',
        windSpeed: 14,
        lastUpdated: DateTime.now(),
        weatherCode: '60',
      ),
    );
  }

  @override
  Future<GpsLocationResult> fetchCurrentGps() async {
    if (simulateGpsDenied) {
      return const GpsLocationResult(permissionDenied: true);
    }
    return const GpsLocationResult();
  }
}

class _SilentAuthRepo implements AuthRepository {
  @override
  Future<bool> checkUsernameAvailability(String username) async => true;
  @override
  Future<UserSession> restoreSession() async => const UserSession.guest();
  @override
  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> resendVerificationEmail(String email) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> signInWithGoogle() async => AuthResult.fail('mock');
  @override
  Future<void> signOut() async {}
  @override
  Future<AuthResult> updatePassword(String newPassword) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  }) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async =>
      AuthResult.fail('mock');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PublicDataController canonical behavior', () {
    test('unknown status does not default to Aman and stale weather is flagged',
        () async {
      final repo = MockPublicDataRepository()..simulateWeatherUnavailable = true;
      final pub = PublicDataController(repository: repo);
      await pub.refreshAll();

      expect(pub.selectedDistrict.floodLevel, DistrictFloodLevel.unknown);
      expect(pub.selectedDistrict.floodLevel.label, 'Belum Ada Informasi');
      expect(pub.publicReports.length, 2); // r3 (pendingAdmin) filtered out
      expect(pub.publicReports[1].isStaleWeather(), isTrue);
      expect(pub.availableShelters, 1);
      expect(pub.operationalShelters, 1);
    });

    test('handles GPS denied and weather unavailable honestly', () async {
      final repo = MockPublicDataRepository()
        ..simulateGpsDenied = true
        ..simulateWeatherUnavailable = true;
      final pub = PublicDataController(repository: repo);
      await pub.refreshAll();
      await pub.refreshGpsAndWeather();

      expect(pub.gpsPermissionDenied, isTrue);
      expect(pub.weatherUnavailable, isTrue);
      expect(pub.weather, isNull);
    });

    test('handles error state when repository fails', () async {
      final repo = MockPublicDataRepository()..simulateError = true;
      final pub = PublicDataController(repository: repo);
      await pub.refreshAll();

      expect(pub.loadError, isNotNull);
    });
  });

  group('Public Core UI Screens', () {
    testWidgets('HomeScreenV2 shows unknown status, BMKG card, and quick access',
        (tester) async {
      final pub = PublicDataController(repository: MockPublicDataRepository());
      await pub.refreshAll();
      final auth = AuthController(repository: _SilentAuthRepo());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: pub),
          ],
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const HomeScreenV2(),
          ),
        ),
      );

      expect(find.text('Waspada'), findsOneWidget);
      expect(find.textContaining('Prakiraan BMKG Resmi'), findsOneWidget);
      expect(find.text('Shelter'), findsOneWidget);
      expect(find.text('Lokasi Evakuasi'), findsOneWidget);
      for (var i = 0; i < 12 && find.text('Update Warga Terbaru').evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -350));
        await tester.pump();
      }
      expect(find.text('Update Warga Terbaru'), findsOneWidget);
    });

    testWidgets('CctvDetailScreen shows browser fallback for external stream',
        (tester) async {
      const cam = CctvCamera(
        id: 'c1',
        name: 'CCTV Simpang Tugu Adipura',
        districtId: '18.71.05',
        address: 'Tanjung Karang Pusat',
        lat: -5.42,
        lng: 105.26,
        providerName: 'Dishub Bandar Lampung',
        streamType: 'external',
        officialPortalUrl: 'https://dishub.example.go.id/cctv/1',
        healthStatus: CctvStreamStatus.unsupported,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: const CctvDetailScreen(camera: cam),
        ),
      );

      expect(
        find.text('Tayangan CCTV Belum Tersedia'),
        findsOneWidget,
      );
      expect(find.text('Buka di WebView'), findsAtLeastNWidgets(1));
    });

    testWidgets('EmergencyScreenV2 & GuidesScreenV2 work without login or GPS',
        (tester) async {
      final pub = PublicDataController(
        repository: MockPublicDataRepository()..simulateGpsDenied = true,
      );
      await pub.refreshAll();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: pub),
          ],
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const EmergencyScreenV2(),
          ),
        ),
      );

      expect(find.text('Pusat Darurat'), findsOneWidget);
      expect(
        find.text('Tersedia tanpa login & tanpa izin lokasi'),
        findsOneWidget,
      );
      expect(find.text('Layanan Darurat Nasional 112'), findsOneWidget);
      expect(find.text('GPS tidak aktif / izin lokasi ditolak'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: const GuidesScreenV2(),
        ),
      );
      expect(find.text('Panduan Banjir'), findsOneWidget);
      expect(find.text('Kesiapsiagaan Sebelum Banjir'), findsOneWidget);
    });

    testWidgets('ShelterListScreen shows empty state when no shelters exist',
        (tester) async {
      final pub = PublicDataController(
        repository: MockPublicDataRepository()..simulateEmptyData = true,
      );
      await pub.refreshAll();

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: pub,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const ShelterListScreen(),
          ),
        ),
      );

      expect(find.text('Belum Ada Shelter Operasional'), findsOneWidget);
    });
  });
}
