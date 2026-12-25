-- =============================================================================
-- BlastSafe 2.0 — Phase 5 AI Moderation, Comment Moderation & Audit RPCs (Fase 8A.2)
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
  DROP POLICY IF EXISTS "Only active admins read moderation actions" ON public.moderation_actions;
  CREATE POLICY "Only active admins read moderation actions"
    ON public.moderation_actions FOR SELECT
    USING (public.is_active_admin());

  DROP POLICY IF EXISTS "Only active admins or owner read ai assessments" ON public.ai_assessments;
  CREATE POLICY "Only active admins or owner read ai assessments"
    ON public.ai_assessments FOR SELECT
    USING (
      public.is_active_admin()
      OR EXISTS (
        SELECT 1 FROM public.report_capture_metadata r
        WHERE r.report_id = ai_assessments.report_id AND r.author_id = auth.uid()
      )
    );
END $$;

-- 1. Atomic RPC AI Moderation (HANYA service_role / worker backend).
-- Server menentukan status tujuan dari p_outcome; tidak dapat menerbitkan laporan pending_admin/rejected/removed.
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

  -- Laporan pending_admin, published, rejected, atau removed TIDAK boleh ditimpa oleh job AI lama!
  IF v_current_state IN ('pending_admin', 'rejected', 'removed', 'published') THEN
    RETURN v_current_state;
  END IF;

  INSERT INTO public.ai_assessments (
    report_id, idempotency_key, outcome, reason_codes, model_version, policy_version
  ) VALUES (
    p_report_id, p_idempotency_key, p_outcome, COALESCE(p_reason_codes, '[]'::jsonb), p_model_version, p_policy_version
  );

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  UPDATE public.report_capture_metadata
  SET publication_state = v_target_state,
      publication_source = v_source,
      updated_at = NOW()
  WHERE report_id = p_report_id;

  DELETE FROM private.rpc_context
  WHERE tx_id = txid_current() AND scope = 'report_state_mutation';

  RETURN v_target_state;
END;
$$;

REVOKE ALL ON FUNCTION public.ai_apply_assessment(TEXT, TEXT, TEXT, JSONB, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_apply_assessment(TEXT, TEXT, TEXT, JSONB, TEXT, TEXT) TO service_role;

-- 2. Atomic RPC Moderasi Laporan oleh Administrator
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

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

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
    IF v_before_verif = 'verified' THEN
      RAISE EXCEPTION 'Report % is already officially verified', p_report_id;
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
    IF v_before NOT IN ('pending_validation', 'pending_admin') THEN
      RAISE EXCEPTION 'Invalid transition: reject requires pending_validation or pending_admin (current: %)', v_before;
    END IF;
    IF LENGTH(TRIM(COALESCE(p_reason, ''))) = 0 THEN
      RAISE EXCEPTION 'Rejection reason is required';
    END IF;
    v_after := 'rejected';
    UPDATE public.report_capture_metadata
    SET publication_state = 'rejected',
        rejection_reason = TRIM(p_reason),
        updated_at = NOW()
    WHERE report_id = p_report_id;

  ELSIF p_action = 'remove' THEN
    IF v_before <> 'published' THEN
      RAISE EXCEPTION 'Invalid transition: remove requires published report (current: %)', v_before;
    END IF;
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
    DELETE FROM private.rpc_context
    WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
    RAISE EXCEPTION 'Invalid moderation action: %', p_action;
  END IF;

  DELETE FROM private.rpc_context
  WHERE tx_id = txid_current() AND scope = 'report_state_mutation';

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

-- 3. Atomic RPC Moderasi Komentar di Server
CREATE OR REPLACE FUNCTION public.admin_moderate_comment(
  p_comment_id UUID,
  p_action TEXT,
  p_reason TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_comment public.report_comments%ROWTYPE;
  v_new_status TEXT;
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  IF p_action NOT IN ('keep_comment', 'remove_comment') THEN
    RAISE EXCEPTION 'Invalid comment moderation action: %', p_action;
  END IF;

  IF LENGTH(TRIM(COALESCE(p_reason, ''))) = 0 THEN
    RAISE EXCEPTION 'Moderation reason is required';
  END IF;

  SELECT * INTO v_comment
  FROM public.report_comments
  WHERE id = p_comment_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Comment % not found', p_comment_id;
  END IF;

  v_new_status := CASE WHEN p_action = 'remove_comment' THEN 'removed' ELSE 'active' END;

  UPDATE public.report_comments
  SET status = v_new_status
  WHERE id = p_comment_id;

  INSERT INTO public.moderation_actions (
    report_id, actor_id, action, reason, before_state, after_state
  ) VALUES (
    v_comment.report_id, auth.uid(), p_action, TRIM(p_reason), v_comment.status, v_new_status
  );

  INSERT INTO public.admin_audit_logs (
    actor_id, action, target_type, target_id, reason, before_state, after_state
  ) VALUES (
    auth.uid(),
    p_action,
    'comment',
    p_comment_id::text,
    TRIM(p_reason),
    jsonb_build_object('status', v_comment.status),
    jsonb_build_object('status', v_new_status)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_moderate_comment(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_moderate_comment(UUID, TEXT, TEXT) TO authenticated, service_role;

-- 4. RPC Admin: Antrean Moderasi Lengkap dengan Identitas Pelapor Asli
CREATE OR REPLACE FUNCTION public.admin_get_moderation_queue()
RETURNS TABLE (
  report_id TEXT,
  author_id UUID,
  author_name TEXT,
  author_username TEXT,
  author_email_verified BOOLEAN,
  category TEXT,
  description TEXT,
  location_label TEXT,
  district_id TEXT,
  capture_lat DOUBLE PRECISION,
  capture_lng DOUBLE PRECISION,
  capture_accuracy_m DOUBLE PRECISION,
  incident_lat DOUBLE PRECISION,
  incident_lng DOUBLE PRECISION,
  is_pin_adjusted BOOLEAN,
  publication_state TEXT,
  publication_source TEXT,
  official_verification TEXT,
  media_object_key TEXT,
  is_video BOOLEAN,
  rejection_reason TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  RETURN QUERY
  SELECT
    r.report_id,
    r.author_id,
    COALESCE(p.display_name, 'Warga') AS author_name,
    COALESCE(p.username, 'warga') AS author_username,
    COALESCE(u.email_confirmed_at IS NOT NULL, FALSE) AS author_email_verified,
    r.category,
    r.description,
    r.location_label,
    r.district_id,
    r.capture_lat,
    r.capture_lng,
    r.capture_accuracy_m,
    r.incident_lat,
    r.incident_lng,
    r.is_pin_adjusted,
    r.publication_state,
    r.publication_source,
    r.official_verification,
    r.media_object_key,
    r.is_video,
    r.rejection_reason,
    r.created_at
  FROM public.report_capture_metadata r
  LEFT JOIN public.profiles p ON p.id = r.author_id
  LEFT JOIN auth.users u ON u.id = r.author_id
  WHERE r.publication_state NOT IN ('uploading', 'draft')
  ORDER BY r.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_moderation_queue() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_moderation_queue() TO authenticated, service_role;

-- 5. RPC Admin: Riwayat Moderasi dengan Nama Administrator Terbaca Manusia
CREATE OR REPLACE FUNCTION public.admin_get_moderation_history()
RETURNS TABLE (
  id UUID,
  report_id TEXT,
  actor_id UUID,
  actor_name TEXT,
  action TEXT,
  reason TEXT,
  evidence_note TEXT,
  before_state TEXT,
  after_state TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  RETURN QUERY
  SELECT
    m.id,
    m.report_id,
    m.actor_id,
    COALESCE(p.display_name, 'Administrator') AS actor_name,
    m.action,
    m.reason,
    m.evidence_note,
    m.before_state,
    m.after_state,
    m.created_at
  FROM public.moderation_actions m
  LEFT JOIN public.profiles p ON p.id = m.actor_id
  ORDER BY m.created_at DESC
  LIMIT 100;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_moderation_history() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_moderation_history() TO authenticated, service_role;
