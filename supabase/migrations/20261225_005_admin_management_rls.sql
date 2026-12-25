-- =============================================================================
-- BlastSafe 2.0 — Phase 6 Admin Management, Shelter Guards & RBAC RLS (HARDENED)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- 1. Policies Admin (Append-Only Audit Logs + RBAC)
DO $$
BEGIN
  DROP POLICY IF EXISTS "Only active admins update district statuses" ON public.district_statuses;
  CREATE POLICY "Only active admins update district statuses"
    ON public.district_statuses FOR ALL
    USING (public.is_active_admin())
    WITH CHECK (public.is_active_admin());

  DROP POLICY IF EXISTS "Public read district status history" ON public.district_status_history;
  CREATE POLICY "Public read district status history"
    ON public.district_status_history FOR SELECT
    USING (true);

  DROP POLICY IF EXISTS "Only active admins insert district status history" ON public.district_status_history;
  CREATE POLICY "Only active admins insert district status history"
    ON public.district_status_history FOR INSERT
    WITH CHECK (public.is_active_admin() AND auth.uid() = actor_id);

  DROP POLICY IF EXISTS "Only active admins manage cctv cameras" ON public.cctv_cameras;
  CREATE POLICY "Only active admins manage cctv cameras"
    ON public.cctv_cameras FOR ALL
    USING (public.is_active_admin())
    WITH CHECK (public.is_active_admin());

  -- Audit logs bersifat append-only (hanya SELECT & INSERT oleh admin aktif; UPDATE/DELETE diblokir)
  DROP POLICY IF EXISTS "Only active admins read and insert audit logs" ON public.admin_audit_logs;
  CREATE POLICY "Only active admins read audit logs"
    ON public.admin_audit_logs FOR SELECT
    USING (public.is_active_admin());

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'admin_audit_logs' AND policyname = 'Only active admins insert audit logs'
  ) THEN
    CREATE POLICY "Only active admins insert audit logs"
      ON public.admin_audit_logs FOR INSERT
      WITH CHECK (public.is_active_admin() AND auth.uid() = actor_id);
  END IF;
END $$;

-- 2. Trigger database pada tabel legacy `shelter` (validasi kapasitas & larang hapus jika ada pengungsi)
CREATE OR REPLACE FUNCTION public.guard_shelter_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD."currentOccupancy" > 0 THEN
      RAISE EXCEPTION 'Cannot delete shelter % while housing % occupants', OLD.name, OLD."currentOccupancy";
    END IF;
    RETURN OLD;
  END IF;

  IF NEW.capacity <= 0 THEN
    RAISE EXCEPTION 'Shelter capacity must be greater than 0';
  END IF;
  IF NEW."currentOccupancy" < 0 OR NEW."currentOccupancy" > NEW.capacity THEN
    RAISE EXCEPTION 'Shelter occupancy (%) must be between 0 and capacity (%)', NEW."currentOccupancy", NEW.capacity;
  END IF;
  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.shelter') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_guard_shelter_integrity ON public.shelter;
    CREATE TRIGGER trg_guard_shelter_integrity
      BEFORE INSERT OR UPDATE OR DELETE ON public.shelter
      FOR EACH ROW EXECUTE FUNCTION public.guard_shelter_integrity();
  END IF;
END $$;

-- 3. RPC Atomik: Perubahan Status Banjir Kecamatan (Alasan wajib + Histori + Audit Log)
CREATE OR REPLACE FUNCTION public.admin_update_district_status(
  p_district_id TEXT,
  p_new_level TEXT,
  p_reason TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_prev_level TEXT;
  v_admin_name TEXT;
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  IF p_new_level NOT IN ('aman', 'waspada', 'siaga', 'bahaya') THEN
    RAISE EXCEPTION 'Invalid flood level: %', p_new_level;
  END IF;

  IF LENGTH(TRIM(COALESCE(p_reason, ''))) = 0 THEN
    RAISE EXCEPTION 'Reason is required for district status change';
  END IF;

  SELECT level INTO v_prev_level
  FROM public.district_statuses
  WHERE district_id = p_district_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'District % not found', p_district_id;
  END IF;

  SELECT display_name INTO v_admin_name FROM public.profiles WHERE id = auth.uid();

  UPDATE public.district_statuses
  SET level = p_new_level,
      note = TRIM(p_reason),
      updated_by = auth.uid(),
      updated_by_name = COALESCE(v_admin_name, 'Admin'),
      updated_at = NOW()
  WHERE district_id = p_district_id;

  INSERT INTO public.district_status_history (
    district_id, previous_level, new_level, reason, actor_id
  ) VALUES (
    p_district_id, v_prev_level, p_new_level, TRIM(p_reason), auth.uid()
  );

  INSERT INTO public.admin_audit_logs (
    actor_id, action, target_type, target_id, reason, before_state, after_state
  ) VALUES (
    auth.uid(),
    'update_district_status',
    'district',
    p_district_id,
    TRIM(p_reason),
    jsonb_build_object('level', v_prev_level),
    jsonb_build_object('level', p_new_level)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_district_status(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_update_district_status(TEXT, TEXT, TEXT) TO authenticated, service_role;

-- 4. RPC Atomik: Blokir / Buka Blokir Akun Warga (Wajib alasan + Cegah self-block)
CREATE OR REPLACE FUNCTION public.admin_set_user_account_status(
  p_target_user_id UUID,
  p_new_status TEXT,
  p_reason TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_before TEXT;
  v_target_role TEXT;
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  IF p_target_user_id = auth.uid() THEN
    RAISE EXCEPTION 'Forbidden: administrator cannot change own account status';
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

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Target user % not found', p_target_user_id;
  END IF;

  SELECT role INTO v_target_role
  FROM public.user_roles
  WHERE user_id = p_target_user_id;

  IF v_target_role = 'admin' THEN
    RAISE EXCEPTION 'Forbidden: cannot block/unblock another administrator via app RPC';
  END IF;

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
    TRIM(p_reason),
    jsonb_build_object('account_status', v_before),
    jsonb_build_object('account_status', p_new_status)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_set_user_account_status(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_user_account_status(UUID, TEXT, TEXT) TO authenticated, service_role;
