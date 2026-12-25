-- =============================================================================
-- BlastSafe 2.0 — Read-Only Cloud Schema & Storage Audit (`blastsafe-app`)
-- Jalankan pada SQL Editor Supabase Cloud `blastsafe-app` untuk memeriksa
-- tabel existing, tipe kolom, RLS policy, trigger, function, dan Storage bucket
-- TANPA melakukan perubahan apa pun.
-- =============================================================================

-- 1. Daftar tabel public & status RLS
SELECT
  c.relname AS table_name,
  c.relrowsecurity AS rls_enabled
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind = 'r'
ORDER BY c.relname;

-- 2. Kolom & tipe data tabel legacy (app_status, shelter, laporan, notifikasi)
SELECT table_name, column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('app_status', 'shelter', 'laporan', 'notifikasi', 'admins')
ORDER BY table_name, ordinal_position;

-- 3. Daftar policy RLS existing pada schema public & storage
SELECT schemaname, tablename, policyname, cmd
FROM pg_policies
WHERE schemaname IN ('public', 'storage')
ORDER BY schemaname, tablename, policyname;

-- 4. Daftar bucket Storage existing
SELECT id, name, public, created_at
FROM storage.buckets
ORDER BY id;

-- 5. Jumlah baris existing (non-PII)
SELECT
  (SELECT COUNT(*) FROM auth.users) AS total_auth_users,
  (SELECT COUNT(*) FROM public.shelter) AS total_shelters,
  (SELECT COUNT(*) FROM public.laporan) AS total_legacy_reports,
  (SELECT COUNT(*) FROM public.notifikasi) AS total_legacy_notifications;
