// lib/features/notifications/notification_controller.dart
// Controller Pusat Notifikasi Warga, Mesin Kejadian Terdekat (radius tetap 5 km),
// Notifikasi Aktivitas & Moderasi, Broadcast Admin, serta adapter FCM.

import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../app/configuration/app_config.dart';
import '../../app/router/app_router.dart';
import '../../core/models/blast_models.dart';
import '../../services/notification_service.dart';
import '../public_data/public_data_repository.dart';
import 'fcm_push_service.dart';
import 'notification_models.dart';
import 'notification_repository.dart';

class NotificationController extends ChangeNotifier {
  final NotificationRepository _repo;
  final PushNotificationGateway _pushGateway;

  List<BlastNotificationItem> _notifications = [];
  List<BroadcastCampaign> _broadcastHistory = [];
  NotificationPreferences _preferences = const NotificationPreferences();
  FcmDeviceTokenState _fcmState = FcmDeviceTokenState.unconfigured();

  final Set<String> _sentIdempotencyKeys = {};
  final Set<String> _seenDedupeKeys = {};
  final List<DateTime> _recentNearbyTimestamps = [];

  bool _isLoading = false;
  bool _isOffline = false;
  String? _errorMessage;

  NotificationController({
    NotificationRepository? repository,
    PushNotificationGateway? pushGateway,
  })  : _repo = repository ?? SupabaseNotificationRepository(),
        _pushGateway = pushGateway ?? FcmPushService();

  NotificationPreferences get preferences => _preferences;
  FcmDeviceTokenState get fcmState => _fcmState;
  List<BroadcastCampaign> get broadcastHistory =>
      List.unmodifiable(_broadcastHistory);
  bool get isLoading => _isLoading;
  bool get isOffline => _isOffline;
  String? get errorMessage => _errorMessage;

  List<BlastNotificationItem> visibleNotifications(UserSession session) {
    return _notifications.where((n) {
      if (n.isDeleted) return false;
      // Aktivitas personal hanya boleh diakses oleh akun yang berhak
      if (n.category == NotificationCategory.aktivitas) {
        if (session.isGuest || n.recipientUserId != session.userId) {
          return false;
        }
        if (!_preferences.socialActivity) return false;
      } else if (n.category == NotificationCategory.kejadianSekitar) {
        if (!_preferences.nearbyIncidents) return false;
        if (!n.isPublicBroadcast &&
            n.recipientUserId != null &&
            n.recipientUserId != session.userId) {
          return false;
        }
      } else if (n.category == NotificationCategory.peringatan) {
        if (!_preferences.officialAlerts) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  int unreadCount(UserSession session) =>
      visibleNotifications(session).where((n) => !n.isRead).length;

  String? _initializedUserId;

  Future<void> initializeForSession(
    UserSession session, {
    bool force = false,
  }) async {
    if (!force &&
        _initializedUserId != null &&
        _initializedUserId == session.userId &&
        _fcmState.isConfigured) {
      return;
    }
    _initializedUserId = session.userId;

    NotificationService().onTapNotification = handleLocalNotificationTap;

    _fcmState = await _pushGateway.initializeForUser(
      session.userId,
      onForegroundMessage: (payload) =>
          _handleForegroundPush(session, payload),
      onNotificationOpened: handlePushDeepLink,
    );
    if (!session.isGuest && session.userId != null) {
      _preferences = await _repo.fetchPreferences(session.userId!);
    }
    await loadInbox(session);
  }

  void _handleForegroundPush(
    UserSession session,
    IncomingPushPayload payload,
  ) {
    final dedupeKey =
        'fcm|${payload.deepLinkType.name}|${payload.deepLinkTargetId ?? ''}|${payload.title}|${payload.body}';
    if (_seenDedupeKeys.contains(dedupeKey)) return;
    _seenDedupeKeys.add(dedupeKey);

    if (!preferencesAllowsDeepLink(payload.deepLinkType)) return;

    final alreadyInInbox = _notifications.any((n) {
      final sameTarget = payload.deepLinkTargetId != null &&
          payload.deepLinkTargetId!.isNotEmpty &&
          n.deepLinkTargetId == payload.deepLinkTargetId &&
          n.title == payload.title;
      final sameRecentText = n.title == payload.title &&
          n.body == payload.body &&
          DateTime.now().difference(n.createdAt).inMinutes < 10;
      return sameTarget || sameRecentText;
    });
    if (alreadyInInbox) {
      NotificationService().showFcmForegroundNotification(
        title: payload.title,
        body: payload.body,
        payloadData: jsonEncode({
          'deep_link_type': payload.deepLinkType.name,
          'deep_link_target_id': payload.deepLinkTargetId ?? '',
        }),
      );
      return;
    }

    final category = switch (payload.deepLinkType) {
      NotificationDeepLinkType.announcement => NotificationCategory.peringatan,
      NotificationDeepLinkType.district => NotificationCategory.peringatan,
      NotificationDeepLinkType.report => NotificationCategory.aktivitas,
      NotificationDeepLinkType.comment => NotificationCategory.aktivitas,
      NotificationDeepLinkType.shelter => NotificationCategory.kejadianSekitar,
    };

    _notifications = [
      BlastNotificationItem(
        id: 'fcm_${DateTime.now().millisecondsSinceEpoch}',
        title: payload.title,
        body: payload.body,
        category: category,
        priority: payload.deepLinkType == NotificationDeepLinkType.announcement
            ? 'penting'
            : 'normal',
        createdAt: DateTime.now(),
        recipientUserId: session.userId,
        isPublicBroadcast: payload.deepLinkType == NotificationDeepLinkType.announcement,
        deepLinkType: payload.deepLinkType,
        deepLinkTargetId: payload.deepLinkTargetId,
        dedupeKey: dedupeKey,
      ),
      ..._notifications,
    ];
    notifyListeners();

    NotificationService().showFcmForegroundNotification(
      title: payload.title,
      body: payload.body,
      payloadData: jsonEncode({
        'deep_link_type': payload.deepLinkType.name,
        'deep_link_target_id': payload.deepLinkTargetId ?? '',
      }),
    );
  }

  bool preferencesAllowsDeepLink(NotificationDeepLinkType type) {
    switch (type) {
      case NotificationDeepLinkType.announcement:
      case NotificationDeepLinkType.district:
        return _preferences.officialAlerts;
      case NotificationDeepLinkType.shelter:
        return _preferences.nearbyIncidents;
      case NotificationDeepLinkType.report:
      case NotificationDeepLinkType.comment:
        return _preferences.socialActivity;
    }
  }

  void handleLocalNotificationTap(String? rawPayload) {
    if (rawPayload == null || rawPayload.trim().isEmpty) {
      handlePushDeepLink(
        const IncomingPushPayload(
          title: '',
          body: '',
          deepLinkType: NotificationDeepLinkType.announcement,
        ),
      );
      return;
    }
    try {
      final decoded = jsonDecode(rawPayload) as Map<String, dynamic>;
      final rawType = decoded['deep_link_type']?.toString() ?? '';
      final type = NotificationDeepLinkType.values.firstWhere(
        (t) => t.name == rawType,
        orElse: () => NotificationDeepLinkType.announcement,
      );
      handlePushDeepLink(
        IncomingPushPayload(
          title: '',
          body: '',
          deepLinkType: type,
          deepLinkTargetId: decoded['deep_link_target_id']?.toString(),
          fromBackground: true,
        ),
      );
    } catch (_) {}
  }

  void handlePushDeepLink(IncomingPushPayload payload) {
    final nav = AppRouter.navigatorKey.currentState;
    if (nav == null) return;
    switch (payload.deepLinkType) {
      case NotificationDeepLinkType.shelter:
        nav.pushNamed(AppRoutes.wargaPeta);
        break;
      case NotificationDeepLinkType.report:
      case NotificationDeepLinkType.comment:
        nav.pushNamed(AppRoutes.notifications);
        break;
      case NotificationDeepLinkType.announcement:
      case NotificationDeepLinkType.district:
        nav.pushNamed(AppRoutes.notifications);
        break;
    }
  }

  Future<void> loadInbox(UserSession session, {bool simulateOffline = false}) async {
    _isLoading = true;
    _errorMessage = null;
    _isOffline = simulateOffline;
    notifyListeners();

    if (simulateOffline) {
      _isLoading = false;
      _errorMessage = 'Perangkat sedang offline. Menampilkan data cache terakhir.';
      notifyListeners();
      return;
    }

    try {
      final fetched = await _repo.fetchNotifications(session: session);
      // Pertahankan notifikasi lokal in-session yang belum ada di server (mis. aktivitas/nearby)
      final byId = <String, BlastNotificationItem>{
        for (final item in _notifications) item.id: item,
        for (final item in fetched) item.id: item,
      };
      _notifications = byId.values.toList();
      for (final n in _notifications) {
        if (n.dedupeKey != null) _seenDedupeKeys.add(n.dedupeKey!);
      }
    } catch (_) {
      _errorMessage = 'Gagal memuat pusat notifikasi.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> markAsRead(String notificationId) async {
    _notifications = _notifications
        .map((n) => n.id == notificationId ? n.copyWith(isRead: true) : n)
        .toList();
    notifyListeners();
    await _repo.markAsRead(notificationId);
  }

  Future<void> markAllAsRead(UserSession session) async {
    final visibleIds = visibleNotifications(session).map((e) => e.id).toSet();
    _notifications = _notifications
        .map((n) => visibleIds.contains(n.id) ? n.copyWith(isRead: true) : n)
        .toList();
    notifyListeners();
    await _repo.markAllAsRead(session: session);
  }

  Future<void> deleteNotification(String notificationId) async {
    _notifications = _notifications
        .map((n) => n.id == notificationId ? n.copyWith(isDeleted: true) : n)
        .toList();
    notifyListeners();
    await _repo.deleteNotification(notificationId);
  }

  Future<void> updatePreferences({
    required UserSession session,
    required NotificationPreferences updated,
  }) async {
    _preferences = updated;
    notifyListeners();
    if (!session.isGuest && session.userId != null) {
      await _repo.savePreferences(session.userId!, updated);
    }
  }

  Future<void> requestPushPermission(UserSession session) async {
    _fcmState = await _pushGateway.requestPermissionAndSyncToken(session.userId);
    notifyListeners();
  }

  Future<void> onLogout(UserSession session) async {
    await _pushGateway.clearTokenOnLogout(session.userId);
    _initializedUserId = null;
    _notifications.removeWhere(
      (n) => n.category == NotificationCategory.aktivitas,
    );
    _fcmState = FcmDeviceTokenState.unconfigured();
    notifyListeners();
  }

  /// Menghitung jarak Haversine dalam kilometer.
  static double distanceKm({
    required double lat1,
    required double lng1,
    required double lat2,
    required double lng2,
  }) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLng = _degToRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// Mengevaluasi laporan terpublikasi dalam radius tetap 5 km dari lokasi GPS aktual pengguna.
  /// Tidak pernah memakai dropdown kecamatan sebagai lokasi aktual pengguna.
  List<BlastNotificationItem> evaluateNearbyIncidentNotifications({
    required List<PublicReportItem> reports,
    required double? actualUserLat,
    required double? actualUserLng,
    required bool hasLocationPermission,
    required DateTime? gpsCapturedAt,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    if (!hasLocationPermission ||
        actualUserLat == null ||
        actualUserLng == null ||
        gpsCapturedAt == null) {
      return const [];
    }
    // Data GPS > 60 menit dianggap tidak layak untuk notifikasi jarak akurat
    if (refNow.difference(gpsCapturedAt).inMinutes > 60) {
      return const [];
    }

    // Pembatasan frekuensi (maks 5 notifikasi kejadian per 10 menit)
    _recentNearbyTimestamps.removeWhere(
      (t) => refNow.difference(t).inMinutes >= 10,
    );

    final created = <BlastNotificationItem>[];
    for (final report in reports) {
      if (_recentNearbyTimestamps.length >= 5) break;
      if (!report.isPublic || report.lat == null || report.lng == null) {
        continue;
      }

      final dist = distanceKm(
        lat1: actualUserLat,
        lng1: actualUserLng,
        lat2: report.lat!,
        lng2: report.lng!,
      );
      if (dist > AppConfig.nearbyNotificationRadiusKm) {
        continue;
      }

      final dedupeKey = 'nearby_${report.id}';
      if (_seenDedupeKeys.contains(dedupeKey)) {
        continue;
      }

      final sourceLabel =
          report.officialVerification == OfficialVerification.verified
              ? 'Terverifikasi Resmi Admin'
              : (report.publicationSource == PublicationSource.ai
                  ? 'Laporan Warga · Lolos Pemeriksaan AI'
                  : 'Laporan Warga Terpublikasi');

      final notif = BlastNotificationItem(
        id: 'nearby_${report.id}',
        title: '${report.category.label} · ${dist.toStringAsFixed(1)} km dari lokasi Anda',
        body: '$sourceLabel — ${report.location}: ${report.description}',
        category: NotificationCategory.kejadianSekitar,
        priority: report.category == ReportCategory.banjir ? 'penting' : 'normal',
        createdAt: report.createdAt,
        isPublicBroadcast: true,
        deepLinkType: NotificationDeepLinkType.report,
        deepLinkTargetId: report.id,
        reportPublicationSource: report.publicationSource,
        reportVerification: report.officialVerification,
        dedupeKey: dedupeKey,
      );

      _seenDedupeKeys.add(dedupeKey);
      _recentNearbyTimestamps.add(refNow);
      _notifications = [notif, ..._notifications];
      created.add(notif);
    }

    if (created.isNotEmpty) notifyListeners();
    return created;
  }

  /// Mencatat notifikasi aktivitas personal (like, komentar, balasan) atau moderasi privat pelapor.
  void recordPersonalNotification({
    required String recipientUserId,
    required String title,
    required String body,
    required NotificationDeepLinkType deepLinkType,
    String? deepLinkTargetId,
    String? dedupeKey,
  }) {
    if (dedupeKey != null && _seenDedupeKeys.contains(dedupeKey)) return;
    if (dedupeKey != null) _seenDedupeKeys.add(dedupeKey);

    final notif = BlastNotificationItem(
      id: 'act_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      body: body,
      category: NotificationCategory.aktivitas,
      priority: 'normal',
      createdAt: DateTime.now(),
      isPublicBroadcast: false,
      recipientUserId: recipientUserId,
      deepLinkType: deepLinkType,
      deepLinkTargetId: deepLinkTargetId,
      dedupeKey: dedupeKey,
    );
    _notifications = [notif, ..._notifications];
    notifyListeners();
  }

  Future<void> loadBroadcastHistory() async {
    _broadcastHistory = await _repo.fetchBroadcastHistory();
    notifyListeners();
  }

  /// Mengirim broadcast resmi administrator dengan proteksi role & idempotency.
  Future<BroadcastCampaign?> sendAdminBroadcast({
    required String idempotencyKey,
    required String title,
    required String message,
    required NotificationCategory category,
    required String priority,
    required bool targetAllUsers,
    required List<String> targetDistrictIds,
    required UserSession admin,
  }) async {
    if (!admin.isAdmin) return null;
    if (title.trim().isEmpty || message.trim().isEmpty) return null;
    if (!targetAllUsers && targetDistrictIds.isEmpty) return null;
    if (_sentIdempotencyKeys.contains(idempotencyKey)) {
      return _broadcastHistory.firstWhere(
        (c) => c.idempotencyKey == idempotencyKey,
      );
    }

    final draft = BroadcastCampaign(
      id: 'bc_${DateTime.now().millisecondsSinceEpoch}',
      idempotencyKey: idempotencyKey,
      title: title.trim(),
      message: message.trim(),
      category: category,
      priority: priority,
      targetAllUsers: targetAllUsers,
      targetDistrictIds: targetAllUsers ? const [] : targetDistrictIds,
      createdByName: admin.displayName ?? 'Admin',
      createdAt: DateTime.now(),
    );

    final sent = await _repo.sendBroadcast(campaign: draft, admin: admin);
    _sentIdempotencyKeys.add(idempotencyKey);
    _broadcastHistory = [sent, ..._broadcastHistory];

    // Masukkan ke inbox lokal agar langsung tampil di aplikasi
    _notifications = [
      BlastNotificationItem(
        id: 'notif_${sent.id}',
        title: sent.title,
        body: sent.message,
        category: sent.category,
        priority: sent.priority,
        createdAt: sent.createdAt,
        isPublicBroadcast: true,
        targetDistrictIds: sent.targetDistrictIds,
        deepLinkType: NotificationDeepLinkType.announcement,
        deepLinkTargetId: sent.id,
        dedupeKey: 'broadcast_${sent.idempotencyKey}',
      ),
      ..._notifications,
    ];
    notifyListeners();
    return sent;
  }
}
