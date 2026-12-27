# Prosedur Deployment Terkoordinasi — Fase 15E.1 (Migrasi 017 + send-push-fcm)
# Jalankan HANYA setelah disetujui. Mempertahankan PUSH_FCM_ENABLED=false dan seluruh flag AI=false.

$ErrorActionPreference = "Stop"
$projectRef = "coniuymxbmntkzwxdfez"
$projectUrl = "https://$projectRef.supabase.co"
$anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNvbml1eW14Ym1udGt6d3hkZmV6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzgwNDM0NjMsImV4cCI6MjA5MzYxOTQ2M30.4XDhSqlOQRzt0giVdQKA5Ic0EGyAhWLg0fXJ_VsK0m4"
$poolerHost = "aws-1-ap-southeast-1.pooler.supabase.com"
$conn = "host=$poolerHost port=5432 dbname=postgres user=postgres.$projectRef sslmode=require connect_timeout=8"
$pgImage = "public.ecr.aws/supabase/postgres:17.6.1.113"
$falseSha = "fcbcf165908dd18a9e49f7ff27810176db8e9f63b4352213741664245224f8aa"
$workDir = (Get-Location).Path

Write-Host "0/5 Memeriksa kesiapan Docker, image PostgreSQL, dan koneksi Session Pooler..."
$null = docker info --format "{{.ServerVersion}}" 2>$null
if ($LASTEXITCODE -ne 0) { throw "Docker daemon tidak aktif." }
$null = docker image inspect $pgImage 2>$null
if ($LASTEXITCODE -ne 0) { throw "Image '$pgImage' tidak ditemukan." }
$tcp = New-Object System.Net.Sockets.TcpClient
try {
  $iar = $tcp.BeginConnect($poolerHost, 5432, $null, $null)
  if (-not $iar.AsyncWaitHandle.WaitOne(5000, $false)) { throw "Timeout koneksi Session Pooler." }
  $tcp.EndConnect($iar)
} finally { $tcp.Close() }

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

try {
  Write-Host "1/5 Memastikan PUSH_FCM_ENABLED=false sebelum deployment..."
  npx supabase secrets set --remote=$projectRef --yes PUSH_FCM_ENABLED=false | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "Gagal memastikan PUSH_FCM_ENABLED=false." }

  Write-Host "2/5 Menjalankan Migrasi 017 dalam 1 transaksi (ON_ERROR_STOP=1)..."
  $migSql = Get-Content -Path "$workDir\supabase\migrations\20261227000017_fcm_notification_outbox.sql" -Raw -Encoding UTF8
  $combined = "BEGIN;`n$migSql`nINSERT INTO supabase_migrations.schema_migrations (version, name) VALUES ('20261227000017', 'fcm_notification_outbox') ON CONFLICT (version) DO NOTHING;`nCOMMIT;"
  $combined | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -v ON_ERROR_STOP=1
  if ($LASTEXITCODE -ne 0) { throw "Migrasi 017 gagal." }

  Write-Host "3/5 Mendaftarkan scheduler pg_cron blastsafe_fcm_outbox_worker (Vault ai_outbox_worker_secret + anonKey)..."
  $cronSql = @"
DO `$`$
BEGIN
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'blastsafe_fcm_outbox_worker') THEN
    PERFORM cron.unschedule('blastsafe_fcm_outbox_worker');
  END IF;

  PERFORM cron.schedule(
    'blastsafe_fcm_outbox_worker',
    '* * * * *',
    `$job`$
    DO `$inner`$
    DECLARE
      v_secret text;
      v_ts text;
      v_body_jsonb jsonb := jsonb_build_object('action', 'process_outbox', 'limit', 10);
      v_body text := v_body_jsonb::text;
      v_sig text;
      v_anon_key text := '$anonKey';
    BEGIN
      IF NOT EXISTS (
        SELECT 1 FROM private.fcm_push_outbox
        WHERE (status IN ('queued', 'failed') AND attempts < 4 AND next_retry_at <= now())
           OR (status = 'processing' AND locked_until IS NOT NULL AND locked_until < now() AND attempts < 4)
      ) THEN
        RETURN;
      END IF;

      PERFORM set_config('search_path', 'public, extensions, pg_catalog', true);
      SELECT decrypted_secret INTO v_secret
      FROM vault.decrypted_secrets
      WHERE name = 'ai_outbox_worker_secret'
      LIMIT 1;

      IF v_secret IS NULL OR length(trim(v_secret)) = 0 THEN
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
        url := '$projectUrl/functions/v1/send-push-fcm',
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
"@
  $cronSql | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -v ON_ERROR_STOP=1
  if ($LASTEXITCODE -ne 0) { throw "Setup cron blastsafe_fcm_outbox_worker gagal." }

  Write-Host "4/5 Deploy Edge Function send-push-fcm (verify_jwt=true)..."
  npx supabase functions deploy send-push-fcm --project-ref $projectRef
  if ($LASTEXITCODE -ne 0) { throw "Deploy send-push-fcm gagal." }

  Write-Host "5/5 Verifikasi read-only Cloud (migration 017, cron, Vault secret, & seluruh flag tetap false)..."
  $verifySql = @"
SELECT json_build_object(
  'migration_017', (SELECT row_to_json(m) FROM supabase_migrations.schema_migrations m WHERE version = '20261227000017'),
  'fcm_cron_job', (SELECT row_to_json(j) FROM (SELECT jobid, jobname, schedule, active FROM cron.job WHERE jobname = 'blastsafe_fcm_outbox_worker') j),
  'has_vault_worker_secret', EXISTS (SELECT 1 FROM vault.secrets WHERE name = 'ai_outbox_worker_secret'),
  'outbox_count', (SELECT count(*) FROM private.fcm_push_outbox)
)::text;
"@
  $verifyOut = $verifySql | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -t -A -v ON_ERROR_STOP=1
  Write-Host "Cloud DB verification: $verifyOut"

  $secretsJson = npx supabase secrets list --remote=$projectRef -o json | Out-String
  $secrets = $secretsJson | ConvertFrom-Json
  foreach ($flagName in @("PUSH_FCM_ENABLED", "AI_MODERATION_ENABLED", "AI_AUTO_PUBLISH_ENABLED")) {
    $entry = $secrets | Where-Object { $_.name -eq $flagName }
    $isFalse = ($entry.value -eq $falseSha)
    Write-Host "  -> $flagName is false: $isFalse"
    if (-not $isFalse) { throw "$flagName tidak bernilai false!" }
  }
} finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}
