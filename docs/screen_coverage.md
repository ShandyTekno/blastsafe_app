# BlastSafe 2.0 — Screen Coverage Tracker

**Referensi:** `docs/design_reference/stitch_blastsafe_flood_emergency_app/` (112 folder desain final Google Stitch)  
**Terakhir diperbarui:** Fase 5 (AI Moderation Engine & Admin Moderation)

Status yang digunakan:
- `not_started`: belum diimplementasikan untuk BlastSafe 2.0
- `in_progress`: sedang dikerjakan
- `partial`: UI/alur sebagian tersedia, backend/state/integrasi belum lengkap
- `implemented`: UI + state + integrasi terhubung dan teruji

---

## 1. Autentikasi & Onboarding (15)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 1 | `01_splash_screen` | `features/onboarding/splash_screen.dart` | `implemented` | Splash 2.0 (Navy→Blue) cek onboarding, sesi, role, emailVerified |
| 2 | `02_onboarding_1_kesiapsiagaan` | `features/onboarding/onboarding_screen.dart` | `implemented` | Step 1/4 teruji di `auth_profile_test.dart` (`AUTH-01`) |
| 3 | `03_onboarding_2_pantau_sekitar` | `features/onboarding/onboarding_screen.dart` | `implemented` | Step 2/4 dengan Lewati & akses Tamu |
| 4 | `04_onboarding_3_berbagi_info` | `features/onboarding/onboarding_screen.dart` | `implemented` | Step 3/4 |
| 5 | `05_onboarding_4_bantuan_darurat` | `features/onboarding/onboarding_screen.dart` | `implemented` | Step 4/4 |
| 6 | `06_gerbang_masuk_tamu` | `features/auth/auth_gateway_screen.dart` | `implemented` | Email, Google (honest unavailable), HP, Daftar, Tamu, Darurat (`AUTH-02`) |
| 7 | `07_masuk_email_warga_admin` | `features/auth/email_login_screen.dart` | `implemented` | Satu gerbang login Warga & Admin via Supabase Auth; tanpa selector role (`AUTH-05`) |
| 8 | `08_daftar_akun` | `features/auth/register_screen.dart` | `implemented` | Registrasi warga (nama, username, email, sandi, syarat) |
| 9 | `09_verifikasi_email` | `features/auth/email_verification_screen.dart` | `implemented` | Cooldown resend 60s, cek status, lewati sebagai Tamu (`AUTH-03`) |
| 10 | `10_masuk_nomor_hp` | `features/auth/phone_auth_screens.dart` | `partial` | UI + validasi siap; state unavailable jujur saat SMS OTP provider belum aktif (`AUTH-03`) |
| 11 | `11_verifikasi_otp` | `features/auth/phone_auth_screens.dart` | `partial` | UI + logika siap; menegaskan OTP tidak menggantikan verifikasi email (`AUTH-03`) |
| 12 | `12_lengkapi_profil` | `features/auth/password_recovery_screens.dart` | `implemented` | Nama, username, bio; terhubung ke `AuthController.updateProfile` |
| 13 | `13_lupa_kata_sandi` | `features/auth/password_recovery_screens.dart` | `implemented` | Kirim reset password aman tanpa membocorkan eksistensi email |
| 14 | `14_reset_kata_sandi` | `features/auth/password_recovery_screens.dart` | `implemented` | Update kata sandi baru via Supabase Auth |
| 15 | `15_sheet_login_kontekstual` | `app/router/auth_guard.dart` (`guardCitizenAction`) | `implemented` | Bottom sheet tamu/verifikasi/blokir + simpan pending context (`AUTH-02`, `AUTH-06`) |

## 2. Shell Warga (7)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 16 | `warga_beranda` | `features/home/home_screen.dart` (`HomeScreenV2`) | `implemented` | Header lokasi + dropdown kecamatan, status banjir kecamatan, cuaca BMKG, akses cepat, observasi warga, laporan terkini (`public_core_test.dart`) |
| 17 | `warga_peta_interaktif` | `features/map/map_screen.dart` (`MapScreenV2`) | `implemented` | `flutter_map` pan/zoom, recenter, search, filter chips, legenda, marker shelter/laporan/CCTV |
| 18 | `warga_forum_warga` | `features/forum/forum_screen.dart` (`ForumScreenV2`) | `implemented` | Feed sosial bersih tanpa form di atas feed, filter/search, like/comment/share/bookmark + guest gate (`forum_report_test.dart`) |
| 19 | `warga_darurat_sos` | `features/emergency/emergency_screen.dart` (`EmergencyScreenV2`) | `implemented` | Akses tanpa login & GPS, hero SOS 112, konfirmasi panggilan, bagikan lokasi (`public_core_test.dart`) |
| 20 | `warga_profil` | `features/profile/profile_screen.dart` | `implemented` | Profil Saya 2.0 (statistik nyata, edit, laporan saya, tersimpan, pengaturan, keluar) |
| 21 | `warga_notifikasi` | `features/notifications/notifications_screen.dart` | `not_started` | Legacy v1 aktif (`notifikasi_screen.dart`); dirombak 3 kategori di Fase 7 |
| 22 | `warga_panduan_keselamatan` | `features/guides/guides_screen.dart` (`GuidesScreenV2`) | `implemented` | 3 tahap Sebelum/Saat/Setelah Banjir, akses tanpa login/GPS (`public_core_test.dart`) |

## 3. Beranda: Cuaca, Wilayah, Panduan, Notifikasi (6)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 23 | `b1_detail_cuaca_bmkg` | `features/weather/weather_detail_screen.dart` | `implemented` | Detail BMKG + pemisahan data grid vs laporan warga + pilih kecamatan |
| 24 | `b1_detail_notifikasi` | `features/notifications/notification_center_screen.dart` (`NotificationDetailScreen`) | `implemented` | Detail notifikasi, badge sumber (AI vs Admin), & deep link (`notifications_broadcast_test.dart`) |
| 25 | `b1_detail_status_banjir_kecamatan` | `features/district_status/district_status_detail_screen.dart` | `implemented` | Detail status banjir resmi per kecamatan + rekomendasi keselamatan |
| 26 | `b1_panduan_sebelum_banjir` | `features/guides/guides_screen.dart` | `implemented` | Tab Sebelum Banjir |
| 27 | `b1_panduan_setelah_banjir` | `features/guides/guides_screen.dart` | `implemented` | Tab Setelah Banjir |
| 28 | `b1_pemilihan_lokasi_kecamatan` | `features/home/home_screen.dart` (`_DistrictSelectorSheet`) | `implemented` | Searchable bottom sheet pemilihan kecamatan |

## 4. Peta, Shelter & CCTV (14)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 29 | `b2_cctv_buka_di_browser` | `features/cctv/cctv_screens.dart` (`_BrowserFallbackCard`) | `implemented` | Fallback resmi Buka di Browser (`public_core_test.dart`) |
| 30 | `b2_cctv_layar_penuh` | `features/cctv/cctv_screens.dart` (`CctvFullscreenScreen`) | `implemented` | Fullscreen player untuk stream yang didukung |
| 31 | `b2_cctv_offline_gagal` | `features/cctv/cctv_screens.dart` (`_OfflineCctvCard`) | `implemented` | State offline/error + tombol Coba Lagi & Portal Resmi |
| 32 | `b2_daftar_cctv_publik` | `features/cctv/cctv_screens.dart` (`CctvListScreen`) | `implemented` | Daftar & pencarian CCTV publik + empty state jujur |
| 33 | `b2_daftar_shelter_evakuasi` | `features/shelters/shelter_list_screen.dart` (`ShelterListScreen`) | `implemented` | KPI kanonik + pencarian + filter Semua/Tersedia/Terdekat (`public_core_test.dart`) |
| 34 | `b2_detail_shelter` | `features/shelters/shelter_list_screen.dart` (`ShelterDetailScreen`) | `implemented` | Foto, kapasitas/terisi/sisa, konfirmasi telepon, rute |
| 35 | `b2_detail_tayangan_cctv` | `features/cctv/cctv_screens.dart` (`CctvDetailScreen`) | `implemented` | Player in-app + fallback browser + status jujur |
| 36 | `b2_filter_lapisan_peta` | `features/map/map_screen.dart` (`_openLayerFilterSheet`) | `implemented` | Filter layer Semua, Shelter, 6 kategori laporan, CCTV |
| 37 | `b2_peta_cctv_terpilih` | `features/map/map_screen.dart` (`_showCctvSheet`) | `implemented` | Bottom sheet detail CCTV tanpa reset posisi peta |
| 38 | `b2_peta_cuaca_lama` | `features/map/map_screen.dart` (`_showReportSheet`) | `implemented` | Marker abu & banner "Informasi belum diperbarui" untuk laporan >3 jam |
| 39 | `b2_peta_laporan_banjir` | `features/map/map_screen.dart` (`_showReportSheet`) | `implemented` | Bottom sheet laporan banjir & tombol ke Forum |
| 40 | `b2_peta_laporan_hujan` | `features/map/map_screen.dart` (`_showReportSheet`) | `implemented` | Bottom sheet observasi hujan warga |
| 41 | `b2_peta_shelter_terpilih` | `features/map/map_screen.dart` (`_showShelterSheet`) | `implemented` | Bottom sheet shelter terpilih + Detail & Petunjuk Arah |
| 42 | `b2_rute_evakuasi` | `features/shelters/shelter_list_screen.dart` (`EvacuationRouteScreen`) | `implemented` | Peta tujuan + disclaimer kondisi jalan + Google Maps |

## 5. Forum: Pencarian, Detail, Interaksi (5)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 43 | `forum_detail_postingan` | `features/forum/report_detail_screen.dart` (`ReportDetailScreen`) | `implemented` | Detail + Share + Like + Bookmark + catatan AI vs Admin |
| 44 | `forum_fullscreen_media` | `features/forum/report_detail_screen.dart` (`FullscreenMediaScreen`) | `implemented` | InteractiveViewer foto & AppVideoPlayer |
| 45 | `forum_komentar_balasan` | `features/forum/report_detail_screen.dart` | `implemented` | Komentar & balasan bersarang (`parentId`) |
| 46 | `forum_laporkan_konten` | `features/forum/report_detail_screen.dart` (`showAbuseReportSheet`) | `implemented` | Bottom sheet pelaporan konten |
| 47 | `forum_pencarian_filter` | `features/forum/forum_screen.dart` | `implemented` | Pencarian teks + filter kategori & status |

## 6. Pembuatan Laporan & Kamera (6)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 48 | `laporan_buat_laporan` | `features/report_submission/create_report_screen.dart` | `implemented` | Form terpisah, tanpa galeri (`forum_report_test.dart`) |
| 49 | `laporan_kamera_foto` | `features/report_submission/camera_capture_screen.dart` | `implemented` | Kamera langsung only + safety banner + disabled gallery icon |
| 50 | `laporan_kamera_video` | `features/report_submission/camera_capture_screen.dart` | `implemented` | Mode rekam video kamera langsung |
| 51 | `laporan_konfirmasi_gps` | `features/report_submission/create_report_screen.dart` (`GpsConfirmationScreen`) | `implemented` | Peta pin kejadian + koordinat capture & akurasi terpisah |
| 52 | `laporan_pilih_kategori` | `features/report_submission/create_report_screen.dart` (`_openCategorySheet`) | `implemented` | 6 kategori resmi |
| 53 | `laporan_preview_dokumentasi` | `features/report_submission/camera_capture_screen.dart` (`MediaPreviewScreen`) | `implemented` | Pratinjau & tombol Ambil Ulang |

## 7. Status Upload & Pemeriksaan AI (6)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 54 | `ai_proses_upload` | `features/moderation_status/report_moderation_status_screen.dart` | `implemented` | Progress upload 0–100% + state `uploading` |
| 55 | `ai_proses_pemeriksaan_ai` | `features/moderation_status/report_moderation_status_screen.dart` | `implemented` | State `reviewingAi`; CTA posting terbit hanya aktif jika `published` (`ai_moderation_test.dart`) |
| 56 | `ai_laporan_dipublikasikan` | `features/moderation_status/report_moderation_status_screen.dart` | `implemented` | Badge Lolos Pemeriksaan AI + catatan transparansi |
| 57 | `ai_menunggu_peninjauan` | `features/moderation_status/report_moderation_status_screen.dart` | `implemented` | State privat `pendingAdmin` |
| 58 | `ai_pemeriksaan_ai_tidak_tersedia` | `features/moderation_status/report_moderation_status_screen.dart` | `implemented` | Fail-closed `pendingValidation` + retry / ajukan manual |
| 59 | `ai_laporan_ditolak` | `features/moderation_status/report_moderation_status_screen.dart` | `implemented` | State privat `rejected` + alasan admin + buat laporan baru |

## 8. Darurat & Profil Warga (10)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 60 | `b4_bagikan_lokasi_saat_ini` | `features/emergency/emergency_screen.dart` (`_openShareLocationSheet`) | `implemented` | Bagikan koordinat GPS dengan explicit consent (`share_plus` + salin) |
| 61 | `b4_konfirmasi_panggilan_darurat` | `features/emergency/emergency_screen.dart` (`_confirmCall`) | `implemented` | Bottom sheet konfirmasi sebelum membuka dialer `tel:` |
| 62 | `b4_profil_pengguna_tamu` | `features/profile/profile_screen.dart` (`_GuestProfileView`) | `implemented` | Profil Tamu + CTA Masuk/Daftar/Google/HP + Keuntungan Akun Warga |
| 63 | `b4_edit_profil_pribadi` | `features/profile/profile_sub_screens.dart` (`EditProfileScreen`) | `implemented` | Edit nama, username, bio terhubung ke `AuthController` |
| 64 | `b4_riwayat_laporan_saya` | `features/profile/profile_sub_screens.dart` (`MyReportsScreen`) | `implemented` | Menampilkan semua state milik pengguna (`pendingValidation` hingga `published`) |
| 65 | `b4_laporan_tersimpan` | `features/profile/profile_sub_screens.dart` (`SavedReportsScreen`) | `implemented` | Daftar tersimpan privat terhubung ke `ForumController` |
| 66 | `b4_pengaturan_akun` | `features/profile/settings_screens.dart` (`AccountSettingsScreen`) | `implemented` | Status verifikasi email, ubah sandi, alur jujur hapus akun |
| 67 | `b4_pengaturan_notifikasi` | `features/profile/settings_screens.dart` (`NotificationSettingsScreen`) | `implemented` | Preferensi 3 kategori + radius tetap 5 km tanpa slider (`auth_profile_test.dart`) |
| 68 | `b4_pengaturan_privasi` | `features/profile/settings_screens.dart` (`PrivacySettingsScreen`) | `implemented` | Prinsip privasi + pintasan `openAppSettings()` |
| 69 | `b4_profil_pengguna_lain` | `features/profile/profile_sub_screens.dart` (`PublicUserProfileScreen`) | `implemented` | Hanya data publik, tanpa email/HP/simpanan/follow (`auth_profile_test.dart`) |

## 9. Shell Admin (5)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 70 | `admin_dashboard` | `features/admin/dashboard/admin_dashboard_screen.dart` | `implemented` | Statistik kanonik dari controller, tren 7 hari, pintasan & audit (`admin_management_test.dart`) |
| 71 | `admin_monitoring` | `features/admin/monitoring/admin_monitoring_screen.dart` | `implemented` | Peta monitoring (`flutter_map`) + daftar status per kecamatan |
| 72 | `admin_laporan` | `features/admin/moderation/admin_reports_screen.dart` (`AdminReportsScreen`) | `implemented` | AI Moderation Center + filter antrean manual/terpublikasi/ditolak (`ai_moderation_test.dart`) |
| 73 | `admin_kelola` | `features/admin/management/admin_manage_screen.dart` | `implemented` | Hub Shelter, CCTV, User (+ placeholder Pengumuman Fase 7) |
| 74 | `admin_profil` | `features/admin/settings/admin_profile_screen.dart` | `implemented` | Profil admin & pratinjau tampilan warga (`enterAdminWargaPreview`) |

## 10. Monitoring & Moderasi Admin (10)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 75 | `b5_ai_moderation_center` | `features/admin/moderation/admin_reports_screen.dart` | `implemented` | Ringkasan AI, metrik, dan status AI jujur (`ai_moderation_test.dart`) |
| 76 | `b5_antrean_pemeriksaan_manual` | `features/admin/moderation/admin_reports_screen.dart` | `implemented` | Tab Antrean Manual (`pendingAdmin` & `pendingValidation`) |
| 77 | `b5_daftar_status_banjir_kecamatan` | `features/admin/monitoring/admin_monitoring_screen.dart` | `implemented` | Daftar status banjir kecamatan + pencarian & filter level |
| 78 | `b5_detail_hasil_analisis_ai` | `features/admin/moderation/report_ai_review_detail_screen.dart` | `implemented` | Media, GPS tangkap, skor AI, Publish vs Verify resmi terpisah |
| 79 | `b5_detail_monitoring_kecamatan` | `features/admin/monitoring/admin_monitoring_screen.dart` (`DistrictMonitoringDetailScreen`) | `implemented` | Detail status, jumlah laporan/CCTV terkait, & riwayat perubahan |
| 80 | `b5_form_ubah_status_banjir` | `features/admin/monitoring/admin_monitoring_screen.dart` (`DistrictStatusEditScreen`) | `implemented` | Ubah status Aman/Waspada/Siaga/Bahaya wajib alasan + sinkron ke warga (`admin_management_test.dart`) |
| 81 | `b5_konfirmasi_penolakan_laporan` | `features/admin/moderation/report_ai_review_detail_screen.dart` | `implemented` | Dialog alasan wajib untuk Tolak & Hapus |
| 82 | `b5_konfirmasi_persetujuan_laporan` | `features/admin/moderation/report_ai_review_detail_screen.dart` | `implemented` | Publikasi manual (source=admin) terpisah dari verifikasi resmi |
| 83 | `b5_moderasi_komentar` | `features/admin/moderation/admin_reports_screen.dart` (`CommentModerationScreen`) | `implemented` | Antrean komentar dilaporkan + pertahankan/hapus dengan audit |
| 84 | `b5_riwayat_moderasi` | `features/admin/moderation/admin_reports_screen.dart` (`ModerationHistoryScreen`) | `implemented` | Riwayat tindakan moderasi & audit log |

## 11. CRUD, Pengguna, Notifikasi & Profil Admin (28)

| No | Folder Stitch | Target Route / Component Dart | Status | Catatan Uji |
|---|---|---|---|---|
| 85 | `b6_daftar_shelter` | `features/admin/management/admin_crud_screens.dart` (`AdminShelterListScreen`) | `implemented` | Daftar & pencarian shelter |
| 86 | `b6_detail_shelter_admin` | `features/admin/management/admin_crud_screens.dart` (`AdminShelterDetailScreen`) | `implemented` | Detail shelter + Edit & Hapus |
| 87 | `b6_form_tambah_shelter` | `features/admin/management/admin_crud_screens.dart` (`AdminShelterFormScreen`) | `implemented` | Parity dengan edit + picker koordinat peta |
| 88 | `b6_form_edit_shelter` | `features/admin/management/admin_crud_screens.dart` (`AdminShelterFormScreen`) | `implemented` | Parity dengan tambah + validasi okupansi/kapasitas |
| 89 | `b6_konfirmasi_hapus_shelter` | `features/admin/management/admin_crud_screens.dart` (`AdminShelterDetailScreen`) | `implemented` | Blokir penghapusan jika `currentOccupancy > 0` (`admin_management_test.dart`) |
| 90 | `b6_daftar_cctv` | `features/admin/management/admin_crud_screens.dart` (`AdminCctvListScreen`) | `implemented` | Daftar CCTV & status kesehatan stream |
| 91 | `b6_detail_cctv_admin` | `features/admin/management/admin_crud_screens.dart` (`AdminCctvDetailScreen`) | `implemented` | Detail CCTV + tombol Tes Koneksi Aktual |
| 92 | `b6_form_tambah_cctv` | `features/admin/management/admin_crud_screens.dart` (`AdminCctvFormScreen`) | `implemented` | Parity dengan edit + picker koordinat peta |
| 93 | `b6_form_edit_cctv` | `features/admin/management/admin_crud_screens.dart` (`AdminCctvFormScreen`) | `implemented` | Parity dengan tambah + validasi URL |
| 94 | `b6_preview_tes_koneksi_cctv` | `features/admin/management/admin_crud_screens.dart` (`AdminCctvDetailScreen`) | `implemented` | Tes koneksi HTTP aktual tanpa memalsukan LIVE (`admin_management_test.dart`) |
| 95 | `b6_konfirmasi_hapus_cctv` | `features/admin/management/admin_crud_screens.dart` (`AdminCctvDetailScreen`) | `implemented` | Dialog konfirmasi penghapusan |
| 96 | `b6_manajemen_pengguna` | `features/admin/management/admin_crud_screens.dart` (`AdminUserListScreen`) | `implemented` | Pencarian & filter status aktif/diblokir |
| 97 | `b6_detail_pengguna` | `features/admin/management/admin_crud_screens.dart` (`AdminUserDetailScreen`) | `implemented` | Status verifikasi email & status akun |
| 98 | `b6_riwayat_laporan_pengguna` | `features/admin/management/admin_crud_screens.dart` (`AdminUserDetailScreen`) | `implemented` | Riwayat laporan pengguna terkait |
| 99 | `b6_konfirmasi_blokir_akun` | `features/admin/management/admin_crud_screens.dart` (`AdminUserDetailScreen`) | `implemented` | Dialog wajib alasan + audit (`admin_management_test.dart`) |
| 100 | `b6_konfirmasi_buka_blokir_akun` | `features/admin/management/admin_crud_screens.dart` (`AdminUserDetailScreen`) | `implemented` | Dialog wajib alasan + audit |
| 101 | `b6_pusat_pengelolaan_notifikasi` | `features/admin/broadcasts/admin_broadcast_screens.dart` (`AdminBroadcastHubScreen`) | `implemented` | Hub pengumuman + banner status FCM jujur (`notifications_broadcast_test.dart`) |
| 102 | `b6_form_kirim_notifikasi` | `features/admin/broadcasts/admin_broadcast_screens.dart` (`AdminBroadcastFormScreen`) | `implemented` | Judul, isi, kategori, prioritas, & target audiens |
| 103 | `b6_pemilihan_target_notifikasi` | `features/admin/broadcasts/admin_broadcast_screens.dart` (`AdminBroadcastFormScreen`) | `implemented` | Pilihan Semua Pengguna / Kecamatan Tertentu |
| 104 | `b6_pemilihan_kecamatan` | `features/admin/broadcasts/admin_broadcast_screens.dart` (`_DistrictMultiSelectSheet`) | `implemented` | Multi-select kecamatan dengan pencarian |
| 105 | `b6_preview_notifikasi` | `features/admin/broadcasts/admin_broadcast_screens.dart` (`AdminBroadcastPreviewScreen`) | `implemented` | Mode pratinjau tidak memicu pengiriman |
| 106 | `b6_konfirmasi_pengiriman` | `features/admin/broadcasts/admin_broadcast_screens.dart` (`AdminBroadcastPreviewScreen`) | `implemented` | Dialog konfirmasi + idempotencyKey cegah double-send |
| 107 | `b6_riwayat_notifikasi` | `features/admin/broadcasts/admin_broadcast_screens.dart` (`AdminBroadcastHubScreen`) | `implemented` | Riwayat pengiriman & status delivery jujur |
| 108 | `b6_detail_notifikasi_admin` | `features/admin/broadcasts/admin_broadcast_screens.dart` (`AdminBroadcastDetailScreen`) | `implemented` | Detail pengiriman, target, & status FCM |
| 109 | `b6_edit_profil_admin` | `features/admin/settings/admin_profile_screen.dart` (`AdminEditProfileScreen`) | `implemented` | Edit nama tampilan & username admin |
| 110 | `b6_ubah_kata_sandi_admin` | `features/admin/settings/admin_profile_screen.dart` (`AdminChangePasswordScreen`) | `implemented` | Ubah kata sandi via `AuthController` |
| 111 | `b6_pengaturan_keamanan_admin` | `features/admin/settings/admin_profile_screen.dart` (`AdminSecuritySettingsScreen`) | `implemented` | Status MFA/2FA jujur (`Belum Dikonfigurasi`) (`admin_management_test.dart`) |
| 112 | `b6_riwayat_aktivitas_admin` | `features/admin/settings/admin_profile_screen.dart` (`AdminActivityHistoryScreen`) | `implemented` | Gabungan audit log manajemen & riwayat moderasi |
