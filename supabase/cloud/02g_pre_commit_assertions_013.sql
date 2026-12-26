-- supabase/cloud/02g_pre_commit_assertions_013.sql
-- Pre-commit assertions untuk Migrasi 013 (Durable Outbox & Intelligent Auto-Publishing).

DO $$
DECLARE
  v_fn_sig TEXT;
  v_fn_sigs TEXT[] := ARRAY[
    'public.finalize_report_upload(text,text)',
    'public.ai_claim_outbox_batch(integer,integer)',
    'public.ai_complete_outbox_job(text,uuid,text,text,integer)',
    'public.ai_record_recommendation(text,text,text,text,double precision,text,jsonb,text,text,text,jsonb,text,uuid,boolean)'
  ];
  v_proc REGPROCEDURE;
  v_secdef BOOLEAN;
  v_proconfig TEXT[];
  v_uid UUID := gen_random_uuid();
  v_rep_auto TEXT := 'rpt_assert_013_auto_' || replace(gen_random_uuid()::text, '-', '');
  v_rep_hold TEXT := 'rpt_assert_013_hold_' || replace(gen_random_uuid()::text, '-', '');
  v_claim_rows RECORD;
  v_res JSONB;
  v_outbox_ok BOOLEAN;
  v_pub_state TEXT;
  v_pub_source TEXT;
  v_off_ver TEXT;
BEGIN
  -- 1. Verifikasi signature, SECURITY DEFINER, search_path='', dan privilege worker RPC
  FOREACH v_fn_sig IN ARRAY v_fn_sigs LOOP
    v_proc := to_regprocedure(v_fn_sig);
    IF v_proc IS NULL THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Missing function %', v_fn_sig;
    END IF;
    SELECT p.prosecdef, p.proconfig INTO v_secdef, v_proconfig
    FROM pg_catalog.pg_proc p WHERE p.oid = v_proc;
    IF NOT COALESCE(v_secdef, false) THEN
      RAISE EXCEPTION 'ASSERTION FAILED: % must be SECURITY DEFINER', v_fn_sig;
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM pg_catalog.unnest(COALESCE(v_proconfig, ARRAY[]::TEXT[])) cfg
      WHERE cfg ~ '^search_path=(""|''''|)$'
    ) THEN
      RAISE EXCEPTION 'ASSERTION FAILED: % must enforce SET search_path = ''''', v_fn_sig;
    END IF;
    IF v_fn_sig <> 'public.finalize_report_upload(text,text)' THEN
      IF pg_catalog.has_function_privilege('anon', v_proc, 'EXECUTE')
         OR pg_catalog.has_function_privilege('authenticated', v_proc, 'EXECUTE') THEN
        RAISE EXCEPTION 'ASSERTION FAILED: % must not be executable by anon/authenticated', v_fn_sig;
      END IF;
    END IF;
  END LOOP;

  -- 2. Uji fixture dalam sub-transaksi savepoint agar append-only admin_audit_logs ikut ter-rollback bersih
  BEGIN
    INSERT INTO auth.users (
    id, instance_id, aud, role, email, encrypted_password,
    email_confirmed_at, created_at, updated_at, raw_app_meta_data, raw_user_meta_data
  ) VALUES (
    v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    'fixture013_' || v_uid::text || '@blastsafe.local', 'hash',
    NOW(), NOW(), NOW(), '{"provider":"email","providers":["email"]}'::jsonb, '{"display_name":"Fixture 013"}'::jsonb
  );

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.report_capture_metadata (
    report_id, author_id, idempotency_key, category, description, location_label,
    capture_lat, capture_lng, capture_accuracy_m, captured_at,
    incident_lat, incident_lng, media_object_key, publication_state
  ) VALUES
    (v_rep_auto, v_uid, 'idem_' || v_rep_auto, 'banjir', 'Auto publish fixture', 'Bandar Lampung', -5.4, 105.2, 10, NOW(), -5.4, 105.2, v_uid::text || '/' || v_rep_auto || '.jpg', 'pending_validation'),
    (v_rep_hold, v_uid, 'idem_' || v_rep_hold, 'banjir', 'Irrelevant hold fixture', 'Bandar Lampung', -5.4, 105.2, 10, NOW(), -5.4, 105.2, v_uid::text || '/' || v_rep_hold || '.jpg', 'pending_validation');

  DELETE FROM private.rpc_context WHERE tx_id = pg_catalog.txid_current() AND scope = 'report_state_mutation';

  INSERT INTO private.ai_moderation_outbox (report_id, status, next_retry_at)
  VALUES (v_rep_auto, 'queued', NOW()), (v_rep_hold, 'queued', NOW());

  -- 3. Uji atomic claim outbox + fencing token salah ditolak
  SELECT * INTO v_claim_rows FROM public.ai_claim_outbox_batch(2, 90) WHERE report_id = v_rep_auto;
  IF v_claim_rows.worker_token IS NULL OR v_claim_rows.attempts <> 1 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Outbox claim failed for %', v_rep_auto;
  END IF;
  IF public.ai_complete_outbox_job(v_rep_auto, gen_random_uuid(), 'completed', NULL, 60) THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Wrong worker_token accepted by ai_complete_outbox_job';
  END IF;

  -- 4. Uji auto-publish eligible (RELEVANT, 0.92, kategori cocok, p_auto_publish_eligible=true)
  v_res := public.ai_record_recommendation(
    v_rep_auto, v_rep_auto || ':gemini:h1', 'RELEVANT', 'banjir', 0.92,
    'Sesuai banjir', '["RELEVANT"]'::jsonb, 'gemini-3.5-flash-lite', 'v1.1', 'completed',
    '{}'::jsonb, 'h1', NULL, true
  );
  IF v_res->>'save_status' <> 'saved' OR v_res->>'publication_state' <> 'published' OR (v_res->>'auto_published')::boolean <> true THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Eligible report did not auto-publish: %', v_res;
  END IF;

  SELECT publication_state, publication_source, official_verification
  INTO v_pub_state, v_pub_source, v_off_ver
  FROM public.report_capture_metadata WHERE report_id = v_rep_auto;
  IF v_pub_state <> 'published' OR v_pub_source <> 'ai' OR v_off_ver <> 'unverified' THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Auto-publish metadata mismatch (% / % / %)', v_pub_state, v_pub_source, v_off_ver;
  END IF;

  v_outbox_ok := public.ai_complete_outbox_job(v_rep_auto, v_claim_rows.worker_token, 'completed', NULL, 60);
  IF NOT v_outbox_ok THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Valid worker_token rejected on outbox complete';
  END IF;

  -- 5. Uji IRRELEVANT TIDAK auto-reject dan TIDAK auto-publish (tetap pending_admin)
  v_res := public.ai_record_recommendation(
    v_rep_hold, v_rep_hold || ':gemini:h2', 'IRRELEVANT', 'tidak_relevan', 0.99,
    'Foto laptop', '["IRRELEVANT"]'::jsonb, 'gemini-3.5-flash-lite', 'v1.1', 'completed',
    '{}'::jsonb, 'h2', NULL, true
  );
  IF v_res->>'publication_state' <> 'pending_admin' OR (v_res->>'auto_published')::boolean <> false THEN
    RAISE EXCEPTION 'ASSERTION FAILED: IRRELEVANT report was not held in pending_admin: %', v_res;
  END IF;

  -- 6. Rollback seluruh fixture sub-transaksi secara bersih (termasuk append-only admin_audit_logs)
    RAISE EXCEPTION 'ASSERT_013_CLEANUP_OK' USING ERRCODE = 'ZZ013';
  EXCEPTION
    WHEN SQLSTATE 'ZZ013' THEN
      NULL;
  END;
END $$;
