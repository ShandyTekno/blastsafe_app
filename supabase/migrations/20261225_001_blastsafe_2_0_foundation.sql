-- =============================================================================
-- BlastSafe 2.0 — Additive Non-Destructive Foundation Migration (DRAFT)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- Prinsip: Tidak menghapus/drop tabel v1 (app_status, shelter, laporan, notifikasi, admins).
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

-- 2. Status Banjir Resmi per Kecamatan (Hanya Admin berwenang yang dapat mengubah)
CREATE TABLE IF NOT EXISTS public.district_statuses (
  district_id TEXT PRIMARY KEY REFERENCES public.districts(id) ON DELETE CASCADE,
  level TEXT NOT NULL DEFAULT 'unknown'
    CHECK (level IN ('aman', 'waspada', 'siaga', 'bahaya', 'unknown')),
  note TEXT NOT NULL DEFAULT '',
  updated_by UUID,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.district_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  district_id TEXT NOT NULL REFERENCES public.districts(id) ON DELETE CASCADE,
  previous_level TEXT NOT NULL,
  new_level TEXT NOT NULL,
  reason TEXT NOT NULL,
  actor_id UUID NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Profil Pengguna & Role Server (Terhubung ke Supabase auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name TEXT NOT NULL,
  username TEXT NOT NULL,
  avatar_url TEXT,
  bio TEXT DEFAULT '',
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
  granted_by UUID,
  granted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. CCTV Publik (Dikelola Admin)
CREATE TABLE IF NOT EXISTS public.cctv_cameras (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  district_id TEXT REFERENCES public.districts(id),
  name TEXT NOT NULL,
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

-- 5. Interaksi Forum & Moderasi (Additive terhadap laporan publik)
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
  body TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'removed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.abuse_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  target_type TEXT NOT NULL CHECK (target_type IN ('report', 'comment')),
  target_id TEXT NOT NULL,
  reason TEXT NOT NULL,
  state TEXT NOT NULL DEFAULT 'open' CHECK (state IN ('open', 'resolved', 'dismissed')),
  reviewer_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6. AI Assessments & Audit Moderasi (Terpisah dari tabel laporan utama)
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
  actor_id UUID NOT NULL,
  action TEXT NOT NULL,
  target_type TEXT NOT NULL,
  target_id TEXT NOT NULL,
  reason TEXT,
  before_state JSONB,
  after_state JSONB,
  request_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Aktifkan RLS untuk semua tabel baru (policy detail dilengkapi pada Fase 2–6)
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

-- Policy baca publik dasar untuk data publik (non-destruktif)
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
