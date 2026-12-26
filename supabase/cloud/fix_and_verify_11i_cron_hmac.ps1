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

try {
  $env:PGPASSWORD = $dbPass

  Write-Host "1/3 Memperbarui definisi cron.job agar menandatangani jsonb::text kanonik..."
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

  Write-Host "2/3 Menguji request aktual via pg_net + Vault + hmac (valid & invalid) dengan flag AI tetap false..."
  $reqIdsRaw = Invoke-CloudPsql @"
CREATE TEMP TABLE IF NOT EXISTS _pgnet_probe (payload jsonb);
TRUNCATE _pgnet_probe;
DO `$`$
DECLARE
  v_secret text;
  v_ts text;
  v_body_jsonb jsonb := jsonb_build_object('action', 'process_outbox');
  v_body text := v_body_jsonb::text;
  v_sig text;
  v_anon_key text := '$anonKey';
  v_valid_id bigint;
  v_invalid_id bigint;
BEGIN
  PERFORM set_config('search_path', 'public, extensions, pg_catalog', true);
  SELECT decrypted_secret INTO v_secret
  FROM vault.decrypted_secrets
  WHERE name = 'ai_outbox_worker_secret'
  LIMIT 1;
  IF v_secret IS NULL OR v_secret = '' THEN
    RAISE EXCEPTION 'ai_outbox_worker_secret kosong di Vault';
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

  SELECT net.http_post(
    url := '$projectUrl/functions/v1/ai-moderate-report',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_anon_key,
      'apikey', v_anon_key,
      'x-worker-timestamp', v_ts,
      'x-worker-signature', v_sig
    ),
    body := v_body_jsonb
  ) INTO v_valid_id;

  SELECT net.http_post(
    url := '$projectUrl/functions/v1/ai-moderate-report',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_anon_key,
      'apikey', v_anon_key,
      'x-worker-timestamp', v_ts,
      'x-worker-signature', '00000000000000000000000000000000'
    ),
    body := v_body_jsonb
  ) INTO v_invalid_id;

  INSERT INTO _pgnet_probe(payload)
  VALUES (jsonb_build_object('valid_id', v_valid_id, 'invalid_id', v_invalid_id));
END `$`$;
SELECT payload::text FROM _pgnet_probe;
"@ -TuplesOnly

  $probe = ($reqIdsRaw | ConvertFrom-Json)
  Write-Host "pg_net probe IDs: valid=$($probe.valid_id), invalid=$($probe.invalid_id). Menunggu 4 detik..."
  Start-Sleep -Seconds 4

  Write-Host "3/3 Membaca net._http_response untuk kedua probe..."
  $respRaw = Invoke-CloudPsql @"
SELECT json_build_object(
  'valid', (SELECT row_to_json(v) FROM (SELECT id, status_code, left(COALESCE(content,''), 300) AS body_preview, error_msg FROM net._http_response WHERE id = $($probe.valid_id)) v),
  'invalid', (SELECT row_to_json(i) FROM (SELECT id, status_code, left(COALESCE(content,''), 300) AS body_preview, error_msg FROM net._http_response WHERE id = $($probe.invalid_id)) i)
)::text;
"@ -TuplesOnly
  Write-Host "Hasil pg_net aktual: $respRaw"
  $resp = ($respRaw | ConvertFrom-Json)

  if ($null -eq $resp.valid -or $resp.valid.status_code -ne 200) {
    throw "Probe valid gagal: diharapkan HTTP 200, aktual=$($resp.valid | ConvertTo-Json -Compress)"
  }
  $validBody = ($resp.valid.body_preview | ConvertFrom-Json)
  if (-not $validBody.worker_hmac_verified -or $validBody.reason_code -ne "AI_MODERATION_DISABLED") {
    throw "Body valid tidak sesuai: $($resp.valid.body_preview)"
  }
  if ($null -eq $resp.invalid -or $resp.invalid.status_code -ne 401) {
    throw "Probe invalid gagal: diharapkan HTTP 401, aktual=$($resp.invalid | ConvertTo-Json -Compress)"
  }

  Write-Host "SUKSES: pg_net + Vault + HMAC worker terverifikasi (valid=200 worker_hmac_verified=true, invalid=401)."
} finally {
  $env:PGPASSWORD = $null
}
