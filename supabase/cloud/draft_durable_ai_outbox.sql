-- supabase/cloud/draft_durable_ai_outbox.sql
-- DRAFT LOKAL (BELUM DITERAPKAN KE CLOUD) — Solusi Durable Server-Side Job Outbox.
-- Menggantikan pemicuan client-side `unawaited(...)` ketika AI untuk laporan warga
-- disetujui untuk produksi di masa depan (membutuhkan pg_cron / pg_net atau worker service_role).

CREATE TABLE IF NOT EXISTS private.ai_moderation_outbox (
  id BIGSERIAL PRIMARY KEY,
  report_id TEXT NOT NULL UNIQUE REFERENCES public.report_capture_metadata(report_id) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'dispatched', 'completed', 'failed')),
  attempts INTEGER NOT NULL DEFAULT 0,
  last_error TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

REVOKE ALL ON TABLE private.ai_moderation_outbox FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.enqueue_ai_moderation_on_finalize()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.publication_state = 'pending_validation'
     AND (OLD.publication_state IS DISTINCT FROM 'pending_validation') THEN
    INSERT INTO private.ai_moderation_outbox (report_id, status)
    VALUES (NEW.report_id, 'queued')
    ON CONFLICT (report_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enqueue_ai_moderation_on_finalize() FROM PUBLIC, anon, authenticated;
