# Fase 11I — Automated AI Moderation & Intelligent Auto-Publishing (E2E Verification)

- **Tanggal:** 2026-12-26 21:25 WIB (`2026-12-26T14:25:13+00:00`)
- **Run ID:** `1b7b8017`
- **Project Cloud:** `blastsafe-app` (`coniuymxbmntkzwxdfez`)
- **Edge Function:** `ai-moderate-report` (`verify_jwt: true`, `AI_MODERATION_MODE=fixture_only`, `GEMINI_MODEL=gemini-3.5-flash-lite`)

## 1. Arsitektur Keamanan Scheduler & Worker
- **Scheduler:** `pg_cron` (`blastsafe_ai_outbox_worker`, `* * * * *`, `jobid: 2`, `active: true`) memicu `pg_net` (`net.http_post`) hanya ketika terdapat job `queued` / `retry_scheduled` di `private.ai_moderation_outbox`.
- **Autentikasi Worker:** Menggunakan secret khusus `AI_OUTBOX_WORKER_SECRET` (256-bit) yang disimpan di Supabase Vault (`ai_outbox_worker_secret`) dan Edge Function Secrets.
  - `pg_net` mengirim `Authorization: Bearer <ANON_KEY>` (memenuhi `verify_jwt: true` gateway tanpa pernah mengirim `service_role_key` melalui antrean HTTP `pg_net`).
  - Payload kanonik `jsonb_build_object('action', 'process_outbox')::text` ditandatangani dengan HMAC-SHA256 bertimestamp (`x-worker-timestamp` toleransi ±120s, `x-worker-signature` constant-time).
  - Request `process_outbox` tanpa HMAC valid ditolak dengan `401 INVALID_WORKER_SIGNATURE`.

## 2. Hasil Pengujian Terkendali (Outbox Otomatis via `pg_cron` + `pg_net`)
Pengujian dilakukan menggunakan akun warga terverifikasi dengan 2 fixture sintetis bebas PII (`rep_fix11i_1b7b8017_comp` dan `rep_fix11i_1b7b8017_vid`) melalui pipeline `finalize_report_upload()`, tanpa pemicu manual admin maupun terminal. Kedua job selesai otomatis dalam **40 detik**.

| Report ID | Media | Outbox | Decision | Kategori | Confidence | Publication State | Source | Official Verification | Token Usage |
|---|---|---|---|---|---:|---|---|---|---|
| `rep_fix11i_1b7b8017_comp` | Foto komputer (tidak relevan) | `completed` (`attempts: 1`) | `IRRELEVANT` | `tidak_relevan` | `0.99` | `pending_admin` | `none` | `unverified` | `1276` (`1212` in / `64` out) |
| `rep_fix11i_1b7b8017_vid` | Video banjir (relevan) | `completed` (`attempts: 1`) | `RELEVANT` | `banjir` | `0.90` | `published` | `ai` | `unverified` | `610` (`548` in / `62` out) |

### Audit Log
- `action`: `ai_auto_publish`
- `target_id`: `rep_fix11i_1b7b8017_vid`
- `reason`: `Auto-publish AI (RELEVANT, confidence >= 0.85, kategori konsisten)`
- `after_state`: `{"publication_state": "published", "publication_source": "ai", "official_verification": "unverified"}`
- `rep_fix11i_1b7b8017_comp` tetap ditahan pada `pending_admin` (tidak pernah auto-reject).

## 3. Verifikasi Unit & Cleanup
- `deno check index.ts index_test.ts && deno test --allow-env index_test.ts`: **21 passed, 0 failed**.
- Setelah pengujian selesai, `AI_MODERATION_ENABLED` dan `AI_AUTO_PUBLISH_ENABLED` dikembalikan dan diverifikasi `false`.
- Seluruh fixture DB dan object Storage pengujian telah dibersihkan.
