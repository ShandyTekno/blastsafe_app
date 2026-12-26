# FASE 11F — End-to-End AI Moderation Testing & Final Hardening

**Branch:** `feat/blastsafe-2.0`  
**Dasar Commit:** `08d8be6`  
**Konfigurasi Cloud:** `AI_MODERATION_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`, `FEATURE_AI_MODERATION_ENABLED=false`, billing Gemini nonaktif.

---

## 1. Audit Asynchronous Moderation

### A. Skenario Kegagalan Client-Side (`unawaited`)
1. **Aplikasi ditutup tepat setelah kirim laporan:** Isolate Dart terhenti sehingga request HTTP `ai-moderate-report` bisa batal sebelum terkirim atau sebelum selesai.
2. **Jaringan terputus / timeout (`22s`):** `_triggerAsyncAiModeration` menangkap exception secara fail-closed tanpa membatalkan pengiriman laporan.
3. **Kompatibilitas warga vs `fixture_only`:** Saat Cloud masih `AI_MODERATION_MODE=fixture_only`, trigger dari akun warga akan ditolak Edge Function dengan HTTP `403 FORBIDDEN_FIXTURE_ONLY_ADMIN_REQUIRED` (perilaku keamanan yang disengaja agar warga tidak memicu panggilan Gemini Free Tier).

### B. Jaminan Laporan Tidak Hilang atau Tertahan
- `finalize_report_upload()` selalu menuliskan state `pending_validation` ke `public.report_capture_metadata` **sebelum** `_triggerAsyncAiModeration` dipanggil.
- `AdminModerationController.manualReviewQueue` menyertakan baik `PublicationState.pendingValidation` maupun `PublicationState.pendingAdmin`.
- `ReportAiReviewDetailScreen` menampilkan tindakan **Setujui & Publikasikan** dan **Tolak** untuk kedua status tersebut, sehingga laporan yang gagal/terlewat dari `unawaited` tetap dapat diproses penuh oleh administrator.

### C. Solusi Durable Server-Side Job (Rekomendasi Fase Produksi)
- Apabila AI untuk laporan warga nyata disetujui di masa depan, pindahkan pemicuan worker dari `unawaited(...)` di client ke antrean server-side:
  1. `finalize_report_upload()` memasukkan baris job ke `private.ai_moderation_jobs` (atau tabel outbox).
  2. Worker terjadwal (`pg_cron` + `pg_net` atau Supabase Queue/Cron) memanggil Edge Function dengan otorisasi server-side `service_role` + `ai_claim_moderation_job` + `claim_token` fencing.

---

## 2. Daftar Bug yang Ditemukan & Diperbaiki

1. **`EmailLoginScreen` RenderFlex Overflow (`5.3 px`) pada layar `320px` + `1.25x` text scale:**
   - **Lokasi:** [email_login_screen.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/lib/features/auth/email_login_screen.dart#L103-L127)
   - **Perbaikan:** Mengganti `Spacer()` menjadi `MainAxisAlignment.spaceBetween`, menambahkan `SizedBox(width: 8)`, `minimumSize: Size(0, 40)`, dan menyesuaikan ukuran `BlastBrandLogo` (`size: 28`).
   - **Verifikasi:** `responsive_layout_test.dart` lulus pada lebar `320px`, `360px`, `393px`, dan `412px`.
2. **Penambahan Uji Konkurensi / State Guard Admin:**
   - **Lokasi:** [fase_11e_ai_integration_test.dart](file:///d:/EL/04.%20Semester%204/Pemrograman%20Mobile%201/blastsafe_vpro/test/fase_11e_ai_integration_test.dart)
   - **Verifikasi:** `AdminModerationController.evaluateWithAi` tidak menimpa laporan yang sudah berstatus final (`rejected`, `published`, `removed`).

---

## 3. Hasil Pengujian Aktual (PASS / FAIL / NOT TESTED)

| Kategori Pengujian | Hasil | Detail Aktual |
|---|---|---|
| `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` | **PASS** | 0 error (75 info/warning existing) |
| Seluruh Flutter Test (`flutter test --no-pub`) | **PASS** | **63 passed, 0 failed** (mencakup Beranda, Forum, Peta, Shelter, CCTV, Profil, Notifikasi, Darurat, Admin Management, AI Moderation, Design System Light/Dark, Responsive Layout) |
| Deno Check & Test (`deno check` + `deno test --no-prompt index_test.ts`) | **PASS** | **18 passed, 0 failed** (timeout, HTTP 429, invalid JSON, retry, duplicate 202, stale token 409, privacy guard, fallback manual, MP4/image validation) |
| Build & Install APK Debug pada Infinix X6853 (`11541704B7001062`) | **PASS** | `assembleDebug` (`FEATURE_GOOGLE_AUTH_ENABLED=true`, `FEATURE_AI_MODERATION_ENABLED=false`) terpasang & berjalan normal |
| Screenshot Perangkat Fisik Infinix X6853 | **PASS** | `testing/fase_11f_home_light.png` (Beranda Light Mode) & `testing/fase_11f_create_report_light.png` (Buat Laporan kamera langsung & GPS); Light/Dark Mode komponen terverifikasi pada `design_system_preview_test.dart` |
| Live End-to-End Gemini pada data warga nyata | **NOT TESTED** | Dilarang sesuai batasan Free Tier & privasi PII (`AI_MODERATION_ENABLED=false`, `AI_MODERATION_MODE=fixture_only`) |
| Screenshot Dark Mode langsung di perangkat saat sesi admin | **NOT TESTED** | Perangkat sedang digunakan pada alur warga (`Buat Laporan`), sehingga Dark Mode diverifikasi melalui `design_system_preview_test.dart` |

---

## 4. Daftar Blocker Menuju Production Readiness (AI Laporan Warga Nyata)

1. **Kebijakan Data Gemini API Free Tier (Unpaid Services):** Google menggunakan input/output pada tier gratis untuk pelatihan & peninjauan manusia; wajib beralih ke **Paid Tier / Vertex AI (dengan DPA)** atau menjamin penghapusan PII menyeluruh sebelum memproses media warga nyata.
2. **Pembatasan Usia (<18) & Wilayah:** Ketentuan Gemini API melarang API client yang ditujukan bagi pengguna di bawah 18 tahun.
3. **Durable Server-Side Trigger:** Pemicuan AI saat ini masih client-side `unawaited`; perlu antrean server-side (`pg_cron`/`pg_net` atau worker) agar tidak bergantung pada sesi aplikasi warga tetap terbuka.
4. **Storage `DELETE` Policy:** Perlu policy `DELETE` terotorisasi pada `report_media_private` untuk pembersihan media laporan yang ditolak/dihapus.
