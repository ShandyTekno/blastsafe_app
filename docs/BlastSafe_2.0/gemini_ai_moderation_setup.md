# Panduan Setup & Deployment Gemini AI Moderation (Fase 11B.1 Hardened)

Panduan ini disiapkan untuk tahap persetujuan & penerapan ke Supabase Cloud `blastsafe-app`. **Jangan menyimpan API key di Git atau source code Flutter.**

## 1. Jalankan Migrasi Database 012 (Satu Transaksi)

Jalankan skrip PowerShell berikut dari root repository (meminta password database secara aman melalui `Read-Host -AsSecureString`):

```powershell
.\supabase\cloud\run_cloud_migration_012.ps1
```

Skrip menjalankan `20261226000012_ai_moderation_quota_and_recommendation.sql` dan `02f_pre_commit_assertions_012.sql` dalam satu transaksi (`--single-transaction`, `ON_ERROR_STOP=1`), lalu memverifikasi kolom, fungsi, dan migration history `20261226000012`.

## 2. Pasang Secrets di Supabase Cloud

Pasang secret berikut secara lokal di terminal Anda (jangan pernah commit nilai rahasia):

```powershell
npx supabase secrets set GEMINI_API_KEY=<API_KEY_ANDA> --project-ref coniuymxbmntkzwxdfez
npx supabase secrets set AI_MODERATION_ENABLED=false --project-ref coniuymxbmntkzwxdfez
npx supabase secrets set AI_MODERATION_MODE=fixture_only --project-ref coniuymxbmntkzwxdfez
```

- Saat `AI_MODERATION_ENABLED=false`: Edge Function langsung berhenti tanpa request eksternal ke Gemini.
- Saat `AI_MODERATION_MODE=fixture_only`: hanya **admin aktif** yang dapat memicu pemeriksaan, dan hanya `report_id` yang terdaftar pada `private.ai_fixture_allowlist` (dengan kecocokan kategori, hash media, dan hash deskripsi) yang dikirim ke Gemini Free Tier.

## 3. Deploy Edge Function `ai-moderate-report`

```powershell
npx supabase functions deploy ai-moderate-report --project-ref coniuymxbmntkzwxdfez
```

## 4. Uji Terkendali di Flutter (Mode Recommendation-Only)

Secara default `FEATURE_AI_MODERATION_ENABLED` bernilai **`false`**. Untuk menguji dengan fixture teraudit bebas PII:

```powershell
flutter run -d 11541704B7001062 --dart-define=FEATURE_GOOGLE_AUTH_ENABLED=true --dart-define=FEATURE_AI_MODERATION_ENABLED=true
```

## 5. Batasan Kuota Free Tier (`gemini-3.5-flash-lite`)

- **Batas Internal Backend:** Maks **12 RPM**, **450 RPD** (reset mengikuti zona waktu provider `America/Los_Angeles`), **200.000 input TPM**, dan **5 request/jam per pengguna**.
- Batas ini membantu mengendalikan pemakaian agar tetap dalam kuota Free Tier tanpa billing, namun **tidak menjamin** 450 laporan selalu dapat diperiksa setiap hari apabila terjadi lonjakan token atau pembatasan sementara dari provider.
- **Fallback Otomatis:** Jika kuota habis, timeout, HTTP 429, atau output invalid, laporan tetap masuk ke `pending_admin` untuk diperiksa admin secara manual.
