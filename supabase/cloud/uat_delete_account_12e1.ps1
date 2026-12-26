$ErrorActionPreference = "Stop"

$projectUrl = "https://coniuymxbmntkzwxdfez.supabase.co"
$anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNvbml1eW14Ym1udGt6d3hkZmV6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzgwNDM0NjMsImV4cCI6MjA5MzYxOTQ2M30.4XDhSqlOQRzt0giVdQKA5Ic0EGyAhWLg0fXJ_VsK0m4"
$conn = "host=aws-1-ap-southeast-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.coniuymxbmntkzwxdfez sslmode=require connect_timeout=8"
$pgImage = "public.ecr.aws/supabase/postgres:17.6.1.113"
$runId = [Guid]::NewGuid().ToString("N").Substring(0, 8)
$outJson = "C:\Users\ASUS\.gemini\antigravity\brain\abb9bd0e-b063-4f11-ade9-756a61f136f4\scratch\fase_12e1_delete_uat_${runId}.json"

function Read-PlainSecret([string]$prompt) {
  $sec = Read-Host -Prompt $prompt -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try {
    return [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
  } finally {
    if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
  }
}

function Invoke-CloudPsql([string]$sql, [switch]$TuplesOnly) {
  if ($TuplesOnly) {
    $out = $sql | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -q -t -A -v ON_ERROR_STOP=1
  } else {
    $out = $sql | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -v ON_ERROR_STOP=1
  }
  if ($LASTEXITCODE -ne 0) {
    throw "Perintah psql gagal (exit=$LASTEXITCODE)."
  }
  return $out
}

$dbPass = Read-PlainSecret "Masukkan Database Password blastsafe-app"
$fixUid = $null
$deletedViaEndpoint = $false

try {
  $env:PGPASSWORD = $dbPass

  Write-Host "0/3 Membersihkan sisa fixture unconfirmed (fix12e1_*@example.com) jika ada..."
  Invoke-CloudPsql @"
DO `$`$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT id FROM auth.users
    WHERE email LIKE 'fix12e1\_%@example.com' ESCAPE '\'
      AND email_confirmed_at IS NULL
  LOOP
    PERFORM public.delete_own_account_data(r.id);
    DELETE FROM auth.users WHERE id = r.id;
  END LOOP;
END `$`$;
"@ | Out-Null

  Write-Host "1/3 Membuat akun fixture terisolasi & mengunggah media ke avatars + report_media_private..."
  $fixEmail = "fix12e1_${runId}@example.com"
  $fixPass = "Fix12e1!Pass_${runId}"
  $fixSignup = Invoke-RestMethod -Method Post -Uri "$projectUrl/auth/v1/signup" `
    -Headers @{ "apikey" = $anonKey } -ContentType "application/json" `
    -Body (@{ email = $fixEmail; password = $fixPass } | ConvertTo-Json)

  if ($fixSignup.id) {
    $fixUid = $fixSignup.id
  } elseif ($fixSignup.user -and $fixSignup.user.id) {
    $fixUid = $fixSignup.user.id
  }
  if (-not $fixUid) {
    Write-Host "Respons signup aktual: $($fixSignup | ConvertTo-Json -Depth 4)"
    throw "Gagal mengekstrak UID akun fixture dari respons signup."
  }
  Write-Host "  -> Akun fixture dibuat: $fixUid"

  Invoke-CloudPsql "UPDATE auth.users SET email_confirmed_at = NOW() WHERE id = '$fixUid'::uuid;" | Out-Null

  $fixLogin = Invoke-RestMethod -Method Post -Uri "$projectUrl/auth/v1/token?grant_type=password" `
    -Headers @{ "apikey" = $anonKey } -ContentType "application/json" `
    -Body (@{ email = $fixEmail; password = $fixPass } | ConvertTo-Json)
  $fixJwt = $fixLogin.access_token
  $fixHeaders = @{ "apikey" = $anonKey; "Authorization" = "Bearer $fixJwt" }

  $dummyJpg = [byte[]](0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01)
  Invoke-RestMethod -Method Post -Uri "$projectUrl/storage/v1/object/avatars/$fixUid/avatar_test.jpg" `
    -Headers $fixHeaders -ContentType "image/jpeg" -Body $dummyJpg | Out-Null

  $fixRepId = "rep_deltest_${runId}"
  $fixObjKey = "$fixUid/$fixRepId/media_test.jpg"
  Invoke-RestMethod -Method Post -Uri "$projectUrl/storage/v1/object/report_media_private/$fixObjKey" `
    -Headers $fixHeaders -ContentType "image/jpeg" -Body $dummyJpg | Out-Null

  Write-Host "2/3 Memanggil Edge Function delete-account & menguji penolakan login ulang..."
  $delResp = Invoke-RestMethod -Method Post -Uri "$projectUrl/functions/v1/delete-account" `
    -Headers $fixHeaders -ContentType "application/json" `
    -Body (@{
      confirm_text = "HAPUS AKUN"
      current_password = $fixPass
    } | ConvertTo-Json)
  $deletedViaEndpoint = $true

  $reloginRejected = $false
  try {
    Invoke-RestMethod -Method Post -Uri "$projectUrl/auth/v1/token?grant_type=password" `
      -Headers @{ "apikey" = $anonKey } -ContentType "application/json" `
      -Body (@{ email = $fixEmail; password = $fixPass } | ConvertTo-Json) | Out-Null
  } catch {
    $reloginRejected = $true
  }

  Write-Host "3/3 Verifikasi akhir DB, Storage sisa fixture, & ringkasan produksi..."
  $verifyJson = Invoke-CloudPsql @"
SELECT json_build_object(
  'fixture_storage_remaining', (SELECT count(*) FROM storage.objects WHERE name LIKE '$fixUid/%'),
  'fixture_auth_remaining', (SELECT count(*) FROM auth.users WHERE id = '$fixUid'::uuid),
  'fixture_profile_remaining', (SELECT count(*) FROM public.profiles WHERE id = '$fixUid'::uuid),
  'public_reports_count', (SELECT count(*) FROM public.get_public_reports(50)),
  'shelters_summary', (SELECT json_build_object('count', count(*), 'remaining_capacity', COALESCE(sum(GREATEST(capacity - "currentOccupancy", 0)), 0)) FROM public.shelter)
)::text;
"@ -TuplesOnly

  $result = [ordered]@{
    tested_at = (Get-Date).ToString("o")
    run_id = $runId
    delete_account_response = $delResp
    relogin_rejected_after_delete = $reloginRejected
    post_cleanup_verify = ($verifyJson | ConvertFrom-Json)
  }
  $result | ConvertTo-Json -Depth 6 | Set-Content -Path $outJson -Encoding UTF8
  Write-Host "SUKSES: Hasil UAT delete-account tersimpan di $outJson"
  Write-Host ($result | ConvertTo-Json -Depth 6)
} finally {
  if ($fixUid -and -not $deletedViaEndpoint -and $env:PGPASSWORD) {
    try {
      Invoke-CloudPsql "SELECT public.delete_own_account_data('$fixUid'::uuid); DELETE FROM auth.users WHERE id = '$fixUid'::uuid;" | Out-Null
      Write-Host "Cleanup darurat akun fixture $fixUid selesai."
    } catch {}
  }
  $env:PGPASSWORD = $null
}
