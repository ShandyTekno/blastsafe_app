# BlastSafe 2.0 - Single-Transaction Corrective Migration 011 Runner
# Menjalankan 20261226000011_username_availability_and_google_avatar.sql
# + 02e_pre_commit_assertions_011.sql dalam SATU transaksi (--single-transaction, ON_ERROR_STOP=1).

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

  Write-Host "1/2 Menjalankan migrasi korektif 011 + pre-commit assertions dalam 1 transaksi..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000011_username_availability_and_google_avatar.sql `
    -f /work/cloud/02e_pre_commit_assertions_011.sql

  if ($LASTEXITCODE -ne 0) {
    throw "Migrasi korektif 011 atau assertion gagal (exit=$LASTEXITCODE). Transaksi telah di-rollback."
  }

  Write-Host "2/2 Verifikasi kolom, fungsi & migration history 011..."
  $verifySql = @"
SELECT column_name, data_type, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'profiles'
  AND column_name = 'suppress_google_avatar';

SELECT p.proname, p.prosecdef, p.proconfig
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname = 'check_username_availability';

SELECT version, name
FROM supabase_migrations.schema_migrations
WHERE version = '20261226000011';
"@

  $verifySql | docker run --rm -i `
    -e PGPASSWORD `
    $image `
    psql "$conn" -v ON_ERROR_STOP=1

  if ($LASTEXITCODE -ne 0) {
    throw "Verifikasi pasca-migrasi 011 gagal dengan exit code $LASTEXITCODE."
  }

  Write-Host "SELESAI: Migrasi korektif 011, pre-commit assertions, dan verifikasi Cloud berhasil."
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
