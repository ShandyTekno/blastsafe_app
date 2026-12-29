// lib/features/admin/moderation/admin_moderation_controller.dart
// Controller untuk AI Moderation Center, Antrean Manual, Verifikasi Resmi, dan Moderasi Komentar.

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import '../../../app/configuration/app_config.dart';
import '../../../core/models/blast_models.dart';
import '../../forum/forum_models.dart';
import '../../moderation_status/moderation_models.dart';
import 'admin_moderation_repository.dart';

class AdminModerationController extends ChangeNotifier {
  final AdminModerationRepository _repo;

  List<ModerationQueueItem> _queue = [];
  List<ReportedCommentItem> _reportedComments = [];
  List<ModerationActionRecord> _history = [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _aiDemoMode = false;
  int _demoReevalCount = 0;

  AdminModerationController({AdminModerationRepository? repository})
      : _repo = repository ?? SupabaseAdminModerationRepository();

  List<ModerationQueueItem> get allItems => List.unmodifiable(_queue);
  bool get isAiDemoMode => kDebugMode && _aiDemoMode;
  bool get isAiPanelActive =>
      AppConfig.aiModerationEnabled || (kDebugMode && _aiDemoMode);

  void toggleAiDemoMode(bool enabled) {
    if (!kDebugMode) return;
    _aiDemoMode = enabled;
    _queue = _queue.where((i) => !i.post.id.startsWith('demo_11d_')).toList();
    if (enabled) {
      _queue = [..._buildDemo11dFixtures(), ..._queue];
    }
    notifyListeners();
  }

  void clearSessionState() {
    _queue = [];
    _reportedComments = [];
    _history = [];
    _errorMessage = null;
    _isLoading = false;
    _aiDemoMode = false;
    _demoReevalCount = 0;
    notifyListeners();
  }
  List<ModerationQueueItem> get manualReviewQueue => List.unmodifiable(
        _queue.where(
          (i) =>
              i.post.publicationState == PublicationState.pendingAdmin ||
              i.post.publicationState == PublicationState.pendingValidation,
        ),
      );
  List<ModerationQueueItem> get aiPublishedItems => List.unmodifiable(
        _queue.where(
          (i) =>
              i.post.publicationState == PublicationState.published &&
              i.post.publicationSource == PublicationSource.ai,
        ),
      );
  List<ModerationQueueItem> get publishedItems => List.unmodifiable(
        _queue.where((i) => i.post.publicationState == PublicationState.published),
      );
  List<ModerationQueueItem> get verifiedItems => List.unmodifiable(
        _queue.where(
          (i) =>
              i.post.publicationState == PublicationState.published &&
              i.post.officialVerification == OfficialVerification.verified,
        ),
      );
  List<ModerationQueueItem> get rejectedItems => List.unmodifiable(
        _queue.where(
          (i) =>
              i.post.publicationState == PublicationState.rejected ||
              i.post.publicationState == PublicationState.removed,
        ),
      );

  List<ReportedCommentItem> get reportedComments =>
      List.unmodifiable(_reportedComments);
  List<ModerationActionRecord> get history => List.unmodifiable(_history);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> loadAll() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repo.fetchModerationQueue(),
        _repo.fetchReportedComments(),
        _repo.fetchModerationHistory(),
      ]);
      _queue = [
        if (_aiDemoMode) ..._buildDemo11dFixtures(),
        ...(results[0] as List<ModerationQueueItem>),
      ];
      _reportedComments = results[1] as List<ReportedCommentItem>;
      _history = results[2] as List<ModerationActionRecord>;
    } catch (_) {
      _errorMessage = 'Gagal memuat antrean moderasi.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Menjalankan evaluasi AI dengan proteksi race condition:
  /// Jika admin sudah menolak atau menghapus laporan, AI tidak boleh memublikasikan ulang.
  Future<ModerationQueueItem> evaluateWithAi(ModerationQueueItem item) async {
    final latest = _queue.firstWhere(
      (q) => q.post.id == item.post.id,
      orElse: () => item,
    );
    if (latest.post.publicationState == PublicationState.rejected ||
        latest.post.publicationState == PublicationState.removed ||
        latest.post.publicationState == PublicationState.published) {
      return latest;
    }

    if (kDebugMode && _aiDemoMode && latest.post.id.startsWith('demo_11d_')) {
      _demoReevalCount++;
      final overQuota = _demoReevalCount > 5;
      final prev = latest.aiAssessment;
      final simulated = latest.copyWith(
        aiAssessment: AiAssessmentSummary(
          idempotencyKey: 'demo_idem_${latest.post.id}',
          outcome: overQuota
              ? AiAssessmentOutcome.error
              : (prev?.outcome ?? AiAssessmentOutcome.reviewRequired),
          mediaRelevance: prev?.mediaRelevance ?? 'not_assessed',
          descriptionConsistency: prev?.descriptionConsistency ?? 'not_assessed',
          categoryConsistency: prev?.categoryConsistency ?? 'not_assessed',
          policyCompliance: 'not_assessed',
          spamOrDuplicate: prev?.spamOrDuplicate ?? 'not_assessed',
          metadataConsistency: 'not_assessed',
          uncertaintyFlag: overQuota || (prev?.uncertaintyFlag ?? true),
          reasonCodes: overQuota
              ? const ['USER_QUOTA_EXCEEDED']
              : (prev?.reasonCodes ?? const ['NEEDS_REVIEW']),
          modelVersion: 'gemini-3.5-flash-lite',
          policyVersion: 'v1.1 (Simulasi Lokal)',
          evaluatedAt: DateTime.now(),
          decision: overQuota ? 'NEEDS_REVIEW' : prev?.decision,
          detectedCategory: overQuota ? null : prev?.detectedCategory,
          confidence: overQuota ? null : prev?.confidence,
          analysisReason: overQuota
              ? 'Simulasi batas kuota 5/jam tercapai; laporan tetap di antrean manual.'
              : prev?.analysisReason,
          status: overQuota ? 'fallback_manual' : 'completed',
        ),
      );
      _replaceItem(simulated);
      return simulated;
    }

    _errorMessage = null;
    try {
      final updated = await _repo.runAiEvaluation(item: latest);

      // Cek ulang setelah await (anti-race condition jika admin baru saja reject/remove)
      final currentAfterAwait = _queue.firstWhere(
        (q) => q.post.id == item.post.id,
        orElse: () => item,
      );
      if (currentAfterAwait.post.publicationState == PublicationState.rejected ||
          currentAfterAwait.post.publicationState == PublicationState.removed) {
        return currentAfterAwait;
      }

      _replaceItem(updated);
      return updated;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return latest;
    }
  }

  Future<bool> approvePublication({
    required ModerationQueueItem item,
    required UserSession admin,
    required String reason,
  }) async {
    final before = item.post.publicationState;
    if (!admin.isAdmin ||
        (before != PublicationState.pendingValidation &&
            before != PublicationState.pendingAdmin &&
            before != PublicationState.reviewingAi)) {
      _errorMessage = 'Hanya laporan menunggu validasi/tinjauan yang dapat dipublikasikan.';
      notifyListeners();
      return false;
    }
    try {
      if (!item.post.id.startsWith('demo_11d_')) {
        await _repo.approvePublication(
          reportId: item.post.id,
          actorId: admin.userId ?? 'admin',
          reason: reason,
        );
      }
      _replaceItem(
        item.copyWith(
          post: item.post.copyWith(
            publicationState: PublicationState.published,
            publicationSource: PublicationSource.admin,
          ),
        ),
      );
      _recordAudit(
        reportId: item.post.id,
        actorName: admin.displayName ?? 'Admin',
        action: 'publish_manual',
        reason: reason,
        beforeState: before,
        afterState: PublicationState.published,
      );
      return true;
    } catch (e) {
      _errorMessage = 'Gagal menyetujui publikasi: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> officialVerify({
    required ModerationQueueItem item,
    required UserSession admin,
    required String evidenceNote,
  }) async {
    final before = item.post.publicationState;
    if (!admin.isAdmin ||
        evidenceNote.trim().isEmpty ||
        before != PublicationState.published) {
      _errorMessage =
          'Verifikasi resmi hanya dapat dilakukan pada laporan yang sudah Dipublikasikan.';
      notifyListeners();
      return false;
    }
    try {
      if (!item.post.id.startsWith('demo_11d_')) {
        await _repo.officialVerify(
          reportId: item.post.id,
          actorId: admin.userId ?? 'admin',
          evidenceNote: evidenceNote.trim(),
        );
      }
      _replaceItem(
        item.copyWith(
          post: item.post.copyWith(
            publicationState: PublicationState.published,
            officialVerification: OfficialVerification.verified,
          ),
        ),
      );
      _recordAudit(
        reportId: item.post.id,
        actorName: admin.displayName ?? 'Admin',
        action: 'official_verify',
        reason: evidenceNote.trim(),
        evidenceNote: evidenceNote.trim(),
        beforeState: before,
        afterState: PublicationState.published,
      );
      return true;
    } catch (e) {
      _errorMessage = 'Gagal verifikasi resmi: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> rejectReport({
    required ModerationQueueItem item,
    required UserSession admin,
    required String reason,
  }) async {
    final before = item.post.publicationState;
    if (!admin.isAdmin ||
        reason.trim().isEmpty ||
        before == PublicationState.removed) {
      return false;
    }
    try {
      if (!item.post.id.startsWith('demo_11d_')) {
        await _repo.rejectReport(
          reportId: item.post.id,
          actorId: admin.userId ?? 'admin',
          reason: reason.trim(),
        );
      }
      _replaceItem(
        item.copyWith(
          post: item.post.copyWith(
            publicationState: PublicationState.rejected,
          ),
        ),
      );
      _recordAudit(
        reportId: item.post.id,
        actorName: admin.displayName ?? 'Admin',
        action: 'reject',
        reason: reason.trim(),
        beforeState: before,
        afterState: PublicationState.rejected,
      );
      return true;
    } catch (e) {
      _errorMessage = 'Gagal menolak laporan: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> removeReport({
    required ModerationQueueItem item,
    required UserSession admin,
    required String reason,
  }) async {
    if (!admin.isAdmin || reason.trim().isEmpty) return false;
    final before = item.post.publicationState;
    try {
      if (!item.post.id.startsWith('demo_11d_')) {
        await _repo.removeReport(
          reportId: item.post.id,
          actorId: admin.userId ?? 'admin',
          reason: reason.trim(),
        );
      }
      _replaceItem(
        item.copyWith(
          post: item.post.copyWith(
            publicationState: PublicationState.removed,
          ),
        ),
      );
      _recordAudit(
        reportId: item.post.id,
        actorName: admin.displayName ?? 'Admin',
        action: 'remove',
        reason: reason.trim(),
        beforeState: before,
        afterState: PublicationState.removed,
      );
      return true;
    } catch (e) {
      _errorMessage = 'Gagal menghapus laporan: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> moderateComment({
    required ReportedCommentItem comment,
    required UserSession admin,
    required bool remove,
    required String reason,
  }) async {
    if (!admin.isAdmin || reason.trim().isEmpty) return false;
    try {
      _errorMessage = null;
      await _repo.moderateComment(
        comment: comment,
        actorId: admin.userId ?? 'admin',
        remove: remove,
        reason: reason.trim(),
      );
      _reportedComments = _reportedComments
          .where((c) => c.abuseReportId != comment.abuseReportId)
          .toList();
      if (remove && comment.reportId.isNotEmpty) {
        _queue = _queue.map((item) {
          if (item.post.id != comment.reportId) return item;
          return item.copyWith(
            post: item.post.copyWith(
              publicationState: PublicationState.removed,
            ),
          );
        }).toList();
      }
      _recordAudit(
        reportId: comment.reportId.isNotEmpty
            ? comment.reportId
            : comment.commentId,
        actorName: admin.displayName ?? 'Admin',
        action: comment.reportId.isNotEmpty
            ? (remove ? 'remove_report' : 'dismiss_abuse_report')
            : (remove ? 'remove_comment' : 'keep_comment'),
        reason: reason.trim(),
      );
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Gagal memproses aduan: $e';
      notifyListeners();
      return false;
    }
  }

  List<ModerationQueueItem> _buildDemo11dFixtures() {
    final now = DateTime.now();
    final actualGeminiTime = DateTime.utc(2026, 12, 26, 8, 31, 32);
    ModerationQueueItem makeDemo({
      required String id,
      required String desc,
      required String mediaAsset,
      required bool isVideo,
      required String decision,
      required String detectedCategory,
      required double confidence,
      required String analysisReason,
    }) {
      return ModerationQueueItem(
        post: ForumPost(
          id: id,
          authorId: 'demo-fixture',
          authorName: 'Fixture Sintetis 11D',
          authorUsername: 'fixture_11d',
          authorEmailVerified: true,
          description: desc,
          location: 'Bandar Lampung (Fixture Sintetis)',
          createdAt: now,
          category: ReportCategory.banjir,
          publicationState: PublicationState.pendingAdmin,
          publicationSource: PublicationSource.none,
          officialVerification: OfficialVerification.unverified,
          mediaUrl: 'asset:$mediaAsset',
          isVideo: isVideo,
        ),
        aiAssessment: AiAssessmentSummary(
          idempotencyKey: 'demo_idem_$id',
          outcome: decision == 'RELEVANT'
              ? AiAssessmentOutcome.pass
              : AiAssessmentOutcome.reviewRequired,
          mediaRelevance: decision == 'RELEVANT' ? 'relevant' : 'not_assessed',
          descriptionConsistency:
              decision == 'RELEVANT' ? 'consistent' : 'not_assessed',
          categoryConsistency:
              decision == 'RELEVANT' ? 'consistent' : 'not_assessed',
          policyCompliance: 'not_assessed',
          spamOrDuplicate: decision == 'IRRELEVANT' ? 'suspected' : 'not_assessed',
          metadataConsistency: 'not_assessed',
          uncertaintyFlag: decision != 'RELEVANT',
          reasonCodes: [decision],
          modelVersion: 'gemini-3.5-flash-lite',
          policyVersion: 'v1.1 (Hasil Live Gemini 11D)',
          evaluatedAt: actualGeminiTime,
          decision: decision,
          detectedCategory: detectedCategory,
          confidence: confidence,
          analysisReason: analysisReason,
          status: 'completed',
        ),
      );
    }

    return [
      makeDemo(
        id: 'demo_11d_flood_img',
        desc:
            '[Mode Pengujian] Simulasi banjir genangan air setinggi lutut menutupi jalan perumahan saat hujan deras.',
        mediaAsset: 'assets/demo_11d/rep_fix11d_flood_img.jpg',
        isVideo: false,
        decision: 'NEEDS_REVIEW',
        detectedCategory: 'banjir',
        confidence: 0.70,
        analysisReason:
            'Gambar merupakan ilustrasi atau simulasi digital kondisi banjir dan hujan, bukan foto kejadian nyata, namun isi laporan masih sesuai dengan kategori banjir.',
      ),
      makeDemo(
        id: 'demo_11d_computer_img',
        desc:
            '[Mode Pengujian] Laporan banjir deras di jalan utama sekitar lokasi (media objek komputer).',
        mediaAsset: 'assets/demo_11d/rep_fix11d_computer_img.jpg',
        isVideo: false,
        decision: 'IRRELEVANT',
        detectedCategory: 'tidak_relevan',
        confidence: 0.99,
        analysisReason:
            'Foto menampilkan ilustrasi komputer dan meja yang sama sekali tidak berkaitan dengan laporan banjir.',
      ),
      makeDemo(
        id: 'demo_11d_flood_vid',
        desc:
            '[Mode Pengujian] Video simulasi aliran air banjir dan hujan lebat menggenangi jalan.',
        mediaAsset: 'assets/demo_11d/rep_fix11d_flood_vid.mp4',
        isVideo: true,
        decision: 'RELEVANT',
        detectedCategory: 'banjir',
        confidence: 0.90,
        analysisReason:
            'Media dan deskripsi menunjukkan simulasi genangan air banjir dan hujan yang sesuai dengan kategori yang dipilih.',
      ),
      makeDemo(
        id: 'demo_11d_dry_road_img',
        desc:
            '[Mode Pengujian] Laporan banjir besar merendam seluruh badan jalan (media jalan kering).',
        mediaAsset: 'assets/demo_11d/rep_fix11d_dry_road_img.jpg',
        isVideo: false,
        decision: 'IRRELEVANT',
        detectedCategory: 'tidak_relevan',
        confidence: 0.95,
        analysisReason:
            'Foto menunjukkan jalan raya yang kering dan cuaca cerah, tidak sesuai dengan deskripsi dan kategori banjir.',
      ),
    ];
  }

  void _replaceItem(ModerationQueueItem updated) {
    final idx = _queue.indexWhere((i) => i.post.id == updated.post.id);
    if (idx >= 0) {
      _queue[idx] = updated;
    } else {
      _queue.insert(0, updated);
    }
    notifyListeners();
  }

  void _recordAudit({
    required String reportId,
    required String actorName,
    required String action,
    required String reason,
    String? evidenceNote,
    PublicationState? beforeState,
    PublicationState? afterState,
  }) {
    _history = [
      ModerationActionRecord(
        id: 'audit_${DateTime.now().millisecondsSinceEpoch}',
        reportId: reportId,
        actorName: actorName,
        action: action,
        reason: reason,
        evidenceNote: evidenceNote,
        beforeState: beforeState,
        afterState: afterState,
        createdAt: DateTime.now(),
      ),
      ..._history,
    ];
    notifyListeners();
  }
}
