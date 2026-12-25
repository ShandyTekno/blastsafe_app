// lib/features/admin/management/admin_management_controller.dart
// Controller state untuk Dashboard, Monitoring Wilayah, Shelter, CCTV, User, dan Audit Admin.

import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/models/blast_models.dart';
import '../../../models/app_models.dart';
import 'admin_management_models.dart';
import 'admin_management_repository.dart';

class AdminManagementController extends ChangeNotifier {
  final AdminManagementRepository _repo;

  List<ManagedUserItem> _users = [];
  List<AdminAuditLogItem> _auditLogs = [];
  final Map<String, List<DistrictStatusHistoryItem>> _districtHistory = {};
  bool _isLoading = false;
  String? _errorMessage;

  AdminManagementController({AdminManagementRepository? repository})
      : _repo = repository ?? SupabaseAdminManagementRepository();

  List<ManagedUserItem> get users => List.unmodifiable(_users);

  void clearSessionState() {
    _users = [];
    _auditLogs = [];
    _districtHistory.clear();
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }
  List<AdminAuditLogItem> get auditLogs => List.unmodifiable(_auditLogs);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  List<DistrictStatusHistoryItem> historyForDistrict(String districtId) =>
      List.unmodifiable(_districtHistory[districtId] ?? const []);

  Future<void> loadAll() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repo.fetchUsers(),
        _repo.fetchAuditLogs(),
      ]);
      _users = results[0] as List<ManagedUserItem>;
      _auditLogs = results[1] as List<AdminAuditLogItem>;
    } catch (e) {
      _errorMessage = 'Gagal memuat data manajemen administrator: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadDistrictHistory(String districtId) async {
    final serverHistory = await _repo.fetchDistrictHistory(districtId);
    if (serverHistory.isNotEmpty) {
      _districtHistory[districtId] = serverHistory;
      notifyListeners();
    }
  }

  Future<bool> updateDistrictStatus({
    required DistrictInfo district,
    required DistrictFloodLevel newLevel,
    required String reason,
    required UserSession admin,
  }) async {
    if (!admin.isAdmin || reason.trim().isEmpty) return false;
    await _repo.updateDistrictStatus(
      districtId: district.id,
      previousLevel: district.floodLevel,
      newLevel: newLevel,
      reason: reason.trim(),
      admin: admin,
    );

    final record = DistrictStatusHistoryItem(
      id: 'hist_${DateTime.now().millisecondsSinceEpoch}',
      districtId: district.id,
      previousLevel: district.floodLevel,
      newLevel: newLevel,
      reason: reason.trim(),
      actorName: admin.displayName ?? 'Admin',
      createdAt: DateTime.now(),
    );
    _districtHistory[district.id] = [
      record,
      ...(_districtHistory[district.id] ?? []),
    ];
    _appendAudit(
      actorName: admin.displayName ?? 'Admin',
      action: 'update_district_status',
      targetType: 'district',
      targetId: district.name,
      reason: '${district.floodLevel.label} → ${newLevel.label}: $reason',
    );
    return true;
  }

  String? validateShelterInput({
    required String name,
    required String address,
    required int capacity,
    required int occupancy,
  }) {
    if (name.trim().length < 3) return 'Nama shelter minimal 3 karakter.';
    if (address.trim().length < 5) return 'Alamat lengkap wajib diisi.';
    if (capacity <= 0) return 'Kapasitas maksimum harus lebih dari 0.';
    if (occupancy < 0) return 'Jumlah penghuni tidak boleh negatif.';
    if (occupancy > capacity) {
      return 'Jumlah penghuni tidak boleh melebihi kapasitas maksimum.';
    }
    return null;
  }

  Future<bool> saveShelter({
    required Shelter shelter,
    required UserSession admin,
    File? imageFile,
  }) async {
    if (!admin.isAdmin) return false;
    await _repo.saveShelter(shelter, imageFile: imageFile);
    _appendAudit(
      actorName: admin.displayName ?? 'Admin',
      action: 'save_shelter',
      targetType: 'shelter',
      targetId: shelter.name,
      reason: 'Kapasitas ${shelter.currentOccupancy}/${shelter.capacity}',
    );
    return true;
  }

  /// Proteksi penghapusan shelter: blokir jika masih ada pengungsi (`currentOccupancy > 0`).
  Future<String?> deleteShelter({
    required Shelter shelter,
    required UserSession admin,
  }) async {
    if (!admin.isAdmin) return 'Hanya administrator berwenang yang dapat menghapus shelter.';
    if (shelter.currentOccupancy > 0) {
      return 'Shelter masih menampung ${shelter.currentOccupancy} pengungsi. Kosongkan atau relokasi okupansi terlebih dahulu sebelum menghapus permanen.';
    }
    await _repo.deleteShelter(shelter.id);
    _appendAudit(
      actorName: admin.displayName ?? 'Admin',
      action: 'delete_shelter',
      targetType: 'shelter',
      targetId: shelter.name,
      reason: 'Penghapusan shelter kosong',
    );
    return null;
  }

  String? validateCctvInput({
    required String name,
    required String streamUrl,
    required String officialPortalUrl,
    required String streamType,
  }) {
    if (name.trim().length < 3) return 'Nama kamera minimal 3 karakter.';
    if (streamType != 'external' && streamUrl.trim().isEmpty) {
      return 'URL stream publik wajib diisi untuk tipe $streamType.';
    }
    for (final raw in [streamUrl, officialPortalUrl]) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final uri = Uri.tryParse(trimmed);
      if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
        return 'URL harus diawali http:// atau https://';
      }
    }
    return null;
  }

  Future<bool> saveCctvCamera({
    required CctvCamera camera,
    required UserSession admin,
  }) async {
    if (!admin.isAdmin) return false;
    await _repo.saveCctvCamera(camera);
    _appendAudit(
      actorName: admin.displayName ?? 'Admin',
      action: 'save_cctv',
      targetType: 'cctv',
      targetId: camera.name,
      reason: 'Tipe ${camera.streamType} · Aktif: ${camera.isActive}',
    );
    return true;
  }

  Future<bool> deleteCctvCamera({
    required CctvCamera camera,
    required UserSession admin,
  }) async {
    if (!admin.isAdmin) return false;
    await _repo.deleteCctvCamera(camera.id);
    _appendAudit(
      actorName: admin.displayName ?? 'Admin',
      action: 'delete_cctv',
      targetType: 'cctv',
      targetId: camera.name,
      reason: 'Penghapusan kamera CCTV',
    );
    return true;
  }

  Future<CctvConnectionProbeResult> probeCctvConnection(CctvCamera camera) {
    return _repo.probeCctvConnection(camera);
  }

  Future<bool> setUserAccountStatus({
    required ManagedUserItem user,
    required AccountStatus newStatus,
    required String reason,
    required UserSession admin,
  }) async {
    if (!admin.isAdmin || reason.trim().isEmpty) return false;
    await _repo.setUserAccountStatus(
      userId: user.userId,
      newStatus: newStatus,
      reason: reason.trim(),
      admin: admin,
    );
    _users = _users
        .map(
          (u) => u.userId == user.userId
              ? u.copyWith(accountStatus: newStatus)
              : u,
        )
        .toList();
    _appendAudit(
      actorName: admin.displayName ?? 'Admin',
      action: newStatus == AccountStatus.blocked ? 'block_user' : 'unblock_user',
      targetType: 'profile',
      targetId: '@${user.username}',
      reason: reason.trim(),
    );
    return true;
  }

  void _appendAudit({
    required String actorName,
    required String action,
    required String targetType,
    required String targetId,
    required String reason,
  }) {
    _auditLogs = [
      AdminAuditLogItem(
        id: 'audit_${DateTime.now().millisecondsSinceEpoch}',
        actorName: actorName,
        action: action,
        targetType: targetType,
        targetId: targetId,
        reason: reason,
        createdAt: DateTime.now(),
      ),
      ..._auditLogs,
    ];
    notifyListeners();
  }
}
