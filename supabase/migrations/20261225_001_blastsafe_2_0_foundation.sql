-- =============================================================================
-- BlastSafe 2.0 — Phase 1 Foundation & Legacy Compatibility Migration (HARDENED)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- Prinsip: Additive & non-destruktif terhadap tabel v1 (app_status, shelter, laporan, notifikasi, admins).
-- =============================================================================

-- 1. Master Kecamatan (Bandar Lampung)
CREATE TABLE IF NOT EXISTS public.districts (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  city TEXT NOT NULL DEFAULT 'Bandar Lampung',
  bmkg_adm4_code TEXT,
  center_lat DOUBLE PRECISION,
  center_lng DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Seed awal 20 kecamatan Bandar Lampung agar foreign key selalu valid (non-destruktif)
INSERT INTO public.districts (id, name, bmkg_adm4_code, center_lat, center_lng)
VALUES
  ('18.71.01', 'Kedaton', '18.71.01.1001', -5.3832, 105.2587),
  ('18.71.02', 'Sukarame', '18.71.02.1001', -5.3806, 105.2932),
  ('18.71.03', 'Tanjung Karang Barat', '18.71.03.1001', -5.4098, 105.2356),
  ('18.71.04', 'Panjang', '18.71.04.1001', -5.4685, 105.3189),
  ('18.71.05', 'Tanjung Karang Pusat', '18.71.05.1001', -5.4173, 105.2580),
  ('18.71.06', 'Tanjung Karang Timur', '18.71.06.1001', -5.4169, 105.2740),
  ('18.71.07', 'Teluk Betung Barat', '18.71.07.1001', -5.4519, 105.2314),
  ('18.71.08', 'Teluk Betung Selatan', '18.71.08.1001', -5.4480, 105.2638),
  ('18.71.09', 'Teluk Betung Utara', '18.71.09.1001', -5.4357, 105.2602),
  ('18.71.10', 'Rajabasa', '18.71.10.1001', -5.3627, 105.2371),
  ('18.71.11', 'Tanjung Senang', '18.71.11.1001', -5.3662, 105.2804),
  ('18.71.12', 'Sukabumi', '18.71.12.1001', -5.4046, 105.3113),
  ('18.71.13', 'Kemiling', '18.71.13.1001', -5.3941, 105.2130),
  ('18.71.14', 'Labuhan Ratu', '18.71.14.1001', -5.3746, 105.2547),
  ('18.71.15', 'Way Halim', '18.71.15.1001', -5.3895, 105.2745),
  ('18.71.16', 'Langkapura', '18.71.16.1001', -5.3937, 105.2289),
  ('18.71.17', 'Enggal', '18.71.17.1001', -5.4240, 105.2623),
  ('18.71.18', 'Kedamaian', '18.71.18.1001', -5.4150, 105.2856),
  ('18.71.19', 'Teluk Betung Timur', '18.71.19.1001', -5.4651, 105.2518),
  ('18.71.20', 'Bumi Waras', '18.71.20.1001', -5.4437, 105.2797)
ON CONFLICT (id) DO NOTHING;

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

-- Backfill baris status awal untuk seluruh kecamatan agar tidak orphan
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

-- 5. Validasi Skema Legacy `shelter` & `laporan` (Additive, tanpa drop data)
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
  END IF;

  IF to_regclass('public.laporan') IS NOT NULL THEN
    ALTER TABLE public.laporan
      ADD COLUMN IF NOT EXISTS district_id TEXT REFERENCES public.districts(id);
    ALTER TABLE public.laporan
      ADD COLUMN IF NOT EXISTS author_id UUID REFERENCES auth.users(id);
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

-- Jadikan admin_audit_logs bersifat append-only (anti-tampering)
CREATE OR REPLACE FUNCTION public.prevent_audit_log_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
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
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'districts' AND policyname = 'Public read districts'
  ) THEN
    CREATE POLICY "Public read districts" ON public.districts FOR SELECT USING (true);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'district_statuses' AND policyname = 'Public read district statuses'
  ) THEN
    CREATE POLICY "Public read district statuses" ON public.district_statuses FOR SELECT USING (true);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'cctv_cameras' AND policyname = 'Public read active cctv'
  ) THEN
    CREATE POLICY "Public read active cctv" ON public.cctv_cameras FOR SELECT USING (is_active = true);
  END IF;
END $$;
