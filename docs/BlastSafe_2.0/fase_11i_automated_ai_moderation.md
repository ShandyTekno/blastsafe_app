# FASE 11I — Automated AI Moderation & Intelligent Auto-Publishing

**Branch:** `feat/blastsafe-2.0`  
**Status:** Implementasi lokal & verifikasi terisolasi selesai; **menunggu persetujuan pengguna sebelum migrasi Cloud 013 & deploy Edge Function**.  
**Feature Flags Default:** `AI_MODERATION_ENABLED=false`, `AI_AUTO_PUBLISH_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`, `FEATURE_AI_MODERATION_ENABLED=false`, billing Gemini nonaktif.

---

## 1. Audit Hasil Pengujian Fase 11H (`fase_11h_e2e_results.json`)

- `rep_1798277406108`: `is_video=false`, `decision=RELEVANT`, `detected_category=hujan`, `confidence=0.95`, `status=completed`, `publication_state=pending_admin`, `recommendation_only=true`, `token_usage={prompt: 1244, candidates: 60, total: 1304}`.
- `rep_1798277481907`: `is_video=false`, `decision=IRRELEVANT`, `detected_category=tidak_relevan`, `confidence=0.98`, `status=completed`, `publication_state=pending_admin`, `recommendation_only=true`, `token_usage={prompt: 1242, candidates: 68, total: 1310}`.
- **Catatan Penting:** Kedua objek pada log 11H berjenis gambar (`is_video=false`). Pengujian video melalui aplikasi Android belum terbukti pada sesi 11H dan tetap menjadi target pengujian wajib saat 11I diterapkan.

---

## 2. Arsitektur Pipeline Otomatis & Durable Server-Side

1. **Durable Outbox (`20261226000013_durable_ai_outbox_and_auto_publish.sql`):**
   - `finalize_report_upload()` secara atomik menambahkan baris ke `private.ai_moderation_outbox` (`status='queued'`) dalam transaksi yang sama saat laporan menjadi `pending_validation`, tanpa bergantung pada client `unawaited(...)` atau terminal lokal.
   - `ai_claim_outbox_batch()` (`service_role` only) mengambil batch memakai `FOR UPDATE SKIP LOCKED`, menaikkan `attempts` (maks 3), dan menerbitkan `worker_token` + `lease_expires_at`.
   - `ai_complete_outbox_job()` memverifikasi `worker_token` dan memindahkan laporan ke `pending_admin` apabila seluruh retry gagal (`failed_fallback`).
2. **Intelligent Auto-Publishing (`ai_record_recommendation` & `index.ts`):**
   - Dikendalikan oleh flag terpisah `AI_AUTO_PUBLISH_ENABLED` (default `false`).
   - Laporan **hanya** dipublikasikan otomatis (`publication_state='published'`, `publication_source='ai'`, `official_verification='unverified'`) jika **semua** syarat terpenuhi: `AI_AUTO_PUBLISH_ENABLED=true`, `status='completed'`, `decision='RELEVANT'`, `confidence >= 0.85`, dan `detected_category == report.category`.
   - `NEEDS_REVIEW`, `IRRELEVANT`, timeout, error, dan kuota habis tetap masuk `pending_admin` (tidak pernah auto-reject, tidak pernah mengubah status banjir resmi kecamatan atau mengirim broadcast darurat).
   - Auto-publish mencatat audit log `ai_auto_publish` pada `public.admin_audit_logs`.

---

## 3. Evaluasi Opsi Provider AI Lokal (Produksi Tanpa Biaya API)

Untuk mengatasi batasan *Gemini API Free Tier (Unpaid Services)* yang melarang pengiriman data pribadi/warga nyata karena input digunakan untuk pelatihan & peninjauan manusia:
- **Opsi yang Dievaluasi:** Menjalankan model vision-language open-weights (mis. **Qwen2.5-VL-7B** atau **Gemma 3 Vision**) melalui **Ollama / vLLM** di server backend privat milik sendiri di belakang adapter provider yang sama.
- **Kelebihan:** Biaya API Rp0 per request, 100% media & deskripsi warga tetap berada di infrastruktur sendiri (kepatuhan privasi PII), tanpa batas RPD pihak ketiga.
- **Kebutuhan:** Membutuhkan server dengan GPU/VRAM memadai (min. 8–16 GB VRAM untuk model terkuantisasi) serta pengamanan jaringan privat antara Supabase Edge Function dan server inferensi.

---

## 4. Hasil Pengujian Lokal Fase 11I

| Pengujian | Hasil | Detail |
|---|---|---|
| `deno check` & `deno test --no-prompt index_test.ts` | **PASS** | **19 passed, 0 failed** (termasuk verifikasi `AI_AUTO_PUBLISH_ENABLED=true/false`) |
| PostgreSQL 17 Terisolasi (`001–013` + `02g_pre_commit_assertions_013.sql`) | **PASS** | Verifikasi `to_regprocedure`, `SECURITY DEFINER`, `search_path=''`, hak akses `service_role`, outbox `SKIP LOCKED`, fencing token, auto-publish, dan `IRRELEVANT` tetap `pending_admin` |
| Uji Kuota Sliding-Window & Concurrency 2 Sesi | **PASS** | `QUOTA_AND_SEED_OK`; Sesi 1 `claimed`, Sesi 2 `already_claimed` |
| `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` & `flutter test --no-pub` | **PASS** | **65 passed, 0 failed** |
| Penerapan Migrasi 013 & Deploy Edge Function ke Cloud | **NOT TESTED** | Menunggu persetujuan pengguna |

---

## 5. Permintaan Persetujuan Sebelum Eksekusi Cloud
1. Menjalankan `.\supabase\cloud\run_cloud_migration_013.ps1` ke Supabase Cloud `blastsafe-app`.
2. Memasang secret `AI_AUTO_PUBLISH_ENABLED=false` dan men-deploy ulang `ai-moderate-report` (`verify_jwt: true`).
3. Menjalankan uji terkendali foto & video sintetis bebas PII untuk memverifikasi alur video + outbox sebelum melanjutkan ke **Fase 12B**.
