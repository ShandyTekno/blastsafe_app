// lib/app/shells/admin_shell.dart
// AppShell Admin BlastSafe 2.0 — 5 tab terpisah dari warga:
// Dashboard — Monitoring — Laporan — Kelola — Profil.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

class AdminNavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const AdminNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

class AdminShell extends StatefulWidget {
  final int initialIndex;
  final List<Widget> pages;

  const AdminShell({
    super.key,
    this.initialIndex = 0,
    required this.pages,
  });

  static const List<AdminNavItem> items = [
    AdminNavItem(
      label: 'Dashboard',
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view_rounded,
    ),
    AdminNavItem(
      label: 'Monitoring',
      icon: Icons.map_outlined,
      activeIcon: Icons.map_rounded,
    ),
    AdminNavItem(
      label: 'Laporan',
      icon: Icons.assignment_turned_in_outlined,
      activeIcon: Icons.assignment_turned_in_rounded,
    ),
    AdminNavItem(
      label: 'Kelola',
      icon: Icons.tune_outlined,
      activeIcon: Icons.tune_rounded,
    ),
    AdminNavItem(
      label: 'Profil',
      icon: Icons.admin_panel_settings_outlined,
      activeIcon: Icons.admin_panel_settings_rounded,
    ),
  ];

  @override
  State<AdminShell> createState() => AdminShellState();
}

class AdminShellState extends State<AdminShell> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    assert(widget.pages.length == 5, 'AdminShell membutuhkan tepat 5 halaman tab');
    _currentIndex = widget.initialIndex.clamp(0, 4);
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
    final isDark = AppColors.isDark(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_currentIndex != 0) {
          switchTab(0);
          return;
        }
        _confirmExitApp();
      },
      child: Scaffold(
        extendBody: true,
        backgroundColor: AppColors.canvasOf(context),
        body: IndexedStack(
          index: _currentIndex,
          children: widget.pages,
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Container(
              height: 64,
              decoration: BoxDecoration(
                color: (isDark ? AppColors.surfaceElevatedDark : Colors.white)
                    .withOpacity(0.95),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: AppColors.hairlineOf(context),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.34 : 0.09),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: List.generate(AdminShell.items.length, (index) {
                  final item = AdminShell.items[index];
                  final isActive = index == _currentIndex;
                  return Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => switchTab(index),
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
                              color: isActive
                                  ? (isDark
                                      ? AppColors.primaryDarkMode
                                          .withOpacity(0.22)
                                      : AppColors.primaryContainer)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Icon(
                              isActive ? item.activeIcon : item.icon,
                              size: 22,
                              color: isActive
                                  ? AppColors.primaryOf(context)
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
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                              color: isActive
                                  ? AppColors.primaryOf(context)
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
    );
  }
}
