# BlastSafe 2.0 - Single-Transaction Cloud Migration Runner
# Menjalankan 001..006 + pre-commit assertions dalam SATU proses psql (--single-transaction),
# menggunakan Docker bind mount read-only, tanpa 000 atau 007.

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

  Write-Host "1/2 Menjalankan migrasi 001..006 + pre-commit assertions dalam 1 transaksi..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261225000001_blastsafe_2_0_foundation.sql `
    -f /work/migrations/20261225000002_auth_profile_rls.sql `
    -f /work/migrations/20261225000003_forum_reports_rls.sql `
    -f /work/migrations/20261225000004_ai_moderation_audit.sql `
    -f /work/migrations/20261225000005_admin_management_rls.sql `
    -f /work/migrations/20261225000006_notifications_fcm_broadcast.sql `
    -f /work/cloud/02b_pre_commit_assertions.sql

  if ($LASTEXITCODE -ne 0) {
    throw "Migrasi gagal dengan exit code $LASTEXITCODE. Seluruh transaksi telah di-rollback."
  }

  Write-Host "2/2 Menjalankan verifikasi pasca-migrasi (03_post_migration_verify.sql)..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    -x `
    -v ON_ERROR_STOP=1 `
    -f /work/cloud/03_post_migration_verify.sql

  if ($LASTEXITCODE -ne 0) {
    throw "Verifikasi pasca-migrasi gagal dengan exit code $LASTEXITCODE."
  }

  Write-Host "SELESAI: Migrasi 001..006, pre-commit assertions, migration history, dan verifikasi Cloud berhasil."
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
