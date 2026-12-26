-- =============================================================================
-- BlastSafe 2.0 — Corrective Cloud Migration 009
-- 1. Menambahkan policy INSERT pemilik pada `public.profiles` agar upsert/insert
--    profil tidak melanggar RLS (`new row violates row-level security policy`)
-- 2. Memperketat `guard_profile_internal_fields()` pada INSERT dan UPDATE
-- 3. Backfill `profiles` & `user_roles` untuk akun `auth.users` yang belum punya baris
-- Status: BELUM DITERAPKAN ke Supabase Cloud `blastsafe-app` (menunggu persetujuan).
-- =============================================================================

-- 1. Perketat guard trigger agar berlaku pada INSERT maupun UPDATE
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

  IF TG_OP = 'INSERT' THEN
    IF NOT v_authorized_rpc AND COALESCE(auth.role(), '') <> 'service_role' THEN
      NEW.account_status := 'active';
    END IF;
    NEW.created_at := COALESCE(NEW.created_at, NOW());
    NEW.updated_at := NOW();
    RETURN NEW;
  END IF;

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
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.guard_profile_internal_fields();

-- 2. Policy INSERT pemilik pada `public.profiles` (tetap mencegah spoofing UID & status)
DO $$
BEGIN
  DROP POLICY IF EXISTS "Users insert own profile" ON public.profiles;
  CREATE POLICY "Users insert own profile"
    ON public.profiles FOR INSERT
    WITH CHECK (
      auth.uid() = id
      AND account_status = 'active'
    );
END $$;

-- 3. Backfill akun auth.users yang belum memiliki baris `profiles` atau `user_roles`
INSERT INTO public.profiles (id, display_name, username)
SELECT
  u.id,
  COALESCE(NULLIF(TRIM(u.raw_user_meta_data->>'display_name'), ''), split_part(COALESCE(u.email, 'warga'), '@', 1)),
  LOWER(REGEXP_REPLACE(split_part(COALESCE(u.email, 'warga'), '@', 1), '[^a-zA-Z0-9_]', '', 'g')) || '_' || SUBSTR(u.id::text, 1, 6)
FROM auth.users u
WHERE NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = u.id)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.user_roles (user_id, role)
SELECT u.id, 'citizen'
FROM auth.users u
WHERE NOT EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = u.id)
ON CONFLICT (user_id) DO NOTHING;

-- 4. Perbarui get_public_comments untuk menyertakan avatar_url aktual dari profiles
DROP FUNCTION IF EXISTS public.get_public_comments(TEXT);
CREATE OR REPLACE FUNCTION public.get_public_comments(p_report_id TEXT)
RETURNS TABLE (
  id UUID,
  report_id TEXT,
  author_id UUID,
  author_name TEXT,
  author_username TEXT,
  author_avatar_url TEXT,
  parent_id UUID,
  body TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    c.id,
    c.report_id,
    c.author_id,
    COALESCE(p.display_name, 'Warga') AS author_name,
    COALESCE(p.username, 'warga') AS author_username,
    p.avatar_url AS author_avatar_url,
    c.parent_id,
    c.body,
    c.created_at
  FROM public.report_comments c
  LEFT JOIN public.profiles p ON p.id = c.author_id
  WHERE c.report_id = p_report_id
    AND c.status = 'active'
    AND public.is_public_report(c.report_id)
  ORDER BY c.created_at ASC;
$$;

REVOKE ALL ON FUNCTION public.get_public_comments(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_comments(TEXT) TO anon, authenticated, service_role;

-- 5. Catat migration history 009
INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000009', 'profiles_insert_policy_and_cctv_fix')
ON CONFLICT (version) DO NOTHING;
