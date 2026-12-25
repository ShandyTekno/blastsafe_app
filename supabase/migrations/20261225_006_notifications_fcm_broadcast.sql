-- =============================================================================
-- BlastSafe 2.0 — Phase 7 Notifications, District Targeting, FCM & Broadcast (Fase 8A.2)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- 1. Konten Notifikasi Bersama / Targeted / Personal (Immutable oleh warga)
CREATE TABLE IF NOT EXISTS public.notifications (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL CHECK (LENGTH(TRIM(title)) > 0),
  body TEXT NOT NULL CHECK (LENGTH(TRIM(body)) > 0),
  category TEXT NOT NULL CHECK (category IN ('peringatan', 'kejadianSekitar', 'aktivitas')),
  priority TEXT NOT NULL DEFAULT 'normal' CHECK (priority IN ('normal', 'penting', 'darurat')),
  is_public_broadcast BOOLEAN NOT NULL DEFAULT FALSE,
  recipient_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  target_all_users BOOLEAN NOT NULL DEFAULT TRUE,
  target_district_ids TEXT[] NOT NULL DEFAULT '{}',
  deep_link_type TEXT NOT NULL DEFAULT 'announcement'
    CHECK (deep_link_type IN ('report', 'comment', 'shelter', 'district', 'announcement')),
  deep_link_target_id TEXT,
  dedupe_key TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_notif_scope CHECK (
    (is_public_broadcast = TRUE AND recipient_user_id IS NULL)
    OR (is_public_broadcast = FALSE AND recipient_user_id IS NOT NULL)
  )
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_notifications_dedupe_recipient
  ON public.notifications (dedupe_key, recipient_user_id)
  WHERE dedupe_key IS NOT NULL AND recipient_user_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_notifications_dedupe_public
  ON public.notifications (dedupe_key)
  WHERE dedupe_key IS NOT NULL AND recipient_user_id IS NULL;

-- 2. Status Inbox Per-Pengguna (Terpisah dari konten notifikasi bersama)
CREATE TABLE IF NOT EXISTS public.user_notification_states (
  notification_id TEXT NOT NULL REFERENCES public.notifications(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (notification_id, user_id)
);

-- 3. Preferensi & Token Perangkat FCM
CREATE TABLE IF NOT EXISTS public.user_notification_preferences (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  official_alerts BOOLEAN NOT NULL DEFAULT TRUE,
  nearby_incidents BOOLEAN NOT NULL DEFAULT TRUE,
  social_activity BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.user_device_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  token TEXT NOT NULL CHECK (LENGTH(TRIM(token)) > 0),
  platform TEXT NOT NULL DEFAULT 'android' CHECK (platform IN ('android', 'ios', 'web')),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  revoked_at TIMESTAMPTZ
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_user_device_tokens_user_token
  ON public.user_device_tokens (user_id, token);

-- 4. Kampanye Broadcast Admin
CREATE TABLE IF NOT EXISTS public.broadcast_campaigns (
  id TEXT PRIMARY KEY,
  idempotency_key TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL CHECK (LENGTH(TRIM(title)) > 0),
  message TEXT NOT NULL CHECK (LENGTH(TRIM(message)) > 0),
  category TEXT NOT NULL DEFAULT 'peringatan' CHECK (category IN ('peringatan', 'kejadianSekitar')),
  priority TEXT NOT NULL DEFAULT 'penting' CHECK (priority IN ('normal', 'penting', 'darurat')),
  target_all_users BOOLEAN NOT NULL DEFAULT TRUE,
  target_district_ids TEXT[] NOT NULL DEFAULT '{}',
  created_by UUID NOT NULL REFERENCES auth.users(id),
  created_by_name TEXT NOT NULL,
  delivery_status TEXT NOT NULL DEFAULT 'inAppOnlyFcmUnconfigured',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_broadcast_target CHECK (
    target_all_users = TRUE OR cardinality(target_district_ids) > 0
  )
);

-- 5. Trigger: Laporan belum published TIDAK boleh memicu notifikasi kejadian publik
CREATE OR REPLACE FUNCTION public.guard_notification_report_published()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF NEW.category = 'kejadianSekitar'
     AND NEW.deep_link_type = 'report'
     AND NEW.deep_link_target_id IS NOT NULL THEN
    IF NOT public.is_public_report(NEW.deep_link_target_id) THEN
      RAISE EXCEPTION 'Unpublished report % cannot trigger public incident notification', NEW.deep_link_target_id;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_notification_report_published ON public.notifications;
CREATE TRIGGER trg_guard_notification_report_published
  BEFORE INSERT ON public.notifications
  FOR EACH ROW EXECUTE FUNCTION public.guard_notification_report_published();

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_notification_states ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_notification_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.broadcast_campaigns ENABLE ROW LEVEL SECURITY;

-- 6. RLS Policies (Memisahkan pengumuman publik umum vs broadcast bertarget kecamatan)
DO $$
BEGIN
  DROP POLICY IF EXISTS "notifications_read_public_or_owner" ON public.notifications;
  CREATE POLICY "notifications_read_public_or_owner"
    ON public.notifications FOR SELECT
    USING (
      (is_public_broadcast = TRUE AND target_all_users = TRUE)
      OR (
        is_public_broadcast = TRUE
        AND target_all_users = FALSE
        AND EXISTS (
          SELECT 1 FROM public.profiles p
          WHERE p.id = auth.uid()
            AND p.domicile_district_id = ANY(notifications.target_district_ids)
        )
      )
      OR auth.uid() = recipient_user_id
      OR public.is_active_admin()
    );

  DROP POLICY IF EXISTS "user_notification_states_owner_only" ON public.user_notification_states;
  CREATE POLICY "user_notification_states_owner_only"
    ON public.user_notification_states FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

  -- Kunci tabel legacy `notifikasi`: baca publik tetap jalan, mutasi HANYA admin aktif
  IF to_regclass('public.notifikasi') IS NOT NULL THEN
    ALTER TABLE public.notifikasi ENABLE ROW LEVEL SECURITY;
    DROP POLICY IF EXISTS "Akses Publik Notifikasi" ON public.notifikasi;
    DROP POLICY IF EXISTS "Public read legacy notifikasi" ON public.notifikasi;
    CREATE POLICY "Public read legacy notifikasi"
      ON public.notifikasi FOR SELECT
      USING (true);
    DROP POLICY IF EXISTS "Only admins manage legacy notifikasi" ON public.notifikasi;
    CREATE POLICY "Only admins manage legacy notifikasi"
      ON public.notifikasi FOR ALL
      USING (public.is_active_admin())
      WITH CHECK (public.is_active_admin());
  END IF;

  DROP POLICY IF EXISTS "broadcast_admin_only" ON public.broadcast_campaigns;
  CREATE POLICY "broadcast_admin_only"
    ON public.broadcast_campaigns FOR SELECT
    USING (public.is_active_admin());

  DROP POLICY IF EXISTS "prefs_owner_only" ON public.user_notification_preferences;
  CREATE POLICY "prefs_owner_only"
    ON public.user_notification_preferences FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

  DROP POLICY IF EXISTS "device_tokens_owner_only" ON public.user_device_tokens;
  CREATE POLICY "device_tokens_owner_only"
    ON public.user_device_tokens FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);
END $$;

-- 7. RPC Registrasi Token Perangkat Aman (mencabut kepemilikan token aktif dari akun lain di perangkat yang sama)
CREATE OR REPLACE FUNCTION public.register_device_token(
  p_token TEXT,
  p_platform TEXT DEFAULT 'android'
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF LENGTH(TRIM(COALESCE(p_token, ''))) = 0 THEN
    RAISE EXCEPTION 'Device token is required';
  END IF;

  UPDATE public.user_device_tokens
  SET is_active = FALSE,
      revoked_at = NOW()
  WHERE token = p_token
    AND user_id <> auth.uid()
    AND is_active = TRUE;

  INSERT INTO public.user_device_tokens (user_id, token, platform, is_active, updated_at, revoked_at)
  VALUES (auth.uid(), p_token, p_platform, TRUE, NOW(), NULL)
  ON CONFLICT (user_id, token) DO UPDATE
  SET is_active = TRUE,
      platform = EXCLUDED.platform,
      updated_at = NOW(),
      revoked_at = NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.register_device_token(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_device_token(TEXT, TEXT) TO authenticated, service_role;

-- 8. RPC Atomik & Idempoten untuk Broadcast Resmi Administrator
-- delivery_status ditentukan oleh backend; target kecamatan divalidasi terhadap public.districts.
DROP FUNCTION IF EXISTS public.admin_send_broadcast(TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT[], TEXT);
CREATE OR REPLACE FUNCTION public.admin_send_broadcast(
  p_idempotency_key TEXT,
  p_title TEXT,
  p_message TEXT,
  p_category TEXT DEFAULT 'peringatan',
  p_priority TEXT DEFAULT 'penting',
  p_target_all_users BOOLEAN DEFAULT TRUE,
  p_target_district_ids TEXT[] DEFAULT '{}'
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_existing_id TEXT;
  v_campaign_id TEXT;
  v_admin_name TEXT;
  v_valid_count INTEGER;
  v_delivery_status TEXT;
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  IF LENGTH(TRIM(COALESCE(p_idempotency_key, ''))) = 0 THEN
    RAISE EXCEPTION 'idempotency_key is required';
  END IF;

  IF NOT p_target_all_users THEN
    IF COALESCE(cardinality(p_target_district_ids), 0) = 0 THEN
      RAISE EXCEPTION 'Target districts are required when target_all_users is false';
    END IF;
    SELECT COUNT(*) INTO v_valid_count
    FROM public.districts
    WHERE id = ANY(p_target_district_ids);

    IF v_valid_count <> cardinality(p_target_district_ids) THEN
      RAISE EXCEPTION 'One or more target_district_ids do not exist in public.districts';
    END IF;
  END IF;

  SELECT id INTO v_existing_id
  FROM public.broadcast_campaigns
  WHERE idempotency_key = p_idempotency_key;

  IF FOUND THEN
    RETURN v_existing_id;
  END IF;

  v_campaign_id := 'bc_' || replace(gen_random_uuid()::text, '-', '');
  SELECT display_name INTO v_admin_name FROM public.profiles WHERE id = auth.uid();

  -- Status pengiriman ditentukan backend (jujur: FCM belum aktif)
  v_delivery_status := 'inAppOnlyFcmUnconfigured';

  INSERT INTO public.broadcast_campaigns (
    id, idempotency_key, title, message, category, priority,
    target_all_users, target_district_ids, created_by, created_by_name, delivery_status
  ) VALUES (
    v_campaign_id, p_idempotency_key, TRIM(p_title), TRIM(p_message), p_category, p_priority,
    p_target_all_users, COALESCE(p_target_district_ids, '{}'), auth.uid(), COALESCE(v_admin_name, 'Admin'), v_delivery_status
  );

  INSERT INTO public.notifications (
    id, title, body, category, priority, is_public_broadcast, recipient_user_id,
    target_all_users, target_district_ids, deep_link_type, deep_link_target_id, dedupe_key
  ) VALUES (
    'notif_' || v_campaign_id, TRIM(p_title), TRIM(p_message), p_category, p_priority, TRUE, NULL,
    p_target_all_users, COALESCE(p_target_district_ids, '{}'), 'announcement', v_campaign_id, 'broadcast_' || p_idempotency_key
  );

  INSERT INTO public.admin_audit_logs (
    actor_id, action, target_type, target_id, reason, after_state
  ) VALUES (
    auth.uid(),
    'send_broadcast',
    'broadcast',
    v_campaign_id,
    TRIM(p_title),
    jsonb_build_object(
      'target_all_users', p_target_all_users,
      'target_district_ids', COALESCE(p_target_district_ids, '{}'),
      'priority', p_priority,
      'delivery_status', v_delivery_status
    )
  );

  RETURN v_campaign_id;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_send_broadcast(TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_send_broadcast(TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT[]) TO authenticated, service_role;
