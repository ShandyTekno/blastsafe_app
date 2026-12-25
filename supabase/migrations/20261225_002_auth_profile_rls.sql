-- =============================================================================
-- BlastSafe 2.0 — Phase 2 Auth & Profile Row Level Security (DRAFT)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- Helper: cek apakah user saat ini adalah Admin aktif yang sah di server
CREATE OR REPLACE FUNCTION public.is_active_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles ur
    LEFT JOIN public.profiles p ON p.id = ur.user_id
    WHERE ur.user_id = auth.uid()
      AND ur.role = 'admin'
      AND COALESCE(p.account_status, 'active') = 'active'
  );
$$;

-- Helper: cek apakah user adalah warga aktif dengan email terverifikasi
CREATE OR REPLACE FUNCTION public.is_verified_active_citizen()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM auth.users u
    LEFT JOIN public.profiles p ON p.id = u.id
    WHERE u.id = auth.uid()
      AND u.email_confirmed_at IS NOT NULL
      AND COALESCE(p.account_status, 'active') = 'active'
  );
$$;

-- Trigger: otomatis buat baris user_roles = 'citizen' saat pendaftaran baru
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, 'citizen')
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.profiles (id, display_name, username)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'display_name', split_part(COALESCE(NEW.email, 'warga'), '@', 1)),
    LOWER(COALESCE(NEW.raw_user_meta_data->>'username', 'user_' || substr(NEW.id::text, 1, 8)))
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- View publik profil: hanya mengekspos identitas publik (tanpa email/HP/setting privat)
CREATE OR REPLACE VIEW public.public_profiles AS
SELECT
  id,
  display_name,
  username,
  avatar_url,
  bio,
  domicile_district_id,
  created_at
FROM public.profiles
WHERE account_status = 'active';

-- RLS Policies untuk `profiles`
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'profiles' AND policyname = 'Users read own profile') THEN
    CREATE POLICY "Users read own profile"
      ON public.profiles FOR SELECT
      USING (auth.uid() = id OR public.is_active_admin());
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'profiles' AND policyname = 'Users update own profile fields') THEN
    CREATE POLICY "Users update own profile fields"
      ON public.profiles FOR UPDATE
      USING (auth.uid() = id AND account_status = 'active')
      WITH CHECK (auth.uid() = id AND account_status = 'active');
  END IF;

  -- RLS Policies untuk `user_roles`: user hanya boleh membaca rolenya sendiri.
  -- TIDAK ADA policy INSERT/UPDATE untuk citizen agar tidak bisa mengubah diri menjadi admin.
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_roles' AND policyname = 'Users read own role') THEN
    CREATE POLICY "Users read own role"
      ON public.user_roles FOR SELECT
      USING (auth.uid() = user_id OR public.is_active_admin());
  END IF;

  -- RLS untuk `report_likes`, `report_bookmarks`, `report_comments`: wajib verified + aktif
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'report_likes' AND policyname = 'Verified citizens manage own likes') THEN
    CREATE POLICY "Verified citizens manage own likes"
      ON public.report_likes FOR ALL
      USING (auth.uid() = user_id AND public.is_verified_active_citizen())
      WITH CHECK (auth.uid() = user_id AND public.is_verified_active_citizen());
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'report_bookmarks' AND policyname = 'Bookmarks private to owner') THEN
    CREATE POLICY "Bookmarks private to owner"
      ON public.report_bookmarks FOR ALL
      USING (auth.uid() = user_id AND public.is_verified_active_citizen())
      WITH CHECK (auth.uid() = user_id AND public.is_verified_active_citizen());
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'report_comments' AND policyname = 'Public read active comments') THEN
    CREATE POLICY "Public read active comments"
      ON public.report_comments FOR SELECT
      USING (status = 'active' OR public.is_active_admin());
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'report_comments' AND policyname = 'Verified citizens insert comments') THEN
    CREATE POLICY "Verified citizens insert comments"
      ON public.report_comments FOR INSERT
      WITH CHECK (auth.uid() = author_id AND public.is_verified_active_citizen());
  END IF;
END $$;
