# Laporan Review Migrasi Database BlastSafe 2.0 (Fase 8A)

**Status:** Draft Siap Review Staging — **Belum Diterapkan ke Produksi**

## 1. Ringkasan Audit 6 File Migrasi (`001`–`006`)

| File | Fokus | Kompatibilitas v1 | Temuan & Perbaikan Audit 8A |
|---|---|---|---|
| `20261225_001_blastsafe_2_0_foundation.sql` | Master `districts`, `district_statuses`, `profiles`, `user_roles`, `cctv_cameras`, interaksi forum, `ai_assessments`, `admin_audit_logs` | Non-destruktif; tidak menyentuh `app_status`, `shelter`, `laporan`, `notifikasi`, `admins` | Aman; seluruh tabel memakai `CREATE TABLE IF NOT EXISTS` dan RLS diaktifkan sejak awal. |
| `20261225_002_auth_profile_rls.sql` | `is_active_admin()`, `is_verified_active_citizen()`, `handle_new_auth_user()`, `public_profiles`, policy `profiles` & `user_roles` | Terhubung ke `auth.users` tanpa mengubah tabel legacy | **Diperbaiki**: Menambahkan `CREATE TRIGGER on_auth_user_created` pada `auth.users` agar akun baru otomatis mendapat role `citizen` dan baris `profiles`. |
| `20261225_003_forum_reports_rls.sql` | `report_capture_metadata`, private storage bucket `report_media_private` + RLS | Terpisah dari tabel `laporan` v1 | Aman; bucket `report_media_private` disetel `public = FALSE` sehingga media pending/ditolak tidak bocor. |
| `20261225_004_ai_moderation_audit.sql` | `moderation_actions`, RPC atomik `ai_apply_assessment` | Additive | Aman; `ai_apply_assessment` mengunci baris (`FOR UPDATE`) dan menolak menimpa status `rejected`/`removed`/`published` dari Admin. |
| `20261225_005_admin_management_rls.sql` | Policy admin untuk `district_statuses`, `cctv_cameras`, `admin_audit_logs`, RPC `admin_set_user_account_status` | Additive kolom `updated_by_name` | Aman; RPC memvalidasi `is_active_admin()` di server dan mewajibkan alasan non-kosong. |
| `20261225_006_notifications_fcm_broadcast.sql` | `notifications`, `user_notification_preferences`, `user_device_tokens`, `broadcast_campaigns`, RLS | Terpisah dari tabel `notifikasi` v1 | **Diperbaiki**: Mengubah policy `broadcast_admin_only` agar memakai `public.is_active_admin()` (sebelumnya merujuk kolom `profiles.role` yang tidak ada) dan membungkus policy dengan `IF NOT EXISTS`. |

## 2. Keamanan Fungsi Administratif & Privilege Escalation

- **Pemisahan Role (`user_roles`)**: Pengguna biasa tidak memiliki policy `INSERT`/`UPDATE` pada `public.user_roles`, sehingga tidak dapat meningkatkan role menjadi `admin`.
- **Proteksi Status Akun**: Policy `Users update own profile fields` mensyaratkan `account_status = 'active'` baik pada `USING` maupun `WITH CHECK`, sehingga akun `blocked` tidak dapat membuka blokir dirinya sendiri.
- **View Publik (`public_profiles`)**: Hanya mengekspos `id`, `display_name`, `username`, `avatar_url`, `bio`, `domicile_district_id`, `created_at` untuk akun aktif tanpa email/nomor HP.

## 3. Prosedur Backup, Staging Migration & Rollback

1. **Backup Wajib Sebelum Migrasi**: Ambil snapshot database Supabase (`pg_dump` / Supabase Point-in-Time Recovery) sebelum menjalankan file apa pun.
2. **Eksekusi Staging Berurutan**: Jalankan file `001` → `002` → `003` → `004` → `005` → `006` secara berurutan di Supabase SQL Editor (masing-masing dalam transaksi).
3. **Verifikasi Pasca-Staging**: Uji pendaftaran user baru (`on_auth_user_created`), login admin, insert laporan privat, blokir user via `admin_set_user_account_status`, dan broadcast admin.
4. **Rollback**: Karena seluruh migrasi bersifat additive, tabel baru dapat di-drop tanpa mengganggu data v1 (`laporan`, `shelter`, `notifikasi`, `app_status`), dan policy lama dapat dipulihkan dari snapshot backup.
