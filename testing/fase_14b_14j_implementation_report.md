# BlastSafe 2.0 — Laporan Implementasi Fase 14B–14J

**Tanggal:** 27 Desember 2026  
**Branch:** `feat/blastsafe-2.0`  
**Status Pengujian:** **`NOT TESTED`** (sesuai batasan tahap implementasi: tidak menjalankan `flutter analyze`, `dart analyze`, `flutter test`, `flutter run`, build APK, emulator, atau ADB).

---

## 1. Status Masing-Masing Fase

| Fase | Judul | Status Implementasi | Status Pengujian |
|---|---|---|---|
| **14B** | Penambahan Shelter Nyata | **IMPLEMENTED** (audit Cloud selesai; skrip cleanup & upsert shelter nyata siap dijalankan) | **NOT TESTED** |
| **14C** | Pengaduan Infrastruktur & Kesiapsiagaan | **IMPLEMENTED** | **NOT TESTED** |
| **14D** | Informasi Kondisi Akses Jalan | **IMPLEMENTED** (UI, model, filter, & draft migrasi 015 siap) | **NOT TESTED** |
| **14E** | Peningkatan Informasi Cuaca (BMKG + Open-Meteo) | **IMPLEMENTED** | **NOT TESTED** |
| **14F** | Redesign Beranda Informatif | **IMPLEMENTED** | **NOT TESTED** |
| **14G** | Floating Navigation & Gesture Kembali Android | **IMPLEMENTED** | **NOT TESTED** |
| **14H** | Push Notification Supabase + FCM | **IMPLEMENTED** (konfigurasi Gradle, `FcmPushService`, Edge Function, & migrasi siap; flag push tetap nonaktif) | **NOT TESTED** |
| **14I** | Redesign Profil & Pengaturan | **IMPLEMENTED** | **NOT TESTED** |
| **14J** | UI Polish Forum Warga (Identitas 2 Baris) | **IMPLEMENTED** | **NOT TESTED** |

---

## 2. Daftar File yang Dibuat dan Diperbarui

### File Baru
- [`lib/services/open_meteo_service.dart`](../lib/services/open_meteo_service.dart) — Integrasi prakiraan per jam, peluang hujan, dan prakiraan 3 hari Open-Meteo (paket gratis nonkomersial).
- [`supabase/migrations/20261227000015_fase_14_road_access_shelters_and_fcm.sql`](../supabase/migrations/20261227000015_fase_14_road_access_shelters_and_fcm.sql) — Draft migrasi non-destruktif untuk metadata shelter (14B), `road_access_status` & RPC 24 jam `get_active_road_access_reports` / `admin_resolve_road_access` (14D), serta preferensi notifikasi granular & `revoke_my_device_tokens` (14H/14I).
- [`supabase/functions/send-push-fcm/index.ts`](../supabase/functions/send-push-fcm/index.ts) — Edge Function pengiriman FCM HTTP v1 menggunakan OAuth2 service account, preferensi pengguna, retry terbatas, dan pembersihan token invalid.
- [`supabase/cloud/sync_real_shelters_14b.ps1`](../supabase/cloud/sync_real_shelters_14b.ps1) — Skrip idempoten untuk menghapus 4 shelter dummy exact ID dan menambahkan 7 lokasi nyata Bandar Lampung (tanpa foto dummy; `image_url = null`).

### File Diperbarui
- [`pubspec.yaml`](../pubspec.yaml) — Menambahkan `firebase_core: ^3.12.1` dan `firebase_messaging: ^15.2.4` (tanpa Firebase Analytics/Auth).
- [`android/settings.gradle.kts`](../android/settings.gradle.kts) & [`android/app/build.gradle.kts`](../android/app/build.gradle.kts) — Mendaftarkan plugin `com.google.gms.google-services` (`4.4.2`) sesuai Kotlin DSL.
- [`lib/core/models/blast_models.dart`](../lib/core/models/blast_models.dart) — Menambahkan `RoadAccessStatus` dan `RoadAccessFreshness`.
- [`lib/features/public_data/public_data_repository.dart`](../lib/features/public_data/public_data_repository.dart) — Menambahkan `roadAccessStatus`, `roadAccessResolvedAt`, `isActiveRoadDisruption` pada `PublicReportItem`.
- [`lib/features/public_data/public_data_controller.dart`](../lib/features/public_data/public_data_controller.dart) — Memperbaiki auto-load cuaca agar tidak menunggu GPS selesai, integrasi paralel Open-Meteo, serta getter `activeRoadDisruptions`.
- [`lib/features/weather/weather_detail_screen.dart`](../lib/features/weather/weather_detail_screen.dart) — Auto-fetch di `initState`, grafik peluang hujan per jam, puncak peluang hujan, prakiraan 3 hari, peringatan dini, serta dukungan Light/Dark Mode.
- [`lib/features/emergency/emergency_screen.dart`](../lib/features/emergency/emergency_screen.dart) — Section terpisah **Pengaduan Infrastruktur & Lingkungan** (Dinas PU, DLH, BPBD, SP4N-LAPOR!) dan konfirmasi isi pesan sebelum membagikan lokasi darurat.
- [`lib/features/guides/guides_screen.dart`](../lib/features/guides/guides_screen.dart) — Melengkapi 10 topik panduan banjir offline + tab interaktif **Tas Siaga** dengan progres dan penyimpanan lokal `SharedPreferences`.
- [`lib/features/report_submission/create_report_screen.dart`](../lib/features/report_submission/create_report_screen.dart) — Menambahkan field opsional `Kondisi Akses Jalan` pada laporan Banjir / Potensi Banjir.
- [`lib/features/forum/forum_models.dart`](../lib/features/forum/forum_models.dart), [`forum_controller.dart`](../lib/features/forum/forum_controller.dart), [`forum_screen.dart`](../lib/features/forum/forum_screen.dart) — Menambahkan field `roadAccessStatus` dan filter chip `Akses Jalan`.
- [`lib/core/widgets/blast_feed_post.dart`](../lib/core/widgets/blast_feed_post.dart) — Mengubah header identitas penulis menjadi dua baris (`Nama Akun` tebal di atas, `@username · Waktu` lebih kecil & sekunder di bawah).
- [`lib/features/home/home_screen.dart`](../lib/features/home/home_screen.dart) — Urutan Beranda baru, menghapus badge angka Shelter & CCTV di Menu Akses Cepat, mengubah Ringkasan Situasi Wilayah menjadi 1 unified card 2×2 non-interaktif, serta menambahkan section `Kondisi Akses Jalan` dan `Pantauan CCTV`.
- [`lib/app/shells/warga_shell.dart`](../lib/app/shells/warga_shell.dart) & [`lib/app/shells/admin_shell.dart`](../lib/app/shells/admin_shell.dart) — Floating rounded bottom navigation bar (Light/Dark Mode) dan `PopScope` gesture kembali (tab kembali ke Beranda/Dashboard; root menampilkan dialog `Keluar dari BlastSafe?`).
- [`lib/features/notifications/fcm_push_service.dart`](../lib/features/notifications/fcm_push_service.dart) — Implementasi lengkap `FirebaseMessaging` (`getToken`, `onTokenRefresh`, `onMessage`, `onMessageOpenedApp`, `getInitialMessage`, `clearTokenOnLogout`) dengan guard `AppConfig.pushFcmEnabled`.
- [`lib/app/theme/theme_controller.dart`](../lib/app/theme/theme_controller.dart) & [`lib/features/profile/settings_screens.dart`](../lib/features/profile/settings_screens.dart) — Menambahkan opsi `Mengikuti Sistem` (Light/Dark/System), 5 switch notifikasi tersimpan ke `SharedPreferences` + Supabase, dan halaman `Tentang BlastSafe`.

---

## 3. Data Shelter Nyata & Pembersihan Dummy (Fase 14B)

### Data Dummy yang Dibersihkan (Exact ID dari Audit Cloud `public.shelter`)
1. `shl_1798219443229` — *GSG Teknokra* (alamat dummy `"Jl. akjnnsjs"`).
2. `1778090420472` — *Gedung Tua TK Al-Anwar* (okupansi 150 > kapasitas 120, nomor dummy `"082529"`, koordinat duplikat).
3. `1778170351841` — *Lapangan PU Universitas Teknokrat Indonesia* (koordinat `-5.41621, 105.327` tidak sesuai lokasi kampus).
4. `1778047528092` — *Titik Evakuasi Srengsem* (nomor telepon dummy `"08362172"`).

### 7 Lokasi Nyata Bandar Lampung yang Disiapkan
*(Catatan: BPBD Kota Bandar Lampung menggunakan posko situasional pada fasilitas umum/kecamatan/masjid, bukan daftar shelter permanen dengan okupansi live; oleh karena itu `currentOccupancy` diset `0` dan `image_url` diset `null` untuk diunggah manual oleh Admin).*
1. `shl_bpbd_prov_lampung` — **Posko Utama BPBD Provinsi Lampung** (Jl. Jenderal Gatot Subroto No. 44, Pahoman, Enggal).
2. `shl_masjid_nurussalam_rajabasa` — **Masjid Nurussalam Rajabasa** (Jl. Kapten Abdul Haq, Rajabasa — riwayat pengungsian situasional).
3. `shl_masjid_baiturrahman_ts` — **Masjid Baiturrahman Tanjung Senang** (Jl. Tanjung Raya Permai No. 13 Blok R, Pematang Wangi).
4. `shl_kec_panjang` — **Pos Koordinasi Kantor Kecamatan Panjang** (Jl. Laksamana Yos Sudarso No. 61, Panjang Selatan).
5. `shl_kec_sukarame` — **Pos Koordinasi Kantor Kecamatan Sukarame** (Perumahan Korpri Blok B6, Sukarame).
6. `shl_pkor_wayhalim` — **Kompleks PKOR Way Halim** (Jl. Sumpah Pemuda / Jl. Sultan Agung, Way Halim).
7. `shl_gor_saburai` — **GOR Saburai Enggal** (Jl. Sriwijaya No. 1, Enggal).

---

## 4. Migrasi, Backend, & Status Konfigurasi FCM

1. **Migrasi SQL yang perlu diterapkan pada tahap verifikasi:**
   - `supabase/migrations/20261227000015_fase_14_road_access_shelters_and_fcm.sql`
2. **Skrip Shelter Cloud yang siap dijalankan:**
   - `.\supabase\cloud\sync_real_shelters_14b.ps1`
3. **Edge Function baru:**
   - `supabase/functions/send-push-fcm/index.ts` (deploy dengan `verify_jwt: true`).
4. **Status Konfigurasi FCM:**
   - `android/app/google-services.json` terverifikasi sesuai (`project_id: blastsafe-app`, `project_number: 967552250800`, `package_name: com.group.blastsafe`).
   - Plugin Google Services Gradle & `firebase_core`/`firebase_messaging` sudah terkonfigurasi.
   - **Backend secrets yang perlu dipasang sebelum mengaktifkan push:**
     - `FCM_PROJECT_ID=blastsafe-app`
     - `FCM_SERVICE_ACCOUNT_JSON=<JSON service account Firebase Admin SDK>`
     - `PUSH_FCM_ENABLED=false` (dipertahankan `false` sampai tahap uji FCM terkendali).
   - **Flutter flag:** `FEATURE_PUSH_FCM_ENABLED` tetap `false` secara default.
