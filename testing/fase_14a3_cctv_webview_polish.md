# Fase 14A.3 — Finalisasi CCTV WebView & UI/UX Polish

**Tanggal:** 27 Desember 2026  
**Branch:** `feat/blastsafe-2.0`  
**Status Implementasi:** Selesai (integrasi `CctvPortalWebViewScreen` untuk seluruh 16 kamera & penyederhanaan UI `CctvDetailScreen`).  
**Status Pengujian:**
- **PoC WebView `JL PANGERAN ANTASARI 1` (ID `299`):** **PASS** pada Infinix X6853 (`adb-11541704B7001062-J9ZJvD._adb-tls-connect._tcp`) — pencarian otomatis, pemilihan kamera tepat, dan pemutaran video live berjalan (`currentTime = 16.1s`).
- **15 Kamera Lainnya (`22`, `190`, `271`, `237`, `301`, `300`, `333`, `282`, `247`, `324`, `340`, `31`, `295`, `239`, `323`), Light/Dark Mode final, & Flutter Analyze/Test:** **`NOT TESTED`** (sesuai batasan tidak menjalankan `flutter run`/`test`/`analyze`, build APK, emulator, atau ADB pada tahap ini).

---

## 1. Integrasi WebView Reusable (`CctvPortalWebViewScreen`)

File: [`lib/features/cctv/cctv_portal_webview_screen.dart`](../lib/features/cctv/cctv_portal_webview_screen.dart) (menggantikan `cctv_portal_webview_poc.dart`).

- **Cakupan seluruh 16 kamera:** Menggunakan `SeribuWajahTarget.fromCamera(camera)` untuk memetakan nama resmi & ID sumber:
  - Kamera existing **`Jembatan Millenial`** dipetakan otomatis ke nama resmi **`JEMBATAN MILLENIAL 1 (PTZ)`** dengan ID sumber **`22`**.
  - Seluruh 15 kamera `Jalan Protokol` lainnya menggunakan nama resmi dan ID sumber dari `streamUrl` (`/cctv_<id>/`).
- **Pencarian & pemilihan persis:** Pencocokan dilakukan per baris (`lines.indexOf(normTarget) !== -1`) sehingga `JL PANGERAN ANTASARI 1` tidak tertukar dengan `JL PANGERAN ANTASARI 2`, dengan fallback pencocokan `cctv_<sourceId>`.
- **Tanpa label PoC & tanpa bypass:** Seluruh label `(PoC)` dan indikator debug dihapus. Tidak ada modifikasi autentikasi maupun pengakalan Cloudflare (`CLOUDFLARE_CHALLENGE` ditangani dengan instruksi manual / fallback browser).
- **Lifecycle & pengalaman pengguna:**
  - Loading indicator selama halaman dimuat, status `LIVE · <nama>` hanya muncul setelah elemen `<video>` benar-benar berjalan (`!video.paused && video.readyState >= 2 && video.currentTime > 0.3`).
  - Timeout (~20 detik) menampilkan opsi `Coba Lagi` dan `Buka di Browser` (browser eksternal **hanya** ditawarkan saat WebView gagal/dibatasi).
  - Pada `dispose()`, playback `<video>` dihentikan dan WebView diarahkan ke `about:blank` agar stream tidak terus berjalan di latar belakang.
  - Atribusi resmi (`Sumber resmi: Seribu Wajah · Diskominfo Bandar Lampung`) dan token tema adaptif Light/Dark Mode dipertahankan.

---

## 2. Penyederhanaan Halaman Tayangan CCTV (`CctvDetailScreen`)

File: [`lib/features/cctv/cctv_screens.dart`](../lib/features/cctv/cctv_screens.dart)

- **State gagal / belum tersedia (`_OfflineCctvCard`):**
  - Judul: **`Tayangan CCTV Belum Tersedia`**
  - Deskripsi: **`Video tidak dapat diputar langsung melalui pemutar BlastSafe. Coba muat ulang atau gunakan portal resmi tanpa keluar dari aplikasi.`**
  - **Hanya 2 tombol:**
    1. Tombol utama (`BlastPrimaryButton`): **`Buka di WebView`** (warna biru primary, ikon video, keterangan *"Tonton melalui portal resmi di dalam BlastSafe."*).
    2. Tombol sekunder (`BlastSecondaryButton`): **`Coba Lagi`** (outline button, ikon refresh, keterangan *"Muat ulang pemutar video langsung."*).
  - Menghapus tombol duplikat `Buka Portal Resmi`, tombol `Buka di WebView Portal (PoC)`, serta tombol `Buka di Browser Eksternal (Cadangan)` dari halaman utama detail CCTV.
- **Status Koneksi Informatif:**
  - `LIVE` hanya jika video benar-benar berjalan.
  - `Akses Langsung Terbatas` untuk `restricted` (HTTP 403).
  - `Tersedia via Portal` untuk kamera Seribu Wajah dengan status `error`/`offline`/`unsupported` (tidak menyatakan kamera fisik mati karena HTTP 403/525).
- **Informasi kamera dipertahankan:** Nama kamera, alamat/lokasi, status koneksi, penyedia resmi (`Diskominfo Bandar Lampung`), dan waktu pemeriksaan terakhir.
