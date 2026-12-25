// lib/features/admin/moderation/admin_moderation_repository.dart
// Abstraksi repository AI Moderation & Admin Moderation Center.

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../app/configuration/app_config.dart';
import '../../../core/models/blast_models.dart';
import '../../../services/database_service.dart';
import '../../forum/forum_models.dart';
import '../../moderation_status/moderation_models.dart';
import '../../public_data/public_data_repository.dart';

abstract class AdminModerationRepository {
  Future<List<ModerationQueueItem>> fetchModerationQueue();
  Future<List<ReportedCommentItem>> fetchReportedComments();
  Future<List<ModerationActionRecord>> fetchModerationHistory();

  Future<ModerationQueueItem> runAiEvaluation({
    required ModerationQueueItem item,
  });

  Future<void> approvePublication({
    required String reportId,
    required String actorId,
    required String reason,
  });

  Future<void> officialVerify({
    required String reportId,
    required String actorId,
    required String evidenceNote,
  });

  Future<void> rejectReport({
    required String reportId,
    required String actorId,
    required String reason,
  });

  Future<void> removeReport({
    required String reportId,
    required String actorId,
    required String reason,
  });

  Future<void> moderateComment({
    required ReportedCommentItem comment,
    required String actorId,
    required bool remove,
    required String reason,
  });
}

class SupabaseAdminModerationRepository implements AdminModerationRepository {
  final DatabaseService _db;

  SupabaseAdminModerationRepository({DatabaseService? db})
      : _db = db ?? DatabaseService();

  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<List<ModerationQueueItem>> fetchModerationQueue() async {
    final items = <ModerationQueueItem>[];
    try {
      final rows = await _client
          .from('report_capture_metadata')
          .select()
          .order('created_at', ascending: false);

      for (final raw in (rows as List)) {
        final m = Map<String, dynamic>.from(raw as Map);
        final state = switch (m['publication_state']?.toString()) {
          'draft' => PublicationState.draft,
          'uploading' => PublicationState.uploading,
          'reviewing_ai' => PublicationState.reviewingAi,
          'pending_validation' => PublicationState.pendingValidation,
          'pending_admin' => PublicationState.pendingAdmin,
          'published' => PublicationState.published,
          'rejected' => PublicationState.rejected,
          'removed' => PublicationState.removed,
          _ => PublicationState.pendingValidation,
        };
        if (state == PublicationState.uploading ||
            state == PublicationState.draft) {
          continue;
        }
        String? mediaUrl = m['media_object_key']?.toString();
        if (mediaUrl != null && !mediaUrl.startsWith('http')) {
          try {
            mediaUrl = await _client.storage
                .from('report_media_private')
                .createSignedUrl(mediaUrl, 3600);
          } catch (_) {}
        }
        final post = ForumPost(
          id: m['report_id'].toString(),
          authorId: m['author_id']?.toString(),
          authorName: 'Warga',
          authorUsername: 'warga',
          authorEmailVerified: true,
          description: m['description']?.toString() ?? '',
          location: m['location_label']?.toString() ?? 'Bandar Lampung',
          createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ??
              DateTime.now(),
          category: ReportCategory.fromString(m['category']?.toString()),
          publicationState: state,
          publicationSource: switch (m['publication_source']?.toString()) {
            'ai' => PublicationSource.ai,
            'admin' => PublicationSource.admin,
            _ => PublicationSource.none,
          },
          officialVerification:
              m['official_verification']?.toString() == 'verified'
                  ? OfficialVerification.verified
                  : OfficialVerification.unverified,
          mediaUrl: mediaUrl,
          isVideo: m['is_video'] == true,
          lat: (m['incident_lat'] as num?)?.toDouble(),
          lng: (m['incident_lng'] as num?)?.toDouble(),
          districtId: m['district_id']?.toString(),
          rejectionReason: m['rejection_reason']?.toString(),
        );
        items.add(
          ModerationQueueItem(
            post: post,
            captureLat: (m['capture_lat'] as num?)?.toDouble(),
            captureLng: (m['capture_lng'] as num?)?.toDouble(),
            captureAccuracyMeters: (m['capture_accuracy_m'] as num?)?.toDouble(),
          ),
        );
      }
    } catch (_) {}

    final existingIds = items.map((e) => e.post.id).toSet();
    final legacyReports = await _db.getReports();
    for (final r in legacyReports) {
      if (existingIds.contains(r.id)) continue;
      final pubItem = PublicReportItem.fromLegacy(r);
      items.add(
        ModerationQueueItem(
          post: ForumPost.fromPublicReport(pubItem),
          captureLat: pubItem.lat,
          captureLng: pubItem.lng,
        ),
      );
    }
    return items;
  }

  @override
  Future<List<ReportedCommentItem>> fetchReportedComments() async {
    try {
      final res = await _client
          .from('abuse_reports')
          .select('id, target_id, reason, state, created_at')
          .eq('target_type', 'comment')
          .order('created_at', ascending: false);

      return (res as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        return ReportedCommentItem(
          abuseReportId: m['id'].toString(),
          commentId: m['target_id'].toString(),
          reportId: '',
          commentBody: 'Komentar dilaporkan (#${m['target_id']})',
          commentAuthorName: 'Warga',
          abuseReason: m['reason']?.toString() ?? '',
          state: m['state']?.toString() ?? 'open',
          createdAt:
              DateTime.tryParse(m['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<List<ModerationActionRecord>> fetchModerationHistory() async {
    try {
      final res = await _client
          .from('moderation_actions')
          .select()
          .order('created_at', ascending: false)
          .limit(50);

      return (res as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        return ModerationActionRecord(
          id: m['id'].toString(),
          reportId: m['report_id'].toString(),
          actorName: m['actor_id'].toString(),
          action: m['action'].toString(),
          reason: m['reason']?.toString() ?? '',
          evidenceNote: m['evidence_note']?.toString(),
          createdAt:
              DateTime.tryParse(m['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<ModerationQueueItem> runAiEvaluation({
    required ModerationQueueItem item,
  }) async {
    // Fail-closed: jika AI belum dikonfigurasi, JANGAN auto-pass!
    if (!AppConfig.aiModerationEnabled) {
      return item.copyWith(
        post: item.post.copyWith(
          publicationState: PublicationState.pendingValidation,
          publicationSource: PublicationSource.none,
        ),
        aiAssessment: AiAssessmentSummary(
          idempotencyKey: item.post.id,
          outcome: AiAssessmentOutcome.error,
          mediaRelevance: 'uncertain',
          descriptionConsistency: 'uncertain',
          categoryConsistency: 'uncertain',
          policyCompliance: 'compliant',
          spamOrDuplicate: 'clean',
          metadataConsistency: 'consistent',
          uncertaintyFlag: true,
          reasonCodes: const ['AI_PROVIDER_NOT_CONFIGURED'],
          modelVersion: 'none',
          policyVersion: 'v1.0',
          evaluatedAt: DateTime.now(),
        ),
      );
    }

    try {
      final response = await _client.functions.invoke(
        'ai-moderate-report',
        body: {'reportId': item.post.id},
      );
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw Exception('Invalid AI response');
      }
      final outcomeStr = data['outcome']?.toString() ?? 'error';
      final outcome = switch (outcomeStr) {
        'pass' => AiAssessmentOutcome.pass,
        'review_required' => AiAssessmentOutcome.reviewRequired,
        'timeout' => AiAssessmentOutcome.timeout,
        _ => AiAssessmentOutcome.error,
      };
      final targetState = outcome == AiAssessmentOutcome.pass
          ? PublicationState.published
          : (outcome == AiAssessmentOutcome.reviewRequired
              ? PublicationState.pendingAdmin
              : PublicationState.pendingValidation);

      // Hormati keputusan admin jika sudah rejected/removed (anti-race condition)
      if (item.post.publicationState == PublicationState.rejected ||
          item.post.publicationState == PublicationState.removed) {
        return item;
      }

      return item.copyWith(
        post: item.post.copyWith(
          publicationState: targetState,
          publicationSource: targetState == PublicationState.published
              ? PublicationSource.ai
              : PublicationSource.none,
        ),
      );
    } catch (_) {
      return item.copyWith(
        post: item.post.copyWith(
          publicationState: PublicationState.pendingValidation,
        ),
      );
    }
  }

  @override
  Future<void> approvePublication({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'admin_moderate_report',
        params: {
          'p_report_id': reportId,
          'p_action': 'publish_manual',
          'p_reason': reason,
        },
      );
    } catch (_) {}
  }

  @override
  Future<void> officialVerify({
    required String reportId,
    required String actorId,
    required String evidenceNote,
  }) async {
    try {
      await _client.rpc(
        'admin_moderate_report',
        params: {
          'p_report_id': reportId,
          'p_action': 'official_verify',
          'p_reason': evidenceNote,
          'p_evidence_note': evidenceNote,
        },
      );
    } catch (_) {
      await _db.verifyReport(reportId);
    }
  }

  @override
  Future<void> rejectReport({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'admin_moderate_report',
        params: {
          'p_report_id': reportId,
          'p_action': 'reject',
          'p_reason': reason,
        },
      );
    } catch (_) {}
  }

  @override
  Future<void> removeReport({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'admin_moderate_report',
        params: {
          'p_report_id': reportId,
          'p_action': 'remove',
          'p_reason': reason,
        },
      );
    } catch (_) {
      await _db.deleteReport(reportId);
    }
  }

  @override
  Future<void> moderateComment({
    required ReportedCommentItem comment,
    required String actorId,
    required bool remove,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'admin_moderate_comment',
        params: {
          'p_comment_id': comment.commentId,
          'p_action': remove ? 'remove_comment' : 'keep_comment',
          'p_reason': reason,
        },
      );
      await _client
          .from('abuse_reports')
          .update({'state': remove ? 'resolved' : 'dismissed', 'reviewer_id': actorId})
          .eq('id', comment.abuseReportId);
    } catch (_) {}
  }
}
