# BlastSafe 2.0 - Single-Transaction Corrective Migration 013 Runner
# Menjalankan 20261226000013_durable_ai_outbox_and_auto_publish.sql
# + 02g_pre_commit_assertions_013.sql dalam SATU transaksi (--single-transaction, ON_ERROR_STOP=1).

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$supabaseDir = Join-Path $repoRoot "supabase"
$conn = "host=aws-1-ap-southeast-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.coniuymxbmntkzwxdfez sslmode=require connect_timeout=8"
$image = "public.ecr.aws/supabase/postgres:17.6.1.113"

$securePass = $null
$bstr = [IntPtr]::Zero
$plainPass = $null

try {
  $securePass = Read-Host -Prompt "Masukkan Database Password blastsafe-app" -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePass)
  $plainPass = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
  $env:PGPASSWORD = $plainPass

  Write-Host "1/2 Menjalankan migrasi 013 + pre-commit assertions dalam 1 transaksi..."
  docker run --rm --pull never --entrypoint psql `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    "$conn" `
    -w `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000013_durable_ai_outbox_and_auto_publish.sql `
    -f /work/cloud/02g_pre_commit_assertions_013.sql

  if ($LASTEXITCODE -ne 0) {
    throw "TRANSAKSI DIBATALKAN (exit=$LASTEXITCODE): Migrasi 013 atau assertion gagal. Seluruh perubahan telah di-rollback."
  }

  Write-Host "2/2 Verifikasi pasca-commit fungsi & migration history 013..."
  $verifySql = @"
SELECT p.proname, p.prosecdef, p.proconfig
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN (
    'finalize_report_upload',
    'ai_claim_outbox_batch',
    'ai_complete_outbox_job',
    'ai_record_recommendation'
  );

SELECT version, name
FROM supabase_migrations.schema_migrations
WHERE version = '20261226000013';
"@

  $verifySql | docker run --rm --pull never --entrypoint psql -i `
    -e PGPASSWORD `
    $image `
    "$conn" -w -v ON_ERROR_STOP=1

  if ($LASTEXITCODE -ne 0) {
    throw "VERIFIKASI PASCA-COMMIT GAGAL (exit=$LASTEXITCODE)."
  }

  Write-Host "SUKSES: Migrasi 013 berhasil diterapkan dan diverifikasi." -ForegroundColor Green
}
finally {
  $env:PGPASSWORD = $null
  $plainPass = $null
  if ($bstr -ne [IntPtr]::Zero) {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
  }
}
