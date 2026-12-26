// lib/features/auth/auth_controller.dart
// Controller state autentikasi, onboarding, profil, dan contextual guest gate.

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/router/app_router.dart';
import '../../core/models/blast_models.dart';
import '../forum/forum_repository.dart';
import '../public_data/public_data_repository.dart';
import 'auth_repository.dart';

class AuthController extends ChangeNotifier {
  static const String _kOnboardingCompletedKey = 'blastsafe_onboarding_done_v2';

  final AuthRepository _repo;
  StreamSubscription<AuthState>? _authSub;

  UserSession _session = const UserSession.guest();
  bool _isInitialized = false;
  bool _isLoading = false;
  bool _onboardingCompleted = false;
  String? _pendingEmailForVerification;
  String? _pendingReturnRoute;
  String? _pendingActionLabel;
  bool _adminPreviewAsWarga = false;

  AuthController({AuthRepository? repository})
      : _repo = repository ?? SupabaseAuthRepository();

  UserSession get session => _session;
  bool get isInitialized => _isInitialized;
  bool get isLoading => _isLoading;
  bool get onboardingCompleted => _onboardingCompleted;
  String? get pendingEmailForVerification => _pendingEmailForVerification;
  String? get pendingReturnRoute => _pendingReturnRoute;
  String? get pendingActionLabel => _pendingActionLabel;
  bool get adminPreviewAsWarga => _adminPreviewAsWarga;

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      _onboardingCompleted = prefs.getBool(_kOnboardingCompletedKey) ?? false;
      _session = await _repo.restoreSession();
      _bindSupabaseAuthListener();
    } catch (_) {
      _session = const UserSession.guest();
    } finally {
      _isInitialized = true;
      _isLoading = false;
      notifyListeners();
    }
  }

  void _bindSupabaseAuthListener() {
    if (_repo is! SupabaseAuthRepository || _authSub != null) return;
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen(
        (data) async {
          final event = data.event;
          if (event == AuthChangeEvent.passwordRecovery) {
            _session = await _repo.restoreSession();
            notifyListeners();
            AppRouter.navigatorKey.currentState
                ?.pushNamed(AppRoutes.authResetPassword);
          } else if (event == AuthChangeEvent.signedIn ||
              event == AuthChangeEvent.initialSession ||
              event == AuthChangeEvent.userUpdated ||
              event == AuthChangeEvent.tokenRefreshed) {
            final wasPendingVerification =
                _pendingEmailForVerification != null && !_session.emailVerified;
            final restored = await _repo.restoreSession();
            if (!restored.isBlocked) {
              _session = restored;
              if (_session.emailVerified) {
                _pendingEmailForVerification = null;
              }
              notifyListeners();
              if (event == AuthChangeEvent.signedIn &&
                  wasPendingVerification &&
                  _session.emailVerified) {
                final target = _session.isAdmin
                    ? AppRoutes.adminRoot
                    : (consumeReturnRoute() ?? AppRoutes.wargaRoot);
                AppRouter.navigatorKey.currentState
                    ?.pushNamedAndRemoveUntil(target, (_) => false);
              }
            }
          }
        },
      );
    } catch (_) {
      // Supabase belum diinisialisasi pada lingkungan widget test mock.
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> completeOnboarding() async {
    _onboardingCompleted = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kOnboardingCompletedKey, true);
    } catch (_) {}
  }

  void setPendingContext({String? returnRoute, String? actionLabel}) {
    _pendingReturnRoute = returnRoute;
    _pendingActionLabel = actionLabel;
    notifyListeners();
  }

  void clearPendingContext() {
    _pendingReturnRoute = null;
    _pendingActionLabel = null;
    notifyListeners();
  }

  String? consumeReturnRoute() {
    final route = _pendingReturnRoute;
    _pendingReturnRoute = null;
    _pendingActionLabel = null;
    return route;
  }

  void enterAdminWargaPreview() {
    if (!_session.isAdmin) return;
    _adminPreviewAsWarga = true;
    notifyListeners();
  }

  void exitAdminWargaPreview() {
    _adminPreviewAsWarga = false;
    notifyListeners();
  }

  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await _repo.signInWithEmail(email: email, password: password);
      if (res.success && res.session != null) {
        _session = res.session!;
        _adminPreviewAsWarga = false;
        if (res.requiresEmailVerification) {
          _pendingEmailForVerification = email.trim();
        }
      } else if (res.requiresEmailVerification) {
        _pendingEmailForVerification = email.trim();
      }
      return res;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await _repo.registerWithEmail(
        fullName: fullName,
        username: username,
        email: email,
        password: password,
      );
      if (res.success && res.session != null) {
        _session = res.session!;
        _pendingEmailForVerification = email.trim();
      }
      return res;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<AuthResult> refreshSessionStatus() async {
    _isLoading = true;
    notifyListeners();
    try {
      if (_repo is SupabaseAuthRepository) {
        try {
          await Supabase.instance.client.auth
              .refreshSession()
              .timeout(const Duration(seconds: 12));
        } catch (_) {}
      }
      _session = await _repo
          .restoreSession()
          .timeout(const Duration(seconds: 12), onTimeout: () => _session);
      if (_session.emailVerified) {
        _pendingEmailForVerification = null;
      }
      return AuthResult.ok(
        _session,
        requiresEmailVerification: !_session.emailVerified,
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<AuthResult> resendVerificationEmail(String email) {
    return _repo.resendVerificationEmail(email);
  }

  Future<AuthResult> sendPasswordResetEmail(String email) {
    return _repo.sendPasswordResetEmail(email);
  }

  Future<AuthResult> updatePassword(String newPassword) {
    return _repo.updatePassword(newPassword);
  }

  Future<AuthResult> signInWithGoogle() async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await _repo.signInWithGoogle();
      if (res.success && res.session != null) {
        _session = res.session!;
      }
      return res;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<AuthResult> sendPhoneOtp(String phoneNumber) async {
    _isLoading = true;
    notifyListeners();
    try {
      return await _repo.sendPhoneOtp(phoneNumber);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await _repo.verifyPhoneOtp(
        phoneNumber: phoneNumber,
        otpCode: otpCode,
      );
      if (res.success && res.session != null) {
        _session = res.session!;
      }
      return res;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> checkUsernameAvailability(String username) {
    return _repo.checkUsernameAvailability(username);
  }

  Future<AuthResult> updateProfile({
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
    File? avatarFile,
    String? externalAvatarUrl,
    bool removeAvatar = false,
  }) async {
    final uid = _session.userId;
    if (uid == null) {
      return AuthResult.fail('Anda harus masuk untuk mengubah profil.');
    }
    _isLoading = true;
    notifyListeners();
    try {
      final repo = _repo;
      final AuthResult res;
      if (repo is SupabaseAuthRepository) {
        res = await repo.updateProfileWithAvatar(
          userId: uid,
          displayName: displayName,
          username: username,
          bio: bio,
          domicileDistrictId: domicileDistrictId,
          avatarFile: avatarFile,
          externalAvatarUrl: externalAvatarUrl,
          removeAvatar: removeAvatar,
        );
      } else {
        res = await _repo.updateProfile(
          userId: uid,
          displayName: displayName,
          username: username,
          bio: bio,
          domicileDistrictId: domicileDistrictId,
        );
      }
      if (res.success && res.session != null) {
        _session = res.session!;
      }
      return res;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<AuthResult> deleteOwnAccount({
    required String confirmText,
    String? currentPassword,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final repo = _repo;
      final res = repo is SupabaseAuthRepository
          ? await repo.deleteOwnAccount(
              confirmText: confirmText,
              currentPassword: currentPassword,
            )
          : AuthResult.fail('Layanan penghapusan akun tidak tersedia.');
      if (res.success) {
        await signOut(deferNotify: true);
      }
      return res;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signOut({bool deferNotify = false}) async {
    _isLoading = true;
    if (!deferNotify) notifyListeners();
    try {
      try {
        await _repo.signOut();
      } catch (_) {
        // Tetap bersihkan sesi lokal meskipun signOut remote gagal/kedaluwarsa.
      }
      _session = const UserSession.guest();
      _adminPreviewAsWarga = false;
      _pendingEmailForVerification = null;
      _pendingReturnRoute = null;
      _pendingActionLabel = null;
      // Bersihkan seluruh cache signed URL media privat & image cache saat logout.
      SupabasePublicDataRepository.clearSignedUrlCache();
      SupabaseForumRepository.clearSignedUrlCache();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } finally {
      _isLoading = false;
      if (!deferNotify) notifyListeners();
    }
  }

  void notifySessionChanged() => notifyListeners();
}
