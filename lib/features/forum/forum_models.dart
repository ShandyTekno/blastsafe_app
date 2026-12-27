// lib/features/forum/forum_models.dart
// Model kanonik untuk Forum Warga 2.0, Komentar Bersarang, dan Draft Pengiriman Laporan.

import '../../core/models/blast_models.dart';
import '../public_data/public_data_repository.dart';

class ForumPost {
  final String id;
  final String? authorId;
  final String authorName;
  final String authorUsername;
  final String? authorAvatarUrl;
  final bool authorEmailVerified;
  final String description;
  final String location;
  final DateTime createdAt;
  final ReportCategory category;
  final PublicationState publicationState;
  final PublicationSource publicationSource;
  final OfficialVerification officialVerification;
  final String? mediaUrl;
  final bool isVideo;
  final double? lat;
  final double? lng;
  final String? districtId;
  final int likeCount;
  final int commentCount;
  final bool isLikedByMe;
  final bool isBookmarkedByMe;
  final String? rejectionReason;
  final RoadAccessStatus roadAccessStatus;
  final DateTime? roadAccessResolvedAt;

  const ForumPost({
    required this.id,
    this.authorId,
    required this.authorName,
    required this.authorUsername,
    this.authorAvatarUrl,
    this.authorEmailVerified = false,
    required this.description,
    required this.location,
    required this.createdAt,
    required this.category,
    this.publicationState = PublicationState.published,
    this.publicationSource = PublicationSource.legacy,
    this.officialVerification = OfficialVerification.unverified,
    this.mediaUrl,
    this.isVideo = false,
    this.lat,
    this.lng,
    this.districtId,
    this.likeCount = 0,
    this.commentCount = 0,
    this.isLikedByMe = false,
    this.isBookmarkedByMe = false,
    this.rejectionReason,
    this.roadAccessStatus = RoadAccessStatus.unknown,
    this.roadAccessResolvedAt,
  });

  bool get isPublic => publicationState.isPublic;

  bool get isActiveRoadDisruption {
    if (!isPublic || !roadAccessStatus.isDisruption) return false;
    if (roadAccessResolvedAt != null) return false;
    return DateTime.now().difference(createdAt).inHours < 24;
  }

  RoadAccessFreshness get roadAccessFreshness => RoadAccessFreshness.evaluate(
        status: roadAccessStatus,
        createdAt: createdAt,
        resolvedAt: roadAccessResolvedAt,
      );

  ForumPost copyWith({
    int? likeCount,
    int? commentCount,
    bool? isLikedByMe,
    bool? isBookmarkedByMe,
    PublicationState? publicationState,
    PublicationSource? publicationSource,
    OfficialVerification? officialVerification,
    RoadAccessStatus? roadAccessStatus,
    DateTime? roadAccessResolvedAt,
  }) {
    return ForumPost(
      id: id,
      authorId: authorId,
      authorName: authorName,
      authorUsername: authorUsername,
      authorAvatarUrl: authorAvatarUrl,
      authorEmailVerified: authorEmailVerified,
      description: description,
      location: location,
      createdAt: createdAt,
      category: category,
      publicationState: publicationState ?? this.publicationState,
      publicationSource: publicationSource ?? this.publicationSource,
      officialVerification: officialVerification ?? this.officialVerification,
      mediaUrl: mediaUrl,
      isVideo: isVideo,
      lat: lat,
      lng: lng,
      districtId: districtId,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      isLikedByMe: isLikedByMe ?? this.isLikedByMe,
      isBookmarkedByMe: isBookmarkedByMe ?? this.isBookmarkedByMe,
      rejectionReason: rejectionReason,
      roadAccessStatus: roadAccessStatus ?? this.roadAccessStatus,
      roadAccessResolvedAt: roadAccessResolvedAt ?? this.roadAccessResolvedAt,
    );
  }

  factory ForumPost.fromPublicReport(PublicReportItem r) {
    final lowerMedia = (r.mediaUrl ?? '').toLowerCase();
    final isVid = r.isVideo ||
        lowerMedia.endsWith('.mp4') ||
        lowerMedia.endsWith('.mov') ||
        lowerMedia.endsWith('.avi');
    return ForumPost(
      id: r.id,
      authorName: r.reporterName,
      authorUsername: (r.reporterUsername != null &&
              r.reporterUsername!.trim().isNotEmpty)
          ? r.reporterUsername!
          : r.reporterName.toLowerCase().replaceAll(' ', ''),
      authorAvatarUrl: r.reporterAvatarUrl,
      description: r.description,
      location: r.location,
      createdAt: r.createdAt,
      category: r.category,
      publicationState: r.publicationState,
      publicationSource: r.publicationSource,
      officialVerification: r.officialVerification,
      mediaUrl: r.mediaUrl,
      isVideo: isVideo,
      lat: r.lat,
      lng: r.lng,
      districtId: r.districtId,
      roadAccessStatus: r.roadAccessStatus,
      roadAccessResolvedAt: r.roadAccessResolvedAt,
    );
  }
}

class ForumComment {
  final String id;
  final String reportId;
  final String authorId;
  final String authorName;
  final String authorUsername;
  final String? authorAvatarUrl;
  final String? parentId;
  final String body;
  final DateTime createdAt;

  const ForumComment({
    required this.id,
    required this.reportId,
    required this.authorId,
    required this.authorName,
    required this.authorUsername,
    this.authorAvatarUrl,
    this.parentId,
    required this.body,
    required this.createdAt,
  });
}

class ReportSubmissionDraft {
  final String idempotencyKey;
  final ReportCategory category;
  final String description;
  final String locationLabel;
  final String mediaFilePath;
  final bool isVideo;
  final double captureLat;
  final double captureLng;
  final double captureAccuracyMeters;
  final DateTime capturedAt;
  final double incidentLat;
  final double incidentLng;
  final bool isPinAdjusted;
  final RoadAccessStatus roadAccessStatus;

  const ReportSubmissionDraft({
    required this.idempotencyKey,
    required this.category,
    required this.description,
    required this.locationLabel,
    required this.mediaFilePath,
    required this.isVideo,
    required this.captureLat,
    required this.captureLng,
    required this.captureAccuracyMeters,
    required this.capturedAt,
    required this.incidentLat,
    required this.incidentLng,
    this.isPinAdjusted = false,
    this.roadAccessStatus = RoadAccessStatus.unknown,
  });
}

class ReportSubmissionResult {
  final bool success;
  final ForumPost? createdPost;
  final String? errorMessage;

  const ReportSubmissionResult({
    required this.success,
    this.createdPost,
    this.errorMessage,
  });
}
