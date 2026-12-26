# Panduan Konfigurasi Smart Maps In-App Routing (OpenRouteService + Supabase Edge Function)

BlastSafe 2.0 menggunakan **Supabase Edge Function** (`supabase/functions/route-directions/index.ts`) yang memanggil **OpenRouteService (HeiGIT) Directions API** untuk menghitung rute jalan raya dan pejalan kaki di dalam aplikasi.

**Keamanan:** `ORS_API_KEY` **tidak pernah** disimpan di source code Flutter, APK, log, atau Git. Kunci hanya disimpan di Supabase Edge Function Secrets.

## Langkah 1 — Mendapatkan API Key Gratis OpenRouteService
1. Buka https://openrouteservice.org/dev/#/signup dan buat akun gratis (Free Tier: 2.000 permintaan directions/hari, tanpa kartu kredit).
2. Setelah login, buka dashboard **Tokens** -> buat token tipe **Free**.
3. Salin nilai API key tersebut secara lokal (jangan tempel ke chat atau commit ke Git).

## Langkah 2 — Pasang Secret & Deploy Edge Function ke Supabase Cloud
Jalankan perintah berikut di terminal lokal (pastikan `npx supabase` sudah login & ter-link ke `coniuymxbmntkzwxdfez`):

```powershell
# 1. Simpan ORS_API_KEY di Supabase Cloud Secrets (ganti <API_KEY_ANDA>)
npx supabase secrets set ORS_API_KEY="<API_KEY_ANDA>" --project-ref coniuymxbmntkzwxdfez

# 2. Deploy Edge Function route-directions
npx supabase functions deploy route-directions --project-ref coniuymxbmntkzwxdfez
```

## Langkah 3 — Verifikasi
- Buka fitur **Petunjuk Arah** pada detail Shelter atau **Lihat Rute** pada marker Laporan di Peta.
- Pilih mode **Kendaraan** atau **Jalan Kaki**.
- Aplikasi akan menampilkan garis rute jalan raya (`PolylineLayer`), jarak (`km`), estimasi waktu (`menit`), serta daftar langkah arah yang dapat diperluas.
- Apabila `ORS_API_KEY` belum dipasang atau perangkat offline, aplikasi akan menampilkan pemberitahuan jujur dan menyediakan tombol fallback **Buka Navigasi di Google Maps**.
