// test/fase_15c1_weather_refresh_test.dart
// Pengujian Fase 15C.1: Initial weather loading, pull-to-refresh, timeout,
// failure, concurrent requests, GPS denied, cache retention, & recovery.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/home/home_screen.dart';
import 'package:blastsafe/features/public_data/public_data_controller.dart';
import 'package:blastsafe/features/public_data/public_data_repository.dart';
import 'package:blastsafe/models/app_models.dart';

class _ConfigurableWeatherRepo implements PublicDataRepository {
  bool hangWeather = false;
  bool failWeather = false;
  bool failPublicData = false;
  bool gpsDenied = false;
  int weatherCalls = 0;
  double nextTemp = 27.0;

  @override
  Future<List<DistrictInfo>> fetchDistricts() async {
    if (failPublicData) throw Exception('network_down');
    return const [
      DistrictInfo(
        id: '18.71.05',
        name: 'Tanjung Karang Timur',
        bmkgAdm4Code: '18.71.05.1002',
        floodLevel: DistrictFloodLevel.aman,
      ),
    ];
  }

  @override
  Future<WeatherFetchResult> fetchWeatherForAdm4(String adm4Code) async {
    weatherCalls++;
    if (hangWeather) {
      await Completer<void>().future;
    }
    if (failWeather) {
      return const WeatherFetchResult(
        isUnavailable: true,
        errorMessage: 'Layanan BMKG gagal merespons.',
      );
    }
    return WeatherFetchResult(
      weather: BmkgWeather(
        lokasi: 'Tanjung Karang Timur',
        provinsi: 'Lampung',
        description: 'Berawan',
        temperature: nextTemp,
        humidity: 82,
        windDirection: 'Tenggara',
        windSpeed: 10,
        lastUpdated: DateTime(2026, 12, 27, 17, 30),
        weatherCode: '3',
      ),
    );
  }

  @override
  Future<GpsLocationResult> fetchCurrentGps() async {
    if (gpsDenied) return const GpsLocationResult(permissionDenied: true);
    return const GpsLocationResult(permissionDenied: true);
  }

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

class _GuestAuthRepo implements AuthRepository {
  @override
  Future<UserSession> restoreSession() async => const UserSession.guest();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Fase 15C.1 — Weather & Refresh Reliability', () {
    test('Default fallback district uses valid ADM4 18.71.05.1002', () {
      final pub = PublicDataController(repository: _ConfigurableWeatherRepo());
      expect(pub.selectedDistrict.id, '18.71.05');
      expect(pub.selectedDistrict.name, 'Tanjung Karang Timur');
      expect(pub.selectedDistrict.bmkgAdm4Code, '18.71.05.1002');
    });

    test('Initial loading succeeds even when GPS is denied', () async {
      final repo = _ConfigurableWeatherRepo()..gpsDenied = true;
      final pub = PublicDataController(repository: repo);

      await pub.initialize();

      expect(pub.isLoading, isFalse);
      expect(pub.isWeatherLoading, isFalse);
      expect(pub.weather, isNotNull);
      expect(pub.weather!.temperature, 27.0);
      expect(pub.weatherUnavailable, isFalse);
    });

    test('Concurrent weather calls deduplicate and reset loading', () async {
      final repo = _ConfigurableWeatherRepo();
      final pub = PublicDataController(repository: repo);

      await Future.wait([
        pub.fetchWeatherForSelectedDistrict(),
        pub.fetchWeatherForSelectedDistrict(),
        pub.fetchWeatherForSelectedDistrict(),
      ]);

      expect(repo.weatherCalls, 1);
      expect(pub.isWeatherLoading, isFalse);
      expect(pub.weather, isNotNull);
    });

    test('API failure without cache stops loading & shows clear error; recovers on retry',
        () async {
      final repo = _ConfigurableWeatherRepo()..failWeather = true;
      final pub = PublicDataController(repository: repo);

      await pub.refreshAll();
      expect(pub.isLoading, isFalse);
      expect(pub.isWeatherLoading, isFalse);
      expect(pub.weather, isNull);
      expect(pub.weatherUnavailable, isTrue);
      expect(pub.weatherError, isNotNull);

      // Recovery when network returns
      repo.failWeather = false;
      repo.nextTemp = 30.0;
      await pub.refreshAll();
      expect(pub.isWeatherLoading, isFalse);
      expect(pub.weatherUnavailable, isFalse);
      expect(pub.weather?.temperature, 30.0);
    });

    test('Cache retention: preserves last valid weather when refresh fails',
        () async {
      final repo = _ConfigurableWeatherRepo()..nextTemp = 28.0;
      final pub = PublicDataController(repository: repo);

      await pub.refreshAll();
      expect(pub.weather?.temperature, 28.0);

      repo.failWeather = true;
      await pub.refreshAll();
      expect(pub.isWeatherLoading, isFalse);
      expect(pub.weather?.temperature, 28.0);
      expect(pub.weatherFromCache, isTrue);
      expect(pub.weatherUnavailable, isFalse);
    });

    testWidgets('HomeScreenV2 shows Coba Lagi when weather unavailable & stops loading',
        (tester) async {
      final repo = _ConfigurableWeatherRepo()..failWeather = true;
      final pub = PublicDataController(repository: repo);
      await pub.refreshAll();
      final auth = AuthController(repository: _GuestAuthRepo());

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

      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(find.text('Memuat cuaca BMKG...'), findsNothing);
    });
  });
}
