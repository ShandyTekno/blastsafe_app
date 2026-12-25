# Laporan Final Koreksi Database & Persiapan Staging (Fase 8A.2)

**Status:** Draft Siap Uji Staging — **Belum Diterapkan ke Produksi**

## 1. Perbaikan Blocker Fase 8A.2
1. **Urutan Dependensi (`002` vs `003`)**: `is_public_report()` dan policy interaksi forum (`report_likes`, `report_bookmarks`, `report_comments`) dipindahkan ke `003` setelah `report_capture_metadata` dibuat, sehingga eksekusi berurutan `001 → 006` bebas error dependensi.
2. **Validasi 20 Kecamatan Bandar Lampung (`001` & `public_data_repository.dart`)**:
   - Memperbaiki kode Kemendagri resmi (`18.71.05` = Tanjung Karang Timur, `18.71.06` = Tanjung Karang Pusat, `18.71.07` = Teluk Betung Selatan, `18.71.08` = Teluk Betung Barat, dst.).
   - Mengosongkan (`NULL`) `bmkg_adm4_code` & koordinat yang belum terverifikasi per kelurahan resmi serta menambahkan kolom `is_adm4_verified`.
3. **Privasi Metadata Laporan (`003`)**:
   - `report_capture_metadata` `SELECT` dibatasi **hanya** untuk `auth.uid() = author_id OR public.is_active_admin()`.
   - Menambahkan fungsi proyeksi publik `get_public_reports()` yang hanya menampilkan data kejadian `published` tanpa GPS kamera, akurasi, atau idempotency key.
   - Menambahkan helper `is_published_media_object()` untuk akses storage media `published` tanpa membuka tabel metadata privat.
4. **Hardening `SECURITY DEFINER` & GUC (`002`, `003`, `004`, `005`)**:
   - Mengganti pola `current_user` pada trigger guard (`guard_profile_internal_fields`, `guard_report_state_transitions`) dengan `SECURITY INVOKER` + GUC transaksi (`app.allow_admin_profile_mutation`, `app.allow_report_state_mutation`) yang hanya disetel oleh RPC terotorisasi atau `service_role`.
5. **Integritas Moderasi & Anti-Bypass Legacy (`003`, `004`, `005`)**:
   - `finalize_report_upload()` mewajibkan `media_object_key` terikat ke `user_id/report_id`.
   - `ai_apply_assessment()` menolak menimpa `pending_admin`, `published`, `rejected`, atau `removed`.
   - Menambahkan `admin_moderate_comment()` di server dan mengaktifkan RLS pada tabel legacy `laporan`, `shelter`, dan `app_status`.
   - Mencabut akses `INSERT` langsung pada `admin_audit_logs` dari aplikasi admin.
6. **Notifikasi & Token Perangkat (`006`)**:
   - Memisahkan `is_public_broadcast` umum (`target_all_users = TRUE`) dari target kecamatan spesifik (`target_district_ids` divalidasi terhadap `public.districts`).
   - `delivery_status` ditentukan di backend oleh `admin_send_broadcast()`.
   - Menambahkan RPC `register_device_token()` untuk mencabut kepemilikan token aktif dari akun lain pada perangkat yang sama.

## 2. Temuan & Langkah yang Masih Tertunda
- **Eksekusi SQL Nyata**: Skrip [rls_security_verification.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/tests/rls_security_verification.sql) belum dieksekusi karena `supabase`, `psql`, dan `docker` tidak tersedia di mesin lokal. Ikuti [staging_setup_guide.md](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/docs/staging_setup_guide.md) sebelum penerapan ke produksi.
- **Kode ADM4 Kelurahan BMKG**: Perlu pengisian kode ADM4 kelurahan resmi BMKG untuk tiap kecamatan agar prakiraan cuaca BMKG per kecamatan dapat aktif penuh.

