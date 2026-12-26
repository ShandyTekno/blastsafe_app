-- ============================================================================
-- BlastSafe 2.0 - Corrective Migration 010 (FINAL — Menunggu Persetujuan Cloud)
-- 1. Menggunakan index existing `idx_report_capture_state_time` (tanpa index duplikat).
-- 2. Memperketat `guard_report_state_transitions()` dengan `SET search_path = ''`
--    agar `created_at` ditentukan server (tidak dapat dimanipulasi client untuk
--    memperpanjang masa aktif marker 24 jam) sambil mempertahankan `captured_at`.
-- 3. Memperbarui `get_public_reports()` & `admin_get_moderation_queue()` dengan
--    `author_avatar_url` (`SET search_path = ''`, tanpa membocorkan data privat).
-- 4. Menambahkan RPC `get_active_map_reports(p_limit)` (lifecycle 24 jam server-side
--    khusus kategori `banjir` & `hujan`; laporan lama tetap utuh di Forum/DB).
-- 5. Mendukung status CCTV `'restricted'` (HTTP 403 / Akses Terbatas).
-- 6. Menambahkan tabel & fungsi rate limit lintas-instance `private.routing_rate_limits`
--    untuk Edge Function `route-directions` (khusus `service_role`).
-- ============================================================================

-- 1. Pastikan index kanonik existing tersedia (JANGAN buat index duplikat)
CREATE INDEX IF NOT EXISTS idx_report_capture_state_time
  ON public.report_capture_metadata (publication_state, created_at DESC);

-- 2. Perketat guard_report_state_transitions(): server-side created_at & SET search_path = ''
CREATE OR REPLACE FUNCTION public.guard_report_state_transitions()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_authorized_rpc BOOLEAN;
BEGIN
  v_authorized_rpc := EXISTS (
    SELECT 1 FROM private.rpc_context
    WHERE tx_id = pg_catalog.txid_current()
      AND scope = 'report_state_mutation'
  );

  IF TG_OP = 'INSERT' THEN
    IF pg_catalog.to_regclass('public.laporan') IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.laporan l WHERE l.id::text = NEW.report_id
    ) THEN
      RAISE EXCEPTION 'Report ID % collides with legacy report ID', NEW.report_id;
    END IF;

    IF COALESCE(auth.role(), '') <> 'service_role' AND NOT v_authorized_rpc THEN
      NEW.publication_state := 'uploading';
      NEW.publication_source := 'none';
      NEW.official_verification := 'unverified';
      NEW.rejection_reason := NULL;
      -- Server menentukan created_at; captured_at tetap dipertahankan sebagai metadata kamera.
      NEW.created_at := pg_catalog.now();
      NEW.updated_at := pg_catalog.now();
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF COALESCE(auth.role(), '') <> 'service_role' AND NOT v_authorized_rpc THEN
      RAISE EXCEPTION 'Direct updates to report_capture_metadata are forbidden; use RPC';
    END IF;
    -- created_at tidak boleh diubah untuk memanipulasi masa berlaku marker 24 jam.
    IF COALESCE(auth.role(), '') <> 'service_role' AND NOT v_authorized_rpc THEN
      NEW.created_at := OLD.created_at;
    ELSIF NEW.created_at IS DISTINCT FROM OLD.created_at AND COALESCE(auth.role(), '') <> 'service_role' THEN
      NEW.created_at := OLD.created_at;
    END IF;
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_report_state_transitions() FROM PUBLIC, anon, authenticated;

-- 3. Perbarui get_public_reports() dengan author_avatar_url (tanpa membocorkan data privat)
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

-- 4. RPC Peta Aktif 24 Jam (banjir & hujan >= 24 jam tidak muncul di peta aktif; tetap ada di Forum/DB)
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
      OR r.created_at > pg_catalog.now() - INTERVAL '24 hours'
    )
  ORDER BY r.created_at DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200);
$$;

REVOKE ALL ON FUNCTION public.get_active_map_reports(INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_active_map_reports(INTEGER) TO anon, authenticated, service_role;

-- 5. Perbarui admin_get_moderation_queue() dengan author_avatar_url & SET search_path = ''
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

-- 6. Dukung nilai health_status = 'restricted' pada cctv_cameras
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
  END IF;

  ALTER TABLE public.cctv_cameras
    ADD CONSTRAINT cctv_cameras_health_status_check
    CHECK (health_status IN ('live', 'snapshot', 'offline', 'restricted', 'error', 'unsupported', 'inactive'));
END $$;

-- 7. Rate limit per pengguna + kuota harian global lintas-instance untuk Edge Function `route-directions`
CREATE TABLE IF NOT EXISTS private.routing_rate_limits (
  user_id UUID PRIMARY KEY,
  window_start TIMESTAMPTZ NOT NULL DEFAULT pg_catalog.now(),
  request_count INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS private.routing_global_quota (
  quota_date DATE PRIMARY KEY,
  request_count INTEGER NOT NULL DEFAULT 0
);

REVOKE ALL ON TABLE private.routing_rate_limits FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE private.routing_global_quota FROM PUBLIC, anon, authenticated;

DROP FUNCTION IF EXISTS public.consume_routing_quota(UUID, INTEGER, INTEGER);

CREATE OR REPLACE FUNCTION public.consume_routing_quota(
  p_user_id UUID,
  p_max_requests INTEGER DEFAULT 20,
  p_window_seconds INTEGER DEFAULT 300,
  p_global_daily_max INTEGER DEFAULT 1800
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now TIMESTAMPTZ := pg_catalog.now();
  v_today DATE := (pg_catalog.now() AT TIME ZONE 'UTC')::DATE;
  v_global_count INTEGER;
  v_row private.routing_rate_limits%ROWTYPE;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN 'unauthorized';
  END IF;

  -- 1. Cek dan kunci kuota harian global agar banyak akun tidak menghabiskan paket API
  INSERT INTO private.routing_global_quota (quota_date, request_count)
  VALUES (v_today, 0)
  ON CONFLICT (quota_date) DO NOTHING;

  SELECT request_count INTO v_global_count
  FROM private.routing_global_quota
  WHERE quota_date = v_today
  FOR UPDATE;

  IF v_global_count >= p_global_daily_max THEN
    RETURN 'global_quota_exceeded';
  END IF;

  -- 2. Cek dan kunci rate limit per pengguna
  SELECT * INTO v_row
  FROM private.routing_rate_limits
  WHERE user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    INSERT INTO private.routing_rate_limits (user_id, window_start, request_count)
    VALUES (p_user_id, v_now, 1);
  ELSIF v_row.window_start + pg_catalog.make_interval(secs => p_window_seconds) <= v_now THEN
    UPDATE private.routing_rate_limits
    SET window_start = v_now,
        request_count = 1
    WHERE user_id = p_user_id;
  ELSIF v_row.request_count >= p_max_requests THEN
    RETURN 'user_rate_limited';
  ELSE
    UPDATE private.routing_rate_limits
    SET request_count = v_row.request_count + 1
    WHERE user_id = p_user_id;
  END IF;

  -- 3. Catat pemakaian kuota global hanya jika lolos rate limit per pengguna
  UPDATE private.routing_global_quota
  SET request_count = request_count + 1
  WHERE quota_date = v_today;

  RETURN 'ok';
END;
$$;

REVOKE ALL ON FUNCTION public.consume_routing_quota(UUID, INTEGER, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_routing_quota(UUID, INTEGER, INTEGER, INTEGER) TO service_role;

-- 8. Catat versi migrasi 010 pada schema_migrations
INSERT INTO supabase_migrations.schema_migrations (version, name)
VALUES ('20261226000010', 'map_24h_lifecycle_and_avatars')
ON CONFLICT (version) DO NOTHING;
