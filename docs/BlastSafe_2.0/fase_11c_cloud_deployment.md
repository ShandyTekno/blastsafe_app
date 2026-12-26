# FASE 11C — Cloud Migration & Gemini API Deployment

**Status:** SELESAI (Gemini AI tetap **NONAKTIF**, menunggu persetujuan pengguna untuk masuk ke **Fase 11D — Live Fixture Testing**).  
**Target Project:** `blastsafe-app` (`coniuymxbmntkzwxdfez`, `production`).  
**Branch:** `feat/blastsafe-2.0` (mulai dari commit `61016c2`).

---

## 1. Preflight (Read-Only)
- **Git:** Branch `feat/blastsafe-2.0` berada pada commit `61016c2` dengan working tree terlacak bersih.
- **Migration History Sebelum 11C:** `20261225000001`–`20261225000006` dan `20261226000008`–`20261226000011` tercatat pada remote; `20261226000012` belum diterapkan (`remote: ""`).
- **Edge Functions Sebelum 11C:** Hanya `route-directions` (`ACTIVE`, `verify_jwt: true`) yang terpasang.

---

## 2. Fase 11C.1 — Cloud Migration 012
- Dijalankan secara manual oleh pengguna menggunakan `.\supabase\cloud\run_cloud_migration_012.ps1` dalam satu transaksi (`--single-transaction`, `ON_ERROR_STOP=1`).
- Seluruh pre-commit assertions (`02f_pre_commit_assertions_012.sql`) dan post-commit verification lulus.
- **Verifikasi Read-Only (`npx supabase migration list --linked`):** `20261226000012` kini tercatat aktif di remote (`"remote":"20261226000012"`).

---

## 3. Fase 11C.2 — Secrets (Tanpa Nilai Rahasia)
- Dipasang melalui Supabase Dashboard oleh pengguna dan diverifikasi keberadaannya via `npx supabase secrets list --project-ref coniuymxbmntkzwxdfez`:
  - `AI_MODERATION_ENABLED` (terpasang, bernilai `false`, `updated_at: 2026-12-26T08:06:03.725Z`)
  - `AI_MODERATION_MODE` (terpasang, bernilai `fixture_only`, `updated_at: 2026-12-26T08:06:03.725Z`)
  - `GEMINI_API_KEY` (terpasang, nilai tidak ditampilkan, `updated_at: 2026-12-26T08:06:03.725Z`)

---

## 4. Fase 11C.3 — Edge Function Deployment & Smoke Test
- **Deploy:** `npx supabase functions deploy ai-moderate-report --project-ref coniuymxbmntkzwxdfez --yes` berhasil (`status: ACTIVE`, `version: 1`, `verify_jwt: true`, `script size: 122 kB`).
- **Keberadaan Fungsi (`npx supabase functions list`):**
  - `ai-moderate-report`: `ACTIVE` (`verify_jwt: true`, version `1`)
  - `route-directions`: tetap `ACTIVE` (`verify_jwt: true`, version `4`)
- **Smoke Test `ai-moderate-report` (Tanpa JWT):** HTTP `401` (JWT gateway aktif menolak request tanpa autentikasi).
- **Smoke Test `ai-moderate-report` (Dengan JWT Sah, AI Nonaktif):**
  ```json
  {"ok":true,"skipped":true,"reason_code":"AI_MODERATION_DISABLED"}
  ```
  Tidak ada panggilan ke Gemini API.
- **Smoke Test `route-directions` (Tanpa JWT):** HTTP `401` (fungsi routing tetap aktif dan terlindungi JWT).
- **Flutter Feature Flag ([app_config.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/app/configuration/app_config.dart#L50-L53)):** `FEATURE_AI_MODERATION_ENABLED` tetap `defaultValue: false`; alur laporan warga dan moderasi manual admin tidak diubah.

---

## 5. Batasan yang Dipatuhi
- Tidak mengaktifkan billing Gemini maupun fitur AI moderation (`AI_MODERATION_ENABLED=false`, `FEATURE_AI_MODERATION_ENABLED=false`).
- Tidak mengirim laporan warga nyata ke Gemini.
- Tidak mengubah UI/UX maupun mengaktifkan auto-publish/auto-reject.
- Berhenti dan menunggu persetujuan pengguna sebelum masuk **Fase 11D**.
