# Fase 15 — Consolidated Verification, Bug Fixing & Final Release Readiness

**Tanggal:** 27 Desember 2026  
**Branch:** `feat/blastsafe-2.0`  
**Status Release Gate:** Menunggu sinkronisasi Cloud (Migrasi 015, Shelter 14B, Edge Function `send-push-fcm` + secret FCM) dan persetujuan final sebelum **1x signed release APK build (`arm64-v8a`)**.

---

## 1. Hasil Pengujian Aktual (Lokal & Statis)

| Pemeriksaan | Hasil Aktual | Catatan |
|---|---|---|
| `flutter analyze --no-pub` | **PASS (0 errors)** | 60 `info`/minor warnings (seluruh error kompilasi Fase 14B–14J sudah diperbaiki). |
| `flutter test --no-pub` | **PASS (76 / 76 passed)** | Termasuk unit/widget test baru `test/fase_14_features_test.dart`, pembaruan golden `design_system_preview_test.dart`, & seluruh test regresi existing. |
| Deno Check `send-push-fcm/index.ts` | **PASS (exit 0)** | Diverifikasi via `denoland/deno:alpine` (`deno check /app/index.ts`). |
| PostgreSQL Lokal Terisolasi (`001`–`015` + `02i_pre_commit_assertions_015.sql`) | **PASS (exit 0)** | Diverifikasi pada `public.ecr.aws/supabase/postgres:17.6.1.113` (SECURITY DEFINER, `search_path = ''`, revoke `anon`, 24h expiry, admin-only resolution, & append-only audit log). |
| Verifikasi Perangkat Fisik (`Infinix X6853`) & Cloud 015/14B/14H | **`NOT TESTED`** | Menunggu sinkronisasi Cloud & persetujuan final signed release build. |

---

## 2. Bug yang Ditemukan & Diperbaiki Selama Verifikasi

1. **Peta & Repository Kondisi Akses Jalan (Fase 14D):**
   - `map_screen.dart` sebelumnya hanya memfilter `r.category == ReportCategory.gangguanJalan` pada layer `gangguanJalan` dan belum menyertakan `r.isActiveRoadDisruption`. Diperbaiki beserta pewarnaan marker (`statusBahaya` untuk `impassable`, `statusSiaga` untuk `disrupted`).
   - `public_data_repository.dart` dan `forum_repository.dart` diperbarui untuk memetakan `road_access_status` dan `road_access_resolved_at` dari baris Supabase.
2. **Migrasi 015 & Security Assertions (`02i_pre_commit_assertions_015.sql`):**
   - Pengujian PostgreSQL lokal menemukan 3 bug kritis yang langsung diperbaiki:
     - `anon` masih mewarisi izin `EXECUTE` default -> ditambahkan `REVOKE ALL ... FROM PUBLIC, anon`.
     - `admin_resolve_road_access` terblokir trigger `trg_guard_legacy_laporan_moderation` -> ditambahkan konteks `private.rpc_context` (`report_state_mutation`) dan pembersihannya.
     - `admin_audit_logs` memakai kolom `after_state`, bukan `details` -> diperbaiki ke `after_state`.
3. **Kandidat Shelter Nyata (Fase 14B):**
   - `supabase/cloud/sync_real_shelters_14b.ps1` diperbarui agar **tidak mengarang kapasitas** (`capacity = 0`, `currentOccupancy = 0`, `image_url = null`) untuk 7 lokasi kandidat yang belum terverifikasi aktif sebagai shelter evakuasi permanen.
4. **Kompilasi & Isolasi Test Flutter:**
   - Memperbaiki token `AppColors.surfaceElevatedDark`, `AppColors.hairlineOf`, `AppTypography.bodyS`, duplikasi `_InfrastructureComplaintTile`, field `BmkgWeather.windDirection`, serta isolasi `OpenMeteoService` pada mock test agar `handles GPS denied and weather unavailable honestly` tidak timeout.

---

## 3. Status Supabase Cloud, Shelter & FCM

- **Supabase Cloud saat ini:** Migrasi `001`–`014` terpasang; 16 CCTV jalan aktif terpasang; 4 shelter lama masih ada di `public.shelter` menunggu eksekusi skrip `sync_real_shelters_14b.ps1`.
- **Migrasi 015 (`20261227000015_fase_14_road_access_shelters_and_fcm.sql`):** Siap diterapkan dalam 1 transaksi via `.\supabase\cloud\run_cloud_migration_015.ps1`.
- **Konfigurasi FCM (`blastsafe-app`, Sender ID `967552250800`, `com.group.blastsafe`):**
  - `android/app/google-services.json`, Gradle plugin `com.google.gms.google-services`, `firebase_core`, `firebase_messaging`, `FcmPushService`, dan Edge Function `send-push-fcm` sudah siap & lolos analisis/type-check.
  - `PUSH_FCM_ENABLED` tetap `false` sampai Edge Function `send-push-fcm` di-deploy dan secret `FCM_SERVICE_ACCOUNT_JSON` dipasang melalui Supabase Dashboard (tanpa menyimpan private key di Git/Flutter).

---

## 4. Keterbatasan & Prasyarat Sebelum Final Release Build

1. **Sinkronisasi Cloud terkonsolidasi yang perlu dijalankan/disetujui:**
   - Jalankan `.\supabase\cloud\run_cloud_migration_015.ps1`
   - Jalankan `.\supabase\cloud\sync_real_shelters_14b.ps1`
   - Deploy `send-push-fcm` (`verify_jwt: true`) + pasang secret `FCM_PROJECT_ID=blastsafe-app`, `FCM_SERVICE_ACCOUNT_JSON`, `PUSH_FCM_ENABLED=false` (via Supabase Dashboard)
2. **Pengujian perangkat akhir (`NOT TESTED`):** Setelah release APK `arm64-v8a` dibangun dan dipasang melalui Wireless ADB (tanpa uninstall), seluruh fitur Fase 14B–14J (termasuk 15 CCTV lain, Light/Dark Mode, Back Gesture, Floating Nav, Cuaca Open-Meteo, & WebView) akan diverifikasi langsung pada Infinix X6853.
