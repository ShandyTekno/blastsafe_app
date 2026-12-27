# Laporan Fase 15D — Admin UI/UX Redesign, Automatic Regional Status & Weather Hotfix

- **Tanggal**: 2026-12-27
- **Branch**: `feat/blastsafe-2.0`
- **Basis Commit**: `c90e24f`

---

## 1. Temuan dari Pengujian Perangkat & Root Cause

1. **Cuaca Beranda Stuck & Pull-to-Refresh Tak Berhenti** *(diselesaikan di `c90e24f` / Fase 15C.1)*:
   - Root cause: fallback `selectedDistrict` memakai ADM4 yang salah (`18.71.05.1001` yang mengembalikan error koneksi BMKG) sementara kode kanonik adalah `18.71.05.1002`; race condition `_inFlightWeatherAdm4`; serta belum adanya batas waktu total pada `RefreshIndicator.onRefresh` dan `weatherEarlyFuture`.
2. **Halaman Admin Terlalu Banyak Card Besar & Ruang Kosong**:
   - `AdminDashboardScreen`, `AdminMonitoringScreen`, `AdminReportsScreen`, `AdminManageScreen`, dan `AdminProfileScreen` sebelumnya memakai `GridView.count` ber-aspect-ratio tetap dan card besar terpisah per item.
3. **Status Kecamatan Masih Manual**:
   - Sebelumnya tidak ada pemetaan otomatis kode cuaca resmi BMKG ke status `Normal` / `Waspada` / `Belum Ada Informasi` dan belum ada mekanisme prioritas terpadu.
4. **Foto Profil Pengguna Tidak Muncul di Daftar Pengguna Admin**:
   - Root cause: `ManagedUserItem` (`admin_management_models.dart`) tidak memiliki field `avatarUrl`, `SupabaseAdminManagementRepository.fetchUsers()` tidak mengambil `avatar_url` dari `public.profiles`, dan `AdminUserListScreen` hanya merender `CircleAvatar` inisial hardcoded.
5. **Navbar Admin Belum Selaras dengan Floating Overlay Navbar Warga**:
   - `AdminShell` masih memakai `Scaffold.bottomNavigationBar` dengan background solid tanpa `BackdropFilter` overlay `Stack`.

---

## 2. Solusi & Perbaikan yang Diterapkan

- **Status Wilayah Semi-Otomatis BMKG (`lib/core/models/blast_models.dart`, `lib/features/public_data/public_data_controller.dart`)**:
  - Menambahkan `BmkgDistrictStatusResolver` & `DistrictStatusSource` (`adminManual`, `bmkgAuto`, `unavailable`).
  - Pemetaan kode cuaca resmi BMKG: `0, 1, 2, 3, 4, 5, 10, 45` -> `Normal` (label menggantikan `Aman`); `60, 61, 63, 80, 95, 97` atau peringatan dini aktif -> `Waspada`; gagal/tidak valid -> `Belum Ada Informasi`.
  - Prioritas tunggal di seluruh aplikasi: `Darurat (Admin)` > `Siaga (Admin)` > `Waspada (BMKG)` > `Normal (BMKG)` > `Belum Ada Informasi`. Status `Siaga`/`Darurat` tidak diturunkan otomatis saat cuaca cerah, dan ditandai `Perlu ditinjau` jika >= 24 jam.
  - Batching 20 kecamatan (`refreshAllDistrictWeatherStatuses`) dibatasi maksimal 4 paralel dengan cache 5 menit dan deduplikasi `_inFlightDistrictBatch`.
- **Floating Overlay Navbar Admin (`lib/app/shells/admin_shell.dart`)**:
  - Diubah ke `Stack` overlay dengan `BackdropFilter` (`sigmaX: 12, sigmaY: 12`), tersembunyi saat keyboard terbuka, dan helper `AdminShell.overlayBottomClearance(context)`.
- **Redesign Compact Dashboard Admin (`lib/features/admin/dashboard/admin_dashboard_screen.dart`)**:
  - Unified 2×3 Operational Summary card (angka, judul, deskripsi di kiri; wadah ikon 48dp dengan ikon 28dp di kanan), ringkasan 5 level status wilayah + bar distribusi, grafik tren 7 hari compact, serta pemisahan status `CCTV Terdaftar`, `Aktif Admin`, dan `LIVE Terkonfirmasi`.
- **Redesign Monitoring Wilayah (`lib/features/admin/monitoring/admin_monitoring_screen.dart`)**:
  - Daftar compact ber-divider dengan ikon cuaca di kiri, sumber status (`Otomatis · BMKG` / `Ditetapkan Admin`), prioritas urut `Darurat -> Siaga -> Waspada -> Normal -> Belum Ada Informasi`, serta opsi `Akhiri status manual (kembali ke BMKG)`.
- **Redesign Moderasi Laporan (`lib/features/admin/moderation/admin_reports_screen.dart`)**:
  - Header, banner ringkas AI, unified summary compact 2×2, tombol `Komentar` & `Riwayat`, pencarian, filter, dan daftar laporan sebagai fokus utama.
- **Redesign Kelola Data & Operasional (`lib/features/admin/management/admin_manage_screen.dart`, `admin_crud_screens.dart`)**:
  - Compact grid 2 kolom tinggi mengikuti isi untuk 6 modul inti (termasuk `AdminFloodProneListScreen` yang terhubung ke 5 wilayah rawan banjir Migrasi 016) + divider list `Informasi Publik & Audit`.
- **Redesign Profil Admin (`lib/features/admin/settings/admin_profile_screen.dart`)**:
  - Struktur modern `BlastSettingsGroup` + `BlastSettingsTile` (Identitas, Akun & Keamanan, Preferensi terintegrasi `DisplayAccessibilityScreen` + `Penyimpanan & Cache`, Administrasi + Hak Akses informatif, Bantuan & Informasi versi `2.0.0+3`, dan Logout dengan konfirmasi).
- **Perbaikan Foto Profil Daftar Pengguna Admin (`admin_management_models.dart`, `admin_management_repository.dart`, `admin_crud_screens.dart`)**:
  - Menambahkan `avatarUrl` pada `ManagedUserItem`, memperkaya `fetchUsers()` dengan `SELECT id, avatar_url FROM public.profiles` (tetap di bawah RLS Admin tanpa membuka bucket privat), dan menampilkan `BlastAvatar` (`radius: 22`) dengan fallback inisial nama.

---

## 3. Daftar File Diubah / Ditambahkan

- `lib/core/models/blast_models.dart`
- `lib/features/public_data/public_data_controller.dart`
- `lib/app/shells/admin_shell.dart`
- `lib/features/admin/dashboard/admin_dashboard_screen.dart`
- `lib/features/admin/monitoring/admin_monitoring_screen.dart`
- `lib/features/admin/moderation/admin_reports_screen.dart`
- `lib/features/admin/management/admin_manage_screen.dart`
- `lib/features/admin/management/admin_management_models.dart`
- `lib/features/admin/management/admin_management_repository.dart`
- `lib/features/admin/management/admin_crud_screens.dart`
- `lib/features/admin/settings/admin_profile_screen.dart`
- `test/admin_management_test.dart`
- `test/fase_12c_security_audit_test.dart`
- `test/fase_15d_admin_redesign_test.dart`

---

## 4. Hasil Pengujian Aktual & Kebutuhan Migrasi

- **`flutter analyze --no-pub`**: **`PASS`** (`0` error, `67` info/warning).
- **Targeted & Security/Management/Weather Tests (`-j 1`)**: **`PASS`** (**`22/22` test lulus** pada `fase_15d_admin_redesign_test.dart`, `fase_12c_security_audit_test.dart`, `admin_management_test.dart`, `fase_15c1_weather_refresh_test.dart`).
- **Kebutuhan Migrasi Tambahan**: **Tidak ada**. `fetchUsers()` sudah mengambil `avatar_url` dari `public.profiles` melalui RLS Admin existing, dan status otomatis BMKG berjalan menggunakan `BmkgService` + `PublicDataController`.
- **Pengujian Perangkat Fisik (Infinix X6853)**: **`NOT TESTED`** (menunggu build APK release manual dan verifikasi perangkat oleh pengguna).
