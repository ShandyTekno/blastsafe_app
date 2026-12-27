-- =============================================================================
-- BlastSafe 2.0 — Fase 14B, 14D, & 14H Migration Draft
-- Non-destruktif, menggunakan tabel kanonik existing (public.report_capture_metadata),
-- menjaga keamanan RLS, dan kompatibel dengan laporan legacy (public.laporan).
-- =============================================================================

-- 1. FASE 14B: Kolom tambahan metadata shelter nyata
ALTER TABLE public.shelter
  ADD COLUMN IF NOT EXISTS kelurahan TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS description TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS facilities TEXT[] NOT NULL DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS operational_status TEXT NOT NULL DEFAULT 'situational'
    CHECK (operational_status IN ('active', 'situational', 'inactive')),
  ADD COLUMN IF NOT EXISTS source_reference TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS is_verified_active BOOLEAN NOT NULL DEFAULT FALSE;

-- 2. FASE 14D: Kondisi akses jalan & masa berlaku 24 jam server-side pada tabel kanonik v2
ALTER TABLE public.report_capture_metadata
  ADD COLUMN IF NOT EXISTS road_access_status TEXT NOT NULL DEFAULT 'unknown'
    CHECK (road_access_status IN ('normal', 'disrupted', 'impassable', 'unknown')),
  ADD COLUMN IF NOT EXISTS road_access_resolved_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS road_access_resolved_by UUID REFERENCES auth.users(id);

CREATE INDEX IF NOT EXISTS idx_rcm_road_access_active
  ON public.report_capture_metadata (publication_state, road_access_status, created_at DESC)
  WHERE road_access_resolved_at IS NULL;

-- RPC publik: laporan gangguan akses jalan aktif (< 24 jam, published, belum selesai)
CREATE OR REPLACE FUNCTION public.get_active_road_access_reports()
RETURNS TABLE (
  id TEXT,
  lokasi TEXT,
  deskripsi TEXT,
  kategori TEXT,
  road_access_status TEXT,
  freshness_state TEXT,
  created_at TIMESTAMPTZ,
  official_verification TEXT,
  lat DOUBLE PRECISION,
  lng DOUBLE PRECISION,
  district_id TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    r.report_id AS id,
    r.location_label AS lokasi,
    r.description AS deskripsi,
    r.category AS kategori,
    r.road_access_status,
    CASE
      WHEN (pg_catalog.now() - r.created_at) < INTERVAL '3 hours' THEN 'latest'
      ELSE 'stale'
    END AS freshness_state,
    r.created_at,
    r.official_verification,
    r.incident_lat AS lat,
    r.incident_lng AS lng,
    r.district_id
  FROM public.report_capture_metadata r
  WHERE r.publication_state = 'published'
    AND r.road_access_status IN ('disrupted', 'impassable')
    AND r.road_access_resolved_at IS NULL
    AND (pg_catalog.now() - r.created_at) < INTERVAL '24 hours'
  ORDER BY r.created_at DESC;
$$;

REVOKE ALL ON FUNCTION public.get_active_road_access_reports() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_active_road_access_reports() TO anon, authenticated;

-- RPC Admin: konfirmasi akses jalan telah kembali normal (menandai selesai tanpa menghapus postingan Forum)
CREATE OR REPLACE FUNCTION public.admin_resolve_road_access(p_report_id TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_admin UUID := auth.uid();
BEGIN
  IF v_admin IS NULL OR NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Hanya administrator aktif yang berwenang mengonfirmasi kondisi jalan.';
  END IF;

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (pg_catalog.txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  UPDATE public.report_capture_metadata
  SET
    road_access_status = 'normal',
    road_access_resolved_at = pg_catalog.now(),
    road_access_resolved_by = v_admin,
    updated_at = pg_catalog.now()
  WHERE report_id = p_report_id;

  DELETE FROM private.rpc_context
  WHERE tx_id = pg_catalog.txid_current() AND scope = 'report_state_mutation';

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  INSERT INTO public.admin_audit_logs (
    actor_id, action, target_type, target_id, after_state
  ) VALUES (
    v_admin,
    'road_access_resolved',
    'report_capture_metadata',
    p_report_id,
    jsonb_build_object('road_access_status', 'normal')
  );

  RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_resolve_road_access(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_resolve_road_access(TEXT) TO authenticated;

-- 3. FASE 14H & 14I: Preferensi notifikasi granular & pencabutan token saat hapus akun
ALTER TABLE public.user_notification_preferences
  ADD COLUMN IF NOT EXISTS flood_alerts BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS official_announcements BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS report_activity BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS forum_interactions BOOLEAN NOT NULL DEFAULT TRUE;

CREATE OR REPLACE FUNCTION public.revoke_my_device_tokens()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_count INTEGER := 0;
BEGIN
  IF v_uid IS NULL THEN
    RETURN 0;
  END IF;
  UPDATE public.user_device_tokens
  SET is_active = FALSE, revoked_at = pg_catalog.now(), updated_at = pg_catalog.now()
  WHERE user_id = v_uid AND is_active = TRUE;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.revoke_my_device_tokens() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.revoke_my_device_tokens() TO authenticated;
