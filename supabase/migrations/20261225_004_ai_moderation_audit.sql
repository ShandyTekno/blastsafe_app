-- =============================================================================
-- BlastSafe 2.0 — Phase 5 AI Moderation & Admin Audit RPCs (DRAFT)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.moderation_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id TEXT NOT NULL,
  actor_id UUID NOT NULL,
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

-- Atomic RPC untuk menerapkan hasil AI:
-- Mencegah race condition jika laporan sudah diputuskan Admin (rejected/removed/published).
CREATE OR REPLACE FUNCTION public.ai_apply_assessment(
  p_report_id TEXT,
  p_idempotency_key TEXT,
  p_outcome TEXT,
  p_reason_codes JSONB,
  p_model_version TEXT,
  p_policy_version TEXT,
  p_target_state TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_current_state TEXT;
  v_source TEXT;
BEGIN
  SELECT publication_state INTO v_current_state
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF v_current_state IS NULL THEN
    RAISE EXCEPTION 'Report % not found', p_report_id;
  END IF;

  -- Jika admin sudah memutus final (rejected/removed/published), AI TIDAK boleh menimpa!
  IF v_current_state IN ('rejected', 'removed', 'published') THEN
    RETURN v_current_state;
  END IF;

  INSERT INTO public.ai_assessments (
    report_id, idempotency_key, outcome, reason_codes, model_version, policy_version
  ) VALUES (
    p_report_id, p_idempotency_key, p_outcome, p_reason_codes, p_model_version, p_policy_version
  )
  ON CONFLICT (idempotency_key) DO NOTHING;

  v_source := CASE WHEN p_target_state = 'published' THEN 'ai' ELSE 'none' END;

  UPDATE public.report_capture_metadata
  SET publication_state = p_target_state,
      publication_source = v_source,
      updated_at = NOW()
  WHERE report_id = p_report_id;

  RETURN p_target_state;
END;
$$;

-- Atomic RPC untuk moderasi Administrator (Publish terpisah dari Official Verify)
CREATE OR REPLACE FUNCTION public.admin_moderate_report(
  p_report_id TEXT,
  p_action TEXT,
  p_reason TEXT,
  p_evidence_note TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_before TEXT;
  v_after TEXT;
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  SELECT publication_state INTO v_before
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF p_action = 'publish_manual' THEN
    v_after := 'published';
    UPDATE public.report_capture_metadata
    SET publication_state = 'published',
        publication_source = 'admin',
        updated_at = NOW()
    WHERE report_id = p_report_id;
  ELSIF p_action = 'official_verify' THEN
    v_after := v_before;
    UPDATE public.report_capture_metadata
    SET publication_state = 'published',
        official_verification = 'verified',
        updated_at = NOW()
    WHERE report_id = p_report_id;
  ELSIF p_action = 'reject' THEN
    v_after := 'rejected';
    UPDATE public.report_capture_metadata
    SET publication_state = 'rejected',
        rejection_reason = p_reason,
        updated_at = NOW()
    WHERE report_id = p_report_id;
  ELSIF p_action = 'remove' THEN
    v_after := 'removed';
    UPDATE public.report_capture_metadata
    SET publication_state = 'removed',
        rejection_reason = p_reason,
        updated_at = NOW()
    WHERE report_id = p_report_id;
  ELSE
    RAISE EXCEPTION 'Invalid moderation action: %', p_action;
  END IF;

  INSERT INTO public.moderation_actions (
    report_id, actor_id, action, reason, evidence_note, before_state, after_state
  ) VALUES (
    p_report_id, auth.uid(), p_action, p_reason, p_evidence_note, v_before, v_after
  );
END;
$$;
