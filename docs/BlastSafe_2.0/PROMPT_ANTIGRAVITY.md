# Master Prompt — Antigravity | BlastSafe 2.0

Kamu bertindak sebagai senior Flutter engineer, UI/UX implementer, backend architect, dan QA engineer. Tugasmu adalah melakukan **perombakan besar aplikasi BlastSafe yang sudah ada menjadi BlastSafe 2.0**, dengan desain Google Stitch final dan dokumen requirement yang disertakan.

## Input yang wajib dibaca

- Source code proyek Flutter BlastSafe lama yang sedang terbuka di workspace.
- ZIP desain final dari Google Stitch: `stitch_blastsafe_flood_emergency_app(9).zip` (atau ekspor final yang diberikan pemilik proyek).
- `DESIGN_SYSTEM.md`
- `APP_REQUIREMENTS.md`
- `USER_FLOW.md`
- `IMPLEMENTATION_PLAN.md`

Ekstrak ZIP ke direktori referensi, bukan ke bundle aplikasi. Baca setiap screen.png dan code.html pada layar yang sedang dikerjakan. Versi (9) berisi 112 desain; gunakan daftar folder dan pemetaan di USER_FLOW.md. HTML/Tailwind hanya sebagai referensi untuk layout, spacing, typography, color, state dan icon. **Implementasikan UI dengan widget Flutter native**, bukan WebView berisi HTML atau screenshot statis.

## 1. Mulai dengan audit, bukan membuat aplikasi baru

1. Inspeksi seluruh proyek existing: pubspec.yaml, struktur lib, routes, theme, services, model, state management, assets, database/schema, auth, API, permissions dan integrasi platform.
2. Identifikasi fungsi existing yang sudah berjalan dan dapat dipertahankan. Buat mapping old→new, gap list, baseline error dan kebutuhan konfigurasi/kredensial. Jalankan flutter analyze/test/build jika toolchain memungkinkan.
3. Buat checkpoint/branch dan strategi backup/rollback. Jangan menghapus data, reset database, menimpa aset penting, drop tabel atau mengganti backend/auth provider tanpa izin. Jangan mengarang isi kode yang belum diperiksa.
4. Pertahankan stack existing jika layak, refactor secara modular. Jika perlu dependency baru, jelaskan alasan, kompatibilitas, setup dan konsekuensi biaya/privasi. Untuk keputusan yang berdampak besar (backend baru, paid API, migration destruktif, deployment), minta persetujuan.
5. Setelah audit, susun implementation checklist dan mulai perubahan non-destruktif yang jelas mengikuti tahapan. Jangan berhenti hanya dengan proposal atau jawaban teori. Jika konfigurasi eksternal belum tersedia, lanjutkan bagian yang tidak tergantung padanya dengan state unavailable yang jujur, bukan dummy produksi.

## 2. Ketentuan desain

- Terapkan identitas BlastSafe 2.0 mengikuti ZIP final: Plus Jakarta Sans, primary #2563EB, surface #F4F7FB, navy #0B162B, semantic status empat level dan komponen sesuai DESIGN_SYSTEM.md.
- Buat shared theme, reusable widgets, cards, status badges, filter chips, buttons, form fields, app shell, map bottom sheet dan error/loading/empty/offline/permission states. Tidak kembali ke palet/logo/layout aplikasi lama yang bertentangan dengan desain final.
- UI mobile-first, modern, mudah dibaca. Sesuaikan text scale, SafeArea, keyboard, ukuran perangkat, scroll, fullscreen dan navigation back. Bottom navigation selalu melekat pada viewport.
- Jangan menyalin hardcoded data contoh, pengakuan sumber, nomor darurat, URL CCTV, LIVE palsu atau foto ilustrasi menjadi data nyata. Gunakan data canonical dari backend; data demo ditandai terpisah.
- Implementasikan desain setiap layar/state, tidak perlu satu file Dart untuk setiap screenshot. Peta harus hidup dan interaktif. Tidak merekonstruksi antarmuka merek media sosial tertentu secara identik.

## 3. Fitur wajib dan alur

### Autentikasi dan hak akses

Satu gerbang login untuk warga dan admin: email/password, Google, nomor HP melalui OTP, daftar akun, verifikasi email, lupa/reset password, onboarding, mode tamu. Admin ditentukan role server yang sudah berwenang, bukan pilihan role saat registrasi. Email verified wajib untuk warga yang ingin berinteraksi, termasuk akun via telepon yang harus menautkan dan memverifikasi email. Google hanya dipercaya jika provider/server menyatakan email verified. Guest boleh membaca informasi dan forum, peta, CCTV, panduan dan kontak darurat tanpa login; ketika meminta interaksi atau membuka profil orang lain tampilkan login sheet kontekstual. Setelah masuk kembali ke konteks. Backend wajib menegakkan aturan ini.

### Masyarakat

Lima tab sesuai desain: **Beranda — Peta — Forum — Darurat — Profil**.

- Beranda: cuaca resmi BMKG otomatis berdasarkan GPS bila diizinkan, dropdown kecamatan, status banjir resmi per kecamatan, notifikasi, akses shelter dan CCTV, panduan, kontak, observasi warga dan laporan terkini.
- Peta: shelter marker foto bangunan pada koordinat sebenarnya; marker laporan banjir/hujan/potensi banjir/cuaca ekstrem/gangguan jalan/kondisi pulih; CCTV marker; filter, legenda, search, recenter, sheet detail dan daftar shelter/CCTV. Data laporan lama tetap ditampilkan sampai diperbarui dengan label stale, jangan dipresentasikan sebagai kondisi sekarang. Privacy gate untuk laporan tertahan.
- CCTV: daftar, detail, playback in-app jika format didukung, fullscreen, offline/error/retry dan **Buka di Browser resmi** sebagai fallback. Jangan pakai feed privat atau gambar laporan sebagai tayangan CCTV. URL asli menyusul dari pemilik jika belum ada.
- Forum: feed laporan publik, filter/search, detail, foto/video, kategori, deskripsi, identitas, waktu, lokasi, like, komentar/balasan, share, bookmark, report-abuse, profil publik; tanpa follow/follower. Buat Laporan sebagai tombol menuju form terpisah, bukan form embedded di atas feed.
- Pembuatan laporan: kategori, deskripsi, **kamera langsung foto/video saja tanpa akses galeri/import**, preview/retake, GPS/akurasi/waktu capture dan lokasi kejadian, validasi, upload privat dan progress. Jangan gunakan metadata/flag client sebagai bukti mutlak keaslian. Tidak ada upload atau AI palsu.
- Darurat: kontak/panggilan melalui dialog konfirmasi dialer, bagikan lokasi dengan consent, shelter dan panduan. Tetap dapat diakses tanpa akun atau GPS. Tidak ada klaim rescue otomatis.
- Profil: akun sendiri, edit, laporan saya/status, tersimpan, pengaturan akun/notifikasi/privasi, logout; profil lain hanya data dan laporan publik. Mode tamu dengan CTA masuk.

### AI dan moderasi

Setelah upload lengkap dan valid, server menjalankan pemeriksaan AI media, teks, kategori, konsistensi, kebijakan, spam/duplikasi, ketidakpastian dan metadata. AI pass langsung menerbitkan laporan ke Forum dan Peta tanpa menunggu admin dengan status **Lolos Pemeriksaan AI**, belum terverifikasi resmi. Konten yang tidak sesuai/meragukan masuk antrean **Menunggu Peninjauan**, tidak tampil publik. AI unavailable/timeout/output invalid masuk **Menunggu Validasi**, tetap privat; retry job yang sama atau pemeriksaan admin. AI tidak memutus penolakan final secara otomatis.

Pisahkan publication_state, publication_source (AI/admin) dan official_verification. Admin dapat menyetujui publikasi manual tanpa mengonfirmasi fakta; label **Dipublikasikan oleh Admin**. **Terverifikasi Admin** hanya melalui aksi resmi dengan bukti dan audit. AI bukan pemeriksa kebenaran faktual sempurna dan tidak boleh menetapkan status banjir kecamatan. Implementasikan job idempotent, private storage, atomic transitions dan fail-closed. Jangan auto-pass ketika AI belum dikonfigurasi.

### Admin

Lima tab: **Dashboard — Monitoring — Laporan — Kelola — Profil**.

- Dashboard: statistik nyata, kondisi kecamatan, AI/manual queue, tren, tindakan prioritas, shelter/CCTV.
- Monitoring: peta, daftar/detail kecamatan, level Aman/Waspada/Siaga/Bahaya berbeda per wilayah; ubah hanya oleh admin dengan alasan, waktu, histori. Warga melihat hasil yang sama.
- Laporan: AI moderation center, antrean manual, detail analisis/media/metadata, setujui publikasi, verifikasi resmi terpisah, tolak/hapus dengan alasan, moderasi komentar, audit.
- Kelola: CRUD shelter (foto, map picker, kapasitas/okupansi, fasilitas, kontak, deskripsi, status), CRUD CCTV (nama, alamat/deskripsi, koordinat, URL publik, URL portal resmi, provider, tipe stream, status aktif, tes koneksi), manajemen pengguna dengan block/unblock dan histori, broadcast notification.
- Profil: identitas, password/keamanan sesuai provider, riwayat audit, tampilan warga dan logout. Semua tindakan admin dilindungi permission server.

### Notifikasi

Tiga kelompok: admin/peringatan resmi, kejadian sekitar, aktivitas sosial/status moderasi. Broadcast admin untuk semua pengguna atau satu/beberapa kecamatan. Notifikasi kejadian yang sudah publik menggunakan radius tetap **5 km** dari lokasi pengguna aktual yang diizinkan dan masih layak; bukan slider dan bukan dropdown wilayah. Jangan notifikasi publik dari report pending/rejected. Deduplikasi, read/unread, deep link, izin push, preferensi dan delivery status. State push yang belum dikonfigurasi tidak boleh dianggap berhasil.

## 4. Ketentuan implementasi dari desain final (9) dan konsistensi data

- Implementasikan state b2_cctv_buka_di_browser yang sudah tersedia pada ekspor final (9), serta hubungkan CTA fallback browser dari detail CCTV.
- Tambah/edit shelter dan tambah/edit CCTV memakai field dan validator yang setara; lindungi penghapusan shelter yang masih dihuni.
- Implementasikan Share di detail laporan sesuai desain final; lengkapi profile completion HP/email dan label publikasi admin; konsisten label Lolos Pemeriksaan AI vs Terverifikasi Admin (jangan gunakan Lolos Seleksi AI pada notifikasi).
- Sinkronkan semua data contoh yang berbeda antar screen melalui satu data source, bukan memilih angka acak. Dalam versi (9) masih ada mismatch: Teluk Betung Selatan Siaga di Home/dashboard vs Waspada pada detail; 15 shelter/1.250 kapasitas di daftar warga vs 14/1.850 di admin; data sisa shelter dan identitas/status laporan juga perlu konsisten. Semua angka desain adalah placeholder.
- CTA menuju posting published baru aktif setelah benar-benar published. Proses upload baru memulai AI setelah 100% dan server finalize.
- Hilangkan batas kedalaman genangan/klaim jalur aman atau kontak resmi yang tidak terverifikasi. Integrasi data nyata wajib dikonfirmasi sumber resmi sebelum produksi.
- Perbaiki semua tautan/route yang tidak tersambung dari ekspor Stitch. Implementasikan native navigation sesuai USER_FLOW.md.

## 5. Strategi implementasi

Ikuti fase di IMPLEMENTATION_PLAN.md: audit → foundation & theme → auth → public core → forum/capture/upload → AI & moderasi → admin management → notification → QA & release candidate. Gunakan layanan existing, model/entity/repository konsisten, validasi server, storage privat, secure config, migration staging. Jangan embed secret key di aplikasi. Gunakan feature flag atau state offline/unavailable transparan jika integrasi belum siap. Dokumen requirement adalah source of truth perilaku; desain final source of truth visual; kode lama source of truth integrasi existing. Catat jika bertentangan.

Per fase:
1. Implementasikan route/widget/state dan integrasi yang dibutuhkan.
2. Jalankan lint/analyze, unit/widget/integration tests sesuai fasilitas.
3. Uji guest/warga/admin, auth guard, loading/error/offline, device permissions, state report, radius, visual responsif, consistency dan regression.
4. Update docs/screen_coverage.md (folder Stitch → route/component/state Dart → status → hasil uji). Jangan menyebut mockup/UI tanpa backend sebagai fitur selesai.
5. Catat perubahan file, hasil command yang benar-benar dijalankan, bug tersisa, dependency/config yang dibutuhkan. Jika tidak bisa run di HP, jelaskan blocker dan berikan langkah menjalankan.

## 6. Hasil akhir yang diharapkan

- Satu aplikasi Flutter BlastSafe 2.0 hasil refactor dari proyek lama, bukan website atau proyek demo baru.
- Screen coverage 112 desain (termasuk fallback CCTV) + state tambahan fungsional; semua route penting tersambung.
- Auth dua role/guest + data dan hak akses nyata; peta native, cuaca, CCTV, forum, kamera/GPS, AI moderation, admin dan notifikasi.
- Kode maintainable, migrations non-destruktif, setup/env example **tanpa rahasia**, instruksi run/test, panduan integrasi yang belum dikonfigurasi.
- Ringkasan implementasi dan keputusan terbuka; jelas mana yang selesai/partial/belum dan bukti tes. Jangan mengklaim produksi siap tanpa verifikasi sumber resmi, keamanan, dan uji perangkat.
- Jangan deploy produksi/mengirim notifikasi sungguhan, mengeluarkan biaya, atau melakukan perubahan tidak dapat dipulihkan tanpa izin pemilik.

Mulai sekarang dengan audit file proyek lama dan dokumen desain yang disertakan. Tampilkan ringkasan temuan dan rencana checkpoint, lalu kerjakan tahap implementasi yang aman secara bertahap sampai dapat diuji. Jika ada kebutuhan keputusan pemilik, tanyakan hanya yang benar-benar menjadi blocker; teruskan pekerjaan independen yang aman.
