# BlastSafe 2.0 - Single-Transaction Corrective Migration 008 Runner
# Menjalankan HANYA 20261226000008_profile_avatars_and_cctv_sources.sql
# tanpa mengulang 001..007.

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

  Write-Host "1/2 Menjalankan migrasi korektif 008 dalam 1 transaksi..."
  docker run --rm `
    -e PGPASSWORD `
    -v "${supabaseDir}:/work:ro" `
    $image `
    psql "$conn" `
    --single-transaction `
    -v ON_ERROR_STOP=1 `
    -f /work/migrations/20261226000008_profile_avatars_and_cctv_sources.sql

  if ($LASTEXITCODE -ne 0) {
    throw "Migrasi korektif 008 gagal dengan exit code $LASTEXITCODE. Transaksi telah di-rollback."
  }

  Write-Host "2/2 Verifikasi bucket avatars, RLS, kolom profil, kategori CCTV, & migration history..."
  $verifySql = @"
SELECT id, public, file_size_limit, allowed_mime_types
FROM storage.buckets
WHERE id = 'avatars';

SELECT policyname, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'storage'
  AND tablename = 'objects'
  AND policyname ILIKE '%avatar%'
ORDER BY policyname;

SELECT table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'public'
  AND (
    (table_name = 'profiles' AND column_name IN ('bio', 'avatar_url', 'domicile_district_id'))
    OR (table_name = 'cctv_cameras' AND column_name IN ('category', 'source_portal_url'))
  )
ORDER BY table_name, column_name;

SELECT version, name
FROM supabase_migrations.schema_migrations
WHERE version = '20261226000008';
"@

  $verifySql | docker run --rm -i `
    -e PGPASSWORD `
    $image `
    psql "$conn" -v ON_ERROR_STOP=1

  if ($LASTEXITCODE -ne 0) {
    throw "Verifikasi pasca-migrasi 008 gagal dengan exit code $LASTEXITCODE."
  }

  Write-Host "SELESAI: Migrasi korektif 008 dan verifikasi Cloud berhasil."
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
