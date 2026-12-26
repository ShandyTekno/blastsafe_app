$ErrorActionPreference = "Stop"

$projectRef = "coniuymxbmntkzwxdfez"
$projectUrl = "https://coniuymxbmntkzwxdfez.supabase.co"
$anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNvbml1eW14Ym1udGt6d3hkZmV6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzgwNDM0NjMsImV4cCI6MjA5MzYxOTQ2M30.4XDhSqlOQRzt0giVdQKA5Ic0EGyAhWLg0fXJ_VsK0m4"
$conn = "host=aws-1-ap-southeast-1.pooler.supabase.com port=5432 dbname=postgres user=postgres.coniuymxbmntkzwxdfez sslmode=require connect_timeout=8"
$pgImage = "public.ecr.aws/supabase/postgres:17.6.1.113"

function Read-PlainSecret([string]$prompt) {
  $sec = Read-Host -Prompt $prompt -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try {
    return [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
  } finally {
    if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
  }
}

function New-RandomHexSecret([int]$numBytes = 32) {
  $bytes = New-Object byte[] $numBytes
  $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
  try {
    $rng.GetBytes($bytes)
  } finally {
    $rng.Dispose()
  }
  return ([System.BitConverter]::ToString($bytes)).Replace("-", "").ToLower()
}

function Invoke-CloudPsql([string]$sql, [switch]$TuplesOnly) {
  if ($TuplesOnly) {
    $out = $sql | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD -e WORKER_HMAC_SECRET $pgImage "$conn" -w -q -t -A -v ON_ERROR_STOP=1
  } else {
    $out = $sql | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD -e WORKER_HMAC_SECRET $pgImage "$conn" -w -v ON_ERROR_STOP=1
  }
  if ($LASTEXITCODE -ne 0) {
    throw "Perintah psql gagal (exit=$LASTEXITCODE)."
  }
  return $out
}

$auditQuery = @"
CREATE TEMP TABLE IF NOT EXISTS _scheduler_audit (payload jsonb);
TRUNCATE _scheduler_audit;
DO `$`$
DECLARE
  v_installed jsonb;
  v_has_cron_job boolean := (to_regclass('cron.job') IS NOT NULL);
  v_has_vault boolean := (to_regclass('vault.secrets') IS NOT NULL);
  v_cron_job jsonb := NULL;
  v_has_worker_secret boolean := false;
BEGIN
  SELECT COALESCE(jsonb_agg(extname ORDER BY extname), '[]'::jsonb)
  INTO v_installed
  FROM pg_extension
  WHERE extname IN ('pg_cron', 'pg_net', 'pgcrypto', 'supabase_vault');

  IF v_has_cron_job THEN
    EXECUTE 'SELECT row_to_json(j)::jsonb FROM (SELECT jobid, jobname, schedule, active FROM cron.job WHERE jobname = `$1) j'
    INTO v_cron_job
    USING 'blastsafe_ai_outbox_worker';
  END IF;

  IF v_has_vault THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM vault.secrets WHERE name = `$1)'
    INTO v_has_worker_secret
    USING 'ai_outbox_worker_secret';
  END IF;

  INSERT INTO _scheduler_audit(payload)
  VALUES (jsonb_build_object(
    'installed_extensions', v_installed,
    'has_cron_job_table', v_has_cron_job,
    'has_vault_table', v_has_vault,
    'cron_job', v_cron_job,
    'has_vault_worker_secret', v_has_worker_secret
  ));
END `$`$;
SELECT payload::text FROM _scheduler_audit;
"@

$dbPass = Read-PlainSecret "Masukkan Database Password blastsafe-app"
$tmpEnvFile = $null

try {
  $env:PGPASSWORD = $dbPass
  $env:WORKER_HMAC_SECRET = ""

  Write-Host "1/5 Audit read-only extension, Vault, dan cron.job..."
  $beforeRaw = Invoke-CloudPsql $auditQuery -TuplesOnly
  Write-Host "Audit awal: $beforeRaw"

  Write-Host "2/5 Mengaktifkan extension pg_cron, pg_net, pgcrypto, dan supabase_vault..."
  Invoke-CloudPsql @"
CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS supabase_vault;
"@ | Out-Null

  Write-Host "3/5 Membuat & menyinkronkan AI_OUTBOX_WORKER_SECRET (HMAC worker khusus, bukan service_role_key)..."
  $workerSecret = New-RandomHexSecret 32
  $env:WORKER_HMAC_SECRET = $workerSecret

  $tmpEnvFile = [System.IO.Path]::GetTempFileName()
  [System.IO.File]::WriteAllText($tmpEnvFile, "AI_OUTBOX_WORKER_SECRET=$workerSecret`n", [System.Text.UTF8Encoding]::new($false))
  npx supabase secrets set --remote=$projectRef --yes --env-file "$tmpEnvFile" | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "Gagal menyimpan AI_OUTBOX_WORKER_SECRET ke Edge Function Secrets (exit=$LASTEXITCODE)."
  }

  Invoke-CloudPsql @"
\getenv ws WORKER_HMAC_SECRET
BEGIN;
SELECT set_config('blastsafe.ws', :'ws', true) IS NOT NULL AS configured;
DO `$`$
DECLARE
  v_ws text := current_setting('blastsafe.ws', true);
  v_existing_id uuid;
BEGIN
  IF v_ws IS NULL OR length(v_ws) < 32 THEN
    RAISE EXCEPTION 'WORKER_HMAC_SECRET tidak valid';
  END IF;
  SELECT id INTO v_existing_id FROM vault.secrets WHERE name = 'ai_outbox_worker_secret' LIMIT 1;
  IF v_existing_id IS NULL THEN
    PERFORM vault.create_secret(v_ws, 'ai_outbox_worker_secret', 'BlastSafe AI outbox worker HMAC secret (scoped to process_outbox)');
  ELSE
    PERFORM vault.update_secret(v_existing_id, v_ws, 'ai_outbox_worker_secret', 'BlastSafe AI outbox worker HMAC secret (scoped to process_outbox)');
  END IF;
END `$`$;
COMMIT;
"@ | Out-Null

  Write-Host "4/5 Mendaftarkan cron job blastsafe_ai_outbox_worker (* * * * *) dengan HMAC bertimestamp..."
  Invoke-CloudPsql @"
DO `$`$
BEGIN
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'blastsafe_ai_outbox_worker') THEN
    PERFORM cron.unschedule('blastsafe_ai_outbox_worker');
  END IF;

  PERFORM cron.schedule(
    'blastsafe_ai_outbox_worker',
    '* * * * *',
    `$job`$
    DO `$inner`$
    DECLARE
      v_secret text;
      v_ts text;
      v_body_jsonb jsonb := jsonb_build_object('action', 'process_outbox');
      v_body text := v_body_jsonb::text;
      v_sig text;
      v_anon_key text := '$anonKey';
    BEGIN
      IF NOT EXISTS (
        SELECT 1 FROM private.ai_moderation_outbox
        WHERE status IN ('queued', 'retry_scheduled') AND next_retry_at <= NOW() AND attempts < 3
      ) THEN
        RETURN;
      END IF;
      PERFORM set_config('search_path', 'public, extensions, pg_catalog', true);
      SELECT decrypted_secret INTO v_secret
      FROM vault.decrypted_secrets
      WHERE name = 'ai_outbox_worker_secret'
      LIMIT 1;
      IF v_secret IS NULL OR v_secret = '' THEN
        RETURN;
      END IF;
      v_ts := extract(epoch from clock_timestamp())::bigint::text;
      v_sig := encode(
        hmac(
          convert_to(v_ts || '.' || v_body, 'utf8'),
          convert_to(v_secret, 'utf8'),
          'sha256'
        ),
        'hex'
      );
      PERFORM net.http_post(
        url := '$projectUrl/functions/v1/ai-moderate-report',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'Authorization', 'Bearer ' || v_anon_key,
          'apikey', v_anon_key,
          'x-worker-timestamp', v_ts,
          'x-worker-signature', v_sig
        ),
        body := v_body_jsonb
      );
    END `$inner`$;
    `$job`$
  );
END `$`$;
"@ | Out-Null

  Write-Host "5/6 Verifikasi akhir scheduler..."
  $afterRaw = Invoke-CloudPsql $auditQuery -TuplesOnly
  Write-Host "Verifikasi akhir: $afterRaw"
  $after = ($afterRaw | ConvertFrom-Json)
  $exts = @($after.installed_extensions)
  if ($exts -notcontains "pg_cron" -or $exts -notcontains "pg_net" -or $exts -notcontains "pgcrypto" -or -not $after.has_vault_worker_secret -or $null -eq $after.cron_job -or -not $after.cron_job.active) {
    throw "Verifikasi scheduler gagal. Periksa output verifikasi akhir di atas."
  }

  Write-Host "6/6 Verifikasi request HMAC worker aktual (flag AI tetap false)..."
  $bodyJson = '{"action":"process_outbox"}'
  $tsNow = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds().ToString()
  $hmac = [System.Security.Cryptography.HMACSHA256]::new([System.Text.Encoding]::UTF8.GetBytes($workerSecret))
  try {
    $sigBytes = $hmac.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("$tsNow.$bodyJson"))
    $sigHex = ([System.BitConverter]::ToString($sigBytes)).Replace("-", "").ToLower()
  } finally {
    $hmac.Dispose()
  }

  $badStatus = 0
  try {
    Invoke-RestMethod -Method Post -Uri "$projectUrl/functions/v1/ai-moderate-report" -Headers @{
      "Authorization" = "Bearer $anonKey"
      "apikey" = $anonKey
      "x-worker-timestamp" = $tsNow
      "x-worker-signature" = "00000000000000000000000000000000"
    } -ContentType "application/json" -Body $bodyJson | Out-Null
    $badStatus = 200
  } catch {
    if ($_.Exception.Response) {
      $badStatus = [int]$_.Exception.Response.StatusCode
    }
  }
  if ($badStatus -ne 401) {
    throw "Verifikasi negatif HMAC gagal: diharapkan HTTP 401, tetapi mendapat $badStatus."
  }

  $okResp = Invoke-RestMethod -Method Post -Uri "$projectUrl/functions/v1/ai-moderate-report" -Headers @{
    "Authorization" = "Bearer $anonKey"
    "apikey" = $anonKey
    "x-worker-timestamp" = $tsNow
    "x-worker-signature" = $sigHex
  } -ContentType "application/json" -Body $bodyJson
  if (-not $okResp.ok -or -not $okResp.worker_hmac_verified -or $okResp.reason_code -ne "AI_MODERATION_DISABLED") {
    throw "Verifikasi positif HMAC gagal: $($okResp | ConvertTo-Json -Compress)"
  }

  Write-Host "SUKSES: Scheduler aktif & HMAC worker terverifikasi (401 invalid, 200 valid, AI tetap false)."
} finally {
  $env:PGPASSWORD = $null
  $env:WORKER_HMAC_SECRET = $null
  if ($tmpEnvFile -and (Test-Path $tmpEnvFile)) {
    Remove-Item -Path $tmpEnvFile -Force -ErrorAction SilentlyContinue
  }
}
