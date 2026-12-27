// lib/services/open_meteo_service.dart
// Layanan prakiraan per jam, peluang hujan, dan prakiraan 3 hari dari Open-Meteo (paket gratis nonkomersial).
// Berjalan independen sebagai pelengkap BMKG; jika gagal, informasi BMKG tetap tampil mandiri.

import 'dart:convert';
import 'package:http/http.dart' as http;

class OpenMeteoHourlyPoint {
  final DateTime time;
  final double temperatureC;
  final int precipitationProbability;
  final int weatherCode;

  const OpenMeteoHourlyPoint({
    required this.time,
    required this.temperatureC,
    required this.precipitationProbability,
    required this.weatherCode,
  });
}

class OpenMeteoDailyPoint {
  final DateTime date;
  final double tempMaxC;
  final double tempMinC;
  final int precipitationProbabilityMax;
  final int weatherCode;

  const OpenMeteoDailyPoint({
    required this.date,
    required this.tempMaxC,
    required this.tempMinC,
    required this.precipitationProbabilityMax,
    required this.weatherCode,
  });
}

class OpenMeteoForecast {
  final List<OpenMeteoHourlyPoint> hourly;
  final List<OpenMeteoDailyPoint> daily;
  final DateTime fetchedAt;

  const OpenMeteoForecast({
    required this.hourly,
    required this.daily,
    required this.fetchedAt,
  });

  OpenMeteoHourlyPoint? get peakRainHour {
    if (hourly.isEmpty) return null;
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(minutes: 30));
    final relevant = hourly.where((h) => !h.time.isBefore(cutoff)).toList();
    final pool = relevant.isNotEmpty ? relevant : hourly;
    var best = pool.first;
    for (final h in pool) {
      if (h.precipitationProbability > best.precipitationProbability) {
        best = h;
      }
    }
    return best;
  }
}

class OpenMeteoService {
  static const Duration _memoryTtl = Duration(minutes: 5);
  static final Map<String, ({OpenMeteoForecast data, DateTime fetchedAt})>
      _cache = {};
  static final Map<String, Future<OpenMeteoForecast?>> _inFlight = {};

  Future<OpenMeteoForecast?> fetchForecast({
    required double lat,
    required double lng,
  }) {
    final key = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';
    final cached = _cache[key];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt) < _memoryTtl) {
      return Future.value(cached.data);
    }
    final existing = _inFlight[key];
    if (existing != null) return existing;

    final f = _fetchInternal(lat: lat, lng: lng, cacheKey: key)
        .whenComplete(() => _inFlight.remove(key));
    _inFlight[key] = f;
    return f;
  }

  Future<OpenMeteoForecast?> _fetchInternal({
    required double lat,
    required double lng,
    required String cacheKey,
  }) async {
    try {
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': lat.toStringAsFixed(4),
        'longitude': lng.toStringAsFixed(4),
        'hourly': 'temperature_2m,precipitation_probability,weather_code',
        'daily':
            'temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code',
        'timezone': 'Asia/Jakarta',
        'forecast_days': '3',
      });
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;

      final hourlyMap = decoded['hourly'] as Map<String, dynamic>? ?? const {};
      final hTimes = (hourlyMap['time'] as List?) ?? const [];
      final hTemps = (hourlyMap['temperature_2m'] as List?) ?? const [];
      final hProbs =
          (hourlyMap['precipitation_probability'] as List?) ?? const [];
      final hCodes = (hourlyMap['weather_code'] as List?) ?? const [];

      final now = DateTime.now();
      final hourly = <OpenMeteoHourlyPoint>[];
      for (var i = 0; i < hTimes.length; i++) {
        final t = DateTime.tryParse(hTimes[i].toString());
        if (t == null || t.isBefore(now.subtract(const Duration(hours: 1)))) {
          continue;
        }
        hourly.add(
          OpenMeteoHourlyPoint(
            time: t,
            temperatureC: i < hTemps.length && hTemps[i] is num
                ? (hTemps[i] as num).toDouble()
                : 0.0,
            precipitationProbability: i < hProbs.length && hProbs[i] is num
                ? (hProbs[i] as num).toInt().clamp(0, 100)
                : 0,
            weatherCode: i < hCodes.length && hCodes[i] is num
                ? (hCodes[i] as num).toInt()
                : 0,
          ),
        );
        if (hourly.length >= 24) break;
      }

      final dailyMap = decoded['daily'] as Map<String, dynamic>? ?? const {};
      final dTimes = (dailyMap['time'] as List?) ?? const [];
      final dMax = (dailyMap['temperature_2m_max'] as List?) ?? const [];
      final dMin = (dailyMap['temperature_2m_min'] as List?) ?? const [];
      final dProb =
          (dailyMap['precipitation_probability_max'] as List?) ?? const [];
      final dCode = (dailyMap['weather_code'] as List?) ?? const [];

      final daily = <OpenMeteoDailyPoint>[];
      for (var i = 0; i < dTimes.length; i++) {
        final d = DateTime.tryParse(dTimes[i].toString());
        if (d == null) continue;
        daily.add(
          OpenMeteoDailyPoint(
            date: d,
            tempMaxC: i < dMax.length && dMax[i] is num
                ? (dMax[i] as num).toDouble()
                : 0.0,
            tempMinC: i < dMin.length && dMin[i] is num
                ? (dMin[i] as num).toDouble()
                : 0.0,
            precipitationProbabilityMax: i < dProb.length && dProb[i] is num
                ? (dProb[i] as num).toInt().clamp(0, 100)
                : 0,
            weatherCode: i < dCode.length && dCode[i] is num
                ? (dCode[i] as num).toInt()
                : 0,
          ),
        );
      }

      final forecast = OpenMeteoForecast(
        hourly: hourly,
        daily: daily,
        fetchedAt: DateTime.now(),
      );
      _cache[cacheKey] = (data: forecast, fetchedAt: forecast.fetchedAt);
      return forecast;
    } catch (_) {
      return null;
    }
  }
}
