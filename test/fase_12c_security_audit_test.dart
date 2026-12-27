import 'package:flutter_test/flutter_test.dart';
import 'package:blastsafe/app/configuration/app_config.dart';
import 'package:blastsafe/app/router/auth_guard.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/admin/moderation/admin_moderation_controller.dart';
import 'package:blastsafe/features/public_data/public_data_controller.dart';

void main() {
  group('Fase 12C — Security & Production Readiness Checks', () {
    test('Default production feature flags remain safely disabled', () {
      expect(AppConfig.aiModerationEnabled, isFalse);
      expect(AppConfig.useLocalSupabase, isFalse);
      expect(AppConfig.pushFcmEnabled, isFalse);
      expect(AppConfig.phoneOtpEnabled, isFalse);
    });

    test('AuthGuard strictly restricts Admin access to active admins only', () {
      const guest = UserSession.guest();
      const citizen = UserSession(
        role: AccessRole.citizen,
        userId: 'u-cit',
        emailVerified: true,
        accountStatus: AccountStatus.active,
      );
      const blockedAdmin = UserSession(
        role: AccessRole.admin,
        userId: 'u-adm-blk',
        emailVerified: true,
        accountStatus: AccountStatus.blocked,
      );
      const unverifiedAdmin = UserSession(
        role: AccessRole.admin,
        userId: 'u-adm-unv',
        emailVerified: false,
        accountStatus: AccountStatus.active,
      );
      const activeAdmin = UserSession(
        role: AccessRole.admin,
        userId: 'u-adm-ok',
        emailVerified: true,
        accountStatus: AccountStatus.active,
      );

      expect(AuthGuard.canAccessAdmin(guest), isFalse);
      expect(AuthGuard.canAccessAdmin(citizen), isFalse);
      expect(AuthGuard.canAccessAdmin(blockedAdmin), isFalse);
      expect(AuthGuard.canAccessAdmin(unverifiedAdmin), isFalse);
      expect(AuthGuard.canAccessAdmin(activeAdmin), isTrue);
    });

    test('AuthGuard blocks guest, unverified, and blocked citizen interactions',
        () {
      const guest = UserSession.guest();
      const unverified = UserSession(
        role: AccessRole.citizen,
        userId: 'u-1',
        emailVerified: false,
        accountStatus: AccountStatus.active,
      );
      const blocked = UserSession(
        role: AccessRole.citizen,
        userId: 'u-2',
        emailVerified: true,
        accountStatus: AccountStatus.blocked,
      );
      const active = UserSession(
        role: AccessRole.citizen,
        userId: 'u-3',
        emailVerified: true,
        accountStatus: AccountStatus.active,
      );

      expect(
        AuthGuard.evaluateCitizenInteraction(guest),
        InteractionGateResult.needsLogin,
      );
      expect(
        AuthGuard.evaluateCitizenInteraction(unverified),
        InteractionGateResult.needsEmailVerification,
      );
      expect(
        AuthGuard.evaluateCitizenInteraction(blocked),
        InteractionGateResult.accountBlocked,
      );
      expect(
        AuthGuard.evaluateCitizenInteraction(active),
        InteractionGateResult.allowed,
      );
    });

    test('AdminModerationController.clearSessionState clears demo fixtures', () {
      final controller = AdminModerationController();
      controller.toggleAiDemoMode(true);
      expect(controller.isAiDemoMode, isTrue);
      expect(
        controller.allItems.any((e) => e.post.id.startsWith('demo_11d_')),
        isTrue,
      );

      controller.clearSessionState();
      expect(controller.isAiDemoMode, isFalse);
      expect(controller.allItems, isEmpty);
    });

    test('DistrictFloodLevel.unknown never masquerades as aman', () {
      expect(DistrictFloodLevel.unknown.label, 'Belum Ada Informasi');
      expect(DistrictFloodLevel.aman.label, 'Normal');
      expect(DistrictFloodLevel.unknown, isNot(DistrictFloodLevel.aman));
    });

    test('Emergency contacts remain accessible without login (guest)', () {
      final pub = PublicDataController();
      expect(pub.emergencyContacts, isNotEmpty);
    });
  });
}
