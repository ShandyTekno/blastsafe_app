// test/fase_15e1_fcm_automation_test.dart
// Pengujian Fase 15E.1: Registrasi token otomatis, pergantian akun, foreground deduplication,
// preferensi pengguna, deep link, dan penonaktifan token saat logout.

import 'dart:convert';
import 'package:blastsafe/app/router/app_router.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/notifications/fcm_push_service.dart';
import 'package:blastsafe/features/notifications/notification_controller.dart';
import 'package:blastsafe/features/notifications/notification_models.dart';
import 'package:blastsafe/features/notifications/notification_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeNotifRepo implements NotificationRepository {
  NotificationPreferences prefs = const NotificationPreferences();
  List<BlastNotificationItem> inbox = [];
  int savePrefCalls = 0;

  @override
  Future<List<BlastNotificationItem>> fetchNotifications({
    required UserSession session,
  }) async =>
      List.from(inbox);

  @override
  Future<void> markAsRead(String notificationId) async {}

  @override
  Future<void> markAllAsRead({required UserSession session}) async {}

  @override
  Future<void> deleteNotification(String notificationId) async {}

  @override
  Future<NotificationPreferences> fetchPreferences(String userId) async => prefs;

  @override
  Future<void> savePreferences(
    String userId,
    NotificationPreferences preferences,
  ) async {
    savePrefCalls++;
    prefs = preferences;
  }

  @override
  Future<List<BroadcastCampaign>> fetchBroadcastHistory() async => const [];

  @override
  Future<BroadcastCampaign> sendBroadcast({
    required BroadcastCampaign campaign,
    required UserSession admin,
  }) async =>
      campaign;
}

class _FakePushGateway implements PushNotificationGateway {
  final List<String?> initializedUsers = [];
  final List<String?> clearedUsers = [];
  final List<String> refreshedTokens = [];
  void Function(IncomingPushPayload payload)? onForeground;
  void Function(IncomingPushPayload payload)? onOpened;

  @override
  Future<FcmDeviceTokenState> initializeForUser(
    String? userId, {
    void Function(IncomingPushPayload payload)? onForegroundMessage,
    void Function(IncomingPushPayload payload)? onNotificationOpened,
  }) async {
    initializedUsers.add(userId);
    onForeground = onForegroundMessage;
    onOpened = onNotificationOpened;
    return const FcmDeviceTokenState(
      isConfigured: true,
      permissionGranted: true,
      statusMessage: 'FCM aktif (test)',
    );
  }

  @override
  Future<FcmDeviceTokenState> requestPermissionAndSyncToken(
    String? userId,
  ) async =>
      const FcmDeviceTokenState(
        isConfigured: true,
        permissionGranted: true,
        statusMessage: 'Granted',
      );

  @override
  Future<void> clearTokenOnLogout(String? userId) async {
    clearedUsers.add(userId);
  }

  @override
  Future<void> handleTokenRefresh({
    required String userId,
    required String newToken,
  }) async {
    refreshedTokens.add('$userId:$newToken');
  }
}

void main() {
  const userA = UserSession(
    userId: 'user_a',
    role: AccessRole.citizen,
    displayName: 'Warga A',
    email: 'a@test.id',
    accountStatus: AccountStatus.active,
    emailVerified: true,
  );
  const userB = UserSession(
    userId: 'user_b',
    role: AccessRole.citizen,
    displayName: 'Warga B',
    email: 'b@test.id',
    accountStatus: AccountStatus.active,
    emailVerified: true,
  );

  test('Auto registration, account switch, logout cleanup & token refresh',
      () async {
    final repo = _FakeNotifRepo();
    final gateway = _FakePushGateway();
    final ctrl = NotificationController(repository: repo, pushGateway: gateway);

    // Login User A
    await ctrl.initializeForSession(userA);
    expect(gateway.initializedUsers, ['user_a']);

    // Memanggil ulang untuk User A yang sama tidak menduplikasi inisialisasi
    await ctrl.initializeForSession(userA);
    expect(gateway.initializedUsers, ['user_a']);

    // Refresh token
    await gateway.handleTokenRefresh(userId: 'user_a', newToken: 'tok_new');
    expect(gateway.refreshedTokens, ['user_a:tok_new']);

    // Logout User A membersihkan token & reset state
    await ctrl.onLogout(userA);
    expect(gateway.clearedUsers, ['user_a']);

    // Login User B setelah logout -> terinisialisasi untuk User B
    await ctrl.initializeForSession(userB);
    expect(gateway.initializedUsers, ['user_a', 'user_b']);
  });

  test('Foreground deduplication & preference filtering', () async {
    final repo = _FakeNotifRepo();
    repo.inbox = [
      BlastNotificationItem(
        id: 'notif_1',
        title: 'Peringatan Banjir',
        body: 'Status Siaga di Kedaton',
        category: NotificationCategory.peringatan,
        priority: 'penting',
        createdAt: DateTime.now(),
        deepLinkType: NotificationDeepLinkType.announcement,
        deepLinkTargetId: 'ann_1',
      ),
    ];
    final gateway = _FakePushGateway();
    final ctrl = NotificationController(repository: repo, pushGateway: gateway);
    await ctrl.initializeForSession(userA);

    // Push foreground yang sama dengan inbox tidak menduplikasi item inbox
    gateway.onForeground?.call(
      const IncomingPushPayload(
        title: 'Peringatan Banjir',
        body: 'Status Siaga di Kedaton',
        deepLinkType: NotificationDeepLinkType.announcement,
        deepLinkTargetId: 'ann_1',
      ),
    );
    expect(ctrl.visibleNotifications(userA).length, 1);

    // Nonaktifkan officialAlerts -> push pengumuman diblokir preferensi
    await ctrl.updatePreferences(
      session: userA,
      updated: const NotificationPreferences(
        officialAlerts: false,
        nearbyIncidents: true,
        socialActivity: true,
      ),
    );
    expect(
      ctrl.preferencesAllowsDeepLink(NotificationDeepLinkType.announcement),
      isFalse,
    );
    expect(
      ctrl.preferencesAllowsDeepLink(NotificationDeepLinkType.shelter),
      isTrue,
    );
    expect(
      ctrl.preferencesAllowsDeepLink(NotificationDeepLinkType.report),
      isTrue,
    );
  });

  testWidgets('Deep link routes shelter to peta and announcement to notifications',
      (tester) async {
    final repo = _FakeNotifRepo();
    final gateway = _FakePushGateway();
    final ctrl = NotificationController(repository: repo, pushGateway: gateway);
    final pushed = <String?>[];

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: AppRouter.navigatorKey,
        onGenerateRoute: (settings) {
          pushed.add(settings.name);
          return MaterialPageRoute<void>(
            builder: (_) => Scaffold(body: Text(settings.name ?? '')),
          );
        },
        home: const Scaffold(body: Text('home')),
      ),
    );

    ctrl.handleLocalNotificationTap(
      jsonEncode({
        'deep_link_type': 'shelter',
        'deep_link_target_id': 'shl_1',
      }),
    );
    await tester.pumpAndSettle();
    expect(pushed.last, AppRoutes.wargaPeta);

    ctrl.handlePushDeepLink(
      const IncomingPushPayload(
        title: 'Pengumuman',
        body: 'Isi',
        deepLinkType: NotificationDeepLinkType.announcement,
        deepLinkTargetId: 'ann_9',
        fromBackground: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(pushed.last, AppRoutes.notifications);
  });
}
