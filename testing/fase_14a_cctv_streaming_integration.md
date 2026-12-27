# Fase 14A — BlastSafe CCTV Live Streaming Integration

- **Tanggal:** 27 Desember 2026
- **Branch:** `feat/blastsafe-2.0` (tag `v2.0.0-rc.1` dipertahankan)
- **Keputusan Arsitektur:** **Opsi 2 — Direct HLS + Portal Resmi (Tanpa Backend Relay Tambahan)**

---

## 1. Audit Implementasi CCTV Existing
1. **Data Cloud (`public.cctv_cameras`):**
   - Kamera terdaftar: **`Jembatan Millenial`** (`e169c897-77bb-4ff0-bc6d-e1b04d43b7a7`, `district_id: 18.71.05`, `provider_name: Diskominfo Bandar Lampung`, `stream_type: hls`).
   - `stream_url`: `https://seribuwajah.bandarlampungkota.go.id/cctv_22/main_stream.m3u8`
2. **Hasil Probe Aktual Stream:**
   - `HEAD https://seribuwajah.bandarlampungkota.go.id/cctv_22/main_stream.m3u8` → **`HTTP 403 Forbidden`**.
   - `HEAD https://seribuwajah.bandarlampungkota.go.id/` → `HTTP 200`, `Server: cloudflare`.
   - **Akar Masalah:** Portal Seribu Wajah Pemkot Bandar Lampung dilindungi Cloudflare yang menolak akses langsung ke `.m3u8` dari luar portal resmi. Sesuai prinsip keamanan & kepatuhan, aplikasi **tidak** mengakali/mem-bypass pembatasan akses tersebut.
3. **Implementasi Flutter Existing:**
   - `CctvListScreen`, `CctvDetailScreen`, dan `AdminManagementRepository.probeCctvConnection` sudah terhubung ke Supabase (`cctv_cameras`), mendukung pemutaran HLS langsung via `VideoPlayerController.networkUrl`, pra-cek HTTP HEAD `401/403` (`CctvStreamStatus.restricted`), tombol Coba Lagi, serta fallback ke portal resmi `seribuwajah.bandarlampungkota.go.id`.
   - Dapat diakses dari **Beranda** (Akses Cepat `CCTV`), **Peta** (marker CCTV & tombol `Daftar CCTV`), dan **Daftar CCTV Publik**.

---

## 2. Keputusan Arsitektur & Analisis Hosting Masa Depan
- **Dipilih: Direct HLS + Portal Resmi** (sesuai konfirmasi pengguna *Opsi 2*):
  - Tidak membangun `backend/cctv_engine/` karena kamera publik Pemkot yang tersedia saat ini dibatasi Cloudflare (`403`) dan tidak memiliki izin redistribusi RTSP/relay. Untuk URL HLS (`.m3u8`) resmi yang mengizinkan akses langsung, `video_player` (ExoPlayer Android) sudah memutarnya secara native tanpa biaya server tambahan.
- **Analisis Opsi Hosting (Jika Suatu Saat Membutuhkan Relay RTSP → HLS Berizin):**
  - Kebutuhan per 3–5 stream aktif (relay `-c:v copy` tanpa transcoding): ~1–2 vCPU, 512 MB–1 GB RAM, disk sementara 200 MB untuk segmen HLS (auto-cleanup), bandwidth keluar ~1–2 Mbps per penonton.
  - Opsi hemat biaya: Oracle Cloud Always Free (ARM A1), Railway/Fly.io/Render starter tier, atau VPS lokal Diskominfo.

---

## 3. Perbaikan Flutter yang Diterapkan (`cctv_screens.dart`)
- **Konsistensi Dark Mode:** Mengganti `AppColors.surface` hardcoded pada `CctvDetailScreen` menjadi `AppColors.canvasOf(context)` dan `AppColors.surfaceSubtleOf(context)`.
- **Buffering & Lifecycle Playback:** Menambahkan `ValueListenableBuilder<VideoPlayerValue>` untuk indikator buffering real-time dan memastikan `_controller?.pause()` + `dispose()` menghentikan playback saat meninggalkan layar.
- **Mode Fullscreen Landscape:** Mengubah `CctvFullscreenScreen` menjadi `StatefulWidget` yang mengatur orientasi landscape + `immersiveSticky` saat dibuka dan mengembalikan portrait + `edgeToEdge` saat ditutup.

---

## 4. Verifikasi Pengujian
- `flutter analyze --no-pub`: **0 error, 0 warning** (`53 info`).
- `flutter test`: **71/71 passed** (termasuk `CctvDetailScreen shows browser fallback for external stream` & `ADM-03: Validasi input CCTV & tes koneksi aktual tidak memalsukan LIVE`).
- `Jembatan Millenial` (`seribuwajah.bandarlampungkota.go.id/cctv_22/main_stream.m3u8`): Terkonfirmasi `HTTP 403 Forbidden` pada probe aktual; UI menampilkan status **Akses Terbatas** dan tombol **Buka Portal CCTV Resmi** secara jujur.
