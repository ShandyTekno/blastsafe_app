// lib/features/notifications/notification_models.dart
// Model kanonik Pusat Notifikasi Warga, Preferensi, Broadcast Admin, dan Status FCM.

import '../../core/models/blast_models.dart';

enum NotificationDeepLinkType {
  report,
  comment,
  shelter,
  district,
  announcement,
}

enum BroadcastDeliveryStatus {
  inAppOnlyFcmUnconfigured,
  dispatchedWithFcm,
  failed;

  String get label {
    switch (this) {
      case BroadcastDeliveryStatus.inAppOnlyFcmUnconfigured:
        return 'Terkirim ke Inbox Aplikasi (Push FCM belum dikonfigurasi)';
      case BroadcastDeliveryStatus.dispatchedWithFcm:
        return 'Terkirim ke Inbox & Push FCM';
      case BroadcastDeliveryStatus.failed:
        return 'Gagal Mengirim';
    }
  }
}

class BlastNotificationItem {
  final String id;
  final String title;
  final String body;
  final NotificationCategory category;
  final String priority; // 'normal' | 'penting' | 'darurat'
  final DateTime createdAt;
  final bool isRead;
  final bool isDeleted;
  final bool isPublicBroadcast;
  final String? recipientUserId;
  final List<String> targetDistrictIds;
  final NotificationDeepLinkType deepLinkType;
  final String? deepLinkTargetId;
  final PublicationSource? reportPublicationSource;
  final OfficialVerification? reportVerification;
  final String? dedupeKey;

  const BlastNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    this.priority = 'normal',
    required this.createdAt,
    this.isRead = false,
    this.isDeleted = false,
    this.isPublicBroadcast = false,
    this.recipientUserId,
    this.targetDistrictIds = const [],
    this.deepLinkType = NotificationDeepLinkType.announcement,
    this.deepLinkTargetId,
    this.reportPublicationSource,
    this.reportVerification,
    this.dedupeKey,
  });

  BlastNotificationItem copyWith({
    bool? isRead,
    bool? isDeleted,
  }) {
    return BlastNotificationItem(
      id: id,
      title: title,
      body: body,
      category: category,
      priority: priority,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
      isDeleted: isDeleted ?? this.isDeleted,
      isPublicBroadcast: isPublicBroadcast,
      recipientUserId: recipientUserId,
      targetDistrictIds: targetDistrictIds,
      deepLinkType: deepLinkType,
      deepLinkTargetId: deepLinkTargetId,
      reportPublicationSource: reportPublicationSource,
      reportVerification: reportVerification,
      dedupeKey: dedupeKey,
    );
  }
}

class NotificationPreferences {
  final bool officialAlerts;
  final bool nearbyIncidents;
  final bool socialActivity;

  const NotificationPreferences({
    this.officialAlerts = true,
    this.nearbyIncidents = true,
    this.socialActivity = true,
  });

  NotificationPreferences copyWith({
    bool? officialAlerts,
    bool? nearbyIncidents,
    bool? socialActivity,
  }) {
    return NotificationPreferences(
      officialAlerts: officialAlerts ?? this.officialAlerts,
      nearbyIncidents: nearbyIncidents ?? this.nearbyIncidents,
      socialActivity: socialActivity ?? this.socialActivity,
    );
  }
}

class BroadcastCampaign {
  final String id;
  final String idempotencyKey;
  final String title;
  final String message;
  final NotificationCategory category;
  final String priority; // 'normal' | 'penting' | 'darurat'
  final bool targetAllUsers;
  final List<String> targetDistrictIds;
  final String createdByName;
  final DateTime createdAt;
  final BroadcastDeliveryStatus deliveryStatus;

  const BroadcastCampaign({
    required this.id,
    required this.idempotencyKey,
    required this.title,
    required this.message,
    this.category = NotificationCategory.peringatan,
    this.priority = 'penting',
    this.targetAllUsers = true,
    this.targetDistrictIds = const [],
    required this.createdByName,
    required this.createdAt,
    this.deliveryStatus = BroadcastDeliveryStatus.inAppOnlyFcmUnconfigured,
  });
}

class FcmDeviceTokenState {
  final bool isConfigured;
  final bool permissionGranted;
  final String? token;
  final DateTime? lastSyncedAt;
  final String statusMessage;

  const FcmDeviceTokenState({
    required this.isConfigured,
    this.permissionGranted = false,
    this.token,
    this.lastSyncedAt,
    required this.statusMessage,
  });

  factory FcmDeviceTokenState.unconfigured() => const FcmDeviceTokenState(
        isConfigured: false,
        permissionGranted: false,
        statusMessage:
            'FCM belum dikonfigurasi. Tidak ada kredensial Firebase aktif; pengiriman menggunakan inbox aplikasi.',
      );
}
