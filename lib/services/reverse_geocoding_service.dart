// lib/services/reverse_geocoding_service.dart
// Layanan reverse geocoding dari koordinat GPS menjadi nama jalan, kelurahan,
// kecamatan, dan kota menggunakan OpenStreetMap Nominatim (tanpa data dummy).

import 'dart:convert';
import 'package:http/http.dart' as http;

class ReverseGeocodingResult {
  final bool success;
  final String formattedAddress;
  final String street;
  final String kelurahan;
  final String kecamatan;
  final String city;
  final String? errorMessage;

  const ReverseGeocodingResult({
    required this.success,
    this.formattedAddress = '',
    this.street = '',
    this.kelurahan = '',
    this.kecamatan = '',
    this.city = '',
    this.errorMessage,
  });

  factory ReverseGeocodingResult.fail(String message) => ReverseGeocodingResult(
        success: false,
        errorMessage: message,
      );
}

class ReverseGeocodingService {
  const ReverseGeocodingService();

  static const Duration _timeout = Duration(seconds: 10);

  Future<ReverseGeocodingResult> lookup({
    required double lat,
    required double lng,
  }) async {
    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/reverse',
      {
        'format': 'jsonv2',
        'lat': lat.toStringAsFixed(6),
        'lon': lng.toStringAsFixed(6),
        'zoom': '17',
        'addressdetails': '1',
        'accept-language': 'id',
      },
    );

    try {
      final response = await http
          .get(
            uri,
            headers: const {
              'User-Agent': 'BlastSafeApp/2.0 (BandarLampungFloodMitigation)',
              'Accept': 'application/json',
            },
          )
          .timeout(_timeout);

      if (response.statusCode != 200) {
        return ReverseGeocodingResult.fail(
          'Pencarian alamat gagal (HTTP ${response.statusCode}). Anda tetap dapat mengisi alamat secara manual.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return ReverseGeocodingResult.fail(
          'Format respons alamat tidak valid. Silakan isi alamat secara manual.',
        );
      }

      final addr = decoded['address'];
      final addressMap =
          addr is Map ? Map<String, dynamic>.from(addr) : <String, dynamic>{};

      final road = _firstNonEmpty([
        addressMap['road'],
        addressMap['street'],
        addressMap['pedestrian'],
        addressMap['footway'],
        addressMap['residential'],
      ]);
      final kelurahan = _firstNonEmpty([
        addressMap['village'],
        addressMap['suburb'],
        addressMap['quarter'],
        addressMap['neighbourhood'],
        addressMap['hamlet'],
      ]);
      final kecamatan = _firstNonEmpty([
        addressMap['city_district'],
        addressMap['subdistrict'],
        addressMap['district'],
        addressMap['county'],
      ]);
      final city = _firstNonEmpty([
        addressMap['city'],
        addressMap['town'],
        addressMap['municipality'],
        addressMap['state_district'],
      ]);

      final parts = <String>[
        if (road.isNotEmpty) road,
        if (kelurahan.isNotEmpty) 'Kel. $kelurahan',
        if (kecamatan.isNotEmpty)
          kecamatan.toLowerCase().startsWith('kec')
              ? kecamatan
              : 'Kec. $kecamatan',
        if (city.isNotEmpty) city,
      ];

      final fallbackDisplay =
          (decoded['display_name']?.toString() ?? '').trim();
      final formatted = parts.isNotEmpty ? parts.join(', ') : fallbackDisplay;

      if (formatted.isEmpty) {
        return ReverseGeocodingResult.fail(
          'Alamat tidak ditemukan untuk koordinat ini. Silakan isi alamat secara manual.',
        );
      }

      return ReverseGeocodingResult(
        success: true,
        formattedAddress: formatted,
        street: road,
        kelurahan: kelurahan,
        kecamatan: kecamatan,
        city: city,
      );
    } catch (_) {
      return ReverseGeocodingResult.fail(
        'Gagal terhubung ke layanan pencarian alamat. Periksa koneksi atau isi alamat secara manual.',
      );
    }
  }

  String _firstNonEmpty(List<dynamic> candidates) {
    for (final c in candidates) {
      final text = (c?.toString() ?? '').trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }
}
