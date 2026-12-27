# Laporan Fase 15C.1 — Critical Hotfix Weather & Infinite Refresh

- **Tanggal**: 2026-12-27
- **Branch**: `feat/blastsafe-2.0`
- **Basis Commit**: `54350db`

---

## 1. Root Cause Analysis (Berdasarkan Kode & Probe API Aktual)

1. **Kode ADM4 Fallback Salah pada Initial Load (`PublicDataController.selectedDistrict`)**:
   - `_selectedDistrictId` default adalah `'18.71.05'`, tetapi fallback saat `_districts.isEmpty` memakai `name: 'Tanjung Karang Pusat'` dengan `bmkgAdm4Code: '18.71.05.1001'`.
   - Probe aktual ke `https://api.bmkg.go.id/publik/prakiraan-cuaca?adm4=18.71.05.1001` mengembalikan error koneksi (`The connection was closed unexpectedly`), sedangkan `https://api.bmkg.go.id/publik/prakiraan-cuaca?adm4=18.71.05.1002` (Tanjung Karang Timur, kode kanonik di `public_data_repository.dart`) mengembalikan `HTTP 200` (`t=26`, `hu=96`, `desc=Berawan`).
2. **Race Condition `_inFlightWeather` & `_weatherLoading`**:
   - `_inFlightWeather` dan `_inFlightWeatherAdm4` hanya menyimpan satu slot tunggal. Saat `weatherEarlyFuture` berjalan dengan `18.71.05.1001` lalu `_districts` selesai dimuat dan memicu permintaan baru dengan `18.71.05.1002`, permintaan kedua menimpa `_inFlightWeatherAdm4` dan permintaan pertama dapat mereset `_weatherLoading` atau tertahan.
3. **Pull-to-Refresh Tidak Memiliki Batas Waktu Total**:
   - `HomeScreenV2`'s `RefreshIndicator.onRefresh` memanggil `await pub.refreshAll()` + `await forum.loadFeed(...)` tanpa outer `.timeout(...)`, sementara `_refreshAllInternal()` menunggu `await weatherEarlyFuture` tanpa batas waktu total. Jika request jaringan lambat atau tertahan, indikator pull-to-refresh berputar terus.
4. **Ketergantungan `Future.wait` Tanpa Timeout Per-Provider**:
   - BMKG dan Open-Meteo ditunggu bersama di `_fetchWeatherForSelectedDistrictInternal()` tanpa timeout & error guard terpisah per API.

---

## 2. Perbaikan Diterapkan

- **`lib/features/public_data/public_data_controller.dart`**:
  - Memperbaiki fallback `selectedDistrict` menjadi `'18.71.05'`, `'Tanjung Karang Timur'`, `'18.71.05.1002'`.
  - Memisahkan deduplikasi per-ADM4 (`_inFlightWeatherByAdm4`) dan nomor urut request (`_weatherRequestSeq`) sehingga respons lama yang terlambat tidak menimpa state atau mengacaukan `_weatherLoading`.
  - Menjalankan BMKG (timeout 10s) dan Open-Meteo (timeout 9s) secara independen dengan error guard masing-masing; kegagalan salah satu API tidak menghalangi API lainnya.
  - Memberi batas waktu total pada `_refreshAllInternal()` (12s untuk data publik, 12s untuk cuaca awal, 12s untuk GPS) dan memastikan `_weatherLoading` & `_isLoading` selalu kembali `false` di `finally` / `whenComplete`.
- **`lib/services/bmkg_service.dart`**:
  - Batas waktu HTTP `6` detik per percobaan dengan maksimal 1x retry (2 percobaan total) + fallback cache lokal terakhir.
- **`lib/features/home/home_screen.dart`**:
  - Membatasi total `RefreshIndicator.onRefresh` dengan `.timeout(const Duration(seconds: 15))` agar spinner tidak pernah berputar tanpa batas.
  - Memperbaiki tampilan deskripsi banner cuaca agar membedakan `isWeatherLoading` vs gagal/unavailable, dan menampilkan tombol `Coba Lagi` hanya ketika cuaca gagal dimuat (`weatherUnavailable || (weather == null && !isWeatherLoading)`).

---

## 3. Hasil Pengujian Aktual

- **Live API Probe**:
  - `https://api.bmkg.go.id/publik/prakiraan-cuaca?adm4=18.71.05.1002` -> **`PASS`** (`HTTP 200`, `lokasi=Tanjungkarang Timur`, `t=26`, `hu=96`, `desc=Berawan`).
  - `https://api.open-meteo.com/v1/forecast?...` -> **`PASS`** (`HTTP 200`, `24` jam).
- **`flutter analyze --no-pub`**: **`PASS`** (`0` error, `61` info/warning).
- **`flutter test --no-pub -j 1 test/fase_15c1_weather_refresh_test.dart test/public_core_test.dart`**: **`PASS`** (**`13/13` test lulus**, mencakup default ADM4 `18.71.05.1002`, GPS ditolak, deduplikasi concurrent, timeout/failure tanpa cache + recovery, retensi cache, dan tombol `Coba Lagi`).
- **Pengujian Perangkat Fisik (Infinix X6853)**: **`NOT TESTED`** (menunggu build & instalasi APK oleh pengguna).
