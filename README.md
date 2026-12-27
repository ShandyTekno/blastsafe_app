<div align="center">

<h1>BLASTSAFE 2.0</h1>

<h3>Pantau. Siaga. Lindungi.</h3>

<p>
  Platform Informasi Banjir, Cuaca Resmi BMKG, Lokasi Evakuasi, CCTV Jalan Kota, dan Pelaporan Warga untuk Kesiapsiagaan Kota Bandar Lampung.
</p>

<p><strong>By Shandy Tekno dengan Tim</strong></p>

<p>
  <img src="https://img.shields.io/badge/FLUTTER-3.X-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/DART-3.X-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/SUPABASE-CLOUD-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white" alt="Supabase" />
  <img src="https://img.shields.io/badge/POSTGRESQL-RLS%20%2B%20CRON-4169E1?style=for-the-badge&logo=postgresql&logoColor=white" alt="PostgreSQL" />
  <img src="https://img.shields.io/badge/FIREBASE-FCM%20HTTP%20v1-FFCA28?style=for-the-badge&logo=firebase&logoColor=black" alt="Firebase FCM" />
  <img src="https://img.shields.io/badge/OPENSTREETMAP-FLUTTER__MAP-7EBC6F?style=for-the-badge&logo=openstreetmap&logoColor=white" alt="OpenStreetMap" />
</p>

<p>
  <img src="https://img.shields.io/badge/Version-2.0.0%2B3-2563EB?style=flat-square" alt="Version 2.0.0+3" />
  <img src="https://img.shields.io/badge/Platform-Android%20arm64--v8a-16A34A?style=flat-square" alt="Android arm64-v8a" />
  <img src="https://img.shields.io/badge/Cakupan-20%20Kecamatan%20Bandar%20Lampung-0EA5E9?style=flat-square" alt="20 Kecamatan" />
  <img src="https://img.shields.io/badge/Security-RLS%20%2B%20Admin%20TOTP%20MFA-475569?style=flat-square" alt="Security" />
</p>

<p>
  <a href="#ringkasan">Ringkasan</a> ·
  <a href="#fitur-unggulan">Fitur</a> ·
  <a href="#arsitektur--diagram-sistem-per-fitur">Arsitektur</a> ·
  <a href="#teknologi-yang-digunakan">Tech Stack</a> ·
  <a href="#unduh--instal-aplikasi-signed-release-apk-v2003">Unduh APK</a> ·
  <a href="#tampilan-aplikasi">Tampilan</a>
</p>

</div>

---

## Ringkasan

**BlastSafe 2.0** (`v2.0.0+3`) dirancang khusus untuk kesiapsiagaan dan pemantauan banjir di **Kota Bandar Lampung**. Aplikasi ini menyatukan prakiraan cuaca resmi **BMKG** dan peluang hujan **Open-Meteo**, peta interaktif **lokasi evakuasi**, **16 kamera CCTV jalan protokol**, **pusat kontak darurat**, serta **Forum Warga & pelaporan lapangan** dalam satu antarmuka Android modern berbasis **Flutter** dan **Supabase Cloud**.

> Berhenti mengandalkan informasi banjir yang terpecah-pecah dan lambat. Pantau cuaca resmi, cek kondisi jalan via CCTV, temukan lokasi evakuasi, dan laporkan kondisi lapangan dalam satu sistem terpadu.

- **Dikembangkan oleh:** **By Shandy Tekno dengan Tim**
- **Prototype UI/UX (Google Stitch):** [Stitch Project — BlastSafe](https://stitch.google.com/projects/1576184048557095763)
- **Acuan BlastSafe v1:** [Alvin-azrian/blastsafe](https://github.com/Alvin-azrian/blastsafe.git)
- **Repository BlastSafe 2.0:** [ShandyTekno/blastsafe_app](https://github.com/ShandyTekno/blastsafe_app.git)
- **Platform:** Android (`arm64-v8a`, Signed Release APK)

---

## Teknologi yang Digunakan

| Komponen | Teknologi / Layanan |
| :--- | :--- |
| **Framework Mobile** | Flutter (`Dart`, Android `arm64-v8a`) |
| **State Management** | `Provider` (`ChangeNotifier`) |
| **Database & Backend** | Supabase Cloud (`PostgreSQL`, `Auth`, `Row Level Security`, `Storage`, `Edge Functions` Deno/TypeScript, `pg_cron`, `pg_net`) |
| **Push Notification** | Firebase Cloud Messaging (`FCM HTTP v1`) + `flutter_local_notifications` |
| **Cuaca & Peringatan** | BMKG Open Data (`/publik/cuaca/{adm4}`) & Open-Meteo Forecast API |
| **Peta & Navigasi** | OpenStreetMap (`flutter_map`, `latlong2`) & OpenRouteService (`route-directions`) |
| **CCTV & Media** | WebView Portal Resmi Seribu Wajah Pemkot, `video_player`, `image_picker`, `cached_network_image` |
| **Desain & Prototyping** | Google Stitch (`Plus Jakarta Sans`, Material 3, Light & Dark Mode) |

---

## Unduh & Instal Aplikasi (Signed Release APK `v2.0.0+3`)

Untuk langsung memasang BlastSafe 2.0 di perangkat Android (64-bit `arm64-v8a`):

- **Unduh APK:** [`blastsafe-v2.0.0-arm64-v8a.apk`](releases/v2.0.0/blastsafe-v2.0.0-arm64-v8a.apk) (`30.8 MB`)
- **Versi:** `2.0.0+3` (`arm64-v8a`)
- **SHA-256 Checksum:** `be4cb38413e14a2ed3161df4e1a7ac91991e1b8d434e645b7fe0eaad42f28e63`
- **Fitur Aktif pada Build:** Google OAuth Sign-In, Firebase Cloud Messaging (FCM), BMKG + Open-Meteo Weather, 16 CCTV WebView Seribu Wajah, Forum Video & Aduan Konten, Admin TOTP MFA. *(Moderasi AI produksi tetap nonaktif/terkontrol secara default.)*

### Cara Instal di HP Android
1. Unduh file `blastsafe-v2.0.0-arm64-v8a.apk` dari tautan di atas.
2. Buka file APK di perangkat Android, lalu izinkan **Instal dari sumber ini** jika diminta.
3. Atau pasang melalui ADB dari komputer:
   ```powershell
   adb install -r releases/v2.0.0/blastsafe-v2.0.0-arm64-v8a.apk
   ```

---

## Arsitektur & Diagram Sistem per Fitur

### 1. Arsitektur Sistem Keseluruhan

```mermaid
flowchart TD
    User["Pengguna (Warga / Tamu / Admin)"] --> App["Aplikasi Android Flutter (BlastSafe 2.0)"]
    App -->|"Auth, RLS, RPC, Storage"| Supa["Supabase Cloud (PostgreSQL + Auth + Storage)"]
    App -->|"Prakiraan Cuaca 20 Kecamatan"| BMKG["BMKG Open Data (bmkg.go.id/publik/cuaca)"]
    App -->|"Peluang Hujan Per Jam"| OpenMeteo["Open-Meteo Forecast API"]
    App -->|"Peta & Rute Evakuasi"| Maps["OpenStreetMap + OpenRouteService"]
    App -->|"16 CCTV Jalan Protokol"| SeribuWajah["Portal Resmi Seribu Wajah Pemkot"]
    Supa -->|"Edge Functions (JWT + HMAC)"| Edge["delete-account / route-directions / send-push-fcm / ai-moderate-report"]
    Edge -->|"FCM HTTP v1"| FCM["Firebase Cloud Messaging"]
    FCM -->|"Push Notification"| User
```

---

### 2. Autentikasi, Role Guard, & Penghapusan Akun

Mendukung **Mode Tamu** (akses informasi publik & darurat tanpa login), **Email/Password**, **Google OAuth**, perlindungan role server-side (`user_roles` + RLS), **TOTP MFA (`aal2`)** untuk Administrator, serta penghapusan akun mandiri server-side (`delete-account`).

```mermaid
flowchart LR
    Start["Layar Pembuka / Auth Gateway"] --> Choice{"Pilih Metode Masuk"}
    Choice -->|"Tamu"| Guest["Mode Tamu (Beranda, Peta, Forum Baca, Darurat)"]
    Choice -->|"Email / Google OAuth"| Auth["Supabase Auth (JWT + PKCE)"]
    Auth --> Role{"Cek user_roles & MFA"}
    Role -->|"Warga Terverifikasi"| Warga["WargaShell (5 Tab)"]
    Role -->|"Admin + AAL2"| Admin["AdminShell (5 Tab)"]
    Warga -->|"Hapus Akun"| DelFn["Edge Function delete-account"]
    DelFn -->|"Reautentikasi + Hapus Token, Media & Profil"| Done["Akun & Data Pribadi Dihapus"]
```

---

### 3. Pemantauan Cuaca Resmi BMKG, Open-Meteo, & Status 20 Kecamatan

Mengambil prakiraan cuaca langsung dari `https://www.bmkg.go.id/publik/cuaca/{adm4}` untuk 20 kecamatan Kota Bandar Lampung secara otomatis (tanpa menunggu Admin), digabung grafik peluang hujan **Open-Meteo**, dengan prioritas tunggal status wilayah: **Darurat (Admin) > Siaga (Admin) > Waspada (BMKG/Peringatan Dini) > Normal (BMKG) > Belum Ada Informasi**.

```mermaid
flowchart TD
    Home["Beranda / Monitoring Wilayah"] --> Refresh["PublicDataController.refreshAll()"]
    Refresh --> SupaDist["Ambil Status Manual Admin (district_statuses)"]
    Refresh --> Batch["Batching 20 Kecamatan (4 Paralel + Cache 5 Menit)"]
    Batch --> BMKG["BMKG API (/publik/cuaca/{adm4})"]
    BMKG --> Resolver["BmkgDistrictStatusResolver"]
    SupaDist --> Resolver
    Resolver -->|"Admin Darurat / Siaga"| Manual["Pertahankan Status Manual Admin"]
    Resolver -->|"Kode 17, 60-65, 95-99"| Waspada["Status: Waspada"]
    Resolver -->|"Kode 0, 1, 2, 3, 4, 5, 10, 45"| Normal["Status: Normal"]
    Resolver -->|"Gagal / Tidak Dikenal"| Unknown["Status: Belum Ada Informasi"]
```

---

### 4. Peta Interaktif, Lokasi Evakuasi, & CCTV WebView

Menampilkan marker **Lokasi Evakuasi** (`Operasional` hijau dan `Belum terkonfirmasi` oranye, dengan foto lokasi jika tersedia), **5 Zona Rawan Banjir**, **Laporan Lapangan 24 Jam**, serta **16 Kamera CCTV Jalan Protokol** terintegrasi portal resmi **Seribu Wajah** via WebView pencarian otomatis.

```mermaid
flowchart LR
    Map["Tab Peta Interaktif"] --> Filter["Filter Layer: Semua / Evakuasi / Banjir / Rawan Banjir / Hujan / CCTV"]
    Filter --> Evac["Lokasi Evakuasi (Operasional & Belum Terkonfirmasi)"]
    Evac -->|"Petunjuk Arah"| Route["Edge Function route-directions (ORS) / Google Maps"]
    Filter --> CCTV["16 Kamera CCTV Jalan Protokol"]
    CCTV -->|"Direct HLS / Gagal"| WebView["WebView Portal Resmi Seribu Wajah (Auto-Search Kamera)"]
    Filter --> Reports["Laporan Banjir/Hujan Aktif (< 24 Jam)"]
```

---

### 5. Forum Warga, Pelaporan Lapangan, Aduan Konten, & Moderasi Admin

Warga dapat mengirim laporan foto/video langsung dari kamera + GPS, melihat cuplikan frame video & mengontrol audio lokasi (ikon speaker), mengetuk lokasi postingan ke Peta, melihat profil pengguna lain, serta melaporkan postingan maupun komentar ke Administrator.

```mermaid
sequenceDiagram
    participant W as Warga (Flutter)
    participant S as Supabase (Storage + DB)
    participant A as Admin Dashboard

    W->>S: Upload Media Privat + Finalize Report (pending_validation)
    A->>S: Tinjau Antrean Laporan (Foto/Video, Lokasi, Metadata)
    A->>S: Publikasikan / Verifikasi Resmi / Tolak (Audit Log)
    S-->>W: Postingan Tampil di Forum & Peta (24 Jam)
    W->>S: Laporkan Postingan / Komentar (abuse_reports: open)
    A->>S: Buka Aduan Konten & Komentar (Lihat Detail -> Pertahankan / Hapus)
    A->>S: Catat Riwayat Aktivitas Administrator (Append-Only)
```

---

### 6. Otomatisasi Push Notification FCM (Outbox + Worker HMAC)

Event pengumuman resmi (`broadcast_campaigns`) dan notifikasi personal (`notifications`) masuk secara atomik ke `private.fcm_push_outbox` dengan `dedupe_key UNIQUE`, diproses oleh worker `pg_cron` berautentikasi **HMAC-SHA256**, disaring sesuai `user_notification_preferences`, dan mendukung foreground banner, background, terminated, serta deep link.

```mermaid
sequenceDiagram
    participant Ev as Trigger DB (broadcast_campaigns / notifications)
    participant Outbox as private.fcm_push_outbox
    participant Cron as pg_cron + pg_net (HMAC-SHA256)
    participant Fn as Edge Function send-push-fcm
    participant FCM as FCM HTTP v1 -> Android

    Ev->>Outbox: Enqueue Job (dedupe_key UNIQUE)
    Cron->>Fn: POST process_outbox (JWT + X-Worker-Signature)
    Fn->>Outbox: claim_fcm_outbox_batch (SKIP LOCKED + Fencing Token)
    Fn->>Fn: Cek PUSH_FCM_ENABLED, Preferensi User, & Dedupe Token
    Fn->>FCM: Kirim Push + Deep Link (announcement / report / shelter)
    Fn->>Outbox: complete_fcm_outbox_job (sent / retry / skipped >24h)
```

---

### 7. Pusat Darurat & Panduan Mitigasi

Dapat diakses penuh **tanpa login** (Mode Tamu) dengan panduan situasi yang jelas bagi masyarakat awam (kapan menghubungi **SOS 112**, **BPBD**, **BASARNAS**, **PSC 119**, **Pemadam Kebakaran**, atau **Polresta**), pengaduan infrastruktur non-darurat, serta bagikan titik GPS saat ini.

```mermaid
flowchart LR
    Darurat["Tab Pusat Darurat (Akses Tanpa Login)"] --> SOS["Tombol SOS 112 (Konfirmasi Panggilan)"]
    Darurat --> Guide["Panduan Pilih Instansi sesuai Situasi"]
    Guide --> Instansi["BPBD / BASARNAS / PSC 119 / Damkar / Polresta"]
    Darurat --> Infra["Kanal Non-Darurat: Dinas PU / DLH / SP4N-LAPOR!"]
    Darurat --> Share["Bagikan Lokasi GPS Saat Ini"]
```

---

## Fitur Unggulan

### 1. Untuk Warga & Tamu
- **Beranda Pemantauan Cerdas:** Status banjir 20 kecamatan (sinkron otomatis dengan BMKG), prakiraan cuaca BMKG + grafik peluang hujan Open-Meteo, ringkasan situasi wilayah, mini map, dan composer cepat laporan.
- **Peta Interaktif & Rute Evakuasi:** Marker lokasi evakuasi (foto lokasi + status operasional), 5 zona rawan banjir, laporan 24 jam, 16 CCTV jalan protokol, serta rute menuju lokasi evakuasi.
- **Forum Warga 2.0:** Postingan foto & video (dengan pratinjau frame video & tombol speaker di kanan bawah), lokasi postingan yang dapat diketuk ke Peta, komentar bertingkat, like, bookmark, profil pengguna publik, serta laporkan postingan & komentar.
- **Pusat Darurat & Panduan:** Kontak darurat ramah awam, pengaduan infrastruktur, dan panduan keselamatan banjir.
- **Profil & Privasi:** Light/Dark Mode, pilihan font & ukuran teks, preferensi notifikasi granular, edit profil/avatar, dan hapus akun permanen.

### 2. Untuk Administrator
- **Dashboard Operasional:** Statistik kanonik laporan, pengguna, lokasi evakuasi, CCTV, serta **Riwayat Aktivitas Administrator** yang ringkas dan mudah dibaca.
- **Monitoring Wilayah & Lokasi Evakuasi:** Pembaruan status kecamatan, form modern tambah/edit lokasi evakuasi (foto, 20 kecamatan, mini map + pin interaktif, status operasional, chip fasilitas).
- **Moderasi Laporan & Aduan Konten:** Antrean laporan, verifikasi resmi, peninjauan **Aduan Konten & Komentar** bergaya flat modern beserta detail sheet, dan audit log append-only.
- **Keamanan Admin:** RLS server-side, `is_active_admin()`, dan **TOTP MFA (`aal2`)**.

---

## Tampilan Aplikasi

| Splash & Identitas | Masuk Akun | Beranda (Light Mode) |
| :---: | :---: | :---: |
| <img src="testing/ss_10c_splash.png" width="240" alt="Splash Screen" /> | <img src="testing/ss_10b3_login_light.png" width="240" alt="Masuk Akun" /> | <img src="testing/fase_12e1_home_light.png" width="240" alt="Beranda Light Mode" /> |

| Peta Interaktif | Forum Warga (Light Mode) | Forum Warga (Dark Mode) |
| :---: | :---: | :---: |
| <img src="testing/fase_12d_peta_light.png" width="240" alt="Peta Interaktif" /> | <img src="testing/fase_12d_forum_light.png" width="240" alt="Forum Warga Light Mode" /> | <img src="testing/ss_10b3_forum_dark.png" width="240" alt="Forum Warga Dark Mode" /> |

| Pantauan CCTV | Pusat Darurat (Mode Tamu) | Profil (Dark Mode) |
| :---: | :---: | :---: |
| <img src="testing/ss_10b4_cctv_light.png" width="240" alt="Pantauan CCTV" /> | <img src="testing/fase_12d_darurat_light.png" width="240" alt="Pusat Darurat" /> | <img src="testing/ss_10b3_profil_dark.png" width="240" alt="Profil Dark Mode" /> |

---

## Dokumentasi Terkait
- [Catatan Rilis (`RELEASE_NOTES_2.0.md`)](RELEASE_NOTES_2.0.md)
- [Panduan Pengguna (`USER_GUIDE.md`)](USER_GUIDE.md)
- [Panduan Administrator (`ADMIN_GUIDE.md`)](ADMIN_GUIDE.md)
- [Laporan Fase 15D.1 — Form Lokasi Evakuasi (`testing/fase_15d1_evacuation_form_report.md`)](testing/fase_15d1_evacuation_form_report.md)
- [Laporan Fase 15E.1 — Otomatisasi Push Notification (`testing/fase_15e1_fcm_automation_report.md`)](testing/fase_15e1_fcm_automation_report.md)

---

<p align="center">
  <strong>BlastSafe 2.0 — By Shandy Tekno dengan Tim</strong><br/>
  Dibangun untuk kesiapsiagaan banjir Kota Bandar Lampung.
</p>
