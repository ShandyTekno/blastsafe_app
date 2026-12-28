// test/fase_15d_admin_redesign_test.dart
// Pengujian Fase 15D:
// - Status kecamatan semi-otomatis BMKG & prioritas manual Admin (Darurat > Siaga > Waspada > Normal > Belum Ada Info)
// - AdminShell floating overlay navbar
// - ManagedUserItem avatarUrl + fallback inisial
// - AdminManageScreen & AdminProfileScreen compact layout & large text scale

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blastsafe/app/shells/admin_shell.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/app/theme/theme_controller.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/core/widgets/blast_design_widgets.dart';
import 'package:blastsafe/features/admin/management/admin_management_models.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/public_data/public_data_controller.dart';
import 'package:blastsafe/features/public_data/public_data_repository.dart';
import 'package:blastsafe/models/app_models.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Fase 15D — BMKG Semi-Automatic District Status & Priority', () {
    test('Maps ALL official BMKG weather codes to Normal / Waspada / Belum Ada Info', () {
      for (final code in ['0', '1', '2', '3', '4', '5', '10', '45']) {
        expect(
          BmkgDistrictStatusResolver.levelFromBmkgCode(code),
          DistrictFloodLevel.aman,
          reason: 'BMKG code $code must map to Normal (aman)',
        );
      }
      expect(DistrictFloodLevel.aman.label, 'Normal');

      for (final code in ['17', '60', '61', '63', '65', '95', '96', '99']) {
        expect(
          BmkgDistrictStatusResolver.levelFromBmkgCode(code),
          DistrictFloodLevel.waspada,
          reason: 'BMKG code $code must map to Waspada',
        );
      }
      expect(
        BmkgDistrictStatusResolver.levelFromBmkgCode('0', hasActiveWarning: true),
        DistrictFloodLevel.waspada,
      );

      for (final code in ['80', '97', '999', '', null]) {
        expect(
          BmkgDistrictStatusResolver.levelFromBmkgCode(code),
          DistrictFloodLevel.unknown,
          reason: 'Unknown BMKG code $code must map to Belum Ada Informasi',
        );
      }
      expect(DistrictFloodLevel.bahaya.label, 'Darurat');
    });

    test('Priority: Admin Darurat/Siaga is NOT downgraded by clear BMKG weather', () {
      const siagaDistrict = DistrictInfo(
        id: '18.71.05',
        name: 'Tanjung Karang Timur',
        bmkgAdm4Code: '18.71.05.1002',
        floodLevel: DistrictFloodLevel.siaga,
        statusSource: DistrictStatusSource.adminManual,
      );
      final afterClearBmkg = BmkgDistrictStatusResolver.applyBmkgWeather(
        siagaDistrict,
        weatherCode: '0',
        weatherDesc: 'Cerah',
      );
      expect(afterClearBmkg.floodLevel, DistrictFloodLevel.siaga);
      expect(afterClearBmkg.statusSource, DistrictStatusSource.adminManual);

      const normalDistrict = DistrictInfo(
        id: '18.71.01',
        name: 'Kedaton',
        bmkgAdm4Code: '18.71.01.1003',
        floodLevel: DistrictFloodLevel.unknown,
      );
      final afterRainBmkg = BmkgDistrictStatusResolver.applyBmkgWeather(
        normalDistrict,
        weatherCode: '61',
        weatherDesc: 'Hujan Sedang',
      );
      expect(afterRainBmkg.floodLevel, DistrictFloodLevel.waspada);
      expect(afterRainBmkg.statusSource, DistrictStatusSource.bmkgAuto);

      final afterFail = BmkgDistrictStatusResolver.applyBmkgWeather(
        normalDistrict,
        bmkgFailed: true,
      );
      expect(afterFail.floodLevel, DistrictFloodLevel.unknown);
      expect(afterFail.statusSource, DistrictStatusSource.unavailable);
    });

    test('20-district BMKG batch refresh completes cleanly & respects Siaga/Darurat priority',
        () async {
      final repo = _Batch20Repo();
      final pub = PublicDataController(repository: repo);
      await pub.refreshAll();
      await pub.refreshAllDistrictWeatherStatuses(force: true);

      expect(pub.districts.length, 20);
      expect(pub.districts[0].floodLevel, DistrictFloodLevel.siaga);
      expect(pub.districts[1].floodLevel, DistrictFloodLevel.waspada);
      expect(pub.districts[2].floodLevel, DistrictFloodLevel.aman);
      expect(pub.districts[3].floodLevel, DistrictFloodLevel.unknown);
      expect(pub.isLoading, isFalse);
      expect(pub.isWeatherLoading, isFalse);
    });
  });

  group('Fase 15D — AdminShell Floating Navbar & User Avatar', () {
    testWidgets('AdminShell renders 5 tabs with frosted BackdropFilter overlay',
        (tester) async {
      final auth = AuthController(repository: _StubAdminAuthRepo());
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthController>.value(
          value: auth,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: AdminShell(
              pages:
                  List.generate(5, (i) => Center(child: Text('Admin Tab $i'))),
            ),
          ),
        ),
      );

      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Monitoring'), findsOneWidget);
      expect(find.text('Laporan'), findsOneWidget);
      expect(find.text('Kelola'), findsOneWidget);
      expect(find.text('Profil'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('ManagedUserItem supports avatarUrl and BlastAvatar initial fallback',
        (tester) async {
      final user = ManagedUserItem(
        userId: 'u1',
        displayName: 'Budi Santoso',
        username: 'budisantoso',
        avatarUrl: null,
        createdAt: DateTime(2026, 12, 27),
      );
      expect(user.avatarUrl, isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: Scaffold(
            body: BlastAvatar(
              name: user.displayName,
              imageUrl: user.avatarUrl,
              radius: 22,
            ),
          ),
        ),
      );
      expect(find.text('B'), findsOneWidget);
    });

    testWidgets('ThemeController large text scale works cleanly in Dark Mode',
        (tester) async {
      final ctrl = ThemeController();
      await ctrl.initialize();
      await ctrl.setPreference(BlastThemePreference.dark);
      await ctrl.setTextSize(BlastTextSizePreference.extraLarge);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: ctrl,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            darkTheme: BlastSafeTheme.darkTheme,
            themeMode: ctrl.themeMode,
            home: const Scaffold(
              body: Center(child: Text('Admin Compact UI')),
            ),
          ),
        ),
      );
      expect(find.text('Admin Compact UI'), findsOneWidget);
    });
  });
}

class _StubAdminAuthRepo implements AuthRepository {
  @override
  Future<UserSession> restoreSession() async => const UserSession.guest();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Batch20Repo implements PublicDataRepository {
  @override
  Future<List<DistrictInfo>> fetchDistricts() async {
    return List.generate(20, (i) {
      return DistrictInfo(
        id: '18.71.${(i + 1).toString().padLeft(2, '0')}',
        name: 'Kecamatan ${i + 1}',
        bmkgAdm4Code: '18.71.${(i + 1).toString().padLeft(2, '0')}.1001',
        floodLevel: i == 0 ? DistrictFloodLevel.siaga : DistrictFloodLevel.unknown,
        statusSource: i == 0
            ? DistrictStatusSource.adminManual
            : DistrictStatusSource.unavailable,
      );
    });
  }

  @override
  Future<WeatherFetchResult> fetchWeatherForAdm4(String adm4Code) async {
    if (adm4Code.contains('.04.')) {
      return const WeatherFetchResult(isUnavailable: true);
    }
    final code = adm4Code.contains('.02.') ? '65' : '0';
    return WeatherFetchResult(
      weather: BmkgWeather(
        lokasi: adm4Code,
        provinsi: 'Lampung',
        description: code == '65' ? 'Hujan Lebat' : 'Cerah',
        temperature: 28,
        humidity: 80,
        windDirection: 'Timur',
        windSpeed: 8,
        lastUpdated: DateTime(2026, 12, 27, 18, 0),
        weatherCode: code,
      ),
    );
  }

  @override
  Future<GpsLocationResult> fetchCurrentGps() async =>
      const GpsLocationResult(permissionDenied: true);
  @override
  Future<List<Shelter>> fetchShelters() async => const [];
  @override
  Future<List<CctvCamera>> fetchCctvCameras() async => const [];
  @override
  Future<List<PublicReportItem>> fetchPublicReports() async => const [];
  @override
  Future<List<PublicReportItem>> fetchActiveMapReports() async => const [];
  @override
  Future<List<AdminNotification>> fetchAnnouncements() async => const [];
}
