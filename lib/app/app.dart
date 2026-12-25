// lib/app/app.dart
// Root widget BlastSafe 2.0 menggunakan MultiProvider (AuthController + AppProvider),
// BlastSafeTheme, dan AppRouter dengan role guard.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import '../data/app_provider.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/auth_repository.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class BlastSafeApp extends StatelessWidget {
  final AuthRepository? authRepository;

  const BlastSafeApp({super.key, this.authRepository});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>(
          create: (_) => AuthController(repository: authRepository),
        ),
        ChangeNotifierProvider<AppProvider>(
          create: (_) => AppProvider(),
        ),
      ],
      child: Consumer<AuthController>(
        builder: (context, auth, _) {
          return MaterialApp(
            title: 'BlastSafe',
            debugShowCheckedModeBanner: false,
            theme: BlastSafeTheme.lightTheme,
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
          );
        },
      ),
    );
  }
}
