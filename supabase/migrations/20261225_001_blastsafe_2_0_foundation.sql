-- =============================================================================
-- BlastSafe 2.0 — Phase 1 Foundation & Legacy Compatibility Migration (Fase 8A.2)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- Prinsip: Additive & non-destruktif terhadap tabel v1 (app_status, shelter, laporan, notifikasi, admins).
-- =============================================================================

-- Schema internal privat untuk konteks RPC terotorisasi (tidak dapat diakses/dipalsukan oleh anon/authenticated)
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.rpc_context (
  tx_id BIGINT NOT NULL,
  scope TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (tx_id, scope)
);

REVOKE ALL ON TABLE private.rpc_context FROM PUBLIC, anon, authenticated;

-- 1. Master Kecamatan (20 Kecamatan Kota Bandar Lampung sesuai Kode Wilayah Kemendagri 18.71)
-- Catatan: bmkg_adm4_code & koordinat pusat dibiarkan NULL sampai diverifikasi per kelurahan resmi BMKG.
CREATE TABLE IF NOT EXISTS public.districts (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  city TEXT NOT NULL DEFAULT 'Bandar Lampung',
  bmkg_adm4_code TEXT,
  is_adm4_verified BOOLEAN NOT NULL DEFAULT FALSE,
  center_lat DOUBLE PRECISION,
  center_lng DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.districts
  ADD COLUMN IF NOT EXISTS is_adm4_verified BOOLEAN NOT NULL DEFAULT FALSE;

-- Sinkronkan nama & kode Kemendagri resmi 20 kecamatan Bandar Lampung
INSERT INTO public.districts (id, name, bmkg_adm4_code, is_adm4_verified, center_lat, center_lng)
VALUES
  ('18.71.01', 'Kedaton', NULL, FALSE, NULL, NULL),
  ('18.71.02', 'Sukarame', NULL, FALSE, NULL, NULL),
  ('18.71.03', 'Tanjung Karang Barat', NULL, FALSE, NULL, NULL),
  ('18.71.04', 'Panjang', NULL, FALSE, NULL, NULL),
  ('18.71.05', 'Tanjung Karang Timur', NULL, FALSE, NULL, NULL),
  ('18.71.06', 'Tanjung Karang Pusat', NULL, FALSE, NULL, NULL),
  ('18.71.07', 'Teluk Betung Selatan', NULL, FALSE, NULL, NULL),
  ('18.71.08', 'Teluk Betung Barat', NULL, FALSE, NULL, NULL),
  ('18.71.09', 'Teluk Betung Utara', NULL, FALSE, NULL, NULL),
  ('18.71.10', 'Rajabasa', NULL, FALSE, NULL, NULL),
  ('18.71.11', 'Tanjung Senang', NULL, FALSE, NULL, NULL),
  ('18.71.12', 'Sukabumi', NULL, FALSE, NULL, NULL),
  ('18.71.13', 'Kemiling', NULL, FALSE, NULL, NULL),
  ('18.71.14', 'Labuhan Ratu', NULL, FALSE, NULL, NULL),
  ('18.71.15', 'Way Halim', NULL, FALSE, NULL, NULL),
  ('18.71.16', 'Langkapura', NULL, FALSE, NULL, NULL),
  ('18.71.17', 'Enggal', NULL, FALSE, NULL, NULL),
  ('18.71.18', 'Kedamaian', NULL, FALSE, NULL, NULL),
  ('18.71.19', 'Teluk Betung Timur', NULL, FALSE, NULL, NULL),
  ('18.71.20', 'Bumi Waras', NULL, FALSE, NULL, NULL)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    bmkg_adm4_code = CASE
      WHEN public.districts.is_adm4_verified THEN public.districts.bmkg_adm4_code
      ELSE NULL
    END;

-- 2. Status Banjir Resmi per Kecamatan
CREATE TABLE IF NOT EXISTS public.district_statuses (
  district_id TEXT PRIMARY KEY REFERENCES public.districts(id) ON DELETE CASCADE,
  level TEXT NOT NULL DEFAULT 'unknown'
    CHECK (level IN ('aman', 'waspada', 'siaga', 'bahaya', 'unknown')),
  note TEXT NOT NULL DEFAULT '',
  updated_by UUID REFERENCES auth.users(id),
  updated_by_name TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.district_statuses (district_id, level, note)
SELECT id, 'unknown', 'Belum ada informasi status terbaru.'
FROM public.districts
ON CONFLICT (district_id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.district_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  district_id TEXT NOT NULL REFERENCES public.districts(id) ON DELETE CASCADE,
  previous_level TEXT NOT NULL CHECK (previous_level IN ('aman', 'waspada', 'siaga', 'bahaya', 'unknown')),
  new_level TEXT NOT NULL CHECK (new_level IN ('aman', 'waspada', 'siaga', 'bahaya', 'unknown')),
  reason TEXT NOT NULL CHECK (LENGTH(TRIM(reason)) > 0),
  actor_id UUID NOT NULL REFERENCES auth.users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_district_status_history_district_time
  ON public.district_status_history (district_id, created_at DESC);

-- 3. Profil Pengguna & Role Server (Terhubung ke Supabase auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name TEXT NOT NULL CHECK (LENGTH(TRIM(display_name)) >= 2),
  username TEXT NOT NULL CHECK (LENGTH(TRIM(username)) >= 3),
  avatar_url TEXT,
  bio TEXT NOT NULL DEFAULT '',
  domicile_district_id TEXT REFERENCES public.districts(id),
  account_status TEXT NOT NULL DEFAULT 'active'
    CHECK (account_status IN ('active', 'blocked')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_username_lower
  ON public.profiles (LOWER(username));

CREATE TABLE IF NOT EXISTS public.user_roles (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'citizen' CHECK (role IN ('citizen', 'admin')),
  granted_by UUID REFERENCES auth.users(id),
  granted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. CCTV Publik (Dikelola Admin)
CREATE TABLE IF NOT EXISTS public.cctv_cameras (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  district_id TEXT REFERENCES public.districts(id),
  name TEXT NOT NULL CHECK (LENGTH(TRIM(name)) >= 3),
  address TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '',
  lat DOUBLE PRECISION NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng DOUBLE PRECISION NOT NULL CHECK (lng BETWEEN -180 AND 180),
  stream_url TEXT,
  official_portal_url TEXT,
  provider_name TEXT NOT NULL DEFAULT '',
  stream_type TEXT NOT NULL DEFAULT 'external'
    CHECK (stream_type IN ('hls', 'mjpeg', 'external')),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  health_status TEXT NOT NULL DEFAULT 'offline'
    CHECK (health_status IN ('live', 'snapshot', 'offline', 'error', 'unsupported', 'inactive')),
  last_checked_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_cctv_cameras_district_active
  ON public.cctv_cameras (district_id, is_active);

-- 5. Validasi Skema Legacy `shelter`, `laporan`, & `app_status` (Non-destruktif)
DO $$
BEGIN
  IF to_regclass('public.shelter') IS NOT NULL THEN
    ALTER TABLE public.shelter
      ADD COLUMN IF NOT EXISTS district_id TEXT REFERENCES public.districts(id);

    IF NOT EXISTS (
      SELECT 1 FROM pg_constraint WHERE conname = 'chk_shelter_capacity_valid'
    ) THEN
      ALTER TABLE public.shelter
        ADD CONSTRAINT chk_shelter_capacity_valid
        CHECK (capacity > 0 AND "currentOccupancy" >= 0 AND "currentOccupancy" <= capacity) NOT VALID;
    END IF;
    ALTER TABLE public.shelter ENABLE ROW LEVEL SECURITY;
  END IF;

  IF to_regclass('public.laporan') IS NOT NULL THEN
    ALTER TABLE public.laporan
      ADD COLUMN IF NOT EXISTS district_id TEXT REFERENCES public.districts(id);
    ALTER TABLE public.laporan
      ADD COLUMN IF NOT EXISTS author_id UUID REFERENCES auth.users(id);
    ALTER TABLE public.laporan ENABLE ROW LEVEL SECURITY;
  END IF;

  IF to_regclass('public.app_status') IS NOT NULL THEN
    ALTER TABLE public.app_status ENABLE ROW LEVEL SECURITY;
  END IF;

  -- Kunci tabel legacy `admins` (username/password plaintext) dari seluruh akses client
  IF to_regclass('public.admins') IS NOT NULL THEN
    ALTER TABLE public.admins ENABLE ROW LEVEL SECURITY;
    REVOKE ALL ON TABLE public.admins FROM PUBLIC, anon, authenticated;
  END IF;
END $$;

-- 6. Interaksi Forum & Moderasi
CREATE TABLE IF NOT EXISTS public.report_likes (
  report_id TEXT NOT NULL,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (report_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.report_bookmarks (
  report_id TEXT NOT NULL,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (report_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.report_comments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id TEXT NOT NULL,
  author_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  parent_id UUID REFERENCES public.report_comments(id) ON DELETE CASCADE,
  body TEXT NOT NULL CHECK (LENGTH(TRIM(body)) > 0),
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'removed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_report_comments_report_time
  ON public.report_comments (report_id, created_at ASC);

CREATE TABLE IF NOT EXISTS public.abuse_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  target_type TEXT NOT NULL CHECK (target_type IN ('report', 'comment')),
  target_id TEXT NOT NULL,
  reason TEXT NOT NULL CHECK (LENGTH(TRIM(reason)) > 0),
  state TEXT NOT NULL DEFAULT 'open' CHECK (state IN ('open', 'resolved', 'dismissed')),
  reviewer_id UUID REFERENCES auth.users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. AI Assessments & Audit Log Append-Only
CREATE TABLE IF NOT EXISTS public.ai_assessments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id TEXT NOT NULL,
  idempotency_key TEXT NOT NULL UNIQUE,
  outcome TEXT NOT NULL CHECK (outcome IN ('pass', 'review_required', 'error', 'timeout')),
  reason_codes JSONB NOT NULL DEFAULT '[]'::jsonb,
  model_version TEXT,
  policy_version TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.admin_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id UUID NOT NULL REFERENCES auth.users(id),
  action TEXT NOT NULL,
  target_type TEXT NOT NULL,
  target_id TEXT NOT NULL,
  reason TEXT,
  before_state JSONB,
  after_state JSONB,
  request_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_admin_audit_logs_time
  ON public.admin_audit_logs (created_at DESC);

CREATE OR REPLACE FUNCTION public.prevent_audit_log_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  RAISE EXCEPTION 'admin_audit_logs is append-only and cannot be modified or deleted';
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_audit_log_mutation ON public.admin_audit_logs;
CREATE TRIGGER trg_prevent_audit_log_mutation
  BEFORE UPDATE OR DELETE ON public.admin_audit_logs
  FOR EACH ROW EXECUTE FUNCTION public.prevent_audit_log_mutation();

-- Aktifkan RLS untuk seluruh tabel baru
ALTER TABLE public.districts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.district_statuses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.district_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cctv_cameras ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.report_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.report_bookmarks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.report_comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.abuse_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ai_assessments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_audit_logs ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  DROP POLICY IF EXISTS "Public read districts" ON public.districts;
  CREATE POLICY "Public read districts" ON public.districts FOR SELECT USING (true);

  DROP POLICY IF EXISTS "Public read district statuses" ON public.district_statuses;
  CREATE POLICY "Public read district statuses" ON public.district_statuses FOR SELECT USING (true);

  DROP POLICY IF EXISTS "Public read active cctv" ON public.cctv_cameras;
  CREATE POLICY "Public read active cctv" ON public.cctv_cameras FOR SELECT USING (is_active = true);
END $$;
