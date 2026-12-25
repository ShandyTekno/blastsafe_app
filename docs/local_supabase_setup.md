# Panduan Supabase Local BlastSafe 2.0 (Docker & WSL2)

Lingkungan testing lokal berjalan terisolasi menggunakan **Supabase CLI 3.8.0** (`npx supabase`) dan **Docker Engine 29.10.2**, terpisah sepenuhnya dari database produksi `blastsafe-app`.

## 1. Endpoint & Layanan Lokal
- **API / PostgREST / Auth / Storage:** `http://127.0.0.1:54321`
- **PostgreSQL 17:** `postgresql://postgres:postgres@127.0.0.1:54322/postgres`
- **Mailpit (Email Confirmation Testing):** `http://127.0.0.1:54324`
- **Supabase Studio:** `http://127.0.0.1:54323`
- **Analytics/Logflare:** Dinonaktifkan (`analytics.enabled: false` di `supabase/config.jsonc`) untuk menghemat RAM pada laptop 16 GB.
- **Auth Email Confirmation:** Diaktifkan (`enable_confirmations: true` di `supabase/config.jsonc`).

## 2. Konfigurasi Host Koneksi Flutter
- **Windows Desktop / Chrome:** `http://127.0.0.1:54321` (default pada `env.local.json`).
- **Android Emulator:** Ganti `SUPABASE_URL` di `env.local.json` menjadi `http://10.0.2.2:54321`.
- **Perangkat Android Fisik (Wi-Fi LAN sama):** Ganti `SUPABASE_URL` di `env.local.json` menjadi `http://<IP-LAN-LAPTOP>:54321` dan pastikan port `54321` diizinkan di Windows Firewall.

## 3. Cara Menjalankan Flutter ke Supabase Local
```powershell
flutter run --dart-define-from-file=env.local.json
```
Apabila `USE_LOCAL_SUPABASE=true`, [app_config.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/app/configuration/app_config.dart) mencegah aplikasi fallback diam-diam ke URL maupun anon key produksi.
`env.local.json` telah dimasukkan ke `.gitignore` dan hanya menggunakan anon key lokal demo (tanpa `service_role` key).
