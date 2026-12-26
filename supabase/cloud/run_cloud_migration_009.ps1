# BlastSafe 2.0 - Single-Transaction Corrective Migration 009 Runner
# Menjalankan 20261226000009_profiles_insert_policy_and_cctv_fix.sql
# + 02c_pre_commit_assertions_009.sql dalam SATU proses psql (--single-transaction),
# tanpa mengulang 001..008.

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$supabaseDir = Join-Path $repoRoot "supabase"
$conn = "host=aws-1-ap-southeast-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.coniuymxbmntkzwxdfez sslmode=require"
$image = "public.ecr.aws/supabase/postgres:17.6.1.113"

$securePass = $null
$bstr = [IntPtr]::Zero
$plainPass = $null

try {
  $securePass = Read-Host -Prompt "Masukkan Database Password blastsafe-app" -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePass)
  $plainPass = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
  $env:PGPASSWORD = $plainPass

  Write-Host "1/2 Menjalankan migrasi korektif 009 + security assertions dalam 1 transaksi..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000009_profiles_insert_policy_and_cctv_fix.sql `
    -f /work/cloud/02c_pre_commit_assertions_009.sql

  if ($LASTEXITCODE -ne 0) {
    throw "Migrasi korektif 009 atau assertion gagal (exit=$LASTEXITCODE). Transaksi telah di-rollback."
  }

  Write-Host "2/2 Verifikasi policy INSERT profiles, fungsi, & migration history..."
  $verifySql = @"
SELECT policyname, cmd, roles, with_check
FROM pg_policies
WHERE schemaname = 'public' AND tablename = 'profiles'
ORDER BY cmd, policyname;

SELECT p.proname, p.proconfig
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN ('guard_profile_internal_fields', 'get_public_comments');

SELECT version, name
FROM supabase_migrations.schema_migrations
WHERE version = '20261226000009';
"@

  $verifySql | docker run --rm -i `
    -e PGPASSWORD `
    $image `
    psql "$conn" -v ON_ERROR_STOP=1

  if ($LASTEXITCODE -ne 0) {
    throw "Verifikasi pasca-migrasi 009 gagal dengan exit code $LASTEXITCODE."
  }

  Write-Host "SELESAI: Migrasi korektif 009, pre-commit assertions, dan verifikasi Cloud berhasil."
}
finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  if ($bstr -ne [IntPtr]::Zero) {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
  }
  $plainPass = $null
  $securePass = $null
  [System.GC]::Collect()
}
