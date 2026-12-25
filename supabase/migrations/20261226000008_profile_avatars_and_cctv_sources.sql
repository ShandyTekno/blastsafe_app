-- =============================================================================
-- BlastSafe 2.0 — Corrective Cloud Migration 008
-- 1. Bucket Storage `avatars` dengan RLS ketat berbasis UID pemilik
-- 2. Kolom profil (`bio`, `avatar_url`, `domicile_district_id`) & kategori CCTV
-- Status: BELUM DITERAPKAN ke Supabase Cloud `blastsafe-app` (menunggu persetujuan).
-- =============================================================================

-- 1. Pastikan kolom profil lengkap (additive & non-destruktif)
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS bio TEXT NOT NULL DEFAULT '';
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS avatar_url TEXT;
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS domicile_district_id TEXT REFERENCES public.districts(id);

-- 2. Bucket publik `avatars` dengan batas ukuran 5 MB & hanya tipe gambar
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'avatars',
  'avatars',
  TRUE,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE
SET public = TRUE,
    file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp'];

-- 3. RLS ketat bucket `avatars`: baca publik, tulis/hapus HANYA folder UID pemilik yang berstatus akun `active` (akun diblokir ditolak)
DO $$
BEGIN
  DROP POLICY IF EXISTS "Public read avatars" ON storage.objects;
  CREATE POLICY "Public read avatars"
    ON storage.objects FOR SELECT
    USING (bucket_id = 'avatars');

  DROP POLICY IF EXISTS "Owner insert own avatar" ON storage.objects;
  CREATE POLICY "Owner insert own avatar"
    ON storage.objects FOR INSERT
    WITH CHECK (
      bucket_id = 'avatars'
      AND auth.uid() IS NOT NULL
      AND auth.uid()::text = (storage.foldername(name))[1]
      AND EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid()
          AND p.account_status = 'active'
      )
    );

  DROP POLICY IF EXISTS "Owner update own avatar" ON storage.objects;
  CREATE POLICY "Owner update own avatar"
    ON storage.objects FOR UPDATE
    USING (
      bucket_id = 'avatars'
      AND auth.uid() IS NOT NULL
      AND auth.uid()::text = (storage.foldername(name))[1]
      AND EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid()
          AND p.account_status = 'active'
      )
    )
    WITH CHECK (
      bucket_id = 'avatars'
      AND auth.uid() IS NOT NULL
      AND auth.uid()::text = (storage.foldername(name))[1]
      AND EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid()
          AND p.account_status = 'active'
      )
    );

  DROP POLICY IF EXISTS "Owner delete own avatar" ON storage.objects;
  CREATE POLICY "Owner delete own avatar"
    ON storage.objects FOR DELETE
    USING (
      bucket_id = 'avatars'
      AND auth.uid() IS NOT NULL
      AND auth.uid()::text = (storage.foldername(name))[1]
      AND EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = auth.uid()
          AND p.account_status = 'active'
      )
    );
END $$;

-- 4. Kolom kategori & portal sumber resmi untuk integrasi CCTV Seribu Wajah
ALTER TABLE public.cctv_cameras
  ADD COLUMN IF NOT EXISTS category TEXT NOT NULL DEFAULT 'jalan';
ALTER TABLE public.cctv_cameras
  ADD COLUMN IF NOT EXISTS source_portal_url TEXT;

-- 5. Catat migration history 008
INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000008', 'profile_avatars_and_cctv_sources')
ON CONFLICT (version) DO NOTHING;
