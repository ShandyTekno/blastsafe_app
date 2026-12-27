$ErrorActionPreference = "Stop"

$conn = "host=aws-1-ap-southeast-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.coniuymxbmntkzwxdfez sslmode=require connect_timeout=8"
$pgImage = "public.ecr.aws/supabase/postgres:17.6.1.113"
$workDir = (Get-Location).Path

function Read-PlainSecret([string]$prompt) {
  $sec = Read-Host -Prompt $prompt -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try {
    return [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
  } finally {
    if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
  }
}

$env:PGPASSWORD = Read-PlainSecret "Masukkan Database Password blastsafe-app"

$migSql = Get-Content -Path "$workDir\supabase\migrations\20261227000015_fase_14_road_access_shelters_and_fcm.sql" -Raw -Encoding UTF8
$assertSql = Get-Content -Path "$workDir\supabase\cloud\02i_pre_commit_assertions_015.sql" -Raw -Encoding UTF8
$combined = "BEGIN;`n$migSql`n$assertSql`nINSERT INTO supabase_migrations.schema_migrations (version, name) VALUES ('20261227000015', 'fase_14_road_access_shelters_and_fcm') ON CONFLICT (version) DO NOTHING;`nCOMMIT;"

Write-Host "1/2 Menjalankan Migrasi 015 + pre-commit assertions dalam 1 transaksi..."
$combined | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -v ON_ERROR_STOP=1
if ($LASTEXITCODE -ne 0) {
  throw "TRANSAKSI DIBATALKAN (exit=$LASTEXITCODE): Migrasi 015 atau pre-commit assertion gagal."
}

Write-Host "2/2 Verifikasi migration history 015..."
"SELECT version, name FROM supabase_migrations.schema_migrations WHERE version = '20261227000015';" |
  docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -v ON_ERROR_STOP=1
