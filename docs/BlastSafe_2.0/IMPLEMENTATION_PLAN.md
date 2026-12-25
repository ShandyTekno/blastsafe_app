# BlastSafe 2.0 — Implementation Plan

**Referensi final:** `stitch_blastsafe_flood_emergency_app(9).zip` (112 layar).

**Target:** meng-upgrade aplikasi Flutter BlastSafe yang sudah ada, bukan membuat mockup/website atau proyek baru yang terpisah. Zip desain final adalah referensi UI. Semua fitur harus benar-benar terhubung dan diuji bertahap.  
**Pendamping:** DESIGN_SYSTEM.md, APP_REQUIREMENTS.md, USER_FLOW.md.  
**Status stack:** Flutter diketahui dari aplikasi lama. Isi repo, backend, skema, kredensial, SDK dan deployment aktual belum tersedia dalam brief ini. Pilihan teknis di bawah adalah rekomendasi dan kontrak konseptual, bukan instruksi mengganti teknologi yang telah dipakai.

## 1. Urutan sumber kebenaran

1. Keputusan fitur pada APP_REQUIREMENTS.md dan USER_FLOW.md untuk aturan perilaku.
2. DESIGN_SYSTEM.md dan screenshot HTML final untuk identitas visual, komponen dan layout.
3. Kode proyek lama untuk stack, data yang sudah berjalan, business logic dan integrasi yang dapat dipertahankan.
4. Jika konflik, jangan diam-diam menebak; catat dan selesaikan sesuai keputusan fitur (mis. UI contoh memperlihatkan 2 angka shelter berbeda, source data canonical yang menang).

## 2. Tahap 0 — Audit, backup, inventaris

- Buka root repo BlastSafe; baca README, pubspec.yaml, lockfile, lib/, assets/, platform Android/iOS, backend/migrations, config/env example, auth, services, state management, router dan tes existing. Identifikasi Flutter/Dart/SDK yang dipakai serta dependensi/permissions. Jangan meminta pengguna mengirim credentials di chat.
- Jalankan baseline yang tersedia: flutter pub get, flutter analyze, flutter test, flutter run/build sesuai environment, catat error sebelum perubahan. Bila perangkat/toolchain tidak tersedia, laporkan perintah dan blocker.
- Buat branch/checkpoint (jika Git), backup kode/data dan rencana rollback yang dapat dipulihkan. Jangan reset database/drop tabel/hapus akun atau menimpa data produksi. Tidak melakukan deployment/siaran push nyata tanpa persetujuan.
- Ekstrak ZIP desain di folder docs/design_reference/ atau direktori referensi di luar lib; jangan masukkan HTML/Tailwind dan puluhan MB screenshot ke bundle aplikasi. Cocokkan 112 folder desain dengan screen map; implementasikan browser fallback CCTV yang sudah termasuk ekspor final (9).
- Petakan aplikasi lama ke baru: fitur/data yang dipertahankan (cuaca, shelter, kontak, panduan, laporan, admin, notifikasi), yang di-refactor, route baru, migrasi user/role dan report. Identifikasi password/admin lama: jangan copy kredensial plaintext; migrasikan auth secara aman sesuai provider.
- Output sebelum coding besar: ringkasan arsitektur existing, gap matrix old→new, keputusan yang perlu user, daftar risiko, rencana bertahap. Jika backend/SDK existing dapat memenuhi kebutuhan, reuse.

## 3. Arsitektur aplikasi (contoh struktur; sesuaikan proyek)

```text
lib/
  main.dart
  app/
    app.dart
    router/
    theme/
    configuration/
  core/
    errors/
    network/
    security/
    utils/
    widgets/
    services/            # permission, location, notification, media abstractions
  features/
    auth/
    onboarding/
    home/
    weather/
    district_status/
    map/
    shelters/
    cctv/
    forum/
    report_submission/
    moderation_status/
    emergency/
    guides/
    notifications/
    profile/
    admin/
      dashboard/
      monitoring/
      moderation/
      shelters/
      cctv/
      users/
      broadcasts/
      settings/
  data/                  # bila shared; repository / datasource / models
test/
integration_test/
assets/                  # logo, icon, font, aset sah yang memang dipakai
docs/
  design_reference/
  screen_coverage.md
  setup.md
  migration.md
```

Pisahkan presentation, domain/state dan data layer per fitur, atau ikuti pola existing yang jelas. Satu repository/data source authoritative untuk status kecamatan, report, shelter, CCTV. State management existing yang sehat lebih diutamakan; jangan sekaligus migrasi framework tanpa alasan. Gunakan typed models/enums, route guards, dependency injection yang sesuai, shared theme/widgets, error/result handling, cancellation lifecycle. Deep link ID dengan authorization server, tab navigation terpisah dari scroll. Jaga konvensi penamaan repo lama bila bermanfaat.

## 4. Backend dan model data konseptual

Audit dulu database existing. Jika sudah memakai layanan backend, perluas dengan schema/migration yang aman; jangan otomatis memilih layanan baru atau membuat database kedua. Jika backend belum mendukung fitur, ajukan pilihan (managed auth + DB/storage/jobs/push versus API server sendiri) berdasar kemampuan, biaya, quota dan kebutuhan. Berikut entitas/kontrak minimum; nama bisa disesuaikan.

| Entitas | Field inti / relasi |
|---|---|
| auth identity/provider | ID provider, verified email/phone claims, session/revoke; password dikelola provider, bukan tabel aplikasi |
| profiles | id/user_id, display_name, unique username, avatar, bio, domicile_district_id, timestamps, account status |
| role/permission | user_id, role citizen/admin, scopes bila perlu, status; hanya server/otoritas dapat grant |
| districts | ID stabil, nama, city, kode sumber/geometry jika tersedia dari sumber sah |
| district_status | district_id, level, note, updated_by, updated_at, source |
| district_status_history | previous/new level, alasan, actor, timestamp |
| shelters | id, district_id, nama, alamat, lat/lng, building_photo, capacity, occupancy, operational_status, fasilitas, contact, description, updated_at |
| cctv | id, district_id, nama/alamat/deskripsi, lat/lng, stream_url (public/approved), official_url, provider, stream_type, active, checked_at, health_status |
| reports | id, author_id, category, text, district_id, public incident lat/lng, captured_at, published_at, publication_state/source, verification state + verified_by/at, updated_at |
| report_capture_metadata | report_id, capture lat/lng/accuracy, provenance, timestamps, adjusted_pin flag; private, minimal yang dibutuhkan |
| report_media | report_id, kind, object key, thumbnail, mime, size, checksum, capture provenance, processing state; private until allowed |
| ai_jobs/assessments | report_id, unique job/idempotency, outcome, structured reason codes, model/policy version, attempts, processing timestamps |
| moderation_actions | target, actor, action, reason, evidence ref jika perlu, before/after, timestamp, request_id |
| likes/bookmarks | user_id, report_id, unique pair, created_at; bookmarks private |
| comments | id, report_id, author_id, parent_id, body, status, timestamps; limit depth sesuai kebijakan |
| abuse_reports | reporter, target type/id, reason, state, reviewer |
| notifications | id, type, title/body, safe target ref, priority, created_at, visibility/scope |
| notification_recipients/read state | notification_id, user_id/device if opted-in, delivered/read status & timestamps |
| broadcasts | admin_id, content, category, priority, target scope/district IDs, idempotency, delivery status |
| device subscriptions/preferences | user/device key, protected push token, permission/preference, optional district/opt-in location + freshness |
| admin audit | actor, action, target, before/after (minimal/redacted), request_id, timestamp |
| weather cache | provider/location key, issued/valid/fetched times, fields from provider, freshness; bisa cache bukan DB permanen |

### Integritas data

- Foreign keys/constraints sesuai DB, unique username case-insensitive dan like/bookmark pairs, capacity >= 0, 0 <= occupancy <= capacity, lat [-90,90], lng [-180,180], valid enum, UTC timestamps. Index district/status/time, geo index bila DB mendukung, compound lookup notifications.
- Status dan sisa shelter dihitung konsisten; status manual nonaktif terpisah dari okupansi; threshold hampir penuh butuh kebijakan/config, bukan hardcode beda halaman.
- Publication state/source/verification mengikuti APP_REQUIREMENTS.md. Query publik hanya published + not removed; private metadata/media akses owner/admin berizin. Public projection sengaja mengecualikan email/HP/GPS pribadi, token, bukti internal dan hasil AI sensitif.
- AI/admin update report secara atomik/idempotent; retry job tidak menciptakan post baru. Bila perlu outbox/event di transaksi yang sama untuk push/cache invalidation. Verifikasi resmi hanya admin setelah bukti; review AI tidak berhak memberi status wilayah.
- Semua aggregate dashboard dihitung dari sumber canonical dan definisi yang jelas (verified subset published, AI/manual terpisah; hindari double-count).
- Migrasi laporan lama: pertahankan ID/konten/history jika kompatibel; terbit/verified hanya bila data legacy benar-benar mendukung status tersebut. Laporan lama tanpa provenance jangan dilabeli kamera-only atau lolos AI secara palsu. Simpan legacy source sesuai kebijakan, review bila meragukan. Migrasikan user/role dan media dengan backup/staging; rollback teruji.

## 5. Kontrak service/API (contoh semantik, bukan endpoint wajib)

Jika proyek memakai SDK database/RPC langsung, implementasikan semantik yang setara dengan policies/functions server. Jangan expose service role, admin key, AI API token, atau API manajemen ke Flutter.

| Domain | Operasi |
|---|---|
| Auth | register/login/provider sign-in/OTP, verify/resend, recovery, current session/role, link identity, revoke/logout |
| Public | list/status district, weather query, guides/emergency config, shelters/CCTV read + search/detail, public reports/feed/geo query, public comments |
| Warga | profile read/update, public peer profile setelah gate, create draft/report, obtain scoped media upload, complete upload, own report status/list; retry validation; like/unlike, bookmark/unbookmark, comment/reply, abuse flag |
| Admin | status district update/history; add/edit/disable shelter & CCTV, controlled delete; CCTV probe; reports queue/AI result/publish/verify/reject/remove, user status/block/unblock, comment moderation, audit |
| Push | register/unregister device opt-in, update permitted location/freshness, preferences, broadcasts preview/send/history, notifications list/read |

Requirements:
- Token role/ownership/verified email checked server; input validation dan error codes terstruktur, pagination, stable IDs, idempotency keys untuk upload/job/publish/broadcast/interaction, concurrency protection, retries dengan backoff.
- Signed/private upload scoped per account/report; scan/validate type/size/checksum/meta; public read only ketika publication state mengizinkan. Sanitasi content (plain text), jangan render HTML pengguna sembarang.
- Proses background AI, CCTV health checks dan push bukan di UI thread. Untuk realtime gunakan backend existing jika memungkinkan; jika tidak, refresh/cache invalidation/polling ringan. Jangan klaim realtime yang tidak diterapkan.

## 6. Integrasi eksternal dan perangkat

| Integrasi | Tujuan dan kewajiban |
|---|---|
| Auth email/Google/OTP | Reuse provider; konfigurasi redirect, OAuth client dan nomor sesuai platform, email template dan verify flow; OTP bukan email verification. Perlu konfirmasi quota/biaya. |
| BMKG | Data resmi cuaca sesuai area, mapping kode wilayah yang valid, parser sesuai schema aktual, timeout/cache/backoff, issued/valid time, missing fields. Periksa dokumentasi resmi yang berlaku ketika implementasi. Jangan hardcode URL tebakan. |
| Maps/GPS/routing | Reuse map SDK yang cocok; peta pan/zoom, lat/lng, layer markers, district mapping, coordinate picker, permission dan recenter; attribution/licensing/key restrictions. Jangan membuat klaim rute pasti aman. |
| Kamera & storage | Capture foto/video native only, orientasi/preview/retake, permission, temporary secure file/cleanup, upload progress, metadata, retry/idempotency, ukuran/kompresi sesuai konfigurasi. |
| AI moderation | Model vision/text (video sesuai kebutuhan), server-only key, queue, structured output, policy/version, timeout/validation/fallback admin, eval dataset, observability. |
| CCTV | Public authorized URLs supplied by owner, native player based on format, fullscreen, source/status, retry, browser fallback. No private stream circumvention. |
| Notifikasi | Provider existing atau yang disetujui; push opt-in, local inbox, background/deep links, delivery state, geo filtering 5 km, admin broadcasts. |
| Telepon/share | Native confirmation → dialer, location share sheet, report share link. Verify numbers & coverage with official authority before production. |

Gunakan adapter antarmuka agar dev/test bisa mock tanpa mengganti produksi. Data demo dan production benar-benar dibedakan. Konfigurasi melalui environment/secret manager atau platform setup; file example tanpa secret, .gitignore sesuai stack. Jangan memilih model/API baru berbayar atau menambah SDK yang mengubah lisensi/biaya secara diam-diam.

## 7. Tahapan implementasi bertahap

Setiap tahap menghasilkan kode yang dapat dijalankan, catatan perubahan, hasil tes nyata, daftar blocker dan screen coverage. Jangan klaim 112 screen selesai jika hanya mockup.

| Fase | Pekerjaan | Exit criteria |
|---|---|---|
| 0. Audit | audit repo, baseline, backup, gap matrix, configuration needs | kode/data lama aman; rencana dan keputusan stack jelas |
| 1. Foundation | theme final, component library, shells, routing/guards, error/empty/loading, models/repos skeleton dan migrations dev | app boot, semua tab root dapat dibuka, safe area dan auth guard beta |
| 2. Auth & profile | splash/onboarding, guest, email, google, OTP, verify, recovery, role dispatch, profile & settings | guest membaca tanpa login, verified citizen action, admin role server; unverified/blocked denied |
| 3. Public core | Home status/weather/location, panduan, Darurat, notifications public shell, real map, shelters/CCTV list/detail/markers, browser fallback, data source | public flows dapat digunakan tanpa login; live/cached/error source jujur |
| 4. Forum & report | feed/detail/profile lain, filter, like/comment/share/bookmark, camera/GPS form, upload media, owner history | private upload + progres, no gallery, retry; public-only feed dan interaction guard |
| 5. AI & moderation | worker, state machine/job retries, admin queue/review, publish/verify/reject/remove, abuse/comment/user controls | fail-closed, pass auto publish, manual review privat, official verify separate, audit |
| 6. Admin management | dashboard aggregates, district monitoring & update, CRUD shelter/CCTV (add/edit parity), user details, account settings/audit | admin actions update canonical public data; role security, destructive confirms |
| 7. Notifications | admin broadcasts form/target/preview/send/history, geo nearby, social/moderation, preferences/deep links | radius fixed 5 km; no pending report public push; delivery state + dedupe |
| 8. QA/release candidate | visual parity, integration/security tests, real device camera/GPS/auth/push/video, migration/staging, review contacts/sources | acceptance cases pass, blockers disclosed, no fake production data, release decision user |

Fase dapat paralel secara teknis selama dependency tetap dipenuhi (mis. admin district CRUD dasar dibutuhkan saat public core). Hindari perubahan arsitektur masif sekali jalan; commit/checkpoint per fase. Perbaiki error yang diperkenalkan sebelum lanjut ke fase lain. Bila perlu tahan fitur integrasi dalam state unavailable yang asli, bukan dummy sukses.

## 8. Rancangan pemeriksaan AI (detail)

```text
client capture (authenticated, verified citizen)
 → create report ID + upload authorization
 → upload media/object privat
 → server finalize + validate all required data
 → create unique AI job
 → moderation evaluation (media + description + category + metadata + policy)
 → validate structured result and policy criteria
      pass → atomic publish(source=ai, unverified)
      uncertain/unsafe/mismatch → pending_admin
      timeout/error/invalid → pending_validation (retry same job / manual)
 → invalidate/update public views ONLY if published
 → notification author; nearby event ONLY if public
 → optional admin official verification with evidence, or removal with audit
```

- Model AI belum dipilih; evaluasi data contoh representatif dan kasus mismatch/ambiguous, false negative/positive, gambar buram, media unrelated, duplikasi. Hasil bukan bukti lokasi/keaslian. Kriteria pass conservative, threshold ditetapkan lewat pengujian dan kebijakan, jangan invent persentase akurasi/confidence.
- Jangan mengirim lebih banyak PII dibanding yang dibutuhkan ke provider eksternal; redaksi yang relevan dan perjanjian/kebijakan pemrosesan. User media/text adalah input tidak tepercaya; tidak boleh mengubah instruksi evaluator. Output wajib diparse dan diverifikasi.
- Kamera-only adalah kontrol UX + provenance; tidak kebal terhadap client yang dimodifikasi. Pertimbangkan timestamp/nonce, integrity checks dan anti-spam sesuai kemampuan yang nyata, tanpa mengklaim jaminan anti-scam.
- Review state tidak terbit sampai decision. Jika AI pass tetapi state sudah diputus admin/removed, job lambat tidak boleh publish ulang. Atomic compare state/version dan audit. Admin tidak otomatis memverifikasi laporan yang disetujui.
- Jika layanan AI belum dipasang, feature flag honest "Menunggu Validasi"/manual, jangan auto pass demo di produksi.

## 9. Acceptance tests minimum

Jalankan unit/service, widget, integration/end-to-end dan uji perangkat asli bila tersedia. Catat PASS/FAIL/SKIPPED dengan alasan nyata. Daftar berikut minimal, bukan batas pengujian.

| ID | Skenario | Expected |
|---|---|---|
| AUTH-01 | Fresh install/onboarding skip → tamu | Home/Peta/Forum/Darurat/Panduan dapat dibuka. |
| AUTH-02 | Guest buka profil lain atau like/comment/save/new report | Login gate, cancel kembali, login verified melanjutkan konteks. |
| AUTH-03 | Registrasi email belum verified, OTP HP tanpa email verified | Tidak dapat kirim/interaksi; baca publik tetap. |
| AUTH-04 | OAuth provider valid + email verified / unverified | Sesuai persyaratan, profile completion bila diperlukan. |
| AUTH-05 | Warga akses admin API/route/deep link atau ubah role sendiri | Denied server; tidak ada kebocoran. |
| AUTH-06 | Akun diblokir/sesi admin revoked | Aksi restricted ditolak, cache privat dibersihkan, bantuan publik tersedia. |
| HOME-01 | GPS izin/denied/manual dropdown | Cuaca/status area aktif benar; opsi manual; tidak fake Aman/suhu. |
| MAP-01 | Pilih shelter/laporan/CCTV dan filter | Marker tepat koordinat, sheet/detail, back preserve viewport. |
| MAP-02 | Laporan lama; pending/removed reports | Lama tetap ditandai; yang privat tidak tampil. |
| CCTV-01 | Stream playable, offline, unsupported | In-app sesuai format, error/retry, browser fallback resmi. |
| CCTV-02 | Screenshot demo/timestamp cache | Tidak mengaku LIVE. |
| FORUM-01 | Feed, search/filter, detail, media fullscreen & share | Data publik, aksi konsisten dan route valid. |
| FORUM-02 | Like toggle dua kali / retry | Tidak ada duplicate; count benar; bookmark private. |
| FORUM-03 | Guest/private API request | Private profile records, drafts, rejected, media dan simpanan tidak bocor. |
| REPORT-01 | Camera foto/video, preview, retake | Tidak ada gallery/import; permission error jelas. |
| REPORT-02 | GPS gagal/ditolak atau form/media belum lengkap | Tidak dapat kirim dengan koordinat palsu/required kosong. |
| REPORT-03 | Upload belum 100% / retry / app ditutup | Belum AI; ID sama; status recoverable; tidak duplicate. |
| AI-01 | Pass policy | Publik segera setelah AI pass; badge AI, belum resmi. |
| AI-02 | Mismatch, uncertain, violation / outage | Privat; manual review/retry; tidak ada marker atau notif sekitar. |
| AI-03 | Admin publish manual tanpa verifikasi | Publik dengan label sumber admin; belum verified. |
| AI-04 | Verify bukti oleh admin | Badge verified; actor/evidence/timestamp/audit ada. |
| AI-05 | Admin reject/remove / race dengan worker | Tidak publish ulang; tidak ada konten pada query publik. |
| ADM-01 | Update district status berizin dengan alasan | Semua UI melihat data sama, histori ada; AI tidak dapat menulis status. |
| ADM-02 | Tambah/edit shelter, occupancy invalid | Form parity, koordinat/photo, validasi, count benar. |
| ADM-03 | Hapus shelter masih ditempati | Warning + mekanisme aman sesuai kebijakan; tidak menghapus tanpa kontrol. |
| ADM-04 | Tambah/edit CCTV type/URL/status, uji/hapus | Data canonical, hasil tes aktual, URL validation. |
| ADM-05 | Moderasi komentar/blokir/unblock | Hanya admin, alasan/audit, action sesuai status. |
| NOTIF-01 | Broadcast preview vs confirm; all vs districts | Preview tidak kirim; target benar; retry tidak duplicate. |
| NOTIF-02 | Public kejadian pada 4.9, 5.0, 5.1 km | <=5 km eligible; >5 km tidak; tidak pakai lokasi dropdown. |
| NOTIF-03 | GPS denied/stale / private report / social | No fake proximity; no private event public push; recipients benar. |
| SOS-01 | Guest, GPS off, jaringan terbatas | Panduan/kontak tetap dapat diakses; dialer confirm; no auto dispatch. |
| SOS-02 | Share GPS dengan consent | Akurasi/waktu jelas; tidak share tanpa tindakan pengguna. |
| UI-01 | 360/390/430 dp, tablet bila didukung, keyboard/text scale | Tidak overflow, clipping, scrolling nav atau CTA tertutup. |
| UI-02 | Bandingkan screen.png dan UI aktual | Theme, komposisi, states konsisten; deteksi route/badge/CTA hilang. |
| DATA-01 | Shelter, CCTV, report, district di semua screens | Angka/status identik berdasarkan sumber canonical. |
| SEC-01 | Upload berbahaya, ID tebak, unauthorized mutation, rate abuse | Validasi, akses ditolak, data private aman. |
| MIG-01 | Staging migration dan rollback sesuai prosedur | Data existing tidak hilang, legacy status/provenance jujur. |

## 10. Checklist menjelang produksi & deliverables

- Build/analyze/test Flutter dengan toolchain aktual dan perangkat, periksa deps/performance dan release config. Tidak menyembunyikan error; bedakan unavailable build karena environment.
- Validasi keamanan backend policies/token/role, secret scan, signed storage, user privacy, audit, rate limits; CCTV URL control dan provider rights; backup/rollback.
- Verifikasi sumber cuaca, daftar wilayah, nomor kontak darurat/coverage/jam, rute, shelter dan CCTV riil; isi informasi resmi perlu persetujuan/validasi pihak berwenang. Data desain tidak boleh menjadi fakta produksi.
- Dokumentasikan env sample, setup auth/provider, migrations, config maps/AI/push, cara menjalankan, test, demo vs production dan known limitations. Laporkan estimasi biaya/kuota dan ketergantungan yang belum diputus sebelum mengunci provider.
- Buat `docs/screen_coverage.md`: setiap folder ZIP → Dart route/component/state → status implemented/partial/not started → catatan hasil uji visual. Coverage mencakup fallback CCTV yang tersedia dan state yang tidak ada di Stitch.
- Buat ringkasan perubahan tahap demi tahap, screenshot app aktual jika memungkinkan, daftar file utama, daftar test/commands dan hasil, TODO terurut prioritas, keputusan yang membutuhkan user.
- Harus meminta persetujuan sebelum perubahan irreversibel, deploy produksi, migrasi destruktif, memilih layanan berbayar/menambah biaya, atau perubahan fitur yang tidak disepakati.

## 11. Keputusan yang masih terbuka (jangan disamarkan seolah sudah disetujui)

- Stack backend/auth/storage/push, arsitektur Flutter existing dan biaya provider; pilih setelah audit, bukan dari desain.
- Sumber resmi URL CCTV Bandar Lampung, map/routing SDK, kode/geometry kecamatan, API cuaca BMKG dan kontak darurat aktual.
- Model/layanan AI, threshold/policy, evaluasi akurasi, penyimpanan bukti dan SLA manual review.
- Batas ukuran/deskripsi/media/durasi video, kategori intensitas, refresh/caching, ambang cuaca stale (mockup >3 jam), definisi hampir penuh dan stale lokasi pengguna.
- Radius notifikasi tetap 5 km sudah terkunci; audience broadcast all/kecamatan sudah terkunci; detail pemilihan kecamatan saat GPS tidak tersedia dan push guest perlu validasi.
- Retensi media/audit/location/akun, kebijakan privasi, penghapusan, pengelolaan konten lama dan perizinan instansi.
- Keputusan semua langkah di luar scope yang berpengaruh pada biaya, legal, privasi atau safety harus didiskusikan dengan pemilik aplikasi.
