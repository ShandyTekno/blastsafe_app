-- =============================================================================
-- BlastSafe 2.0 — Pre-commit Security & Functional Assertions untuk Migrasi 015
-- Dijalankan dalam 1 transaksi bersama 20261227000015_fase_14_road_access_shelters_and_fcm.sql.
-- Seluruh fixture assertion dibersihkan sebelum COMMIT.
-- =============================================================================

DO $$
DECLARE
  v_admin_uid UUID := gen_random_uuid();
  v_citizen_uid UUID := gen_random_uuid();
  v_rep_active TEXT := 'rep_fix15_active_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_rep_expired TEXT := 'rep_fix15_expired_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_rep_pending TEXT := 'rep_fix15_pending_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_count INTEGER;
  v_resolved BOOLEAN;
  v_bad_def TEXT;
BEGIN
  -- 1. Verifikasi SECURITY DEFINER + search_path = '' pada seluruh fungsi baru 015
  SELECT p.proname
  INTO v_bad_def
  FROM pg_catalog.pg_proc p
  JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN (
      'get_active_road_access_reports',
      'admin_resolve_road_access',
      'revoke_my_device_tokens'
    )
    AND (
      NOT p.prosecdef
      OR NOT EXISTS (
        SELECT 1 FROM pg_catalog.unnest(COALESCE(p.proconfig, ARRAY[]::TEXT[])) cfg
        WHERE cfg IN ('search_path=', 'search_path=""', 'search_path=''''')
      )
    )
  LIMIT 1;

  IF v_bad_def IS NOT NULL THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Function % must enforce SECURITY DEFINER and SET search_path = ''''', v_bad_def;
  END IF;

  -- 2. Verifikasi privilege: anon tidak boleh memanggil admin_resolve_road_access / revoke_my_device_tokens
  IF has_function_privilege('anon', 'public.admin_resolve_road_access(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: anon must not execute admin_resolve_road_access';
  END IF;
  IF has_function_privilege('anon', 'public.revoke_my_device_tokens()', 'EXECUTE') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: anon must not execute revoke_my_device_tokens';
  END IF;

  -- 3..8. Uji fungsional & RLS dalam subtransaction yang di-rollback otomatis agar audit log tetap append-only & bebas fixture
  BEGIN
    INSERT INTO auth.users (id, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    VALUES
      (v_admin_uid, 'adm_fix15_' || v_admin_uid || '@example.test', 'x', now(), '{"provider":"email"}'::jsonb, '{"role":"admin"}'::jsonb, now(), now()),
      (v_citizen_uid, 'cit_fix15_' || v_citizen_uid || '@example.test', 'x', now(), '{"provider":"email"}'::jsonb, '{"role":"warga"}'::jsonb, now(), now());

    INSERT INTO public.user_roles (user_id, role)
    VALUES (v_admin_uid, 'admin'), (v_citizen_uid, 'citizen')
    ON CONFLICT (user_id) DO UPDATE SET role = EXCLUDED.role;

    INSERT INTO public.laporan (id, user_id, judul, deskripsi, kategori, lokasi, publication_state, road_access_status, created_at, updated_at)
    VALUES
      (v_rep_active, v_citizen_uid, 'Banjir', 'Jalan tergenang', 'Banjir', 'Jl. Antasari', 'published', 'disrupted', now() - INTERVAL '2 hours', now()),
      (v_rep_expired, v_citizen_uid, 'Banjir', 'Jalan tergenang lama', 'Banjir', 'Jl. Sudirman', 'published', 'impassable', now() - INTERVAL '25 hours', now()),
      (v_rep_pending, v_citizen_uid, 'Banjir', 'Pending', 'Banjir', 'Jl. Kartini', 'pending_admin', 'impassable', now() - INTERVAL '1 hour', now());

    SELECT count(*) INTO v_count
    FROM public.get_active_road_access_reports()
    WHERE id IN (v_rep_active, v_rep_expired, v_rep_pending);

    IF v_count <> 1 THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Expected exactly 1 active road access report, got %', v_count;
    END IF;

    PERFORM set_config('request.jwt.claim.sub', v_citizen_uid::TEXT, TRUE);
    PERFORM set_config('request.jwt.claim.role', 'authenticated', TRUE);
    BEGIN
      PERFORM public.admin_resolve_road_access(v_rep_active);
      RAISE EXCEPTION 'ASSERTION FAILED: Citizen was able to call admin_resolve_road_access';
    EXCEPTION WHEN OTHERS THEN
      IF SQLERRM LIKE 'ASSERTION FAILED%' THEN RAISE; END IF;
    END;

    PERFORM set_config('request.jwt.claim.sub', v_admin_uid::TEXT, TRUE);
    SELECT public.admin_resolve_road_access(v_rep_active) INTO v_resolved;
    IF NOT v_resolved THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Admin failed to resolve road access';
    END IF;

    SELECT count(*) INTO v_count
    FROM public.get_active_road_access_reports()
    WHERE id = v_rep_active;
    IF v_count <> 0 THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Resolved report still appears in active road access list';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.laporan WHERE id = v_rep_active AND publication_state = 'published') THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Original forum post was deleted or unpublished after road resolution';
    END IF;

    RAISE EXCEPTION 'FIXTURE_ROLLBACK_OK' USING ERRCODE = 'PT015';
  EXCEPTION
    WHEN SQLSTATE 'PT015' THEN
      NULL;
  END;
END $$;
