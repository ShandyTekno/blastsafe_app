# Panduan Konfigurasi Smart Maps In-App Routing (OpenRouteService HeiGIT + Supabase Edge Function)

BlastSafe 2.0 menggunakan **Supabase Edge Function** (`supabase/functions/route-directions/index.ts`) yang memanggil **OpenRouteService (HeiGIT) Directions API** resmi terkini melalui HTTP `POST` pada domain:

`https://api.heigit.org/openrouteservice/v2/directions/{profile}/geojson`

Urutan koordinat permintaan adalah `[longitude, latitude]` sesuai spesifikasi GeoJSON OpenRouteService.

## Keamanan & Pembatasan Kuota
- `ORS_API_KEY` **tidak pernah** disimpan di source code Flutter, APK, log, atau Git. Kunci hanya disimpan di Supabase Edge Function Secrets.
- Edge Function **wajib autentikasi pengguna Supabase Auth** (`Authorization: Bearer <jwt>`). Pengguna tamu yang belum masuk tetap dapat memakai tombol fallback **Buka Navigasi di Google Maps**.
- Kuota dibatasi secara persisten lintas-instance melalui PostgreSQL (`public.consume_routing_quota` pada Migrasi 010): **maks. 20 permintaan per 5 menit per pengguna** DAN **kuota harian global maks. 1.800 permintaan/hari** agar kuota paket API tidak habis oleh banyak akun.

## Langkah 1 — Mendapatkan API Key Gratis OpenRouteService (HeiGIT)
1. Buka https://account.heigit.org/ (atau https://openrouteservice.org/dev/#/signup) dan buat akun gratis (tanpa kartu kredit).
2. Buat token API tipe **Free** untuk layanan OpenRouteService Directions.
3. Salin nilai API key secara lokal (jangan tempel ke chat atau commit ke Git).

## Langkah 2 — Terapkan Migrasi 010, Pasang Secret & Deploy Edge Function
1. Pastikan **Migrasi 010** sudah diterapkan agar fungsi `consume_routing_quota` tersedia di database Cloud:
   ```powershell
   .\supabase\cloud\run_cloud_migration_010.ps1
   ```
2. Pasang secret `ORS_API_KEY` dan deploy Edge Function `route-directions`:
   ```powershell
   npx supabase secrets set ORS_API_KEY="<API_KEY_ANDA>" --project-ref coniuymxbmntkzwxdfez
   npx supabase functions deploy route-directions --project-ref coniuymxbmntkzwxdfez
   ```

## Langkah 3 — Verifikasi
- Masuk menggunakan akun BlastSafe, lalu buka **Petunjuk Arah** pada detail Shelter atau **Lihat Rute** pada marker Laporan di Peta.
- Pilih mode **Kendaraan** atau **Jalan Kaki**.
- Aplikasi akan menampilkan garis rute jalan raya (`PolylineLayer`), jarak (`km`), estimasi waktu (`menit`), serta langkah arah.
- Apabila `ORS_API_KEY` belum dipasang, pengguna belum login, kuota habis, atau perangkat offline, aplikasi menampilkan pemberitahuan jujur dan menyediakan tombol fallback **Buka Navigasi di Google Maps**.
