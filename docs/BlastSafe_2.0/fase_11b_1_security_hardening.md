# FASE 11B.1 — Laporan Security & Deployment Hardening AI Moderation

**Basis Commit Awal:** `ec7b315` (`feat/blastsafe-2.0`)  
**Cakupan:** Perbaikan blocker keamanan, privasi, job claim atomik, kuota Free Tier, dan pre-commit assertions sebelum penerapan Cloud.

---

## 1. Perbaikan Blocker yang Diterapkan

| Area | Temuan Audit Sebelumnya | Perbaikan Fase 11B.1 |
|---|---|---|
| **Feature Flag & Privacy Guard** | Tidak ada `AI_MODERATION_ENABLED` & `AI_MODERATION_MODE=fixture_only` di server; laporan warga berisiko terkirim ke Gemini Free Tier | Ditambahkan `AI_MODERATION_ENABLED` (default `false`) dan `AI_MODERATION_MODE=fixture_only` di `ai-moderate-report/index.ts`. Pada `fixture_only`, hanya admin aktif yang diizinkan dan laporan wajib lolos `private.ai_fixture_allowlist` (`ai_verify_fixture_allowlist`). Video dibatasi maks 15 detik (`extractMp4DurationSeconds`). |
| **Autentikasi & Otorisasi** | Pemeriksaan user hanya lewat `user_roles` | Menggunakan helper kanonik `is_active_admin()` dan `is_verified_active_citizen()`, menolak akun diblokir/belum verifikasi, memvalidasi bentuk/panjang `report_id`, melarang `media_url` arbitrer, serta mengikat `media_object_key` ke `author_id` & `report_id`. |
| **Atomic Job Claim & Idempotency** | Idempotency berasal dari input client tanpa lock job | Ditambahkan tabel `private.ai_moderation_jobs` + RPC `ai_claim_moderation_job(p_report_id, p_model_version, p_content_hash, p_lease_seconds)` dengan `job_key` server-side (`report_id:model:content_hash`) dan lease 60 detik untuk mencegah duplicate/concurrent Gemini calls serta pemulihan job macet. |
| **Free Tier Quota Hardening** | Belum ada batas 200.000 input TPM & parameter kuota belum di-clamp | `consume_ai_moderation_quota` kini mengunci dan membatasi parameter (`<= 12` RPM, `<= 450` RPD reset Pacific Time, `<= 200.000` input TPM, `<= 5/jam` per user), menghitung estimasi konservatif token sebelum request, mencatat setiap retry (tanpa retry HTTP 429), dan merekonsiliasi `usageMetadata` via `ai_record_token_usage`. |
| **RPC Error Handling** | Fallback tidak memeriksa error RPC penyimpanan | `recordRecommendationStrict` memeriksa `rpcErr` pada `ai_record_recommendation`; jika DB gagal, mengembalikan HTTP `500 DB_PERSISTENCE_FAILED` (tidak mengembalikan HTTP 200 palsu). |
| **Migrasi 012 & Assertions** | Fixture SQL tidak membuat `auth.users`, memakai `'Banjir'`, dan belum menguji cross-report/concurrent claim/final state | `02f_pre_commit_assertions_012.sql` membuat fixture di `auth.users`, memakai kategori `'banjir'`, `idempotency_key` valid, menguji concurrent job claim, perlindungan state `rejected`, cross-report idempotency rejection, dan batas kuota, serta membersihkan seluruh fixture sebelum commit. |

---

## 2. Hasil Pengujian Runtime Lokal

| Pengujian | Status | Keterangan |
|---|---|---|
| `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` | **PASS** | Exit code `0`, zero compile/analyze errors. |
| `flutter test test/gemini_ai_moderation_11b_test.dart test/ai_moderation_test.dart test/admin_management_test.dart test/forum_report_test.dart` | **PASS** | 24/24 test lulus (mencakup 13 skenario mock Gemini, kuota, timeout, HTTP 429, JSON invalid, idempotency, otorisasi, anti-PII, dan pencegahan auto-publish/auto-reject). |
| `deno check` / `deno test` (`index_test.ts`) | **NOT TESTED** | Deno CLI tidak terpasang di environment Windows lokal (`Get-Command deno` tidak ditemukan). |
| Integrasi PostgreSQL Lokal 001–012 & Concurrent SQL Test | **NOT TESTED** | Tidak dijalankan pada PostgreSQL lokal terpisah pada sesi ini; seluruh assertion SQL 012 telah disiapkan pada `02f_pre_commit_assertions_012.sql` untuk dieksekusi atomik sebelum commit. |

---

## 3. Kesiapan Penerapan Cloud

Migrasi `012` **belum diterapkan** ke Supabase Cloud `blastsafe-app` dan Edge Function `ai-moderate-report` **belum di-deploy**. Menunggu persetujuan Anda untuk tahap penerapan Cloud.
