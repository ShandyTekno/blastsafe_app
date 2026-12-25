-- ============================================================================
-- BlastSafe 2.0 - Post-Migration Cloud Verification (Read-Only)
-- Jalankan setelah 001..006 selesai untuk memverifikasi schema, RLS, RPC,
-- Storage policies, penguncian `admins`, dan keutuhan data existing.
-- ============================================================================

WITH
admins_lock AS (
  SELECT jsonb_build_object(
    'admins_rls_enabled', (SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'admins'),
    'admins_client_grants', COALESCE((
      SELECT jsonb_agg(grantee || ':' || privilege_type ORDER BY grantee, privilege_type)
      FROM information_schema.role_table_grants
      WHERE table_schema = 'public' AND table_name = 'admins' AND grantee IN ('anon', 'authenticated', 'PUBLIC')
    ), '[]'::jsonb),
    'anon_can_select_admins', has_table_privilege('anon', 'public.admins', 'SELECT'),
    'auth_can_select_admins', has_table_privilege('authenticated', 'public.admins', 'SELECT')
  ) AS data
),
legacy_policies_remaining AS (
  SELECT COALESCE(jsonb_agg(schemaname || '.' || tablename || ':' || policyname), '[]'::jsonb) AS data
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
  ))
),
rls_tables AS (
  SELECT jsonb_agg(
    jsonb_build_object('table', c.relname, 'rls_enabled', c.relrowsecurity)
    ORDER BY c.relname
  ) AS data
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind = 'r'
),
rpc_check AS (
  SELECT COALESCE(jsonb_agg(p.proname ORDER BY p.proname), '[]'::jsonb) AS data
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN (
      'is_active_admin',
      'is_verified_active_citizen',
      'is_public_report',
      'get_public_reports',
      'get_report_interaction_counts',
      'get_public_comments',
      'finalize_report_upload',
      'ai_apply_assessment',
      'admin_moderate_report',
      'admin_get_moderation_queue',
      'admin_get_moderation_history',
      'admin_update_district_status',
      'admin_list_users',
      'admin_send_broadcast'
    )
),
migration_history AS (
  SELECT COALESCE(jsonb_agg(version || ':' || COALESCE(name, '') ORDER BY version), '[]'::jsonb) AS data
  FROM supabase_migrations.schema_migrations
  WHERE version LIKE '20261225%'
),
data_counts AS (
  SELECT jsonb_build_object(
    'districts', (SELECT COUNT(*) FROM public.districts),
    'district_statuses', (SELECT COUNT(*) FROM public.district_statuses),
    'shelter', (SELECT COUNT(*) FROM public.shelter),
    'laporan', (SELECT COUNT(*) FROM public.laporan),
    'notifikasi', (SELECT COUNT(*) FROM public.notifikasi),
    'app_status', (SELECT COUNT(*) FROM public.app_status),
    'report_media_private_bucket', (SELECT public FROM storage.buckets WHERE id = 'report_media_private')
  ) AS data
)
SELECT
  (SELECT data FROM admins_lock) AS admins_lock,
  (SELECT data FROM legacy_policies_remaining) AS legacy_policies_remaining_should_be_empty,
  (SELECT data FROM rls_tables) AS rls_tables,
  (SELECT data FROM rpc_check) AS rpcs_present,
  (SELECT data FROM migration_history) AS migration_history,
  (SELECT data FROM data_counts) AS data_counts;
