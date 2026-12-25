-- =============================================================================
-- BlastSafe 2.0 — Phase 4 Forum, Private Metadata, Public Projection & Storage (Fase 8A.2)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- 1. Metadata Pengambilan Kamera & GPS (PRIVAT: hanya pemilik & admin aktif)
CREATE TABLE IF NOT EXISTS public.report_capture_metadata (
  report_id TEXT PRIMARY KEY,
  laporan_id TEXT,
  author_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  idempotency_key TEXT NOT NULL UNIQUE,
  category TEXT NOT NULL CHECK (
    category IN (
      'banjir',
      'hujan',
      'potensi_banjir',
      'cuaca_ekstrem',
      'gangguan_jalan',
      'kondisi_pulih'
    )
  ),
  description TEXT NOT NULL DEFAULT '',
  location_label TEXT NOT NULL DEFAULT '',
  district_id TEXT REFERENCES public.districts(id),
  capture_lat DOUBLE PRECISION NOT NULL CHECK (capture_lat BETWEEN -90 AND 90),
  capture_lng DOUBLE PRECISION NOT NULL CHECK (capture_lng BETWEEN -180 AND 180),
  capture_accuracy_m DOUBLE PRECISION NOT NULL DEFAULT 0 CHECK (capture_accuracy_m >= 0),
  captured_at TIMESTAMPTZ NOT NULL,
  incident_lat DOUBLE PRECISION NOT NULL CHECK (incident_lat BETWEEN -90 AND 90),
  incident_lng DOUBLE PRECISION NOT NULL CHECK (incident_lng BETWEEN -180 AND 180),
  is_pin_adjusted BOOLEAN NOT NULL DEFAULT FALSE,
  publication_state TEXT NOT NULL DEFAULT 'uploading' CHECK (
    publication_state IN (
      'draft',
      'uploading',
      'reviewing_ai',
      'pending_validation',
      'pending_admin',
      'published',
      'rejected',
      'removed'
    )
  ),
  publication_source TEXT NOT NULL DEFAULT 'none' CHECK (
    publication_source IN ('none', 'ai', 'admin', 'legacy')
  ),
  official_verification TEXT NOT NULL DEFAULT 'unverified' CHECK (
    official_verification IN ('unverified', 'verified')
  ),
  media_object_key TEXT NOT NULL CHECK (LENGTH(TRIM(media_object_key)) > 0),
  is_video BOOLEAN NOT NULL DEFAULT FALSE,
  rejection_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_report_capture_state_time
  ON public.report_capture_metadata (publication_state, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_report_capture_author
  ON public.report_capture_metadata (author_id, created_at DESC);

ALTER TABLE public.report_capture_metadata ENABLE ROW LEVEL SECURITY;

-- 2. Fungsi helper publikasi laporan (mendukung laporan 2.0 published DAN laporan legacy)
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
      SELECT 1 FROM public.laporan l WHERE l.id::text = p_report_id
    );
  END IF;

  RETURN FALSE;
END;
$$;

REVOKE ALL ON FUNCTION public.is_public_report(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_public_report(TEXT) TO anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_published_media_object(p_object_key TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.report_capture_metadata r
    WHERE r.media_object_key = p_object_key
      AND r.publication_state = 'published'
  );
$$;

REVOKE ALL ON FUNCTION public.is_published_media_object(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_published_media_object(TEXT) TO anon, authenticated, service_role;

-- 3. Public Report Projection (Hanya mengekspos data kejadian published + identitas publik pelapor + counter)
DROP FUNCTION IF EXISTS public.get_public_reports(INTEGER);
CREATE OR REPLACE FUNCTION public.get_public_reports(p_limit INTEGER DEFAULT 60)
RETURNS TABLE (
  report_id TEXT,
  author_id UUID,
  author_name TEXT,
  author_username TEXT,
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
SET search_path = public
AS $$
  SELECT
    r.report_id,
    r.author_id,
    COALESCE(p.display_name, 'Warga') AS author_name,
    COALESCE(p.username, 'warga') AS author_username,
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

-- 3b. Counter interaksi untuk laporan (termasuk legacy)
CREATE OR REPLACE FUNCTION public.get_report_interaction_counts(p_report_ids TEXT[])
RETURNS TABLE (
  report_id TEXT,
  like_count BIGINT,
  comment_count BIGINT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    u.rid AS report_id,
    (SELECT COUNT(*) FROM public.report_likes rl WHERE rl.report_id = u.rid) AS like_count,
    (SELECT COUNT(*) FROM public.report_comments rc WHERE rc.report_id = u.rid AND rc.status = 'active') AS comment_count
  FROM unnest(COALESCE(p_report_ids, '{}')) AS u(rid);
$$;

REVOKE ALL ON FUNCTION public.get_report_interaction_counts(TEXT[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_report_interaction_counts(TEXT[]) TO anon, authenticated, service_role;

-- 3c. Komentar publik dengan nama asli pembuat komentar
CREATE OR REPLACE FUNCTION public.get_public_comments(p_report_id TEXT)
RETURNS TABLE (
  id UUID,
  report_id TEXT,
  author_id UUID,
  author_name TEXT,
  author_username TEXT,
  parent_id UUID,
  body TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    c.id,
    c.report_id,
    c.author_id,
    COALESCE(p.display_name, 'Warga') AS author_name,
    COALESCE(p.username, 'warga') AS author_username,
    c.parent_id,
    c.body,
    c.created_at
  FROM public.report_comments c
  LEFT JOIN public.profiles p ON p.id = c.author_id
  WHERE c.report_id = p_report_id
    AND c.status = 'active'
    AND public.is_public_report(p_report_id)
  ORDER BY c.created_at ASC;
$$;

REVOKE ALL ON FUNCTION public.get_public_comments(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_comments(TEXT) TO anon, authenticated, service_role;

-- 4. Guard Trigger State Laporan (unforgeable private.rpc_context; kebal terhadap set_config GUC)
CREATE OR REPLACE FUNCTION public.guard_report_state_transitions()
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

  IF TG_OP = 'INSERT' THEN
    IF to_regclass('public.laporan') IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.laporan l WHERE l.id::text = NEW.report_id
    ) THEN
      RAISE EXCEPTION 'Report ID % collides with legacy report ID', NEW.report_id;
    END IF;

    IF COALESCE(auth.role(), '') <> 'service_role' AND NOT v_authorized_rpc THEN
      NEW.publication_state := 'uploading';
      NEW.publication_source := 'none';
      NEW.official_verification := 'unverified';
      NEW.rejection_reason := NULL;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF COALESCE(auth.role(), '') <> 'service_role' AND NOT v_authorized_rpc THEN
      RAISE EXCEPTION 'Direct updates to report_capture_metadata are forbidden; use RPC';
    END IF;
    NEW.updated_at := NOW();
    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_report_state_transitions ON public.report_capture_metadata;
CREATE TRIGGER trg_guard_report_state_transitions
  BEFORE INSERT OR UPDATE ON public.report_capture_metadata
  FOR EACH ROW EXECUTE FUNCTION public.guard_report_state_transitions();

-- 5. RPC Finalisasi Upload (validasi kepemilikan + objek terikat ke report_id di bucket privat)
CREATE OR REPLACE FUNCTION public.finalize_report_upload(
  p_report_id TEXT,
  p_media_object_key TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, storage
AS $$
DECLARE
  v_row public.report_capture_metadata%ROWTYPE;
BEGIN
  IF NOT public.is_verified_active_citizen() THEN
    RAISE EXCEPTION 'Forbidden: verified active citizen required';
  END IF;

  SELECT * INTO v_row
  FROM public.report_capture_metadata
  WHERE report_id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Report % not found', p_report_id;
  END IF;

  IF v_row.author_id <> auth.uid() THEN
    RAISE EXCEPTION 'Forbidden: only report owner can finalize upload';
  END IF;

  IF v_row.publication_state <> 'uploading' THEN
    RETURN v_row.publication_state;
  END IF;

  -- Validasi media terikat eksak ke folder user DAN report_id laporan yang bersangkutan
  IF p_media_object_key LIKE '%..%'
     OR NOT (
       p_media_object_key = (auth.uid()::text || '/' || p_report_id || '.jpg')
       OR p_media_object_key = (auth.uid()::text || '/' || p_report_id || '.mp4')
       OR p_media_object_key LIKE (auth.uid()::text || '/' || p_report_id || '/%')
     ) THEN
    RAISE EXCEPTION 'Media key must match owner/report_id path for report %', p_report_id;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM storage.objects o
    WHERE o.bucket_id = 'report_media_private'
      AND o.name = p_media_object_key
  ) THEN
    RAISE EXCEPTION 'Media object % not found in private storage', p_media_object_key;
  END IF;

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  UPDATE public.report_capture_metadata
  SET publication_state = 'pending_validation',
      media_object_key = p_media_object_key,
      updated_at = NOW()
  WHERE report_id = p_report_id;

  DELETE FROM private.rpc_context
  WHERE tx_id = txid_current() AND scope = 'report_state_mutation';

  RETURN 'pending_validation';
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_report_upload(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_report_upload(TEXT, TEXT) TO authenticated, service_role;

-- 6. RLS Policies: report_capture_metadata STRICTLY privat (hanya owner & admin) + Forum & Legacy
DO $$
BEGIN
  DROP POLICY IF EXISTS "Owner or admin read capture metadata" ON public.report_capture_metadata;
  CREATE POLICY "Owner or admin read capture metadata"
    ON public.report_capture_metadata FOR SELECT
    USING (auth.uid() = author_id OR public.is_active_admin());

  DROP POLICY IF EXISTS "Verified citizen insert capture metadata" ON public.report_capture_metadata;
  CREATE POLICY "Verified citizen insert capture metadata"
    ON public.report_capture_metadata FOR INSERT
    WITH CHECK (
      auth.uid() = author_id
      AND public.is_verified_active_citizen()
      AND publication_state = 'uploading'
      AND publication_source = 'none'
      AND official_verification = 'unverified'
    );

  -- Interaksi Forum: hanya boleh menarget laporan publik yang valid
  DROP POLICY IF EXISTS "Verified citizens manage own likes" ON public.report_likes;
  CREATE POLICY "Verified citizens manage own likes"
    ON public.report_likes FOR ALL
    USING (auth.uid() = user_id AND public.is_verified_active_citizen())
    WITH CHECK (
      auth.uid() = user_id
      AND public.is_verified_active_citizen()
      AND public.is_public_report(report_id)
    );

  DROP POLICY IF EXISTS "Bookmarks private to owner" ON public.report_bookmarks;
  CREATE POLICY "Bookmarks private to owner"
    ON public.report_bookmarks FOR ALL
    USING (auth.uid() = user_id AND public.is_verified_active_citizen())
    WITH CHECK (
      auth.uid() = user_id
      AND public.is_verified_active_citizen()
      AND public.is_public_report(report_id)
    );

  DROP POLICY IF EXISTS "Public read active comments" ON public.report_comments;
  CREATE POLICY "Public read active comments"
    ON public.report_comments FOR SELECT
    USING (
      (status = 'active' AND public.is_public_report(report_id))
      OR public.is_active_admin()
    );

  DROP POLICY IF EXISTS "Verified citizens insert comments" ON public.report_comments;
  CREATE POLICY "Verified citizens insert comments"
    ON public.report_comments FOR INSERT
    WITH CHECK (
      auth.uid() = author_id
      AND public.is_verified_active_citizen()
      AND public.is_public_report(report_id)
    );

  -- Kunci tabel legacy `laporan` agar tidak menjadi jalur bypass
  IF to_regclass('public.laporan') IS NOT NULL THEN
    DROP POLICY IF EXISTS "Akses Publik Laporan" ON public.laporan;
    DROP POLICY IF EXISTS "Public read legacy verified reports" ON public.laporan;
    CREATE POLICY "Public read legacy verified reports"
      ON public.laporan FOR SELECT
      USING (true);

    DROP POLICY IF EXISTS "Only admins mutate legacy reports" ON public.laporan;
    CREATE POLICY "Only admins mutate legacy reports"
      ON public.laporan FOR ALL
      USING (public.is_active_admin())
      WITH CHECK (public.is_active_admin());
  END IF;
END $$;

-- 7. Private Storage Bucket & Media Policy
INSERT INTO storage.buckets (id, name, public)
VALUES ('report_media_private', 'report_media_private', FALSE)
ON CONFLICT (id) DO UPDATE SET public = FALSE;

DO $$
BEGIN
  DROP POLICY IF EXISTS "Verified citizens upload own private report media" ON storage.objects;
  CREATE POLICY "Verified citizens upload own private report media"
    ON storage.objects FOR INSERT
    WITH CHECK (
      bucket_id = 'report_media_private'
      AND auth.uid()::text = (storage.foldername(name))[1]
      AND public.is_verified_active_citizen()
    );

  DROP POLICY IF EXISTS "Owner or admin read private report media" ON storage.objects;
  CREATE POLICY "Owner or admin read private report media"
    ON storage.objects FOR SELECT
    USING (
      bucket_id = 'report_media_private'
      AND (
        auth.uid()::text = (storage.foldername(name))[1]
        OR public.is_active_admin()
        OR public.is_published_media_object(storage.objects.name)
      )
    );

  -- Hapus seluruh policy Storage legacy (14 policy) yang terlalu permisif pada bucket lama
  DROP POLICY IF EXISTS "Bebas Upload Gambar roh02_0" ON storage.objects;
  DROP POLICY IF EXISTS "Bebas Upload Gambar roh02_1" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Gambar Laporan 12d74jw_0" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Gambar Laporan 12d74jw_1" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Gambar Laporan 12d74jw_2" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Gambar Laporan 12d74jw_3" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Gambar Report 12d74jw_0" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Gambar Report 12d74jw_1" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Gambar Report 12d74jw_2" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Gambar Report 12d74jw_3" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Video Laporan 18gmx0s_0" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Video Laporan 18gmx0s_1" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Video Laporan 18gmx0s_2" ON storage.objects;
  DROP POLICY IF EXISTS "Upload Video Laporan 18gmx0s_3" ON storage.objects;

  -- Bucket legacy: baca publik tetap jalan untuk data lama, mutasi HANYA admin aktif
  DROP POLICY IF EXISTS "Public read legacy media buckets" ON storage.objects;
  CREATE POLICY "Public read legacy media buckets"
    ON storage.objects FOR SELECT
    USING (bucket_id IN ('shelter_images', 'laporan_images', 'laporan_videos'));

  DROP POLICY IF EXISTS "Only active admins mutate legacy media buckets" ON storage.objects;
  CREATE POLICY "Only active admins mutate legacy media buckets"
    ON storage.objects FOR ALL
    USING (
      bucket_id IN ('shelter_images', 'laporan_images', 'laporan_videos')
      AND public.is_active_admin()
    )
    WITH CHECK (
      bucket_id IN ('shelter_images', 'laporan_images', 'laporan_videos')
      AND public.is_active_admin()
    );
END $$;

-- 8. Retensi & pembersihan draft `uploading` kedaluwarsa (> 24 jam) — hanya untuk service_role
CREATE OR REPLACE FUNCTION public.cleanup_stale_uploading_reports()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_deleted INTEGER;
BEGIN
  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (txid_current(), 'report_state_mutation')
  ON CONFLICT DO NOTHING;

  DELETE FROM public.report_capture_metadata
  WHERE publication_state = 'uploading'
    AND created_at < NOW() - INTERVAL '24 hours';
  GET DIAGNOSTICS v_deleted = ROW_COUNT;

  DELETE FROM private.rpc_context
  WHERE tx_id = txid_current() AND scope = 'report_state_mutation';
  RETURN v_deleted;
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_stale_uploading_reports() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_stale_uploading_reports() TO service_role;
