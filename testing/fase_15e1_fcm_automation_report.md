# Laporan Fase 15E.1 — Finalisasi Otomatisasi Push Notification

**Branch:** `feat/blastsafe-2.0`  
**Tanggal:** 27 Desember 2026  

---

## 1. Otomatisasi Pengiriman Backend (Lokal, Belum Diterapkan ke Cloud)

1. **Migrasi 017 ([20261227000017_fcm_notification_outbox.sql](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/migrations/20261227000017_fcm_notification_outbox.sql)):**
   - **Outbox & Trigger:** `private.fcm_push_outbox` dengan `dedupe_key UNIQUE`, trigger `AFTER INSERT` pada `public.broadcast_campaigns` (hanya tindakan Admin sah via RLS) dan `public.notifications` (hanya `recipient_user_id IS NOT NULL`; tidak pernah mengirim ulang notifikasi historis).
   - **Atomic Claim & Recovery:** `private.claim_fcm_outbox_batch()` memakai `FOR UPDATE SKIP LOCKED`, `fencing_token`, dan `locked_until` untuk memulihkan pekerjaan yang macet (`locked_until < now()`), serta `private.skip_stale_fcm_outbox_jobs()` yang menandai job berusia `> 24 jam` sebagai `'skipped'` agar backlog lama tidak terkirim saat `PUSH_FCM_ENABLED` diaktifkan.
   - **Retry Terbatas:** `private.complete_fcm_outbox_job()` melakukan retry bertahap maksimal 4 kali dengan pengecekan `fencing_token`.
   - **Preferensi Default:** Mengisi otomatis `public.user_notification_preferences` untuk seluruh pengguna eksisting dan pengguna baru via trigger `trg_default_notif_prefs_on_user`.

2. **Edge Function `send-push-fcm` ([index.ts](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/functions/send-push-fcm/index.ts)):**
   - Mendukung mode `action: "process_outbox"` terautentikasi HMAC-SHA256 (`x-worker-signature` + `x-worker-timestamp`, skew maks 180 detik).
   - Menyamakan pemetaan `official_announcements` / `official_alerts` ke kolom `official_alerts` di `user_notification_preferences`.
   - Melakukan deduplikasi token aktif per pengiriman serta menonaktifkan token invalid (`UNREGISTERED` / `INVALID_ARGUMENT`).
   - Tetap fail-closed ketika `PUSH_FCM_ENABLED != "true"`.

---

## 2. Integrasi & Preferensi Flutter

- **Registrasi Token Otomatis:** `WargaShell` dan `AdminShell` memanggil `NotificationController.initializeForSession(session)` saat sesi login aktif.
- **Preferensi Persisten:** `SupabaseNotificationRepository.fetchPreferences()` otomatis menyimpan baris default ke `user_notification_preferences` jika sebelumnya `null`.
- **Foreground, Deep Link & Deduplikasi:** `NotificationService.showFcmForegroundNotification()` menampilkan notifikasi lokal saat foreground; `NotificationController._handleForegroundPush()` mencegah duplikasi antara inbox in-app dan push foreground; `handlePushDeepLink()` & `handleLocalNotificationTap()` menavigasi deep link melalui `AppRouter.navigatorKey`.
- **Penonaktifan Token:** `NotificationController.onLogout()` memanggil `clearTokenOnLogout` dan mereset `_initializedUserId`.

---

## 3. Hasil Pengujian Sebelum Deployment

| Pengujian | Cakupan | Hasil |
| :--- | :--- | :--- |
| `flutter analyze --no-pub` | `notification_service.dart`, `notification_controller.dart`, `notification_repository.dart`, `warga_shell.dart`, `admin_shell.dart`, `fase_15e1_fcm_automation_test.dart` | **PASS** (0 error, 1 info pre-existing) |
| `flutter test --no-pub -j 1` | `test/fase_15e1_fcm_automation_test.dart` + `test/notifications_broadcast_test.dart` | **PASS** (6/6 passed) |
| `deno check` & `deno test` (`denoland/deno:alpine`) | `supabase/functions/send-push-fcm/index.ts` + `index_test.ts` | **PASS** (3/3 passed) |
| PostgreSQL 16 Terisolasi (Docker) | Migrasi `001`–`017`, trigger `broadcast_campaigns` & `notifications`, `user_notification_preferences`, stale skip, atomic claim, concurrent claim, stuck job recovery, fencing token, & privilege isolation | **PASS** |

---

## 4. Prosedur Deployment Terkoordinasi (Menunggu Persetujuan)

Skrip deployment terkoordinasi disiapkan di [deploy_15e1_fcm_automation.ps1](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/supabase/cloud/deploy_15e1_fcm_automation.ps1):
1. Jalankan Migrasi 017 dalam satu transaksi (`--single-transaction` / `BEGIN ... COMMIT` + `ON_ERROR_STOP=1`) melalui Session Pooler.
2. Daftarkan `pg_cron` job `blastsafe_fcm_outbox_worker` menggunakan secret HMAC Vault existing (`ai_outbox_worker_hmac_secret`).
3. Deploy ulang Edge Function `send-push-fcm`.
4. Pastikan `PUSH_FCM_ENABLED=false` tetap terjaga hingga pengujian terkendali berikutnya disetujui.
