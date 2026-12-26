-- =============================================================================
-- BlastSafe 2.0 — Fase 11B.1: Gemini AI Moderation Hardening (012)
-- Status: DRAFT (BELUM DITERAPKAN ke database Cloud).
-- Wajib melalui review & persetujuan sebelum dijalankan dengan run_cloud_migration_012.ps1.
-- =============================================================================

-- 1. Tambah kolom rekomendasi AI terstruktur pada public.ai_assessments (non-destruktif)
ALTER TABLE public.ai_assessments
  ADD COLUMN IF NOT EXISTS decision TEXT,
  ADD COLUMN IF NOT EXISTS detected_category TEXT,
  ADD COLUMN IF NOT EXISTS confidence DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS analysis_reason TEXT,
  ADD COLUMN IF NOT EXISTS recommendation_only BOOLEAN NOT NULL DEFAULT true,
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

-- 2. Tabel privat kuota, job claim, dan fixture allowlist
CREATE SCHEMA IF NOT EXISTS private;

CREATE TABLE IF NOT EXISTS private.ai_moderation_daily_quota (
  quota_date DATE PRIMARY KEY,
  request_count INTEGER NOT NULL DEFAULT 0,
  actual_input_tokens BIGINT NOT NULL DEFAULT 0,
  actual_output_tokens BIGINT NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS private.ai_moderation_minute_quota (
  minute_bucket TIMESTAMPTZ PRIMARY KEY,
  request_count INTEGER NOT NULL DEFAULT 0,
  reserved_input_tokens INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS private.ai_moderation_user_quota (
  user_id UUID PRIMARY KEY,
  window_started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  request_count INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS private.ai_moderation_jobs (
  job_key TEXT PRIMARY KEY,
  report_id TEXT NOT NULL,
  model_version TEXT NOT NULL,
  content_hash TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('claimed', 'completed', 'failed')),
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
REVOKE ALL ON TABLE private.ai_moderation_minute_quota FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE private.ai_moderation_user_quota FROM PUBLIC, anon, authenticated;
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

-- 4. Atomic AI Job Claim & Lease (mencegah concurrent duplicate Gemini calls)
DROP FUNCTION IF EXISTS public.ai_claim_moderation_job(TEXT, TEXT, TEXT, INTEGER);
CREATE OR REPLACE FUNCTION public.ai_claim_moderation_job(
  p_report_id TEXT,
  p_model_version TEXT,
  p_content_hash TEXT,
  p_lease_seconds INTEGER DEFAULT 60
)
RETURNS TEXT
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
BEGIN
  IF pg_catalog.length(pg_catalog.btrim(COALESCE(p_report_id, ''))) = 0
     OR pg_catalog.length(pg_catalog.btrim(COALESCE(p_model_version, ''))) = 0
     OR pg_catalog.length(pg_catalog.btrim(COALESCE(p_content_hash, ''))) = 0 THEN
    RETURN 'invalid_input';
  END IF;

  SELECT publication_state INTO v_state
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN 'not_found';
  END IF;

  IF v_state IN ('published', 'rejected', 'removed', 'pending_admin') THEN
    RETURN 'finalized';
  END IF;

  IF v_state IN ('draft', 'uploading') THEN
    RETURN 'not_ready';
  END IF;

  v_job_key := p_report_id || ':' || p_model_version || ':' || p_content_hash;

  SELECT * INTO v_job
  FROM private.ai_moderation_jobs
  WHERE job_key = v_job_key
  FOR UPDATE;

  IF FOUND THEN
    IF v_job.status = 'completed' THEN
      RETURN 'already_completed';
    END IF;
    IF v_job.status = 'claimed' AND v_job.lease_expires_at > v_now THEN
      RETURN 'already_claimed';
    END IF;
    -- Pemulihan job macet (lease habis) atau retry failed job
    UPDATE private.ai_moderation_jobs
    SET status = 'claimed',
        lease_expires_at = v_now + pg_catalog.make_interval(secs => v_lease),
        updated_at = v_now
    WHERE job_key = v_job_key;
    RETURN 'claimed';
  END IF;

  INSERT INTO private.ai_moderation_jobs (
    job_key, report_id, model_version, content_hash, status, lease_expires_at, claimed_at, updated_at
  ) VALUES (
    v_job_key, p_report_id, p_model_version, p_content_hash, 'claimed',
    v_now + pg_catalog.make_interval(secs => v_lease), v_now, v_now
  );

  RETURN 'claimed';
END;
$$;

REVOKE ALL ON FUNCTION public.ai_claim_moderation_job(TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_claim_moderation_job(TEXT, TEXT, TEXT, INTEGER) TO service_role;

-- 5. RPC atomik pembatasan kuota Free Tier Gemini (12 RPM, 450 RPD, 200k TPM, 5/jam user)
-- Parameter selalu dibatasi (clamped) ke batas maksimum backend agar tidak dapat dilewati.
DROP FUNCTION IF EXISTS public.consume_ai_moderation_quota(UUID, INTEGER, INTEGER, INTEGER);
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
  v_minute_bucket TIMESTAMPTZ := pg_catalog.date_trunc('minute', v_now);
  v_user_cap INTEGER := LEAST(GREATEST(COALESCE(p_max_per_user_hour, 5), 1), 5);
  v_rpm_cap INTEGER := LEAST(GREATEST(COALESCE(p_max_rpm, 12), 1), 12);
  v_rpd_cap INTEGER := LEAST(GREATEST(COALESCE(p_max_rpd, 450), 1), 450);
  v_tpm_cap INTEGER := LEAST(GREATEST(COALESCE(p_max_tpm, 200000), 1000), 200000);
  v_est_tokens INTEGER := GREATEST(COALESCE(p_estimated_input_tokens, 2000), 256);
  v_daily_count INTEGER;
  v_minute_row private.ai_moderation_minute_quota%ROWTYPE;
  v_user_row private.ai_moderation_user_quota%ROWTYPE;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN 'unauthorized';
  END IF;

  -- 5a. Cek & kunci kuota harian global (maks 450 RPD, reset Pacific Time)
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

  -- 5b. Cek & kunci kuota per menit global (maks 12 RPM & 200.000 input TPM)
  INSERT INTO private.ai_moderation_minute_quota (minute_bucket, request_count, reserved_input_tokens)
  VALUES (v_minute_bucket, 0, 0)
  ON CONFLICT (minute_bucket) DO NOTHING;

  SELECT * INTO v_minute_row
  FROM private.ai_moderation_minute_quota
  WHERE minute_bucket = v_minute_bucket
  FOR UPDATE;

  IF v_minute_row.request_count >= v_rpm_cap THEN
    RETURN 'minute_quota_exceeded';
  END IF;

  IF v_minute_row.reserved_input_tokens + v_est_tokens > v_tpm_cap THEN
    RETURN 'tpm_quota_exceeded';
  END IF;

  -- 5c. Cek & kunci kuota per pengguna per jam (maks 5/jam)
  INSERT INTO private.ai_moderation_user_quota (user_id, window_started_at, request_count)
  VALUES (p_user_id, v_now, 0)
  ON CONFLICT (user_id) DO NOTHING;

  SELECT * INTO v_user_row
  FROM private.ai_moderation_user_quota
  WHERE user_id = p_user_id
  FOR UPDATE;

  IF v_now - v_user_row.window_started_at >= INTERVAL '1 hour' THEN
    UPDATE private.ai_moderation_user_quota
    SET window_started_at = v_now, request_count = 1
    WHERE user_id = p_user_id;
  ELSIF v_user_row.request_count >= v_user_cap THEN
    RETURN 'user_quota_exceeded';
  ELSE
    UPDATE private.ai_moderation_user_quota
    SET request_count = request_count + 1
    WHERE user_id = p_user_id;
  END IF;

  -- 5d. Catat reservasi kuota global (harian, RPM & TPM)
  UPDATE private.ai_moderation_daily_quota
  SET request_count = request_count + 1, updated_at = v_now
  WHERE quota_date = v_provider_date;

  UPDATE private.ai_moderation_minute_quota
  SET request_count = request_count + 1,
      reserved_input_tokens = reserved_input_tokens + v_est_tokens
  WHERE minute_bucket = v_minute_bucket;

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

-- 7. RPC penyimpanan rekomendasi AI (Mode Recommendation-Only: TIDAK auto-publish & TIDAK auto-reject)
DROP FUNCTION IF EXISTS public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB);
DROP FUNCTION IF EXISTS public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT);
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
  p_content_hash TEXT DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_current_state TEXT;
  v_existing_report TEXT;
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

  SELECT report_id INTO v_existing_report
  FROM public.ai_assessments
  WHERE idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing_report <> p_report_id THEN
      RAISE EXCEPTION 'Idempotency key % already bound to report %', p_idempotency_key, v_existing_report;
    END IF;
    RETURN v_current_state;
  END IF;

  IF v_current_state = 'uploading' THEN
    RAISE EXCEPTION 'Report % upload is not finalized yet', p_report_id;
  END IF;

  -- Lindungi keputusan admin yang sudah final (published, rejected, removed)
  IF v_current_state IN ('published', 'rejected', 'removed') THEN
    RETURN v_current_state;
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

  IF v_current_state = 'pending_admin' THEN
    RETURN 'pending_admin';
  END IF;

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

  RETURN 'pending_admin';
END;
$$;

REVOKE ALL ON FUNCTION public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB, TEXT) TO service_role;

-- 8. Catat versi migrasi 012 pada schema_migrations
INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000012', 'ai_moderation_quota_and_recommendation')
ON CONFLICT (version) DO NOTHING;
