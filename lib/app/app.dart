// lib/app/app.dart
// Root widget BlastSafe 2.0 menggunakan BlastSafeTheme dan AppRouter.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import '../core/models/blast_models.dart';
import '../data/app_provider.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class BlastSafeApp extends StatelessWidget {
  const BlastSafeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: Consumer<AppProvider>(
        builder: (context, provider, _) {
          // Mapping sesi legacy admin sementara ke UserSession 2.0 sampai Fase 2 selesai.
          final session = provider.state.isLoggedIn
              ? UserSession(
                  role: AccessRole.admin,
                  userId: provider.state.currentUser ?? 'legacy-admin',
                  displayName: provider.state.currentUser ?? 'Admin',
                  username: provider.state.currentUser ?? 'admin',
                  emailVerified: true,
                )
              : const UserSession.guest();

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
            onGenerateRoute: (settings) =>
                AppRouter.onGenerateRoute(settings, session: session),
          );
        },
      ),
    );
  }
}
