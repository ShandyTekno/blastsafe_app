# Laporan Final Hardening & Review Migrasi Database (Fase 8A.1)

**Status:** Draft Terkoreksi — **Belum Diterapkan ke Produksi**

## Perbaikan Keamanan & Integritas yang Diterapkan

1. **Foundation & Kompatibilitas v1 (`001`)**:
   - Menambahkan seed 20 kecamatan Bandar Lampung dan backfill `district_statuses` agar FK selalu valid.
   - Menambahkan constraint kapasitas shelter (`chk_shelter_capacity_valid`) pada tabel legacy `shelter` secara non-destruktif (`NOT VALID` agar baris legacy tetap aman) serta trigger `prevent_audit_log_mutation()` agar `admin_audit_logs` bersifat append-only.
2. **Auth & RLS (`002`)**:
   - `is_active_admin()` dan `is_verified_active_citizen()` memakai `INNER JOIN` + `SET search_path = public, auth` sehingga **fail-closed** (`FALSE`) bila profil atau role belum ada.
   - `handle_new_auth_user()` menangani konflik username otomatis dan terpasang pada trigger `on_auth_user_created`, disertai backfill pengguna existing.
   - `public_profiles` dicabut aksesnya dari `anon` (hanya `authenticated` dan `service_role`).
   - Trigger `guard_profile_internal_fields()` mencegah warga mengubah `account_status` atau `id`.
   - Policy `report_likes`, `report_bookmarks`, dan `report_comments` memvalidasi `is_public_report(report_id)` sehingga tidak dapat menyasar laporan privat/pending/ditolak.
3. **Storage & Laporan (`003`)**:
   - Trigger `guard_report_state_transitions()` memaksa nilai awal aman (`uploading`, `none`, `unverified`) dan memblokir update langsung dari client ke field moderasi.
   - RPC `finalize_report_upload()` memverifikasi kepemilikan dan keberadaan objek di bucket privat `report_media_private` sebelum memindahkan state ke `pending_validation`.
4. **AI Moderation & Admin Moderation RPC (`004`)**:
   - `ai_apply_assessment()` menghapus parameter bebas `p_target_state`, menentukan status tujuan sepenuhnya di server dari `p_outcome`, memvalidasi `idempotency_key` terhadap `report_id`, dan membatasi `EXECUTE` hanya untuk `service_role`.
   - `admin_moderate_report()` mewajibkan `p_evidence_note` untuk `official_verify`, membatasi `official_verify` hanya untuk laporan `published`, mewajibkan alasan `reject`/`remove`, serta mencatat `moderation_actions` dan `admin_audit_logs`.
5. **Admin Management (`005`)**:
   - Menambahkan `guard_shelter_integrity()` pada DB (blokir hapus jika `"currentOccupancy" > 0` dan cegah okupansi > kapasitas).
   - Menambahkan RPC atomik `admin_update_district_status()` dan memperketat `admin_set_user_account_status()` (cegah self-block & blokir sesama admin).
6. **Notification Security (`006`)**:
   - Memisahkan `user_notification_states` (`is_read`, `is_deleted` per user) dari konten bersama `notifications`.
   - Memperbaiki deduplikasi ketika `recipient_user_id IS NULL` lewat partial unique index `idx_notifications_dedupe_public`.
   - Menambahkan trigger `guard_notification_report_published()` dan RPC atomik `admin_send_broadcast()`.

## Status Pengujian Database
- Pengujian live PostgreSQL/Supabase belum dapat dijalankan di mesin lokal karena `supabase`, `psql`, dan `docker` tidak terpasang.
- Skrip uji [rls_security_verification.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/tests/rls_security_verification.sql) siap dieksekusi di Supabase SQL Editor staging/lokal sebelum persetujuan produksi.
