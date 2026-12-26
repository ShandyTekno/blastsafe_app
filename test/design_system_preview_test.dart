// test/design_system_preview_test.dart
// Pengujian ThemeController + render visual aktual komponen Fase 10B.1
// dalam Light Mode dan Dark Mode (data contoh terisolasi hanya untuk preview desain).

import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/app/theme/theme_controller.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/core/widgets/blast_design_widgets.dart';
import 'package:blastsafe/core/widgets/blast_feed_post.dart';
import 'package:blastsafe/core/widgets/state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _buildShowcase({required ThemeMode mode}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: BlastSafeTheme.lightTheme,
    darkTheme: BlastSafeTheme.darkTheme,
    themeMode: mode,
    home: Scaffold(
      appBar: AppBar(
        title: Text(
          mode == ThemeMode.dark
              ? 'BlastSafe Design System (Dark)'
              : 'BlastSafe Design System (Light)',
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const BlastHeroWeatherBanner(
              districtName: 'Sukabumi',
              floodLevel: DistrictFloodLevel.siaga,
              temperatureText: '29°',
              weatherDescription: 'Hujan Ringan',
              updatedAtText: '12:00 WIB',
            ),
            const BlastStatStrip(
              items: [
                BlastStatItem(label: 'Dikirim', value: '12'),
                BlastStatItem(label: 'Publik', value: '9'),
                BlastStatItem(
                  label: 'Verifikasi',
                  value: '2',
                  valueColor: Color(0xFF16A34A),
                ),
                BlastStatItem(label: 'Ditolak', value: '1'),
              ],
            ),
            BlastFeedPost(
              authorName: 'Andi Pratama',
              authorUsername: 'andipratama',
              relativeTime: '12 mnt',
              description:
                  'Genangan setinggi mata kaki di Jl. Pangeran Tirtayasa. Kendaraan roda dua harap melambat.',
              locationLabel: 'Jl. Pangeran Tirtayasa, Sukabumi',
              category: ReportCategory.banjir,
              publicationState: PublicationState.published,
              publicationSource: PublicationSource.ai,
              officialVerification: OfficialVerification.verified,
              likeCount: 14,
              commentCount: 5,
              isLikedByMe: true,
              hasMapCoordinates: true,
              onTapPost: () {},
              onTapLike: () {},
              onTapComment: () {},
              onTapBookmark: () {},
              onTapMap: () {},
              onTapShare: () {},
              onTapMore: () {},
            ),
            BlastSettingsGroup(
              title: 'Preferensi & Keamanan',
              children: [
                BlastSettingsTile(
                  icon: Icons.palette_outlined,
                  title: 'Tampilan',
                  subtitle: mode == ThemeMode.dark
                      ? 'Mode Gelap'
                      : 'Mode Terang',
                  onTap: () {},
                ),
                BlastSettingsTile(
                  icon: Icons.notifications_outlined,
                  title: 'Notifikasi Peringatan',
                  subtitle: 'Aktif untuk kecamatan pantauan',
                  onTap: () {},
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: BlastErrorState(
                title: 'Koneksi Terbatas',
                message: 'Contoh tampilan error state konsisten.',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ThemeController mendukung Mode Terang (default) dan Mode Gelap + persistensi tanpa mengikuti sistem', () async {
    final ctrl = ThemeController();
    await ctrl.initialize();
    expect(ctrl.preference, BlastThemePreference.light);
    expect(ctrl.themeMode, ThemeMode.light);

    await ctrl.setPreference(BlastThemePreference.dark);
    expect(ctrl.themeMode, ThemeMode.dark);
    expect(ctrl.isDark, isTrue);

    final reloaded = ThemeController();
    await reloaded.initialize();
    expect(reloaded.preference, BlastThemePreference.dark);

    // Jika preferensi lama tersimpan 'system', fallback ke Mode Terang.
    SharedPreferences.setMockInitialValues({'blastsafe_theme_preference_v1': 'system'});
    final legacyFallback = ThemeController();
    await legacyFallback.initialize();
    expect(legacyFallback.preference, BlastThemePreference.light);
    expect(legacyFallback.themeMode, ThemeMode.light);
  });

  testWidgets('Render visual komponen Fase 10B.1 (Light & Dark Mode)', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_buildShowcase(mode: ThemeMode.light));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/design_system_light.png'),
    );

    await tester.pumpWidget(_buildShowcase(mode: ThemeMode.dark));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/design_system_dark.png'),
    );
  });
}
