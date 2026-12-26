-- ============================================================================
-- BlastSafe 2.0 - Pre-Commit Security Assertions untuk Migrasi 009
-- Dijalankan DI DALAM --single-transaction sebelum COMMIT.
-- Memverifikasi policy INSERT `TO authenticated`, search_path='',
-- serta simulasi akses nyata anon, warga aktif, akun diblokir, dan eskalasi role.
-- ============================================================================

DO $$
DECLARE
  v_insert_roles name[];
  v_guard_sp TEXT[];
  v_comments_sp TEXT[];
  v_unexpected_policies INTEGER;
  v_blocked BOOLEAN;
  v_row_count INTEGER;
  v_status_check TEXT;
  v_name_after TEXT;
  v_uid_a UUID := '11111111-1111-4111-8111-111111111111';
  v_uid_b UUID := '22222222-2222-4222-8222-222222222222';
  v_uid_blocked UUID := '33333333-3333-4333-8333-333333333333';
BEGIN
  -- 1. Pastikan policy INSERT pada `public.profiles` khusus `authenticated`
  SELECT roles INTO v_insert_roles
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'profiles'
    AND policyname = 'Users insert own profile'
    AND cmd = 'INSERT';

  IF v_insert_roles IS NULL OR v_insert_roles <> ARRAY['authenticated']::name[] THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Users insert own profile policy must target TO authenticated only';
  END IF;

  -- Pastikan tidak ada policy UPDATE/ALL permisif lain pada `public.profiles`
  SELECT COUNT(*) INTO v_unexpected_policies
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'profiles'
    AND cmd IN ('UPDATE', 'ALL')
    AND policyname <> 'Users update own profile fields';

  IF v_unexpected_policies > 0 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Unexpected UPDATE/ALL policies found on public.profiles (%).', v_unexpected_policies;
  END IF;

  -- 2. Pastikan fungsi SECURITY DEFINER menggunakan SET search_path = ''
  SELECT p.proconfig INTO v_guard_sp
  FROM pg_catalog.pg_proc p
  JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'guard_profile_internal_fields'
    AND p.prosecdef = TRUE;

  SELECT p.proconfig INTO v_comments_sp
  FROM pg_catalog.pg_proc p
  JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'get_public_comments'
    AND p.prosecdef = TRUE;

  IF NOT (
       'search_path=""' = ANY(COALESCE(v_guard_sp, ARRAY[]::text[]))
       OR 'search_path=' = ANY(COALESCE(v_guard_sp, ARRAY[]::text[]))
     )
     OR NOT (
       'search_path=""' = ANY(COALESCE(v_comments_sp, ARRAY[]::text[]))
       OR 'search_path=' = ANY(COALESCE(v_comments_sp, ARRAY[]::text[]))
     ) THEN
    RAISE EXCEPTION 'ASSERTION FAILED: SECURITY DEFINER functions must enforce SET search_path = '''' (guard=%, comments=%)',
      v_guard_sp, v_comments_sp;
  END IF;

  IF has_function_privilege('anon', 'public.guard_profile_internal_fields()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.guard_profile_internal_fields()', 'EXECUTE')
     OR has_function_privilege('public', 'public.guard_profile_internal_fields()', 'EXECUTE') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: trigger function must not be executable by client roles';
  END IF;

  -- 3. Uji role `anon`: ditolak INSERT pada profiles
  SET LOCAL ROLE anon;
  v_blocked := FALSE;
  BEGIN
    INSERT INTO public.profiles (id, display_name, username)
    VALUES (v_uid_a, 'Anon Test', 'anon_test_user');
  EXCEPTION WHEN insufficient_privilege OR SQLSTATE '42501' THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'ASSERTION FAILED: anon was allowed to insert into profiles';
  END IF;

  -- 4. Siapkan fixture uji sementara (gunakan private.rpc_context agar v_uid_blocked benar-benar berstatus 'blocked')
  INSERT INTO auth.users (id, email)
  VALUES
    (v_uid_a, 'assert_a@blastsafe.test'),
    (v_uid_b, 'assert_b@blastsafe.test'),
    (v_uid_blocked, 'assert_blk@blastsafe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (txid_current(), 'admin_profile_mutation')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.profiles (id, display_name, username, account_status)
  VALUES
    (v_uid_a, 'Warga A', 'assert_warga_a', 'active'),
    (v_uid_b, 'Warga B', 'assert_warga_b', 'active'),
    (v_uid_blocked, 'Warga Blocked', 'assert_warga_blk', 'blocked')
  ON CONFLICT (id) DO UPDATE
  SET display_name = EXCLUDED.display_name,
      account_status = EXCLUDED.account_status;

  DELETE FROM private.rpc_context
  WHERE tx_id = txid_current() AND scope = 'admin_profile_mutation';

  SELECT account_status INTO v_status_check
  FROM public.profiles
  WHERE id = v_uid_blocked;

  IF v_status_check IS DISTINCT FROM 'blocked' THEN
    RAISE EXCEPTION 'ASSERTION SETUP FAILED: v_uid_blocked expected blocked, got %', v_status_check;
  END IF;

  -- 5. Simulasi warga aktif A mencoba mengubah profil B -> 0 baris berubah & nama B tetap utuh
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_uid_a::text, 'role', 'authenticated')::text, TRUE);
  SET LOCAL ROLE authenticated;

  UPDATE public.profiles SET display_name = 'Hijacked' WHERE id = v_uid_b;
  GET DIAGNOSTICS v_row_count = ROW_COUNT;
  IF v_row_count > 0 THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Citizen A updated % rows on Citizen B profile', v_row_count;
  END IF;

  -- Warga aktif A mencoba insert profil milik B -> harus DITOLAK RLS
  v_blocked := FALSE;
  BEGIN
    INSERT INTO public.profiles (id, display_name, username)
    VALUES (v_uid_b, 'Spoof B', 'spoof_b_user');
  EXCEPTION WHEN insufficient_privilege OR SQLSTATE '42501' THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Citizen A inserted profile for another UID';
  END IF;

  -- Warga aktif A mencoba mengubah created_at sendiri -> harus DITOLAK trigger
  v_blocked := FALSE;
  BEGIN
    UPDATE public.profiles SET created_at = '2020-01-01T00:00:00Z' WHERE id = v_uid_a;
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Citizen A was able to modify created_at';
  END IF;

  -- Warga aktif A mencoba eskalasi role ke admin -> harus DITOLAK
  v_blocked := FALSE;
  BEGIN
    INSERT INTO public.user_roles (user_id, role) VALUES (v_uid_a, 'admin');
  EXCEPTION WHEN insufficient_privilege OR SQLSTATE '42501' THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Citizen A escalated role to admin';
  END IF;
  RESET ROLE;

  SELECT display_name INTO v_name_after FROM public.profiles WHERE id = v_uid_b;
  IF v_name_after IS DISTINCT FROM 'Warga B' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Citizen B display_name mutated to %', v_name_after;
  END IF;

  -- 6. Simulasi akun diblokir mencoba update profilnya -> 0 baris berubah & nilai tetap 'Warga Blocked'
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_uid_blocked::text, 'role', 'authenticated')::text, TRUE);
  SET LOCAL ROLE authenticated;

  v_blocked := FALSE;
  BEGIN
    UPDATE public.profiles SET display_name = 'Unblock Me' WHERE id = v_uid_blocked;
    GET DIAGNOSTICS v_row_count = ROW_COUNT;
    IF v_row_count = 0 THEN
      v_blocked := TRUE;
    END IF;
  EXCEPTION WHEN insufficient_privilege OR SQLSTATE '42501' THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;

  SELECT display_name INTO v_name_after FROM public.profiles WHERE id = v_uid_blocked;
  IF NOT v_blocked OR v_name_after IS DISTINCT FROM 'Warga Blocked' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Blocked user updated own profile (blocked=%, name=%)',
      v_blocked, v_name_after;
  END IF;

  -- 7. Bersihkan seluruh fixture uji sementara & pastikan terhapus
  DELETE FROM auth.users WHERE id IN (v_uid_a, v_uid_b, v_uid_blocked);
  PERFORM set_config('request.jwt.claims', '', TRUE);

  IF EXISTS (SELECT 1 FROM auth.users WHERE id IN (v_uid_a, v_uid_b, v_uid_blocked)) THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Temporary test fixtures were not cleaned up';
  END IF;

  RAISE NOTICE 'ALL 009 PRE-COMMIT SECURITY ASSERTIONS PASSED.';
END $$;
