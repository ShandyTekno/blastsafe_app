// lib/features/forum/forum_controller.dart
// Controller tunggal untuk Forum Warga 2.0, Detail Postingan, Komentar, Bookmark, dan Laporan Saya.

import 'package:flutter/material.dart';
import '../../core/models/blast_models.dart';
import 'forum_models.dart';
import 'forum_repository.dart';

enum ForumStatusFilter {
  all,
  aiPassed,
  adminVerified;

  String get label {
    switch (this) {
      case ForumStatusFilter.all:
        return 'Terbaru';
      case ForumStatusFilter.aiPassed:
        return 'Lolos Pemeriksaan AI';
      case ForumStatusFilter.adminVerified:
        return 'Terverifikasi Admin';
    }
  }
}

class ForumController extends ChangeNotifier {
  final ForumRepository _repo;

  List<ForumPost> _posts = [];
  List<ForumPost> _myReports = [];
  List<ForumPost> _savedReports = [];

  bool _isLoading = false;
  String? _errorMessage;

  String _searchQuery = '';
  ReportCategory? _selectedCategory;
  ForumStatusFilter _statusFilter = ForumStatusFilter.all;
  bool _roadAccessOnly = false;

  final Map<String, List<ForumComment>> _commentsByReport = {};
  Future<void>? _inFlightFeed;

  ForumController({ForumRepository? repository})
      : _repo = repository ?? SupabaseForumRepository();

  List<ForumPost> get allPublicPosts =>
      List.unmodifiable(_posts.where((p) => p.isPublic));

  List<ForumPost> get filteredPosts {
    final q = _searchQuery.trim().toLowerCase();
    return _posts.where((p) {
      if (!p.isPublic) return false;
      if (_selectedCategory != null && p.category != _selectedCategory) {
        return false;
      }
      if (_statusFilter == ForumStatusFilter.aiPassed &&
          p.publicationSource != PublicationSource.ai) {
        return false;
      }
      if (_statusFilter == ForumStatusFilter.adminVerified &&
          p.officialVerification != OfficialVerification.verified) {
        return false;
      }
      if (_roadAccessOnly &&
          !p.roadAccessStatus.isDisruption &&
          p.category != ReportCategory.gangguanJalan) {
        return false;
      }
      if (q.isNotEmpty) {
        final matchText = p.description.toLowerCase().contains(q) ||
            p.location.toLowerCase().contains(q) ||
            p.authorName.toLowerCase().contains(q);
        if (!matchText) return false;
      }
      return true;
    }).toList();
  }

  List<ForumPost> get myReports => List.unmodifiable(_myReports);
  List<ForumPost> get savedReports => List.unmodifiable(_savedReports);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  ReportCategory? get selectedCategory => _selectedCategory;
  ForumStatusFilter get statusFilter => _statusFilter;
  bool get roadAccessOnly => _roadAccessOnly;

  void toggleRoadAccessFilter() {
    _roadAccessOnly = !_roadAccessOnly;
    notifyListeners();
  }

  List<ForumComment> commentsFor(String reportId) =>
      List.unmodifiable(_commentsByReport[reportId] ?? const []);

  Future<void> loadFeed({String? currentUserId}) {
    if (_inFlightFeed != null) return _inFlightFeed!;
    final f = _loadFeedInternal(currentUserId: currentUserId)
        .whenComplete(() => _inFlightFeed = null);
    _inFlightFeed = f;
    return f;
  }

  Future<void> _loadFeedInternal({String? currentUserId}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final fetched = await _repo.fetchPublicFeed(currentUserId: currentUserId);
      _posts = fetched.where((p) => p.isPublic).toList();
    } catch (_) {
      _errorMessage = 'Gagal memuat Forum Warga. Periksa koneksi internet Anda.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMyReports(UserSession session) async {
    if (session.userId == null) return;
    try {
      final serverReports = await _repo.fetchMyReports(
        userId: session.userId!,
        displayName: session.displayName ?? '',
      );
      // Pertahankan laporan privat lokal yang baru dikirim (pendingValidation)
      final existingIds = serverReports.map((e) => e.id).toSet();
      final localPending =
          _myReports.where((r) => !existingIds.contains(r.id)).toList();
      _myReports = [...localPending, ...serverReports];
      notifyListeners();
    } catch (_) {}
  }

  Future<void> loadSavedReports(UserSession session) async {
    if (session.userId == null) return;
    try {
      _savedReports = await _repo.fetchSavedReports(userId: session.userId!);
      notifyListeners();
    } catch (_) {}
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void clearSessionState() {
    _myReports = [];
    _savedReports = [];
    _commentsByReport.clear();
    _posts = _posts
        .map((p) => p.copyWith(isLikedByMe: false, isBookmarkedByMe: false))
        .toList();
    _errorMessage = null;
    notifyListeners();
  }

  void setCategoryFilter(ReportCategory? category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setStatusFilter(ForumStatusFilter filter) {
    _statusFilter = filter;
    notifyListeners();
  }

  Future<void> toggleLike(ForumPost post, UserSession session) async {
    if (!session.canPerformCitizenActions || session.userId == null) return;
    final nextLiked = !post.isLikedByMe;
    final nextCount =
        (post.likeCount + (nextLiked ? 1 : -1)).clamp(0, 999999);

    _updatePostInLists(
      post.id,
      (p) => p.copyWith(isLikedByMe: nextLiked, likeCount: nextCount),
    );

    try {
      await _repo.toggleLike(
        reportId: post.id,
        userId: session.userId!,
        like: nextLiked,
      );
    } catch (_) {
      // Rollback jika gagal
      _updatePostInLists(post.id, (_) => post);
    }
  }

  Future<void> toggleBookmark(ForumPost post, UserSession session) async {
    if (!session.canPerformCitizenActions || session.userId == null) return;
    final nextSaved = !post.isBookmarkedByMe;

    _updatePostInLists(
      post.id,
      (p) => p.copyWith(isBookmarkedByMe: nextSaved),
    );

    if (nextSaved) {
      if (!_savedReports.any((r) => r.id == post.id)) {
        _savedReports = [post.copyWith(isBookmarkedByMe: true), ..._savedReports];
      }
    } else {
      _savedReports.removeWhere((r) => r.id == post.id);
    }
    notifyListeners();

    try {
      await _repo.toggleBookmark(
        reportId: post.id,
        userId: session.userId!,
        bookmark: nextSaved,
      );
    } catch (_) {
      _updatePostInLists(post.id, (_) => post);
    }
  }

  Future<void> loadComments(String reportId) async {
    try {
      _commentsByReport[reportId] = await _repo.fetchComments(reportId);
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> addComment({
    required String reportId,
    required UserSession session,
    required String body,
    String? parentId,
  }) async {
    if (!session.canPerformCitizenActions || session.userId == null) {
      return false;
    }
    if (body.trim().isEmpty) return false;
    try {
      final comment = await _repo.addComment(
        reportId: reportId,
        authorId: session.userId!,
        authorName: session.displayName ?? 'Warga',
        authorUsername: session.username ?? 'warga',
        body: body.trim(),
        parentId: parentId,
      );
      final current = _commentsByReport[reportId] ?? [];
      _commentsByReport[reportId] = [...current, comment];
      _updatePostInLists(
        reportId,
        (p) => p.copyWith(commentCount: p.commentCount + 1),
      );
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> submitAbuseReport({
    required UserSession session,
    required String targetType,
    required String targetId,
    required String reason,
  }) async {
    if (session.userId == null || reason.trim().isEmpty) return false;
    try {
      await _repo.submitAbuseReport(
        reporterId: session.userId!,
        targetType: targetType,
        targetId: targetId,
        reason: reason,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<ReportSubmissionResult> submitNewReport({
    required ReportSubmissionDraft draft,
    required UserSession session,
    required void Function(double progress) onProgress,
  }) async {
    final res = await _repo.submitReport(
      draft: draft,
      session: session,
      onProgress: onProgress,
    );
    if (res.success && res.createdPost != null) {
      // Laporan baru statusnya privat (pendingValidation / reviewingAi),
      // sehingga HANYA masuk ke _myReports, BUKAN _posts (feed publik).
      _myReports = [res.createdPost!, ..._myReports];
      notifyListeners();
    }
    return res;
  }

  void _updatePostInLists(
    String reportId,
    ForumPost Function(ForumPost) updater,
  ) {
    _posts = _posts.map((p) => p.id == reportId ? updater(p) : p).toList();
    _myReports =
        _myReports.map((p) => p.id == reportId ? updater(p) : p).toList();
    _savedReports =
        _savedReports.map((p) => p.id == reportId ? updater(p) : p).toList();
    notifyListeners();
  }
}
