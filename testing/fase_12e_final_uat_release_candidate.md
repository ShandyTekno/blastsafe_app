# Fase 12E — Final UAT, Application Polish & Release Candidate (`v2.0.0-rc.1`)

- **Tanggal:** 26 Desember 2026
- **Branch:** `feat/blastsafe-2.0`
- **Versi:** `2.0.0+2` (`v2.0.0-rc.1`)
- **Project Cloud:** `blastsafe-app` (`coniuymxbmntkzwxdfez`)

---

## 1. Final UI/UX Polish
- **Beranda (`lib/features/home/home_screen.dart`):**
  - Menghapus `FloatingActionButton.extended('Lapor')` yang menutupi tombol `Lihat Semua` pada bagian `Update Warga Terbaru`, menggantinya dengan composer inline `"Laporkan kondisi banjir atau hujan di sekitar Anda..."` yang rapi dan tidak menutupi konten.
  - Menambahkan tombol `Coba Lagi` pada banner BMKG ketika `weatherUnavailable = true`.
  - Mempertahankan label jujur `'Lokasi belum aktif'` pada shelter ketika GPS belum tersedia.
- **Account Deletion Storage Cleanup (`supabase/functions/delete-account/index.ts`):**
  - Menambahkan bucket `report_media_private` (beserta rekursi subfolder `<user_id>/<report_id>/`) ke alur penghapusan objek Storage milik pengguna yang dihapus.

---

## 2. Production Data Hygiene (Menunggu Persetujuan Mutasi Cloud)
Berdasarkan audit read-only pada Supabase Cloud `blastsafe-app`:
- **Laporan Publik Uji / Tidak Relevan (foto mouse & keyboard pada Forum Warga):**
  - `rep_1798259922548` (`erisandi345`, `potensi_banjir`: `"Hujan turun deras pasti bakal banjir ini, lok bawah pom campang"`)
  - `rep_1798256687346` (`sandiahay08`, `banjir`: `"tes aja gimana lah"`)
- **Shelter Uji:**
  - `shl_1798221788115` (`Kos Abi`, kapasitas `5`)
- **Data Operasional Valid (dipertahankan):**
  - Shelter: `1778170351841` (`Lapangan PU Universitas Teknokrat Indonesia`), `1778090420472` (`Gedung Tua TK Al-Anwar`), `1778047528092` (`Titik Evakuasi Srengsem`), `shl_1798219443229` (`GSG Teknokra`).
  - CCTV: `e169c897-77bb-4ff0-bc6d-e1b04d43b7a7` (`Jembatan Millenial`).

*Catatan:* Belum ada data Cloud yang dihapus pada tahap ini; eksekusi pembersihan menunggu persetujuan eksplisit pengguna.

---

## 3. Final Release Build (`2.0.0+2` / `v2.0.0-rc.1`)

| Varian APK (`--split-per-abi`) | Ukuran (Bytes / MB) | SHA-256 Checksum |
|---|---:|---|
| `app-armeabi-v7a-release.apk` | `29,538,711` (`28.2 MB`) | `5dda3f74ee14623be572a5cd34c1382327c5e112e7ddaf92fea3765d3075089d` |
| `app-arm64-v8a-release.apk` | `31,686,439` (`30.2 MB`) | `e4035634f913ca739e56d1610fc5b390761f350ed0949b0416484b3887dc78fd` |
| `app-x86_64-release.apk` | `33,144,613` (`31.6 MB`) | `ab79f81f207f3856b132716f821b9565e658d5e5edca15c9eac50ab9fe022a50` |

- **Sertifikat Signing (`apksigner verify --print-certs`):**
  - `Signer #1 certificate DN: CN=BlastSafe, OU=Development, O=BlastSafe, L=Bandar Lampung, ST=Lampung, C=ID`
  - `SHA-256 digest: a5de50ed68d72eb20720fbcc94fe43cde29e8f315b308bb87d53dfd53516c6f0`
- **Verifikasi Isi APK:** `demo_11d_count=0`, `0` secret backend.
- **`flutter analyze --no-pub`:** **0 error, 0 warning** (`53 info`).
- **`flutter test`:** **71/71 passed**.

---

## 4. Checklist Final (PASS / FAIL / NOT TESTED)

| Komponen / Skenario | Unit/Widget & Backend | Perangkat Fisik (`11541704B7001062`) |
|---|---|---|
| Splash, Onboarding, Mode Tamu, Pusat Darurat | **PASS** (`71/71` Flutter tests) | **PASS** (diverifikasi di `12D` pada APK release) |
| Beranda (polish composer `Lapor` & BMKG retry) | **PASS** (`public_core_test`, `flutter analyze`) | **NOT TESTED** untuk build `2.0.0+2` (ADB `11541704B7001062` terputus saat instalasi ulang) |
| Peta, Shelter, CCTV, Forum, Light/Dark Mode | **PASS** (`public_core_test`, `forum_report_test`, `design_system_preview_test`) | **PASS** (Light Mode diverifikasi di `12D`; Dark Mode diverifikasi di `10B.3`) |
| AI Outbox Scheduler (`pg_cron` + `pg_net` HMAC) | **PASS** (Fase `11I` `run_id 1b7b8017`, `2/2` dalam 40 detik) | N/A (pipeline server-side) |
| Migrasi 001–014 & Pre-Commit Assertions | **PASS** (`014` Cloud + `001–014` lokal terisolasi) | N/A |
| `delete-account` (`report_media_private` update) | **NOT TESTED** setelah edit terbaru (menunggu persetujuan deploy ulang) | **NOT TESTED** |
| Admin TOTP MFA (`aal2`) & Pemulihan | **PASS** (`02h_pre_commit_assertions_014.sql` + `ADM-05`) | **NOT TESTED** secara interaktif pada perangkat |

---

## 5. Keterbatasan Produksi & Prosedur Cadangan
- **Fitur Belum Aktif:** Push notification latar belakang (FCM), Phone OTP, dan AI moderation produksi (`AI_MODERATION_ENABLED=false`, `AI_AUTO_PUBLISH_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`).
- **Kesiapan AI Privat:** Arsitektur `AiProviderAdapter` pada `supabase/functions/ai-moderate-report/index.ts` siap disambungkan ke model BlastSafe AI Engine lokal tanpa mengubah skema database, outbox, maupun dashboard admin.
- **Backup & Keystore:** Backup database menggunakan `pg_dump` / Supabase CLI ke lokasi terenkripsi di luar Git; `android/app/blastsafe-release.jks` dan `android/key.properties` wajib dicadangkan offline secara terpisah oleh pemilik proyek tanpa pernah di-commit.
- **Dokumen Pendukung:** `RELEASE_NOTES_2.0.md`, `USER_GUIDE.md`, `ADMIN_GUIDE.md`, dan `testing/fase_12c_security_privacy_audit.md` (Privacy Policy & Terms of Use).
