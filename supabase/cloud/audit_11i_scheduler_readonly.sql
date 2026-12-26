-- ============================================================================
-- BlastSafe 2.0 — Read-Only Audit Scheduler 11I (pg_cron, pg_net, pgcrypto, Vault)
-- Aman dijalankan meskipun cron.job / vault.secrets belum ada.
-- TIDAK mengubah data dan TIDAK mencetak nilai secret apa pun.
-- ============================================================================

SELECT
  name,
  default_version,
  installed_version
FROM pg_available_extensions
WHERE name IN ('pg_cron', 'pg_net', 'pgcrypto', 'supabase_vault')
ORDER BY name;

SELECT
  extname,
  extversion
FROM pg_extension
WHERE extname IN ('pg_cron', 'pg_net', 'pgcrypto', 'supabase_vault')
ORDER BY extname;

SELECT
  to_regclass('cron.job') IS NOT NULL AS has_cron_job_table,
  to_regclass('vault.secrets') IS NOT NULL AS has_vault_secrets_table,
  to_regclass('vault.decrypted_secrets') IS NOT NULL AS has_vault_decrypted_secrets_view,
  to_regclass('private.ai_moderation_outbox') IS NOT NULL AS has_outbox_table;

DO $$
DECLARE
  v_job_exists boolean := false;
  v_job_active boolean := false;
  v_job_schedule text := NULL;
  v_vault_has_worker_secret boolean := false;
BEGIN
  IF to_regclass('cron.job') IS NOT NULL THEN
    EXECUTE 'SELECT true, active, schedule FROM cron.job WHERE jobname = $1 LIMIT 1'
    INTO v_job_exists, v_job_active, v_job_schedule
    USING 'blastsafe_ai_outbox_worker';
  END IF;

  IF to_regclass('vault.secrets') IS NOT NULL THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM vault.secrets WHERE name = $1)'
    INTO v_vault_has_worker_secret
    USING 'ai_outbox_worker_secret';
  END IF;

  RAISE NOTICE 'cron_job_exists=%, cron_job_active=%, cron_schedule=%, vault_has_worker_secret=%',
    COALESCE(v_job_exists, false),
    COALESCE(v_job_active, false),
    COALESCE(v_job_schedule, '<none>'),
    COALESCE(v_vault_has_worker_secret, false);
END $$;
