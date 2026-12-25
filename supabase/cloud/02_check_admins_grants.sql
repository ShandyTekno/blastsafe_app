-- ============================================================================
-- BlastSafe 2.0 - Read-Only Metadata Check: Grants pada Tabel Legacy `admins`
-- HANYA membaca metadata hak akses (`information_schema.role_table_grants`),
-- TIDAK membaca baris data maupun kolom password.
-- ============================================================================

SELECT
  grantee,
  privilege_type,
  is_grantable
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name = 'admins'
ORDER BY grantee, privilege_type;
