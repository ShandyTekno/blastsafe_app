// lib/features/admin/management/admin_management_models.dart
// Model kanonik untuk Manajemen Pengguna, Histori Status Kecamatan, dan Audit Log Admin.

import '../../../core/models/blast_models.dart';

class ManagedUserItem {
  final String userId;
  final String displayName;
  final String username;
  final String? email;
  final String? avatarUrl;
  final bool emailVerified;
  final AccountStatus accountStatus;
  final AccessRole role;
  final DateTime createdAt;

  const ManagedUserItem({
    required this.userId,
    required this.displayName,
    required this.username,
    this.email,
    this.avatarUrl,
    this.emailVerified = false,
    this.accountStatus = AccountStatus.active,
    this.role = AccessRole.citizen,
    required this.createdAt,
  });

  ManagedUserItem copyWith({
    AccountStatus? accountStatus,
    String? avatarUrl,
  }) {
    return ManagedUserItem(
      userId: userId,
      displayName: displayName,
      username: username,
      email: email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      emailVerified: emailVerified,
      accountStatus: accountStatus ?? this.accountStatus,
      role: role,
      createdAt: createdAt,
    );
  }
}

class DistrictStatusHistoryItem {
  final String id;
  final String districtId;
  final DistrictFloodLevel previousLevel;
  final DistrictFloodLevel newLevel;
  final String reason;
  final String actorName;
  final DateTime createdAt;

  const DistrictStatusHistoryItem({
    required this.id,
    required this.districtId,
    required this.previousLevel,
    required this.newLevel,
    required this.reason,
    required this.actorName,
    required this.createdAt,
  });
}

class AdminAuditLogItem {
  final String id;
  final String actorName;
  final String action;
  final String targetType;
  final String targetId;
  final String reason;
  final DateTime createdAt;

  const AdminAuditLogItem({
    required this.id,
    required this.actorName,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.reason,
    required this.createdAt,
  });
}

class CctvConnectionProbeResult {
  final CctvStreamStatus status;
  final String message;
  final DateTime checkedAt;

  const CctvConnectionProbeResult({
    required this.status,
    required this.message,
    required this.checkedAt,
  });
}
