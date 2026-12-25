// lib/features/notifications/fcm_push_service.dart
// Arsitektur adapter Firebase Cloud Messaging (FCM) + Supabase user_device_tokens.
// Jika AppConfig.pushFcmEnabled == false, adapter tetap jujur & tidak memalsukan pengiriman push.

import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/configuration/app_config.dart';
import 'notification_models.dart';

class IncomingPushPayload {
  final String title;
  final String body;
  final NotificationDeepLinkType deepLinkType;
  final String? deepLinkTargetId;
  final bool fromBackground;

  const IncomingPushPayload({
    required this.title,
    required this.body,
    this.deepLinkType = NotificationDeepLinkType.announcement,
    this.deepLinkTargetId,
    this.fromBackground = false,
  });
}

abstract class PushNotificationGateway {
  Future<FcmDeviceTokenState> initializeForUser(String? userId);
  Future<FcmDeviceTokenState> requestPermissionAndSyncToken(String? userId);
  Future<void> clearTokenOnLogout(String? userId);
  Future<void> handleTokenRefresh({
    required String userId,
    required String newToken,
  });
}

class FcmPushService implements PushNotificationGateway {
  final SupabaseClient? _clientOverride;

  FcmPushService({SupabaseClient? client}) : _clientOverride = client;

  SupabaseClient? get _safeClient {
    if (_clientOverride != null) return _clientOverride;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<FcmDeviceTokenState> initializeForUser(String? userId) async {
    if (!AppConfig.pushFcmEnabled) {
      return FcmDeviceTokenState.unconfigured();
    }
    final status = await Permission.notification.status;
    return FcmDeviceTokenState(
      isConfigured: true,
      permissionGranted: status.isGranted,
      statusMessage: status.isGranted
          ? 'FCM siap digunakan (menunggu token perangkat).'
          : 'Izin notifikasi belum diberikan.',
    );
  }

  @override
  Future<FcmDeviceTokenState> requestPermissionAndSyncToken(
    String? userId,
  ) async {
    if (!AppConfig.pushFcmEnabled) {
      return FcmDeviceTokenState.unconfigured();
    }
    final status = await Permission.notification.request();
    if (!status.isGranted) {
      return const FcmDeviceTokenState(
        isConfigured: true,
        permissionGranted: false,
        statusMessage: 'Izin notifikasi ditolak oleh pengguna.',
      );
    }
    return const FcmDeviceTokenState(
      isConfigured: true,
      permissionGranted: true,
      statusMessage:
          'Izin aktif. Hubungkan FirebaseMessaging.getToken() setelah google-services.json terpasang.',
    );
  }

  @override
  Future<void> handleTokenRefresh({
    required String userId,
    required String newToken,
  }) async {
    if (!AppConfig.pushFcmEnabled) return;
    final client = _safeClient;
    if (client == null) return;
    try {
      await client.from('user_device_tokens').upsert({
        'user_id': userId,
        'token': newToken,
        'platform': 'android',
        'is_active': true,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  @override
  Future<void> clearTokenOnLogout(String? userId) async {
    if (!AppConfig.pushFcmEnabled || userId == null) return;
    final client = _safeClient;
    if (client == null) return;
    try {
      await client
          .from('user_device_tokens')
          .update({
            'is_active': false,
            'revoked_at': DateTime.now().toIso8601String(),
          })
          .eq('user_id', userId);
    } catch (_) {}
  }
}
