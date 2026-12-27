// lib/features/admin/management/admin_management_repository.dart
// Repository Admin Management terhubung ke Supabase & HTTP probe aktual untuk CCTV.

import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/models/blast_models.dart';
import '../../../models/app_models.dart';
import '../../../services/database_service.dart';
import 'admin_management_models.dart';

abstract class AdminManagementRepository {
  Future<void> updateDistrictStatus({
    required String districtId,
    required DistrictFloodLevel previousLevel,
    required DistrictFloodLevel newLevel,
    required String reason,
    required UserSession admin,
  });
  Future<List<DistrictStatusHistoryItem>> fetchDistrictHistory(String districtId);

  Future<void> saveShelter(Shelter shelter, {File? imageFile});
  Future<void> deleteShelter(String shelterId);

  Future<void> saveCctvCamera(CctvCamera camera);
  Future<void> deleteCctvCamera(String cameraId);
  Future<CctvConnectionProbeResult> probeCctvConnection(CctvCamera camera);

  Future<List<ManagedUserItem>> fetchUsers();
  Future<void> setUserAccountStatus({
    required String userId,
    required AccountStatus newStatus,
    required String reason,
    required UserSession admin,
  });

  Future<List<AdminAuditLogItem>> fetchAuditLogs();
}

class SupabaseAdminManagementRepository implements AdminManagementRepository {
  final DatabaseService _db;

  SupabaseAdminManagementRepository({DatabaseService? db})
      : _db = db ?? DatabaseService();

  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<void> updateDistrictStatus({
    required String districtId,
    required DistrictFloodLevel previousLevel,
    required DistrictFloodLevel newLevel,
    required String reason,
    required UserSession admin,
  }) async {
    try {
      await _client.rpc('admin_update_district_status', params: {
        'p_district_id': districtId,
        'p_new_level': newLevel.name,
        'p_reason': reason.trim(),
      });
    } catch (_) {
      // Fallback kompatibilitas v1 jika RPC/tabel per kecamatan belum dimigrasikan
      await _db.updateAppStatus(newLevel.name, reason.trim());
    }
  }

  @override
  Future<List<DistrictStatusHistoryItem>> fetchDistrictHistory(
    String districtId,
  ) async {
    try {
      final res = await _client
          .from('district_status_history')
          .select()
          .eq('district_id', districtId)
          .order('created_at', ascending: false)
          .limit(20);
      return (res as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        return DistrictStatusHistoryItem(
          id: m['id'].toString(),
          districtId: m['district_id'].toString(),
          previousLevel:
              DistrictFloodLevel.fromString(m['previous_level']?.toString()),
          newLevel: DistrictFloodLevel.fromString(m['new_level']?.toString()),
          reason: m['reason']?.toString() ?? '',
          actorName: m['actor_id']?.toString() ?? 'Admin',
          createdAt:
              DateTime.tryParse(m['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> saveShelter(Shelter shelter, {File? imageFile}) async {
    String? imageUrl = shelter.imageUrl;
    if (imageFile != null) {
      imageUrl = await _db.uploadShelterImage(imageFile);
    }
    await _db.insertOrUpdateShelter(shelter.copyWith(imageUrl: imageUrl));
  }

  @override
  Future<void> deleteShelter(String shelterId) async {
    await _db.deleteShelter(shelterId);
  }

  @override
  Future<void> saveCctvCamera(CctvCamera camera) async {
    final payload = {
      'district_id': camera.districtId.isEmpty ? null : camera.districtId,
      'name': camera.name,
      'address': camera.address,
      'lat': camera.lat,
      'lng': camera.lng,
      'stream_url': camera.streamUrl,
      'official_portal_url': camera.officialPortalUrl,
      'provider_name': camera.providerName,
      'stream_type': camera.streamType,
      'is_active': camera.isActive,
      'health_status': camera.healthStatus.name,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (camera.id.isNotEmpty) {
      await _client
          .from('cctv_cameras')
          .update(payload)
          .eq('id', camera.id)
          .timeout(const Duration(seconds: 20));
    } else {
      await _client
          .from('cctv_cameras')
          .insert(payload)
          .timeout(const Duration(seconds: 20));
    }
  }

  @override
  Future<void> deleteCctvCamera(String cameraId) async {
    await _client.from('cctv_cameras').delete().eq('id', cameraId);
  }

  @override
  Future<CctvConnectionProbeResult> probeCctvConnection(
    CctvCamera camera,
  ) async {
    final now = DateTime.now();
    if (!camera.isActive) {
      return CctvConnectionProbeResult(
        status: CctvStreamStatus.inactive,
        message: 'Kamera berstatus Nonaktif.',
        checkedAt: now,
      );
    }

    final targetUrl = (camera.streamUrl?.trim().isNotEmpty ?? false)
        ? camera.streamUrl!.trim()
        : (camera.officialPortalUrl?.trim() ?? '');
    final uri = Uri.tryParse(targetUrl);

    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return CctvConnectionProbeResult(
        status: CctvStreamStatus.error,
        message: 'URL tidak valid. Hanya skema HTTP/HTTPS yang diizinkan.',
        checkedAt: now,
      );
    }

    try {
      final resp = await http.head(uri).timeout(const Duration(seconds: 6));
      if (resp.statusCode >= 200 && resp.statusCode < 400) {
        if (camera.streamType == 'external') {
          return CctvConnectionProbeResult(
            status: CctvStreamStatus.unsupported,
            message:
                'Portal merespons (HTTP ${resp.statusCode}), memerlukan pembukaan lewat browser resmi.',
            checkedAt: now,
          );
        }
        return CctvConnectionProbeResult(
          status: CctvStreamStatus.live,
          message: 'Endpoint merespons (HTTP ${resp.statusCode}).',
          checkedAt: now,
        );
      }
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        return CctvConnectionProbeResult(
          status: CctvStreamStatus.restricted,
          message:
              'Server CCTV membatasi akses langsung (HTTP ${resp.statusCode}). Buka tayangan melalui Portal CCTV Resmi.',
          checkedAt: now,
        );
      }
      return CctvConnectionProbeResult(
        status: CctvStreamStatus.offline,
        message: 'Server kamera mengembalikan status HTTP ${resp.statusCode}.',
        checkedAt: now,
      );
    } catch (_) {
      return CctvConnectionProbeResult(
        status: CctvStreamStatus.offline,
        message: 'Tidak dapat menjangkau server kamera (timeout/offline).',
        checkedAt: now,
      );
    }
  }

  @override
  Future<List<ManagedUserItem>> fetchUsers() async {
    final res = await _client.rpc('admin_list_users');
    final avatarMap = <String, String?>{};
    try {
      final profRows = await _client
          .from('profiles')
          .select('id, avatar_url')
          .timeout(const Duration(seconds: 8));
      for (final raw in (profRows as List)) {
        final pm = Map<String, dynamic>.from(raw as Map);
        final pid = pm['id']?.toString();
        final av = pm['avatar_url']?.toString().trim();
        if (pid != null && av != null && av.isNotEmpty) {
          avatarMap[pid] = av;
        }
      }
    } catch (_) {}

    return (res as List).map((raw) {
      final m = Map<String, dynamic>.from(raw as Map);
      final uid = m['user_id'].toString();
      final rpcAvatar = m['avatar_url']?.toString().trim();
      final resolvedAvatar =
          (rpcAvatar != null && rpcAvatar.isNotEmpty) ? rpcAvatar : avatarMap[uid];
      return ManagedUserItem(
        userId: uid,
        displayName: m['display_name']?.toString() ?? 'Warga',
        username: m['username']?.toString() ?? 'warga',
        email: m['email']?.toString(),
        avatarUrl: resolvedAvatar,
        emailVerified: m['email_verified'] == true,
        accountStatus: m['account_status']?.toString() == 'blocked'
            ? AccountStatus.blocked
            : AccountStatus.active,
        role: m['role']?.toString() == 'admin'
            ? AccessRole.admin
            : AccessRole.citizen,
        createdAt:
            DateTime.tryParse(m['created_at'].toString()) ?? DateTime.now(),
      );
    }).toList();
  }

  @override
  Future<void> setUserAccountStatus({
    required String userId,
    required AccountStatus newStatus,
    required String reason,
    required UserSession admin,
  }) async {
    await _client.rpc(
      'admin_set_user_account_status',
      params: {
        'p_target_user_id': userId,
        'p_new_status': newStatus.name,
        'p_reason': reason.trim(),
      },
    );
  }

  @override
  Future<List<AdminAuditLogItem>> fetchAuditLogs() async {
    try {
      final res = await _client
          .from('admin_audit_logs')
          .select()
          .order('created_at', ascending: false)
          .limit(50);
      return (res as List).map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        return AdminAuditLogItem(
          id: m['id'].toString(),
          actorName: m['actor_id']?.toString() ?? 'Admin',
          action: m['action']?.toString() ?? '',
          targetType: m['target_type']?.toString() ?? '',
          targetId: m['target_id']?.toString() ?? '',
          reason: m['reason']?.toString() ?? '',
          createdAt:
              DateTime.tryParse(m['created_at'].toString()) ?? DateTime.now(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }
}
