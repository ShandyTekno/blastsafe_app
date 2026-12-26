# Fase 12D — Release Blocker Resolution & User Acceptance Testing

- **Tanggal:** 2026-12-26
- **Branch:** `feat/blastsafe-2.0`
- **Project Cloud:** `blastsafe-app` (`coniuymxbmntkzwxdfez`)
- **Perangkat Uji Fisik:** Infinix X6853 (`11541704B7001062`)

---

## 1. Status Penyelesaian Keempat Release Blocker

| # | Release Blocker | Status | Bukti Verifikasi |
|---|---|---|---|
| 1 | **Android Release Signing** | **RESOLVED** | `android/app/build.gradle.kts` membaca `android/key.properties` (git-ignored) & memblokir release build tanpa keystore. `apksigner verify --print-certs` pada `app-arm64-v8a-release.apk` (`30.2 MB`): `CN=BlastSafe, OU=Development, O=BlastSafe, L=Bandar Lampung, ST=Lampung, C=ID` (`SHA-256: a5de50ed68d72eb20720fbcc94fe43cde29e8f315b308bb87d53dfd53516c6f0`), bukan debug keystore. |
| 2 | **Self-Service Account Deletion** | **RESOLVED** | Migrasi Cloud `014` diterapkan & terverifikasi. Edge Function `delete-account` (`109 kB`, `verify_jwt: true`) ter-deploy ke `coniuymxbmntkzwxdfez`. Klien (`AuthRepository`, `AuthController`, `settings_screens.dart`) mewajibkan `"HAPUS AKUN"` + reautentikasi, membersihkan cache lokal, dan menghapus data + Storage + `auth.users` secara terotorisasi. |
| 3 | **Admin TOTP MFA & Enforcement** | **RESOLVED** | `is_active_admin()` di Migrasi `014` mewajibkan `aal2` jika admin sudah memverifikasi faktor TOTP (tanpa mengunci admin sebelum mendaftar). `AdminSecuritySettingsScreen` mendukung `enroll`, `challengeAndVerify`, `unenroll`, serta prosedur pemulihan via Supabase Dashboard; `EmailLoginScreen` memverifikasi TOTP saat login admin. |
| 4 | **Eksklusi `assets/demo_11d/` dari APK Release** | **RESOLVED** | Task Gradle release menghapus `assets/demo_11d` dari `flutter_assets` release. Pemeriksaan ZIP `app-arm64-v8a-release.apk`: **`demo_11d_count=0`**, sementara `flutter test` tetap lulus. |

---

## 2. Final Security Verification (Signed Release APK)
- **Signing Certificate:** `CN=BlastSafe, OU=Development, O=BlastSafe, L=Bandar Lampung, ST=Lampung, C=ID` (release keystore).
- **Pemindaian Secret `libapp.so` (`app-arm64-v8a-release.apk`):**
  - `GEMINI_API_KEY`: `0`, `AI_OUTBOX_WORKER_SECRET`: `0`, `service_role`: `0`, `PGPASSWORD`: `0`, `AIzaSy`: `0`, `sb_secret_`: `0`.
- **Aset Debug/Demo:** `demo_11d_count=0` di APK release; `AdminModerationController` terkunci `kDebugMode`.
- **Network Security:** Cleartext hanya untuk `127.0.0.1`, `localhost`, dan `10.0.2.2`.
- **AI Flags:** `AI_MODERATION_ENABLED=false`, `AI_AUTO_PUBLISH_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`.

---

## 3. Hasil Flutter Analyze & Flutter Test
- `flutter analyze --no-pub`: **0 error, 0 warning** (`53 info`).
- `flutter test`: **71/71 passed** (`All tests passed!`).
- **Uji Migrasi Lokal Terisolasi (`001–014` + `02h_pre_commit_assertions_014.sql`):** `LOCAL_MIGRATIONS_001_TO_014_AND_ASSERTIONS_PASS`.

---

## 4. Pengujian Aktual Signed Release APK pada Infinix X6853 (`11541704B7001062`)
- **Instalasi & Startup:**
  - `app-arm64-v8a-release.apk` (`30.2 MB`) berhasil diinstal ke `11541704B7001062`.
  - Cold start: **`1,646 ms`** (`WaitTime: 1,677 ms`), Warm start: **`405 ms`**.
- **Screenshot Aktual APK Release (Light Mode):**
  - Beranda (`fase_12d_home_light.png`): Logo BlastSafe, status kecamatan `Aman`, ringkasan situasi (`3 Laporan Aktif`, `4 Shelter Siap`, `128 Sisa Kapasitas`, `1/1 CCTV Terdaftar`), mini map `© OpenStreetMap`, dan shelter terdekat tampil bersih.
  - Peta (`fase_12d_peta_light.png`): Tile OpenStreetMap, search bar, filter chip, marker shelter/CCTV/laporan, dan tombol Daftar Shelter/CCTV tampil tanpa overflow.
  - Forum (`fase_12d_forum_light.png`): Feed diskusi warga, avatar aktual, waktu relatif, badge `Dipublikasikan oleh Admin`, like/komentar/bookmark/lokasi tampil rapi.
  - Pusat Darurat (`fase_12d_darurat_light.png`): Terkonfirmasi dapat diakses dalam **Mode Tamu** tanpa login (`SOS 112`, BPBD, BASARNAS, PSC 119, Damkar, Polresta).

---

## 5. Checklist UAT (Unit/Widget + Backend vs Perangkat Fisik)

| Skenario UAT | Unit/Widget & Backend | Perangkat Fisik (`11541704B7001062`) |
|---|---|---|
| Auth Gateway, Mode Tamu, & Pusat Darurat tanpa login | PASS (`auth_profile_test`, `fase_12c_security_audit_test`) | **PASS** (terverifikasi pada `app-arm64-v8a-release.apk`) |
| Beranda, Status Kecamatan, Ringkasan Situasi, Mini Map | PASS (`public_core_test`, `admin_management_test`) | **PASS** (`fase_12d_home_light.png`) |
| Peta Interaktif, Layer Filter, Marker, Atribusi OSM | PASS (`public_core_test`, `responsive_layout_test`) | **PASS** (`fase_12d_peta_light.png`) |
| Forum Warga, Badge Publikasi, Interaksi | PASS (`forum_report_test`) | **PASS** (`fase_12d_forum_light.png`) |
| Penghapusan Akun Mandiri (`delete-account` + Migrasi 014) | **PASS** (Cloud migration 014 + Edge Function deployed + lokal assertions) | Siap diuji manual oleh pengguna dengan akun fixture |
| Admin TOTP MFA (`aal2` enforcement + UI enroll/recovery) | **PASS** (Cloud migration 014 `aal1`/`aal2` assertions + `ADM-05`) | Siap diuji manual oleh Admin pada `Pengaturan Keamanan` |
| Dark Mode | PASS (`design_system_preview_test`, `ss_10b3_*_dark.png`) | Terverifikasi pada sesi sebelumnya; siap dicek ulang manual di perangkat |
