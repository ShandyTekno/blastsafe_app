# Fase 14A.2 — Road & Flood Monitoring CCTV Directory

**Tanggal:** 27 Desember 2026  
**Branch:** `feat/blastsafe-2.0`  
**Status Pengujian:** `NOT TESTED` (background task `flutter analyze`/`flutter test` dan `dart analyze` macet di sandbox sehingga dihentikan; eksekusi upsert Cloud & verifikasi perangkat menunggu dijalankan oleh pengguna).

---

## 1. Ringkasan Audit Direktori Resmi Seribu Wajah

Sumber resmi: `https://seribuwajah.bandarlampungkota.go.id/local-api/cctvs` (total **259** kamera, seluruhnya `isHidden = false`).

| Kategori Sumber | Jumlah | Keputusan |
|---|---:|---|
| `Jalan Protokol` | 105 | Dipilih 15 kamera baru (+ 1 existing ID `22`) |
| `Kantor Kelurahan` | 114 | Dikecualikan |
| `Kantor Kecamatan` | 16 | Dikecualikan |
| `PUSKES` | 10 | Dikecualikan |
| `Sungai` | 5 | Dikecualikan (fokus khusus badan jalan & persimpangan) |
| `Kantor Pemerintah Kota` | 4 | Dikecualikan |
| `Pasar` | 4 | Dikecualikan |
| `Ambulance` | 1 | Dikecualikan |

Kamera existing **Jembatan Millenial** (`e169c897-77bb-4ff0-bc6d-e1b04d43b7a7`, ID sumber `22`) tetap dipertahankan, dan duplikatnya (`269` / `JEMBATAN MILLENIAL 3 (PTZ)`) tidak dimasukkan.

---

## 2. Daftar 15 Kamera Jalan Protokol Terpilih

Seluruh data menggunakan nama resmi, koordinat, kelurahan, kecamatan (`district_id` kanonik `public.districts`), dan alamat dari direktori Seribu Wajah:

### A. 9 Kamera Disetujui Awal
1. **`190` — `FLYOVER MALL BOEMI KEDATON`** (`Kedaton`, `18.71.01`, Kel. Kedaton, `-5.382344, 105.258729`) — Koridor arteri Jl. ZA Pagar Alam & akses menuju shelter GSG Teknokra.
2. **`271` — `JEMBATAN MASUK PULAU PASARAN`** (`Teluk Betung Timur`, `18.71.19`, Kel. Kota Karang, `-5.46222025, 105.26479701`) — Akses jembatan penghubung Pulau Pasaran (rawan pasang/rob).
3. **`237` — `PERTIGAAN YOS SUDARSO - MOCHAMMAD SALIM`** (`Panjang`, `18.71.04`, Kel. Way Lunik, `-5.452438, 105.30714`) — Persimpangan jalur utama Panjang & akses menuju Titik Evakuasi Srengsem.
4. **`301` — `PERTIGAAN KIMAJA URIP (PTZ)`** (`Way Halim`, `18.71.15`, Kel. Gunung Sulah, `-5.38648239, 105.26687355`) — Simpul arteri Jl. Ki Maja–Jl. Urip Sumoharjo.
5. **`300` — `JL PANGERAN ANTASARI 2`** (`Kedamaian`, `18.71.18`, Kel. Kedamaian, `-5.40771519, 105.2737859`) — Jalan protokol rawan genangan saat hujan deras.
6. **`333` — `Pertigaan RS Abdoel Moeloek`** (`Tanjung Karang Pusat`, `18.71.06`, Kel. Pasir Gintung, `-5.4030517, 105.2603683`) — Persimpangan utama Jl. Teuku Umar arah Kedaton.
7. **`282` — `PEREMPATAN JL. JENDRAL SUDIRMAN`** (`Enggal`, `18.71.17`, Kel. Enggal, `-5.4227565, 105.26962412`) — Perempatan jalan protokol pusat kota.
8. **`247` — `PERTIGAAN SISINGAMANGARAJA`** (`Tanjung Karang Barat`, `18.71.03`, Kel. Gedong Air, `-5.399637, 105.24495`) — Persimpangan utama Jl. Imam Bonjol–Sisingamangaraja.
9. **`324` — `PERTIGAAN RADEN IMBA KUSUMA (ARAH SULTAN BADARUDIN)`** (`Kemiling`, `18.71.13`, Kel. Sumber Rejo, `-5.4085067, 105.2222928`) — Jalur utama Kemiling & akses evakuasi dataran tinggi.

### B. 6 Kamera Tambahan (Prioritas Antasari 1, Persimpangan Utama, & Jalan Rawan Genangan)
10. **`299` — `JL PANGERAN ANTASARI 1`** (`Kedamaian`, `18.71.18`, Kel. Kedamaian, `-5.40771301, 105.27351369`) — Koridor Jl. Pangeran Antasari sisi barat yang rawan genangan.
11. **`340` — `JL. SULTAN AGUNG - PKOR WAYHALIM`** (`Way Halim`, `18.71.15`, Kel. Way Halim Permai, `-5.3826781, 105.2781031`) — Perempatan arteri Jl. Sultan Agung–PKOR Way Halim.
12. **`31` — `TUGU ADIPURA 1 (PTZ)`** (`Tanjung Karang Pusat`, `18.71.06`, Kel. Gotong Royong, `-5.4226025, 105.25803339`) — Bundaran utama pusat kota Bandar Lampung.
13. **`295` — `TUGU JUANG LAMPU MERAH  (PTZ)`** (`Tanjung Karang Pusat`, `18.71.06`, Kel. Palapa, `-5.4091188, 105.25723295`) — Simpang utama Tanjung Karang.
14. **`239` — `JL LINTAS SUMATRA 1`** (`Panjang`, `18.71.04`, Kel. Pidada, `-5.484473, 105.326111`) — Jalan Lintas Sumatra wilayah Panjang (padat & rawan genangan).
15. **`323` — `PERTIGAAN R.E MARTADINATA`** (`Teluk Betung Timur`, `18.71.19`, Kel. Keteguhan, `-5.45063514, 105.25918678`) — Persimpangan koridor pesisir Jl. Laksmana RE Martadinata.

---

## 3. Penanganan HTTP 525 & Pembaruan UI Jujur

- Hasil probe langsung ke `https://stream-newseribuwajah.bandarlampungkota.go.id/cctv_<id>/index.m3u8` untuk ke-15 kamera seluruhnya mengembalikan **`HTTP 525`** (TLS/SSL Handshake Failed).
- **Perlakuan status:** `HTTP 525` diperlakukan sebagai kegagalan akses stream (`health_status = 'error'` / label UI **`Gangguan`**), bukan bukti bahwa kamera fisik mati.
- **Pembaruan UI (`lib/features/cctv/cctv_screens.dart`):**
  - `_OfflineCctvCard` kini menerima `effectiveStatus` dan menampilkan pesan jujur untuk `CctvStreamStatus.error`:
    > *"Akses Stream CCTV Mengalami Gangguan — Koneksi ke server stream penyedia gagal (misalnya kendala SSL/TLS atau akses langsung dibatasi). Kondisi ini bukan bukti kamera fisik mati. Buka portal resmi untuk melihat tayangan."*
  - Fallback `official_portal_url = 'https://seribuwajah.bandarlampungkota.go.id/list'` beserta fitur salin nama kamera otomatis ke clipboard tetap dipertahankan.

---

## 4. Skrip Upsert Idempoten & Status Verifikasi

- Skrip upsert idempoten disiapkan di [`supabase/cloud/upsert_cctv_road_directory_14a2.ps1`](../supabase/cloud/upsert_cctv_road_directory_14a2.ps1) (menggunakan login Admin + REST `PATCH`/`POST` berdasarkan pencocokan `stream_url` atau `name` agar bebas duplikasi).
- **Status Verifikasi (`NOT TESTED`):**
  - `flutter analyze` / `flutter test` / `dart analyze` di sandbox: **`NOT TESTED`** (proses macet dan dihentikan sesuai instruksi).
  - Eksekusi `upsert_cctv_road_directory_14a2.ps1` ke Supabase Cloud: **`NOT TESTED`** (menunggu dijalankan oleh pengguna dengan kredensial Admin).
  - Verifikasi daftar CCTV, filter, pencarian, marker peta, dan CRUD Admin di aplikasi: **`NOT TESTED`**.
