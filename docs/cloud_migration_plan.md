# Rencana Migrasi Supabase Cloud (`blastsafe-app`) — Menunggu Persetujuan

**Status:** **BELUM DITERAPKAN** ke Supabase Cloud `blastsafe-app`. Seluruh skrip tetap bersifat **additive & non-destruktif**.

---

## 1. Hasil Inspeksi Read-Only Cloud `blastsafe-app`
- Percobaan inspeksi REST/OpenAPI jarak jauh ke `https://coniuymxbmntkzwxdfez.supabase.co` menggunakan anon key default di `AppConfig` mengembalikan `404 Not Found` / `Invalid API key` pada endpoint schema.
- Karena itu, skema aktual Cloud `blastsafe-app` harus diperiksa terlebih dahulu oleh pemilik proyek menggunakan skrip read-only [00_cloud_readonly_audit.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/cloud/00_cloud_readonly_audit.sql) di Supabase SQL Editor sebelum migrasi dijalankan.

---

## 2. Prosedur Backup Wajib Sebelum Mutasi Cloud
1. **Database Backup:** Buat manual backup / pastikan Point-in-Time Recovery (PITR) atau `pg_dump` penuh (termasuk schema `public`, `auth`, dan `storage`) tersedia di Supabase Dashboard (`Database → Backups`).
2. **Storage Backup:** Unduh/arsipkan isi bucket existing (mis. `shelter_images`, `laporan_media`) sebelum mengubah policy `storage.objects`.
3. **Verifikasi Backup:** Pastikan file dump/snapshot dapat dibuka dan memuat tabel `app_status`, `shelter`, `laporan`, `notifikasi`, serta `auth.users`.

---

## 3. Urutan Migrasi Cloud Final (Non-Destruktif)
**LARANGAN:** Jangan menjalankan `000_legacy_v1_schema.sql` atau `007_local_dummy_seed.sql` ke Cloud.

Jalankan berurutan di SQL Editor `blastsafe-app`:
1. `20261225_001_blastsafe_2_0_foundation.sql` — Membuat schema `private.rpc_context`, 20 kecamatan Bandar Lampung, `district_statuses`, `profiles`, `user_roles`, `cctv_cameras`, `admin_audit_logs` append-only, serta menambah kolom additive & mengaktifkan RLS pada `shelter`/`laporan`/`app_status`.
2. `20261225_002_auth_profile_rls.sql` — `is_active_admin()`, `is_verified_active_citizen()`, `handle_new_auth_user()` + backfill akun `auth.users` existing (tanpa menimpa role admin), dan `public_profiles`.
3. `20261225_003_forum_reports_rls.sql` — `report_capture_metadata`, `is_public_report()` (mendukung laporan 2.0 `published` & legacy `laporan`), `get_public_reports()`, `get_report_interaction_counts()`, `get_public_comments()`, `finalize_report_upload()`, dan bucket privat `report_media_private`.
4. `20261225_004_ai_moderation_audit.sql` — `moderation_actions`, `ai_apply_assessment()`, `admin_moderate_report()`, `admin_moderate_comment()`, `admin_get_moderation_queue()`, `admin_get_moderation_history()`.
5. `20261225_005_admin_management_rls.sql` — RBAC admin, `guard_shelter_integrity()`, `admin_update_district_status()`, `admin_set_user_account_status()`, `admin_list_users()`.
6. `20261225_006_notifications_fcm_broadcast.sql` — `notifications`, `user_notification_states`, `user_device_tokens`, `broadcast_campaigns`, `register_device_token()`, `admin_send_broadcast()`.
7. **Bootstrap Admin Cloud (Manual oleh Pemilik):**
   ```sql
   UPDATE public.user_roles SET role = 'admin', granted_at = NOW()
   WHERE user_id = '<UUID_ADMIN_CLOUD_TERVERIFIKASI>';
   ```

---

## 4. Audit Risiko & Kompatibilitas Aplikasi Lama (v1)
- **Kompatibilitas v1:** Tabel `app_status`, `shelter`, `laporan`, dan `notifikasi` tidak dihapus dan kolom lamanya tidak diubah tipenya.
- **Perhatian RLS v1:** Setelah `001` & `003` mengaktifkan RLS pada `laporan` dan `shelter`, aplikasi v1 yang menulis langsung ke `laporan`/`shelter` tanpa login admin akan ditolak oleh RLS (sesuai aturan keamanan BlastSafe 2.0).
- **Konflik Trigger `auth.users`:** `002` menjalankan `DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users`; pastikan lewat `00_cloud_readonly_audit.sql` apakah sudah ada trigger custom lain di `auth.users`.

---

## 5. Prosedur Rollback
1. Jika salah satu file `001`–`006` gagal di SQL Editor, hentikan eksekusi dan pulihkan dari backup/snapshot sebelum melanjutkan.
2. Untuk rollback non-destruktif tanpa kehilangan data v1: hapus policy/trigger baru pada tabel legacy (`laporan`, `shelter`, `app_status`) atau restore snapshot penuh dari Supabase Dashboard.
