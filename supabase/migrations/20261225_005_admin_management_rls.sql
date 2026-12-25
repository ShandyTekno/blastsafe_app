-- =============================================================================
-- BlastSafe 2.0 — Phase 6 Admin Management & RBAC RLS (DRAFT)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- Pastikan kolom tambahan untuk audit & status wilayah tersedia (non-destruktif)
ALTER TABLE public.district_statuses
  ADD COLUMN IF NOT EXISTS updated_by_name TEXT DEFAULT '';

-- Pastikan hanya Admin aktif berwenang yang dapat mengubah status banjir kecamatan
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'district_statuses'
      AND policyname = 'Only active admins update district statuses'
  ) THEN
    CREATE POLICY "Only active admins update district statuses"
      ON public.district_statuses FOR ALL
      USING (public.is_active_admin())
      WITH CHECK (public.is_active_admin());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'district_status_history'
      AND policyname = 'Public read district status history'
  ) THEN
    CREATE POLICY "Public read district status history"
      ON public.district_status_history FOR SELECT
      USING (true);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'district_status_history'
      AND policyname = 'Only active admins insert district status history'
  ) THEN
    CREATE POLICY "Only active admins insert district status history"
      ON public.district_status_history FOR INSERT
      WITH CHECK (public.is_active_admin() AND auth.uid() = actor_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'cctv_cameras'
      AND policyname = 'Only active admins manage cctv cameras'
  ) THEN
    CREATE POLICY "Only active admins manage cctv cameras"
      ON public.cctv_cameras FOR ALL
      USING (public.is_active_admin())
      WITH CHECK (public.is_active_admin());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'admin_audit_logs'
      AND policyname = 'Only active admins read and insert audit logs'
  ) THEN
    CREATE POLICY "Only active admins read and insert audit logs"
      ON public.admin_audit_logs FOR ALL
      USING (public.is_active_admin())
      WITH CHECK (public.is_active_admin() AND auth.uid() = actor_id);
  END IF;
END $$;

-- RPC atomik blokir / buka blokir akun warga oleh Admin (wajib alasan + audit)
CREATE OR REPLACE FUNCTION public.admin_set_user_account_status(
  p_target_user_id UUID,
  p_new_status TEXT,
  p_reason TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_before TEXT;
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  IF p_new_status NOT IN ('active', 'blocked') THEN
    RAISE EXCEPTION 'Invalid account status: %', p_new_status;
  END IF;

  IF LENGTH(TRIM(COALESCE(p_reason, ''))) = 0 THEN
    RAISE EXCEPTION 'Reason is required';
  END IF;

  SELECT account_status INTO v_before
  FROM public.profiles
  WHERE id = p_target_user_id
  FOR UPDATE;

  UPDATE public.profiles
  SET account_status = p_new_status,
      updated_at = NOW()
  WHERE id = p_target_user_id;

  INSERT INTO public.admin_audit_logs (
    actor_id, action, target_type, target_id, reason, before_state, after_state
  ) VALUES (
    auth.uid(),
    CASE WHEN p_new_status = 'blocked' THEN 'block_user' ELSE 'unblock_user' END,
    'profile',
    p_target_user_id::text,
    p_reason,
    jsonb_build_object('account_status', v_before),
    jsonb_build_object('account_status', p_new_status)
  );
END;
$$;
