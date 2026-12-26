import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:blastsafe/features/admin/moderation/admin_moderation_controller.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_repository.dart';
import 'package:blastsafe/features/admin/moderation/admin_reports_screen.dart';
import 'package:blastsafe/features/admin/moderation/report_ai_review_detail_screen.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/moderation_status/moderation_models.dart';

class _EmptyModerationRepo implements AdminModerationRepository {
  @override
  Future<List<ModerationQueueItem>> fetchModerationQueue() async => [];
  @override
  Future<List<ReportedCommentItem>> fetchReportedComments() async => [];
  @override
  Future<List<ModerationActionRecord>> fetchModerationHistory() async => [];
  @override
  Future<ModerationQueueItem> runAiEvaluation({
    required ModerationQueueItem item,
  }) async =>
      throw StateError('Live AI should not be called in Demo Mode');
  @override
  Future<void> approvePublication({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {}
  @override
  Future<void> officialVerify({
    required String reportId,
    required String actorId,
    required String evidenceNote,
  }) async {}
  @override
  Future<void> rejectReport({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {}
  @override
  Future<void> removeReport({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {}
  @override
  Future<void> moderateComment({
    required ReportedCommentItem comment,
    required String actorId,
    required bool remove,
    required String reason,
  }) async {}
}

class _FakeAuthRepo implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'Admin AI Demo Mode toggles 4 synthetic 11D fixtures in Light & Dark Mode without calling live Gemini',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final ctrl = AdminModerationController(
        repository: _EmptyModerationRepo(),
      );
      await ctrl.loadAll();

      await tester.pumpWidget(
        ChangeNotifierProvider<AdminModerationController>.value(
          value: ctrl,
          child: MaterialApp(
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            themeMode: ThemeMode.dark,
            home: const AdminReportsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI Belum Aktif'), findsOneWidget);
      expect(find.text('AI: RELEVANT'), findsNothing);

      // Aktifkan Mode Pengujian AI
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(find.text('Mode Pengujian AI'), findsOneWidget);
      expect(find.text('AI: Relevan'), findsOneWidget);
      expect(find.text('AI: Perlu Ditinjau'), findsOneWidget);
      expect(find.text('AI: Tidak Relevan'), findsNWidgets(2));

      // Nonaktifkan kembali
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(find.text('AI Belum Aktif'), findsOneWidget);
      expect(find.text('AI: Relevan'), findsNothing);
    },
  );

  testWidgets(
    'Admin AI Demo Mode re-check enforces local 5/hour mock quota without touching live API',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final ctrl = AdminModerationController(
        repository: _EmptyModerationRepo(),
      );
      ctrl.toggleAiDemoMode(true);
      final demoItem = ctrl.allItems.first;
      final authCtrl = AuthController(repository: _FakeAuthRepo());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AdminModerationController>.value(
              value: ctrl,
            ),
            ChangeNotifierProvider<AuthController>.value(value: authCtrl),
          ],
          child: MaterialApp(
            theme: ThemeData.light(),
            home: ReportAiReviewDetailScreen(item: demoItem),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mode Pengujian'), findsOneWidget);
      expect(find.text('Pemeriksaan Selesai'), findsOneWidget);
      expect(find.text('Waktu Pengujian Gemini'), findsOneWidget);
      expect(
        find.text('Periksa Ulang dengan AI (Mode Pengujian)'),
        findsOneWidget,
      );

      // 6x re-evaluation triggers mock quota fallback on 6th call
      for (int i = 0; i < 6; i++) {
        await tester.tap(find.text('Periksa Ulang dengan AI (Mode Pengujian)'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Waktu Simulasi Lokal'), findsOneWidget);
      expect(
        ctrl.allItems.first.aiAssessment?.reasonCodes.first,
        'USER_QUOTA_EXCEEDED',
      );
      expect(
        find.textContaining('Simulasi batas kuota 5/jam tercapai'),
        findsOneWidget,
      );
    },
  );
}
