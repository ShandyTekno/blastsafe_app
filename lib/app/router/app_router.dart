// lib/app/router/app_router.dart
// Konvensi route BlastSafe 2.0 mengikuti USER_FLOW.md dengan proteksi role.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/state_views.dart';
import '../../features/admin/dashboard/admin_dashboard_screen.dart';
import '../../features/admin/management/admin_manage_screen.dart';
import '../../features/admin/moderation/admin_reports_screen.dart';
import '../../features/admin/monitoring/admin_monitoring_screen.dart';
import '../../features/admin/settings/admin_profile_screen.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/auth/auth_gateway_screen.dart';
import '../../features/auth/email_login_screen.dart';
import '../../features/auth/email_verification_screen.dart';
import '../../features/auth/password_recovery_screens.dart';
import '../../features/auth/phone_auth_screens.dart';
import '../../features/auth/register_screen.dart';
import '../../features/emergency/emergency_screen.dart';
import '../../features/forum/forum_screen.dart';
import '../../features/guides/guides_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/map/map_screen.dart';
import '../../features/notifications/notification_center_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/onboarding/splash_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/profile/profile_sub_screens.dart';
import '../../features/profile/settings_screens.dart';
import '../../features/report_submission/create_report_screen.dart';
import '../shells/admin_shell.dart';
import '../shells/warga_shell.dart';
import '../theme/app_colors.dart';
import 'auth_guard.dart';

class AppRoutes {
  const AppRoutes._();

  // Onboarding & Auth
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String authGateway = '/auth/gateway';
  static const String authEmailLogin = '/auth/login';
  static const String authRegister = '/auth/register';
  static const String authVerifyEmail = '/auth/verify-email';
  static const String authPhoneLogin = '/auth/phone';
  static const String authCompleteProfile = '/auth/complete-profile';
  static const String authForgotPassword = '/auth/forgot-password';
  static const String authResetPassword = '/auth/reset-password';

  // Warga
  static const String wargaRoot = '/warga';
  static const String wargaBeranda = '/warga/beranda';
  static const String wargaPeta = '/warga/peta';
  static const String wargaForum = '/warga/forum';
  static const String wargaDarurat = '/warga/darurat';
  static const String wargaProfil = '/warga/profil';
  static const String createReport = '/report/new';
  static const String notifications = '/notifications';
  static const String guides = '/guides';

  // Profil Sub-routes
  static const String profileEdit = '/profile/edit';
  static const String profileMyReports = '/profile/my-reports';
  static const String profileSavedReports = '/profile/saved';
  static const String profileAccountSettings = '/profile/settings/account';
  static const String profileNotificationSettings =
      '/profile/settings/notifications';
  static const String profilePrivacySettings = '/profile/settings/privacy';

  // Admin
  static const String adminRoot = '/admin';
  static const String adminDashboard = '/admin/dashboard';
  static const String adminMonitoring = '/admin/monitoring';
  static const String adminLaporan = '/admin/laporan';
  static const String adminKelola = '/admin/kelola';
  static const String adminProfil = '/admin/profil';
}

class AppRouter {
  const AppRouter._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    required UserSession session,
  }) {
    final name = settings.name ?? AppRoutes.splash;
    final parsedUri = Uri.tryParse(name);
    final isOAuthCallback = name.contains('auth-callback') ||
        (parsedUri != null &&
            (parsedUri.queryParameters.containsKey('code') ||
                parsedUri.queryParameters.containsKey('access_token') ||
                parsedUri.fragment.contains('access_token') ||
                parsedUri.fragment.contains('code=')));
    if (isOAuthCallback) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const _AuthCallbackLoadingScreen(),
      );
    }
    if (name.contains('reset-password')) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const ResetPasswordScreen(),
      );
    }

    // Proteksi route admin — tidak hanya menyembunyikan tombol di UI.
    if (name.startsWith('/admin') && !AuthGuard.canAccessAdmin(session)) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const Scaffold(
          backgroundColor: AppColors.surface,
          body: BlastErrorState(
            title: 'Akses Ditolak',
            message:
                'Halaman ini khusus Administrator berwenang. Silakan masuk menggunakan akun Admin.',
          ),
        ),
      );
    }

    switch (name) {
      case AppRoutes.splash:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const BlastSplashScreen(),
        );
      case AppRoutes.onboarding:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const OnboardingScreen(),
        );
      case AppRoutes.authGateway:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const AuthGatewayScreen(),
        );
      case AppRoutes.authEmailLogin:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const EmailLoginScreen(),
        );
      case AppRoutes.authRegister:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const RegisterScreen(),
        );
      case AppRoutes.authVerifyEmail:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const EmailVerificationScreen(),
        );
      case AppRoutes.authPhoneLogin:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const PhoneLoginScreen(),
        );
      case AppRoutes.authCompleteProfile:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const CompleteProfileScreen(),
        );
      case AppRoutes.authForgotPassword:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const ForgotPasswordScreen(),
        );
      case AppRoutes.authResetPassword:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const ResetPasswordScreen(),
        );
      case AppRoutes.wargaRoot:
      case AppRoutes.wargaBeranda:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 0),
        );
      case AppRoutes.wargaPeta:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 1),
        );
      case AppRoutes.wargaForum:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 2),
        );
      case AppRoutes.wargaDarurat:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 3),
        );
      case AppRoutes.wargaProfil:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 4),
        );
      case AppRoutes.createReport:
        if (!session.canPerformCitizenActions) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(
              backgroundColor: AppColors.surface,
              body: BlastErrorState(
                title: 'Verifikasi Diperlukan',
                message:
                    'Hanya warga aktif dengan email terverifikasi yang dapat membuat laporan baru.',
              ),
            ),
          );
        }
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const CreateReportScreen(),
        );
      case AppRoutes.notifications:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const NotificationCenterScreen(),
        );
      case AppRoutes.guides:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const GuidesScreenV2(),
        );
      case AppRoutes.profileEdit:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const EditProfileScreen(),
        );
      case AppRoutes.profileMyReports:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const MyReportsScreen(),
        );
      case AppRoutes.profileSavedReports:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SavedReportsScreen(),
        );
      case AppRoutes.profileAccountSettings:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const AccountSettingsScreen(),
        );
      case AppRoutes.profileNotificationSettings:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const NotificationSettingsScreen(),
        );
      case AppRoutes.profilePrivacySettings:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const PrivacySettingsScreen(),
        );
      case AppRoutes.adminRoot:
      case AppRoutes.adminDashboard:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildAdminShell(initialIndex: 0),
        );
      case AppRoutes.adminMonitoring:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildAdminShell(initialIndex: 1),
        );
      case AppRoutes.adminLaporan:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildAdminShell(initialIndex: 2),
        );
      case AppRoutes.adminKelola:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildAdminShell(initialIndex: 3),
        );
      case AppRoutes.adminProfil:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildAdminShell(initialIndex: 4),
        );
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const Scaffold(
            backgroundColor: AppColors.surface,
            body: BlastEmptyState(
              icon: Icons.explore_off_outlined,
              title: 'Halaman Tidak Ditemukan',
              description:
                  'Tautan yang Anda buka tidak tersedia atau sudah dipindahkan.',
            ),
          ),
        );
    }
  }

  static Widget _buildWargaShell({required int initialIndex}) {
    final shellKey = GlobalKey<WargaShellState>();
    return Builder(
      builder: (context) {
        final auth = context.watch<AuthController>();
        return WargaShell(
          key: shellKey,
          initialIndex: initialIndex,
          isAdminPreview: auth.session.isAdmin && auth.adminPreviewAsWarga,
          onExitAdminPreview: () {
            auth.exitAdminWargaPreview();
            Navigator.of(context).pushNamedAndRemoveUntil(
              AppRoutes.adminDashboard,
              (_) => false,
            );
          },
          pages: [
            HomeScreenV2(onSwitchTab: (i) => shellKey.currentState?.switchTab(i)),
            MapScreenV2(onSwitchTab: (i) => shellKey.currentState?.switchTab(i)),
            ForumScreenV2(onSwitchTab: (i) => shellKey.currentState?.switchTab(i)),
            const EmergencyScreenV2(),
            const ProfileScreen(),
          ],
        );
      },
    );
  }

  static Widget _buildAdminShell({required int initialIndex}) {
    final adminShellKey = GlobalKey<AdminShellState>();
    return AdminShell(
      key: adminShellKey,
      initialIndex: initialIndex,
      pages: [
        AdminDashboardScreen(
          onSwitchTab: (i) => adminShellKey.currentState?.switchTab(i),
        ),
        const AdminMonitoringScreen(),
        const AdminReportsScreen(),
        const AdminManageScreen(),
        const AdminProfileScreen(),
      ],
    );
  }
}

class _AuthCallbackLoadingScreen extends StatefulWidget {
  const _AuthCallbackLoadingScreen();

  @override
  State<_AuthCallbackLoadingScreen> createState() =>
      _AuthCallbackLoadingScreenState();
}

class _AuthCallbackLoadingScreenState
    extends State<_AuthCallbackLoadingScreen> {
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolveCallback());
  }

  Future<void> _resolveCallback() async {
    final auth = context.read<AuthController>();
    // Cek cepat hingga 6 detik apakah PKCE/deep link sudah menghasilkan sesi aktif.
    for (var i = 0; i < 12; i++) {
      if (!mounted || _navigated) return;
      if (!auth.session.isGuest && !auth.session.isBlocked) {
        _goToDashboard(auth);
        return;
      }
      if (i == 2 || i == 6) {
        await auth.refreshSessionStatus();
        if (!mounted || _navigated) return;
        if (!auth.session.isGuest && !auth.session.isBlocked) {
          _goToDashboard(auth);
          return;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (!mounted || _navigated) return;
    _navigated = true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Sesi belum terdeteksi otomatis. Silakan masuk dengan akun Anda untuk melanjutkan dan memeriksa status verifikasi email.',
        ),
      ),
    );
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.authEmailLogin,
      (_) => false,
    );
  }

  void _goToDashboard(AuthController auth) {
    if (_navigated) return;
    _navigated = true;
    final target = auth.session.isAdmin
        ? AppRoutes.adminRoot
        : (auth.consumeReturnRoute() ?? AppRoutes.wargaRoot);
    Navigator.of(context).pushNamedAndRemoveUntil(target, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    if (!_navigated && !auth.session.isGuest && !auth.session.isBlocked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _goToDashboard(auth);
      });
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.shield_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 20),
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                const Text(
                  'Sedang masuk ke akun Anda...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Memvalidasi sesi dan profil dari server BlastSafe.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.onSurfaceSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
