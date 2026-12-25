-- ============================================================================
-- BlastSafe 2.0 - Pre-Commit Integrity & Security Assertions
-- Dijalankan DI DALAM --single-transaction sebelum COMMIT.
-- Jika salah satu assertion gagal, RAISE EXCEPTION akan membatalkan seluruh
-- migrasi 001..006 secara atomik.
-- ============================================================================

DO $$
DECLARE
  v_admins_rls BOOLEAN;
  v_admins_grants INTEGER;
  v_legacy_policies INTEGER;
  v_missing_or_no_rls TEXT;
  v_private_bucket BOOLEAN;
  v_shelter_cnt INTEGER;
  v_laporan_cnt INTEGER;
  v_notif_cnt INTEGER;
  v_app_status_cnt INTEGER;
  v_district_cnt INTEGER;
  v_missing_rpcs TEXT;
  v_anon_meta_cnt INTEGER;
  v_anon_audit_cnt INTEGER;
  v_anon_admins_blocked BOOLEAN := FALSE;
BEGIN
  -- 1. Pastikan public.admins terkunci penuh (RLS aktif & 0 effective privilege untuk PUBLIC/anon/authenticated)
  IF to_regclass('public.admins') IS NOT NULL THEN
    SELECT c.relrowsecurity INTO v_admins_rls
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'admins';

    IF NOT COALESCE(v_admins_rls, FALSE) THEN
      RAISE EXCEPTION 'ASSERTION FAILED: public.admins RLS must be enabled';
    END IF;

    SELECT COUNT(*) INTO v_admins_grants
    FROM information_schema.role_table_grants
    WHERE table_schema = 'public'
      AND table_name = 'admins'
      AND grantee IN ('anon', 'authenticated', 'PUBLIC');

    IF v_admins_grants > 0
       OR has_table_privilege('public', 'public.admins', 'SELECT')
       OR has_table_privilege('anon', 'public.admins', 'SELECT')
       OR has_table_privilege('authenticated', 'public.admins', 'SELECT')
       OR has_table_privilege('public', 'public.admins', 'INSERT')
       OR has_table_privilege('anon', 'public.admins', 'INSERT')
       OR has_table_privilege('authenticated', 'public.admins', 'INSERT') THEN
      RAISE EXCEPTION 'ASSERTION FAILED: public.admins still exposes effective privileges to PUBLIC/anon/authenticated';
    END IF;
  END IF;

  -- 2. Pastikan seluruh 19 policy legacy permisif (5 tabel + 14 storage) sudah dihapus
  SELECT COUNT(*) INTO v_legacy_policies
  FROM pg_policies
  WHERE (schemaname = 'public' AND policyname IN (
    'Public Access App Status',
    'Akses Publik Laporan',
    'Akses Publik Notifikasi',
    'Akses Publik Shelter',
    'Public read shelters'
  ))
  OR (schemaname = 'storage' AND policyname IN (
    'Bebas Upload Gambar roh02_0',
    'Bebas Upload Gambar roh02_1',
    'Upload Gambar Laporan 12d74jw_0',
    'Upload Gambar Laporan 12d74jw_1',
    'Upload Gambar Laporan 12d74jw_2',
    'Upload Gambar Laporan 12d74jw_3',
    'Upload Gambar Report 12d74jw_0',
    'Upload Gambar Report 12d74jw_1',
    'Upload Gambar Report 12d74jw_2',
    'Upload Gambar Report 12d74jw_3',
    'Upload Video Laporan 18gmx0s_0',
    'Upload Video Laporan 18gmx0s_1',
    'Upload Video Laporan 18gmx0s_2',
    'Upload Video Laporan 18gmx0s_3'
  ));

  IF v_legacy_policies > 0 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: % permissive legacy policies still exist', v_legacy_policies;
  END IF;

  -- 3. Deteksi tabel yang HILANG maupun yang RLS-nya nonaktif (LEFT JOIN agar tabel hilang terdeteksi)
  SELECT string_agg(
    t.tbl || CASE WHEN c.oid IS NULL THEN ' (MISSING)' ELSE ' (RLS OFF)' END,
    ', '
  ) INTO v_missing_or_no_rls
  FROM unnest(ARRAY[
    'admins', 'app_status', 'laporan', 'notifikasi', 'shelter',
    'districts', 'district_statuses', 'district_status_history',
    'profiles', 'user_roles', 'report_capture_metadata',
    'report_likes', 'report_comments', 'report_bookmarks', 'abuse_reports',
    'ai_assessments', 'moderation_actions', 'admin_audit_logs',
    'cctv_cameras', 'notifications', 'user_notification_states',
    'user_notification_preferences', 'user_device_tokens', 'broadcast_campaigns'
  ]) AS t(tbl)
  LEFT JOIN pg_namespace n ON n.nspname = 'public'
  LEFT JOIN pg_class c ON c.relnamespace = n.oid AND c.relname = t.tbl AND c.relkind = 'r'
  WHERE c.oid IS NULL OR c.relrowsecurity = FALSE;

  IF v_missing_or_no_rls IS NOT NULL THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Missing tables or RLS disabled: %', v_missing_or_no_rls;
  END IF;

  -- 4. Pastikan bucket report_media_private bersifat privat
  SELECT public INTO v_private_bucket
  FROM storage.buckets
  WHERE id = 'report_media_private';

  IF v_private_bucket IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'ASSERTION FAILED: report_media_private bucket must exist and be private (public=false)';
  END IF;

  -- 5. Pastikan data existing tidak hilang & master 20 kecamatan lengkap
  SELECT COUNT(*) INTO v_shelter_cnt FROM public.shelter;
  SELECT COUNT(*) INTO v_laporan_cnt FROM public.laporan;
  SELECT COUNT(*) INTO v_notif_cnt FROM public.notifikasi;
  SELECT COUNT(*) INTO v_app_status_cnt FROM public.app_status;
  SELECT COUNT(*) INTO v_district_cnt FROM public.districts;

  IF v_shelter_cnt < 3 OR v_laporan_cnt < 3 OR v_notif_cnt < 5 OR v_app_status_cnt < 1 OR v_district_cnt <> 20 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Unexpected row counts (shelter=%, laporan=%, notifikasi=%, app_status=%, districts=%)',
      v_shelter_cnt, v_laporan_cnt, v_notif_cnt, v_app_status_cnt, v_district_cnt;
  END IF;

  -- 6. Pastikan fungsi keamanan & RPC utama tersedia + hak EXECUTE terbatas sesuai role
  SELECT string_agg(f.fn, ', ') INTO v_missing_rpcs
  FROM unnest(ARRAY[
    'is_active_admin', 'is_verified_active_citizen', 'is_public_report',
    'get_public_reports', 'get_report_interaction_counts', 'get_public_comments',
    'finalize_report_upload', 'ai_apply_assessment', 'admin_moderate_report',
    'admin_get_moderation_queue', 'admin_get_moderation_history',
    'admin_update_district_status', 'admin_list_users', 'admin_send_broadcast'
  ]) AS f(fn)
  WHERE NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = f.fn
  );

  IF v_missing_rpcs IS NOT NULL THEN
    RAISE EXCEPTION 'ASSERTION FAILED: Missing required functions/RPCs: %', v_missing_rpcs;
  END IF;

  IF has_function_privilege('anon', 'public.ai_apply_assessment(text,text,text,jsonb,text,text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.ai_apply_assessment(text,text,text,jsonb,text,text)', 'EXECUTE')
     OR has_function_privilege('public', 'public.ai_apply_assessment(text,text,text,jsonb,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: ai_apply_assessment must only be executable by service_role';
  END IF;

  IF has_function_privilege('anon', 'public.admin_moderate_report(text,text,text,text)', 'EXECUTE')
     OR has_function_privilege('public', 'public.admin_moderate_report(text,text,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'ASSERTION FAILED: admin_moderate_report must not be executable by anon/PUBLIC';
  END IF;

  -- 7. Simulasi akses nyata sebagai role `anon` (validasi RLS & REVOKE sebelum COMMIT)
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM 1 FROM public.admins LIMIT 1;
  EXCEPTION
    WHEN insufficient_privilege THEN
      v_anon_admins_blocked := TRUE;
  END;

  IF NOT v_anon_admins_blocked THEN
    RESET ROLE;
    RAISE EXCEPTION 'ASSERTION FAILED: anon was able to query public.admins';
  END IF;

  SELECT COUNT(*) INTO v_anon_meta_cnt FROM public.report_capture_metadata;
  SELECT COUNT(*) INTO v_anon_audit_cnt FROM public.admin_audit_logs;
  RESET ROLE;

  IF v_anon_meta_cnt <> 0 OR v_anon_audit_cnt <> 0 THEN
    RAISE EXCEPTION 'ASSERTION FAILED: anon read private rows (meta=%, audit=%)', v_anon_meta_cnt, v_anon_audit_cnt;
  END IF;

  -- 8. Catat riwayat migrasi dengan timestamp 14-digit unik agar dikenali Supabase CLI
  CREATE SCHEMA IF NOT EXISTS supabase_migrations;
  CREATE TABLE IF NOT EXISTS supabase_migrations.schema_migrations (
    version text PRIMARY KEY,
    statements text[],
    name text
  );
  INSERT INTO supabase_migrations.schema_migrations (version, name)
  VALUES
    ('20261225000001', 'blastsafe_2_0_foundation'),
    ('20261225000002', 'auth_profile_rls'),
    ('20261225000003', 'forum_reports_rls'),
    ('20261225000004', 'ai_moderation_audit'),
    ('20261225000005', 'admin_management_rls'),
    ('20261225000006', 'notifications_fcm_broadcast')
  ON CONFLICT (version) DO NOTHING;

  RAISE NOTICE 'ALL PRE-COMMIT INTEGRITY, ROLE ACCESS & SECURITY ASSERTIONS PASSED.';
END $$;
