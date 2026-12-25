# Laporan Verifikasi Keamanan Database & RLS (Fase 8C)

Skrip [rls_security_verification.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/tests/rls_security_verification.sql) dieksekusi langsung pada PostgreSQL 17 lokal (`supabase_db_blastsafe_vpro`) dalam transaksi `BEGIN; ... ROLLBACK;` dengan hasil **exit code 0**.

| Skenario Keamanan | Status | Hasil Aktual |
|---|---|---|
| Registrasi user baru & resolusi konflik username | **PASS** | Trigger `on_auth_user_created` membentuk `profiles` & `user_roles` tanpa error meski username sama. |
| Hak akses `anon` (`public_profiles`, `report_capture_metadata`) | **PASS** | `anon` ditolak (`insufficient_privilege`) membaca `public_profiles` dan `0` baris pada `report_capture_metadata`. |
| Warga belum terverifikasi (`001`) & akun diblokir (`003`) | **PASS** | `is_verified_active_citizen()` bernilai `FALSE` untuk keduanya. |
| Pencegahan eskalasi role ke `admin` oleh citizen | **PASS** | `INSERT` ke `public.user_roles` oleh `authenticated` ditolak (`insufficient_privilege`). |
| Pencegahan bypass GUC (`set_config`) & proteksi `private.rpc_context` | **PASS** | `set_config('app.allow_report_state_mutation', 'true', true)` & `set_config('app.allow_admin_profile_mutation', 'true', true)` gagal melewati guard; `private.rpc_context` tidak dapat diakses oleh `authenticated` maupun `service_role`. |
| Penolakan AI pada status `uploading` & `pending_admin` (anti-race condition) | **PASS** | `ai_apply_assessment()` menolak `uploading` dan mempertahankan `pending_admin` meski job AI lama mengirim `pass`. |
| Pemisahan `publish_manual` vs `official_verify` | **PASS** | `official_verify` ditolak sebelum laporan `published`, dan berhasil setelah `publish_manual`. |
| Isolasi media privat & akses media `published` vs `removed` | **PASS** | `is_published_media_object()` mengembalikan `TRUE` saat `published` dan `FALSE` setelah `removed`. |
| Proteksi audit log append-only (`admin_audit_logs`) | **PASS** | Insert langsung dari admin aplikasi ditolak (`insufficient_privilege`), dan `DELETE` ditolak trigger `prevent_audit_log_mutation()`. |
| Proteksi kapasitas & penghapusan shelter berpenghuni | **PASS** | `DELETE` pada `shl_v1_1` (`currentOccupancy = 35`) ditolak trigger; `shl_v1_2` (`0` penghuni) berhasil dihapus. |
| Broadcast target kecamatan & idempotency | **PASS** | Dua pemanggilan dengan `bc_idem_1` menghasilkan ID kampanye identik; warga kecamatan `18.71.06` menerima notifikasi, warga luar kecamatan tidak melihatnya. |
