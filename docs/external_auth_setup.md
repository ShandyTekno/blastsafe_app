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

---

## 4. Pemasangan Template Email HTML BlastSafe (Supabase Dashboard)

Empat template HTML responsif (kompatibel Gmail, berbahasa Indonesia, memakai variabel `{{ .ConfirmationURL }}` / `{{ .Token }}`) telah disiapkan di `docs/email_templates/`:
1. `docs/email_templates/01_confirm_signup.html` → tempel ke **Confirm signup**
2. `docs/email_templates/02_reset_password.html` → tempel ke **Reset password**
3. `docs/email_templates/03_magic_link_otp.html` → tempel ke **Magic Link**
4. `docs/email_templates/04_change_email.html` → tempel ke **Change Email Address**

Buka **Supabase Dashboard → `blastsafe-app` → Authentication → Email Templates**, pilih masing-masing tipe, sesuaikan **Subject** (misalnya `Konfirmasi Email Akun BlastSafe 2.0`), lalu tempel HTML-nya dan klik **Save**.

---

## 5. Audit Phone OTP melalui WhatsApp (+62)

Supabase mendukung WhatsApp OTP secara resmi melalui **Twilio** (mengisi `Twilio Content SID` pada **Authentication → Providers → Phone**). Bot WhatsApp tidak resmi dilarang karena melanggar ketentuan layanan dan rawan pemblokiran.

### Perbandingan SMS vs WhatsApp OTP (Indonesia `+62`)
| Aspek | SMS OTP (Twilio) | WhatsApp OTP (Twilio + Meta Cloud) |
| :--- | :--- | :--- |
| **Biaya aktual per OTP** | ~USD 0.03 – 0.08/SMS (~Rp 480 – Rp 1.300) | Meta Authentication Conversation Indonesia ~USD 0.030 – 0.043 + biaya Twilio ~$0.005 (~Rp 560 – Rp 770) |
| **Persyaratan akun** | Akun Twilio berbayar + Messaging Service SID | Akun Twilio berbayar + **Meta Business Verification** + persetujuan WhatsApp Sender + template Authentication (`Content SID`) disetujui Meta |
| **Free Trial** | Terbatas ke nomor terverifikasi manual saja | Twilio WhatsApp Sandbox hanya untuk nomor yang sudah *opt-in* manual; **tidak** untuk warga umum |
| **Rate limit & anti-abuse** | Cooldown 60 detik + Supabase Auth Rate Limits | Cooldown 60 detik + Supabase Auth Rate Limits + limit kualitas template Meta |
| **Penyesuaian RLS jika diaktifkan** | `is_verified_active_citizen()` perlu `(email_confirmed_at IS NOT NULL OR phone_confirmed_at IS NOT NULL)`, `is_active_admin()` tetap wajib email | Sama seperti SMS |

Karena memerlukan akun Twilio berbayar & verifikasi Meta Business, fitur WhatsApp/SMS OTP **tetap nonaktif (`FEATURE_PHONE_OTP_ENABLED=false`)** hingga pemilik menyetujui biaya dan menyelesaikan konfigurasi provider.
