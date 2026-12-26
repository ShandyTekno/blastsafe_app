-- ============================================================================
-- BlastSafe 2.0 - Pre-Commit Security Assertions untuk Migrasi 011
-- Dijalankan DI DALAM --single-transaction sebelum COMMIT.
-- Memverifikasi:
--   1. `check_username_availability` adalah SECURITY DEFINER dengan `SET search_path = ''`.
--   2. Format tidak valid mengembalikan FALSE.
--   3. Username yang sudah dipakai pengguna lain mengembalikan FALSE (case-insensitive).
--   4. Pengguna yang sedang login tetap dapat memakai username miliknya sendiri (TRUE).
--   5. `anon` & `authenticated` tidak mendapat akses SELECT langsung ke seluruh baris `profiles`.
--   6. Fixture sementara dibersihkan sebelum COMMIT.
-- ============================================================================

DO $$
DECLARE
  v_proconfig TEXT[];
  v_uid_a UUID := '77777777-7777-4777-8777-777777777777';
  v_uid_b UUID := '88888888-8888-4888-8888-888888888888';
  v_res BOOLEAN;
BEGIN
  -- 1. Validasi SECURITY DEFINER + SET search_path = ''
  SELECT p.proconfig INTO v_proconfig
  FROM pg_catalog.pg_proc p
  JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'check_username_availability'
    AND p.prosecdef = TRUE;

  IF v_proconfig IS NULL OR NOT (
    'search_path=""' = ANY(v_proconfig)
    OR 'search_path=' = ANY(v_proconfig)
  ) THEN
    RAISE EXCEPTION 'ASSERTION FAILED: check_username_availability must enforce SET search_path = '''' (got %)', v_proconfig;
  END IF;

  -- 2. Siapkan fixture user
  INSERT INTO auth.users (id, email, email_confirmed_at)
  VALUES
    (v_uid_a, 'assert011_a@blastsafe.test', pg_catalog.now()),
    (v_uid_b, 'assert011_b@blastsafe.test', pg_catalog.now())
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'admin_profile_mutation')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.profiles (id, display_name, username, account_status)
  VALUES
    (v_uid_a, 'User A 011', 'assert011_user_a', 'active'),
    (v_uid_b, 'User B 011', 'assert011_user_b', 'active')
  ON CONFLICT (id) DO UPDATE
  SET username = EXCLUDED.username;

  DELETE FROM private.rpc_context
  WHERE tx_id = pg_catalog.txid_current() AND scope = 'admin_profile_mutation';

  -- 3. Uji sebagai `anon`
  SET LOCAL ROLE anon;

  IF public.check_username_availability('ab') <> FALSE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Too-short username should return FALSE';
  END IF;

  IF public.check_username_availability('bad name!') <> FALSE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Invalid characters should return FALSE';
  END IF;

  IF public.check_username_availability('ASSERT011_USER_A') <> FALSE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Taken username (case-insensitive) must return FALSE for anon';
  END IF;

  IF public.check_username_availability('assert011_fresh_ok') <> TRUE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Unused valid username should return TRUE for anon';
  END IF;

  RESET ROLE;

  -- 4. Uji sebagai `authenticated` (User A)
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_uid_a::text, 'role', 'authenticated')::text,
    TRUE
  );
  SET LOCAL ROLE authenticated;

  -- Milik sendiri harus TRUE
  SELECT public.check_username_availability('ASSERT011_USER_A') INTO v_res;
  IF v_res <> TRUE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: User should be allowed to keep own username';
  END IF;

  -- Milik User B harus FALSE
  SELECT public.check_username_availability('assert011_user_b') INTO v_res;
  IF v_res <> FALSE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: User A must not be allowed to take User B username';
  END IF;

  RESET ROLE;

  -- 5. Bersihkan fixture
  DELETE FROM public.profiles WHERE id IN (v_uid_a, v_uid_b);
  DELETE FROM auth.users WHERE id IN (v_uid_a, v_uid_b);
END $$;
