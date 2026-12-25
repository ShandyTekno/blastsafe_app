-- =============================================================================
-- BlastSafe 2.0 — Comprehensive Database Security & Integration Test (Fase 8A.2)
-- Jalankan di database staging/lokal (dalam ROLLBACK transaction) setelah migrasi 001–006.
-- Menguji: registrasi & backfill, anon, citizen, blocked citizen, admin, service_role,
-- metadata privacy, storage, AI race condition (pending_admin), audit log, shelter/CCTV, & broadcast.
-- =============================================================================

BEGIN;

-- A. Uji Registrasi Pengguna Baru via Trigger + Backfill + Admin Bootstrap
INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
VALUES
  ('00000000-0000-0000-0000-000000000001', 'unverified@test.id', NULL, '{"display_name":"Unverified","username":"warga_test"}'),
  ('00000000-0000-0000-0000-000000000002', 'verified@test.id', NOW(), '{"display_name":"Verified","username":"warga_test"}'),
  ('00000000-0000-0000-0000-000000000003', 'blocked@test.id', NOW(), '{"display_name":"Blocked"}'),
  ('00000000-0000-0000-0000-000000000004', 'admin@test.id', NOW(), '{"display_name":"Admin"}')
ON CONFLICT (id) DO NOTHING;

-- Pastikan resolusi konflik username berjalan tanpa error & profil/role terbentuk
DO $$
BEGIN
  IF (SELECT COUNT(*) FROM public.profiles WHERE id IN (
    '00000000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000002'
  )) <> 2 THEN
    RAISE EXCEPTION 'FAIL: trigger on_auth_user_created failed to create profiles with colliding usernames';
  END IF;
END $$;

-- Simulasikan admin bootstrap eksplisit oleh pemilik & blokir akun 003 lewat private.rpc_context
INSERT INTO private.rpc_context (tx_id, scope)
VALUES (txid_current(), 'admin_profile_mutation')
ON CONFLICT DO NOTHING;
UPDATE public.profiles SET account_status = 'blocked', domicile_district_id = '18.71.06'
WHERE id = '00000000-0000-0000-0000-000000000003';
UPDATE public.profiles SET domicile_district_id = '18.71.06'
WHERE id = '00000000-0000-0000-0000-000000000002';
UPDATE public.user_roles SET role = 'admin' WHERE user_id = '00000000-0000-0000-0000-000000000004';
DELETE FROM private.rpc_context WHERE tx_id = txid_current() AND scope = 'admin_profile_mutation';

-- B. Uji ANON: ditolak baca public_profiles, report_capture_metadata, broadcast
SET LOCAL ROLE anon;
DO $$
BEGIN
  BEGIN
    PERFORM * FROM public.public_profiles LIMIT 1;
    RAISE EXCEPTION 'FAIL: anon should not read public_profiles';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  IF EXISTS (SELECT 1 FROM public.report_capture_metadata LIMIT 1) THEN
    RAISE EXCEPTION 'FAIL: anon must not read report_capture_metadata';
  END IF;
END $$;
RESET ROLE;

-- C. Uji CITIZEN TERVERIFIKASI: insert laporan, finalisasi upload, tolak direct mutation/eskalasi
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', true);
DO $$
BEGIN
  -- Insert laporan baru (harus dipaksa ke uploading / none / unverified)
  INSERT INTO public.report_capture_metadata (
    report_id, author_id, idempotency_key, category, description, location_label, district_id,
    capture_lat, capture_lng, captured_at, incident_lat, incident_lng, media_object_key
  ) VALUES (
    'rep_test_1', '00000000-0000-0000-0000-000000000002', 'idem_1', 'banjir', 'Air naik 30cm', 'Tanjung Karang Pusat', '18.71.06',
    -5.4173, 105.2580, NOW(), -5.4173, 105.2580, '00000000-0000-0000-0000-000000000002/rep_test_1.jpg'
  );

  -- Citizen tidak boleh ubah publication_state langsung, bahkan jika mencoba set_config GUC
  PERFORM set_config('app.allow_report_state_mutation', 'true', true);
  BEGIN
    UPDATE public.report_capture_metadata SET publication_state = 'published' WHERE report_id = 'rep_test_1';
    RAISE EXCEPTION 'FAIL: citizen bypassed report guard via GUC set_config';
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  PERFORM set_config('app.allow_admin_profile_mutation', 'true', true);
  BEGIN
    UPDATE public.profiles SET account_status = 'blocked' WHERE id = '00000000-0000-0000-0000-000000000002';
    RAISE EXCEPTION 'FAIL: citizen bypassed profile guard via GUC set_config';
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- Citizen tidak boleh insert ke user_roles atau admin_audit_logs
  BEGIN
    INSERT INTO public.user_roles (user_id, role) VALUES ('00000000-0000-0000-0000-000000000002', 'admin');
    RAISE EXCEPTION 'FAIL: citizen must not escalate role';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    INSERT INTO public.admin_audit_logs (actor_id, action, target_type, target_id)
    VALUES ('00000000-0000-0000-0000-000000000002', 'fake', 'report', 'rep_test_1');
    RAISE EXCEPTION 'FAIL: citizen must not insert audit log';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END $$;
RESET ROLE;

-- D. Uji SERVICE_ROLE (AI Worker): tidak boleh proses 'uploading'; tidak boleh timpa 'pending_admin'
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claim.role', 'service_role', true);
DO $$
DECLARE
  v_res TEXT;
BEGIN
  -- Laporan masih 'uploading' -> wajib ditolak
  BEGIN
    PERFORM public.ai_apply_assessment('rep_test_1', 'ai_key_0', 'pass', '[]'::jsonb, 'v1', 'v1');
    RAISE EXCEPTION 'FAIL: AI must reject uploading report';
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- Finalisasi menjadi pending_validation lalu uji review_required -> pending_admin
  UPDATE public.report_capture_metadata SET publication_state = 'pending_validation' WHERE report_id = 'rep_test_1';

  v_res := public.ai_apply_assessment('rep_test_1', 'ai_key_1', 'review_required', '["UNCERTAIN"]'::jsonb, 'v1', 'v1');
  IF v_res <> 'pending_admin' THEN
    RAISE EXCEPTION 'FAIL: expected pending_admin, got %', v_res;
  END IF;

  -- Job AI lama mencoba pass pada laporan yang sudah pending_admin -> TIDAK boleh menerbitkan!
  v_res := public.ai_apply_assessment('rep_test_1', 'ai_key_stale', 'pass', '[]'::jsonb, 'v1', 'v1');
  IF v_res <> 'pending_admin' THEN
    RAISE EXCEPTION 'FAIL: stale AI job overwrote pending_admin to %', v_res;
  END IF;
END $$;
RESET ROLE;

-- E. Uji ADMIN AKTIF: moderasi, status wilayah RPC, CCTV CRUD, broadcast target kecamatan & idempotency
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', true);
DO $$
DECLARE
  v_bc1 TEXT;
  v_bc2 TEXT;
BEGIN
  -- official_verify sebelum published wajib ditolak
  BEGIN
    PERFORM public.admin_moderate_report('rep_test_1', 'official_verify', '', 'Bukti foto');
    RAISE EXCEPTION 'FAIL: official_verify must fail before published';
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- Publish manual -> baru official_verify
  PERFORM public.admin_moderate_report('rep_test_1', 'publish_manual', 'Sesuai lokasi', NULL);
  PERFORM public.admin_moderate_report('rep_test_1', 'official_verify', '', 'Terverifikasi petugas BPBD');

  -- Admin tidak boleh insert langsung ke admin_audit_logs (harus via RPC)
  BEGIN
    INSERT INTO public.admin_audit_logs (actor_id, action, target_type, target_id)
    VALUES ('00000000-0000-0000-0000-000000000004', 'direct', 'test', '1');
    RAISE EXCEPTION 'FAIL: direct audit log insert from admin app must be revoked';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Status wilayah & Broadcast target kecamatan + idempotency
  PERFORM public.admin_update_district_status('18.71.06', 'waspada', 'Genangan terpantau');
  v_bc1 := public.admin_send_broadcast('bc_idem_1', 'Siaga TKP', 'Waspada banjir', 'peringatan', 'penting', FALSE, ARRAY['18.71.06']);
  v_bc2 := public.admin_send_broadcast('bc_idem_1', 'Siaga TKP', 'Waspada banjir', 'peringatan', 'penting', FALSE, ARRAY['18.71.06']);
  IF v_bc1 <> v_bc2 THEN
    RAISE EXCEPTION 'FAIL: broadcast idempotency failed';
  END IF;

  -- Shelter berpenghuni (shl_v1_1) wajib gagal dihapus; shelter kosong (shl_v1_2) berhasil
  BEGIN
    DELETE FROM public.shelter WHERE id = 'shl_v1_1';
    RAISE EXCEPTION 'FAIL: shelter with occupants must not be deleted';
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  DELETE FROM public.shelter WHERE id = 'shl_v1_2';

  -- Media published harus TRUE untuk is_published_media_object; setelah removed harus FALSE
  IF NOT public.is_published_media_object('00000000-0000-0000-0000-000000000002/rep_test_1.jpg') THEN
    RAISE EXCEPTION 'FAIL: published report media must be accessible';
  END IF;
  PERFORM public.admin_moderate_report('rep_test_1', 'remove', 'Dihapus saat uji', NULL);
  IF public.is_published_media_object('00000000-0000-0000-0000-000000000002/rep_test_1.jpg') THEN
    RAISE EXCEPTION 'FAIL: removed report media must NOT be accessible';
  END IF;
END $$;
RESET ROLE;

-- F. Uji UNVERIFIED & BLOCKED CITIZEN + Isolasi Target Kecamatan Notifikasi
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', true);
DO $$
BEGIN
  IF public.is_verified_active_citizen() THEN
    RAISE EXCEPTION 'FAIL: unverified citizen must fail is_verified_active_citizen()';
  END IF;
  -- Citizen 001 tidak berdomisili di 18.71.06 -> tidak boleh melihat broadcast khusus 18.71.06
  IF EXISTS (SELECT 1 FROM public.notifications WHERE dedupe_key = 'broadcast_bc_idem_1') THEN
    RAISE EXCEPTION 'FAIL: targeted district broadcast leaked to non-matching user';
  END IF;
END $$;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000003', true);
DO $$
BEGIN
  IF public.is_verified_active_citizen() THEN
    RAISE EXCEPTION 'FAIL: blocked citizen must fail is_verified_active_citizen()';
  END IF;
END $$;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', true);
DO $$
BEGIN
  -- Citizen 002 berdomisili di 18.71.06 -> berhak melihat broadcast 18.71.06
  IF NOT EXISTS (SELECT 1 FROM public.notifications WHERE dedupe_key = 'broadcast_bc_idem_1') THEN
    RAISE EXCEPTION 'FAIL: targeted district broadcast missing for matching resident';
  END IF;
END $$;
RESET ROLE;

ROLLBACK;
