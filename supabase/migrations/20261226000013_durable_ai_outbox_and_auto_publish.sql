-- supabase/migrations/20261226000013_durable_ai_outbox_and_auto_publish.sql
-- BlastSafe 2.0 — Fase 11I: Durable AI Outbox & Intelligent Auto-Publishing (Draft Non-Destruktif)
-- Catatan: Belum diterapkan ke Supabase Cloud sebelum persetujuan pengguna.

-- 1. Tabel antrean durable server-side
CREATE TABLE IF NOT EXISTS private.ai_moderation_outbox (
  id BIGSERIAL PRIMARY KEY,
  report_id TEXT NOT NULL UNIQUE REFERENCES public.report_capture_metadata(report_id) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'processing', 'retry_scheduled', 'completed', 'failed_fallback')),
  attempts INTEGER NOT NULL DEFAULT 0,
  worker_token UUID,
  lease_expires_at TIMESTAMPTZ,
  next_retry_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
  last_error TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now()
);

CREATE INDEX IF NOT EXISTS idx_ai_mod_outbox_ready
  ON private.ai_moderation_outbox (status, next_retry_at ASC)
  WHERE status IN ('queued', 'retry_scheduled');

REVOKE ALL ON TABLE private.ai_moderation_outbox FROM PUBLIC, anon, authenticated;

-- 2. Perbarui finalize_report_upload agar atomik membuat job outbox saat validasi dimulai
CREATE OR REPLACE FUNCTION public.finalize_report_upload(
  p_report_id TEXT,
  p_media_object_key TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row public.report_capture_metadata%ROWTYPE;
BEGIN
  IF NOT public.is_verified_active_citizen() THEN
    RAISE EXCEPTION 'Forbidden: verified active citizen required';
  END IF;

  SELECT * INTO v_row
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Report % not found', p_report_id;
  END IF;

  IF v_row.author_id <> auth.uid() THEN
    RAISE EXCEPTION 'Forbidden: only report owner can finalize upload';
  END IF;

  IF v_row.publication_state <> 'uploading' THEN
    RETURN v_row.publication_state;
  END IF;

  IF p_media_object_key LIKE '%..%'
     OR NOT (
       p_media_object_key = (auth.uid()::text || '/' || p_report_id || '.jpg')
       OR p_media_object_key = (auth.uid()::text || '/' || p_report_id || '.mp4')
       OR p_media_object_key LIKE (auth.uid()::text || '/' || p_report_id || '/%')
     ) THEN
    RAISE EXCEPTION 'Media key must match owner/report_id path for report %', p_report_id;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM storage.objects o
    WHERE o.bucket_id = 'report_media_private'
      AND o.name = p_media_object_key
  ) THEN
    RAISE EXCEPTION 'Media object % not found in private storage', p_media_object_key;
  END IF;

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  UPDATE public.report_capture_metadata
  SET publication_state = 'pending_validation',
      media_object_key = p_media_object_key,
      updated_at = pg_catalog.now()
  WHERE report_id = p_report_id;

  DELETE FROM private.rpc_context
  WHERE tx_id = pg_catalog.txid_current() AND scope = 'report_state_mutation';

  -- Durable outbox enqueue atomik dalam transaksi yang sama
  INSERT INTO private.ai_moderation_outbox (report_id, status, next_retry_at)
  VALUES (p_report_id, 'queued', pg_catalog.now())
  ON CONFLICT (report_id) DO NOTHING;

  RETURN 'pending_validation';
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_report_upload(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_report_upload(TEXT, TEXT) TO authenticated, service_role;

-- 3. Claim batch outbox oleh worker server-side (FOR UPDATE SKIP LOCKED + fencing token)
DROP FUNCTION IF EXISTS public.ai_claim_outbox_batch(INTEGER, INTEGER);
CREATE OR REPLACE FUNCTION public.ai_claim_outbox_batch(
  p_batch_size INTEGER DEFAULT 3,
  p_lease_seconds INTEGER DEFAULT 90
)
RETURNS TABLE (
  report_id TEXT,
  worker_token UUID,
  attempts INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_limit INTEGER := GREATEST(1, LEAST(COALESCE(p_batch_size, 3), 10));
  v_lease INTERVAL := pg_catalog.make_interval(secs => GREATEST(30, LEAST(COALESCE(p_lease_seconds, 90), 300)));
  v_now TIMESTAMPTZ := pg_catalog.now();
BEGIN
  RETURN QUERY
  WITH picked AS (
    SELECT o.id
    FROM private.ai_moderation_outbox o
    JOIN public.report_capture_metadata r ON r.report_id = o.report_id
    WHERE r.publication_state IN ('pending_validation', 'reviewing_ai')
      AND (
        (o.status IN ('queued', 'retry_scheduled') AND o.next_retry_at <= v_now AND o.attempts < 3)
        OR (o.status = 'processing' AND o.lease_expires_at < v_now AND o.attempts < 3)
      )
    ORDER BY o.next_retry_at ASC, o.id ASC
    LIMIT v_limit
    FOR UPDATE OF o SKIP LOCKED
  )
  UPDATE private.ai_moderation_outbox o
  SET status = 'processing',
      attempts = o.attempts + 1,
      worker_token = pg_catalog.gen_random_uuid(),
      lease_expires_at = v_now + v_lease,
      updated_at = v_now
  FROM picked
  WHERE o.id = picked.id
  RETURNING o.report_id, o.worker_token, o.attempts;
END;
$$;

REVOKE ALL ON FUNCTION public.ai_claim_outbox_batch(INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_claim_outbox_batch(INTEGER, INTEGER) TO service_role;

-- 4. Penyelesaian / penjadwalan retry job outbox dengan fencing token
DROP FUNCTION IF EXISTS public.ai_complete_outbox_job(TEXT, UUID, TEXT, TEXT, INTEGER);
CREATE OR REPLACE FUNCTION public.ai_complete_outbox_job(
  p_report_id TEXT,
  p_worker_token UUID,
  p_status TEXT,
  p_error TEXT DEFAULT NULL,
  p_retry_delay_seconds INTEGER DEFAULT 60
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row private.ai_moderation_outbox%ROWTYPE;
  v_target_status TEXT;
BEGIN
  SELECT * INTO v_row
  FROM private.ai_moderation_outbox
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND OR v_row.worker_token IS DISTINCT FROM p_worker_token THEN
    RETURN false;
  END IF;

  IF p_status = 'completed' THEN
    v_target_status := 'completed';
  ELSIF p_status = 'retry_scheduled' AND v_row.attempts < 3 THEN
    v_target_status := 'retry_scheduled';
  ELSE
    v_target_status := 'failed_fallback';
  END IF;

  UPDATE private.ai_moderation_outbox
  SET status = v_target_status,
      last_error = CASE WHEN p_error IS NULL THEN NULL ELSE pg_catalog.left(p_error, 300) END,
      next_retry_at = CASE
        WHEN v_target_status = 'retry_scheduled' THEN
          pg_catalog.now() + pg_catalog.make_interval(secs => GREATEST(15, LEAST(COALESCE(p_retry_delay_seconds, 60), 600)))
        ELSE next_retry_at
      END,
      updated_at = pg_catalog.now()
  WHERE id = v_row.id;

  IF v_target_status = 'failed_fallback' THEN
    INSERT INTO private.rpc_context (tx_id, scope)
    VALUES (pg_catalog.txid_current(), 'report_state_mutation')
    ON CONFLICT DO NOTHING;

    UPDATE public.report_capture_metadata
    SET publication_state = CASE
          WHEN publication_state IN ('published', 'rejected', 'removed') THEN publication_state
          ELSE 'pending_admin'
        END,
        updated_at = pg_catalog.now()
    WHERE report_id = p_report_id;

    DELETE FROM private.rpc_context
    WHERE tx_id = pg_catalog.txid_current() AND scope = 'report_state_mutation';
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.ai_complete_outbox_job(TEXT, UUID, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_complete_outbox_job(TEXT, UUID, TEXT, TEXT, INTEGER) TO service_role;

-- 5. Perbarui ai_record_recommendation untuk mendukung Intelligent Auto-Publishing (terpisah via flag server)
DROP FUNCTION IF EXISTS public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT, UUID);
DROP FUNCTION IF EXISTS public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT, UUID, BOOLEAN);

CREATE OR REPLACE FUNCTION public.ai_record_recommendation(
  p_report_id TEXT,
  p_idempotency_key TEXT,
  p_decision TEXT,
  p_detected_category TEXT,
  p_confidence DOUBLE PRECISION,
  p_analysis_reason TEXT,
  p_reason_codes JSONB,
  p_model_version TEXT,
  p_policy_version TEXT,
  p_status TEXT,
  p_token_usage JSONB DEFAULT '{}'::jsonb,
  p_content_hash TEXT DEFAULT NULL,
  p_claim_token UUID DEFAULT NULL,
  p_auto_publish_eligible BOOLEAN DEFAULT false
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_report public.report_capture_metadata%ROWTYPE;
  v_existing public.ai_assessments%ROWTYPE;
  v_job private.ai_moderation_jobs%ROWTYPE;
  v_outcome TEXT;
  v_job_key TEXT;
  v_should_auto_publish BOOLEAN := false;
  v_target_state TEXT := 'pending_admin';
  v_target_source TEXT := 'none';
BEGIN
  IF p_report_id IS NULL OR pg_catalog.btrim(p_report_id) = '' THEN
    RAISE EXCEPTION 'report_id is required';
  END IF;
  IF p_idempotency_key IS NULL OR pg_catalog.btrim(p_idempotency_key) = '' THEN
    RAISE EXCEPTION 'idempotency_key is required';
  END IF;

  v_outcome := CASE
    WHEN p_status = 'timeout' THEN 'timeout'
    WHEN p_status IN ('error', 'fallback_manual') THEN 'error'
    WHEN p_decision = 'RELEVANT' AND COALESCE(p_confidence, 0) >= 0.60 THEN 'pass'
    ELSE 'review_required'
  END;

  SELECT * INTO v_report
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Report % not found', p_report_id;
  END IF;

  IF p_claim_token IS NOT NULL AND p_content_hash IS NOT NULL THEN
    v_job_key := p_report_id || ':' || COALESCE(p_model_version, '') || ':' || p_content_hash;
    SELECT * INTO v_job
    FROM private.ai_moderation_jobs
    WHERE job_key = v_job_key
    FOR UPDATE;

    IF NOT FOUND OR v_job.status <> 'claimed' OR v_job.claim_token <> p_claim_token THEN
      RETURN pg_catalog.jsonb_build_object(
        'save_status', 'stale_claim',
        'publication_state', v_report.publication_state,
        'assessment', NULL
      );
    END IF;
  END IF;

  SELECT * INTO v_existing
  FROM public.ai_assessments
  WHERE idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing.report_id <> p_report_id THEN
      RAISE EXCEPTION 'Idempotency key % already bound to report %', p_idempotency_key, v_existing.report_id;
    END IF;
    RETURN pg_catalog.jsonb_build_object(
      'save_status', 'replay',
      'publication_state', v_report.publication_state,
      'assessment', pg_catalog.jsonb_build_object(
        'decision', v_existing.decision,
        'detected_category', v_existing.detected_category,
        'confidence', v_existing.confidence,
        'analysis_reason', v_existing.analysis_reason,
        'model_version', v_existing.model_version,
        'policy_version', v_existing.policy_version,
        'status', v_existing.status
      )
    );
  END IF;

  IF v_report.publication_state = 'uploading' THEN
    RAISE EXCEPTION 'Report % upload is not finalized yet', p_report_id;
  END IF;

  IF v_report.publication_state IN ('published', 'rejected', 'removed') THEN
    RETURN pg_catalog.jsonb_build_object(
      'save_status', 'finalized',
      'publication_state', v_report.publication_state,
      'assessment', NULL
    );
  END IF;

  -- Syarat ketat Intelligent Auto-Publishing:
  -- 1. Server flag AI_AUTO_PUBLISH_ENABLED=true (p_auto_publish_eligible = true)
  -- 2. Status completed & decision RELEVANT
  -- 3. Confidence >= 0.85
  -- 4. Kategori terdeteksi konsisten dengan kategori laporan
  -- 5. Tidak pernah auto-reject (IRRELEVANT/NEEDS_REVIEW tetap pending_admin)
  v_should_auto_publish := (
    COALESCE(p_auto_publish_eligible, false) = true
    AND p_status = 'completed'
    AND p_decision = 'RELEVANT'
    AND COALESCE(p_confidence, 0) >= 0.85
    AND p_detected_category IS NOT NULL
    AND p_detected_category = v_report.category
  );

  IF v_should_auto_publish THEN
    v_target_state := 'published';
    v_target_source := 'ai';
  ELSE
    v_target_state := 'pending_admin';
    v_target_source := 'none';
  END IF;

  INSERT INTO public.ai_assessments (
    report_id,
    idempotency_key,
    outcome,
    reason_codes,
    model_version,
    policy_version,
    decision,
    detected_category,
    confidence,
    analysis_reason,
    recommendation_only,
    token_usage,
    status,
    content_hash,
    job_claimed_at
  ) VALUES (
    p_report_id,
    p_idempotency_key,
    v_outcome,
    COALESCE(p_reason_codes, '[]'::jsonb),
    p_model_version,
    p_policy_version,
    COALESCE(p_decision, 'NEEDS_REVIEW'),
    p_detected_category,
    p_confidence,
    pg_catalog.left(COALESCE(p_analysis_reason, ''), 300),
    NOT v_should_auto_publish,
    COALESCE(p_token_usage, '{}'::jsonb),
    p_status,
    p_content_hash,
    pg_catalog.now()
  );

  IF p_content_hash IS NOT NULL THEN
    v_job_key := p_report_id || ':' || COALESCE(p_model_version, '') || ':' || p_content_hash;
    UPDATE private.ai_moderation_jobs
    SET status = CASE WHEN p_status = 'completed' THEN 'completed' ELSE 'failed' END,
        updated_at = pg_catalog.now()
    WHERE job_key = v_job_key;
  END IF;

  IF v_report.publication_state <> v_target_state THEN
    INSERT INTO private.rpc_context (tx_id, scope)
    VALUES (pg_catalog.txid_current(), 'report_state_mutation')
    ON CONFLICT DO NOTHING;

    UPDATE public.report_capture_metadata
    SET publication_state = v_target_state,
        publication_source = v_target_source,
        official_verification = CASE
          WHEN v_should_auto_publish THEN 'unverified'
          ELSE official_verification
        END,
        updated_at = pg_catalog.now()
    WHERE report_id = p_report_id;

    DELETE FROM private.rpc_context
    WHERE tx_id = pg_catalog.txid_current() AND scope = 'report_state_mutation';
  END IF;

  IF v_should_auto_publish THEN
    INSERT INTO public.admin_audit_logs (
      actor_id, action, target_type, target_id, reason, before_state, after_state
    ) VALUES (
      v_report.author_id,
      'ai_auto_publish',
      'report',
      p_report_id,
      'Auto-publish AI (RELEVANT, confidence >= 0.85, kategori konsisten)',
      pg_catalog.jsonb_build_object('publication_state', v_report.publication_state),
      pg_catalog.jsonb_build_object('publication_state', 'published', 'publication_source', 'ai', 'official_verification', 'unverified')
    );
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'save_status', 'saved',
    'auto_published', v_should_auto_publish,
    'publication_state', v_target_state,
    'assessment', pg_catalog.jsonb_build_object(
      'decision', COALESCE(p_decision, 'NEEDS_REVIEW'),
      'detected_category', p_detected_category,
      'confidence', p_confidence,
      'analysis_reason', pg_catalog.left(COALESCE(p_analysis_reason, ''), 300),
      'model_version', p_model_version,
      'policy_version', p_policy_version,
      'status', p_status,
      'recommendation_only', NOT v_should_auto_publish
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT, UUID, BOOLEAN) TO service_role;

-- 6. Penjadwalan worker outbox otomatis via pg_cron + pg_net (bila tersedia di instance)
-- Hanya memanggil Edge Function bila ada job siap diproses; nol request HTTP saat antrean kosong.
DO $$
DECLARE
  v_has_cron BOOLEAN := EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron');
  v_has_net BOOLEAN := EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_net');
  v_has_vault BOOLEAN := to_regclass('vault.decrypted_secrets') IS NOT NULL;
BEGIN
  IF v_has_cron AND v_has_net AND v_has_vault THEN
    IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'blastsafe_ai_outbox_worker') THEN
      PERFORM cron.unschedule('blastsafe_ai_outbox_worker');
    END IF;
    PERFORM cron.schedule(
      'blastsafe_ai_outbox_worker',
      '* * * * *',
      $cron$
      DO $job$
      DECLARE
        v_key TEXT;
      BEGIN
        IF NOT EXISTS (
          SELECT 1 FROM private.ai_moderation_outbox
          WHERE status IN ('queued', 'retry_scheduled') AND next_retry_at <= NOW() AND attempts < 3
        ) THEN
          RETURN;
        END IF;
        SELECT decrypted_secret INTO v_key
        FROM vault.decrypted_secrets
        WHERE name = 'service_role_key'
        LIMIT 1;
        IF v_key IS NULL OR v_key = '' THEN
          RETURN;
        END IF;
        PERFORM net.http_post(
          url := 'https://coniuymxbmntkzwxdfez.supabase.co/functions/v1/ai-moderate-report',
          headers := jsonb_build_object(
            'Content-Type', 'application/json',
            'Authorization', 'Bearer ' || v_key
          ),
          body := '{"action":"process_outbox"}'::jsonb
        );
      END $job$;
      $cron$
    );
  END IF;
END $$;

INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000013', 'durable_ai_outbox_and_auto_publish')
ON CONFLICT (version) DO NOTHING;
