-- =============================================================================
-- BlastSafe 2.0 — Fase 14B, 14D, & 14H Migration Draft
-- Status: BELUM DITERAPKAN ke Supabase Cloud (menunggu tahap verifikasi).
-- Non-destruktif, aman untuk data existing, dan menjaga seluruh policy RLS.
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

-- 2. FASE 14D: Kondisi akses jalan & masa berlaku 24 jam server-side
ALTER TABLE public.laporan
  ADD COLUMN IF NOT EXISTS road_access_status TEXT NOT NULL DEFAULT 'unknown'
    CHECK (road_access_status IN ('normal', 'disrupted', 'impassable', 'unknown')),
  ADD COLUMN IF NOT EXISTS road_access_resolved_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS road_access_resolved_by UUID REFERENCES auth.users(id);

ALTER TABLE public.report_capture_metadata
  ADD COLUMN IF NOT EXISTS road_access_status TEXT NOT NULL DEFAULT 'unknown'
    CHECK (road_access_status IN ('normal', 'disrupted', 'impassable', 'unknown'));

CREATE INDEX IF NOT EXISTS idx_laporan_road_access_active
  ON public.laporan (publication_state, road_access_status, created_at DESC)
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
    l.id,
    l.lokasi,
    l.deskripsi,
    l.kategori,
    l.road_access_status,
    CASE
      WHEN (pg_catalog.now() - l.created_at) < INTERVAL '3 hours' THEN 'latest'
      ELSE 'stale'
    END AS freshness_state,
    l.created_at,
    l.official_verification,
    l.lat,
    l.lng,
    l.district_id
  FROM public.laporan l
  WHERE l.publication_state = 'published'
    AND l.road_access_status IN ('disrupted', 'impassable')
    AND l.road_access_resolved_at IS NULL
    AND (pg_catalog.now() - l.created_at) < INTERVAL '24 hours'
  ORDER BY l.created_at DESC;
$$;

REVOKE ALL ON FUNCTION public.get_active_road_access_reports() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_active_road_access_reports() TO anon, authenticated;

-- RPC Admin: konfirmasi akses jalan telah kembali normal (menandai selesai)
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

  UPDATE public.laporan
  SET
    road_access_status = 'normal',
    road_access_resolved_at = pg_catalog.now(),
    road_access_resolved_by = v_admin,
    updated_at = pg_catalog.now()
  WHERE id = p_report_id;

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
    'laporan',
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
