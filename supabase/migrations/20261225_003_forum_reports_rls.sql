-- =============================================================================
-- BlastSafe 2.0 — Phase 4 Forum, Private Media & Report Capture Metadata (HARDENED)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- 1. Metadata Pengambilan Kamera & GPS (Privat sebelum dipublikasikan)
CREATE TABLE IF NOT EXISTS public.report_capture_metadata (
  report_id TEXT PRIMARY KEY,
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
  rejection_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_report_capture_state_time
  ON public.report_capture_metadata (publication_state, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_report_capture_author
  ON public.report_capture_metadata (author_id, created_at DESC);

ALTER TABLE public.report_capture_metadata ENABLE ROW LEVEL SECURITY;

-- 2. Trigger anti-manipulasi: Client tidak boleh mengatur publication_source / official_verification
CREATE OR REPLACE FUNCTION public.guard_report_state_transitions()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- Paksa nilai awal aman dari server
    IF current_user NOT IN ('postgres', 'supabase_admin', 'service_role') THEN
      NEW.publication_state := 'uploading';
      NEW.publication_source := 'none';
      NEW.official_verification := 'unverified';
      NEW.rejection_reason := NULL;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    -- Hanya service_role atau RPC terverifikasi (pg_trigger_depth / session) yang boleh ubah state moderasi
    IF current_user NOT IN ('postgres', 'supabase_admin', 'service_role') THEN
      RAISE EXCEPTION 'Direct updates to report_capture_metadata moderation fields are forbidden; use RPC';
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

-- 3. RPC Finalisasi Upload (tidak bisa dilewati, hanya oleh pemilik aktif terverifikasi)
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

  -- Pastikan file media benar-benar ada di bucket privat milik pemilik
  IF NOT EXISTS (
    SELECT 1 FROM storage.objects o
    WHERE o.bucket_id = 'report_media_private'
      AND o.name = p_media_object_key
      AND (storage.foldername(o.name))[1] = auth.uid()::text
  ) THEN
    RAISE EXCEPTION 'Media object % not found in private storage for owner', p_media_object_key;
  END IF;

  UPDATE public.report_capture_metadata
  SET publication_state = 'pending_validation',
      media_object_key = p_media_object_key,
      updated_at = NOW()
  WHERE report_id = p_report_id;

  RETURN 'pending_validation';
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_report_upload(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_report_upload(TEXT, TEXT) TO authenticated, service_role;

-- 4. RLS Policies untuk `report_capture_metadata`
DO $$
BEGIN
  DROP POLICY IF EXISTS "Owner or admin read capture metadata" ON public.report_capture_metadata;
  CREATE POLICY "Owner or admin read capture metadata"
    ON public.report_capture_metadata FOR SELECT
    USING (
      auth.uid() = author_id
      OR public.is_active_admin()
      OR publication_state = 'published'
    );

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
END $$;

-- 5. Private Storage Bucket & Media Access Policy (tidak mengekspos pending/rejected/removed)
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
        OR EXISTS (
          SELECT 1
          FROM public.report_capture_metadata r
          WHERE r.media_object_key = storage.objects.name
            AND r.publication_state = 'published'
        )
      )
    );
END $$;

-- 6. Retensi & pembersihan draft `uploading` kedaluwarsa (> 24 jam) — hanya untuk service_role
CREATE OR REPLACE FUNCTION public.cleanup_stale_uploading_reports()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_deleted INTEGER;
BEGIN
  DELETE FROM public.report_capture_metadata
  WHERE publication_state = 'uploading'
    AND created_at < NOW() - INTERVAL '24 hours';
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  RETURN v_deleted;
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_stale_uploading_reports() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_stale_uploading_reports() TO service_role;
