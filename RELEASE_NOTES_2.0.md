# BlastSafe 2.0 — Release Notes (`v2.0.0-rc.1`)

**Tanggal Rilis Kandidat:** 26 Desember 2026  
**Versi Aplikasi:** `2.0.0+2` (`v2.0.0-rc.1`)  
**Platform:** Android (`arm64-v8a`, `armeabi-v7a`, `x86_64`)

## Apa yang Baru di BlastSafe 2.0
1. **Smart Disaster Monitoring Dashboard (Beranda):**
   - Informasi cuaca resmi BMKG per kecamatan di Kota Bandar Lampung dengan fallback cache offline dan waktu pembaruan WIB.
   - Ringkasan situasi wilayah kanonik (laporan aktif, shelter tersedia, sisa kapasitas jiwa, CCTV terdaftar), mini map interaktif, shelter terdekat, dan composer laporan warga tanpa tombol mengambang yang menutupi konten.
2. **Peta Interaktif & Navigasi Rute:**
   - Marker shelter, CCTV, dan laporan banjir/hujan (siklus aktif 24 jam di peta, arsip tetap tersimpan di Forum).
   - Navigasi rute berbasis OpenRouteService (HeiGIT) untuk mode berkendara dan jalan kaki, dilengkapi fallback Google Maps.
3. **Forum Warga 2.0:**
   - Feed diskusi datar dengan foto/video dokumentasi, like, komentar bertingkat, bookmark, share, dan pelaporan konten.
   - Pemisahan jelas antara publikasi AI/komunitas dan verifikasi resmi Administrator.
4. **Keamanan, Privasi, & Autentikasi:**
   - Login email, registrasi, verifikasi email, reset password, Google OAuth, dan Mode Tamu (akses penuh ke Pusat Darurat & informasi publik).
   - Penghapusan akun mandiri server-side (`delete-account`), Admin TOTP MFA (`aal2`), dan signed release APK resmi.
5. **Arsitektur Moderasi AI (Siap Pakai, Default Nonaktif):**
   - Pipeline `AiProviderAdapter`, durable outbox (`pg_cron` + `pg_net` HMAC-SHA256), quota guard, dan auto-publishing siap diaktifkan pada fase berikutnya. Saat ini `AI_MODERATION_ENABLED=false` dan `AI_AUTO_PUBLISH_ENABLED=false` (moderasi manual aktif).

## Fitur yang Belum Aktif pada `v2.0.0-rc.1`
- Push notification latar belakang (FCM) — notifikasi berjalan melalui inbox in-app dan notifikasi lokal saat aplikasi aktif.
- Login OTP Nomor HP (`FEATURE_PHONE_OTP_ENABLED=false`).
- Moderasi AI otomatis di produksi (`AI_MODERATION_ENABLED=false`, `AI_AUTO_PUBLISH_ENABLED=false`).
