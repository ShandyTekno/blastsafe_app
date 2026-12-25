# Laporan Pengujian Migrasi Database Lokal (Fase 8C)

Pengujian dijalankan pada container PostgreSQL 17 lokal (`supabase_db_blastsafe_vpro`) dengan `-v ON_ERROR_STOP=1`.

## Urutan Eksekusi & Hasil Aktual

| Urutan | File SQL | Status | Catatan Eksekusi |
|---|---|---|---|
| 1 | `supabase/staging/000_legacy_v1_schema.sql` | **PASS** | Tabel legacy `app_status`, `shelter`, `laporan`, `notifikasi` beserta seed dummy v1 berhasil dibuat sebelum migrasi 2.0. |
| 2 | `supabase/migrations/20261225_001_blastsafe_2_0_foundation.sql` | **PASS** | Schema `private.rpc_context`, 20 kecamatan Bandar Lampung, `district_statuses`, `profiles`, `user_roles`, `cctv_cameras`, `admin_audit_logs` append-only berhasil dibuat. |
| 3 | `supabase/migrations/20261225_002_auth_profile_rls.sql` | **PASS** | `is_active_admin()`, `is_verified_active_citizen()`, `handle_new_auth_user()`, trigger `on_auth_user_created`, `guard_profile_internal_fields()`, dan `public_profiles` berhasil dibuat. |
| 4 | `supabase/migrations/20261225_003_forum_reports_rls.sql` | **PASS** | `report_capture_metadata`, `is_public_report()`, `is_published_media_object()`, `get_public_reports()`, `finalize_report_upload()`, dan bucket privat `report_media_private` berhasil dibuat. |
| 5 | `supabase/migrations/20261225_004_ai_moderation_audit.sql` | **PASS** | `moderation_actions`, `ai_apply_assessment()`, `admin_moderate_report()`, dan `admin_moderate_comment()` berhasil dibuat. |
| 6 | `supabase/migrations/20261225_005_admin_management_rls.sql` | **PASS** | Policy RBAC admin, `guard_shelter_integrity()`, `admin_update_district_status()`, dan `admin_set_user_account_status()` berhasil dibuat. |
| 7 | `supabase/migrations/20261225_006_notifications_fcm_broadcast.sql` | **PASS** | `notifications`, `user_notification_states`, `user_device_tokens`, `broadcast_campaigns`, `register_device_token()`, dan `admin_send_broadcast()` berhasil dibuat. |

## Temuan & Perbaikan Selama Pengujian Lokal
- **Temuan pada `rls_security_verification.sql`:** Saat menguji skenario `service_role` via `SET LOCAL ROLE service_role`, `auth.role()` membutuhkan `set_config('request.jwt.claim.role', 'service_role', true)` agar simulasi `psql` cocok dengan perilaku PostgREST JWT, serta `service_role` tidak perlu mengakses `private.rpc_context`. Skrip uji diperbarui dan diuji ulang hingga **PASS** bersih dalam `ROLLBACK`.
