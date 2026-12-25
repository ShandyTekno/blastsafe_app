-- =============================================================================
-- BlastSafe 2.0 — Phase 6 Admin Management, Shelter Guards & RBAC RLS (Fase 8A.2)
-- Status: BELUM DITERAPKAN ke database produksi.
-- Review & persetujuan pemilik wajib sebelum dijalankan di Supabase SQL Editor.
-- =============================================================================

-- 1. Policies Admin (Idempoten penuh, cabut INSERT langsung ke audit log & bypass wilayah)
DO $$
BEGIN
  -- district_statuses: hanya SELECT publik; mutasi WAJIB lewat RPC admin_update_district_status()
  DROP POLICY IF EXISTS "Only active admins update district statuses" ON public.district_statuses;

  DROP POLICY IF EXISTS "Public read district status history" ON public.district_status_history;
  CREATE POLICY "Public read district status history"
    ON public.district_status_history FOR SELECT
    USING (true);

  DROP POLICY IF EXISTS "Only active admins insert district status history" ON public.district_status_history;

  -- Kunci tabel legacy `app_status` agar tidak menjadi jalur bypass perubahan status wilayah
  IF to_regclass('public.app_status') IS NOT NULL THEN
    DROP POLICY IF EXISTS "Public Access App Status" ON public.app_status;
    DROP POLICY IF EXISTS "Public read app_status" ON public.app_status;
    CREATE POLICY "Public read app_status"
      ON public.app_status FOR SELECT
      USING (true);
  END IF;

  -- Kunci tabel legacy `shelter`: SELECT publik, mutasi HANYA admin aktif
  IF to_regclass('public.shelter') IS NOT NULL THEN
    DROP POLICY IF EXISTS "Akses Publik Shelter" ON public.shelter;
    DROP POLICY IF EXISTS "Public read shelters" ON public.shelter;
    DROP POLICY IF EXISTS "Public read shelter" ON public.shelter;
    CREATE POLICY "Public read shelter"
      ON public.shelter FOR SELECT
      USING (true);

    DROP POLICY IF EXISTS "Only active admins manage shelter" ON public.shelter;
    CREATE POLICY "Only active admins manage shelter"
      ON public.shelter FOR ALL
      USING (public.is_active_admin())
      WITH CHECK (public.is_active_admin());
  END IF;

  DROP POLICY IF EXISTS "Only active admins manage cctv cameras" ON public.cctv_cameras;
  CREATE POLICY "Only active admins manage cctv cameras"
    ON public.cctv_cameras FOR ALL
    USING (public.is_active_admin())
    WITH CHECK (public.is_active_admin());

  -- Audit logs: HANYA SELECT untuk admin aktif. INSERT langsung dari client DICABUT;
  -- seluruh catatan audit wajib dihasilkan melalui RPC SECURITY DEFINER backend.
  DROP POLICY IF EXISTS "Only active admins read and insert audit logs" ON public.admin_audit_logs;
  DROP POLICY IF EXISTS "Only active admins read audit logs" ON public.admin_audit_logs;
  DROP POLICY IF EXISTS "Only active admins insert audit logs" ON public.admin_audit_logs;
  CREATE POLICY "Only active admins read audit logs"
    ON public.admin_audit_logs FOR SELECT
    USING (public.is_active_admin());
END $$;

-- 2. Trigger database pada tabel legacy `shelter` (validasi kapasitas & larang hapus jika ada pengungsi)
CREATE OR REPLACE FUNCTION public.guard_shelter_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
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

-- 4. RPC Atomik: Blokir / Buka Blokir Akun Warga (GUC guard + cegah self-block & sesama admin)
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

  INSERT INTO private.rpc_context (tx_id, scope)
  VALUES (txid_current(), 'admin_profile_mutation')
  ON CONFLICT DO NOTHING;

  UPDATE public.profiles
  SET account_status = p_new_status,
      updated_at = NOW()
  WHERE id = p_target_user_id;

  DELETE FROM private.rpc_context
  WHERE tx_id = txid_current() AND scope = 'admin_profile_mutation';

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

-- 5. RPC Admin-Only: Daftar Pengguna Lengkap (termasuk status verifikasi email & role)
CREATE OR REPLACE FUNCTION public.admin_list_users()
RETURNS TABLE (
  user_id UUID,
  display_name TEXT,
  username TEXT,
  email TEXT,
  email_verified BOOLEAN,
  account_status TEXT,
  role TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  IF NOT public.is_active_admin() THEN
    RAISE EXCEPTION 'Forbidden: active admin required';
  END IF;

  RETURN QUERY
  SELECT
    p.id AS user_id,
    p.display_name,
    p.username,
    u.email::text,
    (u.email_confirmed_at IS NOT NULL) AS email_verified,
    p.account_status,
    COALESCE(ur.role, 'citizen') AS role,
    p.created_at
  FROM public.profiles p
  INNER JOIN auth.users u ON u.id = p.id
  LEFT JOIN public.user_roles ur ON ur.user_id = p.id
  ORDER BY p.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_users() TO authenticated, service_role;
