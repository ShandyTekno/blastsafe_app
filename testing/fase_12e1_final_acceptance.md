# Fase 12E.1 — Final Cloud Synchronization & Release Acceptance

- **Tanggal:** 26 Desember 2026 (`2026-12-26T23:20:18+07:00`)
- **Branch:** `feat/blastsafe-2.0` (tag `v2.0.0-rc.1` dipertahankan)
- **Project Cloud:** `blastsafe-app` (`coniuymxbmntkzwxdfez`)
- **APK Release Terpasang di Infinix X6853 (`11541704B7001062`):** `2.0.0` (`versionCode=2002`)

---

## 1. Redeploy & Verifikasi Cloud
- **Edge Functions Aktif (`verify_jwt: true`):**
  - `delete-account`: `ACTIVE`, `version: 2`, `109 kB` (termasuk rekursi cleanup `report_media_private`).
  - `ai-moderate-report`: `ACTIVE`, `version: 17`.
  - `route-directions`: `ACTIVE`, `version: 17`.
- **Feature Flags AI:**
  - `AI_MODERATION_ENABLED=false` (SHA-256 `fcbcf165908dd18a9e49f7ff27810176db8e9f63b4352213741664245224f8aa`)
  - `AI_AUTO_PUBLISH_ENABLED=false` (SHA-256 `fcbcf165908dd18a9e49f7ff27810176db8e9f63b4352213741664245224f8aa`)
  - `AI_MODERATION_MODE=fixture_only` (SHA-256 `06dbe10acd912197dbfa0c5239921d8aa55b665ced32ee769ddbed74d25b412f`)

---

## 2. Production Data Hygiene
- **Laporan Publik Uji (Soft-Removed via `admin_moderate_report`):**
  - `rep_1798259922548` (`erisandi345`, foto mouse) -> removed, audit log tercatat.
  - `rep_1798256687346` (`sandiahay08`, foto keyboard) -> removed, audit log tercatat.
- **Shelter Uji (Dihapus via REST RLS setelah verifikasi dummy & okupansi dinolkan):**
  - `shl_1798221788115` (`Kos Abi`, `type: "Gedung Gaguna"`, `capacity: 5`) -> dihapus.
- **Status Data Operasional Tersisa (`post_cleanup_verify`):**
  - `public_reports_count`: `0`
  - `shelters_summary`: `4` shelter valid (`Lapangan PU Universitas Teknokrat Indonesia`, `Gedung Tua TK Al-Anwar`, `Titik Evakuasi Srengsem`, `GSG Teknokra`), total sisa kapasitas `126 jiwa`.
  - `admin_audit_logs`: Tetap append-only (percobaan `POST` langsung via REST menghasilkan `403 Forbidden`, mengonfirmasi proteksi RLS).

---

## 3. UAT Penghapusan Akun Mandiri (`run_id: 585a5652`)
Dijalankan melalui [uat_delete_account_12e1.ps1](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/cloud/uat_delete_account_12e1.ps1) menggunakan akun fixture terisolasi (`fix12e1_585a5652@example.com`) dengan media di `avatars` dan `report_media_private`:
- `delete_account_response`: `{"ok": true, "deleted": {"ok": true, "deleted_reports": 0}}`
- `relogin_rejected_after_delete`: `true`
- `fixture_storage_remaining`: `0`
- `fixture_auth_remaining`: `0`
- `fixture_profile_remaining`: `0`

---

## 4. Ringkasan UAT Perangkat Fisik & Status Akhir (PASS / NOT TESTED)

| Skenario | Status | Keterangan |
|---|---|---|
| Instalasi `2.0.0+2` (`versionCode=2002`) di Infinix X6853 tanpa uninstall | **PASS** | Cold start `1,283 ms` |
| Beranda Light Mode (`2.0.0+2`) — composer `Lapor` inline, BMKG, shelter | **PASS** | `testing/fase_12e1_home_light.png` |
| Pembersihan Data Hygiene (`rep_1798259922548`, `rep_1798256687346`, `shl_1798221788115`) | **PASS** | `public_reports_count = 0`, `shelters = 4`, `remaining_capacity = 126` |
| UAT `delete-account` (`run_id: 585a5652`, `avatars` + `report_media_private`) | **PASS** | Sisa Storage/Auth/Profile = `0`, login ulang ditolak |
| Dark Mode pada build `2.0.0+2` di perangkat | **NOT TESTED** | Sebelumnya lulus di `10B.3`; belum diulang interaktif pada `2.0.0+2` |
| Admin TOTP MFA interaktif (`enroll`, login `aal2`, pemulihan) di perangkat | **NOT TESTED** | Terverifikasi di `02h_pre_commit_assertions_014.sql` + `ADM-05`, belum diuji interaktif di perangkat |

---

## 5. Keterbatasan Produksi & Kesiapan Demonstrasi
- **Status:** **BlastSafe 2.0 siap untuk demonstrasi proyek** pada `feat/blastsafe-2.0` dengan `2.0.0+2` (`v2.0.0-rc.1`).
- **Keterbatasan Terdokumentasi:** Push notification latar belakang (FCM) nonaktif, Phone OTP nonaktif, dan AI moderation produksi tetap nonaktif (`AI_MODERATION_ENABLED=false`, `AI_AUTO_PUBLISH_ENABLED=false`, `fixture_only`, tanpa billing).
