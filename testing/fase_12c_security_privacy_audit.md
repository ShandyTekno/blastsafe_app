# Fase 12C — Final Security, Privacy & Production Readiness Audit

- **Tanggal:** 2026-12-26
- **Branch:** `feat/blastsafe-2.0`
- **Target Project Cloud:** `blastsafe-app` (`coniuymxbmntkzwxdfez`)
- **Artefak APK Release Diuji:** `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (`30.1 MB`)

---

## 1. Security Checklist Berdasarkan Severity

| Severity | Domain | Item Pemeriksaan | Status | Keterangan |
|---|---|---|---|---|
| **BLOCKER** | Release Signing | Konfigurasi signing release (`android/app/build.gradle.kts`) | **FAIL (Blocker)** | `buildTypes.release` masih memakai `signingConfigs.getByName("debug")`. Wajib diganti release keystore resmi sebelum distribusi produksi/Play Store. |
| **BLOCKER** | Privacy & Data | Mekanisme penghapusan akun/data mandiri di server | **FAIL (Blocker)** | UI `Hapus Akun` jujur menyatakan layanan penghapusan akun otomatis di server belum aktif. Perlu Edge Function/RPC penghapusan akun & media sebelum rilis publik (UU PDP / Play Data Safety). |
| **HIGH** | Release Binary | Audit secret pada `libapp.so` di `app-arm64-v8a-release.apk` | **PASS** | Hasil pemindaian ASCII pada `lib/arm64-v8a/libapp.so`: `0` kemunculan `GEMINI_API_KEY`, `AI_OUTBOX_WORKER_SECRET`, `service_role`, `PGPASSWORD`, `AIzaSy`, `sb_secret_`. |
| **HIGH** | Auth & RBAC | Pembatasan akses Admin, Warga, Tamu, & Akun Diblokir | **FIXED** | `AuthGuard.canAccessAdmin` sebelumnya hanya memeriksa `session.isAdmin` tanpa `session.emailVerified && !session.isGuest`. Telah diperketat agar selaras dengan `is_active_admin()` di server (menolak tamu, warga, admin diblokir, dan admin belum terverifikasi). |
| **HIGH** | AI Demo Gate | Gate `kDebugMode` pada `AdminModerationController.toggleAiDemoMode` | **FIXED** | Sebelumnya UI switch sudah `if (kDebugMode)`, tetapi method `toggleAiDemoMode()` belum memblokir `!kDebugMode`. Telah diperbaiki agar `isAiDemoMode`, `isAiPanelActive`, `toggleAiDemoMode()`, dan cabang simulasi terkunci ketat pada `kDebugMode`. |
| **HIGH** | AI Pipeline | Keamanan worker outbox (`pg_cron` + `pg_net` + HMAC) | **PASS** | `process_outbox` memakai `AI_OUTBOX_WORKER_SECRET` HMAC-SHA256 bertimestamp (±120s, constant-time), `verify_jwt: true` dengan `ANON_KEY` (tidak mengirim `service_role_key` di `pg_net`), quota guard, fencing token, dan kedua flag AI = `false`. |
| **MEDIUM** | Release Assets | Bundling aset uji `assets/demo_11d/` pada APK release | **OPEN (Non-fatal)** | 4 file sintetis bebas PII (`~111 KB`) masih ikut terkemas di `assets/flutter_assets/assets/demo_11d/`, meskipun kode aksesnya sudah terkunci `kDebugMode`. Disarankan pemisahan asset debug/flavor pada rilis Store. |
| **MEDIUM** | Admin Auth | MFA (Multi-Factor Authentication) untuk akun Admin | **OPEN (Recommended)** | Saat ini login Admin menggunakan Supabase Auth email/password + verifikasi email. Disarankan mengaktifkan TOTP MFA untuk seluruh akun Administrator sebelum operasional penuh. |
| **LOW** | Network Security | `network_security_config.xml` | **PASS** | Cleartext HTTP hanya diizinkan untuk `127.0.0.1`, `localhost`, dan `10.0.2.2`; seluruh koneksi eksternal (Supabase, BMKG, ORS) memakai HTTPS. |
| **LOW** | Push Notification | Kejujuran status FCM setelah penghapusan `firebase_core` | **PASS** | `AppConfig.pushFcmEnabled = false` dan UI Pengaturan Notifikasi secara eksplisit menyatakan push latar belakang (FCM) belum aktif; tidak ada klaim palsu. |
| **INFO** | Disaster Info | Kejujuran sumber BMKG, status banjir, & rute | **PASS** | `DistrictFloodLevel.unknown` dibedakan dari `aman`; AI `RELEVANT` tidak dianggap verifikasi resmi admin; rute tidak diklaim bebas banjir tanpa data jalan aktual. |

---

## 2. Daftar Temuan & Perbaikan Fase 12C
1. **`AuthGuard.canAccessAdmin` (`lib/app/router/auth_guard.dart`):**
   - *Temuan:* `canAccessAdmin` hanya memeriksa `session.isAdmin` (`role == admin && accountStatus == active`) tanpa memeriksa `session.emailVerified` dan `!session.isGuest`.
   - *Perbaikan:* Diperketat menjadi `session.isAdmin && session.emailVerified && !session.isGuest` agar selaras dengan `is_active_admin()` di database.
2. **`AdminModerationController` (`lib/features/admin/moderation/admin_moderation_controller.dart`):**
   - *Temuan:* `toggleAiDemoMode(bool enabled)` dan `isAiDemoMode` belum memeriksa `kDebugMode` di level controller.
   - *Perbaikan:* Menambahkan `if (!kDebugMode) return;` pada `toggleAiDemoMode()` serta guard `kDebugMode` pada getter `isAiDemoMode`, `isAiPanelActive`, dan cabang simulasi `evaluateWithAi()`.
2. **Pemindaian Biner APK Release (`app-arm64-v8a-release.apk`):**
   - Terverifikasi `483` entri ZIP APK, `libapp.so` berukuran `9,110,448` byte bebas seluruh secret backend (`0` temuan).
3. **Automated Security Tests (`test/fase_12c_security_audit_test.dart`):**
   - Menambahkan 6 unit test keamanan untuk feature flag default, RBAC `AuthGuard`, pembersihan sesi/demo state, perbedaan `unknown` vs `aman`, dan akses darurat tamu.

---

## 3. Daftar Production Blockers (Wajib Diselesaikan Sebelum Rilis Store)
1. **Release Keystore Signing:** Mengganti `signingConfigs.getByName("debug")` pada `android/app/build.gradle.kts` dengan release keystore resmi yang disimpan aman di luar Git.
2. **Penghapusan Akun Mandiri Server-Side:** Mengimplementasikan Edge Function/RPC penghapusan akun terautentikasi (reautentikasi + penghapusan data profil/auth/media sesuai kebijakan retensi).
3. **Admin MFA:** Mengaktifkan TOTP MFA pada akun administrator di Supabase Auth.
4. **Pemisahan `assets/demo_11d/` dari Build Release (Disarankan):** Menghapus `assets/demo_11d/` dari `pubspec.yaml` production atau memindahkannya ke flavor/script debug.

---

## 4. Draft Kebijakan Privasi (Privacy Policy) — BlastSafe 2.0

**Tanggal Berlaku:** 26 Desember 2026  
**Pengembang:** Tim BlastSafe (Kota Bandar Lampung)

1. **Data yang Dikumpulkan:**
   - *Data Akun:* Nama tampilan, username, alamat email, foto profil (atau avatar Google OAuth bila dipilih), dan kecamatan domisili.
   - *Data Laporan Bencana:* Foto/video dokumentasi, deskripsi kejadian, kategori, serta koordinat GPS kejadian dan koordinat pengambilan media.
   - *Data Lokasi Perangkat:* Koordinat GPS saat fitur Beranda, Peta, atau Lapor digunakan (hanya dengan izin pengguna).
2. **Tujuan Penggunaan Data:**
   - Menampilkan informasi pemantauan banjir, shelter, CCTV, dan prakiraan cuaca BMKG Kota Bandar Lampung.
   - Memproses moderasi laporan warga sebelum dipublikasikan di Forum dan Peta aktif (maksimal 24 jam di peta untuk laporan banjir/hujan).
   - Menjalankan navigasi rute ke shelter atau lokasi kejadian melalui layanan routing.
3. **Penyimpanan, Keamanan, & Berbagi Data:**
   - Data akun dan laporan disimpan pada infrastruktur **Supabase Cloud** dengan kontrol akses berbasis peran (RLS) dan media privat menggunakan *signed URL* sementara.
   - Layanan pihak ketiga yang digunakan: **BMKG** (data cuaca publik), **OpenStreetMap** (tile peta), **OpenRouteService / HeiGIT** (arah rute), dan **Google OAuth** (autentikasi opsional).
   - Ketika fitur moderasi AI dinonaktifkan (`AI_MODERATION_ENABLED=false`), tidak ada media atau deskripsi warga yang dikirim ke layanan AI eksternal.
4. **Retensi & Penghapusan Data:**
   - Laporan banjir dan hujan otomatis kedaluwarsa dari layer peta aktif setelah 24 jam, sementara arsip Forum dan log audit moderasi disimpan sesuai kebutuhan akuntabilitas publik.
   - Pengguna dapat memperbarui profil, mengganti/menghapus foto profil, atau mengajukan penghapusan akun melalui menu Informasi Akun / kontak admin resmi hingga penghapusan mandiri otomatis diaktifkan.

---

## 5. Draft Ketentuan Penggunaan (Terms of Use) — BlastSafe 2.0

1. **Sifat Informasi Kebencanaan:**
   - BlastSafe menyediakan informasi pemantauan banjir, shelter, CCTV, dan prakiraan cuaca BMKG sebagai alat bantu kesiapsiagaan.
   - Laporan komunitas warga dan rekomendasi AI **bukan** penetapan status darurat resmi pemerintah/BPBD dan **tidak menjamin** kondisi rute bebas banjir.
   - Dalam kondisi darurat mengancam jiwa, pengguna wajib mengikuti arahan resmi BPBD, BASARNAS, dan pihak berwenang setempat.
2. **Aturan Konten Pengguna:**
   - Pengguna dilarang mengunggah hoaks bencana, konten palsu/tidak relevan, data pribadi orang lain tanpa izin, ujaran kebencian, atau menyalahgunakan fitur pelaporan.
   - Administrator berhak menolak, menyembunyikan, atau membatasi akun yang melanggar ketentuan, dengan pencatatan pada audit log.
3. **Ketersediaan Layanan & Atribusi:**
   - Data cuaca bersumber dari **BMKG**; peta menggunakan **OpenStreetMap** (`© OpenStreetMap contributors`); rute menggunakan **OpenRouteService (HeiGIT)**.
   - BlastSafe tidak bertanggung jawab atas gangguan jaringan, keterlambatan pembaruan pihak ketiga, atau penggunaan aplikasi di luar tujuan keselamatan dan informasi kebencanaan.
