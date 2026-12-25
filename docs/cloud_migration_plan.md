# Persiapan Final & Rencana Migrasi Supabase Cloud (`blastsafe-app`)

**Status:** **BELUM DITERAPKAN** ke Supabase Cloud `blastsafe-app` (`https://coniuymxbmntkzwxdfez.supabase.co`).
**Plan Project:** Supabase Free Plan (`No backups` otomatis di dashboard — **backup manual wajib dilakukan sebelum migrasi**).
**Prinsip Wajib:** Non-destruktif, tanpa reset database, tanpa data dummy lokal (`000_legacy_v1_schema.sql` dan `007_local_dummy_seed.sql` **DILARANG** dijalankan ke Cloud), dan tanpa menonaktifkan proteksi RLS saat rollback.

---

## 1. Hasil Audit Skema & Storage Cloud (`Supabase Snippet Untitled query (1).csv`)

Audit read-only pada `blastsafe-app` (`coniuymxbmntkzwxdfez`) mengonfirmasi temuan berikut:
- `public.admins` (`id uuid`, `username text`, `password text`): **RLS nonaktif (`rls_enabled = false`)** — berisiko tinggi bila grant default `anon`/`authenticated` belum dicabut.
- **4 Policy Legacy `ALL` dengan `qual = true`** pada tabel publik:
  - `public.app_status`: `"Public Access App Status"`
  - `public.laporan`: `"Akses Publik Laporan"`
  - `public.notifikasi`: `"Akses Publik Notifikasi"`
  - `public.shelter`: `"Akses Publik Shelter"` (+ `"Public read shelters"`)
- **3 Bucket Publik & 10 Policy `storage.objects` Terlalu Permisif** (`38` objek, `246.922.816` byte / ~246,9 MB):
  - `shelter_images` (17 file): `"Bebas Upload Gambar roh02_0"` (`INSERT`), `"Bebas Upload Gambar roh02_1"` (`SELECT`)
  - `laporan_images` (10 file): `"Upload Gambar Laporan 12d74jw_0"` (`INSERT`), `"Upload Gambar Report 12d74jw_1/2/3"` (`INSERT/UPDATE/DELETE`)
  - `laporan_videos` (11 file): `"Upload Video Laporan 18gmx0s_0/1/2/3"` (`SELECT/INSERT/DELETE/UPDATE`)
- **Tipe Kolom Legacy:** `laporan.id`, `shelter.id`, dan `notifikasi.id` seluruhnya bertipe `text`; `admins.id` bertipe `uuid`. `profiles` dan `user_roles` belum ada.
- **Cek Grant `admins` (Tanpa Membaca Password):** Jalankan [02_check_admins_grants.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/cloud/02_check_admins_grants.sql) di SQL Editor untuk melihat grant eksak `anon`/`authenticated` pada `public.admins`.

---

## 2. Prosedur Backup Manual Database Cloud (Lokal di Luar Git)

> **Catatan Keamanan:** Jangan pernah memasukkan password database, access token Supabase, atau file hasil backup ke dalam repository Git. Simpan seluruh backup di folder lokal terpisah, misalnya `D:\Backups\blastsafe-app\20261225\`.

Pemeriksaan `npx supabase projects list` menunjukkan CLI belum memiliki sesi login lokal (`AccessTokenRequiredError`). Jalankan perintah berikut **secara langsung di terminal lokal Anda** (CLI akan meminta login browser & password database secara interaktif dan aman):

```powershell
# 1. Buat folder backup di luar repository Git
$backupDir = "D:\Backups\blastsafe-app\$(Get-Date -Format 'yyyyMMdd_HHmm')"
New-Item -ItemType Directory -Force -Path "$backupDir\storage" | Out-Null

# 2. Login Supabase CLI & tautkan project Cloud blastsafe-app
npx supabase login
npx supabase link --project-ref coniuymxbmntkzwxdfez

# 3. Backup Roles / Privileges, Schema, dan Data secara terpisah
npx supabase db dump --linked --role-only -f "$backupDir\01_roles.sql"
npx supabase db dump --linked -f "$backupDir\02_schema.sql"
npx supabase db dump --linked --data-only -f "$backupDir\03_data.sql"
```

### Verifikasi Backup Database
Pastikan seluruh file backup terbaca, tidak kosong, dan memuat tabel legacy existing:
```powershell
Get-ChildItem $backupDir | Select-Object Name, Length
Select-String -Path "$backupDir\02_schema.sql" -Pattern "CREATE TABLE.*(shelter|laporan|notifikasi|app_status|admins)"
Select-String -Path "$backupDir\03_data.sql" -Pattern "COPY public\.(shelter|laporan|notifikasi|app_status)"
```
*(Opsional sangat dianjurkan)*: Uji keterbacaan restore ke container PostgreSQL terisolasi (bukan ke Cloud) sebelum menjalankan migrasi ke `blastsafe-app`.

---

## 3. Prosedur Backup File Storage Existing (Lokal di Luar Git)

Setelah menjalankan `01_cloud_schema_details_audit.sql`, periksa kolom `storage_buckets` dan `storage_objects`.
1. Untuk **bucket publik** (misalnya `shelter_images` atau bucket gambar legacy), unduh setiap objek dari daftar `storage_objects` ke `$backupDir\storage\<bucket_id>\<name>`:
   ```powershell
   # Contoh mengunduh file dari bucket publik ke folder backup lokal di luar Git
   $baseUrl = "https://coniuymxbmntkzwxdfez.supabase.co/storage/v1/object/public"
   # Ulangi untuk setiap bucket_id dan object name yang tercatat pada hasil audit Storage:
   # New-Item -ItemType Directory -Force -Path "$backupDir\storage\<bucket_id>" | Out-Null
   # Invoke-WebRequest -Uri "$baseUrl/<bucket_id>/<object_name>" -OutFile "$backupDir\storage\<bucket_id>\<object_name>"
   ```
2. Untuk **bucket privat** (jika ada), unduh langsung melalui **Supabase Dashboard → Storage** atau menggunakan signed URL dari sesi admin yang terotorisasi, lalu simpan ke `$backupDir\storage\<bucket_id>\`.
3. **Verifikasi Backup Storage:** Cocokkan jumlah file dan ukuran byte (`Length`) di `$backupDir\storage\` dengan hasil `storage_objects` dari audit SQL.

---

## 4. Mekanisme Aman Pembuatan Admin Pertama & Penanganan `admins` Legacy

- Jika hasil `01_cloud_schema_details_audit.sql` menunjukkan tabel `public.admins` ada di skema legacy, tabel tersebut **tidak dihapus** dan tidak diberi izin tulis oleh client; hak akses admin BlastSafe 2.0 tetap berpusat pada `auth.users` + `public.user_roles` (`role = 'admin'`, `is_active = TRUE`).
- **Langkah pembuatan Admin pertama yang aman:**
  1. Daftarkan akun admin resmi pemilik melalui **Supabase Dashboard → Authentication → Users → Add User** (atau Sign Up di aplikasi menggunakan email valid + konfirmasi email).
  2. Salin `UUID` user terverifikasi dari `auth.users`.
  3. Jalankan promosi role secara eksplisit di SQL Editor:
     ```sql
     INSERT INTO public.user_roles (user_id, role, granted_at)
     VALUES ('<UUID_ADMIN_CLOUD_TERVERIFIKASI>', 'admin', NOW())
     ON CONFLICT (user_id) DO UPDATE
     SET role = 'admin',
         granted_at = NOW();
     ```
  4. Pengguna biasa **tidak pernah** dapat mendaftarkan atau mempromosikan diri menjadi admin melalui API/RPC karena `user_roles` dilindungi RLS dan trigger guard.

---

## 5. Urutan File SQL Final (`001`–`006`)

Jalankan **hanya setelah** backup database + backup Storage terverifikasi dan hasil `01_cloud_schema_details_audit.sql` selesai ditinjau:

1. [20261225000001_blastsafe_2_0_foundation.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/migrations/20261225000001_blastsafe_2_0_foundation.sql) — Schema `private`, master 20 kecamatan (`districts`), `district_statuses`, `district_status_history`, `cctv_cameras`, ekstensi kolom non-destruktif pada `shelter` & `laporan`, serta tabel `report_likes`, `report_comments`, `report_bookmarks`, `abuse_reports`.
2. [20261225000002_auth_profile_rls.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/migrations/20261225000002_auth_profile_rls.sql) — `profiles`, `user_roles`, fungsi fail-closed `is_active_admin()` & `is_verified_active_citizen()`, guard profil, trigger `auth.users`, dan kebijakan RLS profil/peran.
3. [20261225000003_forum_reports_rls.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/migrations/20261225000003_forum_reports_rls.sql) — `report_capture_metadata`, `is_public_report()` (sudah mendukung casting aman `l.id::text = p_report_id` untuk kompatibilitas tipe ID legacy), proyeksi publik `get_public_reports()`, `get_report_interaction_counts()`, `get_public_comments()`, RPC upload/finalisasi, dan Storage policy privat/terpublikasi.
4. [20261225000004_ai_moderation_audit.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/migrations/20261225000004_ai_moderation_audit.sql) — `ai_assessments`, `moderation_actions`, `ai_apply_assessment()`, `admin_moderate_report()`, `admin_moderate_comment()`, `admin_get_moderation_queue()`, dan `admin_get_moderation_history()`.
5. [20261225000005_admin_management_rls.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/migrations/20261225000005_admin_management_rls.sql) — `admin_audit_logs` (append-only), `admin_set_district_status()`, `admin_set_user_block_status()`, `admin_list_users()`, guard kapasitas/okupansi/hapus `shelter`, dan penguncian tulis tabel legacy `app_status` & `shelter` hanya untuk admin aktif.
6. [20261225000006_notifications_fcm_broadcast.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/migrations/20261225000006_notifications_fcm_broadcast.sql) — `notifications`, `user_notification_states`, `notification_preferences`, `user_fcm_tokens`, `notification_dispatch_logs`, `admin_send_broadcast()`, dan trigger notifikasi kejadian hanya untuk laporan `published`.

---

## 6. Risiko & Prosedur Rollback Aman (Tetap Menjaga Proteksi RLS)

### Risiko Utama
- **Penguncian tulis aplikasi v1:** Setelah `001`, `003`, dan `005` diterapkan, RLS diaktifkan pada `shelter`, `laporan`, dan `app_status` sehingga penulisan anonim v1 ditolak.
- **Kompatibilitas tipe kolom legacy:** Jika `01_cloud_schema_details_audit.sql` menemukan `shelter.id`, `laporan.id`, atau `notifikasi.id` bertipe `UUID`/`BIGINT` atau memiliki trigger/policy lama yang bentrok, penyesuaian harus dilakukan sebelum eksekusi.

### Prosedur Rollback (Tanpa Menonaktifkan RLS Secara Sembarangan)
**LARANGAN ROLLBACK:** Jangan pernah menjalankan `ALTER TABLE ... DISABLE ROW LEVEL SECURITY` pada tabel yang memuat data pengguna, moderasi, audit, atau notifikasi sebagai jalan pintas rollback.

1. **Rollback Penuh dari Backup CLI (Paling Aman):**
   - Jika terjadi kegagalan di tengah migrasi atau konflik skema tak terduga, pulihkan dari file `01_roles.sql`, `02_schema.sql`, dan `03_data.sql` yang sudah dibackup ke `$backupDir` (memulihkan struktur, policy RLS asal, serta seluruh baris data legacy secara konsisten).
2. **Rollback Terarah Non-Destruktif (Jika 4 tabel legacy tidak berubah datanya):**
   - Pertahankan RLS tetap aktif (`ENABLE ROW LEVEL SECURITY`) pada semua tabel yang dipertahankan.
   - Kembalikan policy lama tabel legacy (`app_status`, `shelter`, `laporan`, `notifikasi`) persis sesuai definisi pada `02_schema.sql` hasil dump sebelum migrasi.
   - Hapus hanya objek baru BlastSafe 2.0 dalam urutan terbalik (`006` → `005` → `004` → `003` → `002` → `001`): fungsi RPC/trigger baru, tabel baru (`notification_*`, `admin_audit_logs`, `moderation_actions`, `ai_assessments`, `report_capture_metadata`, `report_likes/comments/bookmarks`, `abuse_reports`, `cctv_cameras`, `district_statuses/history`, `districts`, `user_roles`, `profiles`), serta schema `private`, tanpa menyentuh baris data legacy pada `app_status`, `shelter`, `laporan`, dan `notifikasi`.
