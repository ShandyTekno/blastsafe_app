import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_controller.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_repository.dart';
import 'package:blastsafe/features/admin/moderation/admin_reports_screen.dart';
import 'package:blastsafe/features/admin/moderation/report_ai_review_detail_screen.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/forum/forum_models.dart';
import 'package:blastsafe/features/moderation_status/moderation_models.dart';
import 'package:blastsafe/features/moderation_status/report_moderation_status_screen.dart';

class _FakeAuthRepo implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeModerationRepo implements AdminModerationRepository {
  final List<ModerationQueueItem> items;

  _FakeModerationRepo(this.items);

  @override
  Future<List<ModerationQueueItem>> fetchModerationQueue() async => items;

  @override
  Future<List<ReportedCommentItem>> fetchReportedComments() async => [];

  @override
  Future<List<ModerationActionRecord>> fetchModerationHistory() async => [];

  @override
  Future<ModerationQueueItem> runAiEvaluation({
    required ModerationQueueItem item,
  }) async =>
      item;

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

ModerationQueueItem _makeItem({
  required String id,
  required String description,
  PublicationState state = PublicationState.pendingAdmin,
  String? decision,
  String? detectedCategory,
  double? confidence,
  String? analysisReason,
  String status = 'completed',
}) {
  final post = ForumPost(
    id: id,
    authorId: 'user-1',
    authorName: 'Warga Uji',
    authorUsername: 'wargauji',
    authorEmailVerified: true,
    description: description,
    location: 'Sukabumi, Bandar Lampung',
    createdAt: DateTime.utc(2026, 12, 26, 8, 0),
    category: ReportCategory.banjir,
    publicationState: state,
    publicationSource: PublicationSource.none,
    officialVerification: OfficialVerification.unverified,
  );
  return ModerationQueueItem(
    post: post,
    aiAssessment: decision == null
        ? null
        : AiAssessmentSummary(
            idempotencyKey: 'idem_$id',
            outcome: decision == 'RELEVANT'
                ? AiAssessmentOutcome.pass
                : AiAssessmentOutcome.reviewRequired,
            mediaRelevance: decision == 'RELEVANT' ? 'relevant' : 'uncertain',
            descriptionConsistency: 'consistent',
            categoryConsistency: 'consistent',
            policyCompliance: 'compliant',
            spamOrDuplicate: 'clean',
            metadataConsistency: 'consistent',
            uncertaintyFlag: decision != 'RELEVANT',
            reasonCodes: [decision],
            modelVersion: 'gemini-3.5-flash-lite',
            policyVersion: 'v1.1',
            evaluatedAt: DateTime.utc(2026, 12, 26, 8, 5),
            decision: decision,
            detectedCategory: detectedCategory,
            confidence: confidence,
            analysisReason: analysisReason,
            status: status,
          ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'ReportModerationStatusScreen adapts honestly when AI flag is disabled',
    (tester) async {
      final post = _makeItem(
        id: 'rep_1',
        description: 'Genangan air di jalan utama',
        state: PublicationState.pendingValidation,
      ).post;

      await tester.pumpWidget(
        MaterialApp(
          home: ReportModerationStatusScreen(post: post),
        ),
      );

      expect(find.text('Pemeriksaan AI Belum Tersedia'), findsOneWidget);
      expect(
        find.textContaining('Pemeriksaan AI otomatis belum diaktifkan'),
        findsOneWidget,
      );
      expect(find.text('Lihat Postingan Dipublikasikan'), findsNothing);
    },
  );

  testWidgets(
    'AdminReportsScreen displays AI decision badges and filters by recommendation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _FakeModerationRepo([
        _makeItem(
          id: 'r1',
          description: 'Laporan banjir relevan',
          decision: 'RELEVANT',
          detectedCategory: 'banjir',
          confidence: 0.90,
          analysisReason: 'Video sesuai kategori banjir.',
        ),
        _makeItem(
          id: 'r2',
          description: 'Laporan foto komputer',
          decision: 'IRRELEVANT',
          detectedCategory: 'tidak_relevan',
          confidence: 0.99,
          analysisReason: 'Foto komputer tidak relevan.',
        ),
        _makeItem(
          id: 'r3',
          description: 'Laporan simulasi meragukan',
          decision: 'NEEDS_REVIEW',
          detectedCategory: 'banjir',
          confidence: 0.70,
          analysisReason: 'Perlu pemeriksaan admin.',
        ),
      ]);

      final ctrl = AdminModerationController(repository: repo);
      await ctrl.loadAll();

      await tester.pumpWidget(
        ChangeNotifierProvider<AdminModerationController>.value(
          value: ctrl,
          child: const MaterialApp(home: AdminReportsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI: Relevan'), findsOneWidget);
      expect(find.text('AI: Tidak Relevan'), findsOneWidget);
      expect(find.text('AI: Perlu Ditinjau'), findsOneWidget);

      await tester.tap(find.text('Tidak Relevan'));
      await tester.pump();

      expect(find.text('Laporan foto komputer'), findsOneWidget);
      expect(find.text('Laporan banjir relevan'), findsNothing);
      expect(find.text('Laporan simulasi meragukan'), findsNothing);
    },
  );

  testWidgets(
    'ReportAiReviewDetailScreen separates confidence disclaimer from admin actions',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final item = _makeItem(
        id: 'r4',
        description: 'Genangan air di jalan',
        decision: 'NEEDS_REVIEW',
        detectedCategory: 'banjir',
        confidence: 0.70,
        analysisReason: 'Ilustrasi banjir perlu ditinjau admin.',
      );
      final ctrl = AdminModerationController(
        repository: _FakeModerationRepo([item]),
      );
      await ctrl.loadAll();
      final authCtrl = AuthController(repository: _FakeAuthRepo());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AdminModerationController>.value(
              value: ctrl,
            ),
            ChangeNotifierProvider<AuthController>.value(value: authCtrl),
          ],
          child: MaterialApp(home: ReportAiReviewDetailScreen(item: item)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hasil Analisis Pemeriksaan AI'), findsOneWidget);
      expect(
        find.text('Setujui & Publikasikan (Sumber Admin)'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Verifikasi Resmi Admin hanya tersedia setelah laporan berstatus Dipublikasikan.',
        ),
        findsOneWidget,
      );
    },
  );

  test(
    'AdminModerationController guards finalized reports against concurrent AI overwrite',
    () async {
      final finalized = _makeItem(
        id: 'r5',
        description: 'Laporan sudah ditolak admin pertama',
        state: PublicationState.rejected,
        decision: 'IRRELEVANT',
        confidence: 0.99,
      );
      final ctrl = AdminModerationController(
        repository: _FakeModerationRepo([finalized]),
      );
      await ctrl.loadAll();

      final result = await ctrl.evaluateWithAi(finalized);
      expect(result.post.publicationState, PublicationState.rejected);
    },
  );
}
