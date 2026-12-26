-- =============================================================================
-- BlastSafe 2.0 — Pre-Commit Security & Functional Assertions untuk Migrasi 012
-- Dijalankan dalam 1 transaksi yang sama dengan migrasi 012 sebelum COMMIT.
-- =============================================================================

DO $$
DECLARE
  v_missing_cols INTEGER;
  v_expected_sigs TEXT[] := ARRAY[
    'public.ai_verify_fixture_allowlist(text, text, text, text)',
    'public.ai_claim_moderation_job(text, text, text, integer)',
    'public.consume_ai_moderation_quota(uuid, integer, integer, integer, integer, integer)',
    'public.ai_record_token_usage(integer, integer)',
    'public.ai_record_recommendation(text, text, text, text, double precision, text, jsonb, text, text, text, jsonb, text, uuid)'
  ];
  v_sig TEXT;
  v_fn_oid OID;
  v_prosecdef BOOLEAN;
  v_proconfig TEXT[];
  v_pub_priv BOOLEAN;
  v_anon_priv BOOLEAN;
  v_auth_priv BOOLEAN;
  v_svc_priv BOOLEAN;
  v_fixture_uid UUID := gen_random_uuid();
  v_fixture_email TEXT := 'fixture_012_' || replace(gen_random_uuid()::TEXT, '-', '') || '@blastsafe.local';
  v_fixture_report TEXT := 'rpt_assert_012_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_fixture_report_final TEXT := 'rpt_assert_012_fin_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_inserted_state TEXT;
  v_claim1 JSONB;
  v_claim2 JSONB;
  v_stale_token UUID;
  v_res_json JSONB;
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

  -- 2. Verifikasi setiap signature RPC secara eksplisit
  FOREACH v_sig IN ARRAY v_expected_sigs LOOP
    v_fn_oid := to_regprocedure(v_sig);
    IF v_fn_oid IS NULL THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Missing expected RPC signature %', v_sig;
    END IF;

    SELECT p.prosecdef, p.proconfig
    INTO v_prosecdef, v_proconfig
    FROM pg_catalog.pg_proc p
    WHERE p.oid = v_fn_oid;

    IF NOT v_prosecdef THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Function % must be SECURITY DEFINER', v_sig;
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM unnest(COALESCE(v_proconfig, ARRAY[]::TEXT[])) cfg
      WHERE cfg IN ('search_path=', 'search_path=""')
    ) THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Function % must enforce SET search_path = ''''', v_sig;
    END IF;

    SELECT has_function_privilege('public', v_fn_oid, 'EXECUTE') INTO v_pub_priv;
    SELECT has_function_privilege('anon', v_fn_oid, 'EXECUTE') INTO v_anon_priv;
    SELECT has_function_privilege('authenticated', v_fn_oid, 'EXECUTE') INTO v_auth_priv;
    SELECT has_function_privilege('service_role', v_fn_oid, 'EXECUTE') INTO v_svc_priv;
    IF v_pub_priv OR v_anon_priv OR v_auth_priv OR NOT v_svc_priv THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Privilege mismatch on % (pub=%, anon=%, auth=%, svc=%)',
        v_sig, v_pub_priv, v_anon_priv, v_auth_priv, v_svc_priv;
    END IF;
  END LOOP;

  -- 3. Verifikasi tabel privat tidak dapat diakses client
  IF has_table_privilege('anon', 'private.ai_moderation_daily_quota', 'SELECT')
     OR has_table_privilege('authenticated', 'private.ai_moderation_daily_quota', 'SELECT')
     OR has_table_privilege('anon', 'private.ai_moderation_request_log', 'SELECT')
     OR has_table_privilege('authenticated', 'private.ai_moderation_request_log', 'SELECT')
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

  -- 5. Gunakan private.rpc_context agar trigger existing tidak menimpa state fixture menjadi 'uploading'
  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.report_capture_metadata (
    report_id, author_id, idempotency_key, category, description, location_label,
    capture_lat, capture_lng, capture_accuracy_m, captured_at,
    incident_lat, incident_lng, media_object_key, publication_state
  ) VALUES (
    v_fixture_report, v_fixture_uid, 'rep_idem_' || v_fixture_report,
    'banjir', 'Fixture test 012', 'Bandar Lampung',
    -5.4, 105.2, 10, NOW(), -5.4, 105.2, v_fixture_uid::TEXT || '/' || v_fixture_report || '.jpg', 'pending_validation'
  );

  SELECT publication_state INTO v_inserted_state
  FROM public.report_capture_metadata WHERE report_id = v_fixture_report;
  IF v_inserted_state <> 'pending_validation' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Trigger overwrote fixture state to %', v_inserted_state;
  END IF;

  -- 6. Uji Atomic Job Claim, Concurrent Protection & Fencing Token
  v_claim1 := public.ai_claim_moderation_job(v_fixture_report, 'gemini-3.5-flash-lite', 'hash_abc', 60);
  IF v_claim1->>'claim_status' <> 'claimed' OR v_claim1->>'claim_token' IS NULL THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected claimed with token, got %', v_claim1;
  END IF;
  v_stale_token := (v_claim1->>'claim_token')::UUID;

  v_claim2 := public.ai_claim_moderation_job(v_fixture_report, 'gemini-3.5-flash-lite', 'hash_abc', 60);
  IF v_claim2->>'claim_status' <> 'already_claimed' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected already_claimed on concurrent claim, got %', v_claim2;
  END IF;

  -- Simulasikan lease expired lalu worker baru mengambil alih -> fencing token lama ditolak
  UPDATE private.ai_moderation_jobs
  SET lease_expires_at = pg_catalog.now() - INTERVAL '10 seconds'
  WHERE job_key = v_fixture_report || ':gemini-3.5-flash-lite:hash_abc';

  v_claim2 := public.ai_claim_moderation_job(v_fixture_report, 'gemini-3.5-flash-lite', 'hash_abc', 60);
  IF v_claim2->>'claim_status' <> 'claimed' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected lease takeover claim, got %', v_claim2;
  END IF;

  v_res_json := public.ai_record_recommendation(
    v_fixture_report, v_fixture_report || ':gemini-3.5-flash-lite:hash_abc',
    'RELEVANT', 'banjir', 0.90, 'Stale worker', '[]'::jsonb,
    'gemini-3.5-flash-lite', 'v1.1', 'completed', '{}'::jsonb, 'hash_abc', v_stale_token
  );
  IF v_res_json->>'save_status' <> 'stale_claim' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Stale claim token was not fenced out (got %)', v_res_json;
  END IF;

  -- Worker sah dengan token terbaru berhasil menyimpan -> selalu pending_admin
  v_res_json := public.ai_record_recommendation(
    v_fixture_report, v_fixture_report || ':gemini-3.5-flash-lite:hash_abc',
    'RELEVANT', 'banjir', 0.92, 'Sesuai kategori banjir', '["RELEVANT"]'::jsonb,
    'gemini-3.5-flash-lite', 'v1.1', 'completed', '{"totalTokenCount": 120}'::jsonb, 'hash_abc',
    (v_claim2->>'claim_token')::UUID
  );
  IF v_res_json->>'save_status' <> 'saved' OR v_res_json->>'publication_state' <> 'pending_admin' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected saved + pending_admin, got %', v_res_json;
  END IF;

  -- 7. Uji perlindungan keputusan admin final (rejected)
  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.report_capture_metadata (
    report_id, author_id, idempotency_key, category, description, location_label,
    capture_lat, capture_lng, capture_accuracy_m, captured_at,
    incident_lat, incident_lng, media_object_key, publication_state
  ) VALUES (
    v_fixture_report_final, v_fixture_uid, 'rep_idem_' || v_fixture_report_final,
    'banjir', 'Fixture final rejected 012', 'Bandar Lampung',
    -5.4, 105.2, 10, NOW(), -5.4, 105.2, v_fixture_uid::TEXT || '/' || v_fixture_report_final || '.jpg', 'rejected'
  );
  DELETE FROM private.rpc_context WHERE tx_id = pg_catalog.txid_current() AND scope = 'report_state_mutation';

  v_res_json := public.ai_record_recommendation(
    v_fixture_report_final, v_fixture_report_final || ':gemini-3.5-flash-lite:hash_fin',
    'RELEVANT', 'banjir', 0.95, 'Should not override rejected', '[]'::jsonb,
    'gemini-3.5-flash-lite', 'v1.1', 'completed', '{}'::jsonb, 'hash_fin', NULL
  );
  IF v_res_json->>'save_status' <> 'finalized' OR v_res_json->>'publication_state' <> 'rejected' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Final rejected state was overwritten (got %)', v_res_json;
  END IF;

  -- 8. Uji batas kuota per-user (5/jam), RPM (12), dan TPM (200k)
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
  DELETE FROM private.ai_moderation_request_log WHERE user_id = v_fixture_uid;
  UPDATE private.ai_moderation_daily_quota
  SET request_count = GREATEST(0, request_count - 5)
  WHERE quota_date = (pg_catalog.now() AT TIME ZONE 'America/Los_Angeles')::DATE;
  DELETE FROM auth.users WHERE id = v_fixture_uid;
END $$;
