# Prosedur Deployment Terkoordinasi — Fase 15E.1 (Migrasi 017 + send-push-fcm)
# Jalankan HANYA setelah disetujui. Mempertahankan PUSH_FCM_ENABLED=false setelah selesai.

$ErrorActionPreference = "Stop"
$projectRef = "coniuymxbmntkzwxdfez"
$poolerHost = "aws-1-ap-southeast-1.pooler.supabase.com"
$conn = "host=$poolerHost port=5432 dbname=postgres user=postgres.$projectRef sslmode=require connect_timeout=8"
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

try {
  Write-Host "1/4 Menjalankan Migrasi 017 dalam 1 transaksi..."
  $migSql = Get-Content -Path "$workDir\supabase\migrations\20261227000017_fcm_notification_outbox.sql" -Raw -Encoding UTF8
  $combined = "BEGIN;`n$migSql`nINSERT INTO supabase_migrations.schema_migrations (version, name) VALUES ('20261227000017', 'fcm_notification_outbox') ON CONFLICT (version) DO NOTHING;`nCOMMIT;"
  $combined | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -v ON_ERROR_STOP=1
  if ($LASTEXITCODE -ne 0) { throw "Migrasi 017 gagal." }

  Write-Host "2/4 Mendaftarkan scheduler pg_cron blastsafe_fcm_outbox_worker (memakai HMAC Vault secret existing)..."
  $cronSql = @'
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'blastsafe_fcm_outbox_worker';
SELECT cron.schedule(
  'blastsafe_fcm_outbox_worker',
  '* * * * *',
  $$
  DO $job$
  DECLARE
    v_secret TEXT;
    v_ts TEXT := floor(extract(epoch from now()))::bigint::text;
    v_body TEXT := '{"action":"process_outbox","limit":10}';
    v_sig TEXT;
  BEGIN
    SELECT decrypted_secret INTO v_secret
    FROM vault.decrypted_secrets
    WHERE name = 'ai_outbox_worker_hmac_secret'
    LIMIT 1;

    IF v_secret IS NULL OR length(trim(v_secret)) = 0 THEN
      RETURN;
    END IF;

    v_sig := encode(hmac(convert_to(v_ts || '.' || v_body, 'utf8'), convert_to(v_secret, 'utf8'), 'sha256'), 'hex');
    PERFORM net.http_post(
      url := 'https://coniuymxbmntkzwxdfez.supabase.co/functions/v1/send-push-fcm',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-worker-timestamp', v_ts,
        'x-worker-signature', v_sig
      ),
      body := v_body::jsonb
    );
  END $job$;
  $$
);
'@
  $cronSql | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -v ON_ERROR_STOP=1
  if ($LASTEXITCODE -ne 0) { throw "Setup cron blastsafe_fcm_outbox_worker gagal." }

  Write-Host "3/4 Deploy Edge Function send-push-fcm..."
  npx supabase functions deploy send-push-fcm --project-ref $projectRef
  if ($LASTEXITCODE -ne 0) { throw "Deploy send-push-fcm gagal." }

  Write-Host "4/4 Memastikan PUSH_FCM_ENABLED=false..."
  npx supabase secrets set --remote=$projectRef --yes PUSH_FCM_ENABLED=false
  npx supabase secrets list --remote=$projectRef -o json
} finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}
