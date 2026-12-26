$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$supabaseDir = Join-Path $repoRoot "supabase"
$conn = "host=aws-1-ap-southeast-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.coniuymxbmntkzwxdfez sslmode=require connect_timeout=8"
$image = "public.ecr.aws/supabase/postgres:17.6.1.113"

$securePass = $null
$bstr = [IntPtr]::Zero

try {
  $securePass = Read-Host -Prompt "Masukkan Database Password blastsafe-app" -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePass)
  $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)

  Write-Host "1/2 Menjalankan migrasi 014 + pre-commit assertions dalam 1 transaksi..."
  docker run --rm --pull never `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" -w `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000014_delete_account_and_admin_mfa.sql `
    -f /work/cloud/02h_pre_commit_assertions_014.sql

  if ($LASTEXITCODE -ne 0) {
    throw "TRANSAKSI DIBATALKAN (exit=$LASTEXITCODE): Migrasi 014 atau pre-commit assertion gagal."
  }

  Write-Host "2/2 Mencatat riwayat migrasi 014..."
  docker run --rm --pull never `
    -e PGPASSWORD `
    $image `
    psql "$conn" -w -v ON_ERROR_STOP=1 -c "INSERT INTO supabase_migrations.schema_migrations (version, name) VALUES ('20261226000014', 'delete_account_and_admin_mfa') ON CONFLICT (version) DO NOTHING;"

  Write-Host "SUKSES: Migrasi 014 diterapkan dan terverifikasi."
} finally {
  $env:PGPASSWORD = $null
  if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}
