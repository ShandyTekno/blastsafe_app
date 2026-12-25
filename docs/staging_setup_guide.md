# Panduan Konfigurasi Staging & Verifikasi Database Nyata (Fase 8C)

Dokumen ini memandu penyiapan **proyek Supabase staging terpisah** dari database produksi BlastSafe, tanpa mengubah konfigurasi produksi dan tanpa membagikan kredensial rahasia.

---

## 1. Menyiapkan Proyek Supabase Staging Terpisah

1. Buka [Supabase Dashboard](https://supabase.com/dashboard) dan buat proyek baru bernama **`blastsafe-staging`** (Free tier, region terdekat mis. Singapore).
2. Catat **Project URL** (`https://<staging-ref>.supabase.co`) dan **anon public key** dari *Project Settings → API* (**jangan kirimkan ke chat dan jangan commit ke Git**).
3. Di *Authentication → Providers → Email*: pastikan **Confirm email** aktif (wajib untuk menguji alur verifikasi email warga).

---

## 2. Urutan Eksekusi Skema Legacy + Migrasi `001`–`006` (Staging SQL Editor)

Jalankan skrip berikut **secara berurutan** pada **SQL Editor** proyek `blastsafe-staging`:

1. `supabase/staging/000_legacy_v1_schema.sql` — Membuat tabel & data dummy BlastSafe v1 (`app_status`, `shelter`, `laporan`, `notifikasi`) untuk menguji kompatibilitas upgrade.
2. `supabase/migrations/20261225_001_blastsafe_2_0_foundation.sql`
3. `supabase/migrations/20261225_002_auth_profile_rls.sql`
4. `supabase/migrations/20261225_003_forum_reports_rls.sql`
5. `supabase/migrations/20261225_004_ai_moderation_audit.sql`
6. `supabase/migrations/20261225_005_admin_management_rls.sql`
7. `supabase/migrations/20261225_006_notifications_fcm_broadcast.sql`

> **Catatan Bootstrap Admin Staging:** Setelah mendaftarkan akun admin di staging dan memverifikasi emailnya, jalankan SQL berikut oleh pemilik proyek:
> ```sql
> UPDATE public.user_roles SET role = 'admin', granted_at = NOW()
> WHERE user_id = '<UUID_AKUN_ADMIN_STAGING>';
> ```

---

## 3. Menjalankan Pengujian Keamanan SQL & Anti-Bypass GUC

Jalankan isi [rls_security_verification.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/tests/rls_security_verification.sql) di SQL Editor staging:
- Skrip berjalan di dalam `BEGIN; ... ROLLBACK;` sehingga data uji otomatis dibersihkan.
- Memverifikasi: registrasi & resolusi konflik username, blokir akses `anon`, larangan mutasi langsung & eskalasi role, **anti-bypass `set_config('app.allow_...', 'true', true)`**, penolakan AI terhadap `uploading` & `pending_admin`, pemisahan `publish_manual` vs `official_verify`, append-only `admin_audit_logs`, dan idempotency broadcast kecamatan.

---

## 4. Menghubungkan Aplikasi Flutter ke Staging Tanpa Mengubah Produksi

1. Salin `env.staging.example.json` menjadi `env.staging.json` (file ini di-ignore oleh `.gitignore`):
   ```powershell
   Copy-Item env.staging.example.json env.staging.json
   ```
2. Isi `SUPABASE_URL` dan `SUPABASE_ANON_KEY` milik proyek `blastsafe-staging` ke dalam `env.staging.json`.
3. Jalankan aplikasi ke staging:
   ```powershell
   flutter run --dart-define-from-file=env.staging.json
   ```
   *(Konfigurasi default produksi di `AppConfig` tidak tersentuh sama sekali.)*

---

## 5. Opsi Alternatif: Supabase CLI + Docker Lokal (Jika Ingin Uji Offline)

1. Install **Docker Desktop** untuk Windows dan jalankan daemon Docker.
2. Install **Supabase CLI**:
   ```powershell
   winget install Supabase.CLI
   ```
3. Jalankan instance lokal:
   ```powershell
   supabase init
   supabase start
   ```

---

## 6. Matriks Status Pengujian Fase 8C (Saat Ini)

| Pengujian | Status | Keterangan |
|---|---|---|
| Flutter `analyze` & 45 unit/widget tests (mock) | **PASS** | Terverifikasi pada workspace |
| Registrasi pengguna baru & backfill di DB nyata | **NOT TESTED** | Menunggu eksekusi di `blastsafe-staging` |
| RLS `anon`, `citizen`, `blocked`, `admin`, `service_role` | **NOT TESTED** | Skrip `rls_security_verification.sql` siap |
| Anti-bypass GUC `set_config` (`private.rpc_context`) | **NOT TESTED** | Skrip uji siap dijalankan di staging |
| Storage privat & media `published` | **NOT TESTED** | Menunggu proyek `blastsafe-staging` |
| RPC `ai_apply_assessment` & `admin_moderate_report` | **NOT TESTED** | Menunggu proyek `blastsafe-staging` |
| CRUD Shelter/CCTV & Broadcast target kecamatan | **NOT TESTED** | Menunggu proyek `blastsafe-staging` |
| Koneksi live Flutter ke `blastsafe-staging` | **NOT TESTED** | Menunggu `env.staging.json` diisi lokal |
