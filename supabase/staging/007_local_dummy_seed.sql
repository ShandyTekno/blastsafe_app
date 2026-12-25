-- =============================================================================
-- BlastSafe 2.0 — Local Testing Dummy Seed (Fase 8C.1)
-- HANYA untuk Supabase Local. Tidak mengandung data pribadi produksi.
-- =============================================================================

-- 1. Status Banjir Kecamatan (beragam level + sebagian dibiarkan 'unknown')
UPDATE public.district_statuses
SET level = 'bahaya',
    note = 'Ketinggian air 80 cm di beberapa ruas jalan utama; harap mengungsi ke shelter terdekat.',
    updated_by_name = 'Admin BPBD Lokal',
    updated_at = NOW()
WHERE district_id = '18.71.07'; -- Teluk Betung Selatan

UPDATE public.district_statuses
SET level = 'siaga',
    note = 'Debit air sungai meningkat signifikan pasca hujan deras 2 jam terakhir.',
    updated_by_name = 'Admin BPBD Lokal',
    updated_at = NOW()
WHERE district_id = '18.71.06'; -- Tanjung Karang Pusat

UPDATE public.district_statuses
SET level = 'waspada',
    note = 'Genangan 20–30 cm di titik drainase rendah; pantau perkembangan cuaca BMKG.',
    updated_by_name = 'Admin BPBD Lokal',
    updated_at = NOW()
WHERE district_id = '18.71.15'; -- Way Halim

UPDATE public.district_statuses
SET level = 'aman',
    note = 'Kondisi terpantau aman dan lalu lintas normal.',
    updated_by_name = 'Admin BPBD Lokal',
    updated_at = NOW()
WHERE district_id = '18.71.01'; -- Kedaton

-- 2. Shelter Dummy (Tersedia, Hampir Penuh, Penuh, & Kosong)
INSERT INTO public.shelter (id, name, address, capacity, "currentOccupancy", type, lat, lng, phone)
VALUES
  ('shl_local_1', 'GOR Saburai Bandar Lampung', 'Jl. Sriwijaya No. 1, Enggal', 250, 90, 'GOR', -5.4240, 105.2623, '0721-111222'),
  ('shl_local_2', 'Aula Masjid Al-Furqon', 'Jl. Diponegoro No. 147, Teluk Betung Utara', 120, 105, 'Tempat Ibadah', -5.4357, 105.2602, '0721-222333'),
  ('shl_local_3', 'Balai Kelurahan Way Halim', 'Jl. Kimaja, Way Halim', 80, 80, 'Balai', -5.3895, 105.2745, '0721-333444'),
  ('shl_local_4', 'Posko Cadangan Rajabasa', 'Jl. ZA Pagar Alam, Rajabasa', 100, 0, 'Posko', -5.3627, 105.2371, '0721-444555')
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    address = EXCLUDED.address,
    capacity = EXCLUDED.capacity,
    "currentOccupancy" = EXCLUDED."currentOccupancy";

-- 3. CCTV Publik Dummy (Portal Resmi & Offline)
INSERT INTO public.cctv_cameras (id, district_id, name, address, description, lat, lng, official_portal_url, provider_name, stream_type, is_active, health_status)
VALUES
  ('11111111-1111-1111-1111-111111111101', '18.71.06', 'Simpang Adipura Tugu', 'Jl. Jenderal Sudirman, Tanjung Karang Pusat', 'Pantauan simpang utama pusat kota', -5.4220, 105.2582, 'https://bandarlampungkota.go.id', 'Diskominfo Bandar Lampung', 'external', TRUE, 'unsupported'),
  ('11111111-1111-1111-1111-111111111102', '18.71.07', 'Bundaran Lungsir', 'Jl. Diponegoro, Teluk Betung Selatan', 'Pantauan akses pesisir & drainase', -5.4422, 105.2621, 'https://bandarlampungkota.go.id', 'Diskominfo Bandar Lampung', 'external', TRUE, 'offline'),
  ('11111111-1111-1111-1111-111111111103', '18.71.15', 'Simpang PKOR Way Halim', 'Jl. Sultan Agung, Way Halim', 'Kamera dalam pemeliharaan', -5.3881, 105.2762, NULL, 'Dishub Provinsi Lampung', 'external', FALSE, 'inactive')
ON CONFLICT (id) DO NOTHING;

-- 4. Pengumuman Publik Dummy
INSERT INTO public.notifications (id, title, body, category, priority, is_public_broadcast, recipient_user_id, target_all_users, target_district_ids, deep_link_type, dedupe_key)
VALUES
  ('notif_local_1', 'Peringatan Siaga Banjir Wilayah Pesisir', 'Warga Teluk Betung Selatan & Panjang diimbau memantau ketinggian air dan menyiapkan tas siaga bencana.', 'peringatan', 'darurat', TRUE, NULL, TRUE, '{}', 'district', 'local_seed_1'),
  ('notif_local_2', 'Info Prakiraan Hujan Lebat Sore Ini', 'BMKG memprakirakan hujan dengan intensitas sedang-lebat di sebagian wilayah Bandar Lampung.', 'peringatan', 'penting', TRUE, NULL, TRUE, '{}', 'announcement', 'local_seed_2')
ON CONFLICT (id) DO NOTHING;
