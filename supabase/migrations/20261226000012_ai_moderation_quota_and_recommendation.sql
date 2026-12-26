-- =============================================================================
-- BlastSafe 2.0 — Fase 11B: Gemini AI Moderation Recommendation & Quota (012)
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
  ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'completed';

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

-- 2. Tabel kuota server-side lintas-instance pada schema private
CREATE SCHEMA IF NOT EXISTS private;

CREATE TABLE IF NOT EXISTS private.ai_moderation_daily_quota (
  quota_date DATE PRIMARY KEY,
  request_count INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS private.ai_moderation_minute_quota (
  minute_bucket TIMESTAMPTZ PRIMARY KEY,
  request_count INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS private.ai_moderation_user_quota (
  user_id UUID PRIMARY KEY,
  window_started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  request_count INTEGER NOT NULL DEFAULT 0
);

REVOKE ALL ON TABLE private.ai_moderation_daily_quota FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE private.ai_moderation_minute_quota FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE private.ai_moderation_user_quota FROM PUBLIC, anon, authenticated;

-- 3. RPC atomik pembatasan kuota Free Tier Gemini (12 RPM, 450 RPD, 5/jam per user)
-- Reset harian mengikuti zona waktu provider (America/Los_Angeles / Pacific Time).
DROP FUNCTION IF EXISTS public.consume_ai_moderation_quota(UUID, INTEGER, INTEGER, INTEGER);
CREATE OR REPLACE FUNCTION public.consume_ai_moderation_quota(
  p_user_id UUID,
  p_max_per_user_hour INTEGER DEFAULT 5,
  p_max_rpm INTEGER DEFAULT 12,
  p_max_rpd INTEGER DEFAULT 450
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
  v_daily_count INTEGER;
  v_minute_count INTEGER;
  v_user_row private.ai_moderation_user_quota%ROWTYPE;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN 'unauthorized';
  END IF;

  -- 3a. Cek & kunci kuota harian global (maks 450 RPD)
  INSERT INTO private.ai_moderation_daily_quota (quota_date, request_count, updated_at)
  VALUES (v_provider_date, 0, v_now)
  ON CONFLICT (quota_date) DO NOTHING;

  SELECT request_count INTO v_daily_count
  FROM private.ai_moderation_daily_quota
  WHERE quota_date = v_provider_date
  FOR UPDATE;

  IF v_daily_count >= p_max_rpd THEN
    RETURN 'daily_quota_exceeded';
  END IF;

  -- 3b. Cek & kunci kuota per menit global (maks 12 RPM)
  INSERT INTO private.ai_moderation_minute_quota (minute_bucket, request_count)
  VALUES (v_minute_bucket, 0)
  ON CONFLICT (minute_bucket) DO NOTHING;

  SELECT request_count INTO v_minute_count
  FROM private.ai_moderation_minute_quota
  WHERE minute_bucket = v_minute_bucket
  FOR UPDATE;

  IF v_minute_count >= p_max_rpm THEN
    RETURN 'minute_quota_exceeded';
  END IF;

  -- 3c. Cek & kunci kuota per pengguna per jam (maks 5/jam)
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
  ELSIF v_user_row.request_count >= p_max_per_user_hour THEN
    RETURN 'user_quota_exceeded';
  ELSE
    UPDATE private.ai_moderation_user_quota
    SET request_count = request_count + 1
    WHERE user_id = p_user_id;
  END IF;

  -- 3d. Catat konsumsi kuota global (harian & per-menit)
  UPDATE private.ai_moderation_daily_quota
  SET request_count = request_count + 1, updated_at = v_now
  WHERE quota_date = v_provider_date;

  UPDATE private.ai_moderation_minute_quota
  SET request_count = request_count + 1
  WHERE minute_bucket = v_minute_bucket;

  RETURN 'ok';
END;
$$;

REVOKE ALL ON FUNCTION public.consume_ai_moderation_quota(UUID, INTEGER, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_ai_moderation_quota(UUID, INTEGER, INTEGER, INTEGER) TO service_role;

-- 4. RPC penyimpanan rekomendasi AI (Mode Recommendation-Only: TIDAK auto-publish & TIDAK auto-reject)
DROP FUNCTION IF EXISTS public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB);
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
  p_token_usage JSONB DEFAULT '{}'::jsonb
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

  -- Jangan menimpa laporan yang sudah diputuskan atau sudah diantrekan
  IF v_current_state IN ('published', 'rejected', 'removed', 'pending_admin') THEN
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
    status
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
    p_status
  );

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  -- Seluruh laporan yang diperiksa AI pada tahap pengujian diarahkan ke pending_admin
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

REVOKE ALL ON FUNCTION public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_record_recommendation(TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, TEXT, JSONB, TEXT, TEXT, TEXT, JSONB) TO service_role;

-- 5. Catat versi migrasi 012 pada schema_migrations
INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000012', 'ai_moderation_quota_and_recommendation')
ON CONFLICT (version) DO NOTHING;
