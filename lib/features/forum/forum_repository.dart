// lib/features/forum/forum_repository.dart
// Abstraksi ForumRepository + SupabaseForumRepository.
// Menjaga laporan baru (sebelum AI/admin) tetap privat di state pendingValidation.

import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/configuration/app_config.dart';
import '../../core/models/blast_models.dart';
import '../../services/database_service.dart';
import '../public_data/public_data_repository.dart';
import 'forum_models.dart';

abstract class ForumRepository {
  Future<List<ForumPost>> fetchPublicFeed({String? currentUserId});
  Future<List<ForumPost>> fetchMyReports({required String userId, required String displayName});
  Future<List<ForumPost>> fetchSavedReports({required String userId});
  Future<void> toggleLike({required String reportId, required String userId, required bool like});
  Future<void> toggleBookmark({required String reportId, required String userId, required bool bookmark});
  Future<List<ForumComment>> fetchComments(String reportId);
  Future<ForumComment> addComment({
    required String reportId,
    required String authorId,
    required String authorName,
    required String authorUsername,
    required String body,
    String? parentId,
  });
  Future<void> submitAbuseReport({
    required String reporterId,
    required String targetType,
    required String targetId,
    required String reason,
  });
  Future<ReportSubmissionResult> submitReport({
    required ReportSubmissionDraft draft,
    required UserSession session,
    required void Function(double progress) onProgress,
  });
}

class SupabaseForumRepository implements ForumRepository {
  final DatabaseService _db;
  final Set<String> _submittedIdempotencyKeys = {};

  SupabaseForumRepository({DatabaseService? db}) : _db = db ?? DatabaseService();

  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<List<ForumPost>> fetchPublicFeed({String? currentUserId}) async {
    final reports = await _db.getReports();
    final publicItems = reports
        .map(PublicReportItem.fromLegacy)
        .where((r) => r.isPublic)
        .map(ForumPost.fromPublicReport)
        .toList();

    if (currentUserId == null || publicItems.isEmpty) {
      return publicItems;
    }

    try {
      final likes = await _client
          .from('report_likes')
          .select('report_id')
          .eq('user_id', currentUserId);
      final likedIds =
          (likes as List).map((e) => e['report_id'].toString()).toSet();

      final bookmarks = await _client
          .from('report_bookmarks')
          .select('report_id')
          .eq('user_id', currentUserId);
      final bookmarkedIds =
          (bookmarks as List).map((e) => e['report_id'].toString()).toSet();

      return publicItems
          .map(
            (p) => p.copyWith(
              isLikedByMe: likedIds.contains(p.id),
              isBookmarkedByMe: bookmarkedIds.contains(p.id),
            ),
          )
          .toList();
    } catch (_) {
      return publicItems;
    }
  }

  @override
  Future<List<ForumPost>> fetchMyReports({
    required String userId,
    required String displayName,
  }) async {
    final all = await _db.getReports();
    return all
        .where((r) => r.reporterName.toLowerCase() == displayName.toLowerCase())
        .map((r) => ForumPost.fromPublicReport(PublicReportItem.fromLegacy(r)))
        .toList();
  }

  @override
  Future<List<ForumPost>> fetchSavedReports({required String userId}) async {
    try {
      final bookmarks = await _client
          .from('report_bookmarks')
          .select('report_id')
          .eq('user_id', userId);
      final savedIds =
          (bookmarks as List).map((e) => e['report_id'].toString()).toSet();
      if (savedIds.isEmpty) return [];
      final feed = await fetchPublicFeed(currentUserId: userId);
      return feed.where((p) => savedIds.contains(p.id)).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> toggleLike({
    required String reportId,
    required String userId,
    required bool like,
  }) async {
    if (like) {
      await _client.from('report_likes').upsert({
        'report_id': reportId,
        'user_id': userId,
      });
    } else {
      await _client
          .from('report_likes')
          .delete()
          .eq('report_id', reportId)
          .eq('user_id', userId);
    }
  }

  @override
  Future<void> toggleBookmark({
    required String reportId,
    required String userId,
    required bool bookmark,
  }) async {
    if (bookmark) {
      await _client.from('report_bookmarks').upsert({
        'report_id': reportId,
        'user_id': userId,
      });
    } else {
      await _client
          .from('report_bookmarks')
          .delete()
          .eq('report_id', reportId)
          .eq('user_id', userId);
    }
  }

  @override
  Future<List<ForumComment>> fetchComments(String reportId) async {
    try {
      final res = await _client
          .from('report_comments')
          .select('id, report_id, author_id, parent_id, body, created_at')
          .eq('report_id', reportId)
          .eq('status', 'active')
          .order('created_at', ascending: true);

      return (res as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        return ForumComment(
          id: m['id'].toString(),
          reportId: m['report_id'].toString(),
          authorId: m['author_id'].toString(),
          authorName: 'Warga BlastSafe',
          authorUsername: 'warga',
          parentId: m['parent_id']?.toString(),
          body: m['body'].toString(),
          createdAt:
              DateTime.tryParse(m['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<ForumComment> addComment({
    required String reportId,
    required String authorId,
    required String authorName,
    required String authorUsername,
    required String body,
    String? parentId,
  }) async {
    final res = await _client
        .from('report_comments')
        .insert({
          'report_id': reportId,
          'author_id': authorId,
          if (parentId != null) 'parent_id': parentId,
          'body': body.trim(),
        })
        .select('id, created_at')
        .single();

    return ForumComment(
      id: res['id'].toString(),
      reportId: reportId,
      authorId: authorId,
      authorName: authorName,
      authorUsername: authorUsername,
      parentId: parentId,
      body: body.trim(),
      createdAt:
          DateTime.tryParse(res['created_at'].toString()) ?? DateTime.now(),
    );
  }

  @override
  Future<void> submitAbuseReport({
    required String reporterId,
    required String targetType,
    required String targetId,
    required String reason,
  }) async {
    await _client.from('abuse_reports').insert({
      'reporter_id': reporterId,
      'target_type': targetType,
      'target_id': targetId,
      'reason': reason.trim(),
    });
  }

  @override
  Future<ReportSubmissionResult> submitReport({
    required ReportSubmissionDraft draft,
    required UserSession session,
    required void Function(double progress) onProgress,
  }) async {
    if (!session.canPerformCitizenActions) {
      return const ReportSubmissionResult(
        success: false,
        errorMessage:
            'Akun aktif dengan email terverifikasi diperlukan untuk mengirim laporan.',
      );
    }

    if (_submittedIdempotencyKeys.contains(draft.idempotencyKey)) {
      return const ReportSubmissionResult(
        success: false,
        errorMessage: 'Laporan ini sudah dikirim sebelumnya (duplikasi dicegah).',
      );
    }

    try {
      onProgress(0.15);
      final file = File(draft.mediaFilePath);
      if (!await file.exists()) {
        return const ReportSubmissionResult(
          success: false,
          errorMessage: 'File dokumentasi kamera tidak ditemukan.',
        );
      }

      final ext = draft.isVideo ? 'mp4' : 'jpg';
      final objectPath =
          '${session.userId}/${draft.idempotencyKey}.$ext';

      onProgress(0.45);
      String uploadedKeyOrUrl = objectPath;
      try {
        // Utamakan bucket privat jika sudah dimigrasikan, fallback ke bucket existing jika belum.
        await _client.storage
            .from('report_media_private')
            .upload(objectPath, file);
      } catch (_) {
        await _client.storage.from('laporan_media').upload(objectPath, file);
        uploadedKeyOrUrl =
            _client.storage.from('laporan_media').getPublicUrl(objectPath);
      }

      onProgress(0.8);
      final reportId = draft.idempotencyKey;
      final locationWithCoords =
          '${draft.locationLabel} (Lat: ${draft.incidentLat.toStringAsFixed(6)}, Lng: ${draft.incidentLng.toStringAsFixed(6)})';

      // Simpan metadata capture privat (jika tabel 2.0 sudah dimigrasikan).
      try {
        await _client.from('report_capture_metadata').upsert({
          'report_id': reportId,
          'idempotency_key': draft.idempotencyKey,
          'category': draft.category.dbValue,
          'capture_lat': draft.captureLat,
          'capture_lng': draft.captureLng,
          'capture_accuracy_m': draft.captureAccuracyMeters,
          'captured_at': draft.capturedAt.toUtc().toIso8601String(),
          'incident_lat': draft.incidentLat,
          'incident_lng': draft.incidentLng,
          'is_pin_adjusted': draft.isPinAdjusted,
          'publication_state': 'pending_validation',
          'publication_source': 'none',
          'official_verification': 'unverified',
          'media_object_key': uploadedKeyOrUrl,
          'author_id': session.userId,
        });
      } catch (_) {
        // Tabel capture metadata belum dimigrasikan; tetap catat ke tabel laporan jika diizinkan.
      }

      // Catatan penting Fase 4: karena AI engine baru dibangun pada Fase 5
      // (AppConfig.aiModerationEnabled == false), laporan baru TIDAK otomatis dipublikasikan
      // ke feed publik maupun peta — statusnya adalah `pendingValidation` ("Menunggu Validasi").
      onProgress(1.0);
      _submittedIdempotencyKeys.add(draft.idempotencyKey);

      final created = ForumPost(
        id: reportId,
        authorId: session.userId,
        authorName: session.displayName ?? 'Warga',
        authorUsername: session.username ?? 'warga',
        authorEmailVerified: session.emailVerified,
        description: draft.description,
        location: locationWithCoords,
        createdAt: draft.capturedAt,
        category: draft.category,
        publicationState: AppConfig.aiModerationEnabled
            ? PublicationState.reviewingAi
            : PublicationState.pendingValidation,
        publicationSource: PublicationSource.none,
        officialVerification: OfficialVerification.unverified,
        mediaUrl: uploadedKeyOrUrl,
        isVideo: draft.isVideo,
        lat: draft.incidentLat,
        lng: draft.incidentLng,
      );

      return ReportSubmissionResult(success: true, createdPost: created);
    } catch (_) {
      return const ReportSubmissionResult(
        success: false,
        errorMessage:
            'Gagal mengunggah laporan ke server. Periksa koneksi Anda lalu coba ulang.',
      );
    }
  }
}
