// test/fase_15b_verification_test.dart
// Targeted verification tests for Fase 15B & 15B.1:
// - ThemeController font & text size persistence + resetToDefaults
// - DisplayAccessibilityScreen Light/Dark + text scale without overflow
// - WargaShell floating overlay navbar + Darurat crisis_alert icon
// - Shelter 3-status simplification (no capacity/occupancy)
// - 5 documented flood-prone zones (24 Dec 2026)

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blastsafe/app/shells/warga_shell.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/app/theme/theme_controller.dart';
import 'package:blastsafe/features/profile/settings_screens.dart';
import 'package:blastsafe/features/public_data/public_data_controller.dart';
import 'package:blastsafe/models/app_models.dart';
import 'public_core_test.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Fase 15B — Theme, Font, Text Size & Persistence', () {
    test('ThemeController persists theme, font, text size and resets to defaults',
        () async {
      final ctrl1 = ThemeController();
      await ctrl1.initialize();
      expect(ctrl1.preference, BlastThemePreference.light);
      expect(ctrl1.fontFamily, BlastFontFamilyPreference.plusJakartaSans);
      expect(ctrl1.textSize, BlastTextSizePreference.standard);

      await ctrl1.setPreference(BlastThemePreference.dark);
      await ctrl1.setFontFamily(BlastFontFamilyPreference.inter);
      await ctrl1.setTextSize(BlastTextSizePreference.extraLarge);

      final ctrl2 = ThemeController();
      await ctrl2.initialize();
      expect(ctrl2.preference, BlastThemePreference.dark);
      expect(ctrl2.fontFamily, BlastFontFamilyPreference.inter);
      expect(ctrl2.textSize, BlastTextSizePreference.extraLarge);
      expect(ctrl2.textScaleFactor, 1.24);

      await ctrl2.resetToDefaults();
      expect(ctrl2.preference, BlastThemePreference.light);
      expect(ctrl2.fontFamily, BlastFontFamilyPreference.plusJakartaSans);
      expect(ctrl2.textSize, BlastTextSizePreference.standard);
    });

    testWidgets(
        'DisplayAccessibilityScreen renders preview, fonts & text sizes without overflow',
        (tester) async {
      final ctrl = ThemeController();
      await ctrl.initialize();

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: ctrl,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            darkTheme: BlastSafeTheme.darkTheme,
            home: const DisplayAccessibilityScreen(),
          ),
        ),
      );

      expect(find.text('Tampilan & Aksesibilitas'), findsOneWidget);
      expect(find.text('PRATINJAU'), findsOneWidget);
      expect(find.text('Plus Jakarta Sans (Default)'), findsOneWidget);
      expect(find.text('Roboto'), findsOneWidget);
      expect(find.text('Inter'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pump();

      expect(find.text('Font Sistem'), findsOneWidget);
      await tester.tap(find.text('Besar'));
      await tester.pump();
      expect(ctrl.textSize, BlastTextSizePreference.large);
    });
  });

  group('Fase 15B & 15B.1 — WargaShell, Flood-Prone Zones & Shelter 3-Status', () {
    testWidgets('WargaShell uses crisis_alert Darurat icon & overlay clearance',
        (tester) async {
      expect(WargaShell.items[3].label, 'Darurat');
      expect(WargaShell.items[3].icon, Icons.crisis_alert_outlined);
      expect(WargaShell.items[3].activeIcon, Icons.crisis_alert_rounded);

      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: WargaShell(
            pages: List.generate(
              5,
              (i) => Center(child: Text('Tab $i')),
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.crisis_alert_outlined), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    test('Shelter uses 3 canonical statuses without capacity/occupancy', () {
      final op = Shelter(
        id: 's1',
        name: 'Posko A',
        address: 'Jl. A',
        type: 'Gedung',
        lat: -5.4,
        lng: 105.2,
        operationalStatus: 'active',
        isVerifiedActive: true,
      );
      final unconfirmed = Shelter(
        id: 's2',
        name: 'Posko B',
        address: 'Jl. B',
        type: 'Masjid',
        lat: -5.4,
        lng: 105.2,
        operationalStatus: 'situational',
        isVerifiedActive: false,
      );
      final inactive = Shelter(
        id: 's3',
        name: 'Posko C',
        address: 'Jl. C',
        type: 'Kantor',
        lat: -5.4,
        lng: 105.2,
        operationalStatus: 'inactive',
        isVerifiedActive: false,
      );

      expect(op.statusLabel, 'Operasional');
      expect(op.isAvailable, isTrue);
      expect(unconfirmed.statusLabel, 'Belum terkonfirmasi');
      expect(unconfirmed.isAvailable, isFalse);
      expect(inactive.statusLabel, 'Nonaktif');
      expect(inactive.isAvailable, isFalse);
    });

    test('PublicDataController has 5 documented 24 Dec 2026 flood-prone zones',
        () async {
      final pub = PublicDataController(repository: MockPublicDataRepository());
      await pub.refreshAll();

      expect(pub.floodProneZones.length, 5);
      for (final z in pub.floodProneZones) {
        expect(z.incidentDate, DateTime(2026, 12, 24));
        expect(z.sourceUrl, startsWith('https://'));
      }
      // Tidak dihitung sebagai laporan aktif maupun gangguan akses jalan 24 jam
      expect(pub.activeRoadDisruptions.length, 0);
    });
  });
}
