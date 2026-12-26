# BlastSafe 2.0 - Single-Transaction Corrective Migration 010 Runner
# Menjalankan 20261226000010_map_24h_lifecycle_and_avatars.sql dalam SATU transaksi
# (--single-transaction, ON_ERROR_STOP=1) tanpa mengulang migrasi 001..009.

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

  Write-Host "1/2 Menjalankan migrasi korektif 010 dalam 1 transaksi..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000010_map_24h_lifecycle_and_avatars.sql

  if ($LASTEXITCODE -ne 0) {
    throw "Migrasi korektif 010 gagal (exit=$LASTEXITCODE). Transaksi telah di-rollback."
  }

  Write-Host "2/2 Verifikasi fungsi, index, dan migration history 010..."
  $verifySql = @"
SELECT p.proname, p.proconfig
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN ('get_public_reports', 'get_active_map_reports', 'admin_get_moderation_queue');

SELECT indexname
FROM pg_indexes
WHERE schemaname = 'public'
  AND indexname = 'idx_report_capture_published_created_at';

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

  Write-Host "SELESAI: Migrasi korektif 010 dan verifikasi Cloud berhasil."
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
