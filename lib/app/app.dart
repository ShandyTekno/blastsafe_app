// lib/app/app.dart
// Root widget BlastSafe 2.0 dengan MultiProvider (Auth, PublicData, Forum, AppProvider).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import '../data/app_provider.dart';
import '../features/admin/management/admin_management_controller.dart';
import '../features/admin/management/admin_management_repository.dart';
import '../features/admin/moderation/admin_moderation_controller.dart';
import '../features/admin/moderation/admin_moderation_repository.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/auth_repository.dart';
import '../features/forum/forum_controller.dart';
import '../features/forum/forum_repository.dart';
import '../features/notifications/notification_controller.dart';
import '../features/notifications/notification_repository.dart';
import '../features/public_data/public_data_controller.dart';
import '../features/public_data/public_data_repository.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

class BlastSafeApp extends StatelessWidget {
  final AuthRepository? authRepository;
  final PublicDataRepository? publicDataRepository;
  final ForumRepository? forumRepository;
  final AdminModerationRepository? adminModerationRepository;
  final AdminManagementRepository? adminManagementRepository;
  final NotificationRepository? notificationRepository;

  const BlastSafeApp({
    super.key,
    this.authRepository,
    this.publicDataRepository,
    this.forumRepository,
    this.adminModerationRepository,
    this.adminManagementRepository,
    this.notificationRepository,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>(
          create: (_) => AuthController(repository: authRepository),
        ),
        ChangeNotifierProvider<PublicDataController>(
          create: (_) => PublicDataController(repository: publicDataRepository),
        ),
        ChangeNotifierProvider<ForumController>(
          create: (_) => ForumController(repository: forumRepository),
        ),
        ChangeNotifierProvider<AdminModerationController>(
          create: (_) => AdminModerationController(
            repository: adminModerationRepository,
          ),
        ),
        ChangeNotifierProvider<AdminManagementController>(
          create: (_) => AdminManagementController(
            repository: adminManagementRepository,
          ),
        ),
        ChangeNotifierProvider<NotificationController>(
          create: (_) => NotificationController(
            repository: notificationRepository,
          ),
        ),
        ChangeNotifierProvider<AppProvider>(
          create: (_) => AppProvider(),
        ),
        ChangeNotifierProvider<ThemeController>(
          create: (_) => ThemeController()..initialize(),
        ),
      ],
      child: Consumer2<AuthController, ThemeController>(
        builder: (context, auth, themeCtrl, _) {
          final platformDark =
              MediaQuery.platformBrightnessOf(context) == Brightness.dark;
          final isDark =
              themeCtrl.preference == BlastThemePreference.system
                  ? platformDark
                  : themeCtrl.isDark;
          final overlayStyle = SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor:
                isDark ? const Color(0xFF0A0E14) : const Color(0xFFFFFFFF),
            systemNavigationBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
          );
          SystemChrome.setSystemUIOverlayStyle(overlayStyle);

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: MaterialApp(
              navigatorKey: AppRouter.navigatorKey,
              title: 'BlastSafe',
              debugShowCheckedModeBanner: false,
              theme: BlastSafeTheme.buildLightTheme(
                fontFamily: themeCtrl.fontFamily.fontFamily,
              ),
              darkTheme: BlastSafeTheme.buildDarkTheme(
                fontFamily: themeCtrl.fontFamily.fontFamily,
              ),
              themeMode: themeCtrl.themeMode,
              builder: (context, child) {
                final mq = MediaQuery.of(context);
                final sysScale = mq.textScaler.scale(1.0);
                final combined =
                    (sysScale * themeCtrl.textScaleFactor).clamp(0.85, 1.45);
                return MediaQuery(
                  data: mq.copyWith(textScaler: TextScaler.linear(combined)),
                  child: child ?? const SizedBox.shrink(),
                );
              },
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [
                Locale('id', 'ID'),
                Locale('en', 'US'),
              ],
              locale: const Locale('id', 'ID'),
              initialRoute: AppRoutes.splash,
              onGenerateRoute: (settings) => AppRouter.onGenerateRoute(
                settings,
                session: auth.session,
              ),
            ),
          );
        },
      ),
    );
  }
}
