-- ============================================================================
-- BlastSafe 2.0 - Corrective Migration 011 (DRAFT — Menunggu Persetujuan Cloud)
-- 1. Menambahkan RPC `public.check_username_availability(p_username TEXT)`
--    dengan `SET search_path = ''` untuk pengecekan ketersediaan username
--    secara real-time (case-insensitive) tanpa melonggarkan RLS `public.profiles`
--    dan tanpa mengekspos data privat pengguna.
-- 2. Menggunakan `auth.uid()` server-side agar pengguna yang sedang login
--    tetap dapat mempertahankan username miliknya sendiri (anti-spoofing).
-- ============================================================================

-- 1. Penanda persisten lintas-perangkat jika pengguna sengaja menghapus avatar Google
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS suppress_google_avatar BOOLEAN NOT NULL DEFAULT FALSE;

-- 2. RPC pengecekan ketersediaan username real-time (case-insensitive)
CREATE OR REPLACE FUNCTION public.check_username_availability(p_username TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_clean TEXT := LOWER(TRIM(COALESCE(p_username, '')));
  v_uid UUID := auth.uid();
BEGIN
  -- Validasi format: 3..30 karakter, hanya huruf kecil, angka, titik, dan garis bawah
  IF v_clean !~ '^[a-z0-9._]{3,30}$' THEN
    RETURN FALSE;
  END IF;

  RETURN NOT EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE LOWER(p.username) = v_clean
      AND (v_uid IS NULL OR p.id <> v_uid)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.check_username_availability(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_username_availability(TEXT) TO anon, authenticated, service_role;

INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000011', 'username_availability_rpc')
ON CONFLICT (version) DO NOTHING;
