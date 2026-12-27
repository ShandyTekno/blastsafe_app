// lib/features/guides/guides_screen.dart
// Implementasi warga_panduan_keselamatan, b1_panduan_sebelum_banjir,
// dan b1_panduan_setelah_banjir (tersedia tanpa login & tanpa GPS).

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/app_buttons.dart';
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
  static const String _tasSiagaPrefsKey = 'blastsafe_tas_siaga_checklist_v1';

  static const List<({String id, String title, String detail})> _tasSiagaItems =
      [
    (
      id: 'dokumen',
      title: 'Dokumen Penting Kedap Air',
      detail: 'KTP, KK, akta, ijazah, dan kartu BPJS dalam map plastik tertutup.',
    ),
    (
      id: 'air_makanan',
      title: 'Air Minum & Makanan Siap Santap',
      detail: 'Minimal persediaan air bersih & makanan tahan lama untuk 3 hari.',
    ),
    (
      id: 'p3k_obat',
      title: 'Kotak P3K & Obat Pribadi',
      detail: 'Obat rutin keluarga, antiseptik, perban, dan masker.',
    ),
    (
      id: 'senter_daya',
      title: 'Senter, Baterai & Powerbank',
      detail: 'Lampu darurat dan pengisi daya ponsel terisi penuh.',
    ),
    (
      id: 'pakaian',
      title: 'Pakaian Ganti, Selimut & Jas Hujan',
      detail: 'Perlengkapan hangat dan alas kaki yang kuat untuk evakuasi.',
    ),
    (
      id: 'uang_peluit',
      title: 'Uang Tunai, Peluit & Nomor Darurat',
      detail: 'Uang tunai secukupnya, peluit sinyal, serta catatan kontak darurat.',
    ),
  ];

  late int _tabIndex;
  Set<String> _checkedTasSiaga = {};

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 3);
    _loadTasSiagaChecklist();
  }

  Future<void> _loadTasSiagaChecklist() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_tasSiagaPrefsKey) ?? const [];
    if (!mounted) return;
    setState(() => _checkedTasSiaga = saved.toSet());
  }

  Future<void> _toggleTasSiagaItem(String id) async {
    final next = Set<String>.from(_checkedTasSiaga);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    setState(() => _checkedTasSiaga = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_tasSiagaPrefsKey, next.toList());
  }

  Future<void> _resetTasSiaga() async {
    setState(() => _checkedTasSiaga = {});
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tasSiagaPrefsKey);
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
                  'Bagian ${_tabIndex + 1} dari 4 · Offline',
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
                  _SegmentButton(
                    label: 'Tas Siaga',
                    selected: _tabIndex == 3,
                    activeColor: AppColors.primaryOf(context),
                    onTap: () => setState(() => _tabIndex = 3),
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
                if (_tabIndex == 3) ..._buildTasSiaga(context),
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
      const _GuideStepCard(
        step: 4,
        accent: AppColors.primary,
        title: 'Menghadapi Selokan & Drainase Tersumbat',
        description:
            'Bersihkan daun, lumpur, dan hambatan di mulut got sekitar rumah secara berkala sebelum hujan lebat turun.',
      ),
      const _GuideStepCard(
        step: 5,
        accent: AppColors.primary,
        title: 'Sampah yang Menyumbat Saluran Air',
        description:
            'Jangan membuang sampah ke selokan atau sungai. Kumpulkan sampah yang menyumbat saluran ke tempat pembuangan sementara agar aliran air lancar.',
      ),
      const _GuideStepCard(
        step: 6,
        accent: AppColors.primary,
        title: 'Pengaduan Kerusakan Infrastruktur',
        description:
            'Jika menemukan drainase rusak berat, gorong-gorong jebol, atau tumpukan sampah besar, laporkan melalui kanal resmi Dinas PU, DLH, atau SP4N-LAPOR! di menu Pusat Darurat.',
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
        title: 'Evakuasi dengan Aman Menuju Shelter',
        description:
            'Bawa tas siaga darurat dan ikuti arahan petugas BPBD menuju shelter terdekat atau dataran tinggi yang aman.',
      ),
      const _GuideStepCard(
        step: 4,
        accent: AppColors.statusSiaga,
        title: 'Menghadapi Jalan Terendam',
        description:
            'Hindari melintasi jalan yang tergenang arus deras atau air di atas lutut orang dewasa karena risiko lubang terbuka dan kendaraan mogok.',
      ),
      const _GuideStepCard(
        step: 5,
        accent: AppColors.statusSiaga,
        title: 'Air Meluap ke Permukiman',
        description:
            'Pindahkan barang berharga ke tempat tinggi, tutup lubang saluran balik jika aman, dan segera keluar rumah sebelum akses jalan terputus.',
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

  List<Widget> _buildTasSiaga(BuildContext context) {
    final total = _tasSiagaItems.length;
    final done = _checkedTasSiaga.length;
    final progress = total == 0 ? 0.0 : done / total;
    return [
      _StageBanner(
        icon: Icons.checklist_rounded,
        title: 'Checklist Tas Siaga Bencana',
        description:
            'Tersimpan otomatis secara lokal di perangkat (dapat diakses offline). Siapkan sebelum keadaan darurat terjadi.',
        bgColor: AppColors.infoSoft,
        accentColor: AppColors.infoText,
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtleOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairlineOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Progres Kesiapan: $done dari $total item',
                    style: AppTypography.titleS.copyWith(
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                ),
                if (done > 0)
                  TextButton(
                    onPressed: _resetTasSiaga,
                    child: const Text('Reset'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: AppColors.hairlineOf(context),
                color: done == total
                    ? AppColors.statusAman
                    : AppColors.primaryOf(context),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      ..._tasSiagaItems.map((item) {
        final checked = _checkedTasSiaga.contains(item.id);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CheckboxListTile(
              value: checked,
              onChanged: (_) => _toggleTasSiagaItem(item.id),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                item.title,
                style: AppTypography.titleS.copyWith(
                  color: AppColors.textPrimaryOf(context),
                  decoration: checked ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Text(
                item.detail,
                style: AppTypography.bodyS.copyWith(
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ),
            const BlastHairlineDivider(indent: 40),
          ],
        );
      }),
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
