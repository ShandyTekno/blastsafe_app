# Fase 12B — Performance, Reliability & Application Optimization

- **Tanggal:** 2026-12-26
- **Branch:** `feat/blastsafe-2.0`
- **Perangkat Uji Fisik:** Infinix X6853 (`11541704B7001062`)
- **Konfigurasi:** `FEATURE_GOOGLE_AUTH_ENABLED=true`, `FEATURE_AI_MODERATION_ENABLED=false`

## 1. Benchmark Before / After (Pengukuran Aktual)

### A. Startup, Memori & Frame Rendering (Profile Build pada Infinix X6853)
| Metrik | Before Optimization | After Optimization | Catatan |
|---|---:|---:|---|
| Cold Start (`TotalTime`) | `2,611 ms` | `1,815 ms` | **-796 ms (~30,5% lebih cepat)** |
| Cold Start (`WaitTime`) | `2,650 ms` | `1,845 ms` | Paralelisasi `Supabase.initialize` + `initializeDateFormatting` & defer `NotificationService` |
| Warm Start (`WaitTime`) | `11 ms` | `12 ms` | Resume dari background instan |
| `MEMINFO` (`TOTAL PSS` / `TOTAL RSS` / `SWAP PSS`) | `210,207 KB` / `234,728 KB` / `91,330 KB` | `320,319 KB` / `444,064 KB` / `440 KB` | Pengukuran before memiliki `91.3 MB` swap; after diukur segera setelah launch (`0.4 MB` swap) |
| `GFXINFO` (5 frame awal) | `1 janky (20.00%)`, p50/p99 `12 ms` | `2 janky (40.00%)`, p50/p99 `42 ms` | Sample awal 5 frame saat splash/init |

### B. Ukuran APK
| Varian APK | Ukuran |
|---|---:|
| `app-debug.apk` (before) | `223.55 MB` |
| `app-profile.apk` (before) | `94.4 MB` |
| `app-profile.apk` (after) | `119.5 MB` |
| `app-armeabi-v7a-release.apk` (after, `--split-per-abi`) | **`28.2 MB`** |
| `app-arm64-v8a-release.apk` (after, `--split-per-abi`) | **`30.1 MB`** |
| `app-x86_64-release.apk` (after, `--split-per-abi`) | **`31.6 MB`** |

### C. Latensi Jaringan Baseline
- Supabase REST (`https://coniuymxbmntkzwxdfez.supabase.co/rest/v1/`): `684 ms`
- BMKG API (`https://api.bmkg.go.id/publik/prakiraan-cuaca?adm4=18.71.01.1001`): `556 ms`

## 2. Daftar Bottleneck & Perbaikan yang Diterapkan

1. **Cold Startup Berurutan (`lib/main.dart`):**
   - *Bottleneck:* `Supabase.initialize`, `initializeDateFormatting('id_ID')`, `initializeDateFormatting('en_US')`, dan `NotificationService().initialize()` dijalankan berurutan sebelum `runApp()`.
   - *Perbaikan:* Menjalankan `Supabase.initialize` + `initializeDateFormatting` secara paralel via `Future.wait` dan menunda `NotificationService().initialize()` menggunakan `unawaited(...)`. Menambahkan batas `PaintingBinding.instance.imageCache.maximumSizeBytes = 64 MB` (`maximumSize = 150`).
2. **Duplikasi Request & Fallback Loop BMKG (`lib/services/bmkg_service.dart`):**
   - *Bottleneck:* 3 import duplikat, tidak ada in-memory TTL cache atau deduplikasi request paralel, serta loop fallback 10 wilayah berurutan (`10 x 5s = 50s` saat offline).
   - *Perbaikan:* Menambahkan in-memory TTL cache 5 menit + in-flight deduplication (`_inFlight`), membatasi fallback cepat maksimal 2 endpoint, dan membersihkan import duplikat.
3. **Deduplikasi Controller Publik & Forum (`public_data_controller.dart`, `forum_controller.dart`):**
   - *Bottleneck:* Pemanggilan `refreshAll()`, `refreshGpsAndWeather()`, dan `loadFeed()` berulang dapat memicu query Supabase ganda secara bersamaan.
   - *Perbaikan:* Menambahkan in-flight `Future` deduplication (`_inFlightRefresh`, `_inFlightGpsWeather`, `_inFlightFeed`).
4. **Dekode Gambar Resolusi Penuh di Memori (`blast_design_widgets.dart`, `blast_feed_post.dart`):**
   - *Bottleneck:* `BlastAvatar` (`CachedNetworkImageProvider`) dan `BlastFeedPost` (`CachedNetworkImage`) belum membatasi dimensi dekode bitmap.
   - *Perbaikan:* Menambahkan `maxWidth`/`maxHeight` terukur pada `BlastAvatar` (`96–360 px`) dan `memCacheWidth: 960` pada `BlastFeedPost`.
5. **Efisiensi Tile Peta & Kepatuhan OSM (`home_screen.dart`, `map_screen.dart`):**
   - *Bottleneck:* Mini map Beranda dan Peta utama menggunakan buffer tile default tanpa `RepaintBoundary` pada mini map.
   - *Perbaikan:* Membungkus mini map `FlutterMap` dalam `RepaintBoundary` dengan `keepBuffer: 1, panBuffer: 0`, serta `keepBuffer: 2, panBuffer: 1` pada `map_screen.dart`, dengan tetap mempertahankan `userAgentPackageName: 'com.group.blastsafe'` dan atribusi `© OpenStreetMap`.
6. **Keamanan Pergantian Akun (`auth_controller.dart`):**
   - *Perbaikan:* `signOut()` kini turut membersihkan `PaintingBinding.instance.imageCache.clear()` dan `clearLiveImages()` selain `clearSignedUrlCache()` agar cache gambar akun sebelumnya tidak tersisa di memori.
7. **Dependensi Tidak Terpakai (`pubspec.yaml`):**
   - *Temuan:* `firebase_core`, `flutter_animate`, `sqflite`, dan `chewie` memiliki **0 import** di `lib/` dan `test/`.
   - *Perbaikan:* Dihapus dari `pubspec.yaml` sehingga memangkas **12 dependensi transitif tidak terpakai** (termasuk `firebase_core_platform_interface`, `wakelock_plus`, `flutter_shaders`, `package_info_plus`). Aset branding dan onboarding original tetap dipertahankan (`onboarding_screen.dart` sudah memakai `cacheWidth: 1200`).

## 3. Verifikasi Kualitas & Keamanan Build
- **`flutter analyze --no-pub`:** **0 error, 0 warning** (53 info).
- **`flutter test`:** **65/65 tests passed** (`All tests passed!`).
- **Audit Keamanan Secret Client:** Pencarian `GEMINI_API_KEY`, `AI_OUTBOX_WORKER_SECRET`, `service_role`, dan `PGPASSWORD` pada `lib/` menghasilkan **0 temuan**. Mode demo AI tetap terkunci pada `kDebugMode`.
- **Pipeline AI & Cloud:** `AI_MODERATION_ENABLED=false`, `AI_AUTO_PUBLISH_ENABLED=false`, `AI_MODERATION_MODE=fixture_only` dipertahankan; tidak ada perubahan schema, RLS, atau scheduler Cloud.
