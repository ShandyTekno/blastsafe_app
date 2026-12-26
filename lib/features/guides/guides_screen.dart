// lib/features/guides/guides_screen.dart
// Implementasi warga_panduan_keselamatan, b1_panduan_sebelum_banjir,
// dan b1_panduan_setelah_banjir (tersedia tanpa login & tanpa GPS).

import 'package:flutter/material.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_form_field.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/blast_design_widgets.dart';
import '../shelters/shelter_list_screen.dart';

class GuidesScreenV2 extends StatefulWidget {
  final int initialTab;
  const GuidesScreenV2({super.key, this.initialTab = 0});

  @override
  State<GuidesScreenV2> createState() => _GuidesScreenV2State();
}

class _GuidesScreenV2State extends State<GuidesScreenV2> {
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 2);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasOf(context),
      appBar: BlastAppBar(
        title: 'Panduan Banjir',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.siagaSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Tahap ${_tabIndex + 1} dari 3',
                  style: AppTypography.labelM.copyWith(
                    color: AppColors.siagaText,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtleOf(context),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.hairlineOf(context)),
              ),
              child: Row(
                children: [
                  _SegmentButton(
                    label: 'Sebelum',
                    selected: _tabIndex == 0,
                    activeColor: AppColors.primaryOf(context),
                    onTap: () => setState(() => _tabIndex = 0),
                  ),
                  _SegmentButton(
                    label: 'Saat Banjir',
                    selected: _tabIndex == 1,
                    activeColor: AppColors.statusSiaga,
                    onTap: () => setState(() => _tabIndex = 1),
                  ),
                  _SegmentButton(
                    label: 'Setelah',
                    selected: _tabIndex == 2,
                    activeColor: AppColors.statusAman,
                    onTap: () => setState(() => _tabIndex = 2),
                  ),
                ],
              ),
            ),
          ),
          const BlastHairlineDivider(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_tabIndex == 0) ..._buildBeforeFlood(context),
                if (_tabIndex == 1) ..._buildDuringFlood(context),
                if (_tabIndex == 2) ..._buildAfterFlood(context),
                const SizedBox(height: 16),
                BlastPrimaryButton(
                  label: 'Akses Shelter Terdekat',
                  icon: Icons.location_on_outlined,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ShelterListScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                BlastDestructiveButton(
                  label: 'Hubungi Kontak Darurat',
                  icon: Icons.phone_outlined,
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.wargaDarurat),
                ),
                const SizedBox(height: 14),
                Text(
                  'Catatan: Materi panduan disiapkan sebagai acuan keselamatan umum dan tetap perlu disesuaikan dengan arahan petugas BPBD setempat.',
                  style: AppTypography.bodyS.copyWith(
                    color: AppColors.textSecondaryOf(context),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildBeforeFlood(BuildContext context) {
    return [
      _StageBanner(
        icon: Icons.backpack_outlined,
        title: 'Kesiapsiagaan Sebelum Banjir',
        description:
            'Lakukan persiapan ini saat kondisi masih aman agar keluarga lebih siap jika ketinggian air meningkat.',
        bgColor: AppColors.infoSoft,
        accentColor: AppColors.infoText,
      ),
      const SizedBox(height: 16),
      const _GuideStepCard(
        step: 1,
        accent: AppColors.primary,
        title: 'Siapkan Tas Siaga Darurat',
        description:
            'Kemas dokumen penting (KTP, KK, ijazah) dalam plastik kedap air, obat-obatan pribadi, senter, baterai cadangan, air minum, dan pakaian ganti.',
      ),
      const _GuideStepCard(
        step: 2,
        accent: AppColors.primary,
        title: 'Kenali Titik Evakuasi & Shelter',
        description:
            'Catat lokasi shelter terdekat dan jalur dataran tinggi di sekitar tempat tinggal Anda.',
      ),
      const _GuideStepCard(
        step: 3,
        accent: AppColors.primary,
        title: 'Simpan Nomor Darurat & Daya Ponsel',
        description:
            'Pastikan daya ponsel dan powerbank selalu terisi saat curah hujan tinggi berlangsung.',
      ),
    ];
  }

  List<Widget> _buildDuringFlood(BuildContext context) {
    return [
      _StageBanner(
        icon: Icons.warning_amber_rounded,
        title: 'Keselamatan Saat Banjir',
        description:
            'Utamakan keselamatan jiwa. Segera evakuasi ke tempat tinggi dan jangan memaksakan diri merekam area berbahaya.',
        bgColor: AppColors.siagaSoft,
        accentColor: AppColors.siagaText,
      ),
      const SizedBox(height: 16),
      const _GuideStepCard(
        step: 1,
        accent: AppColors.statusSiaga,
        title: 'Matikan Listrik & Lepas Regulator Gas',
        description:
            'Turunkan saklar utama MCB meteran listrik dan cabut regulator gas sebelum air masuk rumah untuk mencegah korsleting atau sengatan listrik.',
      ),
      const _GuideStepCard(
        step: 2,
        accent: AppColors.statusSiaga,
        title: 'Prioritaskan Anak, Lansia & Kelompok Rentan',
        description:
            'Dampingi anak-anak, lansia, ibu hamil, serta penyandang disabilitas terlebih dahulu menuju lantai atas atau shelter terdekat.',
      ),
      const _GuideStepCard(
        step: 3,
        accent: AppColors.statusSiaga,
        title: 'Evakuasi dengan Aman',
        description:
            'Bawa tas siaga darurat dan ikuti arahan petugas BPBD. Jangan masuk ke area tergenang hanya untuk mengambil foto laporan.',
      ),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.bahayaSoft,
          borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
          border: Border.all(color: AppColors.statusBahaya.withOpacity(0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.gpp_bad_outlined,
                  color: AppColors.bahayaText,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'Hindari Bahaya Berikut',
                  style: AppTypography.titleS.copyWith(
                    color: AppColors.bahayaText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '• Jangan berjalan kaki atau menerobos genangan berarus deras dengan kendaraan.\n'
              '• Jangan menyentuh kabel, tiang listrik, atau peralatan elektronik saat tubuh basah.\n'
              '• Jangan mendekati gorong-gorong terbuka atau bantaran sungai yang meluap.',
              style: AppTypography.bodyS.copyWith(
                color: AppColors.bahayaText,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildAfterFlood(BuildContext context) {
    return [
      _StageBanner(
        icon: Icons.verified_user_outlined,
        title: 'Pemulihan Setelah Banjir',
        description:
            'Pastikan kondisi bangunan, kelistrikan, dan kebersihan lingkungan aman sebelum beraktivitas normal.',
        bgColor: AppColors.amanSoft,
        accentColor: AppColors.amanText,
      ),
      const SizedBox(height: 16),
      const _GuideStepCard(
        step: 1,
        accent: AppColors.statusAman,
        title: 'Periksa Struktur Bangunan',
        description:
            'Cek kondisi dinding, lantai, dan atap rumah untuk memastikan tidak ada bagian yang retak atau rawan roboh.',
      ),
      const _GuideStepCard(
        step: 2,
        accent: AppColors.statusAman,
        title: 'Pastikan Instalasi Listrik Kering',
        description:
            'Jangan menyalakan MCB sebelum stopkontak dan kabel diperiksa serta benar-benar kering.',
      ),
      const _GuideStepCard(
        step: 3,
        accent: AppColors.statusAman,
        title: 'Gunakan Air Bersih & Waspadai Penyakit',
        description:
            'Gunakan air matang/kemasan untuk minum dan segera periksakan ke fasilitas kesehatan jika muncul gejala demam atau infeksi kulit.',
      ),
    ];
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.labelM.copyWith(
              color: selected ? Colors.white : AppColors.onSurfaceSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _StageBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color bgColor;
  final Color accentColor;

  const _StageBanner({
    required this.icon,
    required this.title,
    required this.description,
    required this.bgColor,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(BlastSafeTheme.radiusLg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: accentColor, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.titleM.copyWith(color: accentColor),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: AppTypography.bodyS.copyWith(
                    color: accentColor,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideStepCard extends StatelessWidget {
  final int step;
  final Color accent;
  final String title;
  final String description;

  const _GuideStepCard({
    required this.step,
    required this.accent,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                child: Center(
                  child: Text(
                    '$step',
                    style: AppTypography.labelM.copyWith(color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.titleS.copyWith(
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: AppTypography.bodyS.copyWith(
                        color: AppColors.textSecondaryOf(context),
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const BlastHairlineDivider(indent: 44),
      ],
    );
  }
}
