# BlastSafe 2.0 — User Flow & Screen Map

**Acuan:** 112 layar desain Google Stitch versi (9), termasuk state CCTV browser fallback. Semua folder di bawah mengacu pada nama folder sebenarnya dalam ZIP. Tujuan dokumen: menghubungkan tampilan statis menjadi aplikasi yang dapat dinavigasi dan digunakan, bukan membuat 112 widget terpisah tanpa integrasi.

## 1. Arsitektur navigasi

Satu aplikasi Flutter, satu auth gateway, dua shell role. Mode tamu memakai shell warga dengan permission gate; bukan role admin/warga ketiga dalam database.

```mermaid
flowchart TD
  S[Splash] --> C{Sesi valid?}
  C -->|Tidak| O{Onboarding selesai?}
  O -->|Belum| I[4 layar onboarding]
  I --> G[Gerbang masuk]
  O -->|Ya| G
  G -->|Tamu| W[Shell warga mode tamu]
  G -->|Email, Google, HP, daftar| A[Autentikasi server]
  A --> R{Role dan persyaratan valid?}
  R -->|Admin berwenang| D[Shell admin]
  R -->|Warga aktif dan verified| V[Shell warga]
  R -->|Email belum terverifikasi / profil belum lengkap| E[Verifikasi dan lengkapi profil]
  E --> R
  E -->|Jelajahi sebagai tamu| W
  C -->|Ya| R
  W -->|Aksi interaktif| L[Login kontekstual]
  L -->|Nanti| W
  L -->|Masuk| A
  W -->|Darurat| SOS[Pusat Darurat]
  V --> SOS
  D -->|Pratinjau warga| W
```

### Tab roots dan rute

Contoh namespace konseptual (gunakan router proyek lama apabila cocok; nama path boleh disesuaikan).

| Warga/tamu | Admin |
|---|---|
| /warga/beranda | /admin/dashboard |
| /warga/peta | /admin/monitoring |
| /warga/forum | /admin/laporan |
| /warga/darurat | /admin/kelola |
| /warga/profil | /admin/profil |

Subrute contoh: /report/:id, /report/new, /report/:id/comments, /shelter/:id, /cctv/:id, /district/:id, /profile/:username, /notifications, /guide/:stage, /admin/shelters/:id/edit, /admin/cctv/:id/edit, /admin/reports/:id/review, /admin/users/:id, /admin/notifications/new. ID diperiksa server. Jangan membawa URL HTML relatif ke Flutter. Navigation stack per tab dipertahankan bila mungkin; root tetap di bottom nav, detail/form/modal menggunakan back yang benar. Tidak membuat loop login saat menekan back atau login gagal.

### Guest gate dan deep link

- Guest/akun belum memenuhi syarat boleh membuka informasi, forum/detail/komentar publik, Peta, Darurat, Panduan dan CCTV.
- Aksi yang memerlukan akun (like/komentar/balasan/simpan/membuat laporan/membuka profil pengguna lain; share toolbar sesuai usulan gate) memunculkan `15_sheet_login_kontekstual`. Setelah auth+email verified, kembalikan pengguna ke layar, posisi scroll dan intent semula; jangan langsung mengulang kirim data/aksi destruktif.
- Deep link laporan publik dapat dibuka oleh tamu; jika laporan tidak publik/dihapus atau user tak berhak melihat, tampilkan unavailable tanpa membeberkan alasan/konten privat. Deep link admin selalu diperiksa role; tidak hanya menyembunyikan tombol.
- Logout → sesi dibersihkan → shell tamu/gerbang masuk. Admin ke mode warga harus jelas sebagai pratinjau, bukan pemberian role baru. Tidak membawa data/mode privilege admin ke UI warga.
- Izin GPS/kamera/notifikasi diminta saat dibutuhkan, bukan blokir splash. Darurat & panduan selalu punya jalur tanpa login/izin lokasi.

## 2. Onboarding dan autentikasi (15 layar)

1. Splash mengecek status onboarding, session, role aktif, email verified dan status blokir secara aman; gagal jaringan → retry atau tampilan publik/cache.
2. Empat onboarding: kesiapsiagaan → pantau sekitar → berbagi info → bantuan darurat; tombol Lanjut/Lewati/Akhiri, status completion tersimpan lokal.
3. Gerbang Masuk: Email / Google / Nomor HP / Buat Akun Baru / Lanjutkan sebagai Tamu.
4. Email login: input → validasi → auth → role server → shell admin atau warga (verified & profil lengkap); gagal tampilkan error. Lupa password → request → buka tautan reset resmi → password baru → login.
5. Daftar: nama, username unik, email, password, konfirmasi, persetujuan syarat → create warga → cek email → verified → lengkapi profil bila perlu → shell warga; kirim ulang dengan cooldown, skip sementara sebagai tamu.
6. Google: provider auth → cek assertion email/status → lengkapi profil jika baru → verify email bila perlu → shell warga, atau shell admin hanya jika hak server sudah ada.
7. Nomor HP: input nomor → kirim OTP → verifikasi OTP → akun lama atau lengkapi profil → tambahkan/link email, verifikasi → warga aktif. OTP tidak melonggarkan email verification. Expired/invalid/resend/ganti nomor.
8. Login kontekstual dari interaksi: tampilkan sheet, success kembali ke intent, cancel tetap pada halaman. Session expired di aksi privat → gate/retry; tidak kehilangan akses publik.

Referensi: folder 01 sampai 15 pada inventaris terakhir (termasuk splash, onboarding, recovery, profil completion).

## 3. Alur warga/tamu

### 3.1 Beranda, pilih wilayah dan cuaca

```text
warga_beranda
 ├─ Dropdown lokasi / GPS → b1_pemilihan_lokasi_kecamatan → pilih wilayah → beranda update
 ├─ Kartu status kecamatan → b1_detail_status_banjir_kecamatan → lihat peta / panduan
 ├─ Weather card BMKG → b1_detail_cuaca_bmkg → pilih kecamatan lain
 ├─ Shelter → b2_daftar_shelter_evakuasi → detail shelter / rute
 ├─ CCTV → b2_daftar_cctv_publik → detail tayangan / peta
 ├─ Panduan → warga_panduan_keselamatan (tab sebelum/saat/setelah)
 ├─ Darurat → warga_darurat_sos
 ├─ Bell → warga_notifikasi → b1_detail_notifikasi → deep link target valid
 ├─ Observasi warga sekitar → detail laporan / peta
 └─ Laporan terkini → warga_forum_warga / forum_detail_postingan
```

Lokasi pengguna jika izin ada → peroleh kecamatan → load status dari admin dan cuaca yang cocok; bila pengguna memilih wilayah lain, hanya lokasi aktif baca yang berubah. Jika data tidak ada, tampilkan unavailable/cached timestamp, tidak default Aman atau cuaca cerah. Pilihan manual/recenter selalu tersedia.

### 3.2 Peta, marker, detail

```text
warga_peta_interaktif
 ├─ Filter layer → b2_filter_lapisan_peta → terapkan tanpa reset viewport
 ├─ Tap shelter marker foto → b2_peta_shelter_terpilih → b2_detail_shelter
 │   └─ Petunjuk arah → b2_rute_evakuasi → provider navigasi yang sah
 ├─ Tap banjir → b2_peta_laporan_banjir → forum_detail_postingan
 ├─ Tap hujan → b2_peta_laporan_hujan → detail laporan + sumber warga
 ├─ Tap laporan cuaca lama → b2_peta_cuaca_lama → detail laporan / cuaca BMKG
 ├─ Tap CCTV → b2_peta_cctv_terpilih → b2_detail_tayangan_cctv
 ├─ Daftar Shelter → b2_daftar_shelter_evakuasi → detail → peta
 └─ Daftar CCTV → b2_daftar_cctv_publik → detail → peta
```

Peta query viewport/filter, cluster → tap cluster zoom/expand; recenter memerlukan lokasi; layer lain (Potensi Banjir, Cuaca Ekstrem, Gangguan Jalan, Kondisi Pulih) gunakan komponen marker laporan yang sama dengan kategori sesuai data. Marker tidak memuat laporan yang pending, rejected atau removed. Ketika reports/shelter berubah dari admin/backend, feed/detail/peta sinkron.

### 3.3 CCTV

```mermaid
flowchart TD
  C[Tap marker atau daftar CCTV] --> P[Detail CCTV]
  P --> T{Format didukung dan stream tersedia?}
  T -->|Ya| V[Player in-app]
  V --> F[Fullscreen / kembali]
  T -->|Format eksternal| B[Fallback browser resmi]
  T -->|Offline / error| O[Status offline atau gagal]
  O -->|Coba lagi| T
  O -->|URL resmi tersedia| B
  B -->|Buka browser| E[Portal penyedia resmi]
  B -->|Kembali| P
  F --> P
```

Layar: b2_detail_tayangan_cctv, b2_cctv_layar_penuh, b2_cctv_offline_gagal, b2_cctv_buka_di_browser. Bedakan sukses live, snapshot dengan timestamp, offline, jaringan putus dan unsupported. Dilarang menganggap foto ilustrasi sebagai tayangan.

### 3.4 Forum

```text
warga_forum_warga
 ├─ Cari/filter → forum_pencarian_filter → hasil → detail
 ├─ Tap posting → forum_detail_postingan
 │   ├─ Media → forum_fullscreen_media
 │   ├─ Lokasi → warga_peta_interaktif (focus ID laporan)
 │   ├─ Komentar → forum_komentar_balasan → tulis/reply (login gate)
 │   ├─ Avatar/username → b4_profil_pengguna_lain (login gate)
 │   ├─ Like / Bookmark / Share → interaksi sesuai izin
 │   └─ Laporkan Konten → forum_laporkan_konten → konfirmasi/hasil
 └─ Buat Laporan → auth + email gate → laporan_buat_laporan
```

Aksi feed dan detail memakai repository/state post yang sama agar like count, komentar, bookmark dan status sinkron. Share pada detail juga wajib sesuai desain final. Post publik boleh dibaca tanpa akun, tetapi data pelapor privat tidak. Feed hanya laporan publik. Penyortiran newest/filter sesuai UI; back tidak mengulang reload seluruh list tanpa alasan.

### 3.5 Buat laporan, dokumentasi dan pemeriksaan

```mermaid
flowchart TD
  S[Buat Laporan] --> A{Warga aktif + email verified?}
  A -->|Tidak| L[Login / verifikasi]
  L --> A
  A -->|Ya| F[Form laporan terpisah]
  F --> K[Pilih kategori dan deskripsi]
  K --> C[Kamera langsung foto atau video]
  C --> P[Preview / retake]
  P --> G[Ambil GPS dan konfirmasi lokasi]
  G --> V{Form, media, GPS valid?}
  V -->|Tidak| F
  V -->|Ya| U[Upload privat dengan ID unik]
  U -->|Gagal| R[Retry / draft / cancel]
  R --> U
  U -->|100% dan valid| AI[AI memeriksa di server]
  AI -->|Lolos| PB[Published melalui AI]
  AI -->|Meragukan / tidak sesuai| M[Menunggu admin: privat]
  AI -->|Error / unavailable| X[Menunggu validasi: privat]
  X -->|Retry job sama| AI
  X -->|Ajukan manual| M
  M -->|Admin setujui| PA[Published melalui admin]
  M -->|Admin tolak| D[Ditolak: privat]
  PB --> PUB[Forum + Peta + notifikasi]
  PA --> PUB
  PUB -->|Admin verifikasi berdasar bukti| VERIFIED[Terverifikasi Admin]
  D --> HIS[Riwayat laporan saya: alasan]
```

- Form: kategori, deskripsi, capture foto/video, preview/retake, GPS/time, validasi → kirim. Kamera foto/video native, tanpa galeri; GPS denied/gagal → retry/kelola izin, jangan fake koordinat. Data capture beda dengan pin kejadian jika disesuaikan.
- Upload 0–100% → pemeriksaan otomatis hanya ketika server menyatakan selesai. Action "lanjut di latar belakang" berarti status/job dipertahankan sesuai platform, tidak berpura-pura berhasil. User dapat kembali dan cek riwayat/notifikasi.
- Screen AI progress tidak boleh menawarkan "Lihat Postingan Dipublikasikan" sebelum status server benar-benar published. "Lolos AI" = konten layak, belum resmi; "Menunggu peninjauan" = tidak publik; "Menunggu validasi" saat gangguan = tidak publik; rejected dengan alasan admin; notifikasi personal untuk pelapor.
- Review admin bisa mempublikasi konten tertahan yang memenuhi kebijakan tanpa sekaligus memverifikasi kebenaran. Verifikasi resmi dengan bukti/timestamp terpisah. Penghapusan setelah publikasi menghilangkan item dari seluruh query publik.

### 3.6 Notifikasi

Pusat Notifikasi → tab Peringatan, Kejadian Sekitar, Aktivitas. Tap item → detail atau route tujuan (status kecamatan, report, shelter, informasi resmi, komentar atau riwayat laporan). Tanda dibaca/semua, waktu/prioritas dan state kosong. Jika referensi privat/hilang, layar unavailable. Guest melihat informasi publik; aktivitas pribadi membutuhkan akun. Preferensi dan izin push dibuka dari Profil.

### 3.7 Darurat dan panduan

```text
warga_darurat_sos
 ├─ Panggil SOS / kontak instansi → b4_konfirmasi_panggilan_darurat
 │   ├─ Batal → tetap
 │   └─ Panggil → aplikasi telepon perangkat (konfirmasi sistem jika berlaku)
 ├─ Lokasi saat ini → b4_bagikan_lokasi_saat_ini → preview → share sheet / salin
 ├─ Shelter terdekat → daftar/detail/rute shelter (GPS opsional)
 └─ Panduan → warga_panduan_keselamatan
      ├─ Persiapan → b1_panduan_sebelum_banjir
      ├─ Saat Banjir → tab konten utama panduan
      └─ Pasca Banjir → b1_panduan_setelah_banjir
```

Darurat selalu dapat diakses, termasuk guest, GPS denied dan offline sejauh data tersedia. Jika tidak dapat menelepon, tampilkan nomor yang telah diverifikasi dan instruksi menggunakan aplikasi telepon, bukan klaim bantuan dikirim. Bagikan lokasi hanya jika pengguna memilih; preview koordinat/timestamp/akurasi. Tidak memberikan jaminan keamanan rute/ketinggian genangan.

### 3.8 Profil dan pengaturan

```text
warga_profil (atau b4_profil_pengguna_tamu)
 ├─ Edit → b4_edit_profil_pribadi → simpan/error
 ├─ Laporan Saya → b4_riwayat_laporan_saya → detail state
 ├─ Tersimpan → b4_laporan_tersimpan → detail publik
 ├─ Akun → b4_pengaturan_akun → perubahan metode, password, hapus akun, logout
 ├─ Notifikasi → b4_pengaturan_notifikasi → preferensi + radius 5 km tetap
 ├─ Privasi → b4_pengaturan_privasi → izin sistem, visibilitas
 └─ Keluar → konfirmasi → mode tamu
```

Profil lain berisi identitas publik dan laporan publik; tidak follow/follower. Riwayat pribadi menampilkan draft bila didukung, uploading, reviewing AI, pending, published, verified, rejected/removed sesuai hak. Tidak bocorkan private data melalui feed/marker.

## 4. Alur admin

### 4.1 Dashboard dan Monitoring

```text
admin_dashboard
 ├─ Status kecamatan → admin_monitoring / b5_daftar_status_banjir_kecamatan
 ├─ Tindakan prioritas → detail laporan/shelter/CCTV yang relevan
 ├─ Moderasi AI → b5_ai_moderation_center / admin_laporan
 ├─ Kelola Shelter/CCTV → admin_kelola → daftar terkait
 ├─ Siaran Info → b6_form_kirim_notifikasi
 └─ Riwayat → b5_riwayat_moderasi / b6_riwayat_aktivitas_admin

admin_monitoring
 ├─ Peta layer + marker → detail publik/admin sesuai tipe
 ├─ Daftar Kec. → b5_daftar_status_banjir_kecamatan → b5_detail_monitoring_kecamatan
 └─ Ubah Status → b5_form_ubah_status_banjir → level + alasan + konfirmasi
      └─ Server authorized → history + update semua tampilan + notifikasi resmi sesuai aturan
```

Dashboard angka nyata, tidak hardcode dari desain. Status AI/service link menuju halaman yang sesuai. Tampilan resmi dan warga memakai data status yang sama.

### 4.2 AI, review manual, publikasi, verifikasi

```text
admin_laporan
 ├─ Pusat AI → b5_ai_moderation_center
 ├─ Antrean manual → b5_antrean_pemeriksaan_manual
 ├─ Pilih laporan → b5_detail_hasil_analisis_ai (media + teks + metadata + alasan AI)
 │   ├─ Setujui publikasi → b5_konfirmasi_persetujuan_laporan
 │   │   └─ opsional verifikasi resmi (hanya bila bukti cukup, aksi terpisah)
 │   ├─ Verifikasi resmi → bukti + alasan + konfirmasi
 │   ├─ Tolak → b5_konfirmasi_penolakan_laporan → alasan → privat
 │   ├─ Hapus/pembatasan konten → konfirmasi + alasan → tidak publik
 │   └─ Profil pelapor → b6_detail_pengguna / tindakan blokir berizin
 ├─ Komentar dilaporkan → b5_moderasi_komentar → hapus/pertahankan + alasan
 └─ Riwayat → b5_riwayat_moderasi
```

Setiap aksi server memverifikasi role, target, state saat ini, idempotency/concurrency dan reason. Pelapor dinotifikasi setelah perubahan; audit log actor, action, reason, timestamp. Jangan mengubah level banjir kecamatan dari suatu hasil AI.

### 4.3 Kelola Shelter dan CCTV

```text
admin_kelola
 ├─ Kelola Shelter → b6_daftar_shelter
 │   ├─ Tambah → b6_form_tambah_shelter → validasi → simpan
 │   └─ Detail → b6_detail_shelter_admin → b6_form_edit_shelter
 │        └─ Nonaktif/hapus → b6_konfirmasi_hapus_shelter
 └─ Kelola CCTV → b6_daftar_cctv
     ├─ Tambah → b6_form_tambah_cctv
     ├─ Detail → b6_detail_cctv_admin → b6_form_edit_cctv
     ├─ Uji koneksi → b6_preview_tes_koneksi_cctv → hasil aktual/retry
     └─ Hapus → b6_konfirmasi_hapus_cctv
```

- Tambah/edit berbagi form dan validator (foto bangunan, pin, kapasitas, fasilitas, deskripsi/status; CCTV URL stream, portal resmi, provider, tipe dan status).
- Shelter dengan okupansi > 0: jangan langsung hapus; konfirmasi kondisi/relokasi/update data. Usulan aman: nonaktif/arsip atau blokir hapus permanen sampai kosong.
- Perubahan sukses dari server → daftar, detail, peta, KPI dan publik sinkron. Jika data gagal disimpan, jangan menampilkan sukses.
- CCTV tes koneksi hanya ke sumber yang sah dan diizinkan; UI status berdasarkan probe/playback aktual, bukan pilihan manual "sukses".

### 4.4 Manajemen akun dan komentar

admin_kelola → b6_manajemen_pengguna (search/filter) → b6_detail_pengguna → b6_riwayat_laporan_pengguna / b6_konfirmasi_blokir_akun / b6_konfirmasi_buka_blokir_akun. Hanya aksi sesuai status aktif/diblokir; alasan dan audit. Ketika akun diblokir, backend menolak interaksi baru, termasuk token lama; informasi bantuan tetap dapat dibaca tamu. Moderasi komentar dari admin_laporan → b5_moderasi_komentar; hapus/pertahankan tindakan yang jelas, alasan dan audit.

### 4.5 Broadcast admin

```text
b6_pusat_pengelolaan_notifikasi
 ├─ b6_form_kirim_notifikasi
 │   ├─ isi judul/pesan, kategori dan prioritas
 │   ├─ b6_pemilihan_target_notifikasi
 │   │   └─ Kecamatan tertentu → b6_pemilihan_kecamatan (search multi-select)
 │   ├─ b6_preview_notifikasi
 │   ├─ b6_konfirmasi_pengiriman
 │   └─ enqueue server → status pengiriman (queued/sent/failed) → histori
 └─ b6_riwayat_notifikasi → b6_detail_notifikasi_admin
```

Admin boleh seluruh pengguna atau kecamatan tertentu, bukan mengubah radius 5 km event warga. Preview tidak mengirim. Idempotent send dan audit. Tautan opsional target valid; notifikasi warga dapat dibuka sesuai akses.

### 4.6 Profil admin

admin_profil → b6_edit_profil_admin / b6_ubah_kata_sandi_admin / b6_pengaturan_keamanan_admin / b6_riwayat_aktivitas_admin / buka tampilan warga / logout. Reauth tindakan sensitif sesuai provider. Jangan mendemokan keamanan yang tidak benar-benar diimplementasikan.

## 5. Edge cases dan hasil yang diharapkan

| Skenario | Hasil |
|---|---|
| Tamu melihat posting lalu klik like | Sheet login; cancel tetap membaca; setelah memenuhi syarat kembali ke posting. |
| OTP sukses tapi email belum verified | Baca publik saja; verifikasi email untuk aksi forum. |
| GPS off ketika Darurat | Kontak/panduan tersedia; lokasi tidak diketahui, opsi bagikan GPS disabled dengan alasan. |
| GPS/kamera off ketika buat laporan | Validasi mencegah kirim; retry/izin; tidak upload galeri/koordinat palsu. |
| Upload 72% / putus internet | Belum masuk AI; retry media/job yang sama, state jujur. |
| AI tidak respons / hasil tidak valid | Privat pending, opsi retry/admin; tidak tayang atau broadcast. |
| AI pass | Publik tanpa menunggu admin, badge AI dan belum verifikasi. |
| Admin publish manual | Publik dengan source admin dan belum resmi kecuali tindakan verifikasi jelas. |
| Admin remove post | Hilang dari feed/map/search; deep link tidak tampil konten privat. |
| CCTV gagal | Offline/gagal/unsupported, retry atau browser resmi jika tersedia. |
| Peta menampilkan observasi lama | Timestamp dan badge belum diperbarui, bukan kondisi terkini. |
| Shelter/status admin berubah | Data publik ikut konsisten; tidak ada angka hardcoded berbeda. |
| Klik notifikasi event di luar 5 km | Tidak dikirim dari engine sekitar; broadcast resmi terpisah. |
| Session admin hilang/role dicabut | Route admin ditolak, tidak menampilkan data rahasia cache. |

## 6. Inventaris screen ZIP final dan pemetaan implementasi

Daftar folder di bawah diekstrak dari ekspor (9) dan dikelompokkan menurut fungsi. Setiap folder memiliki screen.png dan code.html. Banyak gambar mewakili state/dialog, bukan semuanya halaman route penuh. Implementasi boleh memakai widget reusable; setiap state perilaku tetap harus tercakup. Jangan generate ulang layout yang sama semata agar jumlah file Dart sama dengan jumlah screen.

### Autentikasi & onboarding (15)

- `01_splash_screen`
- `02_onboarding_1_kesiapsiagaan`
- `03_onboarding_2_pantau_sekitar`
- `04_onboarding_3_berbagi_info`
- `05_onboarding_4_bantuan_darurat`
- `06_gerbang_masuk_tamu`
- `07_masuk_email_warga_admin`
- `08_daftar_akun`
- `09_verifikasi_email`
- `10_masuk_nomor_hp`
- `11_verifikasi_otp`
- `12_lengkapi_profil`
- `13_lupa_kata_sandi`
- `14_reset_kata_sandi`
- `15_sheet_login_kontekstual`

### Shell warga (7)

- `warga_beranda`
- `warga_darurat_sos`
- `warga_forum_warga`
- `warga_notifikasi`
- `warga_panduan_keselamatan`
- `warga_peta_interaktif`
- `warga_profil`

### Beranda: cuaca, wilayah, panduan, notifikasi (6)

- `b1_detail_cuaca_bmkg`
- `b1_detail_notifikasi`
- `b1_detail_status_banjir_kecamatan`
- `b1_panduan_sebelum_banjir`
- `b1_panduan_setelah_banjir`
- `b1_pemilihan_lokasi_kecamatan`

### Peta, shelter & CCTV (14)

- `b2_cctv_buka_di_browser`
- `b2_cctv_layar_penuh`
- `b2_cctv_offline_gagal`
- `b2_daftar_cctv_publik`
- `b2_daftar_shelter_evakuasi`
- `b2_detail_shelter`
- `b2_detail_tayangan_cctv`
- `b2_filter_lapisan_peta`
- `b2_peta_cctv_terpilih`
- `b2_peta_cuaca_lama`
- `b2_peta_laporan_banjir`
- `b2_peta_laporan_hujan`
- `b2_peta_shelter_terpilih`
- `b2_rute_evakuasi`

### Forum: pencarian, detail, interaksi (5)

- `forum_detail_postingan`
- `forum_fullscreen_media`
- `forum_komentar_balasan`
- `forum_laporkan_konten`
- `forum_pencarian_filter`

### Pembuatan laporan & kamera (6)

- `laporan_buat_laporan`
- `laporan_kamera_foto`
- `laporan_kamera_video`
- `laporan_konfirmasi_gps`
- `laporan_pilih_kategori`
- `laporan_preview_dokumentasi`

### Status upload dan pemeriksaan AI (6)

- `ai_laporan_dipublikasikan`
- `ai_laporan_ditolak`
- `ai_menunggu_peninjauan`
- `ai_pemeriksaan_ai_tidak_tersedia`
- `ai_proses_pemeriksaan_ai`
- `ai_proses_upload`

### Darurat dan profil warga (10)

- `b4_bagikan_lokasi_saat_ini`
- `b4_edit_profil_pribadi`
- `b4_konfirmasi_panggilan_darurat`
- `b4_laporan_tersimpan`
- `b4_pengaturan_akun`
- `b4_pengaturan_notifikasi`
- `b4_pengaturan_privasi`
- `b4_profil_pengguna_lain`
- `b4_profil_pengguna_tamu`
- `b4_riwayat_laporan_saya`

### Shell admin (5)

- `admin_dashboard`
- `admin_kelola`
- `admin_laporan`
- `admin_monitoring`
- `admin_profil`

### Monitoring dan moderasi admin (10)

- `b5_ai_moderation_center`
- `b5_antrean_pemeriksaan_manual`
- `b5_daftar_status_banjir_kecamatan`
- `b5_detail_hasil_analisis_ai`
- `b5_detail_monitoring_kecamatan`
- `b5_form_ubah_status_banjir`
- `b5_konfirmasi_penolakan_laporan`
- `b5_konfirmasi_persetujuan_laporan`
- `b5_moderasi_komentar`
- `b5_riwayat_moderasi`

### CRUD, pengguna, notifikasi & profil admin (28)

- `b6_daftar_cctv`
- `b6_daftar_shelter`
- `b6_detail_cctv_admin`
- `b6_detail_notifikasi_admin`
- `b6_detail_pengguna`
- `b6_detail_shelter_admin`
- `b6_edit_profil_admin`
- `b6_form_edit_cctv`
- `b6_form_edit_shelter`
- `b6_form_kirim_notifikasi`
- `b6_form_tambah_cctv`
- `b6_form_tambah_shelter`
- `b6_konfirmasi_blokir_akun`
- `b6_konfirmasi_buka_blokir_akun`
- `b6_konfirmasi_hapus_cctv`
- `b6_konfirmasi_hapus_shelter`
- `b6_konfirmasi_pengiriman`
- `b6_manajemen_pengguna`
- `b6_pemilihan_kecamatan`
- `b6_pemilihan_target_notifikasi`
- `b6_pengaturan_keamanan_admin`
- `b6_preview_notifikasi`
- `b6_preview_tes_koneksi_cctv`
- `b6_pusat_pengelolaan_notifikasi`
- `b6_riwayat_aktivitas_admin`
- `b6_riwayat_laporan_pengguna`
- `b6_riwayat_notifikasi`
- `b6_ubah_kata_sandi_admin`

**Catatan CCTV:** `b2_cctv_buka_di_browser` sudah termasuk ekspor final (9); detail tayangan juga memiliki CTA browser cadangan. Hubungkan keduanya dengan URL sumber resmi dan state format eksternal.

**State pendukung yang perlu ditambahkan meskipun tanpa screenshot khusus:** izin ditolak, error/offline/empty tiap modul, session expiry, email verification setelah OTP, manual publication badge, public link unavailable, validasi form, hapus akun/konfirmasi bila backend mendukung. Tidak perlu meminta Stitch membuat ulang semuanya.
