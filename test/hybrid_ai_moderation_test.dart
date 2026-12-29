// test/hybrid_ai_moderation_test.dart
// Unit & Widget tests Fase 4: Integrasi BlastSafe Hybrid AI Engine V1.0 pada Flutter
// Mencakup parser token_usage.hybrid_assessment, 7 kriteria, safety policy gate,
// kompatibilitas legacy Gemini, Admin Moderation UI, Citizen Status UI, dan error/loading state.

import 'dart:async';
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
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthRepo implements AuthRepository {
  final UserSession _session;
  _FakeAuthRepo(this._session);

  @override
  Future<bool> checkUsernameAvailability(String username) async => true;
  @override
  Future<UserSession> restoreSession() async => _session;
  @override
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> resendVerificationEmail(String email) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> updatePassword(String newPassword) async =>
      AuthResult.ok(_session);
  @override
  Future<AuthResult> signInWithGoogle() async => AuthResult.fail('Disabled');
  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async =>
      AuthResult.fail('Disabled');
  @override
  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async =>
      AuthResult.fail('Disabled');
  @override
  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  }) async =>
      AuthResult.ok(_session);
  @override
  Future<void> signOut() async {}
}

class _FakeModerationRepo implements AdminModerationRepository {
  Future<List<ModerationQueueItem>> Function()? onFetchQueue;
  int approveCalls = 0;

  _FakeModerationRepo({this.onFetchQueue});

  @override
  Future<List<ModerationQueueItem>> fetchModerationQueue() async {
    if (onFetchQueue != null) return onFetchQueue!();
    return const [];
  }

  @override
  Future<List<ReportedCommentItem>> fetchReportedComments() async => const [];

  @override
  Future<List<ModerationActionRecord>> fetchModerationHistory() async =>
      const [];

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
  }) async {
    approveCalls++;
  }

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

ForumPost _makePost({
  String id = 'rep_hybrid_01',
  ReportCategory category = ReportCategory.potensiBanjir,
  PublicationState state = PublicationState.pendingAdmin,
  PublicationSource source = PublicationSource.none,
  OfficialVerification verification = OfficialVerification.unverified,
}) {
  return ForumPost(
    id: id,
    authorId: 'user_1',
    authorName: 'Budi Santoso',
    authorUsername: 'budi_lampung',
    authorEmailVerified: true,
    description: 'Air selokan mulai meluap ke bahu jalan setelah hujan deras.',
    location: 'Kec. Sukabumi, Bandar Lampung',
    createdAt: DateTime.utc(2026, 12, 28, 10, 0),
    category: category,
    publicationState: state,
    publicationSource: source,
    officialVerification: verification,
  );
}

Map<String, dynamic> _fullHybridRow({
  String reviewRoute = 'standard_review',
  String? caveat = 'potensi_banjir_mapped_to_flood_report_not_active_flood',
  String mediaStatus = 'candidate_support',
  String descStatus = 'candidate_agreement',
  String catStatus = 'candidate_agreement',
  String policyStatus = 'not_assessed',
  String spamStatus = 'not_assessed',
  String metaStatus = 'not_assessed',
  String uncertaintyStatus = 'review_required',
  Map<String, dynamic>? safetyPolicy,
  String outcome = 'review_required',
  String decision = 'NEEDS_REVIEW',
  String status = 'completed',
}) {
  return {
    'report_id': 'rep_hybrid_01',
    'idempotency_key': 'idem_hybrid_01',
    'outcome': outcome,
    'decision': decision,
    'detected_category': 'flood_report',
    'confidence': null,
    'analysis_reason': 'candidate_signals_agree',
    'reason_codes': ['candidate_signals_agree', 'manual_review_required'],
    'model_version': 'blastsafe-hybrid-v1.0',
    'policy_version': 'v1.0-hybrid-advisory',
    'status': status,
    'created_at': '2026-12-28T10:05:00Z',
    'token_usage': {
      'provider': 'hybrid_v1',
      'hybrid_assessment': {
        'engine_version': '1.0',
        'assessment_type': 'experimental_advisory',
        'assessment_status': 'completed',
        'recommendation': 'manual_review',
        'review_route': reviewRoute,
        'routing_reason': 'candidate_signals_agree',
        'original_category': 'potensi_banjir',
        'declared_category': 'flood_report',
        'context_candidate': 'flood_report',
        'category_mapping_caveat': caveat,
        'criteria': {
          'media_relevance': {
            'status': mediaStatus,
            'reason': 'visual_signal_supports_text_candidate',
          },
          'description_consistency': {
            'status': descStatus,
            'reason': 'text_and_visual_candidates_align',
          },
          'category_consistency': {
            'status': catStatus,
            'reason': 'declared_category_matches_context',
          },
          'policy_compliance': {
            'status': policyStatus,
            'reason': 'content_policy_moderation_not_implemented',
          },
          'spam_duplicate': {
            'status': spamStatus,
            'reason': 'trusted_report_history_unavailable',
          },
          'metadata_consistency': {
            'status': metaStatus,
            'reason': 'trusted_location_time_and_source_unverified',
          },
          'uncertainty': {
            'status': uncertaintyStatus,
            'reason': 'model_scores_not_calibrated',
          },
        },
        'criteria_total': 7,
        'criteria_not_assessed': 3,
        'review_reasons': [
          'real_world_conditions_not_verified',
          'manual_review_required',
        ],
        'safety_policy': safetyPolicy ??
            {
              'moderation_status': 'pending_validation',
              'requires_manual_review': true,
              'officially_verified': false,
              'automatic_publication': false,
              'automatic_rejection': false,
              'real_world_verification': false,
              'overall_truth_score': null,
              'severity_assessment': null,
            },
        'processing_seconds': 0.42,
      },
    },
  };
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Unit Tests — HybridAssessmentData & AiAssessmentSummary Parser', () {
    test('1 & 2. Parses complete hybrid assessment and all 7 criteria', () {
      final summary = AiAssessmentSummary.fromRow(_fullHybridRow());

      expect(summary.isHybridProvider, isTrue);
      expect(summary.provider, 'hybrid_v1');
      expect(summary.confidence, isNull);
      expect(summary.shouldAutoPublish, isFalse);

      final ha = summary.hybridAssessment;
      expect(ha, isNotNull);
      expect(ha!.engineVersion, '1.0');
      expect(ha.assessmentType, 'experimental_advisory');
      expect(ha.assessmentStatus, 'completed');
      expect(ha.recommendation, 'manual_review');
      expect(ha.reviewRoute, 'standard_review');
      expect(ha.reviewRouteLabel, 'Pemeriksaan standar');
      expect(ha.originalCategory, 'potensi_banjir');
      expect(ha.declaredCategory, 'flood_report');
      expect(ha.contextCandidate, 'flood_report');
      expect(
        ha.categoryMappingCaveat,
        'potensi_banjir_mapped_to_flood_report_not_active_flood',
      );
      expect(ha.processingSeconds, 0.42);
      expect(ha.criteriaTotal, 7);
      expect(ha.criteriaNotAssessed, 3);
      expect(ha.orderedCriteria.length, 7);
      expect(
        ha.orderedCriteria.map((c) => c.key).toList(),
        equals(kHybridCriteriaKeys),
      );
      expect(ha.orderedCriteria[0].statusLabel, 'Mendukung');
      expect(ha.orderedCriteria[1].statusLabel, 'Selaras');
      expect(ha.orderedCriteria[3].statusLabel, 'Belum dinilai');
      expect(ha.orderedCriteria[6].statusLabel, 'Perlu ditinjau');
      expect(ha.safetyPolicyViolated, isFalse);
    });

    test('3. Criteria with not_assessed are never treated as passed', () {
      final summary = AiAssessmentSummary.fromRow(
        _fullHybridRow(outcome: 'pass', decision: 'RELEVANT'),
      );
      final ha = summary.hybridAssessment!;

      final policy = ha.criteria['policy_compliance']!;
      final spam = ha.criteria['spam_duplicate']!;
      final metadata = ha.criteria['metadata_consistency']!;

      expect(policy.isNotAssessed, isTrue);
      expect(policy.isSupportive, isFalse);
      expect(policy.statusLabel, 'Belum dinilai');
      expect(spam.isNotAssessed, isTrue);
      expect(spam.isSupportive, isFalse);
      expect(metadata.isNotAssessed, isTrue);
      expect(metadata.isSupportive, isFalse);
      expect(summary.policyCompliance, 'not_assessed');
      expect(summary.metadataConsistency, 'not_assessed');
      expect(summary.shouldAutoPublish, isFalse);
    });

    test('4. Missing hybrid_assessment does not fabricate compliant/consistent',
        () {
      final summary = AiAssessmentSummary.fromRow({
        'idempotency_key': 'idem_missing',
        'outcome': 'review_required',
        'decision': 'NEEDS_REVIEW',
        'model_version': 'blastsafe-hybrid-v1.0',
        'policy_version': 'v1.0-hybrid-advisory',
        'status': 'fallback_manual',
        'reason_codes': ['HYBRID_AI_SERVER_OFFLINE'],
        'token_usage': {'provider': 'hybrid_v1'},
      });

      expect(summary.isHybridProvider, isTrue);
      expect(summary.hybridAssessment, isNull);
      expect(summary.isAiUnavailable, isTrue);
      expect(summary.policyCompliance, 'not_assessed');
      expect(summary.metadataConsistency, 'not_assessed');
      expect(summary.confidence, isNull);
      expect(summary.shouldAutoPublish, isFalse);
    });

    test('5. Legacy Gemini assessment remains backward compatible', () {
      final summary = AiAssessmentSummary.fromRow({
        'idempotency_key': 'idem_gemini_1',
        'outcome': 'pass',
        'decision': 'RELEVANT',
        'detected_category': 'banjir',
        'confidence': 0.87,
        'analysis_reason': 'Foto genangan sesuai deskripsi banjir.',
        'reason_codes': ['RELEVANT'],
        'model_version': 'gemini-3.5-flash-lite',
        'policy_version': 'v1.1',
        'status': 'completed',
        'created_at': '2026-12-26T08:00:00Z',
        'token_usage': {'promptTokenCount': 120, 'candidatesTokenCount': 45},
      });

      expect(summary.isHybridProvider, isFalse);
      expect(summary.provider, 'gemini');
      expect(summary.hybridAssessment, isNull);
      expect(summary.confidence, 0.87);
      expect(summary.policyCompliance, 'not_assessed');
      expect(summary.metadataConsistency, 'not_assessed');
      expect(summary.displayProviderLabel, 'Gemini Advisory (Legacy)');
    });

    test('6. Malformed JSON or mismatched field types fail safely without crash',
        () {
      final malformedString = AiAssessmentSummary.fromRow({
        'idempotency_key': 12345,
        'outcome': 999,
        'confidence': 'not-a-number',
        'reason_codes': 'not-a-list',
        'token_usage': '{invalid-json',
      });
      expect(malformedString.hybridAssessment, isNull);
      expect(malformedString.confidence, isNull);
      expect(malformedString.shouldAutoPublish, isFalse);

      final mismatchedFields = AiAssessmentSummary.fromRow({
        'idempotency_key': 'idem_bad_types',
        'outcome': 'review_required',
        'model_version': 'blastsafe-hybrid-v1.0',
        'token_usage': {
          'provider': 'hybrid_v1',
          'hybrid_assessment': {
            'engine_version': 10, // wrong type
            'review_route': ['bad'], // wrong type
            'criteria': 'invalid_criteria',
            'review_reasons': 42,
            'safety_policy': 'bad_policy',
            'processing_seconds': 'fast',
          },
        },
      });
      final ha = mismatchedFields.hybridAssessment;
      expect(ha, isNotNull);
      expect(ha!.engineVersion, isNull);
      expect(ha.reviewRouteLabel, 'Pemeriksaan manual admin');
      expect(ha.criteriaNotAssessed, 7);
      expect(ha.processingSeconds, isNull);
      expect(ha.safetyPolicy, isNull);
      expect(ha.safetyPolicyViolated, isTrue);
    });

    test(
      '5B. Hybrid provider detection with malformed JSON never misclassifies as legacy Gemini & enforces all 9 safety fields strictly',
      () {
        // Malformed JSON + hybrid model_version -> tetap hybrid_v1, BUKAN Gemini
        final malformedHybrid = AiAssessmentSummary.fromRow({
          'idempotency_key': 'idem_malformed_hybrid',
          'outcome': 'error',
          'model_version': 'blastsafe-hybrid-v1.0',
          'policy_version': 'hybrid-advisory-v1.0',
          'status': 'fallback_manual',
          'token_usage': '{not-valid-json',
        });
        expect(malformedHybrid.isHybridProvider, isTrue);
        expect(malformedHybrid.provider, 'hybrid_v1');
        expect(
          malformedHybrid.displayProviderLabel,
          'BlastSafe Hybrid AI (hybrid_v1)',
        );
        expect(malformedHybrid.displayProviderLabel.contains('Gemini'), isFalse);
        expect(malformedHybrid.shouldAutoPublish, isFalse);

        // Missing overall_truth_score key (omitted, not null) -> VIOLATED
        final missingTruthKey = AiAssessmentSummary.fromRow(
          _fullHybridRow(
            safetyPolicy: {
              'moderation_status': 'pending_validation',
              'requires_manual_review': true,
              'officially_verified': false,
              'automatic_publication': false,
              'automatic_rejection': false,
              'real_world_verification': false,
              // overall_truth_score omitted intentionally!
              'severity_assessment': null,
            },
          ),
        );
        expect(missingTruthKey.hybridAssessment!.safetyPolicyViolated, isTrue);

        // Missing severity_assessment key (omitted, not null) -> VIOLATED
        final missingSeverityKey = AiAssessmentSummary.fromRow(
          _fullHybridRow(
            safetyPolicy: {
              'moderation_status': 'pending_validation',
              'requires_manual_review': true,
              'officially_verified': false,
              'automatic_publication': false,
              'automatic_rejection': false,
              'real_world_verification': false,
              'overall_truth_score': null,
              // severity_assessment omitted intentionally!
            },
          ),
        );
        expect(
          missingSeverityKey.hybridAssessment!.safetyPolicyViolated,
          isTrue,
        );

        // Wrong type on bool field ('false' string instead of bool false) -> VIOLATED
        final wrongBoolType = AiAssessmentSummary.fromRow(
          _fullHybridRow(
            safetyPolicy: {
              'moderation_status': 'pending_validation',
              'requires_manual_review': true,
              'officially_verified': 'false',
              'automatic_publication': false,
              'automatic_rejection': false,
              'real_world_verification': false,
              'overall_truth_score': null,
              'severity_assessment': null,
            },
          ),
        );
        expect(wrongBoolType.hybridAssessment!.safetyPolicyViolated, isTrue);

        // Missing safety_policy altogether -> VIOLATED
        final rowNoPolicy = _fullHybridRow();
        ((rowNoPolicy['token_usage'] as Map)['hybrid_assessment'] as Map)
            .remove('safety_policy');
        final missingPolicy = AiAssessmentSummary.fromRow(rowNoPolicy);
        expect(missingPolicy.hybridAssessment!.safetyPolicyViolated, isTrue);

        // Recommendation changed from manual_review -> VIOLATED
        final rowBadRec = _fullHybridRow();
        ((rowBadRec['token_usage'] as Map)['hybrid_assessment']
            as Map)['recommendation'] = 'auto_publish';
        final badRec = AiAssessmentSummary.fromRow(rowBadRec);
        expect(badRec.hybridAssessment!.safetyPolicyViolated, isTrue);
      },
    );

    test('7, 8, 9. Null confidence, unknown criterion status, unknown route',
        () {
      final summary = AiAssessmentSummary.fromRow(
        _fullHybridRow(
          reviewRoute: 'mystery_route_xyz',
          mediaStatus: 'experimental_unknown_flag',
        ),
      );
      expect(summary.confidence, isNull);
      expect(
        summary.hybridAssessment!.reviewRouteLabel,
        'Pemeriksaan manual admin',
      );
      final mediaCrit = summary.hybridAssessment!.criteria['media_relevance']!;
      expect(mediaCrit.statusLabel, 'Belum dapat dinilai');
      expect(mediaCrit.isSupportive, isFalse);

      // Cek semua mapping review route resmi
      expect(
        HybridAssessmentData.mapReviewRouteLabel('standard_review'),
        'Pemeriksaan standar',
      );
      expect(
        HybridAssessmentData.mapReviewRouteLabel('discrepancy_review'),
        'Pemeriksaan ketidaksesuaian',
      );
      expect(
        HybridAssessmentData.mapReviewRouteLabel('evidence_review'),
        'Pemeriksaan bukti visual',
      );
      expect(
        HybridAssessmentData.mapReviewRouteLabel('context_review'),
        'Pemeriksaan konteks laporan',
      );
      expect(
        HybridAssessmentData.mapReviewRouteLabel('input_review'),
        'Pemeriksaan data laporan',
      );
      expect(
        HybridAssessmentData.mapReviewRouteLabel('engine_error_review'),
        'Analisis AI belum tersedia',
      );
    });

    test('13 & 14. Safety policy violation detected & blocks auto-publish', () {
      final unsafe = AiAssessmentSummary.fromRow(
        _fullHybridRow(
          outcome: 'pass',
          decision: 'RELEVANT',
          safetyPolicy: {
            'moderation_status': 'published',
            'requires_manual_review': false,
            'officially_verified': true,
            'automatic_publication': true,
            'automatic_rejection': false,
            'real_world_verification': true,
            'overall_truth_score': 0.99,
            'severity_assessment': 'high',
          },
        ),
      );
      expect(unsafe.hybridAssessment!.safetyPolicyViolated, isTrue);
      expect(unsafe.shouldAutoPublish, isFalse);
    });
  });

  group('Widget Tests — Admin Detail, Admin List, Citizen Status', () {
    Future<void> pumpDetail(
      WidgetTester tester, {
      required ModerationQueueItem item,
      required _FakeModerationRepo repo,
    }) async {
      final modCtrl = AdminModerationController(repository: repo);
      final authCtrl = AuthController(
        repository: _FakeAuthRepo(
          const UserSession(
            role: AccessRole.admin,
            userId: 'admin_1',
            displayName: 'Admin Uji',
            email: 'admin@test.local',
            emailVerified: true,
          ),
        ),
      );
      await authCtrl.initialize();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: modCtrl),
            ChangeNotifierProvider.value(value: authCtrl),
          ],
          child: MaterialApp(
            home: ReportAiReviewDetailScreen(item: item),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      '1, 2, 3, 7, 10, 14. Admin detail renders Hybrid AI 7 criteria, caveat, no 0%, no auto-publish',
      (tester) async {
        final repo = _FakeModerationRepo();
        final summary = AiAssessmentSummary.fromRow(_fullHybridRow());
        final item = ModerationQueueItem(
          post: _makePost(state: PublicationState.pendingAdmin),
          aiAssessment: summary,
        );

        await pumpDetail(tester, item: item, repo: repo);

        expect(find.text('Analisis AI BlastSafe'), findsOneWidget);
        expect(find.text('Pemeriksaan standar'), findsOneWidget);
        expect(
          find.textContaining('bukan indikator tingkat bahaya banjir'),
          findsOneWidget,
        );
        expect(find.text('BlastSafe Hybrid AI (hybrid_v1)'), findsOneWidget);
        expect(find.text('Tinjauan Manual Admin'), findsOneWidget);
        // Category mapping caveat for potensi_banjir
        expect(
          find.textContaining('tidak berarti banjir sedang terjadi'),
          findsOneWidget,
        );
        // All 7 criteria visible
        expect(find.text('1. Relevansi media'), findsOneWidget);
        expect(find.text('2. Konsistensi deskripsi'), findsOneWidget);
        expect(find.text('3. Kesesuaian kategori'), findsOneWidget);
        expect(find.text('4. Kepatuhan kebijakan'), findsOneWidget);
        expect(find.text('5. Spam dan duplikasi'), findsOneWidget);
        expect(find.text('6. Konsistensi metadata'), findsOneWidget);
        expect(find.text('7. Ketidakpastian'), findsOneWidget);
        expect(find.text('Mendukung'), findsOneWidget);
        expect(find.text('Selaras'), findsNWidgets(2));
        expect(find.text('Belum dinilai'), findsNWidgets(3));
        expect(find.text('Perlu ditinjau'), findsOneWidget);
        // Null confidence must NEVER render 0%
        expect(find.text('0%'), findsNothing);
        // No automatic publication triggered by rendering UI
        expect(repo.approveCalls, 0);
      },
    );

    testWidgets(
      '8, 9, 13. Admin detail renders unknown status, unknown route, and safety policy violation banner',
      (tester) async {
        final repo = _FakeModerationRepo();
        final summary = AiAssessmentSummary.fromRow(
          _fullHybridRow(
            reviewRoute: 'unknown_route_v9',
            mediaStatus: 'weird_status',
            caveat: 'cuaca_ekstrem_mapped_to_weather_report_severity_unverified',
            safetyPolicy: {
              'moderation_status': 'pending_validation',
              'requires_manual_review': false,
              'officially_verified': false,
              'automatic_publication': true,
              'automatic_rejection': false,
              'real_world_verification': false,
              'overall_truth_score': null,
              'severity_assessment': null,
            },
          ),
        );
        final item = ModerationQueueItem(
          post: _makePost(category: ReportCategory.cuacaEkstrem),
          aiAssessment: summary,
        );

        await pumpDetail(tester, item: item, repo: repo);

        expect(find.text('Peringatan Keselamatan'), findsOneWidget);
        expect(
          find.textContaining('Peringatan Kebijakan Keselamatan'),
          findsOneWidget,
        );
        expect(find.text('Pemeriksaan manual admin'), findsOneWidget);
        expect(find.text('Belum dapat dinilai'), findsOneWidget);
        expect(
          find.textContaining('tingkat ekstrem belum diverifikasi AI'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '5. Admin detail renders Legacy Gemini assessment with confidence bar',
      (tester) async {
        final repo = _FakeModerationRepo();
        final legacy = AiAssessmentSummary.fromRow({
          'idempotency_key': 'idem_gem',
          'outcome': 'pass',
          'decision': 'RELEVANT',
          'detected_category': 'banjir',
          'confidence': 0.84,
          'analysis_reason': 'Terlihat genangan air di jalan.',
          'reason_codes': ['RELEVANT'],
          'model_version': 'gemini-3.5-flash-lite',
          'policy_version': 'v1.1',
          'status': 'completed',
          'created_at': '2026-12-26T08:00:00Z',
        });
        final item = ModerationQueueItem(
          post: _makePost(category: ReportCategory.banjir),
          aiAssessment: legacy,
        );

        await pumpDetail(tester, item: item, repo: repo);

        expect(find.text('Gemini Advisory (Legacy)'), findsOneWidget);
        expect(find.text('Relevan'), findsOneWidget);
        expect(find.text('84%'), findsOneWidget);
        expect(find.text('Terlihat genangan air di jalan.'), findsOneWidget);
      },
    );

    testWidgets(
      '11. Admin detail renders AI unavailable fallback cleanly without raw error leaks',
      (tester) async {
        final repo = _FakeModerationRepo();
        final unavailable = AiAssessmentSummary.fromRow({
          'idempotency_key': 'idem_off',
          'outcome': 'error',
          'decision': 'NEEDS_REVIEW',
          'reason_codes': ['HYBRID_AI_SERVER_OFFLINE'],
          'model_version': 'blastsafe-hybrid-v1.0',
          'policy_version': 'v1.0-hybrid-advisory',
          'status': 'fallback_manual',
          'created_at': '2026-12-28T10:10:00Z',
          'token_usage': {'provider': 'hybrid_v1'},
        });
        final item = ModerationQueueItem(
          post: _makePost(state: PublicationState.pendingValidation),
          aiAssessment: unavailable,
        );

        await pumpDetail(tester, item: item, repo: repo);

        expect(find.text('AI Belum Tersedia'), findsOneWidget);
        expect(find.text('Analisis AI belum tersedia'), findsOneWidget);
        expect(
          find.textContaining('Layanan analisis AI sedang tidak tersedia'),
          findsNWidgets(2), // Banner + translated reason
        );
        expect(find.textContaining('HYBRID_AI_SERVER_OFFLINE'), findsNothing);
      },
    );

    testWidgets(
      '12. Citizen report status shows honest messages for uploading, pending_validation, pending_admin without leaking internals',
      (tester) async {
        // uploading
        await tester.pumpWidget(
          MaterialApp(
            home: ReportModerationStatusScreen(
              post: _makePost(state: PublicationState.uploading),
              uploadProgress: 0.5,
            ),
          ),
        );
        expect(find.text('Media Sedang Diunggah'), findsOneWidget);
        expect(find.text('Media sedang diunggah.'), findsOneWidget);
        expect(find.text('Lihat Postingan Dipublikasikan'), findsNothing);

        // pending_validation (AI unavailable safe messaging)
        await tester.pumpWidget(
          MaterialApp(
            home: ReportModerationStatusScreen(
              post: _makePost(state: PublicationState.pendingValidation),
            ),
          ),
        );
        expect(
          find.textContaining('Laporan menunggu analisis atau pemeriksaan'),
          findsOneWidget,
        );
        expect(
          find.textContaining('tetap tersimpan dan dapat diperiksa oleh admin'),
          findsNWidgets(2),
        );
        expect(find.textContaining('Lolos Pemeriksaan AI'), findsNothing);

        // pending_admin
        await tester.pumpWidget(
          MaterialApp(
            home: ReportModerationStatusScreen(
              post: _makePost(state: PublicationState.pendingAdmin),
            ),
          ),
        );
        expect(
          find.text('Laporan sedang menunggu pemeriksaan admin.'),
          findsOneWidget,
        );
        expect(find.text('Lihat Postingan Dipublikasikan'), findsNothing);
        expect(find.textContaining('standard_review'), findsNothing);
        expect(find.textContaining('hybrid_assessment'), findsNothing);
      },
    );

    testWidgets(
      '12 & 15. AdminReportsScreen handles loading state, repository error state, and pending_admin hybrid card',
      (tester) async {
        // 15a. Loading state
        final completer = Completer<List<ModerationQueueItem>>();
        final loadingRepo = _FakeModerationRepo(
          onFetchQueue: () => completer.future,
        );
        final loadingCtrl = AdminModerationController(repository: loadingRepo);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: loadingCtrl,
            child: const MaterialApp(home: AdminReportsScreen()),
          ),
        );
        await tester.pump(); // postFrameCallback starts loadAll
        await tester.pump(const Duration(milliseconds: 50));
        expect(loadingCtrl.isLoading, isTrue);

        // Complete with pending_admin hybrid item
        completer.complete([
          ModerationQueueItem(
            post: _makePost(state: PublicationState.pendingAdmin),
            aiAssessment: AiAssessmentSummary.fromRow(_fullHybridRow()),
          ),
        ]);
        await tester.pumpAndSettle();

        expect(loadingCtrl.manualReviewQueue.length, 1);
        expect(loadingCtrl.publishedItems, isEmpty);
        await tester.scrollUntilVisible(
          find.text('AI: Pemeriksaan standar'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('AI: Pemeriksaan standar'), findsOneWidget);
        expect(
          find.textContaining(
            'Perlu pemeriksaan admin · 3/7 kriteria belum dinilai',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '15b. AdminReportsScreen renders repository error banner and retry button',
      (tester) async {
        final errorRepo = _FakeModerationRepo(
          onFetchQueue: () async => throw Exception('Network timeout'),
        );
        final errorCtrl = AdminModerationController(repository: errorRepo);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: errorCtrl,
            child: const MaterialApp(home: AdminReportsScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(errorCtrl.errorMessage, 'Gagal memuat antrean moderasi.');
        await tester.scrollUntilVisible(
          find.text('Gagal memuat antrean moderasi.'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Gagal memuat antrean moderasi.'), findsOneWidget);
        expect(find.text('Coba Lagi'), findsOneWidget);
      },
    );

    testWidgets(
      '5F. AdminReportsScreen renders empty state cleanly in Dark Mode without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final emptyRepo = _FakeModerationRepo(onFetchQueue: () async => []);
        final emptyCtrl = AdminModerationController(repository: emptyRepo);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: emptyCtrl,
            child: MaterialApp(
              theme: ThemeData.dark(useMaterial3: true),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 720),
                  textScaler: TextScaler.linear(1.25),
                ),
                child: AdminReportsScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Antrean Kosong'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Antrean Kosong'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '5F. ReportAiReviewDetailScreen renders Hybrid 7 criteria on 320px Dark Mode at 1.25x text scale without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final repo = _FakeModerationRepo();
        final summary = AiAssessmentSummary.fromRow(_fullHybridRow());
        final item = ModerationQueueItem(
          post: _makePost(state: PublicationState.pendingAdmin),
          aiAssessment: summary,
        );
        final modCtrl = AdminModerationController(repository: repo);
        final authCtrl = AuthController(
          repository: _FakeAuthRepo(
            const UserSession(
              role: AccessRole.admin,
              userId: 'admin_1',
              displayName: 'Admin Uji',
              email: 'admin@test.local',
              emailVerified: true,
            ),
          ),
        );
        await authCtrl.initialize();

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: modCtrl),
              ChangeNotifierProvider.value(value: authCtrl),
            ],
            child: MaterialApp(
              theme: ThemeData.dark(useMaterial3: true),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 720),
                  textScaler: TextScaler.linear(1.25),
                ),
                child: ReportAiReviewDetailScreen(item: item),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Analisis AI BlastSafe'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Analisis AI BlastSafe'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Tujuh Kriteria Analisis'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Tujuh Kriteria Analisis'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
