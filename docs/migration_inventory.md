# Inventaris Draft Migrasi SQL BlastSafe 2.0 (Hardened Fase 8A.1)

Seluruh file migrasi di `supabase/migrations/` masih berstatus **draft non-destruktif** dan **belum diterapkan ke database produksi**.

## Urutan Eksekusi & Dependensi

| Urutan | File Migrasi | Fase | Dependensi | Ringkasan Objek & Hardening |
|---|---|---|---|---|
| 1 | `20261225_001_blastsafe_2_0_foundation.sql` | 1 + 8A.1 | Schema existing (`shelter`, `laporan`) | Seed 20 kecamatan Bandar Lampung, backfill `district_statuses`, `profiles`, `user_roles`, `cctv_cameras`, trigger append-only `admin_audit_logs`, validasi `shelter` |
| 2 | `20261225_002_auth_profile_rls.sql` | 2 + 8A.1 | `auth.users`, `001` | `is_active_admin()` & `is_verified_active_citizen()` fail-closed (`SET search_path`), trigger `on_auth_user_created` + resolusi konflik username + backfill, `public_profiles` khusus `authenticated`, proteksi field internal `profiles`, interaksi forum hanya ke laporan `published` |
| 3 | `20261225_003_forum_reports_rls.sql` | 4 + 8A.1 | `001`, `002` | `report_capture_metadata`, trigger `guard_report_state_transitions` (cegah client atur `publication_source`/`official_verification`), RPC `finalize_report_upload()`, bucket privat `report_media_private`, retensi `cleanup_stale_uploading_reports()` |
| 4 | `20261225_004_ai_moderation_audit.sql` | 5 + 8A.1 | `001`, `003` | `moderation_actions`, RPC `ai_apply_assessment()` (khusus `service_role`, target state ditentukan server dari `p_outcome`, idempotent, `FOR UPDATE`), RPC `admin_moderate_report()` (wajib bukti untuk `official_verify` pada laporan `published`, wajib alasan `reject`/`remove`, catat audit log) |
| 5 | `20261225_005_admin_management_rls.sql` | 6 + 8A.1 | `001`, `002` | Audit log append-only, trigger `guard_shelter_integrity()` (kapasitas & larang hapus jika berpenghuni), RPC `admin_update_district_status()`, RPC `admin_set_user_account_status()` (cegah self-block & blokir sesama admin) |
| 6 | `20261225_006_notifications_fcm_broadcast.sql` | 7 + 8A.1 | `002`, `003` | `notifications` (konten terpisah), `user_notification_states` (status baca/hapus per-user), index dedupe publik `recipient_user_id IS NULL`, trigger larang notifikasi kejadian belum `published`, RPC `admin_send_broadcast()` |

## Skrip Uji Keamanan Database
- [rls_security_verification.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/tests/rls_security_verification.sql) — menguji `anon`, citizen belum terverifikasi, citizen terverifikasi, citizen diblokir, admin aktif, dan proteksi append-only audit log dalam transaksi `ROLLBACK`.
