import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/auth/email_login_screen.dart';
import 'package:blastsafe/features/auth/email_verification_screen.dart';
import 'package:blastsafe/features/auth/register_screen.dart';
import 'package:blastsafe/features/forum/forum_models.dart';
import 'package:blastsafe/features/moderation_status/report_moderation_status_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

class _NoopAuthRepo implements AuthRepository {
  @override
  Future<bool> checkUsernameAvailability(String username) async => true;
  @override
  Future<UserSession> restoreSession() async => const UserSession.guest();
  @override
  Future<AuthResult> signInWithEmail({required String email, required String password}) async => AuthResult.fail('noop');
  @override
  Future<AuthResult> registerWithEmail({required String fullName, required String username, required String email, required String password}) async => AuthResult.fail('noop');
  @override
  Future<AuthResult> resendVerificationEmail(String email) async => const AuthResult(success: true);
  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async => const AuthResult(success: true);
  @override
  Future<AuthResult> updatePassword(String newPassword) async => AuthResult.fail('noop');
  @override
  Future<AuthResult> signInWithGoogle() async => AuthResult.fail('noop');
  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async => AuthResult.fail('noop');
  @override
  Future<AuthResult> verifyPhoneOtp({required String phoneNumber, required String otpCode}) async => AuthResult.fail('noop');
  @override
  Future<AuthResult> updateProfile({required String userId, required String displayName, required String username, String? bio, String? domicileDistrictId}) async => AuthResult.fail('noop');
  @override
  Future<void> signOut() async {}
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  final longReport = ForumPost(
    id: 'rep_overflow_test',
    authorId: 'u1',
    authorName: 'Warga Sukabumi',
    authorUsername: 'wargasukabumi',
    category: ReportCategory.gangguanJalan,
    description:
        'Laporan uji coba genangan air di Jalan Pangeran Tirtayasa dengan alamat sangat panjang untuk verifikasi responsivitas layar.',
    location:
        'Jalan Pangeran Tirtayasa, Kelurahan Campang Raya, Kecamatan Sukabumi, Kota Bandar Lampung, Lampung 35122',
    lat: -5.402123,
    lng: 105.312345,
    createdAt: DateTime(2026, 12, 26, 1, 30),
    publicationState: PublicationState.pendingValidation,
  );

  for (final width in [320.0, 360.0, 393.0, 412.0]) {
    testWidgets('No overflow at ${width.toInt()}px with 1.25x text scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final errors = <FlutterErrorDetails>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (d) {
        errors.add(d);
        oldHandler?.call(d);
      };
      addTearDown(() => FlutterError.onError = oldHandler);

      Widget wrap(Widget child) {
        return ChangeNotifierProvider<AuthController>(
          create: (_) => AuthController(repository: _NoopAuthRepo()),
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            builder: (context, w) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.25),
              ),
              child: w!,
            ),
            home: child,
          ),
        );
      }

      for (final screen in [
        ReportModerationStatusScreen(post: longReport),
        const EmailVerificationScreen(),
        const EmailLoginScreen(),
        const RegisterScreen(),
      ]) {
        await tester.pumpWidget(wrap(screen));
        await tester.pumpAndSettle();
        expect(errors, isEmpty,
            reason: 'Layout error on ${screen.runtimeType} at ${width}px');
      }
    });
  }
}
