-- ============================================================================
-- BlastSafe 2.0 — Migrasi 014: Self-Service Account Deletion & Admin MFA
-- Idempoten, non-destruktif terhadap data existing.
-- ============================================================================

-- 1. Perketat is_active_admin() dengan conditional TOTP MFA enforcement:
--    Apabila admin sudah mendaftarkan & memverifikasi faktor MFA di auth.mfa_factors,
--    maka sesi wajib berada pada tingkat aal2 (verified TOTP) untuk aksi admin.
CREATE OR REPLACE FUNCTION public.is_active_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM auth.users u
    INNER JOIN public.user_roles ur ON ur.user_id = u.id
    INNER JOIN public.profiles p ON p.id = u.id
    WHERE u.id = auth.uid()
      AND u.email_confirmed_at IS NOT NULL
      AND ur.role = 'admin'
      AND p.account_status = 'active'
      AND (
        NOT EXISTS (
          SELECT 1
          FROM auth.mfa_factors mf
          WHERE mf.user_id = u.id
            AND mf.status = 'verified'
        )
        OR COALESCE(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
      )
  );
$$;

-- 2. Log penghapusan akun teranonimasi (append-only, bebas PII, tanpa FK ke auth.users)
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.account_deletion_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  deleted_user_hash text NOT NULL,
  deleted_reports int NOT NULL DEFAULT 0,
  deleted_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON TABLE private.account_deletion_logs FROM PUBLIC, anon, authenticated;

-- 3. Fungsi server-side penghapusan data akun warga (hanya dipanggil service_role dari Edge Function delete-account)
CREATE OR REPLACE FUNCTION public.delete_own_account_data(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_is_admin boolean := false;
  v_deleted_reports int := 0;
  v_anon_hash text;
BEGIN
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'USER_ID_REQUIRED';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = p_user_id AND role = 'admin'
  ) INTO v_is_admin;

  IF v_is_admin THEN
    RAISE EXCEPTION 'ADMIN_CANNOT_SELF_DELETE';
  END IF;

  DELETE FROM public.report_likes WHERE user_id = p_user_id;
  DELETE FROM public.report_bookmarks WHERE user_id = p_user_id;
  DELETE FROM public.report_comments WHERE author_id = p_user_id;
  DELETE FROM public.user_notification_states WHERE user_id = p_user_id;
  DELETE FROM public.user_notification_preferences WHERE user_id = p_user_id;
  DELETE FROM public.user_device_tokens WHERE user_id = p_user_id;

  WITH del_rep AS (
    DELETE FROM public.report_capture_metadata WHERE author_id = p_user_id RETURNING report_id
  )
  SELECT count(*) INTO v_deleted_reports FROM del_rep;

  DELETE FROM public.user_roles WHERE user_id = p_user_id;
  DELETE FROM public.profiles WHERE id = p_user_id;

  v_anon_hash := encode(extensions.digest(convert_to(p_user_id::text, 'utf8'), 'sha256'), 'hex');

  INSERT INTO private.account_deletion_logs (deleted_user_hash, deleted_reports)
  VALUES (left(v_anon_hash, 24), v_deleted_reports);

  RETURN jsonb_build_object(
    'ok', true,
    'deleted_reports', v_deleted_reports
  );
END;
$$;

REVOKE ALL ON FUNCTION public.delete_own_account_data(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.delete_own_account_data(uuid) TO service_role;
