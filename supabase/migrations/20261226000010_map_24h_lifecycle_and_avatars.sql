-- ============================================================================
-- BlastSafe 2.0 - Corrective Migration 010 (DRAFT — Belum Diterapkan ke Cloud)
-- 1. Menambahkan author_avatar_url pada get_public_reports() & admin_get_moderation_queue()
--    dengan SET search_path = '' yang ketat (tidak membocorkan email/telepon privat).
-- 2. Menambahkan RPC get_active_map_reports(p_limit) untuk lifecycle 24 jam
--    laporan banjir & hujan berbasis waktu server (NOW() - INTERVAL '24 hours').
-- 3. Menambahkan index performa idx_report_capture_published_created_at.
-- 4. Mendukung status 'restricted' (Akses Terbatas HTTP 403) pada cctv_cameras.
-- ============================================================================

-- 1. Index performa untuk query laporan published terbaru & peta aktif 24 jam
CREATE INDEX IF NOT EXISTS idx_report_capture_published_created_at
  ON public.report_capture_metadata (publication_state, created_at DESC);

-- 2. Perbarui get_public_reports() dengan author_avatar_url (tanpa membocorkan data privat)
DROP FUNCTION IF EXISTS public.get_public_reports(INTEGER);

CREATE OR REPLACE FUNCTION public.get_public_reports(p_limit INTEGER DEFAULT 60)
RETURNS TABLE (
  report_id TEXT,
  author_id UUID,
  author_name TEXT,
  author_username TEXT,
  author_avatar_url TEXT,
  category TEXT,
  description TEXT,
  location_label TEXT,
  district_id TEXT,
  incident_lat DOUBLE PRECISION,
  incident_lng DOUBLE PRECISION,
  publication_source TEXT,
  official_verification TEXT,
  media_object_key TEXT,
  is_video BOOLEAN,
  like_count BIGINT,
  comment_count BIGINT,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    r.report_id,
    r.author_id,
    COALESCE(p.display_name, 'Warga') AS author_name,
    COALESCE(p.username, 'warga') AS author_username,
    p.avatar_url AS author_avatar_url,
    r.category,
    r.description,
    r.location_label,
    r.district_id,
    r.incident_lat,
    r.incident_lng,
    r.publication_source,
    r.official_verification,
    r.media_object_key,
    r.is_video,
    (SELECT COUNT(*) FROM public.report_likes rl WHERE rl.report_id = r.report_id) AS like_count,
    (SELECT COUNT(*) FROM public.report_comments rc WHERE rc.report_id = r.report_id AND rc.status = 'active') AS comment_count,
    r.created_at
  FROM public.report_capture_metadata r
  LEFT JOIN public.profiles p ON p.id = r.author_id
  WHERE r.publication_state = 'published'
  ORDER BY r.created_at DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 60), 1), 200);
$$;

REVOKE ALL ON FUNCTION public.get_public_reports(INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_reports(INTEGER) TO anon, authenticated, service_role;

-- 3. RPC Peta Aktif 24 Jam (banjir & hujan >24 jam disembunyikan dari peta aktif, tetap ada di Forum/DB)
CREATE OR REPLACE FUNCTION public.get_active_map_reports(p_limit INTEGER DEFAULT 100)
RETURNS TABLE (
  report_id TEXT,
  author_id UUID,
  author_name TEXT,
  author_username TEXT,
  author_avatar_url TEXT,
  category TEXT,
  description TEXT,
  location_label TEXT,
  district_id TEXT,
  incident_lat DOUBLE PRECISION,
  incident_lng DOUBLE PRECISION,
  publication_source TEXT,
  official_verification TEXT,
  media_object_key TEXT,
  is_video BOOLEAN,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    r.report_id,
    r.author_id,
    COALESCE(p.display_name, 'Warga') AS author_name,
    COALESCE(p.username, 'warga') AS author_username,
    p.avatar_url AS author_avatar_url,
    r.category,
    r.description,
    r.location_label,
    r.district_id,
    r.incident_lat,
    r.incident_lng,
    r.publication_source,
    r.official_verification,
    r.media_object_key,
    r.is_video,
    r.created_at
  FROM public.report_capture_metadata r
  LEFT JOIN public.profiles p ON p.id = r.author_id
  WHERE r.publication_state = 'published'
    AND r.incident_lat IS NOT NULL
    AND r.incident_lng IS NOT NULL
    AND (
      r.category NOT IN ('banjir', 'hujan')
      OR r.created_at >= NOW() - INTERVAL '24 hours'
    )
  ORDER BY r.created_at DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200);
$$;

REVOKE ALL ON FUNCTION public.get_active_map_reports(INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_active_map_reports(INTEGER) TO anon, authenticated, service_role;

-- 4. Perbarui admin_get_moderation_queue() dengan author_avatar_url
DROP FUNCTION IF EXISTS public.admin_get_moderation_queue();

CREATE OR REPLACE FUNCTION public.admin_get_moderation_queue()
RETURNS TABLE (
  report_id TEXT,
  author_id UUID,
  author_name TEXT,
  author_username TEXT,
  author_avatar_url TEXT,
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
SET search_path = ''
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
    p.avatar_url AS author_avatar_url,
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

-- 5. Dukung nilai health_status = 'restricted' pada cctv_cameras (jika ada check constraint)
DO $$
DECLARE
  v_conname TEXT;
BEGIN
  SELECT c.conname INTO v_conname
  FROM pg_catalog.pg_constraint c
  JOIN pg_catalog.pg_class t ON t.oid = c.conrelid
  JOIN pg_catalog.pg_namespace n ON n.oid = t.relnamespace
  WHERE n.nspname = 'public'
    AND t.relname = 'cctv_cameras'
    AND c.contype = 'c'
    AND pg_catalog.pg_get_constraintdef(c.oid) ILIKE '%health_status%';

  IF v_conname IS NOT NULL THEN
    EXECUTE format('ALTER TABLE public.cctv_cameras DROP CONSTRAINT %I', v_conname);
    ALTER TABLE public.cctv_cameras
      ADD CONSTRAINT cctv_cameras_health_status_check
      CHECK (health_status IN ('live', 'snapshot', 'offline', 'restricted', 'error', 'unsupported', 'inactive'));
  END IF;
END $$;

-- 6. Catat versi migrasi 010 pada schema_migrations
INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000010', 'map_24h_lifecycle_and_avatars')
ON CONFLICT (version) DO NOTHING;
