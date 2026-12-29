// lib/app/shells/warga_shell.dart
// AppShell Warga BlastSafe 2.0 — 5 tab tetap sesuai USER_FLOW.md & Stitch final:
// Beranda — Peta — Forum (tengah) — Darurat — Profil.

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/notifications/notification_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

class WargaNavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const WargaNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

class WargaShell extends StatefulWidget {
  final int initialIndex;
  final List<Widget> pages;
  final bool isAdminPreview;
  final VoidCallback? onExitAdminPreview;

  const WargaShell({
    super.key,
    this.initialIndex = 0,
    required this.pages,
    this.isAdminPreview = false,
    this.onExitAdminPreview,
  });

  static const double navCapsuleHeight = 64.0;
  static const double navBottomMargin = 12.0;

  /// Jarak aman dari tepi bawah layar agar FAB, kontrol peta, dan konten scroll
  /// tidak tertutup oleh floating overlay navbar.
  static double overlayBottomClearance(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return bottomInset + navCapsuleHeight + navBottomMargin;
  }

  static const List<WargaNavItem> items = [
    WargaNavItem(
      label: 'Beranda',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    WargaNavItem(
      label: 'Peta',
      icon: Icons.map_outlined,
      activeIcon: Icons.map_rounded,
    ),
    WargaNavItem(
      label: 'Forum',
      icon: Icons.forum_outlined,
      activeIcon: Icons.forum_rounded,
    ),
    WargaNavItem(
      label: 'Darurat',
      icon: Icons.crisis_alert_outlined,
      activeIcon: Icons.crisis_alert_rounded,
    ),
    WargaNavItem(
      label: 'Profil',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  @override
  State<WargaShell> createState() => WargaShellState();
}

class WargaShellState extends State<WargaShell> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    assert(widget.pages.length == 5, 'WargaShell membutuhkan tepat 5 halaman tab');
    _currentIndex = widget.initialIndex.clamp(0, 4);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final session = context.read<AuthController>().session;
        if (!session.isGuest && session.userId != null) {
          context.read<NotificationController>().initializeForSession(session);
        }
      } on ProviderNotFoundException {
        // Standalone mount without AuthController/NotificationController ancestor.
      }
    });
  }

  void switchTab(int index) {
    if (index < 0 || index >= 5 || index == _currentIndex) return;
    setState(() => _currentIndex = index);
  }

  Future<void> _confirmExitApp() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari BlastSafe?'),
        content: const Text(
          'Anda akan keluar dari aplikasi. Anda dapat membukanya kembali kapan saja.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (shouldExit == true) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_currentIndex != 0) {
          switchTab(0);
          return;
        }
        if (widget.isAdminPreview && widget.onExitAdminPreview != null) {
          widget.onExitAdminPreview!();
          return;
        }
        _confirmExitApp();
      },
      child: Scaffold(
        backgroundColor: AppColors.canvasOf(context),
        body: Stack(
          children: [
            Column(
              children: [
                if (widget.isAdminPreview)
                  Material(
                    color: AppColors.primaryDark,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.visibility_outlined,
                              color: AppColors.accentCyan,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Mode Pratinjau Warga (Hak Admin tidak aktif di sini)',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (widget.onExitAdminPreview != null)
                              TextButton(
                                onPressed: widget.onExitAdminPreview,
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.accentCyan,
                                  minimumSize: const Size(48, 32),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                ),
                                child: const Text('Kembali Admin'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: IndexedStack(
                    index: _currentIndex,
                    children: widget.pages,
                  ),
                ),
              ],
            ),
            if (!isKeyboardOpen)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _WargaBottomNavBar(
                  currentIndex: _currentIndex,
                  onTap: switchTab,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WargaBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _WargaBottomNavBar({
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalMargin = screenWidth < 360 ? 12.0 : 14.0;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalMargin,
          0,
          horizontalMargin,
          WargaShell.navBottomMargin,
        ),
        child: Container(
          height: WargaShell.navCapsuleHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.36 : 0.10),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                decoration: BoxDecoration(
                  color: (isDark ? AppColors.surfaceElevatedDark : Colors.white)
                      .withOpacity(isDark ? 0.80 : 0.84),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(isDark ? 0.12 : 0.08),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  children: List.generate(WargaShell.items.length, (index) {
                    final item = WargaShell.items[index];
                    final isActive = index == currentIndex;
                    final isEmergency = index == 3;
                    final activeColor = isEmergency
                        ? AppColors.statusBahaya
                        : AppColors.primaryOf(context);
                    final activeBg = isEmergency
                        ? (isDark
                            ? AppColors.statusBahaya.withOpacity(0.22)
                            : AppColors.bahayaSoft)
                        : (isDark
                            ? AppColors.primaryDarkMode.withOpacity(0.22)
                            : AppColors.primaryContainer);

                    return Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => onTap(index),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              curve: Curves.easeOutCubic,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isActive ? activeBg : Colors.transparent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Icon(
                                isActive ? item.activeIcon : item.icon,
                                size: 22,
                                color: isActive
                                    ? activeColor
                                    : AppColors.textSecondaryOf(context),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.labelS.copyWith(
                                fontSize: 11,
                                fontWeight: isActive
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isActive
                                    ? activeColor
                                    : AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
