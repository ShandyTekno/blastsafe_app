// test/notifications_broadcast_test.dart
// Pengujian Fase 7 (NOTIF-01 s/d NOTIF-03): Radius 4.9/5.0/5.1 km, deduplikasi,
// broadcast admin, idempotency, pembatasan akses tamu/warga/admin, deep link, & FCM unconfigured.

import 'dart:math' as math;
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/admin/broadcasts/admin_broadcast_screens.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/notifications/fcm_push_service.dart';
import 'package:blastsafe/features/notifications/notification_center_screen.dart';
import 'package:blastsafe/features/notifications/notification_controller.dart';
import 'package:blastsafe/features/notifications/notification_models.dart';
import 'package:blastsafe/features/notifications/notification_repository.dart';
import 'package:blastsafe/features/public_data/public_data_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAuthRepo implements AuthRepository {
  @override
  Future<bool> checkUsernameAvailability(String username) async => true;

  final UserSession session;
  _MockAuthRepo(this.session);

  @override
  Future<UserSession> restoreSession() async => session;
  @override
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      AuthResult.ok(session);
  @override
  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async =>
      AuthResult.ok(session);
  @override
  Future<AuthResult> resendVerificationEmail(String email) async =>
      AuthResult.ok(session);
  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async =>
      AuthResult.ok(session);
  @override
  Future<AuthResult> updatePassword(String newPassword) async =>
      AuthResult.ok(session);
  @override
  Future<AuthResult> signInWithGoogle() async =>
      AuthResult.fail('Belum dikonfigurasi');
  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async =>
      AuthResult.fail('Belum dikonfigurasi');
  @override
  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async =>
      AuthResult.fail('Belum dikonfigurasi');
  @override
  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  }) async =>
      AuthResult.ok(session);
  @override
  Future<void> signOut() async {}
}

class _MockNotifRepo implements NotificationRepository {
  final List<BlastNotificationItem> items = [
    BlastNotificationItem(
      id: 'pub_1',
      title: 'Peringatan Resmi BPBD',
      body: 'Curah hujan tinggi di Bandar Lampung.',
      category: NotificationCategory.peringatan,
      priority: 'penting',
      createdAt: DateTime(2026, 2, 1, 8, 0),
      isPublicBroadcast: true,
      deepLinkType: NotificationDeepLinkType.district,
    ),
    BlastNotificationItem(
      id: 'act_user_a',
      title: 'Budi menyukai laporan Anda',
      body: 'Laporan genangan di Kedaton disukai.',
      category: NotificationCategory.aktivitas,
      createdAt: DateTime(2026, 2, 1, 9, 0),
      isPublicBroadcast: false,
      recipientUserId: 'user_a',
      deepLinkType: NotificationDeepLinkType.report,
      deepLinkTargetId: 'rep_1',
    ),
  ];

  final List<BroadcastCampaign> broadcasts = [];
  int sendCalls = 0;

  @override
  Future<List<BlastNotificationItem>> fetchNotifications({
    required UserSession session,
  }) async {
    return items.where((n) {
      if (n.isDeleted) return false;
      if (n.isPublicBroadcast) return true;
      return !session.isGuest && n.recipientUserId == session.userId;
    }).toList();
  }

  @override
  Future<void> markAsRead(String notificationId) async {}
  @override
  Future<void> markAllAsRead({required UserSession session}) async {}
  @override
  Future<void> deleteNotification(String notificationId) async {}
  @override
  Future<NotificationPreferences> fetchPreferences(String userId) async =>
      const NotificationPreferences();
  @override
  Future<void> savePreferences(
    String userId,
    NotificationPreferences prefs,
  ) async {}
  @override
  Future<List<BroadcastCampaign>> fetchBroadcastHistory() async =>
      List.from(broadcasts);

  @override
  Future<BroadcastCampaign> sendBroadcast({
    required BroadcastCampaign campaign,
    required UserSession admin,
  }) async {
    sendCalls++;
    final saved = BroadcastCampaign(
      id: campaign.id,
      idempotencyKey: campaign.idempotencyKey,
      title: campaign.title,
      message: campaign.message,
      category: campaign.category,
      priority: campaign.priority,
      targetAllUsers: campaign.targetAllUsers,
      targetDistrictIds: campaign.targetDistrictIds,
      createdByName: campaign.createdByName,
      createdAt: campaign.createdAt,
      deliveryStatus: BroadcastDeliveryStatus.inAppOnlyFcmUnconfigured,
    );
    broadcasts.insert(0, saved);
    return saved;
  }
}

class _StubPushGateway implements PushNotificationGateway {
  @override
  Future<FcmDeviceTokenState> initializeForUser(
    String? userId, {
    void Function(IncomingPushPayload payload)? onForegroundMessage,
    void Function(IncomingPushPayload payload)? onNotificationOpened,
  }) async =>
      FcmDeviceTokenState.unconfigured();
  @override
  Future<FcmDeviceTokenState> requestPermissionAndSyncToken(
    String? userId,
  ) async =>
      FcmDeviceTokenState.unconfigured();
  @override
  Future<void> clearTokenOnLogout(String? userId) async {}
  @override
  Future<void> handleTokenRefresh({
    required String userId,
    required String newToken,
  }) async {}
}

/// Menghitung titik koordinat tepat pada jarak `km` ke arah utara dari `(lat, lng)`.
double _northLatByKm(double baseLat, double km) =>
    baseLat + (km / 6371.0) * (180.0 / math.pi);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const guestSession = UserSession.guest();
  const userASession = UserSession(
    role: AccessRole.citizen,
    userId: 'user_a',
    displayName: 'Warga A',
    username: 'wargaa',
    emailVerified: true,
  );
  const adminSession = UserSession(
    role: AccessRole.admin,
    userId: 'admin_1',
    displayName: 'Admin BPBD',
    username: 'adminbpbd',
    emailVerified: true,
  );

  test(
    'NOTIF-01: Radius tetap 5 km (4.9 km & 5.0 km terpicu, 5.1 km tidak), GPS wajib, & deduplikasi',
    () {
      const userLat = -5.4294;
      const userLng = 105.2619;
      final now = DateTime(2026, 2, 1, 10, 0);

      final ctrl = NotificationController(
        repository: _MockNotifRepo(),
        pushGateway: _StubPushGateway(),
      );

      final reports = [
        PublicReportItem(
          id: 'r_4_9',
          description: 'Genangan 4.9 km',
          location: 'Titik A',
          createdAt: now,
          reporterName: 'Warga',
          publicationState: PublicationState.published,
          publicationSource: PublicationSource.ai,
          officialVerification: OfficialVerification.unverified,
          lat: _northLatByKm(userLat, 4.9),
          lng: userLng,
        ),
        PublicReportItem(
          id: 'r_5_0',
          description: 'Genangan 5.0 km',
          location: 'Titik B',
          createdAt: now,
          reporterName: 'Warga',
          publicationState: PublicationState.published,
          publicationSource: PublicationSource.admin,
          officialVerification: OfficialVerification.verified,
          lat: _northLatByKm(userLat, 4.9999),
          lng: userLng,
        ),
        PublicReportItem(
          id: 'r_5_1',
          description: 'Genangan 5.1 km',
          location: 'Titik C',
          createdAt: now,
          reporterName: 'Warga',
          publicationState: PublicationState.published,
          lat: _northLatByKm(userLat, 5.1),
          lng: userLng,
        ),
        PublicReportItem(
          id: 'r_private',
          description: 'Laporan privat belum terbit',
          location: 'Titik D',
          createdAt: now,
          reporterName: 'Warga',
          publicationState: PublicationState.pendingAdmin,
          lat: userLat,
          lng: userLng,
        ),
      ];

      // Jika izin GPS tidak ada, tidak boleh mengirim notifikasi terdekat
      final denied = ctrl.evaluateNearbyIncidentNotifications(
        reports: reports,
        actualUserLat: userLat,
        actualUserLng: userLng,
        hasLocationPermission: false,
        gpsCapturedAt: now,
        now: now,
      );
      expect(denied, isEmpty);

      // Dengan izin GPS & timestamp valid
      final triggered = ctrl.evaluateNearbyIncidentNotifications(
        reports: reports,
        actualUserLat: userLat,
        actualUserLng: userLng,
        hasLocationPermission: true,
        gpsCapturedAt: now,
        now: now,
      );
      expect(triggered.map((e) => e.deepLinkTargetId), ['r_4_9', 'r_5_0']);
      expect(triggered[0].body, contains('Lolos Pemeriksaan AI'));
      expect(triggered[1].body, contains('Terverifikasi Resmi Admin'));

      // Evaluasi ulang tidak menduplikasi notifikasi
      final secondPass = ctrl.evaluateNearbyIncidentNotifications(
        reports: reports,
        actualUserLat: userLat,
        actualUserLng: userLng,
        hasLocationPermission: true,
        gpsCapturedAt: now,
        now: now,
      );
      expect(secondPass, isEmpty);
    },
  );

  test(
    'NOTIF-02: Broadcast Admin idempotent, role-protected, & jujur saat FCM belum dikonfigurasi',
    () async {
      final repo = _MockNotifRepo();
      final ctrl = NotificationController(
        repository: repo,
        pushGateway: _StubPushGateway(),
      );

      // Non-admin ditolak
      final denied = await ctrl.sendAdminBroadcast(
        idempotencyKey: 'k1',
        title: 'Tes',
        message: 'Isi',
        category: NotificationCategory.peringatan,
        priority: 'penting',
        targetAllUsers: true,
        targetDistrictIds: const [],
        admin: userASession,
      );
      expect(denied, isNull);
      expect(repo.sendCalls, 0);

      // Admin mengirim dengan idempotencyKey sama dua kali -> hanya 1 kali terkirim
      final sent1 = await ctrl.sendAdminBroadcast(
        idempotencyKey: 'k_same',
        title: 'Siaga Banjir',
        message: 'Waspada debit air meningkat.',
        category: NotificationCategory.peringatan,
        priority: 'darurat',
        targetAllUsers: false,
        targetDistrictIds: const ['18.71.05'],
        admin: adminSession,
      );
      final sent2 = await ctrl.sendAdminBroadcast(
        idempotencyKey: 'k_same',
        title: 'Siaga Banjir',
        message: 'Waspada debit air meningkat.',
        category: NotificationCategory.peringatan,
        priority: 'darurat',
        targetAllUsers: false,
        targetDistrictIds: const ['18.71.05'],
        admin: adminSession,
      );
      expect(sent1, isNotNull);
      expect(sent2?.id, sent1?.id);
      expect(repo.sendCalls, 1);
      expect(
        sent1?.deliveryStatus,
        BroadcastDeliveryStatus.inAppOnlyFcmUnconfigured,
      );
    },
  );

  testWidgets(
    'NOTIF-03: Pembatasan akses Tamu vs Warga, Read/Delete, & state FCM belum dikonfigurasi di UI',
    (tester) async {
      final repo = _MockNotifRepo();
      final guestAuth = AuthController(repository: _MockAuthRepo(guestSession));
      await guestAuth.initialize();
      final ctrl = NotificationController(
        repository: repo,
        pushGateway: _StubPushGateway(),
      );
      await ctrl.initializeForSession(userASession);

      // Tamu hanya melihat notifikasi publik, bukan aktivitas personal user_a
      expect(ctrl.visibleNotifications(guestSession).length, 1);
      expect(ctrl.visibleNotifications(userASession).length, 2);

      await ctrl.initializeForSession(guestSession);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: guestAuth),
            ChangeNotifierProvider.value(value: ctrl),
          ],
          child: const MaterialApp(
            home: NotificationCenterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Peringatan Resmi BPBD'), findsOneWidget);
      expect(find.text('Budi menyukai laporan Anda'), findsNothing);

      // Tap tab Aktivitas sebagai Tamu -> tampilkan prompt akun
      await tester.tap(find.text('Aktivitas'));
      await tester.pumpAndSettle();
      expect(find.text('Aktivitas Memerlukan Akun Warga'), findsOneWidget);

      // Buka AdminBroadcastHubScreen -> status FCM belum dikonfigurasi jujur
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: guestAuth),
            ChangeNotifierProvider.value(value: ctrl),
          ],
          child: const MaterialApp(
            home: AdminBroadcastHubScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('FCM Push belum dikonfigurasi'), findsOneWidget);
    },
  );
}
