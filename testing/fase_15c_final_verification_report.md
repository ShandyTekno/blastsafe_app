# Laporan Fase 15C — Consolidated Verification & Final Release Gate

- **Tanggal**: 2026-12-27
- **Branch**: `feat/blastsafe-2.0`
- **Status Umum**: `PASS` (Verifikasi Kode, Unit/Widget Test, & PostgreSQL Lokal 001–016) · `NOT TESTED` (Migrasi 016 Cloud & Perangkat Fisik/APK)

---

## 1. Hasil Pengujian Aktual

| Pemeriksaan | Hasil | Detail Aktual |
|---|---|---|
| `flutter analyze --no-pub` | `PASS` | 0 errors, 61 info/warning (14,9s). |
| Targeted & Regression Flutter Tests (15 file) | `PASS` | **81/81 tests passed, 0 failed**: `admin_management_test` (5), `auth_profile_test` (10), `forum_report_test` (5), `notifications_broadcast_test` (3), `ai_moderation_test` (6), `design_system_preview_test` (2), `fase_11g_admin_ai_demo_test` (2), `fase_14_features_test` (5), `foundation_test` (9), `public_core_test` (7), `fase_15b_verification_test` (5), `fase_11e_ai_integration_test` (4), `fase_12c_security_audit_test` (6), `gemini_ai_moderation_11b_test` (8), `responsive_layout_test` (4). |
| PostgreSQL Lokal Terisolasi (`001`–`016` + `02j_pre_commit_assertions_016.sql`) | `PASS` | Container `public.ecr.aws/supabase/postgres:17.6.1.113`: seluruh migrasi `001`–`016` dan pre-commit assertions (5 data 24 Des 2026, RLS citizen block, `guard_shelter_integrity()` tanpa kapasitas fiktif, `facilities TEXT[]`) lulus (`exit=0`). |
| Supabase Cloud Secrets & Flag Check (Read-Only) | `PASS` | `PUSH_FCM_ENABLED=false`, `AI_MODERATION_ENABLED=false`, `AI_AUTO_PUBLISH_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`, `FCM_PROJECT_ID` & `FCM_SERVICE_ACCOUNT_JSON` terpasang. |
| Edge Function `send-push-fcm` Auth Gate | `PASS` | `POST /functions/v1/send-push-fcm` tanpa autentikasi mengembalikan `HTTP 401`. |
| Penerapan Migrasi `016` ke Supabase Cloud | `NOT TESTED` | Menunggu persetujuan pengguna untuk menjalankan `.\supabase\cloud\run_cloud_migration_016.ps1`. |
| Pengujian Perangkat Fisik (Infinix X6853) & Live FCM | `NOT TESTED` | Ditahan hingga APK release `arm64-v8a` dibangun dan diinstal secara manual oleh pengguna. |

---

## 2. Bug yang Ditemukan & Diperbaiki Selama Fase 15C

1. **Analyzer Errors (`14 errors`)**:
   - Mengganti pemanggilan `BlastStatusBadge` -> `BlastBadge` pada `home_screen.dart`, `map_screen.dart`, dan `settings_screens.dart`.
   - Memperbaiki `AppColors.surfaceOf` -> `AppColors.surfaceElevatedOf` di `home_screen.dart` dan `AppColors.textMuted` -> `AppColors.textMutedOf(context)` di `map_screen.dart`.
   - Menambahkan import `package:url_launcher/url_launcher.dart` di `map_screen.dart`.
   - Menambahkan `@Deprecated` getter `occupancyPercent` pada `Shelter` (`app_models.dart`) untuk kompatibilitas layar legacy `lib/screens/shelter_screen.dart` tanpa menampilkannya di UI v2.
   - Memperbarui `test/admin_management_test.dart` (`ADM-02`) dan `test/public_core_test.dart` (`Belum Ada Shelter Operasional`).
2. **Test Hang pada `public_core_test.dart`**:
   - Root cause: `PublicDataController._refreshAllInternal()` kini membaca `SharedPreferences`, sedangkan `public_core_test.dart` belum memanggil `SharedPreferences.setMockInitialValues({})` di `setUp()`. Setelah ditambahkan, seluruh 7 test lulus dalam 1 detik.
3. **Skema `public.shelter.facilities` (`TEXT[]` vs `String`)**:
   - Pengujian PostgreSQL lokal menemukan `public.shelter.facilities` bertipe `TEXT[]` dari Migrasi `015`.
   - Memperbaiki `Shelter.fromJson`/`toJson` (`lib/models/app_models.dart`) agar mem-parse `List` menjadi teks rapi untuk UI dan mengirim `List<String>` saat `upsert` ke PostgREST, serta memperbarui `supabase/cloud/02j_pre_commit_assertions_016.sql`.

---

## 3. Status Migrasi `016`, Lokasi Evakuasi, Wilayah Rawan Banjir & FCM

- **Migrasi `016` (`supabase/migrations/20261227000016_flood_prone_zones_and_shelter_simplification.sql`)**:
  - Runner single-transaction siap dijalankan: `.\supabase\cloud\run_cloud_migration_016.ps1` (berisi migrasi + `02j_pre_commit_assertions_016.sql` + pencatatan `schema_migrations`).
- **Lokasi Evakuasi (`public.shelter`)**:
  - 9 baris di Cloud seluruhnya `is_verified_active = False` (6 kandidat nyata nonaktif + 3 legacy nonaktif; `shl_1798219443229` & `shl_gor_saburai` sudah dihapus).
  - Citizen UI menampilkan `0` lokasi evakuasi operasional tanpa data dummy dan tanpa angka kapasitas/okupansi fiktif.
- **5 Lokasi Wilayah Rawan Banjir (24 Desember 2026)**:
  - Tersedia di `PublicDataController.floodProneZones`, Beranda (`Wilayah Rawan Banjir`), Peta (filter `Rawan Banjir` + marker oranye riwayat), dan siap disinkronkan ke tabel `public.flood_prone_zones` melalui Migrasi `016`.
- **FCM Readiness**:
  - Konfigurasi Firebase (`blastsafe-app` / `com.group.blastsafe`), `google-services.json`, `send-push-fcm`, dan cleanup token saat logout (`user_device_tokens`) siap; `PUSH_FCM_ENABLED=false` dipertahankan sampai uji 1 perangkat terisolasi setelah APK terbaru terpasang.

---

## 4. Risiko Tersisa & Kesiapan Release APK

- **Risiko Tersisa**:
  1. Perilaku runtime pada perangkat fisik (khususnya WebView 16 kamera Seribu Wajah terhadap perubahan DOM portal eksternal, blur navbar pada GPU perangkat, dan pertukaran token OAuth2 + pengiriman FCM aktual) masih berstatus `NOT TESTED` sampai APK `arm64-v8a` dibangun dan diuji di Infinix X6853.
  2. Tabel `public.flood_prone_zones` di Cloud belum dibuat sebelum `.\supabase\cloud\run_cloud_migration_016.sql` -> `run_cloud_migration_016.ps1` dijalankan.
- **Kesiapan Signed Release APK**: `android/key.properties`, `android/app/blastsafe-release.jks`, `android/app/google-services.json`, dan seluruh kode Dart siap (`0` error analisis, `81/81` test lulus).
