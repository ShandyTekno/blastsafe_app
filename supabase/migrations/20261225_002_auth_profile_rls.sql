-- =============================================================================
-- BlastSafe 2.0 — Phase 2 Auth, Profile, Backfill & RLS Hardening (HARDENED)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- 1. Helper fail-closed: jika baris user_roles atau profiles tidak ada -> FALSE
CREATE OR REPLACE FUNCTION public.is_active_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles ur
    INNER JOIN public.profiles p ON p.id = ur.user_id
    WHERE ur.user_id = auth.uid()
      AND ur.role = 'admin'
      AND p.account_status = 'active'
  );
$$;

-- 2. Helper fail-closed: wajib auth.users terkonfirmasi + profile ada & aktif
CREATE OR REPLACE FUNCTION public.is_verified_active_citizen()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM auth.users u
    INNER JOIN public.profiles p ON p.id = u.id
    INNER JOIN public.user_roles ur ON ur.user_id = u.id
    WHERE u.id = auth.uid()
      AND u.email_confirmed_at IS NOT NULL
      AND p.account_status = 'active'
      AND ur.role IN ('citizen', 'admin')
  );
$$;

REVOKE ALL ON FUNCTION public.is_active_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_active_admin() TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.is_verified_active_citizen() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_verified_active_citizen() TO authenticated, service_role;

-- 3. Helper cek laporan publik valid (untuk komentar/like/bookmark)
CREATE OR REPLACE FUNCTION public.is_public_report(p_report_id TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.report_capture_metadata r
    WHERE r.report_id = p_report_id
      AND r.publication_state = 'published'
  );
$$;

REVOKE ALL ON FUNCTION public.is_public_report(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_public_report(TEXT) TO anon, authenticated, service_role;

-- 4. Trigger pendaftaran baru dengan penanganan konflik username
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_base_username TEXT;
  v_candidate TEXT;
  v_display_name TEXT;
BEGIN
  v_display_name := NULLIF(
    TRIM(COALESCE(NEW.raw_user_meta_data->>'display_name', split_part(COALESCE(NEW.email, 'Warga BlastSafe'), '@', 1))),
    ''
  );
  IF v_display_name IS NULL OR LENGTH(v_display_name) < 2 THEN
    v_display_name := 'Warga BlastSafe';
  END IF;

  v_base_username := LOWER(
    REGEXP_REPLACE(
      COALESCE(NEW.raw_user_meta_data->>'username', 'user_' || substr(NEW.id::text, 1, 8)),
      '[^a-z0-9_]',
      '',
      'g'
    )
  );
  IF LENGTH(v_base_username) < 3 THEN
    v_base_username := 'user_' || substr(NEW.id::text, 1, 8);
  END IF;

  v_candidate := v_base_username;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE LOWER(username) = v_candidate) THEN
    v_candidate := substr(v_base_username, 1, 18) || '_' || substr(replace(NEW.id::text, '-', ''), 1, 6);
  END IF;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (NEW.id, 'citizen')
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.profiles (id, display_name, username)
  VALUES (NEW.id, v_display_name, v_candidate)
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- 5. Backfill pengguna existing di auth.users & sinkronisasi admin legacy bila ada
INSERT INTO public.profiles (id, display_name, username)
SELECT
  u.id,
  COALESCE(NULLIF(TRIM(u.raw_user_meta_data->>'display_name'), ''), split_part(COALESCE(u.email, 'Warga'), '@', 1)),
  'user_' || substr(replace(u.id::text, '-', ''), 1, 10)
FROM auth.users u
WHERE NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = u.id)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.user_roles (user_id, role)
SELECT u.id, 'citizen'
FROM auth.users u
WHERE NOT EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = u.id)
ON CONFLICT (user_id) DO NOTHING;

-- 6. Proteksi field internal `profiles` (warga tidak boleh ubah account_status atau id)
CREATE OR REPLACE FUNCTION public.guard_profile_internal_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF NOT public.is_active_admin() AND current_user NOT IN ('postgres', 'supabase_admin', 'service_role') THEN
    IF NEW.id IS DISTINCT FROM OLD.id THEN
      RAISE EXCEPTION 'Cannot change profile id';
    END IF;
    IF NEW.account_status IS DISTINCT FROM OLD.account_status THEN
      RAISE EXCEPTION 'Forbidden: account_status can only be changed by administrator';
    END IF;
  END IF;
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_profile_internal_fields ON public.profiles;
CREATE TRIGGER trg_guard_profile_internal_fields
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.guard_profile_internal_fields();

-- 7. View publik profil: hanya untuk pengguna terautentikasi (bukan anon)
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

REVOKE ALL ON public.public_profiles FROM PUBLIC, anon;
GRANT SELECT ON public.public_profiles TO authenticated, service_role;

-- 8. RLS Policies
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

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_roles' AND policyname = 'Users read own role') THEN
    CREATE POLICY "Users read own role"
      ON public.user_roles FOR SELECT
      USING (auth.uid() = user_id OR public.is_active_admin());
  END IF;

  -- Interaksi Forum: hanya boleh menarget laporan publik yang valid
  DROP POLICY IF EXISTS "Verified citizens manage own likes" ON public.report_likes;
  CREATE POLICY "Verified citizens manage own likes"
    ON public.report_likes FOR ALL
    USING (auth.uid() = user_id AND public.is_verified_active_citizen())
    WITH CHECK (
      auth.uid() = user_id
      AND public.is_verified_active_citizen()
      AND public.is_public_report(report_id)
    );

  DROP POLICY IF EXISTS "Bookmarks private to owner" ON public.report_bookmarks;
  CREATE POLICY "Bookmarks private to owner"
    ON public.report_bookmarks FOR ALL
    USING (auth.uid() = user_id AND public.is_verified_active_citizen())
    WITH CHECK (
      auth.uid() = user_id
      AND public.is_verified_active_citizen()
      AND public.is_public_report(report_id)
    );

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'report_comments' AND policyname = 'Public read active comments') THEN
    CREATE POLICY "Public read active comments"
      ON public.report_comments FOR SELECT
      USING (
        (status = 'active' AND public.is_public_report(report_id))
        OR public.is_active_admin()
      );
  END IF;

  DROP POLICY IF EXISTS "Verified citizens insert comments" ON public.report_comments;
  CREATE POLICY "Verified citizens insert comments"
    ON public.report_comments FOR INSERT
    WITH CHECK (
      auth.uid() = author_id
      AND public.is_verified_active_citizen()
      AND public.is_public_report(report_id)
    );

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'abuse_reports' AND policyname = 'Verified citizens insert abuse reports') THEN
    CREATE POLICY "Verified citizens insert abuse reports"
      ON public.abuse_reports FOR INSERT
      WITH CHECK (auth.uid() = reporter_id AND public.is_verified_active_citizen());
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'abuse_reports' AND policyname = 'Admins manage abuse reports') THEN
    CREATE POLICY "Admins manage abuse reports"
      ON public.abuse_reports FOR ALL
      USING (public.is_active_admin())
      WITH CHECK (public.is_active_admin());
  END IF;
END $$;
