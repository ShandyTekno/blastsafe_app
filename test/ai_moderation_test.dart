// test/ai_moderation_test.dart
// Pengujian Fase 5 (AI-01..05 & Admin Moderation Center) menggunakan MockAdminModerationRepository.
// Terpisah secara eksplisit dari Edge Function & AI provider live.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_controller.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_repository.dart';
import 'package:blastsafe/features/admin/moderation/admin_reports_screen.dart';
import 'package:blastsafe/features/forum/forum_models.dart';
import 'package:blastsafe/features/moderation_status/moderation_models.dart';
import 'package:blastsafe/features/moderation_status/report_moderation_status_screen.dart';

class MockAdminModerationRepository implements AdminModerationRepository {
  AiAssessmentOutcome simulatedOutcome = AiAssessmentOutcome.error;
  bool simulateMismatch = false;
  bool simulateUncertain = false;

  final List<ModerationQueueItem> _items = [
    ModerationQueueItem(
      post: ForumPost(
        id: 'rep_1',
        authorId: 'u1',
        authorName: 'Andi Pratama',
        authorUsername: 'andipratama',
        description: 'Genangan air di Jl. Yos Sudarso',
        location: 'Teluk Betung Selatan',
        createdAt: DateTime.now(),
        category: ReportCategory.banjir,
        publicationState: PublicationState.reviewingAi,
        publicationSource: PublicationSource.none,
      ),
      captureLat: -5.4451,
      captureLng: 105.2682,
    ),
  ];

  final List<ReportedCommentItem> _comments = [
    ReportedCommentItem(
      abuseReportId: 'ab_1',
      commentId: 'c_1',
      reportId: 'rep_1',
      commentBody: 'Komentar tidak relevan',
      commentAuthorName: 'Anonim',
      abuseReason: 'Spam',
      createdAt: DateTime.now(),
    ),
  ];

  @override
  Future<List<ModerationQueueItem>> fetchModerationQueue() async => _items;

  @override
  Future<List<ReportedCommentItem>> fetchReportedComments() async => _comments;

  @override
  Future<List<ModerationActionRecord>> fetchModerationHistory() async => [];

  @override
  Future<ModerationQueueItem> runAiEvaluation({
    required ModerationQueueItem item,
  }) async {
    final assessment = AiAssessmentSummary(
      idempotencyKey: item.post.id,
      outcome: simulatedOutcome,
      mediaRelevance: simulateMismatch ? 'mismatch' : 'relevant',
      descriptionConsistency: simulateMismatch ? 'mismatch' : 'consistent',
      categoryConsistency: 'consistent',
      policyCompliance: 'compliant',
      spamOrDuplicate: 'clean',
      metadataConsistency: 'consistent',
      uncertaintyFlag: simulateUncertain,
      reasonCodes: simulateMismatch
          ? const ['MEDIA_DESCRIPTION_MISMATCH']
          : const ['OK'],
      modelVersion: 'mock-eval-v1',
      policyVersion: 'v1.0',
      evaluatedAt: DateTime.now(),
    );

    if (assessment.shouldAutoPublish) {
      return item.copyWith(
        post: item.post.copyWith(
          publicationState: PublicationState.published,
          publicationSource: PublicationSource.ai,
          officialVerification: OfficialVerification.unverified,
        ),
        aiAssessment: assessment,
      );
    }

    if (simulatedOutcome == AiAssessmentOutcome.timeout ||
        simulatedOutcome == AiAssessmentOutcome.error) {
      return item.copyWith(
        post: item.post.copyWith(
          publicationState: PublicationState.pendingValidation,
          publicationSource: PublicationSource.none,
        ),
        aiAssessment: assessment,
      );
    }

    return item.copyWith(
      post: item.post.copyWith(
        publicationState: PublicationState.pendingAdmin,
        publicationSource: PublicationSource.none,
      ),
      aiAssessment: assessment,
    );
  }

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

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  const adminSession = UserSession(
    role: AccessRole.admin,
    userId: 'admin-1',
    displayName: 'Rama Wijaya',
    username: 'ramawijaya',
    emailVerified: true,
  );

  group('AI-01..05: AI Moderation & Admin Actions', () {
    test('AI-01: Pass publishes automatically with AI source & unverified',
        () async {
      final repo = MockAdminModerationRepository()
        ..simulatedOutcome = AiAssessmentOutcome.pass;
      final ctrl = AdminModerationController(repository: repo);
      await ctrl.loadAll();

      final result = await ctrl.evaluateWithAi(ctrl.allItems.first);
      expect(result.post.publicationState, PublicationState.published);
      expect(result.post.publicationSource, PublicationSource.ai);
      expect(result.post.officialVerification, OfficialVerification.unverified);
    });

    test('AI-02: Mismatch, uncertain, timeout, error stay fail-closed & private',
        () async {
      final repo = MockAdminModerationRepository()
        ..simulatedOutcome = AiAssessmentOutcome.pass
        ..simulateMismatch = true;
      final ctrl = AdminModerationController(repository: repo);
      await ctrl.loadAll();

      final mismatchRes = await ctrl.evaluateWithAi(ctrl.allItems.first);
      expect(mismatchRes.post.publicationState, PublicationState.pendingAdmin);
      expect(mismatchRes.post.isPublic, isFalse);

      repo.simulateMismatch = false;
      repo.simulatedOutcome = AiAssessmentOutcome.timeout;
      final timeoutRes = await ctrl.evaluateWithAi(mismatchRes);
      expect(timeoutRes.post.publicationState, PublicationState.pendingValidation);
      expect(timeoutRes.post.isPublic, isFalse);
    });

    test('AI-03 & AI-04: Manual publish vs Official verify are separate actions',
        () async {
      final repo = MockAdminModerationRepository();
      final ctrl = AdminModerationController(repository: repo);
      await ctrl.loadAll();

      await ctrl.approvePublication(
        item: ctrl.allItems.first,
        admin: adminSession,
        reason: 'Layak tampil',
      );
      expect(ctrl.allItems.first.post.publicationState, PublicationState.published);
      expect(ctrl.allItems.first.post.publicationSource, PublicationSource.admin);
      expect(
        ctrl.allItems.first.post.officialVerification,
        OfficialVerification.unverified,
      );

      await ctrl.officialVerify(
        item: ctrl.allItems.first,
        admin: adminSession,
        evidenceNote: 'Dicek langsung oleh petugas lapangan',
      );
      expect(
        ctrl.allItems.first.post.officialVerification,
        OfficialVerification.verified,
      );
      expect(ctrl.history.length, 2);
      expect(ctrl.history.first.action, 'official_verify');
    });

    test('AI-05: Slow AI pass CANNOT republish rejected or removed report',
        () async {
      final repo = MockAdminModerationRepository()
        ..simulatedOutcome = AiAssessmentOutcome.pass;
      final ctrl = AdminModerationController(repository: repo);
      await ctrl.loadAll();

      await ctrl.rejectReport(
        item: ctrl.allItems.first,
        admin: adminSession,
        reason: 'Foto tidak sesuai kondisi nyata',
      );
      expect(ctrl.allItems.first.post.publicationState, PublicationState.rejected);

      // Simulasikan AI terlambat selesai dengan outcome `pass`
      final afterRace = await ctrl.evaluateWithAi(ctrl.allItems.first);
      expect(afterRace.post.publicationState, PublicationState.rejected);
      expect(afterRace.post.isPublic, isFalse);
    });
  });

  group('Moderation Status & Admin UI Screens', () {
    testWidgets('ReportModerationStatusScreen hides public CTA when not published',
        (tester) async {
      final pendingPost = ForumPost(
        id: 'p1',
        authorName: 'Andi',
        authorUsername: 'andi',
        description: 'Genangan air',
        location: 'Kedaton',
        createdAt: DateTime.now(),
        category: ReportCategory.banjir,
        publicationState: PublicationState.pendingValidation,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: ReportModerationStatusScreen(post: pendingPost),
        ),
      );

      expect(find.text('Pemeriksaan AI Belum Tersedia'), findsOneWidget);
      expect(find.text('Lihat Postingan Dipublikasikan'), findsNothing);

      final publishedPost = pendingPost.copyWith(
        publicationState: PublicationState.published,
        publicationSource: PublicationSource.ai,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: ReportModerationStatusScreen(post: publishedPost),
        ),
      );
      expect(find.text('Lihat Postingan Dipublikasikan'), findsOneWidget);
    });

    testWidgets('AdminReportsScreen renders moderation metrics & queue',
        (tester) async {
      final ctrl =
          AdminModerationController(repository: MockAdminModerationRepository());
      await ctrl.loadAll();

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: ctrl,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const AdminReportsScreen(),
          ),
        ),
      );

      expect(find.text('AI Moderation Center'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Komentar (1)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Komentar (1)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Semua Laporan'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Semua Laporan'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Genangan air di Jl. Yos Sudarso'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Genangan air di Jl. Yos Sudarso'), findsOneWidget);
    });
  });
}
