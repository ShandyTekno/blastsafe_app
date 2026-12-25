-- ============================================================================
-- BlastSafe 2.0 - Comprehensive Single-Result Read-Only Cloud Audit
-- Project: blastsafe-app (coniuymxbmntkzwxdfez)
-- Jalankan di Supabase SQL Editor (1 query tunggal -> 1 baris hasil lengkap)
-- TIDAK mengubah data atau skema apa pun.
-- ============================================================================

WITH
public_tables AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'table_name', c.relname,
      'rls_enabled', c.relrowsecurity,
      'rls_forced', c.relforcerowsecurity,
      'estimated_rows', c.reltuples::bigint
    ) ORDER BY c.relname
  ) AS data
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind = 'r'
),
public_columns AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'table_name', table_name,
      'column_name', column_name,
      'data_type', data_type,
      'udt_name', udt_name,
      'is_nullable', is_nullable,
      'column_default', column_default
    ) ORDER BY table_name, ordinal_position
  ) AS data
  FROM information_schema.columns
  WHERE table_schema = 'public'
),
public_constraints AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'table_name', cl.relname,
      'constraint_name', con.conname,
      'constraint_type', CASE con.contype
        WHEN 'p' THEN 'PRIMARY KEY'
        WHEN 'f' THEN 'FOREIGN KEY'
        WHEN 'u' THEN 'UNIQUE'
        WHEN 'c' THEN 'CHECK'
        ELSE con.contype::text
      END,
      'definition', pg_get_constraintdef(con.oid)
    ) ORDER BY cl.relname, con.contype, con.conname
  ) AS data
  FROM pg_constraint con
  JOIN pg_class cl ON cl.oid = con.conrelid
  JOIN pg_namespace n ON n.oid = cl.relnamespace
  WHERE n.nspname = 'public'
),
public_triggers AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'table_name', c.relname,
      'trigger_name', t.tgname,
      'enabled', t.tgenabled,
      'definition', pg_get_triggerdef(t.oid)
    ) ORDER BY c.relname, t.tgname
  ) AS data
  FROM pg_trigger t
  JOIN pg_class c ON c.oid = t.tgrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname IN ('public', 'auth')
    AND NOT t.tgisinternal
    AND (n.nspname = 'public' OR c.relname = 'users')
),
public_functions AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'schema', n.nspname,
      'function_name', p.proname,
      'args', pg_get_function_identity_arguments(p.oid),
      'security_definer', p.prosecdef
    ) ORDER BY n.nspname, p.proname
  ) AS data
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
),
all_policies AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'schema', schemaname,
      'table_name', tablename,
      'policy_name', policyname,
      'cmd', cmd,
      'roles', roles,
      'qual', qual,
      'with_check', with_check
    ) ORDER BY schemaname, tablename, policyname
  ) AS data
  FROM pg_policies
  WHERE schemaname IN ('public', 'storage')
),
storage_buckets_info AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'id', id,
      'name', name,
      'public', public,
      'file_size_limit', file_size_limit,
      'allowed_mime_types', allowed_mime_types,
      'created_at', created_at
    ) ORDER BY name
  ) AS data
  FROM storage.buckets
),
storage_objects_info AS (
  SELECT jsonb_agg(
    jsonb_build_object(
      'bucket_id', bucket_id,
      'name', name,
      'owner', owner,
      'created_at', created_at,
      'size_bytes', COALESCE((metadata->>'size')::bigint, 0)
    ) ORDER BY bucket_id, name
  ) AS data
  FROM storage.objects
),
legacy_admins_check AS (
  SELECT jsonb_build_object(
    'admins_table_exists', to_regclass('public.admins') IS NOT NULL,
    'profiles_table_exists', to_regclass('public.profiles') IS NOT NULL,
    'user_roles_table_exists', to_regclass('public.user_roles') IS NOT NULL,
    'kecamatan_table_exists', to_regclass('public.kecamatan') IS NOT NULL
  ) AS data
)
SELECT
  (SELECT COALESCE(data, '[]'::jsonb) FROM public_tables) AS public_tables,
  (SELECT COALESCE(data, '[]'::jsonb) FROM public_columns) AS public_columns,
  (SELECT COALESCE(data, '[]'::jsonb) FROM public_constraints) AS public_constraints,
  (SELECT COALESCE(data, '[]'::jsonb) FROM public_triggers) AS triggers_public_and_auth_users,
  (SELECT COALESCE(data, '[]'::jsonb) FROM public_functions) AS public_functions,
  (SELECT COALESCE(data, '[]'::jsonb) FROM all_policies) AS rls_policies_public_and_storage,
  (SELECT COALESCE(data, '[]'::jsonb) FROM storage_buckets_info) AS storage_buckets,
  (SELECT COALESCE(data, '[]'::jsonb) FROM storage_objects_info) AS storage_objects,
  (SELECT data FROM legacy_admins_check) AS legacy_table_flags;
