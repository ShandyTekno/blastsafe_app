# BlastSafe 2.0 — Design System

**Status:** acuan implementasi Flutter.  
**Referensi visual:** `stitch_blastsafe_flood_emergency_app(9).zip`, ekspor Google Stitch berisi 112 layar. Gunakan `screen.png` untuk visual dan `code.html` untuk inspeksi token, struktur, spacing, ikon, dan state. HTML bukan kode produksi Flutter. Layar browser fallback CCTV sudah tersedia pada ekspor final (9); implementasikan state dan CTA resmi sesuai desain.  
**Bahasa UI:** Bahasa Indonesia; wilayah awal Bandar Lampung.  
**Platform:** aplikasi mobile masyarakat dan admin di satu aplikasi.

## 1. Prinsip visual

- Modern, tenang, profesional, mudah dipahami saat pengguna sedang menghadapi kondisi darurat.
- Light mode, Material 3 sebagai fondasi Flutter, komponen kustom sesuai desain Stitch. Jangan kembali ke tema gradasi/emoji dan Roboto lama jika bertentangan dengan desain final.
- Gunakan hierarchy, whitespace, tipografi, ikon outline dan warna semantik, bukan ornamen berlebihan; merah hanya untuk bahaya/aksi destruktif.
- Prioritaskan status banjir resmi wilayah, cuaca terdekat, akses bantuan, dan informasi kejadian. Forum berorientasi laporan, bukan jejaring sosial umum.
- Pertahankan identitas BlastSafe 2.0, logo, gaya kartu dan bahasa visual dari referensi. Jangan meniru persis antarmuka merek media sosial lain; gunakan pola feed yang familiar dengan visual BlastSafe sendiri.
- Screenshot adalah acuan komposisi, bukan data aktual. Jangan menampilkan foto contoh, klaim LIVE, admin BPBD, nama petugas, angka statistik, dan waktu hardcoded sebagai data operasional.

## 2. Token warna final

Token berikut diambil dari konfigurasi Tailwind pada HTML layar utama versi (9). Gunakan satu sumber token Flutter, misalnya AppColors/ThemeExtension; jangan mendefinisikan hex terpisah di setiap layar.

| Token | Hex | Penggunaan |
|---|---|---|
| primary | #2563EB | CTA utama, navigasi aktif, tautan |
| onPrimary | #FFFFFF | teks di primary |
| primaryDark | #0B162B | permukaan gelap cuaca/header kontekstual |
| onPrimaryDark | #FFFFFF | teks di permukaan gelap |
| primaryContainer | #DBEAFE | pill aktif, latar informasi |
| onPrimaryContainer | #1E3A8A | teks ikon pada pill |
| accentCyan | #06B6D4 | aksen cuaca/peta |
| onAccentCyan | #083344 | teks di aksen cyan |
| surface | #F4F7FB | background utama |
| surfaceCard / surfaceContainer | #FFFFFF | kartu, sheet, navigasi |
| surfaceContainerHigh / outline | #E2E8F0 | divider, border |
| onSurface | #0F172A | teks primer |
| onSurfaceSecondary | #64748B | teks sekunder |
| onSurfaceMuted | #94A3B8 | hint/timestamp nonkritis |
| statusAman | #16A34A | hijau |
| statusWaspada | #D97706 | amber |
| statusSiaga | #EA580C | oranye |
| statusBahaya / error | #DC2626 | merah |
| cctv | #7C3AED | ungu CCTV |
| outdated | #94A3B8 | data lama / offline |

| Semantik | Latar lembut | Teks label |
|---|---|---|
| Aman / tersedia | #DCFCE7 | #166534 |
| Waspada / perlu perhatian | #FEF3C7 | #92400E |
| Siaga | #FFEDD5 | #9A3412 |
| Bahaya / ditolak | #FEE2E2 | #991B1B |
| CCTV / pemeriksaan AI (visual dibedakan lewat label + ikon) | #F3E8FF | #5B21B6 |
| Lama / offline / belum diketahui | #F1F5F9 | #475569 |
| Informasi | #DBEAFE | #1E3A8A |

Jaga kontras teks pada chip, tombol dan peta (target WCAG AA); warna bukan satu-satunya indikator. Token muted boleh disesuaikan untuk teks kecil agar terbaca. Tidak wajib menambah dark mode pada fase ini.

## 3. Tipografi

Font **Plus Jakarta Sans** (400/500/600/700/800), sesuai Stitch. Bundel font berlisensi atau gunakan integrasi font yang sudah tersedia; fallback ke sans-serif sistem jika font gagal. Hindari ketergantungan jaringan untuk tampilan informasi darurat.

| Gaya | Ukuran (sp) | Line height (sp) | Weight |
|---|---:|---:|---:|
| Display desktop | 44 | 48 | 700 |
| Display mobile | 32 | 38 | 700 |
| Headline L | 24 | 30 | 700 |
| Headline M | 20 | 26 | 700 |
| Title L | 18 | 24 | 700 |
| Title M | 16 | 22 | 600 |
| Title S | 14 | 20 | 600 |
| Body L | 15 | 22 | 400 |
| Body M | 14 | 20 | 400 |
| Body S | 12 | 17 | 400 |
| Label L | 14 | 18 | 600 |
| Label M | 12 | 16 | 600 |
| Label S | 12 | 14 | 500 |

Skala teks pengguna harus tetap berfungsi. Jangan paksa satu baris untuk status/alamat/pesan penting. Format waktu: relatif (mis. 10 mnt lalu), dan waktu lengkap pada detail dalam zona Asia/Jakarta. Gunakan unit jelas °C, km/jam, %, km, jiwa.

## 4. Layout dan ukuran

- Spacing: 4, 8, 12, 16, 20, 24 logical px; margin halaman 16; section gap 24; gap kartu normal 12–16.
- Radius desain: 8, 12, 16, 20, 24; pill full. Kartu/gambar utama umumnya 16–20; gunakan border #E2E8F0 yang lembut, elevasi hanya bila membantu hierarchy.
- SafeArea untuk status bar, notch, keyboard, gesture bar. Tidak boleh ada tombol utama tertutup keyboard atau navbar.
- Target sentuh kontrol minimal 48×48 logical px; ukuran ikon umum 20–24. AppBar mengikuti desain per layar; navigasi bawah melekat pada viewport, bukan di tengah scroll.
- Mobile-first; list dan form satu kolom pada HP. Lebar adaptif, pertahankan rasio media dengan crop yang tidak menyembunyikan konten penting; tablet boleh dua kolom untuk daftar/admin bila ruang memadai.
- Gunakan scroll native, lazy list, pagination. Tidak ada horizontal overflow (kecuali strip chip/kartu yang memang bisa digeser).
- Motion referensi: state 120 ms ease-out, masuk surface 240 ms, keluar 160 ms. Flutter implicit animations/transisi ringan; hormati pengaturan reduced motion. Shimmer/skeleton singkat, hindari animasi berulang yang mengganggu informasi kritis.

## 5. Komponen yang dapat digunakan kembali

| Komponen | Isi dan state |
|---|---|
| AppShell warga | 5 tab: Beranda, Peta, Forum, Darurat, Profil. Ikon aktif biru/pill soft, label jelas. |
| AppShell admin | 5 tab: Dashboard, Monitoring, Laporan, Kelola, Profil. Identitas admin jelas; bukan tab warga yang diganti parsial. |
| AppHeader | judul halaman, kembali bila subhalaman, aksi relevan. |
| PrimaryButton / secondary / destructive | loading, disabled, pressed, error; destructive konfirmasi. CTA biru solid, sekunder outline/tint; hindari disabled tanpa alasan. |
| StatusChip | Aman/Waspada/Siaga/Bahaya, ketersediaan, status CCTV, publikasi/moderasi. Ikon + label, bukan hanya warna. |
| SourceLabel | BMKG, laporan warga, pembaruan admin, penyedia CCTV resmi; tampilkan timestamp dan state lama/tidak tersedia. |
| WeatherCard | navy gelap, kondisi/suhu, lokasi aktif, kelembapan/angin jika tersedia, prakiraan dan detail. |
| DistrictStatusCard | status admin, nama kecamatan, waktu update, catatan, tombol detail. Tidak menyiratkan BMKG menentukan status banjir. |
| QuickActionTile | Shelter, CCTV Publik, Panduan, Kontak Darurat; icon tile soft. |
| ReportCard | avatar, nama, username, waktu, kategori, badge publikasi/verifikasi, teks, media, lokasi, like/comment/share/save, menu konteks. |
| MediaPreview | foto/video capture, aspect fit, play/pause, fullscreen; thumbnail error; jangan autoplay audio. |
| MapMarker / MapSheet | shelter foto bangunan + status, laporan sesuai kategori, CCTV ungu, user location, laporan lama abu; clustering bila padat; bottom sheet detail menjaga konteks viewport. |
| Search / FilterChip | input pencarian, aktif/nonaktif, clear, empty result; filter kategori/status/district sesuai halaman. |
| AdminStatCard | metrik terhitung dari data, label jelas, link detail jika relevan, tanpa angka fiktif. |
| FormField | label persisten, hint, helper, required, inline error; simpan/peringatan unsaved changes. |
| BottomSheet / Dialog | backdrop, judul, tindakan utama/sekunder, close/back dan SafeArea; konfirmasi panggilan/penghapusan/moderasi. |
| StateView | loading, empty, failed, offline, permission denied, retry, cached data + timestamp. |
| NotificationCard | kategori, status prioritas, sumber, waktu relatif, indikator belum baca, deep link. |

Gunakan Material Symbols Outlined sesuai Stitch atau ikon Flutter setara yang konsisten. Gunakan gambar realistis yang relevan dan aset BlastSafe yang sah dimiliki; foto CCTV berasal dari feed yang benar, bukan foto laporan. Placeholder di mode demo jelas dilabeli.

## 6. Pedoman per layar utama

- **Splash/onboarding:** logo konsisten, onboarding ringkas empat langkah sesuai desain; lewati kapan pun, akses tamu terlihat. Login satu gerbang (warga/admin), opsi email, Google, HP, daftar, mode tamu; tidak ada selector role yang memberi hak admin.
- **Beranda:** top bar logo, dropdown lokasi, tombol gunakan lokasi saya dan notifikasi; status kecamatan resmi; weather card; akses cepat; pengumuman; observasi warga sekitar terpisah dari BMKG; laporan terbaru.
- **Peta:** peta interaktif benar-benar dapat pan/zoom, bukan gambar peta statis; search, layer chips, legend, recenter, sheet marker dan shortcut daftar shelter/CCTV. Shelter icon utamakan foto bangunan; jika gagal gunakan ikon bangunan. Filter tidak menampilkan item privat/ditahan.
- **Forum:** feed modern dibangun sesuai gaya BlastSafe, tombol Buat Laporan di area header seperti Stitch (FAB boleh hanya jika benar-benar lebih baik pada layout yang sama; tidak duplikasi), filter kategori dan status. Detail menyediakan semua aksi, termasuk Share yang sudah tersedia pada ekspor final. Form laporan merupakan halaman terpisah.
- **Darurat:** area SOS yang jelas, panggilan dikonfirmasi, kontak dan panduan tetap bisa dibuka tanpa login/GPS; opsi bagikan lokasi jika GPS tersedia. Jangan menyebut petugas otomatis dikirim hanya karena tombol ditekan.
- **Profil:** tampilan tamu dengan CTA masuk; warga menampilkan identitas, riwayat laporan sendiri, simpanan, edit, pengaturan, keluar; profil lain hanya identitas dan posting publik, tanpa followers/follow.
- **Admin:** ringkasan, monitoring peta dan kecamatan, moderasi AI/manual, CRUD shelter/CCTV, pengguna/notifikasi dan akun. Struktur form tambah/edit simetris; tampilan histori dan validasi jelas.

## 7. Badge publikasi yang tidak boleh disamakan

- **Lolos Pemeriksaan AI** (ungu): konten dinilai layak dipublikasikan; bukan jaminan kondisi benar.
- **Dipublikasikan oleh Admin** (biru): admin menyetujui publikasi manual; belum tentu terverifikasi fakta.
- **Terverifikasi Admin** (hijau): tindakan verifikasi resmi terpisah, admin mencatat bukti dan waktu.
- **Menunggu Validasi / Menunggu Peninjauan** (amber): hanya pelapor/admin; tidak ada di feed/peta publik.
- **Ditolak / Dihapus**: akses privat sesuai hak dan histori audit; bukan marker publik.
- Gunakan label konsisten di Forum, detail, peta, beranda, notifikasi, riwayat, dan admin. Tanda email terverifikasi milik akun bukan badge verifikasi laporan.

## 8. State dan kualitas desain

- Cuaca resmi vs observasi warga; status resmi vs laporan komunitas; CCTV aktual vs ilustrasi; data cache vs data baru; tidak boleh dipertukarkan.
- CCTV: loading → terhubung (LIVE hanya bila stream benar-benar live dan tervalidasi) / offline / gagal / format eksternal; sediakan Buka di Browser bila URL sumber resmi tersedia. Jangan fake loading/live.
- Laporan lama tetap terlihat, dengan waktu pengamatan dan banner kondisi saat ini belum diketahui. Ambang >3 jam ada pada mockup; gunakan nilai konfigurasi setelah disepakati, bukan menghapus laporan otomatis.
- Gunakan copy keselamatan yang tidak menjanjikan jalur aman real-time atau batas kedalaman tertentu tanpa dasar resmi. Angka/fakta contoh dari desain bukan data produksi.
- Sediakan empty/loading/error/offline/permission denied pada setiap fitur yang membutuhkan jaringan, sensor, atau data.
- Validasi visual di perangkat kecil, ukuran normal, dan besar; cek teks panjang, rotasi/fullscreen CCTV, keyboard, serta gesture back. Utamakan 360–430 dp dan text scale tinggi.
- Jangan mengorbankan fungsi atau aksesibilitas demi menyalin posisi piksel dari screenshot panjang.
