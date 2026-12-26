# FASE 11A — Arsitektur & Audit Moderasi AI Gemini (`BlastSafe 2.0`)

**Status:** Desain & Audit Arsitektur (Belum Diimplementasikan / Belum Di-deploy)  
**Basis Kode:** Branch `feat/blastsafe-2.0`, commit `90fc5e8`  
**Target Provider:** Google Gemini API Free Tier (`gemini-3.5-flash-lite`)  
**Batas Kuota Provider:** 15 RPM · 250.000 TPM · 500 RPD · Target Biaya: Rp0

---

## 1. Hasil Audit Infrastruktur Existing

| Komponen | Lokasi Aktual | Status Saat Ini | Kesiapan & Celah untuk Fase 11B |
|---|---|---|---|
| **Feature Flag** | `lib/app/configuration/app_config.dart` (`AppConfig.aiModerationEnabled`) | `false` (default) | Siap. Tetap `false` sampai Fase 11B siap diuji. |
| **Tabel `ai_assessments`** | `supabase/migrations/20261225000001_blastsafe_2_0_foundation.sql` (baris 221–230) | Sudah ada (`report_id`, `idempotency_key` UNIQUE, `outcome`, `reason_codes` JSONB, `model_version`, `policy_version`, `created_at`) | Siap secara dasar. Pada Fase 11B perlu kolom opsional (`decision`, `detected_category`, `confidence`, `analysis_reason`, `recommendation_only`, `token_usage`) agar alasan & keyakinan AI tersimpan terstruktur. |
| **RLS `ai_assessments`** | `supabase/migrations/20261225000004_ai_moderation_audit.sql` (baris 34–42) | Aktif (`is_active_admin()` atau pemilik laporan) | Siap. Tidak ada akses publik/anon. |
| **RPC `ai_apply_assessment`** | `supabase/migrations/20261225000004_ai_moderation_audit.sql` (baris 46–130) | `SECURITY DEFINER`, hanya `service_role`, idempotent, tidak menimpa `pending_admin`/`published`/`rejected`/`removed` | **Catatan penting:** Saat ini `p_outcome = 'pass'` langsung memindahkan state ke `'published'`. Pada tahap pengujian Fase 11B (mode rekomendasi), worker wajib mempertahankan state `pending_admin` (tidak auto-publish) dan tidak pernah auto-reject. |
| **RPC `admin_moderate_report`** | `supabase/migrations/20261225000004_ai_moderation_audit.sql` & `007` | Memisahkan `publish_manual`, `official_verify`, `reject`, `remove` + mencatat `moderation_actions` | Siap. Tidak perlu diubah. |
| **Upload & Finalisasi** | `lib/features/forum/forum_repository.dart` (`finalize_report_upload`) | Mengunggah ke bucket privat/terproteksi lalu memanggil RPC `finalize_report_upload` -> `pending_validation` | Siap. Setelah `finalize_report_upload`, jika `AppConfig.aiModerationEnabled == true`, Flutter dapat memanggil Edge Function `ai-moderate-report` secara non-blocking. |
| **Edge Function Draft** | `supabase/functions/ai-moderate-report/index.ts` | Baru berisi interface `AiModerationInput`, `AiStructuredAssessment`, `UnconfiguredAiAdapter`, dan helper validasi | Belum memiliki `serve(...)` HTTP handler, verifikasi JWT, adapter Gemini API, pembacaan media Storage, maupun pembatas kuota DB. |
| **Pola Rate Limit & Kuota** | `supabase/functions/route-directions/index.ts` + Migrasi `010` (`consume_routing_quota`) | Sudah terbukti di produksi (`route-directions`) untuk rate limit per pengguna + kuota harian global | Dapat direplikasi polanya untuk `consume_ai_moderation_quota` (12 RPM, 450 RPD, per-user limit). |
| **UI Moderasi Admin** | `lib/features/admin/moderation/admin_reports_screen.dart` & `report_ai_review_detail_screen.dart` | Menyembunyikan skor AI saat `aiModerationEnabled == false`; memisahkan Setujui Publikasi vs Verifikasi Resmi | Siap. Di Fase 11B tinggal menampilkan `decision` (`RELEVANT`/`NEEDS_REVIEW`/`IRRELEVANT`), `detected_category`, `confidence`, dan `analysis_reason` saat flag aktif. |

---

## 2. Diagram Arsitektur AI Moderation

```mermaid
flowchart LR
    U["Aplikasi Flutter (Warga)"] -->|"1. Upload media + finalize_report_upload()"| DB[("Supabase DB & Storage")]
    U -->|"2. Invoke POST (JWT + report_id + idempotency_key)"| EF["Edge Function: ai-moderate-report"]
    EF -->|"3. Validasi JWT, kepemilikan, status laporan & idempotency"| DB
    EF -->|"4. Cek kuota global (12 RPM / 450 RPD) & per-user"| Q[("PostgreSQL Quota RPC")]
    Q -->|"Kuota habis / limit"| FB["Fallback: pending_admin (Moderasi Manual)"]
    EF -->|"5. Ambil media via service_role & sanitasi teks"| DB
    EF -->|"6. 1 Request Multimodal (tanpa PII/GPS presisi)"| GM["Google Gemini API (gemini-3.5-flash-lite)"]
    GM -->|"7. Structured JSON (RELEVANT / NEEDS_REVIEW / IRRELEVANT)"| EF
    EF -->|"8. Validasi skema JSON & simpan rekomendasi ke ai_assessments"| DB
    DB -->|"9. State tetap pending_admin (Tahap Pengujian)"| ADM["Admin Moderation Center"]
```

---

## 3. Alur Moderasi Laporan (End-to-End)

1. **Pengiriman Laporan Warga:** Warga mengambil foto/video langsung dari kamera, mengisi kategori & deskripsi, lalu mengunggah ke Storage dan memanggil `finalize_report_upload()`. State awal di server menjadi `pending_validation`.
2. **Pemicuan Worker AI:** Jika `FEATURE_AI_MODERATION_ENABLED=true`, aplikasi memanggil Edge Function `ai-moderate-report` dengan JWT pengguna, `report_id`, dan `idempotency_key`. Jika pemanggilan gagal/offline/timeout, laporan tetap aman di `pending_validation` untuk ditinjau admin.
3. **Validasi Server-Side:** Edge Function memverifikasi:
   - JWT valid (`auth.getUser()`).
   - Pemanggil adalah pemilik laporan (`author_id == user.id`) atau admin aktif.
   - Laporan masih berstatus `pending_validation` (tidak memproses ulang `published`, `pending_admin`, `rejected`, atau `removed`).
   - `idempotency_key` belum pernah tercatat di `ai_assessments`.
4. **Pemeriksaan Kuota:** Memanggil RPC kuota PostgreSQL (`12 RPM`, `450 RPD`, dan batas per-user). Jika kuota terlampaui, Edge Function mengembalikan status `fallback_manual` dan memindahkan state ke `pending_admin` tanpa memanggil Gemini.
5. **Pemeriksaan Privasi & Sanitasi:** Memastikan tidak ada PII/email/identitas/GPS presisi yang dikirim, membungkus `description` sebagai data tidak tepercaya dengan *prompt-injection guard*, dan memeriksa ukuran/tipe media. Jika media tidak aman atau terlalu besar, alihkan ke moderasi manual (`NEEDS_REVIEW`).
6. **Satu Request Multimodal ke Gemini:** Mengirimkan 1 request ke `gemini-3.5-flash-lite` dengan `responseMimeType: "application/json"` dan `responseSchema` ketat.
7. **Penyimpanan Rekomendasi (Mode Pengujian):**
   - `RELEVANT`, `NEEDS_REVIEW`, dan `IRRELEVANT` **seluruhnya disimpan sebagai rekomendasi untuk admin** dan status laporan diarahkan ke `pending_admin` (admin memutuskan *Setujui & Publikasikan* atau *Tolak*).
   - AI **dilarang** melakukan penolakan permanen otomatis, memberi verifikasi resmi, atau mengubah status banjir kecamatan.

---

## 4. Kontrak Input & Output JSON

### A. Request dari Flutter ke Edge Function (`ai-moderate-report`)
```json
{
  "report_id": "rpt_1798...",
  "idempotency_key": "idem_rpt_1798..."
}
```
*(Edge Function mengambil `category`, `description`, dan `media_object_key` langsung dari database menggunakan `service_role`, bukan mempercayai payload teks mentah dari client.)*

### B. Structured Output JSON dari Gemini (`gemini-3.5-flash-lite`)
```json
{
  "decision": "RELEVANT",
  "detected_category": "banjir",
  "confidence": 0.87,
  "analysis_reason": "Foto menunjukkan genangan air di badan jalan permukiman sesuai kategori Banjir dan deskripsi pelapor.",
  "flags": {
    "media_relevant": true,
    "description_consistent": true,
    "category_consistent": true,
    "spam_or_unrelated": false,
    "unsafe_content": false
  }
}
```
Aturan validasi output:
- `decision` wajib salah satu dari `"RELEVANT" | "NEEDS_REVIEW" | "IRRELEVANT"`.
- `detected_category` wajib salah satu dari `"banjir" | "hujan" | "potensi_banjir" | "cuaca_ekstrem" | "gangguan_jalan" | "kondisi_pulih" | "tidak_relevan"`.
- `confidence` wajib angka `0.0` s.d. `1.0`.
- `analysis_reason` string ringkas maksimal 240 karakter dalam Bahasa Indonesia.
- Jika JSON tidak valid atau `confidence < 0.60`, fallback otomatis ke `NEEDS_REVIEW`.

### C. Response dari Edge Function ke Flutter
```json
{
  "ok": true,
  "report_id": "rpt_1798...",
  "mode": "recommendation_only",
  "publication_state": "pending_admin",
  "assessment": {
    "decision": "NEEDS_REVIEW",
    "detected_category": "banjir",
    "confidence": 0.72,
    "analysis_reason": "Rekomendasi AI tersedia untuk ditinjau administrator.",
    "model_version": "gemini-3.5-flash-lite",
    "policy_version": "v1.1"
  }
}
```

---

## 5. Rencana Pemrosesan Foto & Video

1. **Foto (`jpg`/`jpeg`/`png`/`webp`):**
   - Diunduh server-side dari Supabase Storage menggunakan `service_role` (bucket tetap privat/terproteksi, tidak dibuka ke publik).
   - Batas ukuran pengiriman inline base64 ke Gemini: maks **4 MB** (aplikasi sudah mengompresi foto saat capture). Jika melebihi batas, alihkan ke moderasi manual (`NEEDS_REVIEW`, reason `MEDIA_TOO_LARGE_FOR_AI`).
   - Dikirim sebagai 1 `inlineData` part dalam 1 request bersama kategori & deskripsi tersanitasi.
2. **Video (`mp4`):**
   - Untuk menghemat token dan menjaga 1 request per laporan pada Free Tier:
     - Jika ukuran video <= **8 MB**, kirim 1 request multimodal (atau frame thumbnail utama jika ukuran video > 8 MB).
     - Jika video > 8 MB dan belum ada thumbnail ringkas, alihkan ke moderasi manual (`NEEDS_REVIEW`, reason `VIDEO_REQUIRES_MANUAL_REVIEW`) agar kuota 250.000 TPM tidak habis oleh satu video besar.

---

## 6. Strategi Kuota, Keamanan & Privasi

### A. Manajemen Kuota (Free Tier Rp0)
- **Batas Global Harian:** Maksimal **450 RPD** (cadangan 50 request di bawah batas 500 RPD Gemini).
- **Batas Global Per Menit:** Maksimal **12 RPM** (cadangan 3 request di bawah batas 15 RPM).
- **Batas Per Pengguna:** Maksimal **5 analisis AI per pengguna per jam** agar satu akun tidak menghabiskan kuota project.
- **Pengendalian Token:** `maxOutputTokens: 256`, `temperature: 0.1`, sistem prompt ringkas (~250 token), dan deskripsi pengguna dipotong maksimal **500 karakter**.
- **Retry & Timeout:** Timeout request Gemini **12 detik**, maksimal **1 kali retry** hanya untuk error jaringan sementara/HTTP 503 (bukan HTTP 429). Jika tetap gagal -> fallback ke `pending_admin`.
- **Idempotency:** Cek `ai_assessments.idempotency_key` sebelum memanggil Gemini agar tidak pernah menganalisis laporan yang sama dua kali.

### B. Keamanan & Privasi
- **Secret:** `GEMINI_API_KEY` hanya disimpan di **Supabase Edge Function Secrets**, tidak pernah di Flutter, APK, atau Git.
- **Zero PII ke Gemini Free Tier:**
  - **Dilarang mengirim:** email, nama lengkap, username, `user_id`, nomor telepon, koordinat GPS presisi (`capture_lat`/`capture_lng`), atau metadata EXIF.
  - Yang dikirim hanya: `category`, `description` (setelah sanitasi/redaksi pola email/nomor HP), dan media.
  - Pada tahap pengujian, gunakan media sintetis/pengujian yang tidak memuat wajah atau informasi pribadi.
- **Prompt Injection Defense:** Deskripsi warga dibungkus dalam delimiter `<untrusted_user_description>...</untrusted_user_description>` dengan instruksi sistem eksplisit untuk mengabaikan perintah apa pun di dalam teks laporan.

---

## 7. Daftar File yang Perlu Ditambah / Diubah pada Fase 11B

1. **Database Migration (Minimal & Non-Destruktif):**
   - `supabase/migrations/20261226000012_ai_moderation_quota_and_recommendation.sql`:
     - Menambah kolom rekomendasi (`decision`, `detected_category`, `confidence`, `analysis_reason`, `recommendation_only`, `token_usage`) pada `public.ai_assessments`.
     - Menambah tabel kuota & RPC `public.consume_ai_moderation_quota(...)` (12 RPM, 450 RPD, per-user limit).
     - Menambah RPC `public.ai_record_recommendation(...)` (`service_role` only) agar tahap pengujian selalu mempertahankan `pending_admin` tanpa auto-publish/auto-reject.
   - `supabase/cloud/02f_pre_commit_assertions_012.sql` & `supabase/cloud/03_post_migration_verify.sql` + `supabase/cloud/run_cloud_migration_012.ps1`.
2. **Backend Edge Function:**
   - `supabase/functions/ai-moderate-report/index.ts` (implementasi lengkap `serve(...)`, `GeminiAiAdapter` untuk `gemini-3.5-flash-lite`, sanitasi PII/prompt injection, kuota RPC, idempotency, dan fallback).
3. **Flutter Client:**
   - `lib/features/forum/forum_repository.dart`: panggil `ai-moderate-report` secara non-blocking setelah `finalize_report_upload` jika `AppConfig.aiModerationEnabled == true`.
   - `lib/features/moderation_status/moderation_models.dart` & `lib/features/admin/moderation/admin_moderation_repository.dart`: parsing `decision`, `detected_category`, `confidence`, dan `analysis_reason`.
   - `lib/features/admin/moderation/admin_reports_screen.dart` & `report_ai_review_detail_screen.dart`: tampilkan badge rekomendasi `RELEVANT` / `NEEDS_REVIEW` / `IRRELEVANT`, kategori terdeteksi, keyakinan, dan alasan saat `aiModerationEnabled == true`.
4. **Tests:**
   - Perbarui `test/ai_moderation_test.dart` untuk skenario `RELEVANT`, `NEEDS_REVIEW`, `IRRELEVANT`, kuota habis -> fallback manual, idempotency, dan prompt injection/JSON invalid -> `NEEDS_REVIEW`.

---

## 8. Apakah Migrasi Tambahan Benar-Benar Diperlukan?

**Ya, 1 migrasi kecil non-destruktif (`012`) sangat disarankan** dengan alasan teknis berikut:
1. Tabel `public.ai_assessments` saat ini belum memiliki kolom terpisah untuk `decision` (`RELEVANT`/`NEEDS_REVIEW`/`IRRELEVANT`), `detected_category`, `confidence`, dan `analysis_reason`.
2. Pembatasan **12 RPM** dan **450 RPD** tidak dapat mengandalkan memori lokal Edge Function (yang bersifat *stateless* dan terdistribusi di beberapa *isolate*), sehingga memerlukan counter atomik di PostgreSQL seperti `consume_routing_quota` pada Migrasi `010`.
3. Pada tahap pengujian, diperlukan jaminan di level database (`ai_record_recommendation`) bahwa hasil AI hanya tersimpan sebagai **rekomendasi** (`pending_admin`) dan tidak melakukan auto-publish atau auto-reject.

---

## 9. Rencana Pengujian & Integrasi Fase 11B

1. Review & persetujuan pengguna terhadap Migrasi `012` dan runner transaksional satu transaksi.
2. Deployment Edge Function `ai-moderate-report` serta pemasangan secret `GEMINI_API_KEY` secara lokal via Supabase CLI (`supabase secrets set`).
3. Uji unit/widget Flutter (`test/ai_moderation_test.dart`) dengan mock response Gemini (tanpa menyentuh kuota).
4. Uji integrasi nyata menggunakan media uji bebas PII untuk:
   - Laporan banjir relevan -> `RELEVANT` (rekomendasi tampil di Admin, status tetap `pending_admin`).
   - Laporan meragukan / buram -> `NEEDS_REVIEW`.
   - Foto tidak sesuai / spam -> `IRRELEVANT` (tidak auto-reject).
   - Idempotency (`idempotency_key` sama tidak memicu request Gemini kedua).
   - Simulasi kuota habis / timeout -> fallback bersih ke moderasi manual.
