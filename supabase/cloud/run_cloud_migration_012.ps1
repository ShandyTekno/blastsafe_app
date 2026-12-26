# BlastSafe 2.0 - Single-Transaction Corrective Migration 012 Runner
# Menjalankan 20261226000012_ai_moderation_quota_and_recommendation.sql
# + 02f_pre_commit_assertions_012.sql dalam SATU transaksi (--single-transaction, ON_ERROR_STOP=1).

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

  Write-Host "1/2 Menjalankan migrasi 012 + pre-commit assertions dalam 1 transaksi..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000012_ai_moderation_quota_and_recommendation.sql `
    -f /work/cloud/02f_pre_commit_assertions_012.sql

  if ($LASTEXITCODE -ne 0) {
    throw "TRANSAKSI DIBATALKAN (exit=$LASTEXITCODE): Migrasi 012 atau pre-commit assertion gagal. Seluruh perubahan telah di-rollback."
  }

  Write-Host "2/2 Verifikasi pasca-commit kolom, fungsi & migration history 012..."
  $verifySql = @"
SELECT column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'ai_assessments'
  AND column_name IN ('decision', 'detected_category', 'confidence', 'analysis_reason', 'recommendation_only', 'status', 'content_hash', 'job_claimed_at');

SELECT p.proname, p.prosecdef, p.proconfig
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN (
    'ai_verify_fixture_allowlist',
    'ai_claim_moderation_job',
    'consume_ai_moderation_quota',
    'ai_record_token_usage',
    'ai_record_recommendation'
  );

SELECT version, name
FROM supabase_migrations.schema_migrations
WHERE version = '20261226000012';
"@

  $verifySql | docker run --rm -i `
    -e PGPASSWORD `
    $image `
    psql "$conn" -v ON_ERROR_STOP=1

  if ($LASTEXITCODE -ne 0) {
    throw "VERIFIKASI PASCA-COMMIT GAGAL (exit=$LASTEXITCODE): Migrasi 012 sudah ter-commit, periksa output verifikasi di atas."
  }

  Write-Host "SUKSES: Migrasi 012 berhasil diterapkan dan diverifikasi." -ForegroundColor Green
}
finally {
  $env:PGPASSWORD = $null
  $plainPass = $null
  if ($bstr -ne [IntPtr]::Zero) {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
  }
}
