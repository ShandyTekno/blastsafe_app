// lib/features/forum/forum_repository.dart
// Abstraksi ForumRepository + SupabaseForumRepository.
// Menjaga laporan baru (sebelum AI/admin) tetap privat di state pendingValidation.

import 'dart:async';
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

  static final Map<String, ({String url, DateTime expiresAt})> _signedUrlCache =
      {};

  /// Bersihkan cache signed URL privat saat logout agar tidak tersisa di memori.
  static void clearSignedUrlCache() {
    _signedUrlCache.clear();
  }

  Future<String?> _resolveMediaUrl(String? raw) async {
    if (raw == null || raw.trim().isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    final cached = _signedUrlCache[raw];
    // TTL cache 30 menit utk signed URL 60 menit — tidak pernah dipakai mendekati kedaluwarsa.
    if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
      return cached.url;
    }
    _signedUrlCache.remove(raw);
    try {
      final url = await _client.storage
          .from('report_media_private')
          .createSignedUrl(raw, 3600)
          .timeout(const Duration(seconds: 6));
      _signedUrlCache[raw] = (
        url: url,
        expiresAt: DateTime.now().add(const Duration(minutes: 30)),
      );
      return url;
    } catch (_) {
      return null;
    }
  }

  PublicationState _parseState(String? s) => switch (s) {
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

  PublicationSource _parseSource(String? s) => switch (s) {
        'ai' => PublicationSource.ai,
        'admin' => PublicationSource.admin,
        'legacy' => PublicationSource.legacy,
        _ => PublicationSource.none,
      };

  OfficialVerification _parseVerif(String? s) => s == 'verified'
      ? OfficialVerification.verified
      : OfficialVerification.unverified;

  @override
  Future<List<ForumPost>> fetchPublicFeed({String? currentUserId}) async {
    final publicItems = <ForumPost>[];

    // 1. Ambil laporan BlastSafe 2.0 yang sudah published via projection RPC (parallel signed URL)
    try {
      final rows = await _client
          .rpc('get_public_reports', params: {'p_limit': 60})
          .timeout(const Duration(seconds: 10));
      final list = (rows as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final mediaUrls = await Future.wait(
        list.map((m) => _resolveMediaUrl(m['media_object_key']?.toString())),
      );
      for (var i = 0; i < list.length; i++) {
        final m = list[i];
        publicItems.add(
          ForumPost(
            id: m['report_id'].toString(),
            authorId: m['author_id']?.toString(),
            authorName: m['author_name']?.toString() ?? 'Warga',
            authorUsername: m['author_username']?.toString() ?? 'warga',
            authorAvatarUrl: m['author_avatar_url']?.toString(),
            authorEmailVerified: true,
            description: m['description']?.toString() ?? '',
            location: m['location_label']?.toString() ?? 'Bandar Lampung',
            createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ??
                DateTime.now(),
            category: ReportCategory.fromString(m['category']?.toString()),
            publicationState: PublicationState.published,
            publicationSource: _parseSource(m['publication_source']?.toString()),
            officialVerification:
                _parseVerif(m['official_verification']?.toString()),
            mediaUrl: mediaUrls[i],
            isVideo: m['is_video'] == true,
            lat: (m['incident_lat'] as num?)?.toDouble(),
            lng: (m['incident_lng'] as num?)?.toDouble(),
            districtId: m['district_id']?.toString(),
            likeCount: (m['like_count'] as num?)?.toInt() ?? 0,
            commentCount: (m['comment_count'] as num?)?.toInt() ?? 0,
          ),
        );
      }
    } catch (_) {}

    // 2. Gabungkan laporan legacy v1 yang bersifat publik
    final reports = await _db.getReports();
    final existingIds = publicItems.map((e) => e.id).toSet();
    final legacyIds = <String>[];
    for (final r in reports) {
      final item = PublicReportItem.fromLegacy(r);
      if (item.isPublic && !existingIds.contains(item.id)) {
        legacyIds.add(item.id);
        publicItems.add(ForumPost.fromPublicReport(item));
      }
    }

    if (legacyIds.isNotEmpty) {
      try {
        final counts = await _client.rpc(
          'get_report_interaction_counts',
          params: {'p_report_ids': legacyIds},
        );
        final byId = <String, Map<String, dynamic>>{
          for (final raw in (counts as List))
            raw['report_id'].toString(): Map<String, dynamic>.from(raw as Map),
        };
        for (var i = 0; i < publicItems.length; i++) {
          final c = byId[publicItems[i].id];
          if (c != null) {
            publicItems[i] = publicItems[i].copyWith(
              likeCount: (c['like_count'] as num?)?.toInt() ?? 0,
              commentCount: (c['comment_count'] as num?)?.toInt() ?? 0,
            );
          }
        }
      } catch (_) {}
    }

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
    final result = <ForumPost>[];
    try {
      final rows = await _client
          .from('report_capture_metadata')
          .select()
          .eq('author_id', userId)
          .order('created_at', ascending: false);
      for (final raw in (rows as List)) {
        final m = Map<String, dynamic>.from(raw as Map);
        final mediaUrl = await _resolveMediaUrl(m['media_object_key']?.toString());
        result.add(
          ForumPost(
            id: m['report_id'].toString(),
            authorId: userId,
            authorName: displayName,
            authorUsername: 'saya',
            authorEmailVerified: true,
            description: m['description']?.toString() ?? '',
            location: m['location_label']?.toString() ?? 'Bandar Lampung',
            createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ??
                DateTime.now(),
            category: ReportCategory.fromString(m['category']?.toString()),
            publicationState: _parseState(m['publication_state']?.toString()),
            publicationSource: _parseSource(m['publication_source']?.toString()),
            officialVerification:
                _parseVerif(m['official_verification']?.toString()),
            mediaUrl: mediaUrl,
            isVideo: m['is_video'] == true,
            lat: (m['incident_lat'] as num?)?.toDouble(),
            lng: (m['incident_lng'] as num?)?.toDouble(),
            districtId: m['district_id']?.toString(),
            rejectionReason: m['rejection_reason']?.toString(),
          ),
        );
      }
    } catch (_) {}

    final existingIds = result.map((e) => e.id).toSet();
    final all = await _db.getReports();
    for (final r in all) {
      if (r.reporterName.toLowerCase() == displayName.toLowerCase() &&
          !existingIds.contains(r.id)) {
        result.add(ForumPost.fromPublicReport(PublicReportItem.fromLegacy(r)));
      }
    }
    return result;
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
      final res = await _client.rpc(
        'get_public_comments',
        params: {'p_report_id': reportId},
      );

      return (res as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        return ForumComment(
          id: m['id'].toString(),
          reportId: m['report_id'].toString(),
          authorId: m['author_id'].toString(),
          authorName: m['author_name']?.toString() ?? 'Warga',
          authorUsername: m['author_username']?.toString() ?? 'warga',
          authorAvatarUrl: m['author_avatar_url']?.toString(),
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
      await _client.storage
          .from('report_media_private')
          .upload(objectPath, file);

      onProgress(0.75);
      final reportId = draft.idempotencyKey;
      final locationWithCoords =
          '${draft.locationLabel.trim()} (Lat: ${draft.incidentLat.toStringAsFixed(6)}, Lng: ${draft.incidentLng.toStringAsFixed(6)})';

      await _client.from('report_capture_metadata').insert({
        'report_id': reportId,
        'idempotency_key': draft.idempotencyKey,
        'category': draft.category.dbValue,
        'description': draft.description.trim(),
        'location_label': draft.locationLabel.trim(),
        'capture_lat': draft.captureLat,
        'capture_lng': draft.captureLng,
        'capture_accuracy_m': draft.captureAccuracyMeters,
        'captured_at': draft.capturedAt.toUtc().toIso8601String(),
        'incident_lat': draft.incidentLat,
        'incident_lng': draft.incidentLng,
        'is_pin_adjusted': draft.isPinAdjusted,
        'media_object_key': objectPath,
        'is_video': draft.isVideo,
        'author_id': session.userId,
      });

      onProgress(0.9);
      final finalizedState = await _client.rpc(
        'finalize_report_upload',
        params: {
          'p_report_id': reportId,
          'p_media_object_key': objectPath,
        },
      );

      // Jalankan pemeriksaan AI secara asynchronous tanpa menghambat pengguna.
      final effectiveState = finalizedState?.toString();
      if (AppConfig.aiModerationEnabled &&
          effectiveState != 'published' &&
          effectiveState != 'rejected' &&
          effectiveState != 'removed') {
        unawaited(
          _triggerAsyncAiModeration(
            reportId: reportId,
            idempotencyKey: draft.idempotencyKey,
          ),
        );
      }

      onProgress(1.0);
      _submittedIdempotencyKeys.add(draft.idempotencyKey);
      final resolvedUrl = await _resolveMediaUrl(objectPath);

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
        publicationState: effectiveState == 'published'
            ? PublicationState.published
            : (effectiveState == 'pending_admin'
                ? PublicationState.pendingAdmin
                : PublicationState.pendingValidation),
        publicationSource: PublicationSource.none,
        officialVerification: OfficialVerification.unverified,
        mediaUrl: resolvedUrl ?? objectPath,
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

  Future<void> _triggerAsyncAiModeration({
    required String reportId,
    required String idempotencyKey,
  }) async {
    try {
      await _client.functions
          .invoke(
            'ai-moderate-report',
            body: {
              'report_id': reportId,
              'idempotency_key': idempotencyKey,
            },
          )
          .timeout(const Duration(seconds: 22));
    } catch (_) {
      // Fail-closed: laporan tetap tersimpan di pending_validation / pending_admin.
    }
  }
}
