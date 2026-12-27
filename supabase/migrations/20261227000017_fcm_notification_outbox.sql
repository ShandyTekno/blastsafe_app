-- ============================================================================
-- Migrasi 017: Durable FCM Push Outbox, Preferensi Default & Event Triggers
-- Fase 15E.1 — Aman, fail-closed, anti-duplikasi, anti-resend historis.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;

-- 1. Backfill & auto-create default user_notification_preferences
INSERT INTO public.user_notification_preferences (
  user_id, official_alerts, nearby_incidents, social_activity
)
SELECT id, TRUE, TRUE, TRUE
FROM auth.users
ON CONFLICT (user_id) DO NOTHING;

CREATE OR REPLACE FUNCTION private.ensure_default_notification_preferences()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.user_notification_preferences (
    user_id, official_alerts, nearby_incidents, social_activity
  )
  VALUES (NEW.id, TRUE, TRUE, TRUE)
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_default_notif_prefs_on_user ON auth.users;
CREATE TRIGGER trg_default_notif_prefs_on_user
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION private.ensure_default_notification_preferences();

-- 2. Durable Outbox Table
CREATE TABLE IF NOT EXISTS private.fcm_push_outbox (
  id BIGSERIAL PRIMARY KEY,
  event_type TEXT NOT NULL,
  target_user_ids UUID[], -- NULL hanya untuk broadcast Admin yang sah
  target_district_ids TEXT[] NOT NULL DEFAULT '{}',
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  notification_type TEXT NOT NULL DEFAULT 'official_alerts'
    CHECK (notification_type IN ('official_alerts', 'nearby_incidents', 'social_activity')),
  deep_link_type TEXT NOT NULL DEFAULT 'announcement'
    CHECK (deep_link_type IN ('report', 'comment', 'shelter', 'district', 'announcement')),
  deep_link_target_id TEXT NOT NULL DEFAULT '',
  dedupe_key TEXT NOT NULL UNIQUE,
  status TEXT NOT NULL DEFAULT 'queued'
    CHECK (status IN ('queued', 'processing', 'sent', 'skipped', 'failed')),
  attempts INT NOT NULL DEFAULT 0,
  fencing_token BIGINT NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  next_retry_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_error TEXT,
  sent_count INT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_fcm_outbox_ready
  ON private.fcm_push_outbox (status, next_retry_at, locked_until)
  WHERE status IN ('queued', 'failed', 'processing');

REVOKE ALL ON TABLE private.fcm_push_outbox FROM PUBLIC, anon, authenticated;

-- 3. Trigger: Broadcast Campaign Admin (hanya tindakan Admin sah via RLS)
CREATE OR REPLACE FUNCTION private.enqueue_fcm_on_broadcast_campaign()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_notif_type TEXT := 'official_alerts';
BEGIN
  IF NEW.category = 'kejadianSekitar' THEN
    v_notif_type := 'nearby_incidents';
  END IF;

  INSERT INTO private.fcm_push_outbox (
    event_type,
    target_user_ids,
    target_district_ids,
    title,
    body,
    notification_type,
    deep_link_type,
    deep_link_target_id,
    dedupe_key
  ) VALUES (
    'broadcast_campaign',
    NULL,
    CASE WHEN NEW.target_all_users THEN '{}'::TEXT[] ELSE COALESCE(NEW.target_district_ids, '{}'::TEXT[]) END,
    COALESCE(NULLIF(trim(NEW.title), ''), 'Pengumuman Resmi BlastSafe'),
    COALESCE(NULLIF(trim(NEW.message), ''), 'Terdapat pembaruan informasi wilayah.'),
    v_notif_type,
    'announcement',
    COALESCE(NEW.id::text, ''),
    'bc_' || COALESCE(NULLIF(trim(NEW.idempotency_key), ''), NEW.id::text)
  )
  ON CONFLICT (dedupe_key) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enqueue_fcm_broadcast_campaign ON public.broadcast_campaigns;
CREATE TRIGGER trg_enqueue_fcm_broadcast_campaign
AFTER INSERT ON public.broadcast_campaigns
FOR EACH ROW
EXECUTE FUNCTION private.enqueue_fcm_on_broadcast_campaign();

-- 4. Trigger: Notifikasi Personal Pengguna (hanya recipient_user_id NOT NULL)
CREATE OR REPLACE FUNCTION private.enqueue_fcm_on_user_notification()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_notif_type TEXT := 'social_activity';
BEGIN
  IF NEW.recipient_user_id IS NULL THEN
    -- Broadcast publik ditangani melalui broadcast_campaigns oleh Admin sah.
    RETURN NEW;
  END IF;

  IF NEW.category = 'peringatan' THEN
    v_notif_type := 'official_alerts';
  ELSIF NEW.category = 'kejadianSekitar' THEN
    v_notif_type := 'nearby_incidents';
  END IF;

  INSERT INTO private.fcm_push_outbox (
    event_type,
    target_user_ids,
    title,
    body,
    notification_type,
    deep_link_type,
    deep_link_target_id,
    dedupe_key
  ) VALUES (
    'user_notification',
    ARRAY[NEW.recipient_user_id],
    COALESCE(NULLIF(trim(NEW.title), ''), 'Pembaruan BlastSafe'),
    COALESCE(NULLIF(trim(NEW.body), ''), 'Ada pembaruan pada aktivitas Anda.'),
    v_notif_type,
    COALESCE(NEW.deep_link_type, 'report'),
    COALESCE(NEW.deep_link_target_id, NEW.id::text, ''),
    'notif_' || COALESCE(NULLIF(trim(NEW.dedupe_key), ''), NEW.id::text)
  )
  ON CONFLICT (dedupe_key) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enqueue_fcm_user_notification ON public.notifications;
CREATE TRIGGER trg_enqueue_fcm_user_notification
AFTER INSERT ON public.notifications
FOR EACH ROW
EXECUTE FUNCTION private.enqueue_fcm_on_user_notification();

-- 5. Atomic Claim, Stuck Job Recovery, Stale Skip & Completion
CREATE OR REPLACE FUNCTION private.skip_stale_fcm_outbox_jobs()
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_count INT := 0;
BEGIN
  UPDATE private.fcm_push_outbox
  SET status = 'skipped',
      last_error = 'STALE_JOB_SKIPPED',
      locked_until = NULL,
      updated_at = now()
  WHERE status IN ('queued', 'failed')
    AND created_at < now() - interval '24 hours';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;

CREATE OR REPLACE FUNCTION private.claim_fcm_outbox_batch(p_limit INT DEFAULT 10)
RETURNS SETOF private.fcm_push_outbox
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM private.skip_stale_fcm_outbox_jobs();

  RETURN QUERY
  WITH picked AS (
    SELECT id
    FROM private.fcm_push_outbox
    WHERE (
      (status IN ('queued', 'failed') AND attempts < 4 AND next_retry_at <= now())
      OR (status = 'processing' AND locked_until IS NOT NULL AND locked_until < now() AND attempts < 4)
    )
    ORDER BY created_at ASC
    LIMIT GREATEST(1, LEAST(p_limit, 25))
    FOR UPDATE SKIP LOCKED
  )
  UPDATE private.fcm_push_outbox o
  SET status = 'processing',
      attempts = o.attempts + 1,
      fencing_token = o.fencing_token + 1,
      locked_until = now() + interval '3 minutes',
      updated_at = now()
  FROM picked
  WHERE o.id = picked.id
  RETURNING o.*;
END;
$$;

CREATE OR REPLACE FUNCTION private.complete_fcm_outbox_job(
  p_id BIGINT,
  p_fencing_token BIGINT,
  p_status TEXT,
  p_sent_count INT DEFAULT 0,
  p_last_error TEXT DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_updated INT := 0;
BEGIN
  IF p_status NOT IN ('sent', 'skipped', 'failed') THEN
    RAISE EXCEPTION 'Invalid outbox status: %', p_status;
  END IF;

  UPDATE private.fcm_push_outbox
  SET status = CASE
        WHEN p_status = 'failed' AND attempts >= 4 THEN 'failed'
        ELSE p_status
      END,
      sent_count = GREATEST(sent_count, COALESCE(p_sent_count, 0)),
      last_error = p_last_error,
      locked_until = NULL,
      next_retry_at = CASE
        WHEN p_status = 'failed' AND attempts < 4
          THEN now() + make_interval(mins => LEAST(30, attempts * 2))
        ELSE next_retry_at
      END,
      updated_at = now()
  WHERE id = p_id
    AND fencing_token = p_fencing_token;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated > 0;
END;
$$;

REVOKE ALL ON FUNCTION private.ensure_default_notification_preferences() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.enqueue_fcm_on_broadcast_campaign() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.enqueue_fcm_on_user_notification() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.skip_stale_fcm_outbox_jobs() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.claim_fcm_outbox_batch(INT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.complete_fcm_outbox_job(BIGINT, BIGINT, TEXT, INT, TEXT) FROM PUBLIC, anon, authenticated;
