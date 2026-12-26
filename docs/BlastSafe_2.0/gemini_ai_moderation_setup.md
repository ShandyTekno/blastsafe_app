# Panduan Setup & Deployment Gemini AI Moderation (Fase 11B)

Panduan ini disiapkan untuk tahap persetujuan & penerapan ke Supabase Cloud `blastsafe-app`. **Jangan menyimpan API key di Git atau source code Flutter.**

## 1. Jalankan Migrasi Database 012 (Satu Transaksi)

Jalankan skrip PowerShell berikut dari root repository (meminta password database secara aman melalui `Read-Host -AsSecureString`):

```powershell
.\supabase\cloud\run_cloud_migration_012.ps1
```

Skrip akan:
1. Menjalankan `20261226000012_ai_moderation_quota_and_recommendation.sql` dan `02f_pre_commit_assertions_012.sql` dalam satu transaksi (`--single-transaction`, `ON_ERROR_STOP=1`).
2. Membatalkan transaksi otomatis jika ada assertion yang gagal.
3. Memverifikasi kolom baru pada `public.ai_assessments`, fungsi `consume_ai_moderation_quota` & `ai_record_recommendation`, serta history migrasi `20261226000012`.

## 2. Pasang Secret `GEMINI_API_KEY` di Supabase Cloud

Pasang API key Gemini Free Tier Anda melalui Supabase CLI (ganti `<API_KEY_ANDA>` secara lokal di terminal Anda, jangan pernah commit):

```powershell
npx supabase secrets set GEMINI_API_KEY=<API_KEY_ANDA> --project-ref coniuymxbmntkzwxdfez
```

## 3. Deploy Edge Function `ai-moderate-report`

```powershell
npx supabase functions deploy ai-moderate-report --project-ref coniuymxbmntkzwxdfez
```

## 4. Uji Terkendali di Flutter (Mode Recommendation-Only)

Secara default `FEATURE_AI_MODERATION_ENABLED` bernilai **`false`**. Untuk menguji dengan fixture bebas PII pada perangkat uji:

```powershell
flutter run -d 11541704B7001062 --dart-define=FEATURE_GOOGLE_AUTH_ENABLED=true --dart-define=FEATURE_AI_MODERATION_ENABLED=true
```

## 5. Batasan Kuota Free Tier (`gemini-3.5-flash-lite`)

- **Global Harian:** Maksimal **450 RPD** (reset mengikuti tengah malam zona waktu provider `America/Los_Angeles`).
- **Global Per Menit:** Maksimal **12 RPM**.
- **Per Pengguna:** Maksimal **5 request/jam**.
- **Fallback Otomatis:** Jika kuota habis, timeout, atau output invalid, laporan otomatis masuk ke `pending_admin` untuk diperiksa admin secara manual.
