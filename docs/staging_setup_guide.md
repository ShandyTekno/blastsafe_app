# Panduan Konfigurasi Staging & Pengujian Database Nyata (Fase 8A.2)

Karena mesin lokal saat ini belum memiliki **Supabase CLI**, **Docker Desktop**, atau **psql**, pengujian migrasi `001`–`006` harus dijalankan pada salah satu dari dua opsi terisolasi berikut sebelum menyentuh produksi.

## Opsi A: Proyek Supabase Staging Terpisah (Direkomendasikan)
1. Buat project baru di Supabase Dashboard bernama `blastsafe-staging`.
2. Jalankan migrasi `001` → `006` secara berurutan di **SQL Editor**:
   - `20261225_001_blastsafe_2_0_foundation.sql`
   - `20261225_002_auth_profile_rls.sql`
   - `20261225_003_forum_reports_rls.sql`
   - `20261225_004_ai_moderation_audit.sql`
   - `20261225_005_admin_management_rls.sql`
   - `20261225_006_notifications_fcm_broadcast.sql`
3. Jalankan `supabase/tests/rls_security_verification.sql` di SQL Editor (dibungkus `BEGIN; ... ROLLBACK;` sehingga bersih).
4. Untuk mempromosikan admin awal secara aman oleh pemilik:
   ```sql
   UPDATE public.user_roles SET role = 'admin', granted_at = NOW()
   WHERE user_id = '<UUID_ADMIN_TERVERIFIKASI>';
   ```
5. Jalankan aplikasi Flutter ke staging dengan `--dart-define`:
   ```powershell
   flutter run --dart-define=SUPABASE_URL=https://<staging-ref>.supabase.co --dart-define=SUPABASE_ANON_KEY=<staging-anon-key>
   ```

## Opsi B: Supabase CLI + Docker Lokal (Windows)
1. Install Docker Desktop dan Supabase CLI (`winget install Supabase.CLI` atau `scoop install supabase`).
2. Jalankan:
   ```powershell
   supabase init
   supabase start
   supabase db reset
   psql "$env:SUPABASE_DB_URL" -f supabase/tests/rls_security_verification.sql
   ```
