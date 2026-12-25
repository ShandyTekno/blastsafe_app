# BlastSafe 2.0 - Single-Transaction Corrective Migration 007 Runner
# Menjalankan HANYA 20261226000007_legacy_report_moderation_and_bmkg_adm4.sql
# tanpa mengulang 001..006 atau backup Storage.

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

  Write-Host "1/2 Menjalankan migrasi korektif 007 dalam 1 transaksi..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000007_legacy_report_moderation_and_bmkg_adm4.sql

  if ($LASTEXITCODE -ne 0) {
    throw "Migrasi korektif 007 gagal dengan exit code $LASTEXITCODE. Transaksi telah di-rollback."
  }

  Write-Host "2/2 Verifikasi hasil migrasi 007 (districts ADM4, trigger guard laporan, & history)..."
  $verifySql = @"
SELECT COUNT(*) AS legacy_laporan_count,
       COUNT(*) FILTER (WHERE COALESCE(is_removed, FALSE) = FALSE) AS active_legacy_laporan
FROM public.laporan;
SELECT COUNT(*) AS verified_adm4_districts
FROM public.districts
WHERE is_adm4_verified = TRUE AND bmkg_adm4_code IS NOT NULL;
SELECT tgname FROM pg_trigger
WHERE tgrelid = 'public.laporan'::regclass AND NOT tgisinternal;
SELECT version, name FROM supabase_migrations.schema_migrations
WHERE version = '20261226000007';
"@

  $verifySql | docker run --rm -i `
    -e PGPASSWORD `
    $image `
    psql "$conn" -v ON_ERROR_STOP=1

  if ($LASTEXITCODE -ne 0) {
    throw "Verifikasi pasca-migrasi 007 gagal dengan exit code $LASTEXITCODE."
  }

  Write-Host "SELESAI: Migrasi korektif 007 dan verifikasi Cloud berhasil."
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
