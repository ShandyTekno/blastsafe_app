# FASE 11B.2 — Final Backend Validation & Deployment Readiness

**Status:** SIAP DEPLOY (menunggu persetujuan eksplisit pengguna untuk menjalankan migrasi 012 & deploy Edge Function ke Supabase Cloud `blastsafe-app`).  
**Branch:** `feat/blastsafe-2.0`  
**Model Target:** `gemini-3.5-flash-lite` (Free Tier, `recommendation_only`).  
**Default Flags:** `AI_MODERATION_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`, `FEATURE_AI_MODERATION_ENABLED=false`.

---

## 1. Perbaikan Blocker yang Diselesaikan

### A. Fail-Closed Privacy Guard (`supabase/functions/ai-moderate-report/index.ts`)
- Menolak seluruh nilai `AI_MODERATION_MODE` selain `fixture_only` (termasuk `production`, typo, atau string kosong) dengan HTTP `403 INVALID_AI_MODERATION_MODE` sebelum memanggil Supabase/Gemini.
- Hanya admin aktif (`is_active_admin() = true`) yang dapat memicu worker.
- Validasi `ai_verify_fixture_allowlist` dijalankan tanpa jalur bypass; flag nonaktif, mode invalid, akun ditolak, dan fixture di luar allowlist menghasilkan **0 panggilan Gemini**.
- Handler HTTP dipisahkan ke `export async function handleModerationRequest(req, deps)` dengan `if (import.meta.main) serve(...)` agar dapat diuji langsung oleh `index_test.ts`.

### B. Validasi Media & Canonical Object Key (`index.ts`)
- `isCanonicalMediaObjectKey`: mewajibkan prefix `<author_id>/` dan segmen file yang cocok eksak dengan `<report_id>` (mencegah tabrakan substring seperti `rep_1` vs `rep_10` serta path traversal).
- `validateMp4Container`: parser ISO BMFF yang memvalidasi keberadaan box `ftyp`, `moov`, dan `mvhd` dengan durasi positif `<= 15` detik; media korup atau melebihi 15 detik langsung dialihkan ke `fallback_manual` (`pending_admin`) tanpa memanggil Gemini.
- `validateImageMagicBytes`: memverifikasi header biner JPEG, PNG, dan WebP sesuai ekstensi.

### C. Migrasi 012, Fencing Token & Sliding-Window Quota (`20261226000012` & `02f_pre_commit_assertions_012.sql`)
- Tidak membuat migrasi 013; koreksi diterapkan langsung ke draft migrasi `20261226000012_ai_moderation_quota_and_recommendation.sql`.
- `private.ai_moderation_jobs` kini menyimpan `claim_token UUID` dan `attempt_count INTEGER` (maksimum 3 kali percobaan). `ai_claim_moderation_job` mengembalikan `JSONB` `{claim_status, claim_token}`.
- `ai_record_recommendation` menerima `p_claim_token UUID DEFAULT NULL`, menolak worker dengan token usang (`stale_claim` -> HTTP `409`), mengembalikan baris DB aktual saat `replay`, dan tidak pernah memalsukan `assessment` saat laporan sudah berstatus final (`published`/`rejected`/`removed` -> `save_status: finalized`, `assessment: null`).
- `consume_ai_moderation_quota` menggunakan `private.ai_moderation_request_log` berbasis **sliding window 60 detik** untuk batas `12 RPM` dan `200.000 input TPM`, ditambah `450 RPD` (zona waktu `America/Los_Angeles`) dan `5 request/jam per pengguna`.
- `02f_pre_commit_assertions_012.sql` memverifikasi signature eksplisit RPC via `to_regprocedure(...)` dan menyisipkan `private.rpc_context` (`report_state_mutation`) sebelum setiap insert fixture `report_capture_metadata`.

---

## 2. Hasil Pengujian Aktual (Fase 11B.2)

| Pengujian | Lingkungan | Hasil | Catatan |
|---|---|---|---|
| `deno check index.ts index_test.ts` | Docker `denoland/deno:alpine` | **PASS** | 0 error tipe TypeScript |
| `deno test --no-prompt index_test.ts` | Docker `denoland/deno:alpine` (mock deps, 0 panggilan eksternal) | **PASS** | **18 passed, 0 failed** (guard flag, invalid mode, auth/role, allowlist, HTTP 429, timeout, invalid JSON, DB 500, concurrent 202, stale token 409, finalized `assessment=null`, MP4/image validation) |
| Migrasi `001–012` + `02f_pre_commit_assertions_012.sql` | PostgreSQL 17 terisolasi (`public.ecr.aws/supabase/postgres:17.6.1.113`, `--single-transaction`) | **PASS** | Seluruh migrasi dan assertion lulus lalu container dibersihkan |
| Sliding-window quota (`5/jam`, `12 RPM`, `200k TPM`) | PostgreSQL 17 terisolasi | **PASS** | `QUOTA_AND_SEED_OK` |
| Concurrency 2 sesi `ai_claim_moderation_job` | PostgreSQL 17 terisolasi (2 job `psql` paralel) | **PASS** | Sesi 1 `claimed`, Sesi 2 `already_claimed` |
| `flutter analyze` & `flutter test` | Lokal Flutter | Dijalankan pada akhir Fase 11B.2 | Lihat ringkasan akhir |
| Supabase Cloud `blastsafe-app` & Gemini Live API | Cloud | **NOT TESTED** | Sesuai batasan: belum ada mutasi Cloud maupun deploy Edge Function sebelum persetujuan |

---

## 3. Checklist Kesiapan Deployment (Menunggu Persetujuan)

1. Jalankan `.\supabase\cloud\run_cloud_migration_012.ps1` untuk menerapkan migrasi 012 ke Supabase Cloud `blastsafe-app`.
2. Pasang secrets `GEMINI_API_KEY`, `AI_MODERATION_ENABLED=false`, dan `AI_MODERATION_MODE=fixture_only`.
3. Deploy Edge Function `ai-moderate-report`.
4. Daftarkan fixture sintetis bebas PII ke `private.ai_fixture_allowlist` sesuai panduan di [gemini_ai_moderation_setup.md](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/docs/BlastSafe_2.0/gemini_ai_moderation_setup.md).
5. Aktifkan pengujian terkendali hanya selama verifikasi, lalu kembalikan `AI_MODERATION_ENABLED=false` setelah selesai.
