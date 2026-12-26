# Panduan Setup & Deployment Gemini AI Moderation (Fase 11B.2 Hardened)

Panduan ini disiapkan untuk tahap persetujuan & penerapan ke Supabase Cloud `blastsafe-app`. **Jangan menyimpan API key di Git atau source code Flutter.**

## 1. Jalankan Migrasi Database 012 (Satu Transaksi)

Jalankan skrip PowerShell berikut dari root repository (meminta password database secara aman melalui `Read-Host -AsSecureString`):

```powershell
.\supabase\cloud\run_cloud_migration_012.ps1
```

Skrip menjalankan `20261226000012_ai_moderation_quota_and_recommendation.sql` dan `02f_pre_commit_assertions_012.sql` dalam satu transaksi (`--single-transaction`, `ON_ERROR_STOP=1`), lalu memverifikasi kolom, fungsi, dan migration history `20261226000012`.

## 2. Pasang Secrets di Supabase Cloud (Default Nonaktif)

Pasang secret berikut secara lokal di terminal Anda (jangan pernah commit nilai rahasia):

```powershell
npx supabase secrets set GEMINI_API_KEY=<API_KEY_ANDA> --project-ref coniuymxbmntkzwxdfez
npx supabase secrets set AI_MODERATION_ENABLED=false --project-ref coniuymxbmntkzwxdfez
npx supabase secrets set AI_MODERATION_MODE=fixture_only --project-ref coniuymxbmntkzwxdfez
```

- Saat `AI_MODERATION_ENABLED=false`: Edge Function langsung berhenti (`AI_MODERATION_DISABLED`) tanpa request eksternal ke Gemini.
- Saat `AI_MODERATION_MODE` bernilai selain `fixture_only` (termasuk `production` atau typo): Edge Function **fail-closed** menolak dengan HTTP `403 INVALID_AI_MODERATION_MODE` dan nol panggilan Gemini.
- Saat `AI_MODERATION_MODE=fixture_only`: hanya **admin aktif** yang dapat memicu pemeriksaan, dan hanya `report_id` yang terdaftar pada `private.ai_fixture_allowlist` (dengan kecocokan kategori, hash media SHA-256, dan hash deskripsi SHA-256) yang dikirim ke Gemini Free Tier.

## 3. Deploy Edge Function `ai-moderate-report`

```powershell
npx supabase functions deploy ai-moderate-report --project-ref coniuymxbmntkzwxdfez
```

## 4. Pendaftaran Fixture Teraudit (Bebas PII)

Sebelum mengaktifkan pengujian `fixture_only`, siapkan materi uji sintetis yang **tidak mengandung PII** (tanpa wajah nyata, plat nomor, nomor telepon, email, atau alamat pribadi) dan hitung hash SHA-256:

```powershell
# Hash SHA-256 file media (lowercase hex)
(Get-FileHash -Algorithm SHA256 .\path\to\fixture_banjir.jpg).Hash.ToLower()

# Hash SHA-256 teks deskripsi persis seperti tersimpan di report_capture_metadata.description
$desc = "Genangan air setinggi 30 cm di jalan sintetis uji coba."
$bytes = [System.Text.Encoding]::UTF8.GetBytes($desc)
([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bytes))).Replace("-", "").ToLower()
```

Daftarkan fixture ke `private.ai_fixture_allowlist` melalui SQL Editor Supabase Cloud (role `postgres`):

```sql
INSERT INTO private.ai_fixture_allowlist (
  report_id,
  expected_category,
  media_sha256,
  description_sha256,
  notes,
  is_active
) VALUES (
  'rep_fixture_01',
  'banjir',
  '<MEDIA_SHA256_HEX>',
  '<DESCRIPTION_SHA256_HEX>',
  'Fixture sintetis bebas PII untuk uji Fase 11B.2',
  true
);
```

## 5. Mengaktifkan & Menonaktifkan Pengujian Terkendali

1. **Aktifkan sementara di server** (setelah deploy & allowlist terdaftar):
   ```powershell
   npx supabase secrets set AI_MODERATION_ENABLED=true --project-ref coniuymxbmntkzwxdfez
   ```
2. **Jalankan Flutter dengan flag aktif** (secara default `FEATURE_AI_MODERATION_ENABLED` bernilai `false`):
   ```powershell
   flutter run -d 11541704B7001062 --dart-define=FEATURE_GOOGLE_AUTH_ENABLED=true --dart-define=FEATURE_AI_MODERATION_ENABLED=true
   ```
3. **Nonaktifkan kembali segera setelah pengujian selesai**:
   ```powershell
   npx supabase secrets set AI_MODERATION_ENABLED=false --project-ref coniuymxbmntkzwxdfez
   ```

## 6. Batasan Kuota Free Tier & Fallback Manual

- **Batas Internal Backend:** Maks **12 RPM** (sliding window 60 detik), **450 RPD** (reset mengikuti zona waktu provider `America/Los_Angeles`), **200.000 input TPM** (sliding window 60 detik), dan **5 request/jam per pengguna**.
- Batas ini membantu mengendalikan pemakaian agar tetap dalam kuota Free Tier tanpa billing, namun **tidak menjamin** 450 laporan selalu dapat diperiksa setiap hari apabila terjadi lonjakan token atau pembatasan sementara dari provider.
- **Fallback Manual Otomatis:** Jika `AI_MODERATION_ENABLED=false`, fixture tidak ada di allowlist, kuota habis, timeout, HTTP 429, media rusak, atau output invalid, laporan tetap bertahan atau masuk ke `pending_admin` untuk diperiksa admin secara manual tanpa auto-publish maupun auto-reject.
