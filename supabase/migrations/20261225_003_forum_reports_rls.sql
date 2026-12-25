-- =============================================================================
-- BlastSafe 2.0 — Phase 4 Forum, Private Media & Report Capture Metadata (DRAFT)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- 1. Metadata Pengambilan Kamera & GPS (Privat untuk Pelapor & Admin)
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
  capture_accuracy_m DOUBLE PRECISION NOT NULL DEFAULT 0,
  captured_at TIMESTAMPTZ NOT NULL,
  incident_lat DOUBLE PRECISION NOT NULL CHECK (incident_lat BETWEEN -90 AND 90),
  incident_lng DOUBLE PRECISION NOT NULL CHECK (incident_lng BETWEEN -180 AND 180),
  is_pin_adjusted BOOLEAN NOT NULL DEFAULT FALSE,
  publication_state TEXT NOT NULL DEFAULT 'pending_validation' CHECK (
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
  media_object_key TEXT NOT NULL,
  rejection_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.report_capture_metadata ENABLE ROW LEVEL SECURITY;

-- Policy: hanya pemilik atau admin aktif yang boleh membaca metadata privat
-- Warga publik hanya boleh melihat laporan yang sudah `published`.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'report_capture_metadata'
      AND policyname = 'Owner or admin read capture metadata'
  ) THEN
    CREATE POLICY "Owner or admin read capture metadata"
      ON public.report_capture_metadata FOR SELECT
      USING (auth.uid() = author_id OR public.is_active_admin());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'report_capture_metadata'
      AND policyname = 'Verified citizen insert capture metadata'
  ) THEN
    CREATE POLICY "Verified citizen insert capture metadata"
      ON public.report_capture_metadata FOR INSERT
      WITH CHECK (
        auth.uid() = author_id
        AND public.is_verified_active_citizen()
        AND publication_state IN ('uploading', 'pending_validation')
      );
  END IF;
END $$;

-- 2. Private Storage Bucket untuk dokumentasi sebelum publikasi disetujui
INSERT INTO storage.buckets (id, name, public)
VALUES ('report_media_private', 'report_media_private', FALSE)
ON CONFLICT (id) DO NOTHING;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname = 'Verified citizens upload own private report media'
  ) THEN
    CREATE POLICY "Verified citizens upload own private report media"
      ON storage.objects FOR INSERT
      WITH CHECK (
        bucket_id = 'report_media_private'
        AND auth.uid()::text = (storage.foldername(name))[1]
        AND public.is_verified_active_citizen()
      );
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname = 'Owner or admin read private report media'
  ) THEN
    CREATE POLICY "Owner or admin read private report media"
      ON storage.objects FOR SELECT
      USING (
        bucket_id = 'report_media_private'
        AND (
          auth.uid()::text = (storage.foldername(name))[1]
          OR public.is_active_admin()
        )
      );
  END IF;
END $$;
