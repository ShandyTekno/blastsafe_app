# Fase 14A.1 — CCTV Camera Directory & Official Deep Linking

- **Tanggal:** 27 Desember 2026
- **Branch:** `feat/blastsafe-2.0` (tag `v2.0.0-rc.1` dipertahankan)
- **Portal Resmi:** `https://seribuwajah.bandarlampungkota.go.id/` (Diskominfo Kota Bandar Lampung)

---

## 1. Audit Direktori & Dukungan Deep Linking Seribu Wajah

### A. Direktori Kamera Resmi (`/local-api/cctvs`)
- Endpoint publik `GET https://seribuwajah.bandarlampungkota.go.id/local-api/cctvs` mengembalikan **259 kamera resmi** beserta `id`, `name`, `category`, `latitude`, `longitude`, `address`, `kelurahan`, `kecamatan`, `status`, dan `streamUrl`.
- Contoh pemetaan dari direktori resmi:

| Source ID | Nama Kamera | Lokasi / Alamat | Kecamatan | Kategori | Stream URL (Portal) |
|---:|---|---|---|---|---|
| `22` | `JEMBATAN MILLENIAL 1 (PTZ)` | Jembatan Milenial Kota Bandar Lampung | Teluk Betung Utara | Jalan Protokol | `https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_22/index.m3u8` |
| `24` | `KECAMATAN KEMILING (PTZ)` | Jl. Teuku Cik Ditiro No.8 | Kemiling | Kantor Kecamatan | `https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_24/index.m3u8` |
| `252` | `TAMAN BERMAIN KALPATARU 1` | Jl. Lap. Kalpataru, Beringin Raya | Kemiling | Jalan Protokol | `https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_252/index.m3u8` |
| `324` | `PERTIGAAN RADEN IMBA KUSUMA` | Pertigaan Raden Imba Kusuma | Kemiling | Jalan Protokol | `https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_324/index.m3u8` |
| `18` | `HALAMAN PEMKOT (PTZ)` | Kantor Pemerintah Kota Bandar Lampung | Teluk Betung Utara | Kantor Pemerintah Kota | `https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_18/index.m3u8` |

### B. Audit Rute & Deep Linking per Kamera (Bukti Aktual)
- `https://seribuwajah.bandarlampungkota.go.id/` → `HTTP 200` (Next.js App Router)
- `https://seribuwajah.bandarlampungkota.go.id/list` → `HTTP 200` (Daftar Resmi)
- `https://seribuwajah.bandarlampungkota.go.id/map` → `HTTP 200` (Peta Resmi)
- `https://seribuwajah.bandarlampungkota.go.id/cctv/22` → **`HTTP 404`**
- `https://seribuwajah.bandarlampungkota.go.id/list/22` → **`HTTP 404`**
- `https://seribuwajah.bandarlampungkota.go.id/camera/22` → **`HTTP 404`**
- Audit bundle JS `/list` (`/_next/static/chunks/06bjon_tb-k1r.js`): tidak membaca `searchParams.get(...)` (`?id=`, `?camera=`, `?search=`).
- Probe `https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_22/index.m3u8`: **`HTTP 525`** (Cloudflare SSL handshake error), sedangkan URL lama `/cctv_22/main_stream.m3u8` mengembalikan **`HTTP 403 Forbidden`**.

**Kesimpulan Keterbatasan:** Portal Seribu Wajah **tidak menyediakan deep link URL per kamera** yang terverifikasi. Sesuai aturan, BlastSafe tidak mengarang URL kamera palsu dan tidak membuat WebView maupun backend relay/bypass Cloudflare.

---

## 2. Alternatif Resmi & Integrasi Flutter ([cctv_screens.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/features/cctv/cctv_screens.dart))
1. **Fallback Direktori Resmi (`/list`):** Apabila `officialPortalUrl` kosong atau berisi URL mentah `.m3u8`/`.mp4`, fallback otomatis mengarah ke `https://seribuwajah.bandarlampungkota.go.id/list` (bukan homepage `/` atau URL `.m3u8`).
2. **Salin Nama Kamera Otomatis:** Saat fallback direktori digunakan, `CctvDetailScreen` menyalin `camera.name` ke clipboard dan menampilkan petunjuk agar pengguna dapat langsung menempelkannya pada kolom pencarian di `/list`.
3. **Direct HLS Tetap Aktif:** Untuk kamera lain yang `stream_url`-nya mengizinkan akses langsung, pemutaran HLS in-app tetap berjalan.

---

## 3. Verifikasi & Status Cloud
- `flutter analyze --no-pub`: **0 error, 0 warning**.
- `flutter test`: **71/71 passed**.
- **Supabase Cloud:** Belum ada penambahan/perubahan baris pada `public.cctv_cameras`. Apabila Anda menyetujui, beberapa kamera rawan banjir (mis. kategori *Wajah Sungai* / titik banjir dari 259 kamera `/local-api/cctvs`) dapat ditambahkan ke `public.cctv_cameras` pada tahap berikutnya.
