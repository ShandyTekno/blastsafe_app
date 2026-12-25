# Laporan Pengujian Integrasi End-to-End (Fase 8C)

Pengujian backend live dijalankan terhadap **Supabase Local** (`http://127.0.0.1:54321`) dan **Mailpit** (`http://127.0.0.1:54324`).

| Area Pengujian | Status | Detail Hasil |
|---|---|---|
| Registrasi, konfirmasi email Mailpit, login & role | **PASS** | Login sebelum verifikasi ditolak; setelah klik link verifikasi dari Mailpit, login berhasil dengan role `citizen`; admin login setelah bootstrap role berhasil. |
| Profil & `public_profiles` | **PASS** | Update `display_name` & `domicile_district_id` berhasil; `anon` ditolak baca `public_profiles`, user terautentikasi berhasil. |
| Status banjir kecamatan (`admin_update_district_status`) | **PASS** | Admin memperbarui `18.71.06` ke `siaga` dan langsung terbaca di `district_statuses`. |
| CRUD Shelter & CCTV | **PASS** | Insert & delete shelter kosong dan kamera CCTV oleh admin berhasil. |
| Submit laporan + Storage privat + Finalisasi + Moderasi | **PASS** | Upload ke `report_media_private` + `finalize_report_upload()` menghasilkan `pending_validation` (tersembunyi dari `anon`), lalu tampil di `get_public_reports()` setelah `publish_manual` + `official_verify`. |
| Forum (Like, Bookmark, Comment) & Moderasi Komentar | **PASS** | Like, bookmark, komentar pada laporan `published` berhasil; `admin_moderate_comment('remove_comment')` berhasil di server. |
| Blokir & Buka Blokir Akun (`admin_set_user_account_status`) | **PASS** | Blokir & buka blokir akun warga oleh admin berhasil via RPC. |
| Broadcast & Inbox Per-User (`user_notification_states`) | **PASS** | Broadcast target kecamatan terbaca oleh warga terkait dan `is_read` tersimpan di `user_notification_states`. |
| AI Moderation, Google OAuth, Phone OTP & FCM Push | **NOT TESTED** | Sengaja dipertahankan dalam state `unavailable` / `pending_validation` karena layanan eksternal belum dikonfigurasi. |
| Pengujian UI interaktif pada perangkat/emulator Android | **NOT TESTED** | Belum ada perangkat/emulator Android fisik yang terhubung saat sesi pengujian ini; verifikasi APK dilakukan melalui `flutter build apk --debug --dart-define-from-file=env.local.json`. |
