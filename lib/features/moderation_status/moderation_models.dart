// lib/features/moderation_status/moderation_models.dart
// Model kanonik hasil pemeriksaan AI dan audit moderasi administrator.

import '../../core/models/blast_models.dart';
import '../forum/forum_models.dart';

enum AiAssessmentOutcome {
  pass,
  reviewRequired,
  error,
  timeout,
}

class AiAssessmentSummary {
  final String idempotencyKey;
  final AiAssessmentOutcome outcome;
  final String mediaRelevance;
  final String descriptionConsistency;
  final String categoryConsistency;
  final String policyCompliance;
  final String spamOrDuplicate;
  final String metadataConsistency;
  final bool uncertaintyFlag;
  final List<String> reasonCodes;
  final String modelVersion;
  final String policyVersion;
  final DateTime evaluatedAt;

  const AiAssessmentSummary({
    required this.idempotencyKey,
    required this.outcome,
    required this.mediaRelevance,
    required this.descriptionConsistency,
    required this.categoryConsistency,
    required this.policyCompliance,
    required this.spamOrDuplicate,
    required this.metadataConsistency,
    required this.uncertaintyFlag,
    required this.reasonCodes,
    required this.modelVersion,
    required this.policyVersion,
    required this.evaluatedAt,
  });

  bool get shouldAutoPublish =>
      outcome == AiAssessmentOutcome.pass &&
      !uncertaintyFlag &&
      mediaRelevance == 'relevant' &&
      descriptionConsistency == 'consistent' &&
      categoryConsistency == 'consistent' &&
      policyCompliance == 'compliant' &&
      spamOrDuplicate == 'clean' &&
      metadataConsistency == 'consistent';
}

class ModerationQueueItem {
  final ForumPost post;
  final double? captureLat;
  final double? captureLng;
  final double? captureAccuracyMeters;
  final bool isPinAdjusted;
  final AiAssessmentSummary? aiAssessment;

  const ModerationQueueItem({
    required this.post,
    this.captureLat,
    this.captureLng,
    this.captureAccuracyMeters,
    this.isPinAdjusted = false,
    this.aiAssessment,
  });

  ModerationQueueItem copyWith({
    ForumPost? post,
    AiAssessmentSummary? aiAssessment,
  }) {
    return ModerationQueueItem(
      post: post ?? this.post,
      captureLat: captureLat,
      captureLng: captureLng,
      captureAccuracyMeters: captureAccuracyMeters,
      isPinAdjusted: isPinAdjusted,
      aiAssessment: aiAssessment ?? this.aiAssessment,
    );
  }
}

class ModerationActionRecord {
  final String id;
  final String reportId;
  final String actorName;
  final String action;
  final String reason;
  final String? evidenceNote;
  final PublicationState? beforeState;
  final PublicationState? afterState;
  final DateTime createdAt;

  const ModerationActionRecord({
    required this.id,
    required this.reportId,
    required this.actorName,
    required this.action,
    required this.reason,
    this.evidenceNote,
    this.beforeState,
    this.afterState,
    required this.createdAt,
  });

  String get actionLabel {
    switch (action) {
      case 'publish_manual':
        return 'Dipublikasikan oleh Admin';
      case 'official_verify':
        return 'Verifikasi Resmi Admin';
      case 'reject':
        return 'Laporan Ditolak';
      case 'remove':
        return 'Laporan Dihapus dari Publik';
      case 'remove_comment':
        return 'Komentar Dihapus';
      case 'keep_comment':
        return 'Komentar Dipertahankan';
      default:
        return action;
    }
  }
}

class ReportedCommentItem {
  final String abuseReportId;
  final String commentId;
  final String reportId;
  final String commentBody;
  final String commentAuthorName;
  final String abuseReason;
  final String state; // open | resolved | dismissed
  final DateTime createdAt;

  const ReportedCommentItem({
    required this.abuseReportId,
    required this.commentId,
    required this.reportId,
    required this.commentBody,
    required this.commentAuthorName,
    required this.abuseReason,
    this.state = 'open',
    required this.createdAt,
  });

  ReportedCommentItem copyWith({String? state}) {
    return ReportedCommentItem(
      abuseReportId: abuseReportId,
      commentId: commentId,
      reportId: reportId,
      commentBody: commentBody,
      commentAuthorName: commentAuthorName,
      abuseReason: abuseReason,
      state: state ?? this.state,
      createdAt: createdAt,
    );
  }
}
