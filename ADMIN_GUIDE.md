# Panduan Administrator — BlastSafe 2.0

## 1. Login & Autentikasi Dua Faktor (TOTP MFA)
- Masuk melalui gerbang **Masuk dengan Email** menggunakan akun berstatus Administrator dan email terverifikasi.
- Aktifkan TOTP MFA di **Profil Admin > Pengaturan Keamanan > Aktifkan TOTP MFA** menggunakan Google Authenticator / Authy. Setelah aktif, seluruh aksi database admin mewajibkan sesi terverifikasi MFA (`aal2`).
- **Prosedur Pemulihan MFA:** Apabila perangkat Authenticator hilang, reset faktor TOTP administrator melalui **Supabase Dashboard > Authentication > Users > [Akun Admin] > MFA Factors**.

## 2. Dashboard Operasional & Status Wilayah
- Pantau ringkasan laporan masuk, antrean moderasi, laporan publik, shelter, CCTV, dan pengguna.
- Ubah status banjir kecamatan (`Aman`, `Waspada`, `Siaga`, `Bahaya`, `Belum Ada Informasi`) pada modul **Monitoring Wilayah**; setiap perubahan tercatat otomatis di audit log.

## 3. Moderasi Laporan & Verifikasi Resmi
- Periksa dokumentasi foto/video, lokasi, dan deskripsi pada **Antrean Manual**.
- **Publikasikan** menampilkan laporan warga ke Forum dan Peta; **Verifikasi Resmi** menandai kejadian telah diverifikasi petugas berwenang; **Tolak** menahan laporan privat agar tidak tampil publik.

## 4. Pengelolaan Shelter, CCTV, Pengguna, & Pengumuman
- **Shelter:** Tambah/ubah shelter beserta foto, kapasitas, dan okupansi terkini. Penghapusan shelter dengan pengungsi aktif diblokir otomatis.
- **CCTV:** Kelola sumber stream resmi dan uji konektivitas aktual (status `403`/terbatas ditandai jujur beserta tautan portal resmi).
- **Pengguna:** Blokir/buka blokir akun warga dengan alasan wajib yang tercatat pada audit log.
- **Pengumuman:** Kirim informasi resmi ke inbox notifikasi pengguna.
