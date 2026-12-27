-- =============================================================================
-- BlastSafe 2.0 — Pre-commit Security & Functional Assertions untuk Migrasi 016
-- Menguji flood_prone_zones (5 titik 24 Des 2026 + RLS) & simplifikasi shelter.
-- Seluruh fixture uji di-rollback otomatis dalam subtransaction sebelum COMMIT.
-- =============================================================================

DO $$
DECLARE
  v_admin_uid UUID := gen_random_uuid();
  v_citizen_uid UUID := gen_random_uuid();
  v_zone_count INTEGER;
  v_col_count INTEGER;
  v_test_shl_id TEXT := 'shl_fix16_' || replace(gen_random_uuid()::TEXT, '-', '');
  v_blocked BOOLEAN := FALSE;
BEGIN
  -- 1. Verifikasi 5 data nyata wilayah rawan banjir tanggal 2026-12-24
  SELECT COUNT(*)
  INTO v_zone_count
  FROM public.flood_prone_zones
  WHERE incident_date = DATE '2026-12-24'
    AND id IN (
      'fpz_yos_sudarso_panjang_20261224',
      'fpz_bypass_panjang_20261224',
      'fpz_jalan_pramuka_rajabasa_20261224',
      'fpz_jalinsum_campang_raya_20261224',
      'fpz_sodetan_pelindo_panjang_20261224'
    );

  IF v_zone_count <> 5 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Expected 5 flood_prone_zones rows for 2026-12-24, got %', v_zone_count;
  END IF;

  -- 2. Verifikasi kolom tambahan non-destruktif pada public.shelter (jika tabel ada)
  IF to_regclass('public.shelter') IS NOT NULL THEN
    SELECT COUNT(*)
    INTO v_col_count
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'shelter'
      AND column_name IN ('district_name', 'facilities', 'source_info', 'verified_at', 'capacity', 'currentOccupancy');

    IF v_col_count < 6 THEN
      RAISE EXCEPTION 'ASSERTION FAILED: public.shelter missing expected columns (found %)', v_col_count;
    END IF;
  END IF;

  -- 3. Uji RLS & fungsional dalam subtransaction yang di-rollback
  BEGIN
    INSERT INTO auth.users (id, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    VALUES
      (v_admin_uid, 'adm_fix16_' || v_admin_uid || '@example.test', 'x', now(), '{"provider":"email"}'::jsonb, '{"role":"admin"}'::jsonb, now(), now()),
      (v_citizen_uid, 'cit_fix16_' || v_citizen_uid || '@example.test', 'x', now(), '{"provider":"email"}'::jsonb, '{"role":"warga"}'::jsonb, now(), now());

    INSERT INTO public.user_roles (user_id, role)
    VALUES (v_admin_uid, 'admin'), (v_citizen_uid, 'citizen')
    ON CONFLICT (user_id) DO UPDATE SET role = EXCLUDED.role;

    -- Citizen tidak boleh memodifikasi flood_prone_zones
    PERFORM set_config('request.jwt.claim.sub', v_citizen_uid::TEXT, true);
    PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
    SET LOCAL ROLE authenticated;

    BEGIN
      INSERT INTO public.flood_prone_zones (
        id, name, location_detail, district_name, history_summary,
        incident_date, source_name, source_url, lat, lng
      ) VALUES (
        'fpz_unauth_test', 'Test', 'Test', 'Panjang', 'Test',
        DATE '2026-12-24', 'Test', 'https://example.com', -5.4, 105.3
      );
      v_blocked := FALSE;
    EXCEPTION WHEN insufficient_privilege THEN
      v_blocked := TRUE;
    END;

    IF NOT v_blocked THEN
      RAISE EXCEPTION 'ASSERTION FAILED: Citizen must NOT be allowed to insert flood_prone_zones';
    END IF;

    RESET ROLE;

    -- Uji guard_shelter_integrity() tanpa kapasitas fiktif
    IF to_regclass('public.shelter') IS NOT NULL THEN
      INSERT INTO public.shelter (
        id, name, address, type, lat, lng, operational_status, is_verified_active,
        district_name, facilities, source_info
      ) VALUES (
        v_test_shl_id, 'Posko Uji 016', 'Jl. Uji 016 Bandar Lampung', 'Gedung',
        -5.42, 105.26, 'situational', FALSE, 'Panjang', ARRAY['Mushola', 'Toilet']::TEXT[], 'BPBD'
      );

      UPDATE public.shelter
      SET operational_status = 'inactive', facilities = ARRAY['Mushola']::TEXT[]
      WHERE id = v_test_shl_id;

      DELETE FROM public.shelter WHERE id = v_test_shl_id;
    END IF;

    RAISE EXCEPTION '__ROLLBACK_TEST_FIXTURES__';
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLERRM <> '__ROLLBACK_TEST_FIXTURES__' THEN
        RAISE;
      END IF;
  END;
END $$;
