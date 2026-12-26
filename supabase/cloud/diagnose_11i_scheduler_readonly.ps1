$ErrorActionPreference = "Stop"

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

$dbPass = Read-PlainSecret "Masukkan Database Password blastsafe-app (read-only diagnosis)"

try {
  $env:PGPASSWORD = $dbPass
  $sql = @"
SELECT json_build_object(
  'now_utc', NOW(),
  'cron_job_meta', (
    SELECT row_to_json(j) FROM (
      SELECT jobid, jobname, schedule, nodename, nodeport, database, username, active
      FROM cron.job
      WHERE jobname = 'blastsafe_ai_outbox_worker'
    ) j
  ),
  'cron_run_details', (
    SELECT COALESCE(json_agg(r), '[]'::json) FROM (
      SELECT d.runid, d.jobid, d.status, d.return_message, d.start_time, d.end_time
      FROM cron.job_run_details d
      JOIN cron.job j ON j.jobid = d.jobid
      WHERE j.jobname = 'blastsafe_ai_outbox_worker'
      ORDER BY d.start_time DESC
      LIMIT 10
    ) r
  ),
  'pg_net_responses', (
    SELECT COALESCE(json_agg(n), '[]'::json) FROM (
      SELECT id, status_code, left(COALESCE(content, ''), 300) AS body_preview, error_msg, timed_out, created
      FROM net._http_response
      ORDER BY created DESC
      LIMIT 10
    ) n
  ),
  'pg_net_queue_count', (
    SELECT CASE WHEN to_regclass('net.http_request_queue') IS NOT NULL
      THEN (SELECT count(*) FROM net.http_request_queue)
      ELSE NULL END
  )
)::text;
"@
  $res = $sql | docker run --rm --pull never --entrypoint psql -i -e PGPASSWORD $pgImage "$conn" -w -q -t -A -v ON_ERROR_STOP=1
  if ($LASTEXITCODE -ne 0) {
    throw "Diagnosis read-only gagal (exit=$LASTEXITCODE)."
  }
  Write-Output $res
} finally {
  $env:PGPASSWORD = $null
}
