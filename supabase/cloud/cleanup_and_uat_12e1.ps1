$ErrorActionPreference = "Stop"

$projectUrl = "https://coniuymxbmntkzwxdfez.supabase.co"
$anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNvbml1eW14Ym1udGt6d3hkZmV6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzgwNDM0NjMsImV4cCI6MjA5MzYxOTQ2M30.4XDhSqlOQRzt0giVdQKA5Ic0EGyAhWLg0fXJ_VsK0m4"
$conn = "host=aws-1-ap-southeast-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.coniuymxbmntkzwxdfez sslmode=require connect_timeout=8"
$pgImage = "public.ecr.aws/supabase/postgres:17.6.1.113"
$runId = [Guid]::NewGuid().ToString("N").Substring(0, 8)
$outJson = "C:\Users\ASUS\.gemini\antigravity\brain\abb9bd0e-b063-4f11-ade9-756a61f136f4\scratch\fase_12e1_results_${runId}.json"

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
$adminEmail = Read-Host -Prompt "Masukkan Email Admin blastsafe-app"
$adminPass = Read-PlainSecret "Masukkan Password Admin blastsafe-app"

try {
  $env:PGPASSWORD = $dbPass

  Write-Host "1/4 Login Admin & soft-remove 2 laporan uji via admin_moderate_report..."
  $admLogin = Invoke-RestMethod -Method Post -Uri "$projectUrl/auth/v1/token?grant_type=password" `
    -Headers @{ "apikey" = $anonKey } -ContentType "application/json" `
    -Body (@{ email = $adminEmail; password = $adminPass } | ConvertTo-Json)
  $admJwt = $admLogin.access_token
  $admUid = $admLogin.user.id
  $admHeaders = @{ "apikey" = $anonKey; "Authorization" = "Bearer $admJwt" }

  $pubNow = Invoke-RestMethod -Method Post -Uri "$projectUrl/rest/v1/rpc/get_public_reports" `
    -Headers $admHeaders -ContentType "application/json" -Body '{"p_limit":50}'
  $pubIds = @($pubNow | ForEach-Object { $_.report_id })

  foreach ($rid in @("rep_1798259922548", "rep_1798256687346")) {
    if ($pubIds -notcontains $rid) {
      Write-Host "  -> $rid sudah tidak publik / sudah di-soft-remove, dilewati (idempoten)."
      continue
    }
    Invoke-RestMethod -Method Post -Uri "$projectUrl/rest/v1/rpc/admin_moderate_report" `
      -Headers $admHeaders -ContentType "application/json" `
      -Body (@{
        p_report_id = $rid
        p_action = "remove"
        p_reason = "Pembersihan data uji tidak relevan (Fase 12E.1)"
      } | ConvertTo-Json) | Out-Null
    Write-Host "  -> Soft-removed $rid (audit log tercatat)."
  }

  Write-Host "2/4 Memeriksa & membersihkan shelter uji Kos Abi (shl_1798221788115) via REST RLS..."
  $shlCheck = Invoke-RestMethod -Method Get -Uri "$projectUrl/rest/v1/shelter?id=eq.shl_1798221788115&select=id,name,capacity,currentOccupancy,type" -Headers $admHeaders
  if (@($shlCheck).Count -gt 0) {
    $shlObj = @($shlCheck)[0]
    if ($shlObj.name -ne "Kos Abi" -or $shlObj.type -ne "Gedung Gaguna") {
      throw "Safety stop: shl_1798221788115 bukan data dummy yang diharapkan ($($shlObj | ConvertTo-Json -Compress))."
    }
    Invoke-RestMethod -Method Patch -Uri "$projectUrl/rest/v1/shelter?id=eq.shl_1798221788115" `
      -Headers $admHeaders -ContentType "application/json" `
      -Body '{"currentOccupancy": 0}' | Out-Null
    Invoke-RestMethod -Method Delete -Uri "$projectUrl/rest/v1/shelter?id=eq.shl_1798221788115" `
      -Headers $admHeaders | Out-Null
    Invoke-RestMethod -Method Post -Uri "$projectUrl/rest/v1/admin_audit_logs" `
      -Headers $admHeaders -ContentType "application/json" `
      -Body (@{
        actor_id = $admUid
        action = "delete_test_shelter"
        target_type = "shelter"
        target_id = "shl_1798221788115"
        reason = "Pembersihan shelter uji Kos Abi (Fase 12E.1)"
        before_state = $shlObj
      } | ConvertTo-Json -Depth 4) | Out-Null
    Write-Host "  -> Shelter uji shl_1798221788115 dihapus & dicatat di admin_audit_logs."
  } else {
    Write-Host "  -> Shelter uji shl_1798221788115 sudah tidak ada, dilewati (idempoten)."
  }

  Write-Host "3/4 UAT delete-account menggunakan akun fixture terisolasi (termasuk report_media_private)..."
  $fixEmail = "fix12e1_${runId}@example.com"
  $fixPass = "Fix12e1!Pass_${runId}"
  $fixSignup = Invoke-RestMethod -Method Post -Uri "$projectUrl/auth/v1/signup" `
    -Headers @{ "apikey" = $anonKey } -ContentType "application/json" `
    -Body (@{ email = $fixEmail; password = $fixPass } | ConvertTo-Json)
  $fixUid = $fixSignup.user.id
  if (-not $fixUid) { throw "Gagal membuat akun fixture." }

  # Konfirmasi email fixture langsung di DB agar bisa login & upload
  Invoke-CloudPsql "UPDATE auth.users SET email_confirmed_at = NOW() WHERE id = '$fixUid'::uuid;" | Out-Null

  $fixLogin = Invoke-RestMethod -Method Post -Uri "$projectUrl/auth/v1/token?grant_type=password" `
    -Headers @{ "apikey" = $anonKey } -ContentType "application/json" `
    -Body (@{ email = $fixEmail; password = $fixPass } | ConvertTo-Json)
  $fixJwt = $fixLogin.access_token
  $fixHeaders = @{ "apikey" = $anonKey; "Authorization" = "Bearer $fixJwt" }

  # Upload dummy JPEG ke avatars dan report_media_private milik fixture
  $dummyJpg = [byte[]](0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01)
  Invoke-RestMethod -Method Post -Uri "$projectUrl/storage/v1/object/avatars/$fixUid/avatar_test.jpg" `
    -Headers $fixHeaders -ContentType "image/jpeg" -Body $dummyJpg | Out-Null

  $fixRepId = "rep_deltest_${runId}"
  $fixObjKey = "$fixUid/$fixRepId/media_test.jpg"
  Invoke-RestMethod -Method Post -Uri "$projectUrl/storage/v1/object/report_media_private/$fixObjKey" `
    -Headers $fixHeaders -ContentType "image/jpeg" -Body $dummyJpg | Out-Null

  # Panggil Edge Function delete-account
  $delResp = Invoke-RestMethod -Method Post -Uri "$projectUrl/functions/v1/delete-account" `
    -Headers $fixHeaders -ContentType "application/json" `
    -Body (@{
      confirm_text = "HAPUS AKUN"
      current_password = $fixPass
    } | ConvertTo-Json)

  # Pastikan login ulang ditolak setelah penghapusan
  $reloginRejected = $false
  try {
    Invoke-RestMethod -Method Post -Uri "$projectUrl/auth/v1/token?grant_type=password" `
      -Headers @{ "apikey" = $anonKey } -ContentType "application/json" `
      -Body (@{ email = $fixEmail; password = $fixPass } | ConvertTo-Json) | Out-Null
  } catch {
    $reloginRejected = $true
  }

  Write-Host "4/4 Verifikasi akhir DB, Storage sisa fixture, shelter & laporan publik..."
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
  Write-Host "SUKSES: Hasil tersimpan di $outJson"
  Write-Host ($result | ConvertTo-Json -Depth 6)
} finally {
  $env:PGPASSWORD = $null
}
