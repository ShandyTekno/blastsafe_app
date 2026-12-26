# FASE 11E — Citizen & Admin AI Moderation Integration Report

**Branch:** `feat/blastsafe-2.0`  
**Status:** Implementasi lokal & verifikasi unit/widget test selesai (`FEATURE_AI_MODERATION_ENABLED=false`, `AI_MODERATION_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`).  

---

## 1. Implementasi yang Diselesaikan

### A. Alur Laporan Warga (`forum_repository.dart`, `report_moderation_status_screen.dart`)
- **Eksekusi Asynchronous Non-Blocking:** Pada [forum_repository.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/features/forum/forum_repository.dart), pemanggilan `ai-moderate-report` setelah `finalize_report_upload()` diubah menjadi `unawaited(_triggerAsyncAiModeration(...))` sehingga pengiriman laporan warga tidak menunggu respons Gemini API.
- **Privasi & Fallback:** Kamera langsung, GPS terpisah (`capture_lat/lng` vs `incident_lat/lng`), kategori laporan, dan private bucket `report_media_private` tetap dipertahankan. Laporan selalu berada di status privat (`pending_validation` / `pending_admin`) bila AI nonaktif, timeout, error, atau kuota habis.
- **Status Adaptif:** [report_moderation_status_screen.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/features/moderation_status/report_moderation_status_screen.dart) menyesuaikan deskripsi dengan `AppConfig.aiModerationEnabled` — tidak menampilkan status pemeriksaan AI palsu saat fitur nonaktif.

### B. Dashboard & Detail Moderasi Admin (`admin_reports_screen.dart`, `report_ai_review_detail_screen.dart`)
- **Filter & Badge Rekomendasi AI:** [admin_reports_screen.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/features/admin/moderation/admin_reports_screen.dart) menambahkan filter chip rekomendasi AI (`Semua AI`, `RELEVANT`, `NEEDS_REVIEW`, `IRRELEVANT`, `Belum / Fallback`) serta badge semantik pada kartu antrean moderasi.
- **Detail Analisis & Pemeriksaan Ulang:** [report_ai_review_detail_screen.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/features/admin/moderation/report_ai_review_detail_screen.dart) menampilkan status pemeriksaan, rekomendasi, kategori terdeteksi, alasan analisis, `model_version` / `policy_version`, waktu WIB, disclaimer eksplisit bahwa confidence adalah *"skor keyakinan model, bukan probabilitas kebenaran kejadian"*, serta tombol **Periksa Ulang dengan AI** (ketika flag aktif dan laporan belum final) yang terlindungi quota guard, fencing token, dan idempotency server-side.
- **Pemisahan Publikasi & Verifikasi Resmi:** Tindakan *Setujui & Publikasikan (Sumber Admin)* dan *Verifikasi Resmi Admin (Wajib Bukti)* tetap terpisah; tidak ada auto-publish maupun auto-reject.

### C. Audit Ketentuan Resmi Gemini API Free Tier
Berdasarkan peninjauan *Gemini API Additional Terms of Service* (Unpaid Services):
1. **Unpaid Services Data Usage:** Pada tier gratis tanpa billing aktif, Google menggunakan input/output (termasuk gambar, video, dan prompt) untuk peningkatan produk/pelatihan model, serta peninjau manusia dapat membaca dan memproses data tersebut. Oleh karena itu, **data pribadi, sensitif, atau rahasia tidak boleh dikirim ke Unpaid Services**.
2. **Persetujuan Pengguna Tidak Menggantikan Larangan PII:** Persetujuan warga saja tidak cukup untuk mengesampingkan larangan pengiriman data pribadi pada Unpaid Services.
3. **Usia & Wilayah:** Layanan hanya boleh digunakan pengembang berusia 18+ dan tidak boleh ditujukan kepada pengguna di bawah 18 tahun; pengguna di EEA/Swiss/UK wajib menggunakan Paid Services.
4. **Postur BlastSafe:** Cloud tetap dikunci pada `AI_MODERATION_ENABLED=false` dan `AI_MODERATION_MODE=fixture_only`, Flutter default `FEATURE_AI_MODERATION_ENABLED=false`, tanpa billing aktif, dan **tidak ada data warga nyata yang dikirim ke Gemini Free Tier**.

---

## 2. Hasil Pengujian Aktual

| Pengujian | Hasil | Detail |
|---|---|---|
| `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` | **PASS** | Exit code 0 (75 info/warning existing, 0 error) |
| `flutter test --no-pub` (5 berkas: `fase_11e_ai_integration_test.dart`, `gemini_ai_moderation_11b_test.dart`, `ai_moderation_test.dart`, `admin_management_test.dart`, `forum_report_test.dart`) | **PASS** | **27 passed, 0 failed** |
| Deno `index_test.ts` (mock Gemini: timeout, HTTP 429, invalid JSON, retry, duplicate 202, stale token 409, privacy guard, fallback) | **PASS** | **18 passed, 0 failed** (dijalankan pada Fase 11B.2; berkas Edge Function tidak diubah di Fase 11E) |
| Screenshot & pengujian langsung pada Infinix X6853 (`adb devices`) | **NOT TESTED** | Perangkat Android tidak terdeteksi pada `adb devices` (`List of devices attached` kosong) |
| Migrasi Cloud / Deploy Edge Function / Pengaktifan Flag Produksi | **NOT TESTED** | Sengaja tidak dijalankan sesuai batasan Fase 11E |
