# Laporan Fase 15B — Post-Release UAT Fixes, Real Data & UI/UX Final Polish

- **Tanggal**: 2026-12-27
- **Branch**: `feat/blastsafe-2.0`
- **Basis Commit**: `b880ee0`
- **Status Umum**: `IMPLEMENTED` (Menunggu persetujuan pengujian terkonsolidasi di perangkat)

---

## 1. Temuan Aktual Screenshot, Root Cause & Solusi

| Area | Temuan Aktual Screenshot | Root Cause | Solusi Diterapkan | Status |
|---|---|---|---|---|
| **Cuaca Beranda (`Beranda`)** | Menampilkan `--°` dan `Memuat cuaca BMKG...` saat dibuka pertama kali, padahal data tersedia di Detail Cuaca. | `PublicDataController._refreshAllInternal()` menunggu 6 query Supabase (timeout 15s) sebelum memanggil `fetchWeatherForSelectedDistrict()`; `BmkgService` memakai timeout 5s tanpa retry; `_selectedDistrictId` tidak dipersistenkan; `_inFlightWeather` belum dide-duplikasi. | `fetchWeatherForSelectedDistrict()` dijalankan paralel sejak awal `_refreshAllInternal()`; `_selectedDistrictId` disimpan di `SharedPreferences`; `BmkgService` timeout 8s + 1 retry terbatas + pertahankan cache terakhir; tambah prakiraan per jam horizontal (WIB) & puncak peluang hujan langsung di Beranda. | `IMPLEMENTED` |
| **Ruang Kosong Beranda** | Ruang putih besar antara Menu Akses Cepat (`Shelter`, `CCTV`, `Panduan`, `Darurat`) dan `Ringkasan Situasi Wilayah`. | Terdapat `const SizedBox(height: 108)` di dalam widget `_QuickShortcutCircle` (`lib/features/home/home_screen.dart`). | `const SizedBox(height: 108)` dihapus dari `_QuickShortcutCircle`; padding bawah dipindahkan ke `ListView` Beranda (`overlayBottomClearance + 96`). | `IMPLEMENTED` |
| **Mini Map Beranda** | Tampak marker shelter berwarna merah padahal `Shelter Tersedia` = `0`. | `_HomeMiniMapPreview` merender semua `pub.shelters` tanpa memfilter `s.isOperational`. | Filter diubah menjadi `pub.shelters.where((s) => s.isOperational && s.lat != 0 && s.lng != 0)`. | `IMPLEMENTED` |
| **CCTV WebView 16 Kamera** | Portal menampilkan `TIDAK ADA KAMERA DITEMUKAN` pada `TUGU JUANG LAMPU MERAH (PTZ)`. | (1) JS injection mengisi pencarian sebelum kartu kamera (`div.cursor-pointer`) selesai dimuat; (2) nama DB `TUGU JUANG LAMPU MERAH  (PTZ)` memiliki spasi ganda sedangkan JS mengirim spasi tunggal sehingga filter literal portal gagal. | JS menunggu `div.cursor-pointer` termuat, memakai query bersih tanpa `(PTZ)`, mencocokkan baris dengan normalisasi spasi + fallback `cctv_<sourceId>`, mereset filter sekali jika perlu, mendukung tombol Back Android di WebView (`PopScope`), dan memperbarui teks fallback `CctvDetailScreen`. | `IMPLEMENTED` |
| **Floating Overlay Navbar** | Navbar kapsul memakai `Scaffold.bottomNavigationBar` dengan background putih solid dan ikon Darurat perisai. | `WargaShell` memakai `Scaffold.bottomNavigationBar` alih-alih `Stack` overlay, dan ikon tab Darurat memakai `Icons.shield_*`. | `WargaShell` diubah ke `Stack` dengan `Positioned` floating capsule `BackdropFilter` (`sigmaX: 12, sigmaY: 12`), margin adaptif, tersembunyi otomatis saat keyboard terbuka, dan helper `WargaShell.overlayBottomClearance(context)`. | `IMPLEMENTED` |
| **Overlapping FAB Buat Laporan** | Tombol `Buat Laporan` di Forum tertutup di belakang floating navbar. | `ForumScreenV2` berada di dalam `WargaShell` dengan `extendBody: true` tanpa memperhitungkan tinggi overlay navbar. | `ForumScreenV2` memposisikan FAB di atas `WargaShell.overlayBottomClearance(context) + 14` dan memberi padding bawah list `navClearance + 88`. Kontrol bawah `MapScreen`, `EmergencyScreenV2`, dan `ProfileScreen` disesuaikan juga. | `IMPLEMENTED` |
| **Ikon Darurat** | Ikon perisai di navbar berbeda dengan Menu Akses Cepat dan kurang menggambarkan layanan darurat. | Ketidaksinkronan ikon antara `WargaShell` dan `HomeScreenV2`. | Diseragamkan memakai `Icons.crisis_alert_outlined` / `Icons.crisis_alert_rounded` berwarna merah semantik (`AppColors.statusBahaya`). | `IMPLEMENTED` |
| **Profil, Pengaturan, Font & Ukuran Teks** | Pengaturan Tampilan hanya bottom sheet tema; belum ada pilihan font, ukuran teks, pratinjau langsung, atau pembersih cache. | `ThemeController` belum menyimpan preferensi font & skala teks; `SettingsHubScreen` belum memiliki layar khusus Aksesibilitas. | `ThemeController` & `BlastSafeTheme` mendukung tema (`Terang`/`Gelap`/`Sistem`), font (`Plus Jakarta Sans` default, `Roboto`, `Inter`, `Font Sistem`), dan ukuran teks (`Kecil`, `Standar`, `Besar`, `Sangat Besar`) tanpa skala ganda di `MaterialApp.builder`. Ditambah `DisplayAccessibilityScreen` dengan pratinjau langsung + tombol reset default, serta menu `Penyimpanan & Cache` dan `Bantuan & Masukan`. | `IMPLEMENTED` |
| **Shelter Nyata** | 0 shelter tersedia di aplikasi warga karena seluruh kandidat berstatus nonaktif. | Belum ada penetapan operasional/kapasitas aktual oleh Admin/BPBD untuk 6 kandidat nyata & 3 baris legacy. | Status nonaktif dipertahankan secara jujur (`0` operasional); `ShelterListScreen` membedakan kondisi `0 shelter operasional` dengan kegagalan pengambilan data (`pub.loadError`). | `IMPLEMENTED` |
| **5 Wilayah Rawan Banjir** | Belum tampil section riwayat rawan banjir 24 Des 2026 di Beranda dan Peta. | Belum ada model dan layer peta khusus untuk riwayat genangan terdokumentasi. | Ditambahkan `FloodProneZone`, 5 titik koridor jalan terdokumentasi (24 Des 2026) dengan sumber berita resmi, section **Wilayah Rawan Banjir** di Beranda, filter `Rawan Banjir` + marker oranye riwayat di `MapScreen`, dan draft migrasi non-destruktif `016_flood_prone_zones.sql`. | `IMPLEMENTED` |
| **Halaman Darurat** | Duplikasi `BPBD Bandar Lampung` pada `Nomor Darurat Resmi` dan `BPBD Kota Bandar Lampung` pada `Pengaduan Infrastruktur & Lingkungan`. | Kontak darurat BPBD ikut masuk ke daftar pengaduan non-darurat. | Duplikasi BPBD di `Pengaduan Infrastruktur & Lingkungan` dihapus; Dinas PU & DLH ditandai jelas sebagai `Nomor Kantor`; SP4N-LAPOR! dipertahankan. | `IMPLEMENTED` |
| **Forum Warga** | Audit tata letak identitas penulis dan aksi. | Sudah dua baris di `BlastFeedPost` (`Nama Akun` di atas `@username · waktu`), hanya FAB overlap yang bermasalah. | Identitas dua baris terverifikasi; overlap FAB diperbaiki. | `IMPLEMENTED` |

---

## 2. Daftar File yang Diubah / Ditambahkan

- `lib/services/bmkg_service.dart`
- `lib/services/open_meteo_service.dart`
- `lib/features/public_data/public_data_controller.dart`
- `lib/core/models/blast_models.dart`
- `lib/features/home/home_screen.dart`
- `lib/features/cctv/cctv_portal_webview_screen.dart`
- `lib/features/cctv/cctv_screens.dart`
- `lib/app/shells/warga_shell.dart`
- `lib/features/forum/forum_screen.dart`
- `lib/features/map/map_screen.dart`
- `lib/features/shelters/shelter_list_screen.dart`
- `lib/features/emergency/emergency_screen.dart`
- `lib/features/profile/profile_screen.dart`
- `lib/features/profile/settings_screens.dart`
- `lib/app/theme/theme_controller.dart`
- `lib/app/theme/app_theme.dart`
- `lib/app/app.dart`
- `supabase/migrations/016_flood_prone_zones.sql` *(draft migrasi baru, belum diterapkan ke Cloud)*

---

## 3. Sumber 5 Lokasi Wilayah Rawan Banjir (24 Desember 2026)

1. **Jalan Yos Sudarso** (`Depan dealer Honda Trio, Panjang Utara`, Kec. Panjang) — Sinar Lampung (`https://sinarlampung.co/2026/12/26/tiap-hujan-deras-sejumlah-ruas-jalan-bandarlampung-langganan-banjir/`).
2. **Jalan Baru Bypass Panjang** (Kec. Panjang) — Kupas Tuntas (`https://kupastuntas.co/2026/12/24/hujan-deras-guyur-bandar-lampung-jalan-bypass-panjang-digenangi-banjir`).
3. **Jalan Pramuka** (Kec. Rajabasa) — Lidik.id (`https://lidik.id/lampung/hujan-deras-rendam-jalan-pramuka-rajabasa-pengendara-motor-mogok`).
4. **Jalan Lintas Sumatera, Campang Raya** (Kec. Sukabumi) — Helo Indonesia (`https://www.heloindonesia.com/peristiwa/53776/jalan-utama-banjir-di-tiga-kecamatan-bandarlampung-motor-mogok-dan-mobil-merayap`).
5. **Kawasan Sodetan Pelindo** (Kec. Panjang) — Helo Indonesia (`https://www.heloindonesia.com/peristiwa/53770/bersihkan-sampah-codetan-drainase-ke-pelindo-tim-satgas-berhasil-lancarkan-kendaraan-di-panjang`).

Seluruhnya ditandai sebagai **riwayat genangan 24 Des 2026** dengan koordinat koridor perkiraan (`hasApproximateCoordinates: true`), tidak dihitung sebagai laporan aktif maupun gangguan jalan 24 jam, dan tidak memicu notifikasi darurat.

---

## 4. Status Cloud, Schema & Konfigurasi FCM

- **Supabase Cloud**: Migrasi `015` aktif; `016_flood_prone_zones.sql` masih berstatus draft lokal (belum diterapkan ke Cloud).
- **Feature Flags Backend**: `PUSH_FCM_ENABLED=false`, `AI_MODERATION_ENABLED=false`, `AI_AUTO_PUBLISH_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`.
- **FCM Readiness**: `google-services.json` (`blastsafe-app` / `com.group.blastsafe`), `send-push-fcm` (`verify_jwt: true`), `FCM_PROJECT_ID`, dan `FCM_SERVICE_ACCOUNT_JSON` terpasang; `FcmPushService.clearTokenOnLogout` terhubung ke `NotificationController.onLogout`.

---

## 5. Keterbatasan, Blocker & Checklist Pengujian Perangkat (`NOT TESTED`)

Seluruh perubahan kode pada Fase 15B berstatus **`IMPLEMENTED` / `NOT TESTED`** pada perangkat fisik karena tahap build/run/ADB ditahan sesuai instruksi checkpoint:

- [ ] `flutter analyze` & targeted widget tests setelah revisi Fase 15B (`NOT TESTED`)
- [ ] Beranda: cuaca BMKG + prakiraan per jam Open-Meteo langsung tampil tanpa `--°`, tidak ada ruang putih besar, mini map tidak menampilkan marker shelter nonaktif (`NOT TESTED`)
- [ ] CCTV WebView: verifikasi seluruh 16 kamera termasuk `TUGU JUANG LAMPU MERAH  (PTZ)` terbuka dan video berjalan (`NOT TESTED`)
- [ ] Floating overlay navbar frosted glass + FAB `Buat Laporan` tidak tertutup + ikon Darurat konsisten (`NOT TESTED`)
- [ ] Tampilan & Aksesibilitas: Light/Dark/Sistem, Font, Ukuran Teks, dan Pratinjau Langsung tanpa overflow (`NOT TESTED`)
- [ ] Wilayah Rawan Banjir (5 titik) di Beranda & Peta + halaman Darurat tanpa duplikasi BPBD (`NOT TESTED`)
- [ ] Uji FCM terkendali 1 perangkat uji (setelah APK release final dibangun & diinstal) (`NOT TESTED`)
