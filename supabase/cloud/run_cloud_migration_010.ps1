# BlastSafe 2.0 - Single-Transaction Corrective Migration 010 Runner
# Menjalankan 20261226000010_map_24h_lifecycle_and_avatars.sql
# + 02d_pre_commit_assertions_010.sql dalam SATU proses psql (--single-transaction),
# rollback otomatis jika ada assertion yang gagal, tanpa mengulang 001..009.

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

  Write-Host "1/2 Menjalankan migrasi korektif 010 + pre-commit security assertions dalam 1 transaksi..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000010_map_24h_lifecycle_and_avatars.sql `
    -f /work/cloud/02d_pre_commit_assertions_010.sql

  if ($LASTEXITCODE -ne 0) {
    throw "Migrasi korektif 010 atau assertion gagal (exit=$LASTEXITCODE). Transaksi telah di-rollback."
  }

  Write-Host "2/2 Verifikasi pasca-migrasi 010 (fungsi, index kanonik, constraint CCTV, & history)..."
  $verifySql = @"
SELECT p.proname, p.prosecdef, p.proconfig
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN (
    'guard_report_state_transitions',
    'get_public_reports',
    'get_active_map_reports',
    'admin_get_moderation_queue',
    'consume_routing_quota'
  )
ORDER BY p.proname;

SELECT indexname
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename = 'report_capture_metadata'
ORDER BY indexname;

SELECT conname, pg_get_constraintdef(oid) AS def
FROM pg_constraint
WHERE conrelid = 'public.cctv_cameras'::regclass
  AND conname = 'cctv_cameras_health_status_check';

SELECT version, name
FROM supabase_migrations.schema_migrations
WHERE version = '20261226000010';
"@

  $verifySql | docker run --rm -i `
    -e PGPASSWORD `
    $image `
    psql "$conn" -v ON_ERROR_STOP=1

  if ($LASTEXITCODE -ne 0) {
    throw "Verifikasi pasca-migrasi 010 gagal dengan exit code $LASTEXITCODE."
  }

  Write-Host "SELESAI: Migrasi korektif 010, pre-commit assertions, dan verifikasi Cloud berhasil."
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
