-- =============================================================================
-- BlastSafe 2.0 — Pre-Commit Security & Functional Assertions untuk Migrasi 012
-- Dijalankan dalam 1 transaksi yang sama dengan migrasi 012 sebelum COMMIT.
-- =============================================================================

DO $$
DECLARE
  v_missing_cols INTEGER;
  v_fn_rec RECORD;
  v_pub_priv BOOLEAN;
  v_anon_priv BOOLEAN;
  v_auth_priv BOOLEAN;
  v_fixture_uid UUID := gen_random_uuid();
  v_fixture_report TEXT := 'rpt_assert_012_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_res_state TEXT;
  v_quota_res TEXT;
  v_i INTEGER;
BEGIN
  -- 1. Verifikasi kolom baru pada public.ai_assessments
  SELECT COUNT(*) INTO v_missing_cols
  FROM (VALUES ('decision'), ('detected_category'), ('confidence'), ('analysis_reason'), ('recommendation_only'), ('token_usage'), ('status')) AS req(col)
  WHERE NOT EXISTS (
    SELECT 1 FROM information_schema.columns c
    WHERE c.table_schema = 'public'
      AND c.table_name = 'ai_assessments'
      AND c.column_name = req.col
  );
  IF v_missing_cols > 0 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Missing required columns on public.ai_assessments';
  END IF;

  -- 2. Verifikasi SECURITY DEFINER + SET search_path = '' + privilege minimal
  FOR v_fn_rec IN
    SELECT p.oid, p.proname, p.prosecdef, p.proconfig
    FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('consume_ai_moderation_quota', 'ai_record_recommendation')
  LOOP
    IF NOT v_fn_rec.prosecdef THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Function % must be SECURITY DEFINER', v_fn_rec.proname;
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM unnest(COALESCE(v_fn_rec.proconfig, ARRAY[]::TEXT[])) cfg
      WHERE cfg IN ('search_path=', 'search_path=""')
    ) THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Function % must enforce SET search_path = ''''', v_fn_rec.proname;
    END IF;

    SELECT has_function_privilege('public', v_fn_rec.oid, 'EXECUTE') INTO v_pub_priv;
    SELECT has_function_privilege('anon', v_fn_rec.oid, 'EXECUTE') INTO v_anon_priv;
    SELECT has_function_privilege('authenticated', v_fn_rec.oid, 'EXECUTE') INTO v_auth_priv;
    IF v_pub_priv OR v_anon_priv OR v_auth_priv THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Function % must NOT be executable by PUBLIC/anon/authenticated', v_fn_rec.proname;
    END IF;
  END LOOP;

  -- 3. Verifikasi tabel kuota private tidak dapat diakses client
  IF has_table_privilege('anon', 'private.ai_moderation_daily_quota', 'SELECT')
     OR has_table_privilege('authenticated', 'private.ai_moderation_daily_quota', 'SELECT') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: private.ai_moderation_daily_quota exposed to client';
  END IF;

  -- 4. Uji fungsional: recommendation-only (tidak auto-publish / tidak auto-reject) & idempotency
  INSERT INTO public.report_capture_metadata (
    report_id, author_id, category, description, location_label,
    capture_lat, capture_lng, capture_accuracy_m, captured_at,
    incident_lat, incident_lng, media_object_key, publication_state
  ) VALUES (
    v_fixture_report, v_fixture_uid, 'Banjir', 'Fixture test 012', 'Bandar Lampung',
    -5.4, 105.2, 10, NOW(), -5.4, 105.2, 'fixture/key.jpg', 'pending_validation'
  );

  v_res_state := public.ai_record_recommendation(
    v_fixture_report,
    'idem_012_' || v_fixture_report,
    'RELEVANT',
    'banjir',
    0.92,
    'Sesuai kategori banjir',
    '["RELEVANT"]'::jsonb,
    'gemini-3.5-flash-lite',
    'v1.1',
    'completed',
    '{"totalTokenCount": 120}'::jsonb
  );
  IF v_res_state <> 'pending_admin' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: RELEVANT must stay pending_admin in recommendation mode (got %)', v_res_state;
  END IF;

  -- Uji idempotency: pemanggilan ulang dengan key yang sama tidak error & mengembalikan state yang sama
  v_res_state := public.ai_record_recommendation(
    v_fixture_report,
    'idem_012_' || v_fixture_report,
    'IRRELEVANT',
    'tidak_relevan',
    0.10,
    'Duplicate key test',
    '[]'::jsonb,
    'gemini-3.5-flash-lite',
    'v1.1',
    'completed',
    '{}'::jsonb
  );
  IF v_res_state <> 'pending_admin' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Idempotent replay changed state unexpectedly';
  END IF;

  -- Bersihkan fixture laporan & assessment
  DELETE FROM public.ai_assessments WHERE report_id = v_fixture_report;
  DELETE FROM public.report_capture_metadata WHERE report_id = v_fixture_report;

  -- 5. Uji batas kuota per-user (maks 5/jam)
  FOR v_i IN 1..5 LOOP
    v_quota_res := public.consume_ai_moderation_quota(v_fixture_uid, 5, 12, 450);
    IF v_quota_res <> 'ok' THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Quota check % failed unexpectedly: %', v_i, v_quota_res;
    END IF;
  END LOOP;
  v_quota_res := public.consume_ai_moderation_quota(v_fixture_uid, 5, 12, 450);
  IF v_quota_res <> 'user_quota_exceeded' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected user_quota_exceeded on 6th call, got %', v_quota_res;
  END IF;

  -- Bersihkan sisa counter fixture agar kuota produksi tidak terpotong
  DELETE FROM private.ai_moderation_user_quota WHERE user_id = v_fixture_uid;
  UPDATE private.ai_moderation_daily_quota
  SET request_count = GREATEST(0, request_count - 5)
  WHERE quota_date = (pg_catalog.now() AT TIME ZONE 'America/Los_Angeles')::DATE;
  UPDATE private.ai_moderation_minute_quota
  SET request_count = GREATEST(0, request_count - 5)
  WHERE minute_bucket = pg_catalog.date_trunc('minute', pg_catalog.now());
END $$;
