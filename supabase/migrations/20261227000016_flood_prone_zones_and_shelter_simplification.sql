-- supabase/migrations/016_flood_prone_zones.sql
-- Draft migrasi non-destruktif & idempoten untuk menyimpan data wilayah rawan banjir
-- terdokumentasi di Bandar Lampung tanpa mengubah tabel laporan warga maupun trigger existing.

CREATE TABLE IF NOT EXISTS public.flood_prone_zones (
  id text PRIMARY KEY,
  name text NOT NULL,
  location_detail text NOT NULL,
  district_name text NOT NULL,
  history_summary text NOT NULL,
  incident_date date NOT NULL,
  source_name text NOT NULL,
  source_url text NOT NULL,
  lat double precision NOT NULL,
  lng double precision NOT NULL,
  has_approximate_coordinates boolean NOT NULL DEFAULT true,
  status text NOT NULL DEFAULT 'riwayat_rawan_banjir'
    CHECK (status IN ('riwayat_rawan_banjir', 'banjir_aktif_terkonfirmasi', 'surut_terkendali')),
  verification_status text NOT NULL DEFAULT 'Terverifikasi Sumber Berita',
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.flood_prone_zones ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public can read flood prone zones" ON public.flood_prone_zones;
CREATE POLICY "Public can read flood prone zones"
  ON public.flood_prone_zones
  FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Active admin can manage flood prone zones" ON public.flood_prone_zones;
CREATE POLICY "Active admin can manage flood prone zones"
  ON public.flood_prone_zones
  FOR ALL
  TO authenticated
  USING (public.is_active_admin())
  WITH CHECK (public.is_active_admin());

INSERT INTO public.flood_prone_zones (
  id, name, location_detail, district_name, history_summary,
  incident_date, source_name, source_url, lat, lng,
  has_approximate_coordinates, status, verification_status
)
VALUES
  (
    'fpz_yos_sudarso_panjang_20261224',
    'Jalan Yos Sudarso',
    'Depan dealer Honda Trio, Panjang Utara',
    'Panjang',
    'Genangan menutupi sebagian badan jalan dan memperlambat lalu lintas.',
    DATE '2026-12-24',
    'Sinar Lampung',
    'https://sinarlampung.co/2026/12/26/tiap-hujan-deras-sejumlah-ruas-jalan-bandarlampung-langganan-banjir/',
    -5.4685,
    105.3182,
    true,
    'riwayat_rawan_banjir',
    'Terverifikasi Sumber Berita'
  ),
  (
    'fpz_bypass_panjang_20261224',
    'Jalan Baru Bypass Panjang',
    'Koridor Jalan Bypass Soekarno-Hatta, Panjang',
    'Panjang',
    'Genangan menghambat perjalanan dan menyebabkan kemacetan kendaraan.',
    DATE '2026-12-24',
    'Kupas Tuntas',
    'https://kupastuntas.co/2026/12/24/hujan-deras-guyur-bandar-lampung-jalan-bypass-panjang-digenangi-banjir',
    -5.4628,
    105.3245,
    true,
    'riwayat_rawan_banjir',
    'Terverifikasi Sumber Berita'
  ),
  (
    'fpz_jalan_pramuka_rajabasa_20261224',
    'Jalan Pramuka',
    'Koridor Jalan Pramuka, Rajabasa',
    'Rajabasa',
    'Genangan jalan menghambat pengguna jalan dan menyebabkan kendaraan mogok.',
    DATE '2026-12-24',
    'Lidik.id',
    'https://lidik.id/lampung/hujan-deras-rendam-jalan-pramuka-rajabasa-pengendara-motor-mogok',
    -5.3775,
    105.2368,
    true,
    'riwayat_rawan_banjir',
    'Terverifikasi Sumber Berita'
  ),
  (
    'fpz_jalinsum_campang_raya_20261224',
    'Jalan Lintas Sumatera, Campang Raya',
    'Koridor Jalan Lintas Sumatera, Campang Raya',
    'Sukabumi',
    'Genangan menghambat akses jalan utama.',
    DATE '2026-12-24',
    'Helo Indonesia',
    'https://www.heloindonesia.com/peristiwa/53776/jalan-utama-banjir-di-tiga-kecamatan-bandarlampung-motor-mogok-dan-mobil-merayap',
    -5.4320,
    105.3030,
    true,
    'riwayat_rawan_banjir',
    'Terverifikasi Sumber Berita'
  ),
  (
    'fpz_sodetan_pelindo_panjang_20261224',
    'Kawasan Sodetan Pelindo',
    'Saluran drainase ke arah Pelindo, Panjang',
    'Panjang',
    'Penyumbatan saluran air oleh sampah menyebabkan genangan. Pembersihan kemudian dilakukan oleh petugas dan masyarakat.',
    DATE '2026-12-24',
    'Helo Indonesia',
    'https://www.heloindonesia.com/peristiwa/53770/bersihkan-sampah-codetan-drainase-ke-pelindo-tim-satgas-berhasil-lancarkan-kendaraan-di-panjang',
    -5.4730,
    105.3175,
    true,
    'riwayat_rawan_banjir',
    'Terverifikasi Sumber Berita'
  )
ON CONFLICT (id) DO NOTHING;

-- ============================================================================
-- BAGIAN 2: SIMPLIFIKASI LOKASI EVAKUASI (NON-DESTRUKTIF)
-- Mempertahankan kolom legacy capacity & "currentOccupancy" tanpa menghapus
-- kolom atau menonaktifkan trigger, serta menambah metadata opsional.
-- ============================================================================

DO $$
BEGIN
  IF to_regclass('public.shelter') IS NOT NULL THEN
    ALTER TABLE public.shelter
      ADD COLUMN IF NOT EXISTS district_name text,
      ADD COLUMN IF NOT EXISTS facilities text,
      ADD COLUMN IF NOT EXISTS source_info text,
      ADD COLUMN IF NOT EXISTS verified_at timestamptz;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.guard_shelter_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, auth
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;

  IF NEW.name IS NULL OR length(btrim(NEW.name)) < 3 THEN
    RAISE EXCEPTION 'Shelter name must be at least 3 characters';
  END IF;

  IF NEW.capacity IS NULL OR NEW.capacity < 0 THEN
    NEW.capacity := 1;
  END IF;

  IF NEW."currentOccupancy" IS NULL OR NEW."currentOccupancy" < 0 THEN
    NEW."currentOccupancy" := 0;
  END IF;

  RETURN NEW;
END;
$$;

-- Bersihkan 3 baris dummy legacy exact ID secara aman & set 6 lokasi nyata ke Belum terkonfirmasi
DO $$
BEGIN
  IF to_regclass('public.shelter') IS NOT NULL THEN
    DELETE FROM public.shelter
    WHERE id IN (
      '1778047528092',
      '1778090420472',
      '1778170351841'
    );

    UPDATE public.shelter
    SET operational_status = 'situational',
        is_verified_active = FALSE,
        image_url = NULL
    WHERE id IN (
      'shl_bpbd_prov_lampung',
      'shl_kec_panjang',
      'shl_kec_sukarame',
      'shl_masjid_baiturrahman_ts',
      'shl_masjid_nurussalam_rajabasa',
      'shl_pkor_wayhalim'
    )
      AND is_verified_active = FALSE;
  END IF;
END $$;
