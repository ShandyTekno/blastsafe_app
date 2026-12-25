-- =============================================================================
-- BlastSafe 2.0 — Phase 5 AI Moderation & Admin Audit RPCs (HARDENED)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.moderation_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id TEXT NOT NULL,
  actor_id UUID NOT NULL REFERENCES auth.users(id),
  action TEXT NOT NULL CHECK (
    action IN (
      'publish_manual',
      'official_verify',
      'reject',
      'remove',
      'keep_comment',
      'remove_comment'
    )
  ),
  reason TEXT NOT NULL DEFAULT '',
  evidence_note TEXT,
  before_state TEXT,
  after_state TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.moderation_actions ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'moderation_actions'
      AND policyname = 'Only active admins read moderation actions'
  ) THEN
    CREATE POLICY "Only active admins read moderation actions"
      ON public.moderation_actions FOR SELECT
      USING (public.is_active_admin());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'ai_assessments'
      AND policyname = 'Only active admins or owner read ai assessments'
  ) THEN
    CREATE POLICY "Only active admins or owner read ai assessments"
      ON public.ai_assessments FOR SELECT
      USING (
        public.is_active_admin()
        OR EXISTS (
          SELECT 1 FROM public.report_capture_metadata r
          WHERE r.report_id = ai_assessments.report_id AND r.author_id = auth.uid()
        )
      );
  END IF;
END $$;

-- 1. Atomic RPC AI Moderation (HANYA service_role / worker backend yang boleh eksekusi).
-- Server menentukan status tujuan dari p_outcome tervalidasi; client TIDAK bisa memilih target state.
DROP FUNCTION IF EXISTS public.ai_apply_assessment(TEXT, TEXT, TEXT, JSONB, TEXT, TEXT, TEXT);
CREATE OR REPLACE FUNCTION public.ai_apply_assessment(
  p_report_id TEXT,
  p_idempotency_key TEXT,
  p_outcome TEXT,
  p_reason_codes JSONB,
  p_model_version TEXT,
  p_policy_version TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_current_state TEXT;
  v_target_state TEXT;
  v_source TEXT;
  v_existing_report TEXT;
BEGIN
  IF LENGTH(TRIM(COALESCE(p_idempotency_key, ''))) = 0 THEN
    RAISE EXCEPTION 'idempotency_key is required';
  END IF;

  -- Validasi outcome & tentukan target state di sisi server
  IF p_outcome = 'pass' THEN
    v_target_state := 'published';
    v_source := 'ai';
  ELSIF p_outcome = 'review_required' THEN
    v_target_state := 'pending_admin';
    v_source := 'none';
  ELSIF p_outcome IN ('error', 'timeout') THEN
    v_target_state := 'pending_validation';
    v_source := 'none';
  ELSE
    RAISE EXCEPTION 'Invalid AI outcome: %', p_outcome;
  END IF;

  -- Lock baris laporan untuk mencegah race condition dengan Admin
  SELECT publication_state INTO v_current_state
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Report % not found', p_report_id;
  END IF;

  -- Cek idempotency key agar retry tidak menyebabkan perubahan ganda
  SELECT report_id INTO v_existing_report
  FROM public.ai_assessments
  WHERE idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing_report <> p_report_id THEN
      RAISE EXCEPTION 'Idempotency key % already bound to report %', p_idempotency_key, v_existing_report;
    END IF;
    RETURN v_current_state;
  END IF;

  -- Jika laporan masih uploading (belum finalisasi) -> tolak transisi AI
  IF v_current_state = 'uploading' THEN
    RAISE EXCEPTION 'Report % upload is not finalized yet', p_report_id;
  END IF;

  -- Jika admin sudah memutus final atau laporan sudah terbit, AI TIDAK boleh menimpa
  IF v_current_state IN ('rejected', 'removed', 'published') THEN
    RETURN v_current_state;
  END IF;

  INSERT INTO public.ai_assessments (
    report_id, idempotency_key, outcome, reason_codes, model_version, policy_version
  ) VALUES (
    p_report_id, p_idempotency_key, p_outcome, COALESCE(p_reason_codes, '[]'::jsonb), p_model_version, p_policy_version
  );

  UPDATE public.report_capture_metadata
  SET publication_state = v_target_state,
      publication_source = v_source,
      updated_at = NOW()
  WHERE report_id = p_report_id;

  RETURN v_target_state;
END;
$$;

REVOKE ALL ON FUNCTION public.ai_apply_assessment(TEXT, TEXT, TEXT, JSONB, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_apply_assessment(TEXT, TEXT, TEXT, JSONB, TEXT, TEXT) TO service_role;

-- 2. Atomic RPC Moderasi Administrator (Publish Manual terpisah dari Verifikasi Resmi)
CREATE OR REPLACE FUNCTION public.admin_moderate_report(
  p_report_id TEXT,
  p_action TEXT,
  p_reason TEXT,
  p_evidence_note TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_before TEXT;
  v_after TEXT;
  v_before_verif TEXT;
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  SELECT publication_state, official_verification
  INTO v_before, v_before_verif
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Report % not found', p_report_id;
  END IF;

  IF p_action = 'publish_manual' THEN
    IF v_before NOT IN ('pending_validation', 'pending_admin') THEN
      RAISE EXCEPTION 'Invalid transition: publish_manual requires pending_validation or pending_admin (current: %)', v_before;
    END IF;
    v_after := 'published';
    UPDATE public.report_capture_metadata
    SET publication_state = 'published',
        publication_source = 'admin',
        updated_at = NOW()
    WHERE report_id = p_report_id;

  ELSIF p_action = 'official_verify' THEN
    IF v_before <> 'published' THEN
      RAISE EXCEPTION 'official_verify only allowed on published reports (current: %)', v_before;
    END IF;
    IF LENGTH(TRIM(COALESCE(p_evidence_note, ''))) = 0 THEN
      RAISE EXCEPTION 'Evidence note is required for official verification';
    END IF;
    v_after := 'published';
    UPDATE public.report_capture_metadata
    SET official_verification = 'verified',
        updated_at = NOW()
    WHERE report_id = p_report_id;

  ELSIF p_action = 'reject' THEN
    IF LENGTH(TRIM(COALESCE(p_reason, ''))) = 0 THEN
      RAISE EXCEPTION 'Rejection reason is required';
    END IF;
    IF v_before = 'removed' THEN
      RAISE EXCEPTION 'Cannot reject an already removed report';
    END IF;
    v_after := 'rejected';
    UPDATE public.report_capture_metadata
    SET publication_state = 'rejected',
        rejection_reason = TRIM(p_reason),
        updated_at = NOW()
    WHERE report_id = p_report_id;

  ELSIF p_action = 'remove' THEN
    IF LENGTH(TRIM(COALESCE(p_reason, ''))) = 0 THEN
      RAISE EXCEPTION 'Removal reason is required';
    END IF;
    v_after := 'removed';
    UPDATE public.report_capture_metadata
    SET publication_state = 'removed',
        rejection_reason = TRIM(p_reason),
        updated_at = NOW()
    WHERE report_id = p_report_id;

  ELSE
    RAISE EXCEPTION 'Invalid moderation action: %', p_action;
  END IF;

  INSERT INTO public.moderation_actions (
    report_id, actor_id, action, reason, evidence_note, before_state, after_state
  ) VALUES (
    p_report_id, auth.uid(), p_action, COALESCE(TRIM(p_reason), ''), p_evidence_note, v_before, v_after
  );

  INSERT INTO public.admin_audit_logs (
    actor_id, action, target_type, target_id, reason, before_state, after_state
  ) VALUES (
    auth.uid(),
    p_action,
    'report',
    p_report_id,
    COALESCE(NULLIF(TRIM(p_reason), ''), p_evidence_note, ''),
    jsonb_build_object('publication_state', v_before, 'official_verification', v_before_verif),
    jsonb_build_object(
      'publication_state', v_after,
      'official_verification', CASE WHEN p_action = 'official_verify' THEN 'verified' ELSE v_before_verif END
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_moderate_report(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_moderate_report(TEXT, TEXT, TEXT, TEXT) TO authenticated, service_role;
