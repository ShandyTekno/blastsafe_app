-- =============================================================================
-- BlastSafe 2.0 — Fase 6A: Hardening RLS & Least-Privilege Grants ai_assessments (018)
-- Status: NON-DESTRUKTIF (tidak mengubah migrasi lama, tidak menghapus data existing).
--
-- Tujuan:
-- 1. Menutup akses langsung warga/pemilik laporan terhadap detail internal
--    public.ai_assessments (token_usage.hybrid_assessment, 7 kriteria, review_route,
--    reason_codes, model_version) melalui PostgREST.
-- 2. Menerapkan prinsip least privilege pada grants public.ai_assessments,
--    public.moderation_actions, dan public.admin_audit_logs.
-- 3. Mempertahankan kompatibilitas penuh status laporan warga (report_capture_metadata),
--    dashboard moderasi admin aktif, legacy Gemini, Hybrid AI V1.0, dan worker service_role.
-- =============================================================================

ALTER TABLE public.ai_assessments ENABLE ROW LEVEL SECURITY;

-- 1. Ganti policy SELECT public.ai_assessments: HANYA admin aktif yang berwenang.
DO $$
BEGIN
  DROP POLICY IF EXISTS "Only active admins or owner read ai assessments" ON public.ai_assessments;
  DROP POLICY IF EXISTS "Only active admins read ai assessments" ON public.ai_assessments;

  CREATE POLICY "Only active admins read ai assessments"
    ON public.ai_assessments
    FOR SELECT
    TO authenticated
    USING (public.is_active_admin());
END $$;

-- 2. Least-privilege table-level grants pada public.ai_assessments
--    - anon: tidak memiliki hak akses apa pun.
--    - authenticated: hanya SELECT (difilter ketat oleh RLS is_active_admin());
--      tidak ada INSERT, UPDATE, DELETE, maupun TRUNCATE.
--    - service_role: akses penuh untuk worker/RPC backend.
REVOKE ALL ON TABLE public.ai_assessments FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.ai_assessments TO authenticated;
GRANT ALL ON TABLE public.ai_assessments TO service_role;

-- 3. Defense-in-depth grants pada tabel moderasi & audit internal
REVOKE ALL ON TABLE public.moderation_actions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.moderation_actions TO authenticated;
GRANT ALL ON TABLE public.moderation_actions TO service_role;

REVOKE UPDATE, DELETE, TRUNCATE ON TABLE public.admin_audit_logs FROM PUBLIC, anon, authenticated;
REVOKE SELECT, INSERT ON TABLE public.admin_audit_logs FROM PUBLIC, anon;
GRANT SELECT, INSERT ON TABLE public.admin_audit_logs TO authenticated;
GRANT ALL ON TABLE public.admin_audit_logs TO service_role;

-- 4. Pastikan tabel outbox & job privat tetap tertutup dari role non-service
DO $$
BEGIN
  IF to_regclass('private.ai_moderation_outbox') IS NOT NULL THEN
    REVOKE ALL ON TABLE private.ai_moderation_outbox FROM PUBLIC, anon, authenticated;
  END IF;
  IF to_regclass('private.ai_moderation_jobs') IS NOT NULL THEN
    REVOKE ALL ON TABLE private.ai_moderation_jobs FROM PUBLIC, anon, authenticated;
  END IF;
END $$;

-- 5. Catat riwayat migrasi secara idempoten apabila schema_migrations tersedia
DO $$
BEGIN
  IF to_regclass('supabase_migrations.schema_migrations') IS NOT NULL THEN
    INSERT INTO supabase_migrations.schema_migrations (version, name)
    VALUES ('20261229000018', 'harden_ai_assessments_rls')
    ON CONFLICT (version) DO NOTHING;
  END IF;
END $$;
