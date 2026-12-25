# Panduan Konfigurasi Autentikasi Eksternal BlastSafe 2.0 (Fase F, G, H)

Dokumen ini menjelaskan konfigurasi konsol eksternal yang diperlukan pemilik aplikasi untuk mengaktifkan **Custom SMTP (Email)**, **Google OAuth**, dan **Phone OTP Indonesia (`+62`)** pada Supabase Cloud `blastsafe-app` (`coniuymxbmntkzwxdfez`).
**Prinsip keamanan:** Jangan pernah menempatkan SMTP secret, Google Client Secret, SMS API key, atau Service Role Key di source code Flutter maupun Git.

---

## 1. Fase F — Registrasi, Verifikasi Email & Custom SMTP

### A. Konfigurasi Deep Link di Supabase Dashboard
AndroidManifest sudah dilengkapi intent-filter `blastsafe://auth-callback`.
1. Buka **Supabase Dashboard → `blastsafe-app` → Authentication → URL Configuration**.
2. Set **Site URL**: `blastsafe://auth-callback`
3. Tambahkan pada **Redirect URLs**:
   - `blastsafe://auth-callback`
   - `blastsafe://reset-password`
4. Pastikan **Confirm email** tetap **AKTIF** (jangan menonaktifkan verifikasi email).

### B. Konfigurasi Custom SMTP (Menghindari Limit Default 2 Email/Jam Supabase Free)
Pengirim bawaan Supabase Free (`noreply@mail.app.supabase.io`) dibatasi **2 email/jam** dan dapat membatasi pengiriman ke alamat eksternal.
1. Pilih penyedia SMTP gratis sesuai ketersediaan domain:
   - **Tanpa domain sendiri (uji coba/skala kecil):** **Gmail SMTP** (`smtp.gmail.com`, port `587`, menggunakan *App Password* akun Google dengan 2FA aktif) atau **Brevo** (free tier 300 email/hari, `smtp-relay.brevo.com`, port `587`).
   - **Dengan domain sendiri (produksi):** **Resend** (free tier 100 email/hari, `smtp.resend.com`, port `465`/`587`, verifikasi DNS SPF/DKIM).
2. Buka **Supabase Dashboard → Project Settings → Authentication → SMTP Settings**.
3. Aktifkan **Enable Custom SMTP** lalu masukkan `Host`, `Port`, `Username`, `Password`, dan `Sender email` langsung di Dashboard Supabase (tidak disimpan di Flutter).

---

## 2. Fase G — Google Sign-In (Supabase Auth + Google OAuth)

1. Buka **Google Cloud Console → APIs & Services → Credentials**.
2. Buat **OAuth 2.0 Client ID (Web application)** untuk Supabase Auth:
   - **Authorized Redirect URI:** `https://coniuymxbmntkzwxdfez.supabase.co/auth/v1/callback`
3. Salin **Client ID** dan **Client Secret** ke **Supabase Dashboard → Authentication → Providers → Google** lalu aktifkan provider Google.
4. Pastikan `blastsafe://auth-callback` terdaftar pada **Redirect URLs** di Supabase.
5. Setelah aktif di Dashboard, nyalakan flag saat menjalankan/build Flutter:
   ```powershell
   flutter run --dart-define=FEATURE_GOOGLE_AUTH_ENABLED=true
   ```
6. **Keamanan Role:** Akun baru via Google otomatis menerima role `citizen` melalui trigger `handle_new_auth_user()` dan tidak pernah memperoleh role `admin`.

---

## 3. Fase H — Nomor HP Indonesia (`+62`) & SMS OTP

### Peringatan Biaya Layanan (Wajib Persetujuan Pemilik)
Supabase tidak menyediakan pengiriman SMS gratis secara bawaan. Provider SMS resmi yang didukung Supabase (**Twilio**, **Vonage**, **MessageBird**) mengenakan biaya per SMS internasional ke nomor Indonesia (`+62`), berkisar **USD 0.03 – USD 0.08 per SMS (~Rp 480 – Rp 1.300/SMS)** tergantung operator.

Karena biaya tersebut, `FEATURE_PHONE_OTP_ENABLED` **tetap nonaktif (`false`)** hingga pemilik menyetujui dan mengonfigurasi provider SMS di:
- **Supabase Dashboard → Authentication → Providers → Phone** (masukkan kredensial provider SMS langsung di Dashboard, bukan di Flutter).
- Atur **Rate Limits** di **Authentication → Rate Limits** untuk mencegah penyalahgunaan OTP.
- Setelah dikonfigurasi, aktifkan flag:
  ```powershell
  flutter run --dart-define=FEATURE_PHONE_OTP_ENABLED=true
  ```
- **Catatan Keamanan:** Akun administrator tetap wajib autentikasi terverifikasi email (`is_active_admin()` memeriksa `email_confirmed_at IS NOT NULL`).
