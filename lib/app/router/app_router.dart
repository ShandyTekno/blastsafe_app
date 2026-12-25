// lib/app/router/app_router.dart
// Konvensi route BlastSafe 2.0 mengikuti USER_FLOW.md dengan proteksi role beta.

import 'package:flutter/material.dart';
import '../../core/models/blast_models.dart';
import '../../core/widgets/state_views.dart';
import '../../screens/admin_screen.dart';
import '../../screens/home_screen.dart';
import '../../screens/kontak_screen.dart';
import '../../screens/laporan_screen.dart';
import '../../screens/notifikasi_screen.dart';
import '../../screens/panduan_screen.dart';
import '../../screens/shelter_screen.dart';
import '../../screens/splash_screen.dart';
import '../shells/admin_shell.dart';
import '../shells/warga_shell.dart';
import '../theme/app_colors.dart';
import 'auth_guard.dart';

class AppRoutes {
  const AppRoutes._();

  static const String splash = '/';
  static const String wargaRoot = '/warga';
  static const String wargaBeranda = '/warga/beranda';
  static const String wargaPeta = '/warga/peta';
  static const String wargaForum = '/warga/forum';
  static const String wargaDarurat = '/warga/darurat';
  static const String wargaProfil = '/warga/profil';
  static const String notifications = '/notifications';
  static const String guides = '/guides';

  static const String adminRoot = '/admin';
  static const String adminDashboard = '/admin/dashboard';
  static const String adminMonitoring = '/admin/monitoring';
  static const String adminLaporan = '/admin/laporan';
  static const String adminKelola = '/admin/kelola';
  static const String adminProfil = '/admin/profil';
}

class AppRouter {
  const AppRouter._();

  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    required UserSession session,
  }) {
    final name = settings.name ?? AppRoutes.splash;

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
          builder: (_) => const SplashScreen(),
        );
      case AppRoutes.wargaRoot:
      case AppRoutes.wargaBeranda:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 0, session: session),
        );
      case AppRoutes.wargaPeta:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 1, session: session),
        );
      case AppRoutes.wargaForum:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 2, session: session),
        );
      case AppRoutes.wargaDarurat:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 3, session: session),
        );
      case AppRoutes.wargaProfil:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _buildWargaShell(initialIndex: 4, session: session),
        );
      case AppRoutes.notifications:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const NotifikasiScreen(),
        );
      case AppRoutes.guides:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const PanduanScreen(),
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

  /// Sementara pada Fase 1, tab Warga membungkus layar existing yang sudah berjalan
  /// agar fungsionalitas v1 tetap terjaga sembari modul 2.0 dibangun di Fase 2–4.
  static Widget _buildWargaShell({
    required int initialIndex,
    required UserSession session,
  }) {
    return WargaShell(
      initialIndex: initialIndex,
      pages: [
        const HomeScreen(),
        const ShelterScreen(),
        const LaporanScreen(),
        const KontakScreen(),
        _Phase1ProfilePlaceholder(session: session),
      ],
    );
  }

  static Widget _buildAdminShell({required int initialIndex}) {
    return AdminShell(
      initialIndex: initialIndex,
      pages: const [
        AdminScreen(),
        AdminScreen(),
        AdminScreen(),
        AdminScreen(),
        AdminScreen(),
      ],
    );
  }
}

class _Phase1ProfilePlaceholder extends StatelessWidget {
  final UserSession session;
  const _Phase1ProfilePlaceholder({required this.session});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: BlastEmptyState(
          icon: Icons.person_outline_rounded,
          title: session.isGuest ? 'Mode Tamu Aktif' : (session.displayName ?? 'Profil Warga'),
          description:
              'Halaman Profil & Gerbang Autentikasi 2.0 (Email, Google, HP OTP, Verifikasi) akan diaktifkan pada Fase 2.',
          actionLabel: 'Uji Login Sheet Tamu',
          onAction: () {
            AuthGuard.guardCitizenAction(
              context: context,
              session: session,
              actionDescription: 'mengakses fitur interaksi dan profil akun',
            );
          },
        ),
      ),
    );
  }
}
