# Inventaris Draft Migrasi SQL BlastSafe 2.0

Seluruh file migrasi di `supabase/migrations/` masih berstatus **draft non-destruktif** dan **belum diterapkan ke database produksi** menunggu persetujuan & staging review.

## Urutan Eksekusi & Dependensi

| Urutan | File Migrasi | Fase | Dependensi | Ringkasan Objek |
|---|---|---|---|---|
| 1 | `20261225_001_blastsafe_2_0_foundation.sql` | Fase 1 | Schema existing (`shelters`, `reports`) | Tabel `districts`, `cctv_cameras`, kolom ekstensi non-destruktif untuk status kecamatan & laporan |
| 2 | `20261225_002_auth_profile_rls.sql` | Fase 2 | `auth.users`, `001` | Tabel `profiles` (`role`, `account_status`, `email_verified`), trigger profil, kebijakan RLS profil |
| 3 | `20261225_003_forum_reports_rls.sql` | Fase 4 | `profiles`, `001`, `002` | `forum_comments`, `report_likes`, `report_bookmarks`, `abuse_reports`, bucket storage privat & publik + RLS |
| 4 | `20261225_004_ai_moderation_audit.sql` | Fase 5 | `reports`, `profiles`, `003` | `ai_moderation_logs`, `admin_audit_logs`, kolom `publication_state`, `publication_source`, `official_verification` |
| 5 | `20261225_005_admin_management_rls.sql` | Fase 6 | `districts`, `profiles`, `admin_audit_logs`, `004` | `district_status_history`, RLS manajemen shelter/CCTV/kecamatan, RPC `admin_set_user_account_status` |
| 6 | `20261225_006_notifications_fcm_broadcast.sql` | Fase 7 | `auth.users`, `profiles`, `002` | `notifications`, `user_notification_preferences`, `user_device_tokens`, `broadcast_campaigns`, RLS |

## Potensi Konflik Skema

1. **Tabel `reports` dan `shelters` existing**: Pastikan `ALTER TABLE ... ADD COLUMN IF NOT EXISTS` tidak menabrak tipe data legacy (`id` UUID vs TEXT). Pada migrasi `001` & `003`, kolom baru ditambahkan secara opsional/nullable dengan nilai default aman.
2. **Policy RLS ganda**: Jika proyek Supabase existing sudah memiliki policy `SELECT`/`INSERT` permisif pada tabel `reports` atau `notifications`, jalankan `DROP POLICY IF EXISTS` pada policy legacy sebelum mengaktifkan policy BlastSafe 2.0 agar laporan `pendingValidation` / `rejected` tidak bocor ke publik.
3. **Bucket Storage**: Pastikan bucket laporan privat tidak disetel `public = true` agar media laporan yang belum lolos AI/Admin tidak dapat diakses lewat URL publik.

## Strategi Rollback

1. **Sebelum migrasi produksi**: Lakukan backup snapshot database Supabase (`pg_dump` atau Supabase Automated Backup Point-in-Time).
2. **Jika terjadi kegagalan pada satu file migrasi**: Jalankan tiap file di dalam transaksi (`BEGIN; ... COMMIT;`) pada database staging terlebih dahulu.
3. **Rollback non-destruktif**:
   - Nonaktifkan policy RLS baru / kembalikan policy sebelumnya jika terjadi regresi akses.
   - Tabel baru (`broadcast_campaigns`, `user_device_tokens`, `user_notification_preferences`, `notifications`, `district_status_history`, `ai_moderation_logs`) dapat di-`DROP TABLE IF EXISTS ...` tanpa menyentuh data legacy v1 (`reports`, `shelters`, `admin_notifications`).
   - Kolom tambahan pada tabel legacy bersifat opsional sehingga kode v1 tetap dapat membaca baris lama.
