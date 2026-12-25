-- =============================================================================
-- BlastSafe 2.0 — Phase 2 Auth, Profile, Safe Bootstrap & RLS (Fase 8A.2)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- Catatan: Policy interaksi forum yang bergantung pada report_capture_metadata ditempatkan di 003.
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
    FROM auth.users u
    INNER JOIN public.user_roles ur ON ur.user_id = u.id
    INNER JOIN public.profiles p ON p.id = u.id
    WHERE u.id = auth.uid()
      AND u.email_confirmed_at IS NOT NULL
      AND ur.role = 'admin'
      AND p.account_status = 'active'
  );
$$;

-- 2. Helper fail-closed: wajib auth.users terkonfirmasi + profile & role aktif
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
GRANT EXECUTE ON FUNCTION public.is_active_admin() TO anon, authenticated, service_role;

REVOKE ALL ON FUNCTION public.is_verified_active_citizen() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_verified_active_citizen() TO anon, authenticated, service_role;

-- 3. Trigger pendaftaran baru dengan resolusi konflik username (tidak menimpa role admin yang sudah ada)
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

-- 4. Backfill profil & role pengguna existing secara aman:
-- - Hanya mengisi baris yang belum punya profil / role (tidak menimpa admin yang sudah ditetapkan).
-- - Admin legacy dapat dipromosikan secara eksplisit oleh pemilik via SQL/dashboard setelah verifikasi email.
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

-- 5. Proteksi field internal `profiles` (unforgeable private.rpc_context; kebal terhadap set_config GUC)
CREATE OR REPLACE FUNCTION public.guard_profile_internal_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, private
AS $$
DECLARE
  v_authorized_rpc BOOLEAN;
BEGIN
  v_authorized_rpc := EXISTS (
    SELECT 1 FROM private.rpc_context
    WHERE tx_id = txid_current() AND scope = 'admin_profile_mutation'
  );
  IF NOT v_authorized_rpc AND COALESCE(auth.role(), '') <> 'service_role' THEN
    IF NEW.id IS DISTINCT FROM OLD.id THEN
      RAISE EXCEPTION 'Cannot change profile id';
    END IF;
    IF NEW.account_status IS DISTINCT FROM OLD.account_status THEN
      RAISE EXCEPTION 'Forbidden: account_status can only be changed via admin RPC';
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

-- 6. View publik profil: hanya untuk pengguna terautentikasi (bukan anon)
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

-- 7. RLS Policies untuk `profiles`, `user_roles`, dan `abuse_reports`
DO $$
BEGIN
  DROP POLICY IF EXISTS "Users read own profile" ON public.profiles;
  CREATE POLICY "Users read own profile"
    ON public.profiles FOR SELECT
    USING (auth.uid() = id OR public.is_active_admin());

  DROP POLICY IF EXISTS "Users update own profile fields" ON public.profiles;
  CREATE POLICY "Users update own profile fields"
    ON public.profiles FOR UPDATE
    USING (auth.uid() = id AND account_status = 'active')
    WITH CHECK (auth.uid() = id AND account_status = 'active');

  DROP POLICY IF EXISTS "Users read own role" ON public.user_roles;
  CREATE POLICY "Users read own role"
    ON public.user_roles FOR SELECT
    USING (auth.uid() = user_id OR public.is_active_admin());

  DROP POLICY IF EXISTS "Verified citizens insert abuse reports" ON public.abuse_reports;
  CREATE POLICY "Verified citizens insert abuse reports"
    ON public.abuse_reports FOR INSERT
    WITH CHECK (auth.uid() = reporter_id AND public.is_verified_active_citizen());

  DROP POLICY IF EXISTS "Admins manage abuse reports" ON public.abuse_reports;
  CREATE POLICY "Admins manage abuse reports"
    ON public.abuse_reports FOR ALL
    USING (public.is_active_admin())
    WITH CHECK (public.is_active_admin());
END $$;
