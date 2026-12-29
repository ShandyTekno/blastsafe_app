// lib/features/admin/moderation/admin_moderation_repository.dart
// Abstraksi repository AI Moderation & Admin Moderation Center.

import 'dart:convert';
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
    final rows = await _client
        .rpc('admin_get_moderation_queue')
        .timeout(const Duration(seconds: 12));

    final rawList = (rows as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((m) {
      final st = m['publication_state']?.toString();
      return st != 'uploading' && st != 'draft';
    }).toList();

    final signedUrls = await Future.wait(
      rawList.map((m) async {
        final rawKey = m['media_object_key']?.toString();
        if (rawKey == null || rawKey.isEmpty) return null;
        if (rawKey.startsWith('http')) return rawKey;
        try {
          return await _client.storage
              .from('report_media_private')
              .createSignedUrl(rawKey, 3600)
              .timeout(const Duration(seconds: 6));
        } catch (_) {
          return null;
        }
      }),
    );

    final reportIds =
        rawList.map((m) => m['report_id'].toString()).toList();
    final assessmentsByReport = <String, AiAssessmentSummary>{};
    if (reportIds.isNotEmpty) {
      try {
        final aiRows = await _client
            .from('ai_assessments')
            .select(
              'report_id, idempotency_key, outcome, reason_codes, model_version, policy_version, created_at, decision, detected_category, confidence, analysis_reason, status, token_usage',
            )
            .inFilter('report_id', reportIds)
            .order('created_at', ascending: false);
        for (final raw in (aiRows as List)) {
          final map = Map<String, dynamic>.from(raw as Map);
          final rid = map['report_id']?.toString() ?? '';
          if (rid.isNotEmpty && !assessmentsByReport.containsKey(rid)) {
            assessmentsByReport[rid] = AiAssessmentSummary.fromRow(map);
          }
        }
      } catch (_) {
        // Non-fatal: antrean moderasi tetap tampil meski ai_assessments gagal dimuat.
      }
    }

    for (var i = 0; i < rawList.length; i++) {
      final m = rawList[i];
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
      final post = ForumPost(
        id: m['report_id'].toString(),
        authorId: m['author_id']?.toString(),
        authorName: m['author_name']?.toString() ?? 'Warga',
        authorUsername: m['author_username']?.toString() ?? 'warga',
        authorAvatarUrl: m['author_avatar_url']?.toString(),
        authorEmailVerified: m['author_email_verified'] == true,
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
        mediaUrl: signedUrls[i],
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
          aiAssessment: assessmentsByReport[post.id],
        ),
      );
    }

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
          .select('id, target_type, target_id, reason, state, created_at')
          .inFilter('target_type', ['comment', 'report'])
          .eq('state', 'open')
          .order('created_at', ascending: false);

      final rows = (res as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (rows.isEmpty) return [];

      final commentIds = rows
          .where((r) => r['target_type'] == 'comment')
          .map((r) => r['target_id'].toString())
          .toSet()
          .toList();
      final reportIds = rows
          .where((r) => r['target_type'] == 'report')
          .map((r) => r['target_id'].toString())
          .toSet()
          .toList();

      final commentBodies = <String, Map<String, String>>{};
      if (commentIds.isNotEmpty) {
        try {
          final cRows = await _client
              .from('report_comments')
              .select('id, report_id, body')
              .inFilter('id', commentIds);
          for (final raw in (cRows as List)) {
            final cm = Map<String, dynamic>.from(raw as Map);
            commentBodies[cm['id'].toString()] = {
              'body': cm['body']?.toString() ?? '',
              'report_id': cm['report_id']?.toString() ?? '',
            };
          }
        } catch (_) {}
      }

      final reportDescs = <String, String>{};
      if (reportIds.isNotEmpty) {
        try {
          final rRows = await _client
              .from('report_capture_metadata')
              .select('report_id, description')
              .inFilter('report_id', reportIds);
          for (final raw in (rRows as List)) {
            final rm = Map<String, dynamic>.from(raw as Map);
            reportDescs[rm['report_id'].toString()] =
                rm['description']?.toString() ?? '';
          }
        } catch (_) {}

        final missingIds = reportIds
            .where((id) => (reportDescs[id] ?? '').trim().isEmpty)
            .toList();
        if (missingIds.isNotEmpty) {
          try {
            final legRows = await _client
                .from('laporan')
                .select('id, deskripsi')
                .inFilter('id', missingIds);
            for (final raw in (legRows as List)) {
              final lm = Map<String, dynamic>.from(raw as Map);
              reportDescs[lm['id'].toString()] =
                  lm['deskripsi']?.toString() ?? '';
            }
          } catch (_) {}
        }
      }

      return rows.map((m) {
        final targetType = m['target_type']?.toString() ?? 'comment';
        final targetId = m['target_id'].toString();
        final isReport = targetType == 'report';
        final bodyPreview = isReport
            ? (reportDescs[targetId]?.isNotEmpty == true
                ? reportDescs[targetId]!
                : 'Postingan dilaporkan (#$targetId)')
            : (commentBodies[targetId]?['body']?.isNotEmpty == true
                ? commentBodies[targetId]!['body']!
                : 'Komentar dilaporkan (#$targetId)');

        return ReportedCommentItem(
          abuseReportId: m['id'].toString(),
          commentId: isReport ? '' : targetId,
          reportId: isReport ? targetId : '',
          commentBody: bodyPreview,
          commentAuthorName: isReport ? 'Postingan Warga' : 'Komentar Warga',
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
      final res = await _client.rpc('admin_get_moderation_history');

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
    // Fail-closed: jika AI belum dikonfigurasi, JANGAN auto-pass dan jangan hardcode compliant!
    if (!AppConfig.aiModerationEnabled) {
      return item.copyWith(
        post: item.post.copyWith(
          publicationState: PublicationState.pendingValidation,
          publicationSource: PublicationSource.none,
          officialVerification: OfficialVerification.unverified,
        ),
        aiAssessment: AiAssessmentSummary(
          idempotencyKey: item.post.id,
          outcome: AiAssessmentOutcome.error,
          mediaRelevance: 'not_assessed',
          descriptionConsistency: 'not_assessed',
          categoryConsistency: 'not_assessed',
          policyCompliance: 'not_assessed',
          spamOrDuplicate: 'not_assessed',
          metadataConsistency: 'not_assessed',
          uncertaintyFlag: true,
          reasonCodes: const ['AI_PROVIDER_NOT_CONFIGURED'],
          modelVersion: 'none',
          policyVersion: 'v1.0',
          evaluatedAt: DateTime.now(),
          status: 'fallback_manual',
        ),
      );
    }

    try {
      final response = await _client.functions
          .invoke(
            'ai-moderate-report',
            body: {
              'report_id': item.post.id,
              'idempotency_key': 'idem_${item.post.id}',
            },
          )
          .timeout(const Duration(seconds: 28));

      final raw = response.data;
      Map<String, dynamic>? data;
      if (raw is Map<String, dynamic>) {
        data = raw;
      } else if (raw is Map) {
        data = Map<String, dynamic>.from(raw);
      } else if (raw is String && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          data = Map<String, dynamic>.from(decoded);
        }
      }
      if (data == null) {
        throw Exception('Respons server AI tidak valid.');
      }

      if (data['ok'] == false) {
        throw Exception(
          data['code']?.toString() ?? 'Pemeriksaan AI ditolak server.',
        );
      }

      // Hormati keputusan admin jika sudah rejected/removed/published
      if (item.post.publicationState == PublicationState.rejected ||
          item.post.publicationState == PublicationState.removed ||
          item.post.publicationState == PublicationState.published) {
        return item;
      }

      // Jika server melewati pemanggilan (mis. AI_MODERATION_DISABLED) atau sedang berjalan,
      // JANGAN memalsukan assessment NEEDS_REVIEW di memori.
      if (data['skipped'] == true) {
        final reason = data['reason_code']?.toString() ??
            data['code']?.toString() ??
            'AI_MODERATION_SKIPPED';
        throw Exception('Pemeriksaan AI dilewati server ($reason).');
      }
      if (data['in_progress'] == true) {
        throw Exception(
          'Pemeriksaan AI sedang berjalan; muat ulang sebentar lagi.',
        );
      }

      // Muat baris ai_assessments aktual yang tersimpan melalui RLS agar
      // token_usage.hybrid_assessment terbaca lengkap dan jujur.
      AiAssessmentSummary? summary;
      try {
        final savedRow = await _client
            .from('ai_assessments')
            .select(
              'report_id, idempotency_key, outcome, reason_codes, model_version, policy_version, created_at, decision, detected_category, confidence, analysis_reason, status, token_usage',
            )
            .eq('report_id', item.post.id)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle()
            .timeout(const Duration(seconds: 6));
        if (savedRow != null) {
          summary = AiAssessmentSummary.fromRow(
            Map<String, dynamic>.from(savedRow),
          );
        }
      } catch (_) {
        // Fallback ke payload respons Edge Function jika read-back sementara gagal.
      }

      if (summary == null) {
        final rawAssessment = data['assessment'];
        if (rawAssessment is! Map) {
          throw Exception('Data assessment belum tersedia dari server.');
        }
        final assessmentMap = Map<String, dynamic>.from(rawAssessment);
        final decision = assessmentMap['decision']?.toString();
        if (decision == null || decision.isEmpty) {
          throw Exception('Keputusan AI kosong dari server.');
        }
        final isFallback = data['fallback_manual'] == true;
        final tokenUsage = assessmentMap['token_usage'] ?? data['token_usage'];
        summary = AiAssessmentSummary.fromRow({
          ...assessmentMap,
          'idempotency_key': 'idem_${item.post.id}',
          'outcome': isFallback
              ? 'error'
              : (decision == 'RELEVANT' ? 'pass' : 'review_required'),
          'reason_codes': [
            if (data['reason_code'] != null) data['reason_code'].toString(),
            decision,
          ],
          'status': assessmentMap['status']?.toString() ??
              (isFallback ? 'fallback_manual' : 'completed'),
          if (tokenUsage != null) 'token_usage': tokenUsage,
        });
      }

      final committedState = data['publication_state']?.toString();
      // Safety gate: provider hybrid_v1 TIDAK PERNAH auto-publish.
      final allowAutoPublish = !summary.isHybridProvider &&
          committedState == 'published' &&
          data['auto_published'] == true;

      final nextState = allowAutoPublish
          ? PublicationState.published
          : (committedState == 'pending_admin'
              ? PublicationState.pendingAdmin
              : PublicationState.pendingValidation);

      return item.copyWith(
        post: item.post.copyWith(
          publicationState: nextState,
          publicationSource:
              allowAutoPublish ? PublicationSource.ai : PublicationSource.none,
          officialVerification: OfficialVerification.unverified,
        ),
        aiAssessment: summary,
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['code']?.toString() : null;
      throw Exception(
        'Edge Function error HTTP ${e.status}${code != null ? ' ($code)' : ''}',
      );
    }
  }

  @override
  Future<void> approvePublication({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {
    await _client.rpc(
      'admin_moderate_report',
      params: {
        'p_report_id': reportId,
        'p_action': 'publish_manual',
        'p_reason': reason,
      },
    );
  }

  @override
  Future<void> officialVerify({
    required String reportId,
    required String actorId,
    required String evidenceNote,
  }) async {
    await _client.rpc(
      'admin_moderate_report',
      params: {
        'p_report_id': reportId,
        'p_action': 'official_verify',
        'p_reason': evidenceNote,
        'p_evidence_note': evidenceNote,
      },
    );
  }

  @override
  Future<void> rejectReport({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {
    await _client.rpc(
      'admin_moderate_report',
      params: {
        'p_report_id': reportId,
        'p_action': 'reject',
        'p_reason': reason,
      },
    );
  }

  @override
  Future<void> removeReport({
    required String reportId,
    required String actorId,
    required String reason,
  }) async {
    await _client.rpc(
      'admin_moderate_report',
      params: {
        'p_report_id': reportId,
        'p_action': 'remove',
        'p_reason': reason,
      },
    );
  }

  @override
  Future<void> moderateComment({
    required ReportedCommentItem comment,
    required String actorId,
    required bool remove,
    required String reason,
  }) async {
    if (comment.reportId.isNotEmpty) {
      if (remove) {
        await removeReport(
          reportId: comment.reportId,
          actorId: actorId,
          reason: reason,
        );
      }
    } else {
      await _client.rpc(
        'admin_moderate_comment',
        params: {
          'p_comment_id': comment.commentId,
          'p_action': remove ? 'remove_comment' : 'keep_comment',
          'p_reason': reason,
        },
      );
    }
    await _client
        .from('abuse_reports')
        .update({'state': remove ? 'resolved' : 'dismissed', 'reviewer_id': actorId})
        .eq('id', comment.abuseReportId);
  }
}
