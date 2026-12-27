# Laporan Pengujian FCM Terisolasi (Opsi A) & Penyempurnaan Opsi B

**Branch:** `feat/blastsafe-2.0`  
**Tanggal:** 27 Desember 2026  
**Perangkat Pengujian:** Infinix X6853  
**Akun Pengujian:** `warga@gmail.com` (`id=6864294a-37a5-4056-bfe7-f3ccbdec06c1`)  

---

## 1. Hasil Pengujian Opsi A (APK Existing, Terisolasi)

### 1.1 Preflight Keamanan Cloud (Read-Only)
- `cron.job`: hanya `blastsafe_ai_outbox_worker` (tidak ada job FCM).
- `information_schema.triggers` terkait FCM/HTTP: `[]` (kosong).
- `supabase_functions.hooks`: tabel tidak tersedia (tidak ada webhook aktif).
- `net.http_request_queue` pending count: `0`.
- Token FCM perangkat uji (`user_device_tokens`): 1 token Android aktif (`token_preview: cr9M4pYjSa...(142 chars)`).
- Preferensi akun uji (`user_notification_preferences`): `null` — sehingga **pengujian filter preferensi pengguna belum terbukti pada eksekusi Opsi A ini**.

### 1.2 Hasil Pengiriman & Penerimaan Aktual
- **Uji 1 (Background):** `{"ok":true,"sent":1,"failed":0,"revoked_invalid_tokens":0}`
- **Uji 2 (Terminated / Aplikasi Ditutup):** `{"ok":true,"sent":1,"failed":0,"revoked_invalid_tokens":0}`
- **Bukti Perangkat:** Screenshot lockscreen Infinix X6853 (pukul 7:36 / 19:36) menampilkan notifikasi sistem Android `"Uji FCM Aplikasi Ditutup (Terisolasi)"` dengan ikon BlastSafe.

### 1.3 Verifikasi Pengembalian Flag Server (Read-Only)
- `npx supabase secrets list --remote=coniuymxbmntkzwxdfez -o json` memverifikasi:
  - `PUSH_FCM_ENABLED`: `fcbcf165908dd18a9e49f7ff27810176db8e9f63b4352213741664245224f8aa` (**`false`**)
  - `AI_MODERATION_ENABLED`: `fcbcf165908dd18a9e49f7ff27810176db8e9f63b4352213741664245224f8aa` (**`false`**)
  - `AI_AUTO_PUBLISH_ENABLED`: `fcbcf165908dd18a9e49f7ff27810176db8e9f63b4352213741664245224f8aa` (**`false`**)

---

## 2. Penyempurnaan Opsi B (Client & Persiapan Backend)

### 2.1 Perubahan Client Flutter (Belum Di-build ke APK)
1. **Registrasi token otomatis saat login aktif:**
   - [warga_shell.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/app/shells/warga_shell.dart) dan [admin_shell.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/app/shells/admin_shell.dart) kini memanggil `NotificationController.initializeForSession(session)` otomatis di `initState`.
2. **Foreground notification handler & deduplikasi:**
   - [notification_service.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/services/notification_service.dart) menambahkan `showFcmForegroundNotification` (channel `blastsafe_fcm_alerts`) dan `onTapNotification`.
   - [notification_controller.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/features/notifications/notification_controller.dart) menghubungkan `onForegroundMessage` (dengan deduplikasi `_seenDedupeKeys` serta filter `preferencesAllowsDeepLink`) dan `onNotificationOpened` / `handleLocalNotificationTap` untuk deep link via `AppRouter.navigatorKey`.
3. **Penonaktifan token saat logout / hapus akun:**
   - `NotificationController.onLogout(session)` memanggil `_pushGateway.clearTokenOnLogout` serta mereset `_initializedUserId = null`; penghapusan akun pada Migrasi 014 sudah menghapus baris `user_device_tokens`.

### 2.2 Persiapan Mekanisme Event Backend (Belum Diterapkan ke Cloud)
- **Migrasi 017 (lokal):** [20261227000017_fcm_notification_outbox.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/migrations/20261227000017_fcm_notification_outbox.sql) menyiapkan tabel `private.fcm_push_outbox`, trigger enqueue pada `public.admin_notifications` dan `public.notifications` dengan `dedupe_key UNIQUE`, serta `private.claim_fcm_outbox_batch()`.
- **Edge Function `send-push-fcm` (lokal):** [index.ts](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/functions/send-push-fcm/index.ts) menambahkan deduplikasi token aktif per pengiriman sambil mempertahankan `PUSH_FCM_ENABLED` fail-closed dan pemeriksaan `user_notification_preferences`.

### 2.3 Kebutuhan Deployment Sebelum Mengaktifkan Produksi
1. Penerapan Migrasi 017 ke Supabase Cloud (dengan persetujuan terpisah).
2. Penambahan worker terotorisasi (HMAC + `pg_cron`/`pg_net`) untuk memproses `private.fcm_push_outbox` dan redeployment `send-push-fcm`.
3. Build & instalasi APK terbaru agar perubahan client Opsi B aktif di perangkat, diikuti pengujian end-to-end foreground, deep link, dan preferensi pengguna (yang sebelumnya `null`).

---

## 3. Verifikasi Lokal Opsi B
- `flutter analyze --no-pub lib/services/notification_service.dart lib/features/notifications/notification_controller.dart lib/app/shells/warga_shell.dart lib/app/shells/admin_shell.dart`: **PASS** (0 issues).
- `flutter test --no-pub -j 1 test/notifications_broadcast_test.dart`: **PASS** (3/3 passed).
- Tidak ada build APK maupun mutasi Cloud tambahan yang dijalankan pada tahap ini.
