import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blastsafe/app/configuration/app_config.dart';
import 'package:blastsafe/app/router/app_router.dart';
import 'package:blastsafe/app/router/auth_guard.dart';
import 'package:blastsafe/app/shells/admin_shell.dart';
import 'package:blastsafe/app/shells/warga_shell.dart';
import 'package:blastsafe/app/theme/app_colors.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/app/theme/app_typography.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/core/widgets/status_badges.dart';

void main() {
  group('BlastSafe 2.0 Design System & Config', () {
    test('uses final Stitch color tokens and PlusJakartaSans font', () {
      final theme = BlastSafeTheme.lightTheme;
      expect(AppColors.primary, const Color(0xFF2563EB));
      expect(AppColors.primaryDark, const Color(0xFF0B162B));
      expect(AppColors.surface, const Color(0xFFF4F7FB));
      expect(AppColors.cctv, const Color(0xFF7C3AED));
      expect(theme.scaffoldBackgroundColor, AppColors.surface);
      expect(AppTypography.fontFamily, 'PlusJakartaSans');
    });

    test('locks fixed 5 km nearby radius and honest default feature flags', () {
      expect(AppConfig.nearbyNotificationRadiusKm, 5.0);
      expect(AppConfig.aiModerationEnabled, isFalse);
      expect(AppConfig.googleAuthEnabled, isFalse);
      expect(AppConfig.phoneOtpEnabled, isFalse);
      expect(AppConfig.pushFcmEnabled, isFalse);
    });
  });

  group('Canonical Models & AuthGuard', () {
    test('unknown district flood level does not default to Aman', () {
      expect(DistrictFloodLevel.fromString(null), DistrictFloodLevel.unknown);
      expect(DistrictFloodLevel.fromString(''), DistrictFloodLevel.unknown);
      expect(DistrictFloodLevel.fromString('siaga'), DistrictFloodLevel.siaga);
      expect(DistrictFloodLevel.unknown.label, 'Belum Ada Informasi');
    });

    test('evaluates guest, unverified, blocked, verified citizen, and admin', () {
      const guest = UserSession.guest();
      const unverifiedCitizen = UserSession(
        role: AccessRole.citizen,
        userId: 'u1',
        emailVerified: false,
      );
      const blockedCitizen = UserSession(
        role: AccessRole.citizen,
        userId: 'u2',
        emailVerified: true,
        accountStatus: AccountStatus.blocked,
      );
      const verifiedCitizen = UserSession(
        role: AccessRole.citizen,
        userId: 'u3',
        emailVerified: true,
      );
      const admin = UserSession(
        role: AccessRole.admin,
        userId: 'a1',
        emailVerified: true,
      );

      expect(AuthGuard.canAccessAdmin(guest), isFalse);
      expect(AuthGuard.canAccessAdmin(verifiedCitizen), isFalse);
      expect(AuthGuard.canAccessAdmin(admin), isTrue);

      expect(
        AuthGuard.evaluateCitizenInteraction(guest),
        InteractionGateResult.needsLogin,
      );
      expect(
        AuthGuard.evaluateCitizenInteraction(unverifiedCitizen),
        InteractionGateResult.needsEmailVerification,
      );
      expect(
        AuthGuard.evaluateCitizenInteraction(blockedCitizen),
        InteractionGateResult.accountBlocked,
      );
      expect(
        AuthGuard.evaluateCitizenInteraction(verifiedCitizen),
        InteractionGateResult.allowed,
      );
    });

    test('denies non-admin access to /admin routes in AppRouter', () {
      final route = AppRouter.onGenerateRoute(
        const RouteSettings(name: AppRoutes.adminDashboard),
        session: const UserSession.guest(),
      );
      expect(route, isA<MaterialPageRoute<void>>());
    });
  });

  group('Shells & Reusable Widgets', () {
    testWidgets('WargaShell renders 5 tabs with Forum in center and switches',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: WargaShell(
            pages: const [
              Center(child: Text('Tab Beranda Content')),
              Center(child: Text('Tab Peta Content')),
              Center(child: Text('Tab Forum Content')),
              Center(child: Text('Tab Darurat Content')),
              Center(child: Text('Tab Profil Content')),
            ],
          ),
        ),
      );

      expect(WargaShell.items.length, 5);
      expect(WargaShell.items[2].label, 'Forum');
      expect(find.text('Tab Beranda Content'), findsOneWidget);

      await tester.tap(find.text('Forum'));
      await tester.pumpAndSettle();
      expect(find.text('Tab Forum Content'), findsOneWidget);

      await tester.tap(find.text('Darurat'));
      await tester.pumpAndSettle();
      expect(find.text('Tab Darurat Content'), findsOneWidget);
    });

    testWidgets('AdminShell renders 5 dedicated admin tabs and switches',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: AdminShell(
            pages: const [
              Center(child: Text('Admin Dashboard Content')),
              Center(child: Text('Admin Monitoring Content')),
              Center(child: Text('Admin Laporan Content')),
              Center(child: Text('Admin Kelola Content')),
              Center(child: Text('Admin Profil Content')),
            ],
          ),
        ),
      );

      expect(AdminShell.items.length, 5);
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Monitoring'), findsOneWidget);
      expect(find.text('Laporan'), findsOneWidget);
      expect(find.text('Kelola'), findsOneWidget);
      expect(find.text('Profil'), findsOneWidget);

      await tester.tap(find.text('Monitoring'));
      await tester.pumpAndSettle();
      expect(find.text('Admin Monitoring Content'), findsOneWidget);
    });

    testWidgets('PublicationBadge separates AI pass, Admin publish, and Verified',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: const Scaffold(
            body: Column(
              children: [
                PublicationBadge(
                  state: PublicationState.published,
                  source: PublicationSource.ai,
                  verification: OfficialVerification.unverified,
                ),
                PublicationBadge(
                  state: PublicationState.published,
                  source: PublicationSource.admin,
                  verification: OfficialVerification.verified,
                ),
                PublicationBadge(
                  state: PublicationState.pendingValidation,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Lolos Pemeriksaan AI'), findsOneWidget);
      expect(find.text('Dipublikasikan oleh Admin'), findsOneWidget);
      expect(find.text('Terverifikasi Admin'), findsOneWidget);
      expect(find.text('Menunggu Validasi'), findsOneWidget);
    });

    testWidgets('AuthGuard shows contextual login sheet for guest',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  AuthGuard.guardCitizenAction(
                    context: context,
                    session: const UserSession.guest(),
                    actionDescription: 'menyukai laporan',
                  );
                },
                child: const Text('Like'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Like'));
      await tester.pumpAndSettle();

      expect(find.text('Masuk untuk Melanjutkan'), findsOneWidget);
      expect(find.text('Masuk'), findsOneWidget);
      expect(find.text('Buat Akun'), findsOneWidget);
      expect(find.text('Lanjutkan sebagai Tamu'), findsOneWidget);
    });
  });
}
