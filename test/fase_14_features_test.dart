import 'package:blastsafe/app/theme/theme_controller.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/cctv/cctv_portal_webview_screen.dart';
import 'package:blastsafe/features/guides/guides_screen.dart';
import 'package:blastsafe/features/public_data/public_data_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Fase 14D — RoadAccessStatus & 24h expiry', () {
    test('evaluates freshness 0-3h latest, 3-24h stale, >=24h expired, resolved',
        () {
      final now = DateTime(2026, 12, 27, 12, 0);
      expect(
        RoadAccessFreshness.evaluate(
          status: RoadAccessStatus.disrupted,
          createdAt: now.subtract(const Duration(hours: 1)),
          now: now,
        ),
        RoadAccessFreshness.latest,
      );
      expect(
        RoadAccessFreshness.evaluate(
          status: RoadAccessStatus.impassable,
          createdAt: now.subtract(const Duration(hours: 5)),
          now: now,
        ),
        RoadAccessFreshness.stale,
      );
      expect(
        RoadAccessFreshness.evaluate(
          status: RoadAccessStatus.impassable,
          createdAt: now.subtract(const Duration(hours: 25)),
          now: now,
        ),
        RoadAccessFreshness.expired,
      );
      expect(
        RoadAccessFreshness.evaluate(
          status: RoadAccessStatus.disrupted,
          createdAt: now.subtract(const Duration(hours: 2)),
          resolvedAt: now.subtract(const Duration(minutes: 10)),
          now: now,
        ),
        RoadAccessFreshness.resolved,
      );
    });

    test('PublicReportItem.isActiveRoadDisruption respects 24h and state', () {
      final active = PublicReportItem(
        id: 'r1',
        description: 'Jalan tergenang',
        location: 'Jl. Antasari',
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
        reporterName: 'Warga',
        category: ReportCategory.banjir,
        publicationState: PublicationState.published,
        roadAccessStatus: RoadAccessStatus.disrupted,
      );
      expect(active.isActiveRoadDisruption, isTrue);

      final expired = PublicReportItem(
        id: 'r2',
        description: 'Jalan tergenang lama',
        location: 'Jl. Antasari',
        createdAt: DateTime.now().subtract(const Duration(hours: 25)),
        reporterName: 'Warga',
        category: ReportCategory.banjir,
        publicationState: PublicationState.published,
        roadAccessStatus: RoadAccessStatus.impassable,
      );
      expect(expired.isActiveRoadDisruption, isFalse);

      final unpublished = PublicReportItem(
        id: 'r3',
        description: 'Pending',
        location: 'Jl. Antasari',
        createdAt: DateTime.now(),
        reporterName: 'Warga',
        category: ReportCategory.banjir,
        publicationState: PublicationState.pendingAdmin,
        roadAccessStatus: RoadAccessStatus.impassable,
      );
      expect(unpublished.isActiveRoadDisruption, isFalse);
    });
  });

  group('Fase 14A.3 — SeribuWajahTarget mapping', () {
    test('maps Jembatan Millenial to official PTZ name and ID 22', () {
      const cam = CctvCamera(
        id: 'uuid-22',
        districtId: '18.71.05',
        name: 'Jembatan Millenial',
        address: 'Depan Lungsir',
        lat: -5.429,
        lng: 105.261,
        streamUrl: 'https://seribuwajah.bandarlampungkota.go.id/cctv_22/main_stream.m3u8',
        officialPortalUrl: 'https://seribuwajah.bandarlampungkota.go.id/list',
        providerName: 'Diskominfo Bandar Lampung',
      );
      final target = SeribuWajahTarget.fromCamera(cam);
      expect(target.officialName, 'JEMBATAN MILLENIAL 1 (PTZ)');
      expect(target.sourceId, 22);
      expect(target.portalUrl, 'https://seribuwajah.bandarlampungkota.go.id/list');
    });
  });

  group('Fase 14I — ThemeController supports light, dark, system', () {
    test('persists light, dark, and system preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = ThemeController();
      await ctrl.initialize();
      expect(ctrl.preference, BlastThemePreference.light);

      await ctrl.setPreference(BlastThemePreference.system);
      expect(ctrl.themeMode, ThemeMode.system);

      await ctrl.setPreference(BlastThemePreference.dark);
      expect(ctrl.themeMode, ThemeMode.dark);
    });
  });

  group('Fase 14C — Offline Tas Siaga Checklist', () {
    testWidgets('toggles and persists Tas Siaga checklist item', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        const MaterialApp(home: GuidesScreenV2(initialTab: 3)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Progres Kesiapan: 0 dari 6 item'), findsOneWidget);
      await tester.tap(find.text('Dokumen Penting Kedap Air'));
      await tester.pumpAndSettle();
      expect(find.text('Progres Kesiapan: 1 dari 6 item'), findsOneWidget);
    });
  });
}
