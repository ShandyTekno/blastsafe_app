-- BlastSafe 2.0 — Fase 7: Notifications, User Preferences, Device Tokens (FCM) & Admin Broadcast
-- Non-destruktif; JANGAN terapkan ke database produksi sebelum ditinjau & disetujui.

CREATE TABLE IF NOT EXISTS public.notifications (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  category TEXT NOT NULL CHECK (category IN ('peringatan', 'kejadianSekitar', 'aktivitas')),
  priority TEXT NOT NULL DEFAULT 'normal' CHECK (priority IN ('normal', 'penting', 'darurat')),
  is_public_broadcast BOOLEAN NOT NULL DEFAULT false,
  recipient_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  target_district_ids TEXT[] NOT NULL DEFAULT '{}',
  deep_link_type TEXT NOT NULL DEFAULT 'announcement',
  deep_link_target_id TEXT,
  dedupe_key TEXT,
  is_read BOOLEAN NOT NULL DEFAULT false,
  is_deleted BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_notifications_dedupe_recipient
  ON public.notifications (dedupe_key, recipient_user_id)
  WHERE dedupe_key IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.user_notification_preferences (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  official_alerts BOOLEAN NOT NULL DEFAULT true,
  nearby_incidents BOOLEAN NOT NULL DEFAULT true,
  social_activity BOOLEAN NOT NULL DEFAULT true,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.user_device_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  token TEXT NOT NULL,
  platform TEXT NOT NULL DEFAULT 'android',
  is_active BOOLEAN NOT NULL DEFAULT true,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at TIMESTAMPTZ
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_user_device_tokens_user_token
  ON public.user_device_tokens (user_id, token);

CREATE TABLE IF NOT EXISTS public.broadcast_campaigns (
  id TEXT PRIMARY KEY,
  idempotency_key TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'peringatan',
  priority TEXT NOT NULL DEFAULT 'penting',
  target_all_users BOOLEAN NOT NULL DEFAULT true,
  target_district_ids TEXT[] NOT NULL DEFAULT '{}',
  created_by UUID REFERENCES auth.users(id),
  created_by_name TEXT NOT NULL,
  delivery_status TEXT NOT NULL DEFAULT 'inAppOnlyFcmUnconfigured',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_notification_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.broadcast_campaigns ENABLE ROW LEVEL SECURITY;

-- Publik hanya boleh membaca broadcast publik; user hanya membaca notifikasi miliknya.
CREATE POLICY "notifications_read_public_or_owner"
  ON public.notifications FOR SELECT
  USING (is_public_broadcast = true OR auth.uid() = recipient_user_id);

CREATE POLICY "notifications_update_owner"
  ON public.notifications FOR UPDATE
  USING (auth.uid() = recipient_user_id)
  WITH CHECK (auth.uid() = recipient_user_id);

-- Hanya admin berwenang yang dapat membuat broadcast resmi.
CREATE POLICY "broadcast_admin_only"
  ON public.broadcast_campaigns FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = auth.uid() AND p.role = 'admin' AND p.account_status = 'active'
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = auth.uid() AND p.role = 'admin' AND p.account_status = 'active'
    )
  );

CREATE POLICY "prefs_owner_only"
  ON public.user_notification_preferences FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "device_tokens_owner_only"
  ON public.user_device_tokens FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
