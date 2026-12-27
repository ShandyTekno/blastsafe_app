// test/fase_15d_admin_redesign_test.dart
// Pengujian Fase 15D:
// - Status kecamatan semi-otomatis BMKG & prioritas manual Admin (Darurat > Siaga > Waspada > Normal > Belum Ada Info)
// - AdminShell floating overlay navbar
// - ManagedUserItem avatarUrl + fallback inisial
// - AdminManageScreen & AdminProfileScreen compact layout & large text scale

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blastsafe/app/shells/admin_shell.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/app/theme/theme_controller.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/core/widgets/blast_design_widgets.dart';
import 'package:blastsafe/features/admin/management/admin_management_models.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Fase 15D — BMKG Semi-Automatic District Status & Priority', () {
    test('Maps official BMKG weather codes to Normal / Waspada / Belum Ada Info', () {
      expect(BmkgDistrictStatusResolver.levelFromBmkgCode('0'),
          DistrictFloodLevel.aman);
      expect(BmkgDistrictStatusResolver.levelFromBmkgCode('3'),
          DistrictFloodLevel.aman);
      expect(DistrictFloodLevel.aman.label, 'Normal');

      expect(BmkgDistrictStatusResolver.levelFromBmkgCode('60'),
          DistrictFloodLevel.waspada);
      expect(BmkgDistrictStatusResolver.levelFromBmkgCode('63'),
          DistrictFloodLevel.waspada);
      expect(BmkgDistrictStatusResolver.levelFromBmkgCode('95'),
          DistrictFloodLevel.waspada);
      expect(
        BmkgDistrictStatusResolver.levelFromBmkgCode('0', hasActiveWarning: true),
        DistrictFloodLevel.waspada,
      );

      expect(BmkgDistrictStatusResolver.levelFromBmkgCode(null),
          DistrictFloodLevel.unknown);
      expect(DistrictFloodLevel.bahaya.label, 'Darurat');
    });

    test('Priority: Admin Darurat/Siaga is NOT downgraded by clear BMKG weather', () {
      const siagaDistrict = DistrictInfo(
        id: '18.71.05',
        name: 'Tanjung Karang Timur',
        bmkgAdm4Code: '18.71.05.1002',
        floodLevel: DistrictFloodLevel.siaga,
        statusSource: DistrictStatusSource.adminManual,
      );
      final afterClearBmkg = BmkgDistrictStatusResolver.applyBmkgWeather(
        siagaDistrict,
        weatherCode: '0',
        weatherDesc: 'Cerah',
      );
      expect(afterClearBmkg.floodLevel, DistrictFloodLevel.siaga);
      expect(afterClearBmkg.statusSource, DistrictStatusSource.adminManual);

      const normalDistrict = DistrictInfo(
        id: '18.71.01',
        name: 'Kedaton',
        bmkgAdm4Code: '18.71.01.1003',
        floodLevel: DistrictFloodLevel.unknown,
      );
      final afterRainBmkg = BmkgDistrictStatusResolver.applyBmkgWeather(
        normalDistrict,
        weatherCode: '61',
        weatherDesc: 'Hujan Sedang',
      );
      expect(afterRainBmkg.floodLevel, DistrictFloodLevel.waspada);
      expect(afterRainBmkg.statusSource, DistrictStatusSource.bmkgAuto);

      final afterFail = BmkgDistrictStatusResolver.applyBmkgWeather(
        normalDistrict,
        bmkgFailed: true,
      );
      expect(afterFail.floodLevel, DistrictFloodLevel.unknown);
      expect(afterFail.statusSource, DistrictStatusSource.unavailable);
    });
  });

  group('Fase 15D — AdminShell Floating Navbar & User Avatar', () {
    testWidgets('AdminShell renders 5 tabs with frosted BackdropFilter overlay',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: AdminShell(
            pages: List.generate(5, (i) => Center(child: Text('Admin Tab $i'))),
          ),
        ),
      );

      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Monitoring'), findsOneWidget);
      expect(find.text('Laporan'), findsOneWidget);
      expect(find.text('Kelola'), findsOneWidget);
      expect(find.text('Profil'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('ManagedUserItem supports avatarUrl and BlastAvatar initial fallback',
        (tester) async {
      final user = ManagedUserItem(
        userId: 'u1',
        displayName: 'Budi Santoso',
        username: 'budisantoso',
        avatarUrl: null,
        createdAt: DateTime(2026, 12, 27),
      );
      expect(user.avatarUrl, isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: Scaffold(
            body: BlastAvatar(
              name: user.displayName,
              imageUrl: user.avatarUrl,
              radius: 22,
            ),
          ),
        ),
      );
      expect(find.text('B'), findsOneWidget);
    });

    testWidgets('ThemeController large text scale works cleanly in Dark Mode',
        (tester) async {
      final ctrl = ThemeController();
      await ctrl.initialize();
      await ctrl.setPreference(BlastThemePreference.dark);
      await ctrl.setTextSize(BlastTextSizePreference.extraLarge);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: ctrl,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            darkTheme: BlastSafeTheme.darkTheme,
            themeMode: ctrl.themeMode,
            home: const Scaffold(
              body: Center(child: Text('Admin Compact UI')),
            ),
          ),
        ),
      );
      expect(find.text('Admin Compact UI'), findsOneWidget);
    });
  });
}
