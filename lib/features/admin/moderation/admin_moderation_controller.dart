// lib/features/admin/moderation/admin_moderation_controller.dart
// Controller untuk AI Moderation Center, Antrean Manual, Verifikasi Resmi, dan Moderasi Komentar.

import 'package:flutter/material.dart';
import '../../../core/models/blast_models.dart';
import '../../moderation_status/moderation_models.dart';
import 'admin_moderation_repository.dart';

class AdminModerationController extends ChangeNotifier {
  final AdminModerationRepository _repo;

  List<ModerationQueueItem> _queue = [];
  List<ReportedCommentItem> _reportedComments = [];
  List<ModerationActionRecord> _history = [];
  bool _isLoading = false;
  String? _errorMessage;

  AdminModerationController({AdminModerationRepository? repository})
      : _repo = repository ?? SupabaseAdminModerationRepository();

  List<ModerationQueueItem> get allItems => List.unmodifiable(_queue);

  void clearSessionState() {
    _queue = [];
    _reportedComments = [];
    _history = [];
    _errorMessage = null;
    _isLoading = false;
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
      _queue = results[0] as List<ModerationQueueItem>;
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
      await _repo.approvePublication(
        reportId: item.post.id,
        actorId: admin.userId ?? 'admin',
        reason: reason,
      );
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
      await _repo.officialVerify(
        reportId: item.post.id,
        actorId: admin.userId ?? 'admin',
        evidenceNote: evidenceNote.trim(),
      );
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
      await _repo.rejectReport(
        reportId: item.post.id,
        actorId: admin.userId ?? 'admin',
        reason: reason.trim(),
      );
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
      await _repo.removeReport(
        reportId: item.post.id,
        actorId: admin.userId ?? 'admin',
        reason: reason.trim(),
      );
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
    await _repo.moderateComment(
      comment: comment,
      actorId: admin.userId ?? 'admin',
      remove: remove,
      reason: reason.trim(),
    );
    _reportedComments = _reportedComments
        .map(
          (c) => c.abuseReportId == comment.abuseReportId
              ? c.copyWith(state: remove ? 'resolved' : 'dismissed')
              : c,
        )
        .toList();
    _recordAudit(
      reportId: comment.commentId,
      actorName: admin.displayName ?? 'Admin',
      action: remove ? 'remove_comment' : 'keep_comment',
      reason: reason.trim(),
    );
    notifyListeners();
    return true;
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
