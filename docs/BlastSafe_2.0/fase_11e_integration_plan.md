# Rancangan FASE 11E — Citizen & Admin AI Moderation Integration

**Status:** RANCANGAN (menunggu persetujuan pengguna sebelum implementasi, perubahan DB/Edge Function, atau pengaktifan flag produksi).  
**Prinsip Utama:** Mempertahankan seluruh desain UI/UX Fase 10, menggunakan **Gemini `gemini-3.5-flash-lite` Free Tier** tanpa mengaktifkan billing, serta mempertahankan keputusan akhir sepenuhnya di tangan Administrator (`recommendation_only`, tanpa auto-publish maupun auto-reject).

---

## 1. Alur Pengiriman Foto, Video, dan Deskripsi Laporan (Citizen Flow)

1. Warga mengambil foto (`<= 4 MB`, JPEG/PNG/WEBP) atau video kamera (`<= 8 MB`, MP4 durasi `<= 15` detik), mengisi kategori, deskripsi, dan lokasi kejadian.
2. Aplikasi mengunggah media ke bucket privat `report_media_private/<author_id>/<report_id>.<ext>`, membuat baris `report_capture_metadata` (`uploading`), lalu memanggil `finalize_report_upload()` -> status menjadi `pending_validation` (atau langsung `pending_admin` jika `FEATURE_AI_MODERATION_ENABLED=false`).
3. **Persetujuan & Pemberitahuan Privasi:** Sebelum pengiriman pertama (atau pada form Buat Laporan), tampilkan keterangan ringkas bahwa dokumentasi dan deskripsi laporan (setelah penyamaran PII teks) dapat diperiksa oleh sistem bantuan AI untuk mempercepat antrean moderasi admin.

---

## 2. Pemeriksaan AI Secara Asynchronous Tanpa Menghambat Pengguna

- Setelah `finalize_report_upload()` sukses, aplikasi **langsung menampilkan halaman status laporan (`ReportModerationStatusScreen`)** dan membiarkan warga kembali ke Beranda/Forum tanpa menunggu respons Gemini (~2–3 detik).
- Pemanggilan `ai-moderate-report` dijalankan secara asynchronous (fire-and-forget terkontrol dari client setelah finalize, atau dipicu dari antrean admin jika belum diperiksa).
- Kegagalan jaringan atau timeout di sisi client **tidak membatalkan** pengiriman laporan karena laporan sudah tersimpan aman di database (`pending_validation` / `pending_admin`).

---

## 3. Status Pemeriksaan pada Laporan Warga

Mempertahankan desain UI Fase 10 pada `ReportModerationStatusScreen` dan tab `Laporan Saya`:
- `pending_validation`: *"Sedang diperiksa sistem awal"* (privat, belum tampil di Forum/Peta).
- `pending_admin`: *"Menunggu pemeriksaan admin"* (privat; terlepas dari hasil AI `RELEVANT`, `NEEDS_REVIEW`, atau `IRRELEVANT`, warga tidak melihat klaim persetujuan otomatis).
- `published` / `rejected` / `removed`: mencerminkan keputusan resmi admin.

---

## 4. Tampilan Rekomendasi & Alasan AI pada Dashboard Admin

Pada antrean moderasi admin (`AdminModerationScreen` & detail moderasi Fase 10B.5):
- Menampilkan badge rekomendasi AI yang jelas terpisah dari status verifikasi resmi:
  - `RELEVANT` (hijau lembut), `NEEDS_REVIEW` (kuning/amber), `IRRELEVANT` (merah lembut), atau `Belum diperiksa AI / Fallback Manual`.
- Menampilkan `detected_category`, `confidence` (dengan label *"Skor keyakinan model"*), `analysis_reason` berbahasa Indonesia, `model_version`, dan `policy_version`.
- Jika laporan masih `pending_validation` dan pemeriksaan AI belum selesai/gagal, sediakan tombol **Periksa dengan AI** (opsional saat flag aktif) dan tombol keputusan utama admin: **Setujui & Publikasikan**, **Verifikasi Resmi**, atau **Tolak**.

---

## 5. Penanganan Timeout, Kuota Habis, dan Kegagalan API

- **Timeout (`12s` foto / `20s` video), HTTP `429`, JSON invalid, atau kuota Free Tier (`12 RPM`, `450 RPD`, `200k TPM`, `5/jam` per user) tercapai:**
  - Edge Function mencatat `status` (`timeout`, `error`, atau `fallback_manual`) beserta `reason_code` ke `public.ai_assessments` dan memindahkan status laporan ke `pending_admin`.
  - Laporan tetap masuk antrean manual admin tanpa error yang memblokir warga.

---

## 6. Perlindungan PII, Privasi Media, & Audit Ketentuan Gemini Free Tier

- **Teks:** `sanitizeDescriptionForAi` menyamarkan email, nomor telepon Indonesia (`+62`/`62`/`0...`), dan URL sebelum dikirim ke Gemini.
- **Media & Metadata:** Metadata EXIF/GPS dihapus/tidak dikirim; hanya `inlineData` tervalidasi magic-bytes/container MP4 yang dikirim melalui backend dengan `GEMINI_API_KEY` tersimpan aman di Supabase Secrets.
- **Audit Ketentuan Gemini Free Tier:**
  - Pada Google AI Studio Free Tier, pastikan pengguna menyetujui kebijakan pemrosesan media laporan publik bencana secara eksplisit sebelum mengaktifkan `AI_MODERATION_MODE=production` (atau tetap gunakan `fixture_only` hingga persetujuan kebijakan privasi & pembaruan Kebijakan Privasi aplikasi disahkan).
  - Jangan mengirim data pribadi sensitif atau data akun (nama, email, UID, koordinat rumah) dalam prompt.

---

## 7. Mekanisme Fallback Moderasi Manual

- Apabila `AI_MODERATION_ENABLED=false` atau `FEATURE_AI_MODERATION_ENABLED=false`, seluruh laporan baru langsung masuk antrean manual admin (`pending_admin` / `pending_validation` yang dapat diambil admin).
- RPC moderasi admin (`admin_publish_report`, `admin_reject_report`, `admin_verify_report`) tetap berfungsi penuh tanpa bergantung pada keberadaan baris `ai_assessments`.

---

## 8. Pencegahan Auto-Publish dan Auto-Reject

- Pertahankan `recommendation_only = true` pada `ai_record_recommendation`:
  - `ai_record_recommendation` **hanya** mengizinkan transisi `pending_validation -> pending_admin`.
  - Dilarang memanggil `ai_apply_assessment` untuk auto-publish atau auto-reject.
  - Keputusan `published` dan `rejected` hanya sah melalui RPC admin aktif terverifikasi dengan audit log.

---

## 9. Skenario Pengujian End-to-End (Rencana Verifikasi Fase 11E)

1. **Flag Nonaktif (`false`):** Warga kirim laporan -> langsung ke antrean manual admin; 0 panggilan Gemini; admin tetap bisa publish/verify/reject.
2. **Warga Kirim Foto Banjir (Async):** Upload selesai -> UI langsung lanjut tanpa blokir -> backend Gemini mencatat `RELEVANT` + `pending_admin` -> admin melihat rekomendasi & alasan di Dashboard Admin lalu mempublikasikan secara manual.
3. **Warga Kirim Foto Tidak Relevan:** Gemini mencatat `IRRELEVANT` -> laporan tetap `pending_admin` (tidak auto-reject) -> admin meninjau dan menolak manual.
4. **Simulasi Timeout / Kuota Habis / HTTP 429:** Worker melakukan fallback ke `pending_admin` dengan `status = fallback_manual/timeout` -> admin tetap dapat memoderasi.
5. **Race Condition Admin vs AI:** Jika admin sudah memutuskan `published`/`rejected` sebelum AI selesai, `ai_record_recommendation` mengembalikan `save_status = finalized` tanpa menimpa keputusan admin.
6. **PII Redaction & Auth Guard:** Tamu/warga lain tidak bisa memicu pemeriksaan atas laporan orang lain; email/HP/URL tersamarkan sebelum prompt dikirim.
