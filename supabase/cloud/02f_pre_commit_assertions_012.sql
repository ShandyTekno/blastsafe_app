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
  v_svc_priv BOOLEAN;
  v_fixture_uid UUID := gen_random_uuid();
  v_fixture_email TEXT := 'fixture_012_' || replace(gen_random_uuid()::TEXT, '-', '') || '@blastsafe.local';
  v_fixture_report TEXT := 'rpt_assert_012_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_fixture_report_final TEXT := 'rpt_assert_012_fin_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_res_state TEXT;
  v_claim_res TEXT;
  v_quota_res TEXT;
  v_i INTEGER;
BEGIN
  -- 1. Verifikasi kolom baru pada public.ai_assessments
  SELECT COUNT(*) INTO v_missing_cols
  FROM (VALUES ('decision'), ('detected_category'), ('confidence'), ('analysis_reason'), ('recommendation_only'), ('token_usage'), ('status'), ('content_hash'), ('job_claimed_at')) AS req(col)
  WHERE NOT EXISTS (
    SELECT 1 FROM information_schema.columns c
    WHERE c.table_schema = 'public'
      AND c.table_name = 'ai_assessments'
      AND c.column_name = req.col
  );
  IF v_missing_cols > 0 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Missing required columns on public.ai_assessments';
  END IF;

  -- 2. Verifikasi signature RPC eksplisit, SECURITY DEFINER, SET search_path = '', dan privilege
  FOR v_fn_rec IN
    SELECT p.oid, p.proname, p.prosecdef, p.proconfig
    FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'ai_verify_fixture_allowlist',
        'ai_claim_moderation_job',
        'consume_ai_moderation_quota',
        'ai_record_token_usage',
        'ai_record_recommendation'
      )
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
    SELECT has_function_privilege('service_role', v_fn_rec.oid, 'EXECUTE') INTO v_svc_priv;
    IF v_pub_priv OR v_anon_priv OR v_auth_priv OR NOT v_svc_priv THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Function % privilege mismatch (pub=%, anon=%, auth=%, svc=%)',
        v_fn_rec.proname, v_pub_priv, v_anon_priv, v_auth_priv, v_svc_priv;
    END IF;
  END LOOP;

  -- 3. Verifikasi tabel privat tidak dapat diakses client
  IF has_table_privilege('anon', 'private.ai_moderation_daily_quota', 'SELECT')
     OR has_table_privilege('authenticated', 'private.ai_moderation_daily_quota', 'SELECT')
     OR has_table_privilege('anon', 'private.ai_moderation_jobs', 'SELECT')
     OR has_table_privilege('authenticated', 'private.ai_moderation_jobs', 'SELECT')
     OR has_table_privilege('anon', 'private.ai_fixture_allowlist', 'SELECT')
     OR has_table_privilege('authenticated', 'private.ai_fixture_allowlist', 'SELECT') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: private AI moderation tables exposed to client';
  END IF;

  -- 4. Buat akun fixture di auth.users (trigger handle_new_auth_user otomatis membuat profiles + user_roles)
  INSERT INTO auth.users (
    id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
    created_at, updated_at, raw_app_meta_data, raw_user_meta_data
  ) VALUES (
    v_fixture_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    v_fixture_email, '$2a$10$fixturehashdonotuse000000000000000000000000000000', NOW(),
    NOW(), NOW(), '{"provider":"email","providers":["email"]}'::jsonb, '{"display_name":"Fixture 012"}'::jsonb
  );

  -- 5. Uji laporan pending_validation dengan kategori kanonik 'banjir' & idempotency_key valid
  INSERT INTO public.report_capture_metadata (
    report_id, author_id, idempotency_key, category, description, location_label,
    capture_lat, capture_lng, capture_accuracy_m, captured_at,
    incident_lat, incident_lng, media_object_key, publication_state
  ) VALUES (
    v_fixture_report, v_fixture_uid, 'rep_idem_' || v_fixture_report,
    'banjir', 'Fixture test 012', 'Bandar Lampung',
    -5.4, 105.2, 10, NOW(), -5.4, 105.2, v_fixture_uid::TEXT || '/' || v_fixture_report || '.jpg', 'pending_validation'
  );

  -- 6. Uji Atomic Job Claim & Concurrent Claim Protection
  v_claim_res := public.ai_claim_moderation_job(v_fixture_report, 'gemini-3.5-flash-lite', 'hash_abc', 60);
  IF v_claim_res <> 'claimed' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected claimed, got %', v_claim_res;
  END IF;
  v_claim_res := public.ai_claim_moderation_job(v_fixture_report, 'gemini-3.5-flash-lite', 'hash_abc', 60);
  IF v_claim_res <> 'already_claimed' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected already_claimed on concurrent claim, got %', v_claim_res;
  END IF;

  -- 7. Uji recommendation-only (RELEVANT tetap pending_admin, tidak auto-publish)
  v_res_state := public.ai_record_recommendation(
    v_fixture_report,
    v_fixture_report || ':gemini-3.5-flash-lite:hash_abc',
    'RELEVANT',
    'banjir',
    0.92,
    'Sesuai kategori banjir',
    '["RELEVANT"]'::jsonb,
    'gemini-3.5-flash-lite',
    'v1.1',
    'completed',
    '{"totalTokenCount": 120}'::jsonb,
    'hash_abc'
  );
  IF v_res_state <> 'pending_admin' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: RELEVANT must stay pending_admin (got %)', v_res_state;
  END IF;

  -- 8. Uji perlindungan keputusan admin final (rejected tidak boleh tertimpa)
  INSERT INTO public.report_capture_metadata (
    report_id, author_id, idempotency_key, category, description, location_label,
    capture_lat, capture_lng, capture_accuracy_m, captured_at,
    incident_lat, incident_lng, media_object_key, publication_state
  ) VALUES (
    v_fixture_report_final, v_fixture_uid, 'rep_idem_' || v_fixture_report_final,
    'banjir', 'Fixture final rejected 012', 'Bandar Lampung',
    -5.4, 105.2, 10, NOW(), -5.4, 105.2, v_fixture_uid::TEXT || '/' || v_fixture_report_final || '.jpg', 'rejected'
  );
  v_res_state := public.ai_record_recommendation(
    v_fixture_report_final,
    v_fixture_report_final || ':gemini-3.5-flash-lite:hash_fin',
    'RELEVANT',
    'banjir',
    0.95,
    'Should not override rejected',
    '[]'::jsonb,
    'gemini-3.5-flash-lite',
    'v1.1',
    'completed',
    '{}'::jsonb,
    'hash_fin'
  );
  IF v_res_state <> 'rejected' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: AI overwrote final rejected state (got %)', v_res_state;
  END IF;

  -- 9. Uji idempotency cross-report harus ditolak
  BEGIN
    PERFORM public.ai_record_recommendation(
      v_fixture_report_final,
      v_fixture_report || ':gemini-3.5-flash-lite:hash_abc',
      'IRRELEVANT',
      'tidak_relevan',
      0.10,
      'Cross report replay',
      '[]'::jsonb,
      'gemini-3.5-flash-lite',
      'v1.1',
      'completed',
      '{}'::jsonb,
      'hash_abc'
    );
    RAISE EXCEPTION 'ASSERTION FAILED: Cross-report idempotency key reuse was not blocked';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%already bound to report%' THEN
      RAISE;
    END IF;
  END;

  -- 10. Uji batas kuota per-user (maks 5/jam) & TPM
  FOR v_i IN 1..5 LOOP
    v_quota_res := public.consume_ai_moderation_quota(v_fixture_uid, 2000, 5, 12, 450, 200000);
    IF v_quota_res <> 'ok' THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Quota check % failed: %', v_i, v_quota_res;
    END IF;
  END LOOP;
  v_quota_res := public.consume_ai_moderation_quota(v_fixture_uid, 2000, 5, 12, 450, 200000);
  IF v_quota_res <> 'user_quota_exceeded' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected user_quota_exceeded, got %', v_quota_res;
  END IF;

  -- Bersihkan seluruh fixture
  DELETE FROM private.ai_moderation_jobs WHERE report_id IN (v_fixture_report, v_fixture_report_final);
  DELETE FROM public.ai_assessments WHERE report_id IN (v_fixture_report, v_fixture_report_final);
  DELETE FROM public.report_capture_metadata WHERE report_id IN (v_fixture_report, v_fixture_report_final);
  DELETE FROM private.ai_moderation_user_quota WHERE user_id = v_fixture_uid;
  UPDATE private.ai_moderation_daily_quota
  SET request_count = GREATEST(0, request_count - 5)
  WHERE quota_date = (pg_catalog.now() AT TIME ZONE 'America/Los_Angeles')::DATE;
  UPDATE private.ai_moderation_minute_quota
  SET request_count = GREATEST(0, request_count - 5),
      reserved_input_tokens = GREATEST(0, reserved_input_tokens - 10000)
  WHERE minute_bucket = pg_catalog.date_trunc('minute', pg_catalog.now());
  DELETE FROM auth.users WHERE id = v_fixture_uid;
END $$;
