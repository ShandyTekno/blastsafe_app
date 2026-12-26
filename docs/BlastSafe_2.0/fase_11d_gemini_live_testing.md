# FASE 11D — Controlled Live Gemini API Testing

**Run ID:** `5bb334dd`  
**Waktu Pengujian:** `2026-12-26T15:31:32+07:00`  
**Project:** `blastsafe-app` (`coniuymxbmntkzwxdfez`, `production`)  
**Model:** `gemini-3.5-flash-lite` (Free Tier, `serviceTier: standard`, billing nonaktif)  
**Mode:** `AI_MODERATION_MODE=fixture_only`, `recommendation_only: true`  

---

## 1. Ringkasan Eksekusi & Keamanan

- Seluruh pengujian menggunakan **4 fixture sintetis bebas PII** (dibuat dengan `System.Drawing` dan `ffmpeg`, tanpa wajah, plat nomor, alamat pribadi, maupun metadata EXIF/GPS) serta **1 fixture tanpa allowlist** (`rep_fix11d_5bb334dd_unlisted`).
- Tidak ada laporan warga nyata yang dikirim ke Gemini API.
- `AI_MODERATION_ENABLED=true` hanya diaktifkan selama pengujian berlangsung dalam blok `try ... finally`, lalu langsung dikembalikan ke `false`.
- **Verifikasi Secrets Pasca-Uji (`npx supabase secrets list --remote=coniuymxbmntkzwxdfez`):**
  - `AI_MODERATION_ENABLED`: digest SHA-256 `fcbcf165908dd18a9e49f7ff27810176db8e9f63b4352213741664245224f8aa` (= `"false"`, diperbarui `2026-12-26T08:31:32.558Z`).
  - `AI_MODERATION_MODE`: digest SHA-256 `06dbe10acd912197dbfa0c5239921d8aa55b665ced32ee769ddbed74d25b412f` (= `"fixture_only"`).
- **Verifikasi Flutter:** `FEATURE_AI_MODERATION_ENABLED` tetap `defaultValue: false` pada [app_config.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/app/configuration/app_config.dart#L50-L53).
- **Verifikasi Cleanup:** Baris DB `rep_fix11d_5bb334dd_*` dibersihkan melalui exact manifest `DELETE`, dan folder Storage admin terkonfirmasi kosong pada Supabase Dashboard (peringatan cleanup skrip muncul karena objek sisa percobaan sebelumnya atau izin `DELETE` bucket `report_media_private`).

---

## 2. Hasil Aktual Pengujian Per Fixture

| Fixture | Allowlist | HTTP | Latency | Decision | Detected Category | Confidence | Input Tokens | Output Tokens | Status DB Akhir |
|---|---|---:|---:|---|---|---:|---:|---:|---|
| `rep_fix11d_5bb334dd_unlisted` | Tidak | 200 | 3031 ms | `NEEDS_REVIEW` (`fallback_manual`) | `null` | `null` | 0 | 0 | `pending_admin` (`recommendation_only=true`) |
| `rep_fix11d_5bb334dd_flood_img` | Ya | 200 | 1815 ms | `NEEDS_REVIEW` | `banjir` | 0.70 | 1215 (1064 img + 151 txt) | 70 | `pending_admin` (`recommendation_only=true`) |
| `rep_fix11d_5bb334dd_computer_img` | Ya | 200 | 2414 ms | `IRRELEVANT` | `tidak_relevan` | 0.99 | 1204 (1064 img + 140 txt) | 63 | `pending_admin` (`recommendation_only=true`) |
| `rep_fix11d_5bb334dd_flood_vid` | Ya | 200 | 3015 ms | `RELEVANT` | `banjir` | 0.90 | 541 (396 vid + 145 txt) | 62 | `pending_admin` (`recommendation_only=true`) |
| `rep_fix11d_5bb334dd_dry_road_img` | Ya | 200 | 2218 ms | `IRRELEVANT` | `tidak_relevan` | 0.95 | 1204 (1064 img + 140 txt) | 68 | `pending_admin` (`recommendation_only=true`) |

### Ringkasan Kuota & Performa
- **Privacy Guard (`unlisted`):** **PASS** — ditolak oleh `ai_verify_fixture_allowlist` dengan `FIXTURE_ALLOWLIST_REQUIRED`, `quota_after_unlisted` tetap `0` request & `0` token.
- **Rata-rata Latency 4 Panggilan Gemini:** `(1815 + 2414 + 3015 + 2218) / 4 = 2.365,5 ms` (**~2,37 detik**).
- **Total Konsumsi Kuota:** `4` request, `4.164` input tokens, `263` output tokens (`4.427` total tokens).
- **Alasan Analisis Aktual Model:**
  - `flood_img`: *"Gambar merupakan ilustrasi atau simulasi digital kondisi banjir dan hujan, bukan foto kejadian nyata, namun isi laporan masih sesuai dengan kategori banjir."* (`NEEDS_REVIEW`, `0.70`)
  - `computer_img`: *"Foto menampilkan ilustrasi komputer dan meja yang sama sekali tidak berkaitan dengan laporan banjir."* (`IRRELEVANT`, `0.99`)
  - `flood_vid`: *"Media dan deskripsi menunjukkan simulasi genangan air banjir dan hujan yang sesuai dengan kategori yang dipilih."* (`RELEVANT`, `0.90`)
  - `dry_road_img`: *"Foto menunjukkan jalan raya yang kering dan cuaca cerah, tidak sesuai dengan deskripsi dan kategori banjir."* (`IRRELEVANT`, `0.95`)

---

## 3. Evaluasi Klasifikasi, Keterbatasan Model & Rekomendasi

1. **Kesesuaian Klasifikasi:**
   - Model mampu membedakan media yang jelas tidak relevan (`computer_img`: `IRRELEVANT 0.99`; `dry_road_img`: `IRRELEVANT 0.95`) serta mengenali video simulasi banjir (`flood_vid`: `RELEVANT 0.90`).
   - Pada `flood_img`, model mendeteksi bahwa gambar adalah *ilustrasi/simulasi digital* dan menandainya `NEEDS_REVIEW` (`0.70`) alih-alih `RELEVANT` — perilaku yang justru **aman dan konservatif** untuk mitigasi bencana karena gambar non-foto/ilustrasi memang perlu pemeriksaan admin.
2. **Keterbatasan Model yang Teramati:**
   - Estimasi token video pada `index.ts` (`~5.600` token untuk 15s) lebih konservatif daripada konsumsi aktual video 6 detik (`541` token total prompt), yang aman untuk mencegah overrun TPM namun dapat mempercepat pembatasan jika banyak video dikirim bersamaan.
   - `confidence` tetap merupakan skor keyakinan internal model (bukan probabilitas terkalibrasi) dan tidak boleh dipakai untuk auto-publish atau auto-reject.
3. **Rekomendasi Perbaikan Sebelum Produksi (Fase 11E):**
   - Tambahkan policy Storage `DELETE` khusus pemilik/admin untuk membersihkan file uji atau laporan yang ditolak bila diperlukan.
   - Selaraskan estimasi token video di `index.ts` dengan observasi aktual (misalnya ~`150–200` token/detik + overhead) setelah pengujian tambahan jika diperlukan.
   - Tetap pertahankan mode `recommendation_only` pada tahap awal integrasi warga & admin di Fase 11E.
