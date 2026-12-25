-- =============================================================================
-- BlastSafe 2.0 — Corrective Cloud Migration 007
-- 1. Dukungan moderasi & penghapusan aman laporan legacy (`public.laporan`) + audit
-- 2. Pembaruan kode ADM4 BMKG & koordinat pusat resmi 20 kecamatan Bandar Lampung
-- Status: BELUM DITERAPKAN ke Supabase Cloud `blastsafe-app` (menunggu persetujuan).
-- =============================================================================

-- 1. Kolom soft-remove non-destruktif pada tabel legacy `public.laporan`
DO $$
BEGIN
  IF to_regclass('public.laporan') IS NOT NULL THEN
    ALTER TABLE public.laporan
      ADD COLUMN IF NOT EXISTS is_removed BOOLEAN NOT NULL DEFAULT FALSE;
    ALTER TABLE public.laporan
      ADD COLUMN IF NOT EXISTS removed_reason TEXT;
    ALTER TABLE public.laporan
      ADD COLUMN IF NOT EXISTS removed_at TIMESTAMPTZ;

    DROP POLICY IF EXISTS "Public read legacy verified reports" ON public.laporan;
    CREATE POLICY "Public read legacy verified reports"
      ON public.laporan FOR SELECT
      USING (COALESCE(is_removed, FALSE) = FALSE OR public.is_active_admin());
  END IF;
END $$;

-- Guard trigger: mutasi/soft-remove pada `public.laporan` wajib lewat RPC `admin_moderate_report`
CREATE OR REPLACE FUNCTION public.guard_legacy_laporan_moderation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, private
AS $$
DECLARE
  v_authorized_rpc BOOLEAN;
BEGIN
  v_authorized_rpc := EXISTS (
    SELECT 1 FROM private.rpc_context
    WHERE tx_id = txid_current() AND scope = 'report_state_mutation'
  );

  IF COALESCE(auth.role(), '') <> 'service_role' AND NOT v_authorized_rpc THEN
    RAISE EXCEPTION 'Direct updates or deletes on legacy laporan are forbidden; use admin_moderate_report RPC';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.laporan') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_guard_legacy_laporan_moderation ON public.laporan;
    CREATE TRIGGER trg_guard_legacy_laporan_moderation
      BEFORE UPDATE OR DELETE ON public.laporan
      FOR EACH ROW EXECUTE FUNCTION public.guard_legacy_laporan_moderation();
  END IF;
END $$;

-- 2. Perbarui `is_public_report` agar menghormati `is_removed` pada laporan legacy
CREATE OR REPLACE FUNCTION public.is_public_report(p_report_id TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_state TEXT;
BEGIN
  SELECT r.publication_state INTO v_state
  FROM public.report_capture_metadata r
  WHERE r.report_id = p_report_id;

  IF FOUND THEN
    RETURN v_state = 'published';
  END IF;

  IF to_regclass('public.laporan') IS NOT NULL THEN
    RETURN EXISTS (
      SELECT 1
      FROM public.laporan l
      WHERE l.id::text = p_report_id
        AND COALESCE(l.is_removed, FALSE) = FALSE
    );
  END IF;

  RETURN FALSE;
END;
$$;

-- 3. Perbarui `admin_moderate_report` agar mendukung laporan 2.0 DAN legacy `laporan`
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
  v_legacy_verified BOOLEAN;
  v_legacy_removed BOOLEAN;
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  SELECT publication_state, official_verification
  INTO v_before, v_before_verif
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF FOUND THEN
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

  ELSIF to_regclass('public.laporan') IS NOT NULL THEN
    SELECT COALESCE("isVerified", FALSE), COALESCE(is_removed, FALSE)
    INTO v_legacy_verified, v_legacy_removed
    FROM public.laporan
    WHERE id::text = p_report_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Report % not found', p_report_id;
    END IF;

    v_before := CASE WHEN v_legacy_removed THEN 'removed' ELSE 'published' END;
    v_before_verif := CASE WHEN v_legacy_verified THEN 'verified' ELSE 'unverified' END;

    INSERT INTO private.rpc_context (tx_id, scope)
    VALUES (txid_current(), 'report_state_mutation')
    ON CONFLICT DO NOTHING;

    IF p_action = 'official_verify' THEN
      IF v_legacy_removed THEN
        DELETE FROM private.rpc_context
        WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
        RAISE EXCEPTION 'official_verify only allowed on published reports (current: removed)';
      END IF;
      IF v_legacy_verified THEN
        DELETE FROM private.rpc_context
        WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
        RAISE EXCEPTION 'Report % is already officially verified', p_report_id;
      END IF;
      IF LENGTH(TRIM(COALESCE(p_evidence_note, ''))) = 0 THEN
        DELETE FROM private.rpc_context
        WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
        RAISE EXCEPTION 'Evidence note is required for official verification';
      END IF;
      v_after := 'published';
      UPDATE public.laporan
      SET "isVerified" = TRUE
      WHERE id::text = p_report_id;

    ELSIF p_action = 'remove' THEN
      IF v_legacy_removed THEN
        DELETE FROM private.rpc_context
        WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
        RAISE EXCEPTION 'Invalid transition: report % is already removed', p_report_id;
      END IF;
      IF LENGTH(TRIM(COALESCE(p_reason, ''))) = 0 THEN
        DELETE FROM private.rpc_context
        WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
        RAISE EXCEPTION 'Removal reason is required';
      END IF;
      v_after := 'removed';
      UPDATE public.laporan
      SET is_removed = TRUE,
          removed_reason = TRIM(p_reason),
          removed_at = NOW()
      WHERE id::text = p_report_id;

    ELSE
      DELETE FROM private.rpc_context
      WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
      RAISE EXCEPTION 'Legacy reports only support official_verify or remove (got: %)', p_action;
    END IF;

    DELETE FROM private.rpc_context
    WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
  ELSE
    RAISE EXCEPTION 'Report % not found', p_report_id;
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

-- 4. Sinkronkan kode ADM4 BMKG & koordinat pusat resmi 20 kecamatan
UPDATE public.districts AS d
SET bmkg_adm4_code = v.adm4,
    is_adm4_verified = TRUE,
    center_lat = v.lat,
    center_lng = v.lng
FROM (
  VALUES
    ('18.71.01', '18.71.01.1003', -5.383354::double precision, 105.263492::double precision),
    ('18.71.02', '18.71.02.1003', -5.387646, 105.299654),
    ('18.71.03', '18.71.03.1001', -5.401339, 105.244240),
    ('18.71.04', '18.71.04.1001', -5.478813, 105.323436),
    ('18.71.05', '18.71.05.1002', -5.417022, 105.271483),
    ('18.71.06', '18.71.06.1001', -5.421026, 105.244856),
    ('18.71.07', '18.71.07.1001', -5.451689, 105.263272),
    ('18.71.08', '18.71.08.1005', -5.454534, 105.238018),
    ('18.71.09', '18.71.09.1001', -5.441170, 105.262481),
    ('18.71.10', '18.71.10.1001', -5.364499, 105.234552),
    ('18.71.11', '18.71.11.1001', -5.365111, 105.275897),
    ('18.71.12', '18.71.12.1002', -5.399470, 105.310491),
    ('18.71.13', '18.71.13.1001', -5.392116, 105.211363),
    ('18.71.14', '18.71.14.1001', -5.368378, 105.257778),
    ('18.71.15', '18.71.15.1001', -5.378363, 105.277504),
    ('18.71.16', '18.71.16.1001', -5.386755, 105.225473),
    ('18.71.17', '18.71.17.1001', -5.420032, 105.260381),
    ('18.71.18', '18.71.18.1001', -5.410486, 105.274240),
    ('18.71.19', '18.71.19.1001', -5.457499, 105.261869),
    ('18.71.20', '18.71.20.1001', -5.444513, 105.290694)
) AS v(id, adm4, lat, lng)
WHERE d.id = v.id;

-- 5. Catat migration history 007
INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000007', 'legacy_report_moderation_and_bmkg_adm4')
ON CONFLICT (version) DO NOTHING;
