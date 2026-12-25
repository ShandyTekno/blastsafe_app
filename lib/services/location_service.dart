import 'dart:async';
import 'package:geolocator/geolocator.dart';

class LocationService {
  /// Minta izin & ambil posisi user paling akurat & terbaru
  static Future<Position?> getCurrentPosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return null;
    }
    if (permission == LocationPermission.deniedForever) return null;

    Position? best;
    try {
      best = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
        timeLimit: const Duration(seconds: 12),
      );
    } catch (_) {
      best = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
    }

    // Jika akurasi awal masih kasar (>25m), sampling stream singkat untuk dapat titik lebih presisi.
    if (best.accuracy > 25) {
      StreamSubscription<Position>? sub;
      try {
        final completer = Completer<Position>();
        sub = Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 0,
          ),
        ).listen((pos) {
          if (best == null || pos.accuracy < best!.accuracy) {
            best = pos;
          }
          if (pos.accuracy <= 15 && !completer.isCompleted) {
            completer.complete(pos);
          }
        });
        await completer.future.timeout(
          const Duration(seconds: 4),
          onTimeout: () => best!,
        );
      } catch (_) {
      } finally {
        await sub?.cancel();
      }
    }

    return best;
  }

  /// Hitung jarak dalam km antara dua koordinat
  static double distanceInKm({
    required double fromLat,
    required double fromLng,
    required double toLat,
    required double toLng,
  }) {
    final meters = Geolocator.distanceBetween(fromLat, fromLng, toLat, toLng);
    return meters / 1000;
  }
}
