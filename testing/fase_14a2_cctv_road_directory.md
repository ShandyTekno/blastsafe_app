# Fase 14A.2 — Road & Flood Monitoring CCTV Directory

**Tanggal:** 27 Desember 2026  
**Branch:** `feat/blastsafe-2.0`  
**Status Fase 14A.2:** **Selesai dari sisi implementasi & penambahan direktori Cloud** (total **16** kamera aktif di `public.cctv_cameras`: 1 existing + 15 baru).  
**Status Pengujian Aplikasi:** `NOT TESTED` (verifikasi Flutter analyze/test, daftar CCTV, filter, pencarian, marker peta, dan CRUD Admin pada aplikasi dicatat untuk verifikasi final nanti).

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

## 4. Hasil Aktual Upsert Cloud & Status Verifikasi

- Skrip [`supabase/cloud/upsert_cctv_road_directory_14a2.ps1`](../supabase/cloud/upsert_cctv_road_directory_14a2.ps1) (dengan perbaikan encoding UTF-8 BOM, `Parser errors: 0`) telah dijalankan ke Supabase Cloud `blastsafe-app`:
  - **Existing dipertahankan:** `Jembatan Millenial` (`18.71.05`, `health_status = offline`, `is_active = True`).
  - **Hasil upsert:** **`15 INSERT, 0 UPDATE`**, total **`16` kamera** aktif di `public.cctv_cameras`:
    - `190` (`FLYOVER MALL BOEMI KEDATON`) -> `a8d8eb4f-6873-442e-8ed1-456c8468634d` (`18.71.01`, `error`)
    - `271` (`JEMBATAN MASUK PULAU PASARAN`) -> `71fff1e1-b2e4-4893-a707-07a84d730acb` (`18.71.19`, `error`)
    - `237` (`PERTIGAAN YOS SUDARSO - MOCHAMMAD SALIM`) -> `a1d65f71-b59c-4c96-ad95-60ff00ae86c6` (`18.71.04`, `error`)
    - `301` (`PERTIGAAN KIMAJA URIP (PTZ)`) -> `e34bb065-1e30-4f98-a849-6198002bc034` (`18.71.15`, `error`)
    - `300` (`JL PANGERAN ANTASARI 2`) -> `2c33f028-f9e4-464e-81a7-be06d50025db` (`18.71.18`, `error`)
    - `333` (`Pertigaan RS Abdoel Moeloek`) -> `477db002-5df4-4c89-b267-831799b26b56` (`18.71.06`, `error`)
    - `282` (`PEREMPATAN JL. JENDRAL SUDIRMAN`) -> `ee504b5a-e63c-46bb-8b9d-c929081dd38a` (`18.71.17`, `error`)
    - `247` (`PERTIGAAN SISINGAMANGARAJA`) -> `cb10871e-ad7f-4fa6-a1f3-a983cd746ee6` (`18.71.03`, `error`)
    - `324` (`PERTIGAAN RADEN IMBA KUSUMA (ARAH SULTAN BADARUDIN)`) -> `d54cc92d-6952-4580-ac8c-9dfa0cd2ce70` (`18.71.13`, `error`)
    - `299` (`JL PANGERAN ANTASARI 1`) -> `23ed0b42-defc-4a48-a4a7-41d7ab4a52c3` (`18.71.18`, `error`)
    - `340` (`JL. SULTAN AGUNG - PKOR WAYHALIM`) -> `0398fc40-4f57-40d5-82c9-9faf78bc8c2e` (`18.71.15`, `error`)
    - `31` (`TUGU ADIPURA 1 (PTZ)`) -> `5dd721d4-ef01-4056-9360-3b405f188f07` (`18.71.06`, `error`)
    - `295` (`TUGU JUANG LAMPU MERAH  (PTZ)`) -> `9c8e1059-d52f-4d74-a2e9-3ffae8622c45` (`18.71.06`, `error`)
    - `239` (`JL LINTAS SUMATRA 1`) -> `e395dc0f-4959-43f5-9cff-2253772fb38f` (`18.71.04`, `error`)
    - `323` (`PERTIGAAN R.E MARTADINATA`) -> `b0b6f09d-eb30-46fb-b162-0cc55d54f2e9` (`18.71.19`, `error`)
- **Status Pengujian Aplikasi (`NOT TESTED`):**
  - `flutter analyze` / `flutter test` terbaru: **`NOT TESTED`** (akan diverifikasi pada tahap final nanti).
  - Verifikasi tampilan daftar CCTV, filter, pencarian, marker peta, pesan jujur `HTTP 525`, dan CRUD Admin di aplikasi: **`NOT TESTED`**.
