-- ============================================================================
-- BlastSafe 2.0 — Pre-Commit Security Assertions untuk Migrasi 014
-- ============================================================================

DO $$
DECLARE
  v_bad_secdef text;
  v_priv_leak boolean;
  v_adm_id uuid := gen_random_uuid();
  v_cit_id uuid := gen_random_uuid();
  v_factor_id uuid := gen_random_uuid();
  v_is_adm boolean;
  v_del_res jsonb;
BEGIN
  -- 1. Pastikan is_active_admin dan delete_own_account_data memakai SET search_path = ''
  SELECT string_agg(p.proname, ', ')
  INTO v_bad_secdef
  FROM pg_catalog.pg_proc p
  JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN ('is_active_admin', 'delete_own_account_data')
    AND (
      NOT p.prosecdef
      OR NOT EXISTS (
        SELECT 1 FROM unnest(COALESCE(p.proconfig, ARRAY[]::text[])) cfg
        WHERE cfg = 'search_path=""' OR cfg = 'search_path='
      )
    );

  IF v_bad_secdef IS NOT NULL THEN
    RAISE EXCEPTION 'ASSERTION FAILED: SECURITY DEFINER without empty search_path: %', v_bad_secdef;
  END IF;

  -- 2. Pastikan delete_own_account_data tidak dapat diakses PUBLIC (grantee=0), anon, atau authenticated,
  --    dan hanya dapat dieksekusi oleh service_role.
  SELECT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
    CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE n.nspname = 'public'
      AND p.proname = 'delete_own_account_data'
      AND a.grantee = 0
      AND a.privilege_type = 'EXECUTE'
  ) INTO v_priv_leak;

  IF v_priv_leak THEN
    RAISE EXCEPTION 'ASSERTION FAILED: delete_own_account_data executable by PUBLIC (grantee=0)';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM (VALUES ('anon'), ('authenticated')) AS r(role_name)
    WHERE has_function_privilege(r.role_name, 'public.delete_own_account_data(uuid)', 'EXECUTE')
  ) INTO v_priv_leak;

  IF v_priv_leak THEN
    RAISE EXCEPTION 'ASSERTION FAILED: delete_own_account_data executable by anon or authenticated';
  END IF;

  IF NOT has_function_privilege('service_role', 'public.delete_own_account_data(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: delete_own_account_data must be executable by service_role';
  END IF;

  -- 3. Uji conditional MFA enforcement pada is_active_admin()
  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at, aud, role, created_at, updated_at)
  VALUES (v_adm_id, '00000000-0000-0000-0000-000000000000', 'mfa_assert_' || v_adm_id || '@example.com', 'x', NOW(), 'authenticated', 'authenticated', NOW(), NOW());

  UPDATE public.profiles SET account_status = 'active' WHERE id = v_adm_id;
  INSERT INTO public.user_roles (user_id, role) VALUES (v_adm_id, 'admin')
  ON CONFLICT (user_id) DO UPDATE SET role = 'admin';

  -- Tanpa MFA factor, aal1 diizinkan
  PERFORM set_config('request.jwt.claim.sub', v_adm_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_adm_id::text, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  SELECT public.is_active_admin() INTO v_is_adm;
  IF NOT v_is_adm THEN
    RAISE EXCEPTION 'ASSERTION FAILED: admin without MFA should pass';
  END IF;

  -- Dengan MFA factor verified + aal1, wajib ditolak
  INSERT INTO auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
  VALUES (v_factor_id, v_adm_id, 'TOTP', 'totp', 'verified', NOW(), NOW(), 'JBSWY3DPEHPK3PXP');

  PERFORM set_config('request.jwt.claim.sub', v_adm_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_adm_id::text, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  SELECT public.is_active_admin() INTO v_is_adm;
  IF v_is_adm THEN
    RAISE EXCEPTION 'ASSERTION FAILED: MFA-enrolled admin with aal1 must be rejected';
  END IF;

  -- Dengan MFA factor verified + aal2, diizinkan
  PERFORM set_config('request.jwt.claim.sub', v_adm_id::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_adm_id::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  SELECT public.is_active_admin() INTO v_is_adm;
  IF NOT v_is_adm THEN
    RAISE EXCEPTION 'ASSERTION FAILED: MFA-enrolled admin with aal2 must pass';
  END IF;

  -- 4. Uji delete_own_account_data untuk warga fixture & penolakan admin
  BEGIN
    PERFORM public.delete_own_account_data(v_adm_id);
    RAISE EXCEPTION 'ASSERTION FAILED: admin self-delete must raise exception';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%ADMIN_CANNOT_SELF_DELETE%' THEN
      RAISE;
    END IF;
  END;

  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at, aud, role, created_at, updated_at)
  VALUES (v_cit_id, '00000000-0000-0000-0000-000000000000', 'cit_del_assert_' || v_cit_id || '@example.com', 'x', NOW(), 'authenticated', 'authenticated', NOW(), NOW());

  SELECT public.delete_own_account_data(v_cit_id) INTO v_del_res;
  IF (v_del_res ->> 'ok') IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: citizen delete_own_account_data failed';
  END IF;

  -- Bersihkan seluruh fixture assertion
  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claims', '', true);
  DELETE FROM private.account_deletion_logs
  WHERE deleted_user_hash = left(encode(extensions.digest(convert_to(v_cit_id::text, 'utf8'), 'sha256'), 'hex'), 24);
  DELETE FROM auth.mfa_factors WHERE id = v_factor_id;
  DELETE FROM public.user_roles WHERE user_id = v_adm_id;
  DELETE FROM public.profiles WHERE id = v_adm_id;
  DELETE FROM auth.users WHERE id IN (v_adm_id, v_cit_id);
END $$;
