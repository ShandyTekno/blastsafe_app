# BlastSafe 2.0 — Pantau. Siaga. Lindungi.

**BlastSafe 2.0** (`v2.0.0-rc.1`) adalah aplikasi mobile Android berbasis **Flutter** dan **Supabase Cloud** untuk pemantauan banjir, informasi cuaca resmi **BMKG**, pemetaan lokasi **shelter evakuasi**, pemantauan **CCTV**, **pusat kontak darurat**, serta **pelaporan kondisi lapangan warga** di wilayah **Kota Bandar Lampung**.

---

## Fitur Utama

### 1. Untuk Warga & Tamu
- **Smart Disaster Monitoring Dashboard (Beranda):**
  - Status banjir resmi per kecamatan yang ditetapkan Administrator (`Aman`, `Waspada`, `Siaga`, `Bahaya`, atau `Belum Ada Informasi`).
  - Prakiraan cuaca resmi **BMKG** per kecamatan beserta waktu pembaruan WIB dan fallback cache saat offline.
  - Ringkasan situasi wilayah (laporan aktif, shelter siap, sisa kapasitas jiwa, CCTV terdaftar), mini map interaktif, shelter terdekat, dan composer cepat untuk membuat laporan.
- **Peta Interaktif & Navigasi Rute:**
  - Marker shelter, CCTV, dan laporan banjir/hujan (siklus aktif 24 jam pada layer peta; arsip tetap tersimpan di Forum).
  - Filter layer kategori (`Semua`, `Shelter`, `Banjir`, `Hujan`, `CCTV`), GPS lokasi saya, dan navigasi rute berkendara / jalan kaki via **OpenRouteService (HeiGIT)** dengan fallback **Google Maps**.
- **Forum Warga 2.0:**
  - Diskusi lapangan dengan foto/video dokumentasi, like, komentar bertingkat, bookmark, share, dan pelaporan konten.
  - Pemisahan yang jelas antara publikasi komunitas/AI dan **Verifikasi Resmi Admin**.
- **Pelaporan Kondisi Lapangan (Kamera Langsung):**
  - Pengambilan foto/video langsung dari kamera, pencatatan koordinat GPS kejadian & pengambilan media, serta reverse geocoding alamat otomatis yang dapat disesuaikan manual.
- **Pusat Darurat & Panduan Mitigasi:**
  - Dapat diakses **tanpa login** dalam Mode Tamu (`SOS 112`, BPBD Bandar Lampung, BASARNAS, PSC 119, Pemadam Kebakaran, Polresta) serta panduan kesiapsiagaan sebelum, saat, dan setelah banjir.
- **Profil, Pengaturan Tema, & Privasi:**
  - Mode Terang & Mode Gelap mandiri, edit profil & avatar (termasuk sinkronisasi avatar Google OAuth), pengecekan username real-time, dan penghapusan akun mandiri server-side (`delete-account`).

### 2. Untuk Administrator
- **Dashboard Operasional & Monitoring Wilayah:** Statistik kanonik laporan, shelter, CCTV, pengguna, serta pembaruan status banjir kecamatan.
- **Moderasi Laporan & Verifikasi Resmi:** Antrean manual, publikasi, verifikasi resmi, penolakan/penghapusan laporan dengan audit log append-only (`admin_audit_logs`).
- **Pengelolaan Data:** CRUD Shelter (dengan proteksi okupansi aktif), CRUD CCTV beserta uji konektivitas aktual, pengelolaan status akun warga, dan siaran pengumuman.
- **Keamanan Admin:** Perlindungan Row Level Security (RLS), role server, dan **TOTP MFA (`aal2`)** beserta prosedur pemulihan melalui Supabase Dashboard.

---

## Tata Cara Menggunakan Aplikasi

### A. Warga & Tamu
1. **Membuka Aplikasi:**
   - Pada layar selamat datang, pilih **Lanjutkan sebagai Tamu** untuk langsung mengakses Beranda, Peta, Forum (baca), Shelter, CCTV, Panduan, dan Pusat Darurat.
   - Pilih **Masuk dengan Email**, **Lanjutkan dengan Google**, atau **Buat Akun Baru** untuk berkontribusi laporan dan berinteraksi di Forum.
2. **Memantau Wilayah & Cuaca BMKG:**
   - Pada tab **Beranda**, ketuk nama kecamatan di header untuk mengganti wilayah pantauan di Bandar Lampung.
   - Ketuk kartu cuaca BMKG untuk melihat detail prakiraan, atau ketuk **Coba Lagi** jika jaringan sempat terputus.
3. **Mencari Shelter & Rute di Peta:**
   - Buka tab **Peta**, pilih filter (`Shelter`, `Banjir`, `Hujan`, `CCTV`), lalu ketuk marker untuk melihat detail kapasitas dan memulai **Petunjuk Arah**.
4. **Mengirim Laporan Lapangan:**
   - Ketuk composer **Laporkan kondisi banjir atau hujan di sekitar Anda...** di Beranda (atau **Buat Laporan** di Forum).
   - Ambil foto/video melalui kamera, pilih kategori, periksa alamat GPS, lalu kirim. Pantau statusnya di **Profil > Laporan Saya**.
5. **Mengatur Tema & Menghapus Akun:**
   - Buka tab **Profil > Tampilan** untuk beralih antara **Mode Terang** dan **Mode Gelap**.
   - Untuk menghapus akun secara permanen, buka **Profil > Pengaturan > Informasi Akun > Hapus Akun**, ketik `HAPUS AKUN`, dan lakukan reautentikasi.

### B. Administrator
1. Masuk melalui **Masuk dengan Email** menggunakan akun berstatus Administrator.
2. Aktifkan TOTP MFA melalui **Profil Admin > Pengaturan Keamanan > Aktifkan TOTP MFA** menggunakan aplikasi Authenticator.
3. Kelola status kecamatan, antrean moderasi laporan, shelter, CCTV, pengumuman, dan pengguna melalui menu navigasi Admin.

---

## Tampilan Aplikasi

| Splash & Identitas | Beranda (Light Mode) | Peta Interaktif |
| :---: | :---: | :---: |
| <img src="testing/ss_10c_splash.png" width="240" alt="Splash Screen" /> | <img src="testing/fase_12e1_home_light.png" width="240" alt="Beranda Light Mode" /> | <img src="testing/fase_12d_peta_light.png" width="240" alt="Peta Interaktif" /> |

| Forum Warga | Pusat Darurat (Mode Tamu) | Profil (Dark Mode) |
| :---: | :---: | :---: |
| <img src="testing/fase_12d_forum_light.png" width="240" alt="Forum Warga" /> | <img src="testing/fase_12d_darurat_light.png" width="240" alt="Pusat Darurat" /> | <img src="testing/ss_10b3_profil_dark.png" width="240" alt="Profil Dark Mode" /> |

---

## Dokumentasi Lengkap
- [Catatan Rilis (`RELEASE_NOTES_2.0.md`)](RELEASE_NOTES_2.0.md)
- [Panduan Pengguna (`USER_GUIDE.md`)](USER_GUIDE.md)
- [Panduan Administrator (`ADMIN_GUIDE.md`)](ADMIN_GUIDE.md)
- [Laporan Final Release Acceptance (`testing/fase_12e1_final_acceptance.md`)](testing/fase_12e1_final_acceptance.md)
