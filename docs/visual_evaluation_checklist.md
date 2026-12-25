# Checklist Evaluasi Visual & Fungsional APK Debug (Fase 8B)

Gunakan checklist ini saat menguji **APK Debug** pada perangkat Android fisik/emulator dibandingkan dengan desain referensi Google Stitch (`docs/design_reference/`).

## 1. Shell & Navigasi Utama
- [ ] **Splash & Onboarding (4 langkah)**: Tipografi `Plus Jakarta Sans`, tombol *Lewati* dan *Lanjutkan sebagai Tamu* responsif tanpa overflow di layar 390×844 px.
- [ ] **WargaShell (5 Tab)**: Beranda — Peta — **Forum (tengah)** — Darurat — Profil. Indikator aktif konsisten (`#2563EB`), tanpa label terpotong.
- [ ] **AdminShell (5 Tab)**: Dashboard — Monitoring — Laporan — Kelola — Profil (terpisah dari navigasi warga).

## 2. Alur Warga & Tamu
- [ ] **Beranda**: Header lokasi + dropdown kecamatan searchable, kartu Status Banjir Kecamatan (`Aman`/`Waspada`/`Siaga`/`Bahaya`/`Belum Ada Informasi` — terpisah jelas), kartu Cuaca BMKG (terpisah dari laporan warga), Pintasan (CCTV, Panduan, Shelter, Darurat), Pengumuman & Laporan Terkini, Badge Notifikasi.
- [ ] **Peta Interaktif**: `flutter_map` full-screen, filter layer chip horizontal, marker foto shelter, marker kategori laporan (laporan cuaca >3 jam bertanda *Belum diperbarui*), marker ungu CCTV, bottom sheet detail tanpa kehilangan posisi peta.
- [ ] **Forum & Buat Laporan**: Feed tanpa form di atas feed, contextual login bottom sheet saat tamu tap Like/Komentar/Bookmark/Buat Laporan, halaman Buat Laporan hanya menyediakan **Kamera Langsung** (tanpa galeri/file picker), 6 kategori, konfirmasi GPS.
- [ ] **Status AI**: Layar proses upload, pemeriksaan AI, lolos AI, menunggu peninjauan admin, AI tidak tersedia (jujur), dan ditolak.
- [ ] **Darurat & Panduan**: Dapat diakses tanpa login/GPS, konfirmasi panggilan telepon (`tel:`), bagikan lokasi dengan persetujuan eksplisit.
- [ ] **Profil & Pusat Notifikasi**: Profil tamu vs warga, edit profil, laporan saya & tersimpan, profil publik (tanpa follow/followers & tanpa email privat), Pusat Notifikasi (3 kategori + detail + deep link).

## 3. Alur Administrator
- [ ] **Dashboard**: Angka kanonik dari data aktual (tanpa angka statis Stitch), grafik tren 7 hari, perhatian & aktivitas terbaru.
- [ ] **Monitoring Wilayah**: Peta monitoring & daftar status kecamatan, ubah status wajib alasan + sinkron ke Beranda & Peta warga.
- [ ] **Kelola Shelter, CCTV & Pengguna**: Tambah/edit shelter simetris + blokir hapus jika okupansi > 0; tambah/edit CCTV + tes koneksi aktual; blokir/buka blokir akun wajib alasan.
- [ ] **Pusat Broadcast & Profil Admin**: Composer target seluruh user / multi-kecamatan, preview tidak mengirim, konfirmasi kirim, status FCM jujur, MFA status jujur (`Belum Dikonfigurasi`), **Pratinjau Tampilan Warga**.
