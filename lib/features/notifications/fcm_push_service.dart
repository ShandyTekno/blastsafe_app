// lib/features/notifications/fcm_push_service.dart
// Integrasi Firebase Cloud Messaging (FCM) + Supabase user_device_tokens.
// Firebase hanya digunakan untuk FCM (tanpa Analytics/Auth).
// Jika AppConfig.pushFcmEnabled == false, adapter tetap nonaktif tanpa mengirim push percobaan.

import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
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

  factory IncomingPushPayload.fromRemoteMessage(
    RemoteMessage msg, {
    bool fromBackground = false,
  }) {
    final data = msg.data;
    final rawType = (data['deep_link_type'] ?? '').toString();
    final type = NotificationDeepLinkType.values.firstWhere(
      (t) => t.name == rawType,
      orElse: () => NotificationDeepLinkType.announcement,
    );
    return IncomingPushPayload(
      title: msg.notification?.title ??
          (data['title']?.toString() ?? 'Pemberitahuan BlastSafe'),
      body: msg.notification?.body ?? (data['body']?.toString() ?? ''),
      deepLinkType: type,
      deepLinkTargetId: data['deep_link_target_id']?.toString(),
      fromBackground: fromBackground,
    );
  }
}

@pragma('vm:entry-point')
Future<void> blastsafeFcmBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

abstract class PushNotificationGateway {
  Future<FcmDeviceTokenState> initializeForUser(
    String? userId, {
    void Function(IncomingPushPayload payload)? onForegroundMessage,
    void Function(IncomingPushPayload payload)? onNotificationOpened,
  });
  Future<FcmDeviceTokenState> requestPermissionAndSyncToken(String? userId);
  Future<void> clearTokenOnLogout(String? userId);
  Future<void> handleTokenRefresh({
    required String userId,
    required String newToken,
  });
}

class FcmPushService implements PushNotificationGateway {
  final SupabaseClient? _clientOverride;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedSub;
  bool _firebaseInitialized = false;
  String? _lastSyncedToken;

  FcmPushService({SupabaseClient? client}) : _clientOverride = client;

  SupabaseClient? get _safeClient {
    if (_clientOverride != null) return _clientOverride;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _ensureFirebase() async {
    if (_firebaseInitialized) return true;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      FirebaseMessaging.onBackgroundMessage(blastsafeFcmBackgroundHandler);
      _firebaseInitialized = true;
      return true;
    } catch (e) {
      debugPrint('FCM init skipped: $e');
      return false;
    }
  }

  @override
  Future<FcmDeviceTokenState> initializeForUser(
    String? userId, {
    void Function(IncomingPushPayload payload)? onForegroundMessage,
    void Function(IncomingPushPayload payload)? onNotificationOpened,
  }) async {
    if (!AppConfig.pushFcmEnabled) {
      return FcmDeviceTokenState.unconfigured();
    }
    final ready = await _ensureFirebase();
    if (!ready) {
      return const FcmDeviceTokenState(
        isConfigured: false,
        permissionGranted: false,
        statusMessage: 'Inisialisasi Firebase Messaging belum tersedia.',
      );
    }

    await _onMessageSub?.cancel();
    _onMessageSub = FirebaseMessaging.onMessage.listen((msg) {
      onForegroundMessage?.call(
        IncomingPushPayload.fromRemoteMessage(msg, fromBackground: false),
      );
    });

    await _onOpenedSub?.cancel();
    _onOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
      onNotificationOpened?.call(
        IncomingPushPayload.fromRemoteMessage(msg, fromBackground: true),
      );
    });

    final initialMsg = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMsg != null) {
      onNotificationOpened?.call(
        IncomingPushPayload.fromRemoteMessage(
          initialMsg,
          fromBackground: true,
        ),
      );
    }

    final status = await Permission.notification.status;
    if (status.isGranted && userId != null && userId.isNotEmpty) {
      await _syncCurrentToken(userId);
    }

    await _tokenRefreshSub?.cancel();
    if (userId != null && userId.isNotEmpty) {
      _tokenRefreshSub =
          FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
        handleTokenRefresh(userId: userId, newToken: newToken);
      });
    }

    return FcmDeviceTokenState(
      isConfigured: true,
      permissionGranted: status.isGranted,
      tokenPreview: _lastSyncedToken != null && _lastSyncedToken!.length > 10
          ? '${_lastSyncedToken!.substring(0, 8)}...'
          : _lastSyncedToken,
      statusMessage: status.isGranted
          ? 'FCM aktif dan terhubung dengan Supabase.'
          : 'Izin notifikasi belum diberikan.',
    );
  }

  Future<String?> _syncCurrentToken(String userId) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.trim().isEmpty) return null;
      _lastSyncedToken = token;
      await handleTokenRefresh(userId: userId, newToken: token);
      return token;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<FcmDeviceTokenState> requestPermissionAndSyncToken(
    String? userId,
  ) async {
    if (!AppConfig.pushFcmEnabled) {
      return FcmDeviceTokenState.unconfigured();
    }
    final ready = await _ensureFirebase();
    if (!ready) {
      return const FcmDeviceTokenState(
        isConfigured: false,
        permissionGranted: false,
        statusMessage: 'Firebase Messaging belum siap.',
      );
    }

    final status = await Permission.notification.request();
    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (!status.isGranted) {
      return const FcmDeviceTokenState(
        isConfigured: true,
        permissionGranted: false,
        statusMessage: 'Izin notifikasi ditolak oleh pengguna.',
      );
    }

    String? token;
    if (userId != null && userId.isNotEmpty) {
      token = await _syncCurrentToken(userId);
    }
    return FcmDeviceTokenState(
      isConfigured: true,
      permissionGranted: true,
      tokenPreview: token != null && token.length > 10
          ? '${token.substring(0, 8)}...'
          : token,
      statusMessage: token != null
          ? 'Izin aktif & token perangkat tersinkronisasi.'
          : 'Izin aktif (menunggu token perangkat).',
    );
  }

  @override
  Future<void> handleTokenRefresh({
    required String userId,
    required String newToken,
  }) async {
    if (!AppConfig.pushFcmEnabled) return;
    final client = _safeClient;
    if (client == null || newToken.trim().isEmpty) return;
    try {
      await client.rpc('register_device_token', params: {
        'p_token': newToken.trim(),
        'p_platform': 'android',
      });
    } catch (_) {}
  }

  @override
  Future<void> clearTokenOnLogout(String? userId) async {
    await _tokenRefreshSub?.cancel();
    await _onMessageSub?.cancel();
    await _onOpenedSub?.cancel();

    final client = _safeClient;
    if (client != null && userId != null && userId.isNotEmpty) {
      try {
        if (_lastSyncedToken != null && _lastSyncedToken!.isNotEmpty) {
          await client
              .from('user_device_tokens')
              .update({
                'is_active': false,
                'revoked_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('user_id', userId)
              .eq('token', _lastSyncedToken!);
        } else {
          await client
              .from('user_device_tokens')
              .update({
                'is_active': false,
                'revoked_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('user_id', userId)
              .eq('is_active', true);
        }
      } catch (_) {}
    }
    _lastSyncedToken = null;
  }
}
