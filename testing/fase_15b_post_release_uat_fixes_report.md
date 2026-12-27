# Laporan Fase 15B & 15B.1 — Post-Release UAT Fixes, Simplifikasi Shelter & Final Completeness Audit

- **Tanggal**: 2026-12-27
- **Branch**: `feat/blastsafe-2.0`
- **Basis Commit**: `b880ee0` -> `444e63a` -> Fase 15B.1
- **Status Umum**: `IMPLEMENTED` (Menunggu persetujuan pengujian terkonsolidasi & penerapan Migrasi 016)

---

## 1. Temuan Aktual Screenshot, Root Cause & Solusi (Fase 15B)

| Area | Temuan Aktual Screenshot | Root Cause | Solusi Diterapkan | Status |
|---|---|---|---|---|
| **Cuaca Beranda (`Beranda`)** | Menampilkan `--°` dan `Memuat cuaca BMKG...` saat dibuka pertama kali, padahal data tersedia di Detail Cuaca. | `PublicDataController._refreshAllInternal()` menunggu 6 query Supabase (15s) sebelum memanggil `fetchWeatherForSelectedDistrict()`; `BmkgService` timeout 5s tanpa retry; `_selectedDistrictId` tidak dipersistenkan; `_inFlightWeather` belum dide-duplikasi. | `fetchWeatherForSelectedDistrict()` dijalankan paralel sejak awal `_refreshAllInternal()`; `_selectedDistrictId` disimpan di `SharedPreferences`; `BmkgService` timeout 8s + 1x retry + fallback cache terakhir; tambah prakiraan per jam horizontal (WIB) & puncak peluang hujan langsung di Beranda. | `IMPLEMENTED` |
| **Ruang Kosong Beranda** | Ruang putih besar antara Menu Akses Cepat dan `Ringkasan Situasi Wilayah`. | Terdapat `const SizedBox(height: 108)` di dalam widget `_QuickShortcutCircle` (`lib/features/home/home_screen.dart`). | `const SizedBox(height: 108)` dihapus dari `_QuickShortcutCircle`; padding bawah dipindahkan ke `ListView` Beranda (`overlayBottomClearance + 96`). | `IMPLEMENTED` |
| **Mini Map Beranda** | Tampak marker shelter berwarna merah padahal lokasi operasional = `0`. | `_HomeMiniMapPreview` merender semua `pub.shelters` tanpa memfilter `s.isOperational`. | Filter diubah menjadi `pub.shelters.where((s) => s.isOperational && s.lat != 0 && s.lng != 0)`. | `IMPLEMENTED` |
| **CCTV WebView 16 Kamera** | Portal menampilkan `TIDAK ADA KAMERA DITEMUKAN` pada `TUGU JUANG LAMPU MERAH (PTZ)`. | (1) JS injection mengisi pencarian sebelum kartu kamera (`div.cursor-pointer`) selesai dimuat; (2) nama DB `TUGU JUANG LAMPU MERAH  (PTZ)` memiliki spasi ganda sedangkan JS mengirim spasi tunggal. | JS menunggu `div.cursor-pointer` termuat, memakai query bersih tanpa `(PTZ)`, mencocokkan nama dengan normalisasi spasi + fallback `cctv_<sourceId>`, mereset filter sekali jika perlu, mendukung Back Android (`PopScope`), dan memperbarui teks fallback. | `IMPLEMENTED` |
| **Floating Overlay Navbar** | Navbar kapsul memakai `Scaffold.bottomNavigationBar` putih solid dan ikon Darurat perisai. | `WargaShell` memakai `Scaffold.bottomNavigationBar` alih-alih `Stack` overlay, dan ikon tab Darurat memakai `Icons.shield_*`. | `WargaShell` diubah ke `Stack` dengan `Positioned` floating capsule `BackdropFilter` (`sigmaX: 12, sigmaY: 12`), tersembunyi saat keyboard terbuka, dan helper `WargaShell.overlayBottomClearance(context)`. | `IMPLEMENTED` |
| **Overlapping FAB Buat Laporan** | Tombol `Buat Laporan` di Forum tertutup di belakang floating navbar. | `ForumScreenV2` berada di dalam `WargaShell` dengan `extendBody: true` tanpa jarak overlay navbar. | `ForumScreenV2` memposisikan FAB di `WargaShell.overlayBottomClearance(context) + 14` dan padding list `navClearance + 88`. Kontrol bawah `MapScreen`, `EmergencyScreenV2`, dan `ProfileScreen` disesuaikan juga. | `IMPLEMENTED` |
| **Ikon Darurat** | Ikon perisai di navbar berbeda dengan Menu Akses Cepat. | Ketidaksinkronan ikon antara `WargaShell` dan `HomeScreenV2`. | Diseragamkan memakai `Icons.crisis_alert_outlined` / `Icons.crisis_alert_rounded` berwarna merah semantik (`AppColors.statusBahaya`). | `IMPLEMENTED` |
| **Halaman Darurat** | Duplikasi `BPBD Bandar Lampung` pada `Nomor Darurat Resmi` dan `BPBD Kota Bandar Lampung` pada `Pengaduan Infrastruktur & Lingkungan`. | Kontak darurat BPBD ikut masuk ke daftar pengaduan non-darurat. | Duplikasi BPBD di `Pengaduan Infrastruktur & Lingkungan` dihapus; Dinas PU & DLH ditandai jelas sebagai `Nomor Kantor`; SP4N-LAPOR! dipertahankan. | `IMPLEMENTED` |

---

## 2. Simplifikasi Shelter -> Lokasi Evakuasi (Fase 15B.1)

BlastSafe difokuskan sebagai aplikasi informasi, pemantauan, dan kesiapsiagaan banjir (bukan administrasi pengungsian):

- **Dihapus dari UI Warga & Admin**: Kapasitas maksimal, jumlah penghuni, sisa kapasitas, persentase keterisian, status penuh/hampir penuh, progress bar okupansi, form input kapasitas & penghuni, serta pemblokiran hapus berdasarkan `currentOccupancy > 0`.
- **Informasi yang Dipertahankan (`Shelter`)**: Nama lokasi, foto, alamat, kecamatan (`districtName`), koordinat, jarak dari pengguna, fasilitas (`facilities`), kontak pengelola (`phone`), status operasional, waktu verifikasi terakhir (`verifiedAt`), sumber informasi (`sourceInfo`), dan petunjuk arah.
- **Tiga Status Kanonik**:
  1. `Operasional` (`operationalStatus == 'active' && isVerifiedActive`) — hanya status ini yang direkomendasikan sebagai tujuan evakuasi aktif.
  2. `Belum terkonfirmasi` (`situational` atau belum terverifikasi).
  3. `Nonaktif` (`inactive`).
- **Tampilan Beranda**: Label `Shelter Tersedia` diubah menjadi **Lokasi Evakuasi** pada Ringkasan Situasi Wilayah dan **Lokasi Evakuasi Terdekat**.
- **Penyesuaian Backend Non-Destruktif (Migrasi `016`)**: Kolom legacy `capacity` dan `"currentOccupancy"` tetap dipertahankan di database; ditambah kolom opsional `district_name`, `facilities`, `source_info`, `verified_at`; dan fungsi `guard_shelter_integrity()` diperbarui agar tetap menjaga integritas nama/RLS/audit tanpa mewajibkan angka kapasitas/okupansi fiktif.

---

## 3. Audit Kelengkapan Fase 15B

- **Optimasi Performa**: Deduplikasi request cuaca (`_inFlightWeather` + memory cache TTL 5 menit di `BmkgService` & `OpenMeteoService`), `RepaintBoundary` pada mini map & `FlutterMap`, `BackdropFilter` terikat `ClipRRect` hanya pada area kapsul navbar, CCTV tanpa autoplay + disposal `WebViewController` (`about:blank` & pause video) saat halaman ditutup.
- **Struktur Profil & Pengaturan**: Lengkap mencakup Identitas (foto, nama, `@username`, edit profil), Aktivitas (`Laporan Saya` & `Tersimpan`), Akun/Keamanan/Privasi (info akun, ubah sandi, privasi, hapus akun), Pengaturan Aplikasi (`Notifikasi`, `Tampilan & Aksesibilitas`, `Lokasi & Izin`, `Penyimpanan & Cache`), Bantuan & Informasi (`Panduan`, `Bantuan & Masukan`, `Kebijakan Privasi`, `Tentang BlastSafe 2.0.0+2`), dan Keluar dengan dialog konfirmasi.
- **Font & Ukuran Teks**: `ThemeController` + `BlastSafeTheme` mendukung `Mode Terang` / `Mode Gelap` / `Mengikuti Sistem`, font `Plus Jakarta Sans` (default), `Roboto`, `Inter`, `Font Sistem`, serta skala `Kecil` / `Standar` / `Besar` / `Sangat Besar` di `MaterialApp.builder` (tanpa double-scaling) + `DisplayAccessibilityScreen` dengan pratinjau langsung dan tombol `Kembalikan ke Pengaturan Default`.
- **Gesture Kembali Android**: `WargaShell` `PopScope` kembali ke tab Beranda lalu konfirmasi keluar aplikasi; `CctvPortalWebViewScreen` `PopScope` memeriksa `_controller.canGoBack()` sebelum keluar; scroll horizontal prakiraan cuaca tidak memicu perintah keluar.
- **Identitas Forum Dua Baris**: `BlastFeedPost` menampilkan `Nama Akun` pada baris pertama dan `@username · waktu` pada baris kedua secara konsisten.
- **Kesiapan FCM**: `google-services.json` (`blastsafe-app` / `com.group.blastsafe`), `send-push-fcm` (`verify_jwt: true`), `FCM_SERVICE_ACCOUNT_JSON`, `FCM_PROJECT_ID`, dan pembersihan token saat logout (`clearTokenOnLogout` -> `user_device_tokens`) siap; `PUSH_FCM_ENABLED=false` dipertahankan hingga uji terkendali 1 perangkat.
- **5 Wilayah Rawan Banjir (24 Des 2026) & Migrasi Terkoordinasi `016`**:
  1. `Jalan Yos Sudarso` (Depan dealer Honda Trio, Panjang Utara, Kec. Panjang) — Sinar Lampung (`https://sinarlampung.co/2026/12/26/tiap-hujan-deras-sejumlah-ruas-jalan-bandarlampung-langganan-banjir/`).
  2. `Jalan Baru Bypass Panjang` (Kec. Panjang) — Kupas Tuntas (`https://kupastuntas.co/2026/12/24/hujan-deras-guyur-bandar-lampung-jalan-bypass-panjang-digenangi-banjir`).
  3. `Jalan Pramuka` (Kec. Rajabasa) — Lidik.id (`https://lidik.id/lampung/hujan-deras-rendam-jalan-pramuka-rajabasa-pengendara-motor-mogok`).
  4. `Jalan Lintas Sumatera, Campang Raya` (Kec. Sukabumi) — Helo Indonesia (`https://www.heloindonesia.com/peristiwa/53776/jalan-utama-banjir-di-tiga-kecamatan-bandarlampung-motor-mogok-dan-mobil-merayap`).
  5. `Kawasan Sodetan Pelindo` (Kec. Panjang) — Helo Indonesia (`https://www.heloindonesia.com/peristiwa/53770/bersihkan-sampah-codetan-drainase-ke-pelindo-tim-satgas-berhasil-lancarkan-kendaraan-di-panjang`).
  Seluruhnya tersimpan sebagai riwayat genangan 24 Des 2026 (marker oranye di Peta, section `Wilayah Rawan Banjir` di Beranda), bukan laporan banjir aktif.

---

## 4. Daftar File Diubah / Ditambahkan (Fase 15B & 15B.1)

- `lib/models/app_models.dart`, `lib/core/models/blast_models.dart`
- `lib/services/bmkg_service.dart`, `lib/services/open_meteo_service.dart`
- `lib/features/public_data/public_data_controller.dart`
- `lib/app/app.dart`, `lib/app/shells/warga_shell.dart`, `lib/app/theme/theme_controller.dart`, `lib/app/theme/app_theme.dart`
- `lib/features/home/home_screen.dart`, `lib/features/map/map_screen.dart`, `lib/features/forum/forum_screen.dart`
- `lib/features/shelters/shelter_list_screen.dart`, `lib/features/emergency/emergency_screen.dart`
- `lib/features/cctv/cctv_portal_webview_screen.dart`, `lib/features/cctv/cctv_screens.dart`
- `lib/features/profile/profile_screen.dart`, `lib/features/profile/settings_screens.dart`, `lib/features/onboarding/onboarding_screen.dart`
- `lib/features/admin/dashboard/admin_dashboard_screen.dart`, `lib/features/admin/management/admin_manage_screen.dart`, `lib/features/admin/management/admin_management_controller.dart`, `lib/features/admin/management/admin_crud_screens.dart`
- `test/public_core_test.dart`
- `supabase/migrations/016_flood_prone_zones.sql` *(draft terkoordinasi, belum diterapkan ke Cloud)*

---

## 5. Status Pengujian & Blocker (`NOT TESTED`)

- [ ] `flutter analyze` & `flutter test` setelah Fase 15B.1 (`NOT TESTED`)
- [ ] Penerapan Migrasi `016_flood_prone_zones.sql` ke Supabase Cloud setelah pengujian lokal (`NOT TESTED`)
- [ ] Pengujian perangkat fisik (Infinix X6853): Beranda cuaca/spacing, CCTV WebView 16 kamera, floating navbar + FAB Forum, Tampilan & Aksesibilitas, Lokasi Evakuasi yang disederhanakan, 5 Wilayah Rawan Banjir, dan uji FCM 1 perangkat (`NOT TESTED`)
