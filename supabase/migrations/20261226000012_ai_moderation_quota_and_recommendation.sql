-- =============================================================================
-- BlastSafe 2.0 — Fase 11B.2: Gemini AI Moderation Hardening (012)
-- Status: DRAFT (BELUM DITERAPKAN ke database Cloud).
-- Wajib melalui review & persetujuan sebelum dijalankan dengan run_cloud_migration_012.ps1.
-- =============================================================================

-- 1. Tambah kolom rekomendasi AI terstruktur pada public.ai_assessments (non-destruktif)
-- Default recommendation_only = false agar baris historis tidak berubah maknanya.
ALTER TABLE public.ai_assessments
  ADD COLUMN IF NOT EXISTS decision TEXT,
  ADD COLUMN IF NOT EXISTS detected_category TEXT,
  ADD COLUMN IF NOT EXISTS confidence DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS analysis_reason TEXT,
  ADD COLUMN IF NOT EXISTS recommendation_only BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS token_usage JSONB NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'completed',
  ADD COLUMN IF NOT EXISTS content_hash TEXT,
  ADD COLUMN IF NOT EXISTS job_claimed_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'ai_assessments_decision_check'
      AND conrelid = 'public.ai_assessments'::regclass
  ) THEN
    ALTER TABLE public.ai_assessments
      ADD CONSTRAINT ai_assessments_decision_check
      CHECK (decision IS NULL OR decision IN ('RELEVANT', 'NEEDS_REVIEW', 'IRRELEVANT'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'ai_assessments_confidence_check'
      AND conrelid = 'public.ai_assessments'::regclass
  ) THEN
    ALTER TABLE public.ai_assessments
      ADD CONSTRAINT ai_assessments_confidence_check
      CHECK (confidence IS NULL OR (confidence >= 0.0 AND confidence <= 1.0));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'ai_assessments_status_check'
      AND conrelid = 'public.ai_assessments'::regclass
  ) THEN
    ALTER TABLE public.ai_assessments
      ADD CONSTRAINT ai_assessments_status_check
      CHECK (status IN ('completed', 'fallback_manual', 'error', 'timeout'));
  END IF;
END $$;

-- 2. Tabel privat kuota (sliding window + harian), job claim (+ fencing token), dan allowlist
CREATE SCHEMA IF NOT EXISTS private;

CREATE TABLE IF NOT EXISTS private.ai_moderation_daily_quota (
  quota_date DATE PRIMARY KEY,
  request_count INTEGER NOT NULL DEFAULT 0,
  actual_input_tokens BIGINT NOT NULL DEFAULT 0,
  actual_output_tokens BIGINT NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS private.ai_moderation_request_log (
  id BIGSERIAL PRIMARY KEY,
  user_id UUID NOT NULL,
  estimated_input_tokens INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ai_mod_req_log_created
  ON private.ai_moderation_request_log (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_ai_mod_req_log_user_created
  ON private.ai_moderation_request_log (user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS private.ai_moderation_jobs (
  job_key TEXT PRIMARY KEY,
  report_id TEXT NOT NULL,
  model_version TEXT NOT NULL,
  content_hash TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('claimed', 'completed', 'failed')),
  claim_token UUID NOT NULL DEFAULT gen_random_uuid(),
  attempt_count INTEGER NOT NULL DEFAULT 1,
  lease_expires_at TIMESTAMPTZ NOT NULL,
  claimed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS private.ai_fixture_allowlist (
  report_id TEXT PRIMARY KEY,
  expected_category TEXT NOT NULL,
  expected_media_hash TEXT NOT NULL,
  expected_description_hash TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT true,
  notes TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

REVOKE ALL ON TABLE private.ai_moderation_daily_quota FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE private.ai_moderation_request_log FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE private.ai_moderation_jobs FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE private.ai_fixture_allowlist FROM PUBLIC, anon, authenticated;

-- 3. Verifikasi allowlist fixture server-side (untuk AI_MODERATION_MODE=fixture_only)
DROP FUNCTION IF EXISTS public.ai_verify_fixture_allowlist(TEXT, TEXT, TEXT, TEXT);
CREATE OR REPLACE FUNCTION public.ai_verify_fixture_allowlist(
  p_report_id TEXT,
  p_category TEXT,
  p_media_hash TEXT,
  p_description_hash TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row private.ai_fixture_allowlist%ROWTYPE;
BEGIN
  SELECT * INTO v_row
  FROM private.ai_fixture_allowlist
  WHERE report_id = p_report_id
    AND is_active = true;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  RETURN v_row.expected_category = p_category
    AND v_row.expected_media_hash = p_media_hash
    AND v_row.expected_description_hash = p_description_hash;
END;
$$;

REVOKE ALL ON FUNCTION public.ai_verify_fixture_allowlist(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_verify_fixture_allowlist(TEXT, TEXT, TEXT, TEXT) TO service_role;

-- 4. Atomic AI Job Claim + Fencing Token & Batas Pemulihan/Retry
DROP FUNCTION IF EXISTS public.ai_claim_moderation_job(TEXT, TEXT, TEXT, INTEGER);
CREATE OR REPLACE FUNCTION public.ai_claim_moderation_job(
  p_report_id TEXT,
  p_model_version TEXT,
  p_content_hash TEXT,
  p_lease_seconds INTEGER DEFAULT 60
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now TIMESTAMPTZ := pg_catalog.now();
  v_state TEXT;
  v_job_key TEXT;
  v_job private.ai_moderation_jobs%ROWTYPE;
  v_lease INTEGER := LEAST(GREATEST(COALESCE(p_lease_seconds, 60), 15), 180);
  v_new_token UUID := gen_random_uuid();
BEGIN
  IF pg_catalog.length(pg_catalog.btrim(COALESCE(p_report_id, ''))) = 0
     OR pg_catalog.length(pg_catalog.btrim(COALESCE(p_model_version, ''))) = 0
     OR pg_catalog.length(pg_catalog.btrim(COALESCE(p_content_hash, ''))) = 0 THEN
    RETURN pg_catalog.jsonb_build_object('claim_status', 'invalid_input', 'claim_token', NULL);
  END IF;

  SELECT publication_state INTO v_state
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN pg_catalog.jsonb_build_object('claim_status', 'not_found', 'claim_token', NULL);
  END IF;

  IF v_state IN ('published', 'rejected', 'removed', 'pending_admin') THEN
    RETURN pg_catalog.jsonb_build_object('claim_status', 'finalized', 'claim_token', NULL);
  END IF;

  IF v_state IN ('draft', 'uploading') THEN
    RETURN pg_catalog.jsonb_build_object('claim_status', 'not_ready', 'claim_token', NULL);
  END IF;

  v_job_key := p_report_id || ':' || p_model_version || ':' || p_content_hash;

  SELECT * INTO v_job
  FROM private.ai_moderation_jobs
  WHERE job_key = v_job_key
  FOR UPDATE;

  IF FOUND THEN
    IF v_job.status = 'completed' THEN
      RETURN pg_catalog.jsonb_build_object('claim_status', 'already_completed', 'claim_token', NULL);
    END IF;
    IF v_job.status = 'claimed' AND v_job.lease_expires_at > v_now THEN
      RETURN pg_catalog.jsonb_build_object('claim_status', 'already_claimed', 'claim_token', NULL);
    END IF;
    IF v_job.attempt_count >= 3 THEN
      RETURN pg_catalog.jsonb_build_object('claim_status', 'max_attempts_exceeded', 'claim_token', NULL);
    END IF;

    UPDATE private.ai_moderation_jobs
    SET status = 'claimed',
        claim_token = v_new_token,
        attempt_count = attempt_count + 1,
        lease_expires_at = v_now + pg_catalog.make_interval(secs => v_lease),
        updated_at = v_now
    WHERE job_key = v_job_key;

    RETURN pg_catalog.jsonb_build_object('claim_status', 'claimed', 'claim_token', v_new_token);
  END IF;

  INSERT INTO private.ai_moderation_jobs (
    job_key, report_id, model_version, content_hash, status, claim_token, attempt_count, lease_expires_at, claimed_at, updated_at
  ) VALUES (
    v_job_key, p_report_id, p_model_version, p_content_hash, 'claimed', v_new_token, 1,
    v_now + pg_catalog.make_interval(secs => v_lease), v_now, v_now
  );

  RETURN pg_catalog.jsonb_build_object('claim_status', 'claimed', 'claim_token', v_new_token);
END;
$$;

REVOKE ALL ON FUNCTION public.ai_claim_moderation_job(TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_claim_moderation_job(TEXT, TEXT, TEXT, INTEGER) TO service_role;

-- 5. RPC atomik pembatasan kuota Free Tier Gemini (Sliding Window 60 detik: 12 RPM & 200k TPM; 450 RPD Pacific Time; 5/jam user)
DROP FUNCTION IF EXISTS public.consume_ai_moderation_quota(UUID, INTEGER, INTEGER, INTEGER, INTEGER, INTEGER);
CREATE OR REPLACE FUNCTION public.consume_ai_moderation_quota(
  p_user_id UUID,
  p_estimated_input_tokens INTEGER DEFAULT 2000,
  p_max_per_user_hour INTEGER DEFAULT 5,
  p_max_rpm INTEGER DEFAULT 12,
  p_max_rpd INTEGER DEFAULT 450,
  p_max_tpm INTEGER DEFAULT 200000
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now TIMESTAMPTZ := pg_catalog.now();
  v_provider_date DATE := (pg_catalog.now() AT TIME ZONE 'America/Los_Angeles')::DATE;
  v_user_cap INTEGER := LEAST(GREATEST(COALESCE(p_max_per_user_hour, 5), 1), 5);
  v_rpm_cap INTEGER := LEAST(GREATEST(COALESCE(p_max_rpm, 12), 1), 12);
  v_rpd_cap INTEGER := LEAST(GREATEST(COALESCE(p_max_rpd, 450), 1), 450);
  v_tpm_cap INTEGER := LEAST(GREATEST(COALESCE(p_max_tpm, 200000), 1000), 200000);
  v_est_tokens INTEGER := GREATEST(COALESCE(p_estimated_input_tokens, 2000), 256);
  v_daily_count INTEGER;
  v_rolling_rpm INTEGER;
  v_rolling_tpm BIGINT;
  v_user_hour_count INTEGER;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN 'unauthorized';
  END IF;

  -- Kunci global harian (sekaligus serialisasi cek sliding window agar aman dari race condition)
  INSERT INTO private.ai_moderation_daily_quota (quota_date, request_count, updated_at)
  VALUES (v_provider_date, 0, v_now)
  ON CONFLICT (quota_date) DO NOTHING;

  SELECT request_count INTO v_daily_count
  FROM private.ai_moderation_daily_quota
  WHERE quota_date = v_provider_date
  FOR UPDATE;

  IF v_daily_count >= v_rpd_cap THEN
    RETURN 'daily_quota_exceeded';
  END IF;

  -- Sliding window 60 detik (mencegah lonjakan di pergantian bucket menit)
  SELECT COUNT(*), COALESCE(SUM(estimated_input_tokens), 0)
  INTO v_rolling_rpm, v_rolling_tpm
  FROM private.ai_moderation_request_log
  WHERE created_at > v_now - INTERVAL '1 minute';

  IF v_rolling_rpm >= v_rpm_cap THEN
    RETURN 'minute_quota_exceeded';
  END IF;

  IF v_rolling_tpm + v_est_tokens > v_tpm_cap THEN
    RETURN 'tpm_quota_exceeded';
  END IF;

  -- Sliding window 1 jam per pengguna (maks 5 request/jam)
  SELECT COUNT(*) INTO v_user_hour_count
  FROM private.ai_moderation_request_log
  WHERE user_id = p_user_id
    AND created_at > v_now - INTERVAL '1 hour';

  IF v_user_hour_count >= v_user_cap THEN
    RETURN 'user_quota_exceeded';
  END IF;

  INSERT INTO private.ai_moderation_request_log (user_id, estimated_input_tokens, created_at)
  VALUES (p_user_id, v_est_tokens, v_now);

  UPDATE private.ai_moderation_daily_quota
  SET request_count = request_count + 1, updated_at = v_now
  WHERE quota_date = v_provider_date;

  -- Bersihkan log request lebih dari 2 jam secara ringan
  DELETE FROM private.ai_moderation_request_log
  WHERE created_at < v_now - INTERVAL '2 hours';

  RETURN 'ok';
END;
$$;

REVOKE ALL ON FUNCTION public.consume_ai_moderation_quota(UUID, INTEGER, INTEGER, INTEGER, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_ai_moderation_quota(UUID, INTEGER, INTEGER, INTEGER, INTEGER, INTEGER) TO service_role;

-- 6. Rekonsiliasi usageMetadata aktual Gemini untuk audit kuota
DROP FUNCTION IF EXISTS public.ai_record_token_usage(INTEGER, INTEGER);
CREATE OR REPLACE FUNCTION public.ai_record_token_usage(
  p_actual_input_tokens INTEGER,
  p_actual_output_tokens INTEGER
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_provider_date DATE := (pg_catalog.now() AT TIME ZONE 'America/Los_Angeles')::DATE;
BEGIN
  INSERT INTO private.ai_moderation_daily_quota (quota_date, request_count, actual_input_tokens, actual_output_tokens, updated_at)
  VALUES (v_provider_date, 0, GREATEST(COALESCE(p_actual_input_tokens, 0), 0), GREATEST(COALESCE(p_actual_output_tokens, 0), 0), pg_catalog.now())
  ON CONFLICT (quota_date) DO UPDATE
  SET actual_input_tokens = private.ai_moderation_daily_quota.actual_input_tokens + GREATEST(COALESCE(p_actual_input_tokens, 0), 0),
      actual_output_tokens = private.ai_moderation_daily_quota.actual_output_tokens + GREATEST(COALESCE(p_actual_output_tokens, 0), 0),
      updated_at = pg_catalog.now();
END;
$$;

REVOKE ALL ON FUNCTION public.ai_record_token_usage(INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_record_token_usage(INTEGER, INTEGER) TO service_role;

-- 7. RPC penyimpanan rekomendasi AI dengan fencing token & status hasil eksplisit
DROP FUNCTION IF EXISTS public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT);
DROP FUNCTION IF EXISTS public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT, UUID);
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
  p_status TEXT DEFAULT 'completed',
  p_token_usage JSONB DEFAULT '{}'::jsonb,
  p_content_hash TEXT DEFAULT NULL,
  p_claim_token UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_current_state TEXT;
  v_existing public.ai_assessments%ROWTYPE;
  v_job private.ai_moderation_jobs%ROWTYPE;
  v_outcome TEXT;
  v_job_key TEXT;
BEGIN
  IF pg_catalog.length(pg_catalog.btrim(COALESCE(p_idempotency_key, ''))) = 0 THEN
    RAISE EXCEPTION 'idempotency_key is required';
  END IF;

  IF p_decision IS NOT NULL AND p_decision NOT IN ('RELEVANT', 'NEEDS_REVIEW', 'IRRELEVANT') THEN
    RAISE EXCEPTION 'Invalid AI decision: %', p_decision;
  END IF;

  IF p_status NOT IN ('completed', 'fallback_manual', 'error', 'timeout') THEN
    RAISE EXCEPTION 'Invalid AI status: %', p_status;
  END IF;

  v_outcome := CASE
    WHEN p_status = 'timeout' THEN 'timeout'
    WHEN p_status IN ('error', 'fallback_manual') THEN 'error'
    WHEN p_decision = 'RELEVANT' THEN 'pass'
    ELSE 'review_required'
  END;

  SELECT publication_state INTO v_current_state
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Report % not found', p_report_id;
  END IF;

  -- Fencing check terhadap job claim bila p_claim_token diberikan
  IF p_claim_token IS NOT NULL AND p_content_hash IS NOT NULL THEN
    v_job_key := p_report_id || ':' || COALESCE(p_model_version, '') || ':' || p_content_hash;
    SELECT * INTO v_job
    FROM private.ai_moderation_jobs
    WHERE job_key = v_job_key
    FOR UPDATE;

    IF NOT FOUND OR v_job.status <> 'claimed' OR v_job.claim_token <> p_claim_token THEN
      RETURN pg_catalog.jsonb_build_object(
        'save_status', 'stale_claim',
        'publication_state', v_current_state,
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
      'publication_state', v_current_state,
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

  IF v_current_state = 'uploading' THEN
    RAISE EXCEPTION 'Report % upload is not finalized yet', p_report_id;
  END IF;

  -- Lindungi keputusan admin yang sudah final (published, rejected, removed)
  IF v_current_state IN ('published', 'rejected', 'removed') THEN
    RETURN pg_catalog.jsonb_build_object(
      'save_status', 'finalized',
      'publication_state', v_current_state,
      'assessment', NULL
    );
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
    true,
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

  IF v_current_state <> 'pending_admin' THEN
    INSERT INTO private.rpc_context (tx_id, scope)
    VALUES (pg_catalog.txid_current(), 'report_state_mutation')
    ON CONFLICT DO NOTHING;

    UPDATE public.report_capture_metadata
    SET publication_state = 'pending_admin',
        publication_source = 'none',
        updated_at = pg_catalog.now()
    WHERE report_id = p_report_id;

    DELETE FROM private.rpc_context
    WHERE tx_id = pg_catalog.txid_current() AND scope = 'report_state_mutation';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'save_status', 'saved',
    'publication_state', 'pending_admin',
    'assessment', pg_catalog.jsonb_build_object(
      'decision', COALESCE(p_decision, 'NEEDS_REVIEW'),
      'detected_category', p_detected_category,
      'confidence', p_confidence,
      'analysis_reason', pg_catalog.left(COALESCE(p_analysis_reason, ''), 300),
      'model_version', p_model_version,
      'policy_version', p_policy_version,
      'status', p_status
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT, UUID) TO service_role;

-- 8. Catat versi migrasi 012 pada schema_migrations
INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000012', 'ai_moderation_quota_and_recommendation')
ON CONFLICT (version) DO NOTHING;
