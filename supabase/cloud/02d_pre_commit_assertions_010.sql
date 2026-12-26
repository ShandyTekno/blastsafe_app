-- ============================================================================
-- BlastSafe 2.0 - Pre-Commit Security & Lifecycle Assertions untuk Migrasi 010
-- Dijalankan DI DALAM --single-transaction sebelum COMMIT.
-- Memverifikasi:
--   1. Tidak ada index duplikat `idx_report_capture_published_created_at`;
--      index kanonik `idx_report_capture_state_time` tersedia.
--   2. Semua fungsi SECURITY DEFINER migrasi 010 memakai `SET search_path = ''`.
--   3. Client INSERT tidak dapat memalsukan `created_at` (server memaksa NOW())
--      sementara `captured_at` tetap dipertahankan.
--   4. Laporan banjir & hujan <24 jam muncul di `get_active_map_reports`.
--   5. Laporan banjir & hujan >=24 jam tidak muncul di `get_active_map_reports`,
--      namun tetap tersedia di `get_public_reports` (Forum).
--   6. Laporan pending_validation, pending_admin, rejected, removed tidak bocor
--      ke `get_public_reports` maupun `get_active_map_reports`.
--   7. `anon` & warga biasa ditolak mengakses `admin_get_moderation_queue`;
--      admin aktif & terverifikasi dapat mengaksesnya.
--   8. Status CCTV `'restricted'` memenuhi constraint `cctv_cameras`.
--   9. Seluruh fixture uji sementara dibersihkan sebelum COMMIT.
-- ============================================================================

DO $$
DECLARE
  v_fn_name TEXT;
  v_proconfig TEXT[];
  v_uid_citizen UUID := '44444444-4444-4444-8444-444444444444';
  v_uid_admin UUID := '55555555-5555-4555-8555-555555555555';
  v_cctv_id UUID := '66666666-6666-4666-8666-666666666666';
  v_forged_created TIMESTAMPTZ;
  v_saved_captured TIMESTAMPTZ;
  v_blocked BOOLEAN;
  v_count INTEGER;
  v_admin_rows INTEGER;
BEGIN
  -- 1. Validasi index: kanonik ada, duplikat tidak ada
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'report_capture_metadata'
      AND indexname = 'idx_report_capture_state_time'
  ) THEN
    RAISE EXCEPTION 'ASSERTION FAILED: idx_report_capture_state_time is missing';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'report_capture_metadata'
      AND indexname = 'idx_report_capture_published_created_at'
  ) THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Duplicate index idx_report_capture_published_created_at must not exist';
  END IF;

  -- 2. Validasi SECURITY DEFINER + SET search_path = '' (format aktual PG 17)
  FOREACH v_fn_name IN ARRAY ARRAY[
    'guard_report_state_transitions',
    'get_public_reports',
    'get_active_map_reports',
    'admin_get_moderation_queue',
    'consume_routing_quota'
  ] LOOP
    SELECT p.proconfig INTO v_proconfig
    FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = v_fn_name
      AND p.prosecdef = TRUE;

    IF v_proconfig IS NULL OR NOT (
      'search_path=""' = ANY(v_proconfig)
      OR 'search_path=' = ANY(v_proconfig)
    ) THEN
      RAISE EXCEPTION 'ASSERTION FAILED: SECURITY DEFINER function % must enforce SET search_path = '''' (got %)',
        v_fn_name, v_proconfig;
    END IF;
  END LOOP;

  -- Pastikan fungsi internal tidak dapat dieksekusi oleh client
  IF has_function_privilege('anon', 'public.consume_routing_quota(uuid,integer,integer,integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.consume_routing_quota(uuid,integer,integer,integer)', 'EXECUTE')
     OR has_function_privilege('public', 'public.consume_routing_quota(uuid,integer,integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: consume_routing_quota must be restricted to service_role';
  END IF;

  -- 3. Siapkan fixture user (warga terverifikasi & admin aktif terverifikasi)
  INSERT INTO auth.users (id, email, email_confirmed_at)
  VALUES
    (v_uid_citizen, 'assert010_citizen@blastsafe.test', pg_catalog.now()),
    (v_uid_admin, 'assert010_admin@blastsafe.test', pg_catalog.now())
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'admin_profile_mutation')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.profiles (id, display_name, username, account_status, avatar_url)
  VALUES
    (v_uid_citizen, 'Warga Assert 010', 'assert010_warga', 'active', 'https://example.com/a.jpg'),
    (v_uid_admin, 'Admin Assert 010', 'assert010_admin', 'active', 'https://example.com/b.jpg')
  ON CONFLICT (id) DO UPDATE
  SET display_name = EXCLUDED.display_name,
      account_status = 'active';

  INSERT INTO public.user_roles (user_id, role)
  VALUES
    (v_uid_citizen, 'citizen'),
    (v_uid_admin, 'admin')
  ON CONFLICT (user_id) DO UPDATE SET role = EXCLUDED.role;

  DELETE FROM private.rpc_context
  WHERE tx_id = pg_catalog.txid_current() AND scope = 'admin_profile_mutation';

  -- 4. Uji anti-pemalsuan created_at oleh client (simulasi role authenticated)
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_uid_citizen::text, 'role', 'authenticated')::text,
    TRUE
  );
  SET LOCAL ROLE authenticated;

  INSERT INTO public.report_capture_metadata (
    report_id, author_id, idempotency_key, category, description, location_label,
    capture_lat, capture_lng, capture_accuracy_m, captured_at,
    incident_lat, incident_lng, media_object_key, created_at
  ) VALUES (
    'assert010_forge_ts', v_uid_citizen, 'idem_assert010_forge', 'banjir',
    'Uji anti pemalsuan timestamp', 'Bandar Lampung',
    -5.4292, 105.2610, 10, '2026-12-25T00:00:00Z',
    -5.4292, 105.2610, v_uid_citizen::text || '/assert010_forge_ts.jpg',
    pg_catalog.now() + INTERVAL '30 days'
  );

  RESET ROLE;

  SELECT created_at, captured_at INTO v_forged_created, v_saved_captured
  FROM public.report_capture_metadata
  WHERE report_id = 'assert010_forge_ts';

  IF v_forged_created > pg_catalog.now() + INTERVAL '1 minute' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Client was able to forge future created_at (%)', v_forged_created;
  END IF;
  IF v_saved_captured <> '2026-12-25T00:00:00Z'::timestamptz THEN
    RAISE EXCEPTION 'ASSERTION FAILED: captured_at metadata was not preserved';
  END IF;

  -- 5. Siapkan fixture laporan untuk uji lifecycle 24 jam & privasi state
  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.report_capture_metadata (
    report_id, author_id, idempotency_key, category, description, location_label,
    capture_lat, capture_lng, capture_accuracy_m, captured_at,
    incident_lat, incident_lng, publication_state, publication_source,
    media_object_key, created_at
  ) VALUES
    -- Banjir < 24 jam (HARUS tampil di peta aktif & forum)
    ('assert010_banjir_fresh', v_uid_citizen, 'idem_010_bf', 'banjir', 'Banjir baru', 'Sukabumi',
     -5.41, 105.29, 8, pg_catalog.now() - INTERVAL '2 hours', -5.41, 105.29,
     'published', 'admin', v_uid_citizen::text || '/assert010_banjir_fresh.jpg',
     pg_catalog.now() - INTERVAL '2 hours'),
    -- Hujan < 24 jam (HARUS tampil di peta aktif & forum)
    ('assert010_hujan_fresh', v_uid_citizen, 'idem_010_hf', 'hujan', 'Hujan baru', 'Kedaton',
     -5.38, 105.26, 12, pg_catalog.now() - INTERVAL '1 hour', -5.38, 105.26,
     'published', 'admin', v_uid_citizen::text || '/assert010_hujan_fresh.jpg',
     pg_catalog.now() - INTERVAL '1 hour'),
    -- Banjir >= 24 jam (TIDAK tampil di peta aktif, TETAP tampil di Forum)
    ('assert010_banjir_old', v_uid_citizen, 'idem_010_bo', 'banjir', 'Banjir lama', 'Panjang',
     -5.46, 105.31, 10, pg_catalog.now() - INTERVAL '25 hours', -5.46, 105.31,
     'published', 'admin', v_uid_citizen::text || '/assert010_banjir_old.jpg',
     pg_catalog.now() - INTERVAL '25 hours'),
    -- Hujan tepat 24 jam (TIDAK tampil di peta aktif, TETAP tampil di Forum)
    ('assert010_hujan_old', v_uid_citizen, 'idem_010_ho', 'hujan', 'Hujan lama', 'Rajabasa',
     -5.36, 105.24, 10, pg_catalog.now() - INTERVAL '24 hours', -5.36, 105.24,
     'published', 'admin', v_uid_citizen::text || '/assert010_hujan_old.jpg',
     pg_catalog.now() - INTERVAL '24 hours'),
    -- State privat: pending_validation, pending_admin, rejected, removed (TIDAK boleh bocor)
    ('assert010_pending_val', v_uid_citizen, 'idem_010_pv', 'banjir', 'Pending val', 'Kemiling',
     -5.39, 105.21, 10, pg_catalog.now(), -5.39, 105.21,
     'pending_validation', 'none', v_uid_citizen::text || '/assert010_pending_val.jpg', pg_catalog.now()),
    ('assert010_pending_adm', v_uid_citizen, 'idem_010_pa', 'banjir', 'Pending adm', 'Kemiling',
     -5.39, 105.21, 10, pg_catalog.now(), -5.39, 105.21,
     'pending_admin', 'none', v_uid_citizen::text || '/assert010_pending_adm.jpg', pg_catalog.now()),
    ('assert010_rejected', v_uid_citizen, 'idem_010_rj', 'banjir', 'Rejected', 'Kemiling',
     -5.39, 105.21, 10, pg_catalog.now(), -5.39, 105.21,
     'rejected', 'none', v_uid_citizen::text || '/assert010_rejected.jpg', pg_catalog.now()),
    ('assert010_removed', v_uid_citizen, 'idem_010_rm', 'banjir', 'Removed', 'Kemiling',
     -5.39, 105.21, 10, pg_catalog.now(), -5.39, 105.21,
     'removed', 'none', v_uid_citizen::text || '/assert010_removed.jpg', pg_catalog.now());

  DELETE FROM private.rpc_context
  WHERE tx_id = pg_catalog.txid_current() AND scope = 'report_state_mutation';

  -- 6. Verifikasi get_active_map_reports & get_public_reports sebagai `anon`
  SET LOCAL ROLE anon;

  SELECT COUNT(*) INTO v_count
  FROM public.get_active_map_reports(200)
  WHERE report_id IN ('assert010_banjir_fresh', 'assert010_hujan_fresh');
  IF v_count <> 2 THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Expected 2 fresh banjir/hujan reports on active map, got %', v_count;
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM public.get_active_map_reports(200)
  WHERE report_id IN (
    'assert010_banjir_old', 'assert010_hujan_old',
    'assert010_pending_val', 'assert010_pending_adm', 'assert010_rejected', 'assert010_removed'
  );
  IF v_count <> 0 THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Expired (>=24h) or private reports leaked into get_active_map_reports (%)', v_count;
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM public.get_public_reports(200)
  WHERE report_id IN ('assert010_banjir_old', 'assert010_hujan_old');
  IF v_count <> 2 THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Old (>24h) published reports must remain visible in get_public_reports (got %)', v_count;
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM public.get_public_reports(200)
  WHERE report_id IN ('assert010_pending_val', 'assert010_pending_adm', 'assert010_rejected', 'assert010_removed');
  IF v_count <> 0 THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: Private/non-published reports leaked into get_public_reports (%)', v_count;
  END IF;

  -- `anon` TIDAK boleh mengakses admin_get_moderation_queue
  v_blocked := FALSE;
  BEGIN
    PERFORM * FROM public.admin_get_moderation_queue();
  EXCEPTION WHEN insufficient_privilege OR SQLSTATE '42501' OR OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'ASSERTION FAILED: anon was able to access admin_get_moderation_queue';
  END IF;

  -- 7. Warga biasa TIDAK boleh mengakses admin_get_moderation_queue
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_uid_citizen::text, 'role', 'authenticated')::text,
    TRUE
  );
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM * FROM public.admin_get_moderation_queue();
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'ASSERTION FAILED: citizen was able to access admin_get_moderation_queue';
  END IF;

  -- 8. Admin aktif & terverifikasi BOLEH mengakses admin_get_moderation_queue
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_uid_admin::text, 'role', 'authenticated')::text,
    TRUE
  );
  SET LOCAL ROLE authenticated;
  SELECT COUNT(*) INTO v_admin_rows
  FROM public.admin_get_moderation_queue()
  WHERE report_id = 'assert010_pending_val';
  RESET ROLE;
  IF v_admin_rows < 1 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: active verified admin could not see pending_validation in admin_get_moderation_queue';
  END IF;

  -- 9. Uji status CCTV 'restricted' memenuhi constraint & kuota routing per-user + global
  INSERT INTO public.cctv_cameras (
    id, name, district_id, address, lat, lng, provider_name, stream_type, is_active, health_status
  ) VALUES (
    v_cctv_id, 'CCTV Assert Restricted', '18.71.01', 'Jl. Uji 403', -5.40, 105.26,
    'Dishub Test', 'hls', TRUE, 'restricted'
  );

  IF public.consume_routing_quota(v_uid_citizen, 1, 300, 1800) <> 'ok' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: First routing quota call should succeed';
  END IF;
  IF public.consume_routing_quota(v_uid_citizen, 1, 300, 1800) <> 'user_rate_limited' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Second routing quota call should hit per-user rate limit';
  END IF;
  IF public.consume_routing_quota(v_uid_admin, 20, 300, 0) <> 'global_quota_exceeded' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Global quota limit was not enforced';
  END IF;

  -- 10. Bersihkan SELURUH fixture uji sementara sebelum COMMIT
  DELETE FROM private.routing_rate_limits WHERE user_id IN (v_uid_citizen, v_uid_admin);
  UPDATE private.routing_global_quota
  SET request_count = GREATEST(request_count - 1, 0)
  WHERE quota_date = (pg_catalog.now() AT TIME ZONE 'UTC')::DATE;
  DELETE FROM public.cctv_cameras WHERE id = v_cctv_id;
  DELETE FROM public.report_capture_metadata WHERE report_id LIKE 'assert010_%';
  DELETE FROM public.user_roles WHERE user_id IN (v_uid_citizen, v_uid_admin);
  DELETE FROM public.profiles WHERE id IN (v_uid_citizen, v_uid_admin);
  DELETE FROM auth.users WHERE id IN (v_uid_citizen, v_uid_admin);
END $$;
