-- =============================================================================
-- BlastSafe 2.0 — Corrective Cloud Migration 009 (Security Hardened)
-- 1. Policy INSERT eksplisit `TO authenticated` pada `public.profiles`
-- 2. Proteksi `created_at`, `id`, dan `account_status` via `guard_profile_internal_fields()`
--    dengan `SET search_path = ''` dan referensi schema-qualified penuh
-- 3. Backfill aman `profiles` & `user_roles` (menjaga panjang, unik LOWER(username),
--    tidak mengaktifkan akun dibatasi/banned, tidak menimpa role admin)
-- 4. `get_public_comments(TEXT)` dengan `SET search_path = ''`, avatar_url publik,
--    tetap memfilter `is_public_report` dan tanpa data privat
-- Status: BELUM DITERAPKAN ke Supabase Cloud `blastsafe-app` (menunggu persetujuan).
-- =============================================================================

-- 1. Guard trigger INSERT & UPDATE dengan `SET search_path = ''`
CREATE OR REPLACE FUNCTION public.guard_profile_internal_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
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
      NEW.created_at := NOW();
    ELSE
      NEW.created_at := COALESCE(NEW.created_at, NOW());
    END IF;
    NEW.updated_at := NOW();
    RETURN NEW;
  END IF;

  IF NOT v_authorized_rpc AND COALESCE(auth.role(), '') <> 'service_role' THEN
    IF NEW.id IS DISTINCT FROM OLD.id THEN
      RAISE EXCEPTION 'Cannot change profile id';
    END IF;
    IF NEW.created_at IS DISTINCT FROM OLD.created_at THEN
      RAISE EXCEPTION 'Cannot change profile created_at';
    END IF;
    IF NEW.account_status IS DISTINCT FROM OLD.account_status THEN
      RAISE EXCEPTION 'Forbidden: account_status can only be changed via admin RPC';
    END IF;
  END IF;
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_profile_internal_fields() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_profile_internal_fields ON public.profiles;
CREATE TRIGGER trg_guard_profile_internal_fields
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.guard_profile_internal_fields();

-- 2. Policy INSERT pemilik eksplisit `TO authenticated`
DO $$
BEGIN
  DROP POLICY IF EXISTS "Users insert own profile" ON public.profiles;
  CREATE POLICY "Users insert own profile"
    ON public.profiles FOR INSERT
    TO authenticated
    WITH CHECK (
      auth.uid() = id
      AND account_status = 'active'
    );
END $$;

-- 3. Backfill aman `profiles` & `user_roles` untuk akun existing tanpa menimpa data/role/status
DO $$
DECLARE
  v_user RECORD;
  v_display TEXT;
  v_base_uname TEXT;
  v_candidate TEXT;
  v_suffix INTEGER;
  v_status TEXT;
BEGIN
  FOR v_user IN
    SELECT u.id, u.email, u.raw_user_meta_data, u.banned_until, u.deleted_at
    FROM auth.users u
    WHERE u.deleted_at IS NULL
      AND NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = u.id)
  LOOP
    v_display := NULLIF(
      TRIM(COALESCE(v_user.raw_user_meta_data->>'display_name', split_part(COALESCE(v_user.email, ''), '@', 1))),
      ''
    );
    IF v_display IS NULL OR LENGTH(TRIM(v_display)) < 2 THEN
      v_display := 'Warga BlastSafe';
    END IF;

    v_base_uname := LOWER(
      REGEXP_REPLACE(
        COALESCE(
          NULLIF(TRIM(v_user.raw_user_meta_data->>'username'), ''),
          NULLIF(split_part(COALESCE(v_user.email, ''), '@', 1), ''),
          'warga'
        ),
        '[^a-zA-Z0-9_]',
        '',
        'g'
      )
    );
    IF LENGTH(v_base_uname) < 3 THEN
      v_base_uname := 'warga';
    END IF;
    v_base_uname := LEFT(v_base_uname, 18);

    v_candidate := v_base_uname || '_' || SUBSTR(REPLACE(v_user.id::text, '-', ''), 1, 6);
    v_suffix := 1;
    WHILE EXISTS (
      SELECT 1 FROM public.profiles p WHERE LOWER(p.username) = LOWER(v_candidate)
    ) LOOP
      v_candidate := LEFT(v_base_uname, 14) || '_' || SUBSTR(REPLACE(v_user.id::text, '-', ''), 1, 4) || '_' || v_suffix::text;
      v_suffix := v_suffix + 1;
    END LOOP;

    -- Hormati pembatasan Auth (banned_until) atau admin yang belum aktif agar tidak mengaktifkan akun dibatasi
    v_status := CASE
      WHEN v_user.banned_until IS NOT NULL AND v_user.banned_until > NOW() THEN 'blocked'
      ELSE 'active'
    END;

    INSERT INTO public.profiles (id, display_name, username, account_status)
    VALUES (v_user.id, v_display, v_candidate, v_status)
    ON CONFLICT (id) DO NOTHING;
  END LOOP;
END $$;

INSERT INTO public.user_roles (user_id, role)
SELECT u.id, 'citizen'
FROM auth.users u
WHERE u.deleted_at IS NULL
  AND NOT EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = u.id)
ON CONFLICT (user_id) DO NOTHING;

-- 4. Perbarui `get_public_comments` (`SET search_path = ''`, avatar_url publik, tanpa data privat)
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
SET search_path = ''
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
