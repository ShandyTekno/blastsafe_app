-- ============================================================================
-- BlastSafe 2.0 - Pre-Commit Security Assertions untuk Migrasi 011
-- Dijalankan DI DALAM --single-transaction sebelum COMMIT.
-- Memverifikasi:
--   1. `check_username_availability` adalah SECURITY DEFINER dengan `SET search_path = ''`.
--   2. Kolom `suppress_google_avatar` tersedia pada `public.profiles` (default FALSE).
--   3. Format tidak valid mengembalikan FALSE.
--   4. Username yang sudah dipakai pengguna lain mengembalikan FALSE (case-insensitive).
--   5. Pengguna yang sedang login tetap dapat memakai username miliknya sendiri (TRUE).
--   6. `anon` & warga biasa (`authenticated`) TIDAK dapat membaca langsung profil privat
--      milik pengguna lain tanpa mengubah policy RLS existing.
--   7. Fixture menggunakan `gen_random_uuid()` + identitas unik dan dibersihkan sebelum COMMIT.
-- ============================================================================

DO $$
DECLARE
  v_proconfig TEXT[];
  v_uid_a UUID := gen_random_uuid();
  v_uid_b UUID := gen_random_uuid();
  v_uname_a TEXT := 'assert011_a_' || substr(replace(v_uid_a::text, '-', ''), 1, 12);
  v_uname_b TEXT := 'assert011_b_' || substr(replace(v_uid_b::text, '-', ''), 1, 12);
  v_uname_fresh TEXT := 'assert011_ok_' || substr(replace(v_uid_a::text, '-', ''), 1, 10);
  v_res BOOLEAN;
  v_leaked_rows INTEGER;
  v_chk_a TEXT;
  v_chk_b TEXT;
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

  -- 2. Validasi kolom suppress_google_avatar pada public.profiles
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'profiles'
      AND column_name = 'suppress_google_avatar'
  ) THEN
    RAISE EXCEPTION 'ASSERTION FAILED: suppress_google_avatar column missing on public.profiles';
  END IF;

  -- 3. Siapkan fixture unik dengan gen_random_uuid() (tidak menimpa akun existing)
  --    Catatan: trigger handle_new_auth_user() otomatis membuat baris profiles,
  --    sehingga gunakan UPSERT berdasarkan UUID fixture yang baru dibuat.
  INSERT INTO auth.users (id, email, email_confirmed_at)
  VALUES
    (v_uid_a, v_uname_a || '@blastsafe.test', pg_catalog.now()),
    (v_uid_b, v_uname_b || '@blastsafe.test', pg_catalog.now());

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'admin_profile_mutation')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.profiles (id, display_name, username, account_status)
  VALUES
    (v_uid_a, 'User A 011', v_uname_a, 'active'),
    (v_uid_b, 'User B 011', v_uname_b, 'active')
  ON CONFLICT (id) DO UPDATE
  SET display_name = EXCLUDED.display_name,
      username = EXCLUDED.username,
      account_status = EXCLUDED.account_status;

  DELETE FROM private.rpc_context
  WHERE tx_id = pg_catalog.txid_current() AND scope = 'admin_profile_mutation';

  SELECT username INTO v_chk_a FROM public.profiles WHERE id = v_uid_a;
  SELECT username INTO v_chk_b FROM public.profiles WHERE id = v_uid_b;
  IF v_chk_a IS DISTINCT FROM v_uname_a OR v_chk_b IS DISTINCT FROM v_uname_b THEN
    RAISE EXCEPTION 'ASSERTION SETUP FAILED: Fixture profiles not initialized properly (a=%, b=%)', v_chk_a, v_chk_b;
  END IF;

  -- 4. Uji sebagai `anon`: RPC ketersediaan & penolakan SELECT langsung ke profiles
  SET LOCAL ROLE anon;

  IF public.check_username_availability('ab') <> FALSE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Too-short username should return FALSE';
  END IF;

  IF public.check_username_availability('bad name!') <> FALSE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Invalid characters should return FALSE';
  END IF;

  IF public.check_username_availability(UPPER(v_uname_a)) <> FALSE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Taken username (case-insensitive) must return FALSE for anon';
  END IF;

  IF public.check_username_availability(v_uname_fresh) <> TRUE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Unused valid username should return TRUE for anon';
  END IF;

  BEGIN
    SELECT COUNT(*) INTO v_leaked_rows
    FROM public.profiles
    WHERE id IN (v_uid_a, v_uid_b);
    IF v_leaked_rows > 0 THEN
      RESET ROLE;
      RAISE EXCEPTION 'ASSERTION FAILED: anon was able to read % private profile rows directly', v_leaked_rows;
    END IF;
  EXCEPTION WHEN insufficient_privilege OR SQLSTATE '42501' THEN
    -- Ditolak oleh GRANT/RLS sesuai harapan
    NULL;
  END;

  RESET ROLE;

  -- 5. Uji sebagai `authenticated` (User A): tidak bisa membaca profil User B
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_uid_a::text, 'role', 'authenticated')::text,
    TRUE
  );
  SET LOCAL ROLE authenticated;

  -- Milik sendiri harus TRUE
  SELECT public.check_username_availability(UPPER(v_uname_a)) INTO v_res;
  IF v_res <> TRUE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: User should be allowed to keep own username';
  END IF;

  -- Milik User B harus FALSE
  SELECT public.check_username_availability(v_uname_b) INTO v_res;
  IF v_res <> FALSE THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: User A must not be allowed to take User B username';
  END IF;

  -- User A tidak boleh membaca langsung profil privat milik User B
  SELECT COUNT(*) INTO v_leaked_rows
  FROM public.profiles
  WHERE id = v_uid_b;
  IF v_leaked_rows > 0 THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Authenticated user A read private profile of user B (% rows)', v_leaked_rows;
  END IF;

  RESET ROLE;

  -- 6. Bersihkan hanya fixture uji berdasarkan UUID unik
  DELETE FROM public.profiles WHERE id IN (v_uid_a, v_uid_b);
  DELETE FROM auth.users WHERE id IN (v_uid_a, v_uid_b);
END $$;
