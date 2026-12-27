// lib/features/notifications/notification_repository.dart
// Repository notifikasi masyarakat, preferensi pengguna, dan broadcast administrator.

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/configuration/app_config.dart';
import '../../core/models/blast_models.dart';
import '../../services/database_service.dart';
import 'notification_models.dart';

abstract class NotificationRepository {
  Future<List<BlastNotificationItem>> fetchNotifications({
    required UserSession session,
  });

  Future<void> markAsRead(String notificationId);
  Future<void> markAllAsRead({required UserSession session});
  Future<void> deleteNotification(String notificationId);

  Future<NotificationPreferences> fetchPreferences(String userId);
  Future<void> savePreferences(String userId, NotificationPreferences prefs);

  Future<List<BroadcastCampaign>> fetchBroadcastHistory();
  Future<BroadcastCampaign> sendBroadcast({
    required BroadcastCampaign campaign,
    required UserSession admin,
  });
}

class SupabaseNotificationRepository implements NotificationRepository {
  final SupabaseClient? _clientOverride;

  SupabaseNotificationRepository({SupabaseClient? client})
      : _clientOverride = client;

  SupabaseClient? get _safeClient {
    if (_clientOverride != null) return _clientOverride;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<BlastNotificationItem>> fetchNotifications({
    required UserSession session,
  }) async {
    final items = <BlastNotificationItem>[];
    final client = _safeClient;
    if (client != null) {
      try {
        final rows = await client
            .from('notifications')
            .select()
            .order('created_at', ascending: false)
            .limit(80);
        final stateMap = <String, Map<String, dynamic>>{};
        if (!session.isGuest && session.userId != null) {
          final states = await client
              .from('user_notification_states')
              .select()
              .eq('user_id', session.userId!);
          for (final s in states) {
            stateMap[s['notification_id'].toString()] = s;
          }
        }
        for (final row in rows) {
          final isPublic = row['is_public_broadcast'] == true;
          final recipientId = row['recipient_user_id']?.toString();
          if (!isPublic && (session.isGuest || recipientId != session.userId)) {
            continue;
          }
          final st = stateMap[row['id'].toString()];
          if (st != null && st['is_deleted'] == true) continue;
          final merged = Map<String, dynamic>.from(row);
          if (st != null) {
            merged['is_read'] = st['is_read'] == true;
            merged['is_deleted'] = st['is_deleted'] == true;
          }
          items.add(_fromRow(merged));
        }
        return items;
      } catch (_) {}
    }

    // Fallback ke pengumuman legacy yang sudah ada agar kompatibel sebelum migrasi diterapkan
    final legacy = await DatabaseService().getNotifications();
    for (final n in legacy) {
      items.add(
        BlastNotificationItem(
          id: n.id,
          title: n.title,
          body: n.message,
          category: NotificationCategory.peringatan,
          priority: n.priority,
          createdAt: n.time,
          isRead: n.isRead,
          isPublicBroadcast: true,
          deepLinkType: NotificationDeepLinkType.announcement,
          deepLinkTargetId: n.id,
        ),
      );
    }
    return items;
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    final client = _safeClient;
    final uid = client?.auth.currentUser?.id;
    if (client != null && uid != null) {
      try {
        await client.from('user_notification_states').upsert({
          'notification_id': notificationId,
          'user_id': uid,
          'is_read': true,
          'read_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}
    }
    try {
      await DatabaseService().markNotificationRead(notificationId);
    } catch (_) {}
  }

  @override
  Future<void> markAllAsRead({required UserSession session}) async {
    final client = _safeClient;
    final uid = session.userId ?? client?.auth.currentUser?.id;
    if (client != null && uid != null) {
      try {
        await client
            .from('user_notification_states')
            .update({
              'is_read': true,
              'read_at': DateTime.now().toIso8601String(),
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('user_id', uid);
      } catch (_) {}
    }
    try {
      await DatabaseService().markAllNotificationsRead();
    } catch (_) {}
  }

  @override
  Future<void> deleteNotification(String notificationId) async {
    final client = _safeClient;
    final uid = client?.auth.currentUser?.id;
    if (client != null && uid != null) {
      try {
        await client.from('user_notification_states').upsert({
          'notification_id': notificationId,
          'user_id': uid,
          'is_deleted': true,
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}
    }
  }

  @override
  Future<NotificationPreferences> fetchPreferences(String userId) async {
    final client = _safeClient;
    if (client == null) return const NotificationPreferences();
    try {
      final row = await client
          .from('user_notification_preferences')
          .select()
          .eq('user_id', userId)
          .maybeSingle();
      if (row == null) {
        const defaults = NotificationPreferences();
        await savePreferences(userId, defaults);
        return defaults;
      }
      return NotificationPreferences(
        officialAlerts: row['official_alerts'] != false,
        nearbyIncidents: row['nearby_incidents'] != false,
        socialActivity: row['social_activity'] != false,
      );
    } catch (_) {
      return const NotificationPreferences();
    }
  }

  @override
  Future<void> savePreferences(
    String userId,
    NotificationPreferences prefs,
  ) async {
    final client = _safeClient;
    if (client == null) return;
    try {
      await client.from('user_notification_preferences').upsert({
        'user_id': userId,
        'official_alerts': prefs.officialAlerts,
        'nearby_incidents': prefs.nearbyIncidents,
        'social_activity': prefs.socialActivity,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  @override
  Future<List<BroadcastCampaign>> fetchBroadcastHistory() async {
    final client = _safeClient;
    if (client == null) return const [];
    try {
      final rows = await client
          .from('broadcast_campaigns')
          .select()
          .order('created_at', ascending: false)
          .limit(50);
      return rows
          .map(
            (r) => BroadcastCampaign(
              id: r['id'].toString(),
              idempotencyKey: r['idempotency_key']?.toString() ?? '',
              title: r['title']?.toString() ?? '',
              message: r['message']?.toString() ?? '',
              category: _parseCategory(r['category']?.toString()),
              priority: r['priority']?.toString() ?? 'normal',
              targetAllUsers: r['target_all_users'] != false,
              targetDistrictIds: (r['target_district_ids'] as List?)
                      ?.map((e) => e.toString())
                      .toList() ??
                  const [],
              createdByName: r['created_by_name']?.toString() ?? 'Admin',
              createdAt:
                  DateTime.tryParse(r['created_at']?.toString() ?? '') ??
                      DateTime.now(),
              deliveryStatus: AppConfig.pushFcmEnabled
                  ? BroadcastDeliveryStatus.dispatchedWithFcm
                  : BroadcastDeliveryStatus.inAppOnlyFcmUnconfigured,
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<BroadcastCampaign> sendBroadcast({
    required BroadcastCampaign campaign,
    required UserSession admin,
  }) async {
    if (!admin.isAdmin) {
      throw StateError('Hanya administrator berwenang yang dapat mengirim broadcast.');
    }
    final status = AppConfig.pushFcmEnabled
        ? BroadcastDeliveryStatus.dispatchedWithFcm
        : BroadcastDeliveryStatus.inAppOnlyFcmUnconfigured;

    final client = _safeClient;
    if (client != null) {
      try {
        await client.rpc('admin_send_broadcast', params: {
          'p_idempotency_key': campaign.idempotencyKey,
          'p_title': campaign.title,
          'p_message': campaign.message,
          'p_category': campaign.category.name,
          'p_priority': campaign.priority,
          'p_target_all_users': campaign.targetAllUsers,
          'p_target_district_ids': campaign.targetDistrictIds,
        });
      } catch (_) {}
    }

    return BroadcastCampaign(
      id: campaign.id,
      idempotencyKey: campaign.idempotencyKey,
      title: campaign.title,
      message: campaign.message,
      category: campaign.category,
      priority: campaign.priority,
      targetAllUsers: campaign.targetAllUsers,
      targetDistrictIds: campaign.targetDistrictIds,
      createdByName: admin.displayName ?? 'Admin',
      createdAt: campaign.createdAt,
      deliveryStatus: status,
    );
  }

  BlastNotificationItem _fromRow(Map<String, dynamic> row) {
    return BlastNotificationItem(
      id: row['id'].toString(),
      title: row['title']?.toString() ?? '',
      body: row['body']?.toString() ?? '',
      category: _parseCategory(row['category']?.toString()),
      priority: row['priority']?.toString() ?? 'normal',
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now(),
      isRead: row['is_read'] == true,
      isDeleted: row['is_deleted'] == true,
      isPublicBroadcast: row['is_public_broadcast'] == true,
      recipientUserId: row['recipient_user_id']?.toString(),
      targetDistrictIds: (row['target_district_ids'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      deepLinkType: _parseDeepLink(row['deep_link_type']?.toString()),
      deepLinkTargetId: row['deep_link_target_id']?.toString(),
      dedupeKey: row['dedupe_key']?.toString(),
    );
  }

  NotificationCategory _parseCategory(String? raw) {
    switch (raw) {
      case 'kejadianSekitar':
      case 'kejadian_sekitar':
        return NotificationCategory.kejadianSekitar;
      case 'aktivitas':
        return NotificationCategory.aktivitas;
      default:
        return NotificationCategory.peringatan;
    }
  }

  NotificationDeepLinkType _parseDeepLink(String? raw) {
    switch (raw) {
      case 'report':
        return NotificationDeepLinkType.report;
      case 'comment':
        return NotificationDeepLinkType.comment;
      case 'shelter':
        return NotificationDeepLinkType.shelter;
      case 'district':
        return NotificationDeepLinkType.district;
      default:
        return NotificationDeepLinkType.announcement;
    }
  }
}
