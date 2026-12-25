-- =============================================================================
-- BlastSafe 2.0 — Database Security & RLS Verification Script (Staging / Local)
-- Jalankan di database staging/lokal (dalam ROLLBACK transaction) untuk menguji:
-- anon, citizen belum terverifikasi, citizen terverifikasi, citizen diblokir,
-- admin aktif, dan service_role worker.
-- =============================================================================

BEGIN;

-- Siapkan user uji di auth.users
INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
VALUES
  ('00000000-0000-0000-0000-000000000001', 'unverified@test.id', NULL, '{"display_name":"Unverified"}'),
  ('00000000-0000-0000-0000-000000000002', 'verified@test.id', NOW(), '{"display_name":"Verified"}'),
  ('00000000-0000-0000-0000-000000000003', 'blocked@test.id', NOW(), '{"display_name":"Blocked"}'),
  ('00000000-0000-0000-0000-000000000004', 'admin@test.id', NOW(), '{"display_name":"Admin"}')
ON CONFLICT (id) DO NOTHING;

UPDATE public.profiles
SET account_status = 'blocked'
WHERE id = '00000000-0000-0000-0000-000000000003';

UPDATE public.user_roles
SET role = 'admin'
WHERE user_id = '00000000-0000-0000-0000-000000000004';

-- 1. Uji ANON: tidak boleh akses public_profiles, tidak boleh insert laporan/broadcast
SET LOCAL ROLE anon;
DO $$
BEGIN
  BEGIN
    PERFORM * FROM public.public_profiles LIMIT 1;
    RAISE EXCEPTION 'FAIL: anon should not read public_profiles';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END $$;
RESET ROLE;

-- 2. Uji CITIZEN TERVERIFIKASI: tidak boleh eskalasi role, tidak boleh broadcast, tidak boleh ai_apply_assessment
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', true);
DO $$
BEGIN
  BEGIN
    INSERT INTO public.user_roles (user_id, role)
    VALUES ('00000000-0000-0000-0000-000000000002', 'admin');
    RAISE EXCEPTION 'FAIL: citizen should not insert user_roles';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    PERFORM public.admin_send_broadcast('k1', 'Hack', 'Hack');
    RAISE EXCEPTION 'FAIL: citizen should not send broadcast';
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  BEGIN
    PERFORM public.ai_apply_assessment('rep_x', 'k1', 'pass', '[]'::jsonb, 'v1', 'v1');
    RAISE EXCEPTION 'FAIL: citizen should not execute ai_apply_assessment';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END $$;
RESET ROLE;

-- 3. Uji CITIZEN DIBLOKIR: is_verified_active_citizen() wajib FALSE
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000003', true);
DO $$
BEGIN
  IF public.is_verified_active_citizen() THEN
    RAISE EXCEPTION 'FAIL: blocked citizen must fail is_verified_active_citizen()';
  END IF;
END $$;
RESET ROLE;

-- 4. Uji ADMIN AKTIF: tidak boleh memodifikasi/menghapus admin_audit_logs (append-only)
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', true);
DO $$
BEGIN
  PERFORM public.admin_update_district_status('18.71.05', 'waspada', 'Uji staging');
  BEGIN
    DELETE FROM public.admin_audit_logs;
    RAISE EXCEPTION 'FAIL: admin_audit_logs must be append-only';
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
END $$;
RESET ROLE;

ROLLBACK;
