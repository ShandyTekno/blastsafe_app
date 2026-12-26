// test/auth_profile_test.dart
// Pengujian skenario AUTH-01 s.d. AUTH-06 menggunakan MockAuthRepository
// (terpisah secara eksplisit dari integrasi Supabase live).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blastsafe/app/router/app_router.dart';
import 'package:blastsafe/app/router/auth_guard.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_gateway_screen.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/auth/email_login_screen.dart';
import 'package:blastsafe/features/auth/phone_auth_screens.dart';
import 'package:blastsafe/features/onboarding/onboarding_screen.dart';
import 'package:blastsafe/features/profile/profile_sub_screens.dart';
import 'package:blastsafe/features/profile/settings_screens.dart';

/// Mock repository khusus unit/widget test (bukan integrasi Supabase produksi).
class MockAuthRepository implements AuthRepository {
  @override
  Future<bool> checkUsernameAvailability(String username) async => true;

  UserSession currentSession;
  bool failNextLogin = false;

  MockAuthRepository({this.currentSession = const UserSession.guest()});

  @override
  Future<UserSession> restoreSession() async => currentSession;

  @override
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (failNextLogin) {
      return AuthResult.fail('Email atau kata sandi tidak valid.');
    }
    if (email.contains('admin')) {
      currentSession = const UserSession(
        role: AccessRole.admin,
        userId: 'admin-1',
        displayName: 'Admin Uji',
        username: 'adminuji',
        email: 'admin@blastsafe.id',
        emailVerified: true,
      );
      return AuthResult.ok(currentSession);
    }
    if (email.contains('blocked')) {
      return AuthResult.fail('Akun Anda diblokir oleh administrator.');
    }
    if (email.contains('unverified')) {
      currentSession = const UserSession(
        role: AccessRole.citizen,
        userId: 'u-unverified',
        displayName: 'Warga Belum Verif',
        username: 'wargaunverif',
        email: 'unverified@example.com',
        emailVerified: false,
      );
      return AuthResult.ok(currentSession, requiresEmailVerification: true);
    }
    currentSession = const UserSession(
      role: AccessRole.citizen,
      userId: 'u-verified',
      displayName: 'Andi Pratama',
      username: 'andipratama',
      email: 'andi@example.com',
      emailVerified: true,
    );
    return AuthResult.ok(currentSession);
  }

  @override
  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async {
    currentSession = UserSession(
      role: AccessRole.citizen,
      userId: 'u-new',
      displayName: fullName,
      username: username,
      email: email,
      emailVerified: false,
    );
    return AuthResult.ok(currentSession, requiresEmailVerification: true);
  }

  @override
  Future<AuthResult> resendVerificationEmail(String email) async =>
      const AuthResult(success: true);

  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async =>
      const AuthResult(success: true);

  @override
  Future<AuthResult> updatePassword(String newPassword) async =>
      AuthResult.ok(currentSession);

  @override
  Future<AuthResult> signInWithGoogle() async => AuthResult.fail(
        'Masuk dengan Google belum dikonfigurasi pada server saat ini.',
      );

  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async => AuthResult.fail(
        'Masuk dengan Nomor HP (OTP) belum dikonfigurasi pada provider SMS saat ini.',
      );

  @override
  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async {
    currentSession = const UserSession(
      role: AccessRole.citizen,
      userId: 'u-phone',
      displayName: 'Warga HP',
      username: 'wargahp',
      emailVerified: false,
    );
    return AuthResult.ok(
      currentSession,
      requiresEmailVerification: true,
      requiresProfileCompletion: true,
    );
  }

  @override
  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  }) async {
    currentSession = currentSession.copyWith(
      displayName: displayName,
      username: username,
    );
    return AuthResult.ok(currentSession);
  }

  @override
  Future<void> signOut() async {
    currentSession = const UserSession.guest();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AUTH-01: Fresh install onboarding skip -> Guest access', () {
    testWidgets('Onboarding renders 4 steps with Lewati and Tamu shortcut',
        (tester) async {
      final controller = AuthController(repository: MockAuthRepository());
      String? navigatedTo;

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const OnboardingScreen(),
            onGenerateRoute: (settings) {
              navigatedTo = settings.name;
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Warga Home')),
              );
            },
          ),
        ),
      );

      expect(find.text('Lebih Siap Menghadapi Banjir'), findsOneWidget);
      expect(find.text('Lewati'), findsOneWidget);
      expect(find.text('Jelajahi sebagai Tamu'), findsOneWidget);

      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();

      expect(controller.onboardingCompleted, isTrue);
      expect(navigatedTo, AppRoutes.wargaRoot);
    });
  });

  group('AUTH-02: Guest contextual gate & AuthGateway', () {
    testWidgets('AuthGateway shows all auth options + Guest & Emergency access',
        (tester) async {
      final controller = AuthController(repository: MockAuthRepository());

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const AuthGatewayScreen(),
          ),
        ),
      );

      expect(find.text('Masuk dengan Email'), findsOneWidget);
      expect(find.text('Lanjutkan dengan Google'), findsOneWidget);
      expect(find.text('Masuk dengan Nomor HP'), findsOneWidget);
      expect(find.text('Buat Akun Baru'), findsOneWidget);
      expect(find.text('Lanjutkan sebagai Tamu'), findsOneWidget);
      expect(find.text('Akses Cepat Pusat Darurat'), findsOneWidget);
    });
  });

  group('AUTH-03 & AUTH-04: Email unverified, OTP without email, & Google unavailable',
      () {
    test('OTP phone login still requires email verification before interaction',
        () async {
      final controller = AuthController(repository: MockAuthRepository());
      final res = await controller.verifyPhoneOtp(
        phoneNumber: '+628123456789',
        otpCode: '123456',
      );
      expect(res.success, isTrue);
      expect(res.requiresEmailVerification, isTrue);
      expect(
        AuthGuard.evaluateCitizenInteraction(controller.session),
        InteractionGateResult.needsEmailVerification,
      );
    });

    testWidgets('PhoneLoginScreen honestly displays unavailable banner when OTP disabled',
        (tester) async {
      final controller = AuthController(repository: MockAuthRepository());

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const PhoneLoginScreen(),
          ),
        ),
      );

      expect(
        find.textContaining('Layanan SMS OTP belum dikonfigurasi'),
        findsOneWidget,
      );
    });

    test('Google Sign-In returns honest unavailable message when disabled',
        () async {
      final controller = AuthController(repository: MockAuthRepository());
      final res = await controller.signInWithGoogle();
      expect(res.success, isFalse);
      expect(res.errorMessage, contains('belum dikonfigurasi'));
    });
  });

  group('AUTH-05: Shared login role dispatch & admin route protection', () {
    test('Admin login via shared email form sets admin role from backend',
        () async {
      final controller = AuthController(repository: MockAuthRepository());
      final res = await controller.signInWithEmail(
        email: 'admin@blastsafe.id',
        password: 'password123',
      );
      expect(res.success, isTrue);
      expect(controller.session.isAdmin, isTrue);
      expect(AuthGuard.canAccessAdmin(controller.session), isTrue);
    });

    testWidgets('EmailLoginScreen has no public role selector', (tester) async {
      final controller = AuthController(repository: MockAuthRepository());

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const EmailLoginScreen(),
          ),
        ),
      );

      expect(find.text('Pilih Role'), findsNothing);
      expect(find.text('Daftar sebagai Admin'), findsNothing);
      expect(find.text('Selamat Datang Kembali'), findsOneWidget);
    });
  });

  group('AUTH-06 & Profile privacy / fixed 5 km radius', () {
    test('Blocked account is denied citizen interaction and cleared on signOut',
        () async {
      const blocked = UserSession(
        role: AccessRole.citizen,
        userId: 'b1',
        emailVerified: true,
        accountStatus: AccountStatus.blocked,
      );
      expect(
        AuthGuard.evaluateCitizenInteraction(blocked),
        InteractionGateResult.accountBlocked,
      );

      final controller =
          AuthController(repository: MockAuthRepository(currentSession: blocked));
      await controller.initialize();
      await controller.signOut();
      expect(controller.session.isGuest, isTrue);
    });

    testWidgets('PublicUserProfileScreen has no follow/followers or private email',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: const PublicUserProfileScreen(
            displayName: 'Siti Rahma',
            username: 'sitirahma',
            bio: 'Warga Rajabasa',
            totalPublicReports: 4,
            verifiedPublicReports: 2,
          ),
        ),
      );

      expect(find.text('Siti Rahma'), findsOneWidget);
      expect(find.text('@sitirahma'), findsAtLeastNWidgets(1));
      expect(find.text('Ikuti'), findsNothing);
      expect(find.text('Pengikut'), findsNothing);
      expect(find.text('Follow'), findsNothing);
    });

    testWidgets('NotificationSettingsScreen locks fixed 5 km radius without slider',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BlastSafeTheme.lightTheme,
          home: const NotificationSettingsScreen(),
        ),
      );

      expect(find.text('5 km'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
    });
  });
}
