-- =============================================================================
-- BlastSafe v1 — Legacy Compatibility Baseline Schema (UNTUK STAGING SAJA)
-- Digunakan pada proyek Supabase staging terpisah untuk menguji kompatibilitas
-- migrasi 001–006 terhadap struktur tabel & data BlastSafe v1 existing.
-- JANGAN dijalankan di database produksi.
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.app_status (
  id INTEGER PRIMARY KEY,
  status TEXT NOT NULL DEFAULT 'aman',
  message TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.app_status (id, status, message)
VALUES (1, 'aman', 'Kondisi awal terpantau normal (legacy v1)')
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.shelter (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  address TEXT NOT NULL DEFAULT '-',
  capacity INTEGER NOT NULL DEFAULT 100,
  "currentOccupancy" INTEGER NOT NULL DEFAULT 0,
  type TEXT NOT NULL DEFAULT 'Gedung',
  lat DOUBLE PRECISION NOT NULL DEFAULT -5.4294,
  lng DOUBLE PRECISION NOT NULL DEFAULT 105.2619,
  image_url TEXT,
  phone TEXT NOT NULL DEFAULT '-',
  distance DOUBLE PRECISION NOT NULL DEFAULT 0.0
);

INSERT INTO public.shelter (id, name, address, capacity, "currentOccupancy", type, lat, lng, phone)
VALUES
  ('shl_v1_1', 'GOR Saburai Bandar Lampung', 'Jl. Sriwijaya No. 1, Enggal', 250, 35, 'GOR', -5.4240, 105.2623, '0721-111222'),
  ('shl_v1_2', 'Posko Pengungsian Kosong (Uji Hapus)', 'Jl. Pramuka No. 10, Rajabasa', 80, 0, 'Posko', -5.3627, 105.2371, '0721-333444')
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.laporan (
  id TEXT PRIMARY KEY,
  description TEXT NOT NULL,
  location TEXT NOT NULL,
  time TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  "reporterName" TEXT NOT NULL DEFAULT 'Anonim',
  "isVerified" BOOLEAN NOT NULL DEFAULT FALSE,
  "imagePath" TEXT
);

INSERT INTO public.laporan (id, description, location, "reporterName", "isVerified")
VALUES
  ('lap_v1_1', 'Genangan setinggi mata kaki pasca hujan sore (data legacy v1)', 'Enggal, Bandar Lampung', 'Warga Legacy', TRUE)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.notifikasi (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  time TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  priority TEXT NOT NULL DEFAULT 'normal',
  "isRead" BOOLEAN NOT NULL DEFAULT FALSE
);

INSERT INTO public.notifikasi (id, title, message, priority, "isRead")
VALUES
  ('notif_v1_1', 'Info Cuaca Awal', 'Pantau prakiraan cuaca resmi BMKG sebelum beraktivitas.', 'normal', FALSE)
ON CONFLICT (id) DO NOTHING;
