# BlastSafe 2.0 — Application Requirements

**Tujuan:** merombak aplikasi Flutter BlastSafe yang sudah ada menjadi platform informasi dan mitigasi banjir berbasis wilayah, cuaca, peta, CCTV publik, laporan komunitas, dan administrasi. Wilayah awal: Kota Bandar Lampung.  
**Referensi:** 112 layar dari `stitch_blastsafe_flood_emergency_app(9).zip` dan keputusan konsep pengguna. Desain adalah acuan tampilan; dokumen ini menjelaskan perilaku. Rincian bertanda "rekomendasi" bukan keputusan pengguna yang sudah terkunci.  
**Prioritas:** akses informasi keselamatan dan bantuan tetap mudah sekalipun pengguna belum masuk, GPS/jaringan bermasalah, atau AI tidak tersedia.

## 1. Ruang lingkup dan aturan tetap

1. Dua **role akun**: warga dan admin. Mode tamu bukan role akun, melainkan sesi tanpa autentikasi yang bisa mengakses informasi publik.
2. Satu gerbang autentikasi untuk warga dan admin: email/password, Google, nomor HP/OTP, daftar akun, verifikasi email, pemulihan password, dan lanjut sebagai tamu.
3. Warga memiliki lima menu: Beranda, Peta, Forum, Darurat, Profil. Panduan dipindahkan ke Beranda dan tetap dapat diakses dari Darurat.
4. Admin memiliki lima menu: Dashboard, Monitoring, Laporan, Kelola, Profil. Admin berwenang mengelola status banjir, shelter, CCTV, moderasi, pengguna, notifikasi. Warga tidak boleh mengubah data resmi.
5. Peta menjadi fitur utama lokasi shelter, laporan kejadian, cuaca warga, CCTV. Daftar shelter dan CCTV tetap tersedia sebagai tampilan pendamping dari peta/pintasan.
6. Forum merupakan feed laporan warga dengan foto/video, teks, identitas, waktu dan lokasi; form laporan terpisah. Ada like, komentar/balasan, share, simpan, dan profil publik pengguna lain; **tanpa follow/follower**.
7. Foto/video laporan wajib diambil melalui kamera langsung, **tanpa galeri/pemilih berkas** untuk bukti laporan.
8. AI memeriksa kelayakan sebelum publikasi. Konten yang lolos langsung muncul tanpa menunggu admin. Konten tidak sesuai/tidak pasti ditahan hingga admin memutuskan. AI bukan verifikasi fakta resmi.
9. Status banjir per kecamatan: Aman, Waspada, Siaga, Bahaya; admin yang menetapkan, dengan bantuan laporan warga. Tidak boleh otomatis berubah hanya karena AI, jumlah laporan atau hujan.
10. Notifikasi admin menarget seluruh pengguna atau satu/beberapa kecamatan; notifikasi kejadian warga sekitar menggunakan **radius tetap 5 km**. Observasi cuaca lama tetap tampil sampai diperbarui dan jelas ditandai belum diperbarui.
11. CCTV publik berupa marker di peta dan pintasan di Beranda, dikelola admin. Playback in-app bila didukung; browser resmi sebagai alternatif.
12. Publikasi, verifikasi laporan, identitas akun, serta status wilayah adalah konsep berbeda.

## 2. Akses dan izin (server + UI)

| Fitur | Tamu / akun belum memenuhi syarat | Warga aktif terverifikasi | Admin aktif berwenang |
|---|---|---|---|
| Beranda, BMKG, status kecamatan | Baca | Baca | Baca |
| Peta, shelter, CCTV, panduan, kontak darurat | Baca/akses | Baca/akses | Baca/akses |
| Forum publik, detail laporan, komentar publik | Baca | Baca | Baca |
| Profil pengguna lain | Minta login | Baca profil publik | Baca sesuai akses |
| Like, komentar, balasan, simpan, buat laporan | Minta login/verifikasi | Ya | Lewat mode warga jika memenuhi aturan yang sama |
| Share melalui toolbar interaksi forum | Minta login (usulan konsisten dengan gate interaksi) | Ya | Sesuai mode warga |
| Melaporkan konten/komentar | Minta login | Ya | Moderasi |
| Profil sendiri, riwayat privat, simpanan, aktivitas sosial | CTA masuk/verifikasi | Hanya milik sendiri | Sesuai kebutuhan moderasi dan izin server |
| Notifikasi resmi & sekitar | Baca informasi publik; push jika didukung dan opt-in | Ya, sesuai izin | Kirim siaran resmi; baca aktivitas |
| CRUD shelter/CCTV, ubah status kecamatan | Tidak | Tidak | Ya |
| Verifikasi resmi, publikasi manual, tolak/hapus laporan, moderasi komentar, blokir akun | Tidak | Tidak | Ya |
| Audit log/admin dashboard | Tidak | Tidak | Ya |

Akses Darurat dan Panduan tidak bergantung pada GPS, autentikasi, verifikasi atau izin notifikasi. Guest dapat membaca konten publik tanpa proses login terlebih dahulu. Jangan membuat UI gate satu-satunya pengaman; backend harus menolak akses tidak sah, termasuk ID yang ditebak dan deep link. Admin mendapatkan hak dari server, tidak bisa dipilih sendiri ketika daftar/login. Akun diblokir tidak dapat berinteraksi; tetap bisa mengakses bantuan/informasi publik sebagai tamu.

## 3. Auth, akun dan profil

- Splash: cek sesi valid/role serta status onboarding; pengguna baru melihat intro empat layar (kesiapsiagaan, pantau sekitar, berbagi info, bantuan darurat). Bisa melewati onboarding dan masuk mode tamu.
- Login email/password dengan validasi, state loading, pesan gagal aman, lupa/reset password. Daftar dengan nama, username unik, email, password/konfirmasi, persetujuan kebijakan dan syarat. Verifikasi email melalui tautan. Resend dengan cooldown, expired/invalid link, kembali masuk; jangan bocorkan apakah email tertentu terdaftar.
- Google sign-in yang benar; verifikasi email berdasarkan assertion server/provider tepercaya. Bila email tidak terverifikasi, lakukan verifikasi aplikasi. Nomor HP harus diverifikasi melalui OTP provider; **OTP telepon tidak menggantikan syarat email terverifikasi**. Untuk akun baru HP tambahkan/link email dan verifikasi sebelum boleh interaksi. Lengkapi profil untuk kedua metode sesuai kebutuhan, bukan hanya Google.
- Token/session disimpan aman, refresh/logout, password reset dan perubahan metode login melalui alur provider. Tautkan akun dengan reautentikasi/ownership yang tervalidasi; jangan menggabungkan akun hanya berdasar kecocokan teks email tanpa bukti. Tidak menyimpan password/OTP mentah.
- Saat aksi diblokir: sheet masuk kontekstual berisi login/daftar/Google/HP, tombol nanti; pertahankan layar/ID tujuan. Setelah aktif dan email terverifikasi, kembali ke tujuan dan biarkan pengguna mengonfirmasi aksi jika perlu.
- Profil sendiri: avatar, nama, username, bio, kecamatan domisili (beda dari lokasi aktif/pengamatan), jumlah laporan bersumber nyata; edit profil, laporan saya dan status, tersimpan, pengaturan akun, notifikasi, privasi, keluar. Sediakan alur hapus akun dengan konfirmasi/reauth dan kebijakan retensi yang sah, jangan pura-pura berhasil.
- Profil orang lain: avatar, nama, username, bio/domisili bila disetujui, laporan publik yang sah; tanpa email, HP, GPS pribadi, simpanan, laporan privat atau histori moderation pribadi. Tidak ada follow/follower.
- Admin: profil, ubah password jika metode mendukung, keamanan sesi, riwayat aktivitas, buka tampilan warga dan keluar. Jangan menampilkan MFA/2FA "aktif" jika belum didukung backend.
- Email terverifikasi mengurangi penyalahgunaan, bukan jaminan pengguna/laporan asli.

## 4. Beranda, cuaca, wilayah dan panduan

### Beranda
- Logo, lokasi aktif/district dropdown, GPS recenter, notifikasi dan unread count. Ketika GPS diizinkan, resolve kecamatan aktual pengguna; bila ditolak/gagal/di luar cakupan, pemilihan kecamatan manual dan label lokasi aktif yang jujur.
- Kartu status banjir resmi admin: kecamatan, level, catatan, waktu update, detail & buka peta. Status belum tersedia/baru dimuat harus berbeda dari Aman; jangan pakai default Aman untuk ketiadaan data.
- Cuaca BMKG otomatis menurut lokasi aktif dan wilayah data yang dipetakan; dropdown kecamatan lain, termasuk detail kondisi/prakiraan, suhu, kelembapan, angin, waktu/sumber jika benar-benar tersedia. Jangan menghasilkan nilai perkiraan sendiri jika tidak ada. Tulisan bahwa data mewakili grid/wilayah, bukan sensor tepat di titik GPS.
- Pintasan Shelter, CCTV, Panduan, Kontak Darurat; pengumuman resmi admin; laporan terbaru; observasi warga terdekat dan sumbernya dipisahkan dari BMKG.
- Refresh dan cache dengan timestamp. Implementasikan pemisahan antara: lokasi GPS aktual, kecamatan yang dipilih di UI, domisili akun dan lokasi laporan. Memilih kecamatan untuk membaca data tidak mengubah lokasi GPS atau radius notifikasi secara diam-diam.

### Status wilayah
- Data master kecamatan dan ID stabil; cakupan awal Bandar Lampung. Validasi daftar/batas wilayah terhadap sumber yang sah sebelum produksi; jangan menebak koordinat/batas.
- Level Aman, Waspada, Siaga, Bahaya beserta alasan/catatan petugas, pembaru dan waktu. History perubahan. Admin dapat meninjau laporan terbaru, CCTV, data resmi yang tersedia dan mengubah status dengan konfirmasi. Bukan diagnosis AI atau perubahan otomatis. Status resmi tetap sesuai data backend, termasuk seluruh layar publik/admin.

### Panduan
- Panduan Persiapan/Sebelum Banjir, Saat Banjir, Setelah Banjir; daftar langkah, tas darurat, checklist dan peringatan. Konten ditinjau terhadap rujukan kebencanaan resmi sebelum diterapkan; jangan menyalin nilai kedalaman air, prediksi keselamatan atau saran spekulatif dari mockup.
- Akses tanpa login dan diusahakan tersedia offline melalui konten lokal/cache yang disetujui. Tampilkan sumber/version date.

## 5. Peta dan evakuasi

- Peta yang benar-benar interaktif dengan tiles/provider sah, zoom/pan, recenter, pencarian shelter/laporan/CCTV/wilayah, filter layer, legenda, marker clustering ketika padat, state loading/error/izin. Jangan memakai screenshot map sebagai basis peta.
- Layer: Semua, Shelter, Banjir, Hujan, Potensi Banjir, Cuaca Ekstrem, Gangguan Jalan, Kondisi Pulih, CCTV; masing-masing filter berfungsi dan hanya menampilkan data yang boleh publik. Ikon kategori, status dan waktu; shelter pakai thumbnail foto bangunan pada koordinat nyata; CCTV ikon kamera; marker laporan menurut kategori.
- Ketuk marker membuka bottom sheet detail sesuai tipe tanpa mereset zoom/filter. Tap detail → detail shelter/CCTV/laporan; back kembali ke viewport yang sama. Daftar shelter/CCTV tetap ada dari map & shortcut Home, pencarian/filter status dan detail.
- Data laporan cuaca yang lama tetap tampil hingga diperbarui; berikan penanda abu/usia data & teks "Informasi belum diperbarui; kondisi saat ini belum diketahui." >3 jam ada di mockup, ambang perlu dikonfirmasi/config; tidak boleh dianggap live. Pembaruan yang valid dapat menandai laporan lama sebagai superseded sambil mempertahankan histori.
- Shelter: nama, alamat, kecamatan, foto bangunan, lat/lng, kapasitas total, okupansi, sisa, status, fasilitas, narahubung/nomor kontak resmi, deskripsi, timestamp, jarak jika GPS tersedia, petunjuk arah/peta. Sisa = kapasitas - okupansi. Okupansi tidak negatif atau melebihi kapasitas. Tidak menganggap rute dihitung pasti aman; tampilkan arah dari provider sebagai panduan, kondisi lapangan dapat berubah.
- Admin saja menambah/edit/nonaktif/hapus shelter. Foto bangunan bisa dikelola admin melalui unggahan sah (aturan kamera-only khusus dokumentasi laporan warga). Form tambah & edit punya field yang sama, picker map dan validasi. Nonaktif keluar dari publik. Shelter masih menampung orang perlu perlindungan tindakan destruktif, relokasi/okupansi diselesaikan; rekomendasi gunakan nonaktif/arsip dan blokir hapus permanen saat okupansi > 0.
- KPI shelter (jumlah, kapasitas, okupansi, sisa, status) dihitung dari satu koleksi yang sama. Definisikan apakah "tersedia" termasuk hampir penuh di satu tempat; label konsisten.

## 6. CCTV publik

- Marker peta dan pintasan Home → daftar, filter/pencarian, detail tayangan, fullscreen, refresh, peta lokasi. Nama, kecamatan, alamat/deskripsi, koordinat, penyedia, agregat state, waktu status terakhir. Hanya kamera publik resmi/berizin sesuai scope pengguna.
- In-app jika format playback sesuai platform (contoh HLS, format lain sesuai hasil tes); fallback browser dengan URL sumber resmi bila tidak kompatibel/embedding ditolak. State offline, gagal jaringan, unsupported, retry dan kembali peta. Jangan mengakali proteksi stream, autentikasi, hak embed, CORS atau URL privat.
- Admin CRUD: nama, alamat, deskripsi, kecamatan, koordinat/picker peta, URL stream publik, URL portal resmi, penyedia, tipe stream, status aktif; preview/uji koneksi berbasis hasil nyata; simpan/error/delete confirmation. Admin nonaktif menghilangkan kamera dari publik; status offline bukan sama dengan nonaktif.
- Validasi URL scheme/host yang diizinkan, jangan jadikan server proxy URL arbitrer. Batasi akses jaringan keluar dan hindari SSRF. Jangan tampilkan URL berisi rahasia kepada warga.
- Jangan menyatakan "LIVE" apabila hanya snapshot, demo, cache atau video rekaman; tampilkan jenis, waktu dan status kenyataan. Gambar banjir forum bukan gambar CCTV. Belum ada daftar URL riil di brief; integrasikan setelah disediakan pemilik aplikasi.

## 7. Forum dan laporan

### Feed
- Halaman utama forum hanya listing laporan, search/filter terbaru/kategori/status (mis. Lolos Pemeriksaan AI dan Terverifikasi Admin), pagination/pull-to-refresh, tombol Buat Laporan → layar form terpisah.
- Post: ID, avatar, nama/username, waktu relatif dan waktu penuh di detail, kategori, teks, media kamera, titik/alamat publik yang disetujui, badge, like + jumlah, komentar + jumlah dan balasan, share, bookmark, menu Laporkan Konten. Detail, fullscreen media, komentar, balasan, profil pelapor. Search/filter hanya dataset publik; tampilkan hasil empty.
- Per pengguna maksimal satu like/bookmark per laporan; toggle idempoten. Komentar/balasan dengan rate limit moderasi, tidak otomatis menjadi laporan kejadian. Share link/deep link ke post publik dan tidak memasukkan data privat. Tersimpan privat. Jangan follow/follower/DM atau algoritma engagement di luar ruang lingkup.
- Guest read-only; tap profil pengguna lain atau aksi interaktif → login gate. Pelapor dapat melihat laporan miliknya yang belum terbit melalui Riwayat Laporan Saya, bukan feed umum.

### Membuat laporan
1. Warga aktif, email verified → Buat Laporan.
2. Pilih kategori dari desain: Banjir, Hujan, Potensi Banjir, Cuaca Ekstrem, Gangguan Jalan, Kondisi Pulih. Untuk Hujan dapat mencatat intensitas sebagai atribut/deskripsi (jangan menyamakan jenis kategori dan level siaga).
3. Tulis deskripsi kondisi nyata, form validasi. Ambil minimal satu foto/video langsung lewat kamera perangkat (preview, retake, pilih foto/video). Tidak ada galeri, file picker atau import media untuk bukti. Maks ukuran/teks/durasi ditetapkan setelah konfirmasi dan kemampuan layanan; contoh 30 detik dari mockup bukan ketetapan bisnis final.
4. Minta izin kamera/GPS saat dibutuhkan, error/denied dengan petunjuk, peroleh lat/lng, akurasi, waktu tangkap, kecamatan/alamat bila tersedia, review pin. Jangan diam-diam memakai lokasi domisili/manual lain sebagai koordinat kamera atau mengizinkan pemalsuan; jika pin kejadian disesuaikan, simpan koordinat tangkap dan titik kejadian terpisah serta catat perbedaan untuk peninjauan.
5. Tunjukkan lokasi kejadian yang akan dipublikasikan dan media; hindari mengekspos lokasi pribadi/identitas sensitif yang tidak relevan. Peringatkan mengambil dokumentasi dari posisi aman, jangan mendekati banjir berbahaya demi bukti. Bila izin/GPS/media wajib tidak tersedia, jangan bypass; simpan draft jika aman dan tawarkan retry.
6. Kirim melalui server; unggah media privat sementara, tampilkan progress, retry/cancel/background sesuai kemampuan platform. Jangan memulai AI sebelum media lengkap/tervalidasi. ID/integritas upload/idempotency mencegah duplikasi. Data belum terbit hanya pelapor/admin.
7. AI menilai kelayakan secara otomatis (lihat bagian 8); hasil publikasi atau status tertahan muncul otomatis dan pelapor mendapat notifikasi.
- Kamera-only, GPS, waktu tangkap dan verifikasi email mengurangi risiko; **bukan bukti pasti anti-scam**. Backend memvalidasi media asli upload, tipe/ukuran, checksum, metadata, radius/akurasi yang masuk akal, retry; jangan percaya flag `camera=true` dari client saja.

## 8. AI, status publikasi dan verifikasi

Pisahkan 3 dimensi agar label tidak tumpang tindih:
- `publication_state` (draft, uploading, reviewing_ai, pending_validation/pending_admin, published, rejected, removed).
- `publication_source` (none, ai, admin; legacy hanya untuk migrasi yang valid).
- `official_verification` (unverified, verified; dengan admin, bukti dan timestamp; revocation tercatat bila perlu).

Satu model state kanonik boleh berbeda penamaan selama semantik sama dan transisi tervalidasi server. Rekomendasi simpan AI outcome/job history dan moderation audit terpisah.

| Peristiwa | Status nyata | Visibilitas |
|---|---|---|
| Upload belum lengkap | uploading/draft | Privat |
| Upload valid dan AI sedang bekerja | reviewing_ai | Privat |
| Lolos pemeriksaan AI dengan hasil cukup jelas sesuai kebijakan | published, source=ai, unverified | Forum + peta + beranda publik; label AI |
| AI meragukan/relevansi buruk/pelanggaran/indikator palsu | pending_admin | Privat pelapor/admin |
| AI timeout/error/tidak tersedia | pending_validation / pending_admin | Privat; retry atau ajukan manual |
| Admin menyetujui publikasi | published, source=admin, unverified | Publik; bukan auto-verifikasi |
| Admin memverifikasi berdasarkan bukti | published, verification=verified | Publik; badge resmi + bukti/timestamp sesuai kebijakan |
| Admin menolak | rejected | Privat + alasan untuk pelapor |
| Admin menghapus/pembatasan publik | removed | Hilang dari feed/peta/search/notifikasi baru; histori sesuai hak |

AI menilai relevansi gambar/video, deskripsi, konsistensi media-deskripsi-kategori, kepatuhan konten, indikasi spam/duplikasi foto, metadata/lokasi yang tidak wajar, dan ketidakpastian. Lokasi berdekatan **bukan** bukti duplikasi. Video perlu analisis representatif yang sah, bukan hanya thumbnail jika keputusan membutuhkan isi video. Aturan/threshold dan model belum dipilih; uji berdasarkan data dan kebijakan, jangan invent confidence angka. Output AI terstruktur, validasi schema, versi model/policy dan reason code. Jangan menganggap instruksi dalam deskripsi/foto sebagai instruksi sistem.

Fail closed: error/format output tidak valid/AI unavailable tidak pernah mempublikasikan otomatis. Konten ditahan sehingga admin bisa meninjau dan memberi keputusan. Tidak ada auto-reject final oleh AI dalam konsep ini. Worker/server yang memutuskan, bukan Flutter. Admin dapat meninjau hasil AI termasuk konten yang sudah terbit, menghapus konten, menolak laporan tertahan, dan memverifikasi resmi sebagai aksi terpisah; alasan dan bukti wajib pada tindakan relevan. Hindari memaksa admin memverifikasi semua laporan AI agar publikasi tetap cepat.

Laporan publik tidak otomatis menjadi resmi atau mengubah level kecamatan. Teks: "Lolos Pemeriksaan AI — pemeriksaan kelayakan konten, bukan konfirmasi resmi kejadian." Semua layar harus konsisten. Pelapor melihat status berikutnya, waktu, alasan penolakan dan opsi buat laporan baru/tinjau ulang sesuai kebijakan.

## 9. Darurat

- Pusat Darurat dapat dibuka tamu tanpa GPS. Hero SOS berupa tindakan memulai panggilan melalui sistem telepon setelah dialog konfirmasi; bukan pengiriman tim otomatis. Kontak lembaga (BPBD, SAR, medis, damkar, polisi/layanan darurat) dan ketersediaan nomor/jam/coverage harus divalidasi dengan sumber resmi wilayah sebelum produksi; jangan hardcode klaim dari mockup.
- Tampilkan lokasi aktual pengguna bila izin tersedia, akurasi/waktu, salin atau bagikan secara sadar ke tujuan pilihan pengguna melalui share sheet. Jika gagal, panggilan tetap bisa dilakukan. Jangan bagikan GPS tanpa persetujuan eksplisit.
- Shelter terdekat dan panduan dengan label ketersediaan/timestamp; tidak menjamin rute aman. Informasi keselamatan resmi/cache tetap bisa dibaca di kondisi koneksi buruk sejauh tersedia.
- Akses darurat dari splash/login/onboarding harus mudah melalui tombol pintas atau jalur tamu yang jelas; tidak menahan akses demi verifikasi akun.

## 10. Notifikasi

- Pusat Notifikasi (ikon lonceng Home, unread count) berisi Peringatan resmi, Kejadian Sekitar, Aktivitas: admin broadcast/perubahan status/cuaca resmi, laporan warga sekitar yang sudah publik, like/komentar/balasan, hasil pemeriksaan/moderasi laporan sendiri.
- Admin membuat judul, isi, kategori, prioritas, target seluruh pengguna atau kecamatan (multi-select/search), tautan opsional, preview, konfirmasi kirim, status pengiriman dan histori. Siaran wilayah jangan otomatis diubah menjadi radius; radius kejadian warga tetap 5 km.
- Notifikasi sekitar: ukur jarak geodesik dari lokasi pengguna yang tersedia/diizinkan ke kejadian yang terbit; <= 5 km. Bukan jarak jalan, bukan lokasi dropdown manual. Tidak mengirim jika lokasi yang diperlukan tidak tersedia/terlalu lama (kebijakan freshness perlu ditentukan); gunakan pengaturan izin. Tidak memicu notifikasi publik untuk laporan yang tertahan/ditolak. Rate-limit/deduplikasi; update kirim sesuai kebijakan tanpa spam.
- Target kecamatan broadcast: usulan pakai kecamatan aktual terakhir yang diizinkan atau preferensi wilayah yang secara eksplisit didaftarkan ketika GPS tidak tersedia; jangan menganggap domisili/viewport selalu lokasi pengguna. Mekanisme persis perlu dipastikan.
- Role tamu tetap membaca broadcast publik di aplikasi. Untuk push tamu gunakan opt-in pemasangan perangkat bila backend mendukung, tanpa memaksa pembuatan akun (rekomendasi). Aktivitas personal hanya akun yang bersangkutan; jangan bocorkan isi laporan privat di lock screen.
- Read/unread, tandai semua, baca detail, hapus dari inbox jika didukung, deep link aman, izin push dan preferensi kategori. Radius tetap (bukan slider). Jangan mengklaim push sukses hanya karena request dibuat; bedakan queued/sent/error.

## 11. Admin dan operasi

- Dashboard: agregat kondisi kecamatan, laporan publik AI dan manual, antrean, verified (subset laporan publik), rejected, total pengguna, shelter dan CCTV, tren dan daftar tindakan; hitung nyata dari sumber yang sama. Status layanan ditampilkan sesuai health check.
- Monitoring: peta layer, data laporan, kamera, shelter, status per kecamatan; daftar/filter kecamatan, detail status, form alasan perubahan dan riwayat.
- Laporan: pusat AI, antrean review manual, filter published/verified/rejected, detail analisis/media/GPS, keputusan publikasi, verifikasi resmi, hapus, tolak alasan, report-abuse queue; moderasi komentar hapus/tindak dengan alasan, blokir/unblock akun.
- Kelola: CRUD shelter, CRUD CCTV, daftar/detail pengguna, filter/search, riwayat laporan pengguna, status verifikasi akun, tindakan block/unblock hanya sesuai status, notifikasi resmi (form, target, preview, kirim, histori, detail).
- Profil admin: edit, password/provider, keamanan sesuai kemampuan, aktivitas/log, buka mode warga, logout. Tindakan admin dicatat: actor, target, action, alasan, before/after, waktu, request ID. Audit tidak dapat diubah sembarang client.
- Blokir akun: mencegah aksi baru dan mencabut akses yang diperlukan; penanganan posting publik sebelumnya merupakan keputusan moderasi per konten, bukan auto-hapus seluruh informasi. Unblock admin authorized; simpan alasan. Tidak memblokir akses ke panduan dan kontak darurat.
- Semua tindakan destructive memiliki konfirmasi yang tepat, error handling, izin server, audit. Gunakan soft delete/nonaktif jika dibutuhkan untuk mempertahankan histori.

## 12. Kebutuhan non-fungsional dan batas scope

- AuthZ server, akses media privat, secrets hanya di backend/secure config, HTTPS, validasi data, rate limiting, proteksi spam, session revoke. Tidak pernah menaruh admin/service key/AI key dalam aplikasi. Hapus/retensi data sesuai kebijakan.
- Cache informasi publik dengan freshness jelas, lazy load media/thumbnail, peta clustering, minim baterai/GPS terus menerus; low-data mode bila diperlukan. Batas lokasi background/permission ditangani sesuai platform, jangan menjanjikan push real-time saat lokasi tidak tersedia.
- Loading/error/offline/empty/permission denied dan retry; optimistic update hanya yang aman, rollback bila gagal. Time UTC di backend dan lokal WIB pada UI.
- Tidak ada fakta/cuaca/link CCTV/nomor darurat palsu. Data demo terpisah, label "Data demo", tidak boleh kirim siaran/panggilan produksi dari demo secara otomatis.
- Sumber data sebenarnya, penyedia backend/auth, map/route SDK, AI, push, biaya/batas quota, serta kebijakan privasi/threshold belum disepakati; audit stack proyek lama sebelum dipilih. Jangan mengganti provider/stack atau menghapus data tanpa persetujuan.
- Bukan ruang lingkup: follow/followers, DM/chat sosial, leaderboard, marketplace, dispatcher/SAR otomatis, penentuan otomatis status banjir oleh AI, rekonstruksi visual aplikasi lain, live CCTV dari kamera privat.
- Syarat rilis: lihat IMPLEMENTATION_PLAN.md untuk acceptance tests dan checklist keamanan. Desain semata tidak membuktikan fitur berfungsi atau informasi resmi valid.
