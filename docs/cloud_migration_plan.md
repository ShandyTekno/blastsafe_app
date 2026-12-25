# Rencana Migrasi Supabase Cloud (`blastsafe-app`) — Siap Persetujuan

**Status:** **BELUM DITERAPKAN** ke Supabase Cloud `blastsafe-app`. Seluruh skrip bersifat **additive & non-destruktif**.

---

## 1. Hasil Audit Skema & Koneksi Cloud `blastsafe-app`
- **Project URL:** `https://coniuymxbmntkzwxdfez.supabase.co` (**Tervalidasi**)
- **Anon Key (`AppConfig`):** **Tervalidasi** (berhasil membaca data publik read-only dari `app_status`, `shelter`, `laporan`, dan `notifikasi`).
- **Struktur & Jumlah Data Existing (Read-Only):**
  - `auth.users`: `0` baris
  - `public.app_status`: `[id, status, message, updated_at]`
  - `public.shelter`: `[id, name, address, distance, capacity, currentOccupancy, phone, lat, lng, type, image_url]` (**3 baris**)
  - `public.laporan`: `[id, description, location, time, reporterName, isVerified, imagePath]` (**3 baris**)
  - `public.notifikasi`: `[id, title, message, time, priority, isRead]` (**5 baris**)
- **Kompatibilitas:** Seluruh nama kolom legacy (`"currentOccupancy"`, `capacity`, `id`, `time`, `isVerified`, `isRead`) cocok 100% dengan migrasi `001`–`006`.

---

## 2. Prosedur Backup Wajib Sebelum Migrasi Cloud
1. **Backup Database:**
   - Buka **Supabase Dashboard → `blastsafe-app` → Database → Backups** dan pastikan snapshot terbaru tersedia (atau buat `pg_dump` melalui connection string pooler/direct di mesin lokal).
   - Sebagai cadangan tambahan yang cepat untuk 3 tabel legacy kecil (`3 + 3 + 5` baris), ekspor CSV dari Table Editor untuk `app_status`, `shelter`, `laporan`, dan `notifikasi`.
2. **Backup Storage:**
   - Buka **Storage** di dashboard `blastsafe-app` dan unduh file media existing pada bucket publik (`shelter_images` / `laporan_media`) ke folder backup lokal (di luar Git).

---

## 3. Urutan Eksekusi File SQL Final di SQL Editor `blastsafe-app`
**LARANGAN:** Jangan menjalankan `000_legacy_v1_schema.sql` atau `007_local_dummy_seed.sql` ke Cloud.

Jalankan satu per satu secara berurutan:
1. `supabase/migrations/20261225_001_blastsafe_2_0_foundation.sql`
2. `supabase/migrations/20261225_002_auth_profile_rls.sql`
3. `supabase/migrations/20261225_003_forum_reports_rls.sql`
4. `supabase/migrations/20261225_004_ai_moderation_audit.sql`
5. `supabase/migrations/20261225_005_admin_management_rls.sql`
6. `supabase/migrations/20261225_006_notifications_fcm_broadcast.sql`

Setelah itu, daftarkan akun Admin Cloud melalui alur Sign Up aplikasi (verifikasi email aktif), lalu promosikan role secara eksplisit oleh pemilik di SQL Editor:
```sql
UPDATE public.user_roles SET role = 'admin', granted_at = NOW()
WHERE user_id = '<UUID_ADMIN_CLOUD_TERVERIFIKASI>';
```

---

## 4. Risiko & Prosedur Rollback
- **Risiko Utama:**
  - Setelah `001`, `003`, dan `005` aktif, RLS diaktifkan pada `shelter`, `laporan`, dan `app_status`. Aplikasi v1 yang mencoba menulis langsung ke tabel tersebut tanpa autentikasi BlastSafe 2.0 akan ditolak oleh RLS (sesuai peningkatan keamanan 2.0).
  - Constraint `chk_shelter_capacity_valid` pada `shelter` dibuat dengan `NOT VALID` sehingga tidak gagal jika ada baris legacy yang belum lengkap.
- **Prosedur Rollback:**
  1. Jika terjadi error di tengah eksekusi, hentikan urutan dan pulihkan dari backup/snapshot Supabase Dashboard (`Database → Backups → Restore`).
  2. Rollback non-destruktif tanpa menghapus data legacy: nonaktifkan RLS/policy baru pada `shelter`, `laporan`, dan `app_status`, atau drop tabel/schema baru (`private`, `report_capture_metadata`, `district_statuses`, dll.) sementara 4 tabel legacy tetap utuh.
