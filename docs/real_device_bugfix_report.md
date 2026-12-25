# Laporan Perbaikan Bug Integrasi Nyata (Fase 8C.1)

## 1. Root Cause & Perbaikan

| Area | Root Cause | Perbaikan |
|---|---|---|
| **Alur Laporan Warga → Admin** | `SupabaseForumRepository.submitReport()` tidak mengirim `description`/`location_label`, mengabaikan error insert, dan tidak memanggil `finalize_report_upload()`, sehingga `rep_1798202763955` tertahan di state `uploading`. Selain itu `fetchModerationQueue()`, `fetchMyReports()`, `fetchPublicFeed()`, dan `PublicDataRepository.fetchPublicReports()` hanya membaca tabel legacy `laporan` bukan `report_capture_metadata` / `get_public_reports()`. | - `submitReport()` kini melakukan `insert` lengkap ke `report_capture_metadata` + upload ke `report_media_private` + RPC `finalize_report_upload()`.<br>- `fetchModerationQueue()` membaca `report_capture_metadata` (semua status moderasi) + signed URL privat.<br>- `fetchMyReports()`, `fetchPublicFeed()`, dan `PublicDataRepository.fetchPublicReports()` membaca `report_capture_metadata` / `get_public_reports()` + signed URL.<br>- `AdminReportsScreen` dan `AdminDashboardScreen` selalu me-refresh data terbaru.<br>- Laporan existing user `rep_1798202763955` (*"Hujan di wilayah waykandis bolo"*) dipertahankan & difinalisasi ke `pending_validation`. |
| **Statistik Admin (0 Terverifikasi)** | `SupabaseAdminManagementRepository.fetchUsers()` hanya membaca `profiles` tanpa `email_confirmed_at` dari `auth.users` dan `role` dari `user_roles`, serta menelan error menjadi `[]`. | Menambahkan RPC `admin_list_users()` (khusus `is_active_admin()`) pada migrasi `005` dan menerapkannya ke Supabase Local; error loading ditampilkan jujur sebagai banner error. |
| **BMKG & Lokasi Laporan** | `PublicDataController.fetchWeatherForSelectedDistrict()` memakai fallback ADM4 yang belum terverifikasi saat `bmkgAdm4Code` bernilai `null`. `CreateReportScreen._fetchGps()` otomatis mengisi label lokasi dari dropdown Beranda (`selectedDistrict.name`). | - Menghapus fallback ADM4 palsu; jika `bmkgAdm4Code == null`, tampilkan pesan jujur bahwa kode ADM4 kecamatan belum tersedia.<br>- Menghapus prefill otomatis dropdown Beranda pada form lokasi laporan. |
| **Peta Evakuasi** | `EvacuationRouteScreen` hanya menampilkan marker tujuan dan tombol Google Maps eksternal. | Memperbarui teks peringatan agar jujur menyatakan rute perjalanan in-app belum tersedia dan mengarahkan ke navigasi Google Maps eksternal. |

## 2. Status Pengujian
- `flutter analyze`: **PASS** (0 error, 0 warning)
- `flutter test`: **PASS** (45/45 lulus)
- Database Lokal (`rep_1798202763955` & `admin_list_users()`): **PASS**
- Uji end-to-end ulang di perangkat fisik `Infinix X6853`: **Siap diuji langsung** oleh pengguna setelah aplikasi diluncurkan.
