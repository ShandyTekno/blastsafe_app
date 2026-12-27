# Laporan Implementasi — Fase 15D.1: Modern Evacuation Location Form

**Branch:** `feat/blastsafe-2.0`  
**Tanggal:** 27 Desember 2026  

---

## 1. Ringkasan Perubahan

1. **Redesign Daftar Lokasi Evakuasi (`AdminShelterListScreen`)** pada [admin_crud_screens.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/features/admin/management/admin_crud_screens.dart):
   - Mengganti kartu besar dengan daftar ringkas berbasis `ListView.separated` dan `BlastHairlineDivider`.
   - Menampilkan thumbnail foto lokasi `52x52` (atau placeholder ikon lokasi bila belum ada foto), nama lokasi, kecamatan dan alamat singkat, badge status operasional (`Operasional`, `Belum terkonfirmasi`, `Nonaktif`), waktu verifikasi terakhir (WIB) jika tersedia, serta menu tindakan (`Lihat Detail`, `Edit Lokasi`, `Arsipkan`).
   - Mempertahankan pencarian (nama, kecamatan, alamat) dan filter status berbasis `ChoiceChip`.
   - Menghilangkan seluruh informasi kapasitas maupun okupansi.

2. **Redesign Detail & Form Tambah/Edit Lokasi Evakuasi (`AdminShelterDetailScreen` & `AdminShelterFormScreen`)**:
   - Menggunakan satu form reusable untuk Tambah dan Edit, dengan `PopScope` untuk konfirmasi apabila ada perubahan yang belum disimpan (`_isDirty`).
   - **Foto Lokasi**: area unggah modern dengan pilihan Kamera atau Galeri, pratinjau otomatis foto existing pada mode Edit, serta tombol `Ganti Foto` dan `Hapus` (foto lama tidak dihapus sebelum proses simpan berhasil).
   - **Informasi Lokasi**: input Nama Lokasi Evakuasi, pilihan Kecamatan dari daftar kecamatan Bandar Lampung (`PublicDataController.districts`), Alamat Lengkap dengan tombol reverse-geocoding, serta Tipe Lokasi.
   - **Titik Lokasi**: mini map preview (`FlutterMap` non-interaktif yang dapat diketuk), tombol `Pilih Titik pada Peta` yang membuka `_CoordinatePickerScreen` (mendukung ketuk dan geser peta untuk memindahkan pin + tombol GPS), serta input manual Latitude/Longitude yang tersinkronisasi dua arah dengan validasi rentang (`-90..90` dan `-180..180`).
   - **Status Operasional**: pemilih visual 3 opsi (`Operasional`, `Belum terkonfirmasi`, `Nonaktif`), dengan default lokasi baru **`Belum terkonfirmasi`** (`situational`), serta menampilkan waktu verifikasi terakhir jika ada.
   - **Fasilitas & Kontak**: chip pilihan fasilitas (`Mushola`, `Toilet / MCK`, `Dapur Umum`, `Listrik`, `Air Bersih`, `Posko Medis`, `Ruang Laktasi`, `Parkir`) tanpa memilih fasilitas yang belum diketahui secara otomatis, ditambah input fasilitas lainnya, kontak pengelola (opsional), dan sumber informasi/catatan.
   - **Tombol Aksi & Validasi**: mencegah double-submit via `_saving`, menambahkan tombol `Arsipkan Lokasi` dan `Hapus Lokasi` (dengan dialog konfirmasi) pada mode Edit, serta memperluas `AdminManagementController.validateShelterInput` untuk memvalidasi rentang koordinat.

---

## 2. Hasil Pengujian Terkonsolidasi (Targeted)

| Pemeriksaan | Perintah | Hasil |
| :--- | :--- | :--- |
| Static Analysis | `flutter analyze --no-pub lib/features/admin/management/admin_crud_screens.dart lib/features/admin/management/admin_management_controller.dart test/fase_15d1_evacuation_form_test.dart` | **PASS** (0 issues) |
| Widget & Unit Tests | `flutter test --no-pub -j 1 test/fase_15d1_evacuation_form_test.dart test/admin_management_test.dart` | **PASS** (8/8 passed) |

Cakupan `test/fase_15d1_evacuation_form_test.dart`:
- Daftar ringkas lokasi evakuasi (kecamatan, badge status, filter chip, tanpa kapasitas/okupansi).
- Form Tambah: default status `Belum terkonfirmasi`, validasi koordinat tidak valid vs valid, chip fasilitas tidak auto-selected, penyimpanan data baru.
- Form Edit: pre-populasi data eksisting, parsing chip fasilitas + fasilitas lainnya, serta render Dark Mode dengan `textScaler: 1.35` tanpa exception/overflow.

---

## 3. Catatan & Batasan

- Pengujian perangkat fisik (APK build / `flutter run` / ADB) dan mutasi Supabase Cloud tidak dijalankan pada tahap ini sesuai ketentuan.
- Seluruh fitur AI moderasi produksi, billing, dan broadcast FCM tetap nonaktif.
