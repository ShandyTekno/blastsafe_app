// lib/features/auth/auth_repository.dart
// Abstraksi AuthRepository + implementasi SupabaseAuthRepository.
// Memisahkan kontrak auth agar unit/widget test dapat menggunakan mock repository
// secara eksplisit tanpa mencampurkannya dengan integrasi Supabase produksi.

import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/configuration/app_config.dart';
import '../../core/models/blast_models.dart';

class AuthResult {
  final bool success;
  final UserSession? session;
  final String? errorMessage;
  final bool requiresEmailVerification;
  final bool requiresProfileCompletion;

  const AuthResult({
    required this.success,
    this.session,
    this.errorMessage,
    this.requiresEmailVerification = false,
    this.requiresProfileCompletion = false,
  });

  factory AuthResult.ok(
    UserSession session, {
    bool requiresEmailVerification = false,
    bool requiresProfileCompletion = false,
  }) =>
      AuthResult(
        success: true,
        session: session,
        requiresEmailVerification: requiresEmailVerification,
        requiresProfileCompletion: requiresProfileCompletion,
      );

  factory AuthResult.fail(String message) => AuthResult(
        success: false,
        errorMessage: message,
      );
}

abstract class AuthRepository {
  Future<UserSession> restoreSession();

  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  });

  Future<AuthResult> resendVerificationEmail(String email);

  Future<AuthResult> sendPasswordResetEmail(String email);

  Future<AuthResult> updatePassword(String newPassword);

  Future<AuthResult> signInWithGoogle();

  Future<AuthResult> sendPhoneOtp(String phoneNumber);

  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  });

  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  });

  Future<bool> checkUsernameAvailability(String username);

  Future<void> signOut();
}

/// Implementasi nyata menggunakan Supabase Auth + tabel profiles & user_roles.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<UserSession> restoreSession() async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) return const UserSession.guest();
      return await _buildSessionFromUser(user);
    } catch (_) {
      return const UserSession.guest();
    }
  }

  String? _extractGoogleAvatar(User user) {
    final raw = user.userMetadata?['avatar_url']?.toString() ??
        user.userMetadata?['picture']?.toString();
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.startsWith('https://') || trimmed.startsWith('http://')) {
      return trimmed;
    }
    return null;
  }

  Future<UserSession> _buildSessionFromUser(User user) async {
    AccessRole role = AccessRole.citizen;
    AccountStatus accountStatus = AccountStatus.active;
    String? displayName = user.userMetadata?['display_name']?.toString() ??
        user.userMetadata?['full_name']?.toString() ??
        user.userMetadata?['name']?.toString();
    String? username = user.userMetadata?['username']?.toString();
    final googleAvatarUrl = _extractGoogleAvatar(user);
    String? avatarUrl;
    String? domicileDistrictId;

    // 1. Cek role dari tabel server `user_roles` (tidak pernah percaya role dari client)
    try {
      final roleRow = await _client
          .from('user_roles')
          .select('role')
          .eq('user_id', user.id)
          .maybeSingle();
      if (roleRow != null && roleRow['role']?.toString() == 'admin') {
        role = AccessRole.admin;
      }
    } catch (_) {
      // Tabel user_roles mungkin belum dimigrasikan; tetap fail-closed ke citizen.
    }

    // 2. Cek profil, status blokir, dan penanda persisten suppress_google_avatar
    try {
      final profileRow = await _client
          .from('profiles')
          .select('display_name, username, avatar_url, domicile_district_id, account_status, suppress_google_avatar')
          .eq('id', user.id)
          .maybeSingle();
      if (profileRow != null) {
        displayName = profileRow['display_name']?.toString() ?? displayName;
        username = profileRow['username']?.toString() ?? username;
        avatarUrl = profileRow['avatar_url']?.toString();
        domicileDistrictId = profileRow['domicile_district_id']?.toString();
        final suppressGoogleAvatar = profileRow['suppress_google_avatar'] == true;
        if (profileRow['account_status']?.toString() == 'blocked') {
          accountStatus = AccountStatus.blocked;
        }
        // Sinkronkan foto Google hanya jika avatar kosong, belum dihapus sengaja di server, dan tidak menimpa avatar custom.
        if ((avatarUrl == null || avatarUrl.trim().isEmpty) &&
            googleAvatarUrl != null &&
            !suppressGoogleAvatar &&
            accountStatus == AccountStatus.active) {
          try {
            await _client
                .from('profiles')
                .update({'avatar_url': googleAvatarUrl})
                .eq('id', user.id);
            avatarUrl = googleAvatarUrl;
          } catch (_) {}
        }
      } else if (googleAvatarUrl != null) {
        avatarUrl = googleAvatarUrl;
      }
    } catch (_) {
      avatarUrl = googleAvatarUrl;
    }

    final emailVerified = user.emailConfirmedAt != null;

    return UserSession(
      role: role,
      userId: user.id,
      displayName: displayName ?? user.email?.split('@').first ?? 'Pengguna',
      username: username ?? user.email?.split('@').first ?? 'warga',
      email: user.email,
      emailVerified: emailVerified,
      accountStatus: accountStatus,
      avatarUrl: avatarUrl,
      googleAvatarUrl: googleAvatarUrl,
      domicileDistrictId: domicileDistrictId,
    );
  }

  @override
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = res.user;
      if (user == null) {
        return AuthResult.fail('Email atau kata sandi tidak valid.');
      }
      final session = await _buildSessionFromUser(user);
      if (session.isBlocked) {
        await _client.auth.signOut();
        return AuthResult.fail(
          'Akun Anda diblokir oleh administrator. Informasi publik dan layanan darurat tetap dapat diakses dalam Mode Tamu.',
        );
      }
      return AuthResult.ok(
        session,
        requiresEmailVerification: !session.emailVerified,
        requiresProfileCompletion:
            session.username == null || session.username!.trim().isEmpty,
      );
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('email not confirmed')) {
        return AuthResult(
          success: false,
          errorMessage:
              'Email Anda belum diverifikasi. Silakan periksa kotak masuk atau kirim ulang tautan verifikasi.',
          requiresEmailVerification: true,
        );
      }
      return AuthResult.fail('Email atau kata sandi tidak valid.');
    } catch (_) {
      return AuthResult.fail(
        'Tidak dapat terhubung ke layanan autentikasi. Periksa koneksi internet Anda.',
      );
    }
  }

  @override
  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async {
    try {
      final cleanUsername = username.trim().toLowerCase();
      final res = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: 'blastsafe://auth-callback',
        data: {
          'display_name': fullName.trim(),
          'username': cleanUsername,
        },
      );
      final user = res.user;
      if (user == null) {
        return AuthResult.fail('Pendaftaran gagal. Silakan coba lagi.');
      }

      // Upsert profil awal jika belum dibuat oleh trigger server (role selalu citizen).
      try {
        final existing = await _client
            .from('profiles')
            .select('id')
            .eq('id', user.id)
            .maybeSingle();
        if (existing == null) {
          await _client.from('profiles').insert({
            'id': user.id,
            'display_name': fullName.trim(),
            'username': cleanUsername,
          });
        }
      } catch (_) {}

      final session = UserSession(
        role: AccessRole.citizen,
        userId: user.id,
        displayName: fullName.trim(),
        username: cleanUsername,
        email: email.trim(),
        emailVerified: user.emailConfirmedAt != null,
      );

      return AuthResult.ok(
        session,
        requiresEmailVerification: !session.emailVerified,
      );
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        return AuthResult.fail(
          'Username sudah digunakan pengguna lain. Silakan pilih username berbeda.',
        );
      }
      return AuthResult.fail('Pendaftaran gagal: ${e.message}');
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('23505') || msg.contains('username')) {
        return AuthResult.fail(
          'Username sudah digunakan pengguna lain. Silakan pilih username berbeda.',
        );
      }
      return AuthResult.fail(e.message);
    } catch (_) {
      return AuthResult.fail(
        'Gagal membuat akun. Periksa koneksi internet Anda dan coba lagi.',
      );
    }
  }

  @override
  Future<AuthResult> resendVerificationEmail(String email) async {
    try {
      await _client.auth.resend(
        type: OtpType.signup,
        email: email.trim(),
        emailRedirectTo: 'blastsafe://auth-callback',
      );
      return const AuthResult(success: true);
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('rate') || msg.contains('limit') || e.statusCode == '429') {
        return AuthResult.fail(
          'Batas pengiriman email tercapai (rate limit). Tunggu beberapa menit atau konfigurasi Custom SMTP di Dashboard Supabase.',
        );
      }
      if (msg.contains('authorized') || msg.contains('smtp')) {
        return AuthResult.fail(
          'Email tidak diizinkan oleh pengirim bawaan Supabase. Konfigurasi Custom SMTP diperlukan untuk mengirim ke alamat eksternal.',
        );
      }
      return AuthResult.fail('Gagal mengirim ulang email: ${e.message}');
    } catch (_) {
      return AuthResult.fail(
        'Gagal mengirim ulang tautan verifikasi. Periksa koneksi internet Anda.',
      );
    }
  }

  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: 'blastsafe://reset-password',
      );
      return const AuthResult(success: true);
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('rate') || msg.contains('limit') || e.statusCode == '429') {
        return AuthResult.fail(
          'Batas pengiriman email pemulihan tercapai. Tunggu beberapa menit sebelum mencoba lagi.',
        );
      }
      return AuthResult.fail('Gagal mengirim email pemulihan: ${e.message}');
    } catch (_) {
      return AuthResult.fail(
        'Permintaan pemulihan kata sandi gagal diproses. Periksa koneksi internet Anda.',
      );
    }
  }

  @override
  Future<AuthResult> updatePassword(String newPassword) async {
    try {
      final res = await _client.auth.updateUser(
        UserAttributes(password: newPassword),
      );
      if (res.user == null) {
        return AuthResult.fail('Sesi pemulihan tidak valid atau kedaluwarsa.');
      }
      final session = await _buildSessionFromUser(res.user!);
      return AuthResult.ok(session);
    } on AuthException catch (e) {
      return AuthResult.fail(e.message);
    } catch (_) {
      return AuthResult.fail('Gagal memperbarui kata sandi.');
    }
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    if (!AppConfig.googleAuthEnabled) {
      return AuthResult.fail(
        'Masuk dengan Google belum dikonfigurasi pada server saat ini. Gunakan masuk dengan Email atau lanjutkan sebagai Tamu.',
      );
    }

    final completer = Completer<User?>();
    StreamSubscription<AuthState>? sub;
    _ResumeWatcher? resumeWatcher;

    try {
      sub = _client.auth.onAuthStateChange.listen((data) {
        if ((data.event == AuthChangeEvent.signedIn ||
                data.event == AuthChangeEvent.tokenRefreshed) &&
            data.session?.user != null &&
            !completer.isCompleted) {
          completer.complete(data.session!.user);
        }
      });

      resumeWatcher = _ResumeWatcher(() async {
        // Beri waktu 2.5 detik agar deep link `blastsafe://auth-callback` selesai menukar kode PKCE.
        await Future<void>.delayed(const Duration(milliseconds: 2500));
        if (!completer.isCompleted) {
          completer.complete(_client.auth.currentUser);
        }
      });
      WidgetsBinding.instance.addObserver(resumeWatcher);

      final launched = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'blastsafe://auth-callback',
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!launched) {
        return AuthResult.fail(
          'Gagal membuka browser eksternal untuk autentikasi Google.',
        );
      }

      final user = await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => _client.auth.currentUser,
      );

      if (user == null) {
        return AuthResult.fail(
          'Autentikasi Google dibatalkan atau tidak selesai.',
        );
      }

      final session = await _buildSessionFromUser(user);
      if (session.isBlocked) {
        await _client.auth.signOut();
        return AuthResult.fail(
          'Akun Anda diblokir oleh administrator. Informasi publik dan layanan darurat tetap dapat diakses dalam Mode Tamu.',
        );
      }

      return AuthResult.ok(
        session,
        requiresEmailVerification: !session.emailVerified,
        requiresProfileCompletion:
            session.username == null || session.username!.trim().isEmpty,
      );
    } on AuthException catch (e) {
      return AuthResult.fail('Autentikasi Google gagal: ${e.message}');
    } catch (_) {
      return AuthResult.fail(
        'Gagal memulai atau menyelesaikan masuk dengan Google. Periksa koneksi internet Anda.',
      );
    } finally {
      await sub?.cancel();
      if (resumeWatcher != null) {
        WidgetsBinding.instance.removeObserver(resumeWatcher);
      }
    }
  }

  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async {
    if (!AppConfig.phoneOtpEnabled) {
      return AuthResult.fail(
        'Masuk dengan Nomor HP (OTP) belum dikonfigurasi pada provider SMS saat ini. Gunakan Email atau Mode Tamu.',
      );
    }
    try {
      await _client.auth.signInWithOtp(phone: phoneNumber.trim());
      return const AuthResult(success: true);
    } on AuthException catch (e) {
      return AuthResult.fail(e.message);
    } catch (_) {
      return AuthResult.fail('Gagal mengirim kode OTP.');
    }
  }

  @override
  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async {
    if (!AppConfig.phoneOtpEnabled) {
      return AuthResult.fail(
        'Verifikasi OTP belum dikonfigurasi pada provider SMS saat ini.',
      );
    }
    try {
      final res = await _client.auth.verifyOTP(
        phone: phoneNumber.trim(),
        token: otpCode.trim(),
        type: OtpType.sms,
      );
      if (res.user == null) {
        return AuthResult.fail('Kode OTP tidak valid atau sudah kedaluwarsa.');
      }
      final session = await _buildSessionFromUser(res.user!);
      // OTP telepon TIDAK menggantikan verifikasi email.
      return AuthResult.ok(
        session,
        requiresEmailVerification: !session.emailVerified,
        requiresProfileCompletion: true,
      );
    } on AuthException catch (e) {
      return AuthResult.fail(e.message);
    } catch (_) {
      return AuthResult.fail('Gagal memverifikasi kode OTP.');
    }
  }

  @override
  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  }) async {
    return updateProfileWithAvatar(
      userId: userId,
      displayName: displayName,
      username: username,
      bio: bio,
      domicileDistrictId: domicileDistrictId,
    );
  }

  @override
  Future<bool> checkUsernameAvailability(String username) async {
    final clean = username.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9._]{3,30}$').hasMatch(clean)) {
      return false;
    }
    try {
      final res = await _client
          .rpc('check_username_availability', params: {'p_username': clean})
          .timeout(const Duration(seconds: 6));
      return res == true;
    } catch (_) {
      // Jika RPC 011 belum diterapkan di Cloud, fallback aman ke true (tetap divalidasi 23505 saat submit).
      return true;
    }
  }

  Future<AuthResult> updateProfileWithAvatar({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
    File? avatarFile,
    String? externalAvatarUrl,
    bool removeAvatar = false,
  }) async {
    try {
      String? newAvatarUrl;
      if (avatarFile != null) {
        final objectPath =
            '$userId/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
        await _client.storage.from('avatars').upload(
              objectPath,
              avatarFile,
              fileOptions: const FileOptions(
                contentType: 'image/jpeg',
                upsert: true,
              ),
            );
        newAvatarUrl =
            _client.storage.from('avatars').getPublicUrl(objectPath);
      } else if (externalAvatarUrl != null &&
          externalAvatarUrl.trim().startsWith('http')) {
        newAvatarUrl = externalAvatarUrl.trim();
      }

      final updatePayload = <String, dynamic>{
        'display_name': displayName.trim(),
        'username': username.trim().toLowerCase(),
        if (bio != null) 'bio': bio.trim(),
        if (domicileDistrictId != null)
          'domicile_district_id': domicileDistrictId,
        if (newAvatarUrl != null) 'avatar_url': newAvatarUrl,
        if (newAvatarUrl != null) 'suppress_google_avatar': false,
        if (removeAvatar && newAvatarUrl == null) 'avatar_url': null,
        if (removeAvatar && newAvatarUrl == null)
          'suppress_google_avatar': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      final updated = await _client
          .from('profiles')
          .update(updatePayload)
          .eq('id', userId)
          .select('id')
          .maybeSingle();

      if (updated == null) {
        await _client.from('profiles').insert({
          'id': userId,
          ...updatePayload,
        });
      }

      final session = await restoreSession();
      return AuthResult.ok(session);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        return AuthResult.fail(
          'Username sudah digunakan pengguna lain. Silakan pilih username berbeda.',
        );
      }
      return AuthResult.fail('Gagal menyimpan profil: ${e.message}');
    } on StorageException catch (e) {
      return AuthResult.fail(
        'Gagal mengunggah foto profil (pastikan migrasi 008 bucket avatars sudah diterapkan): ${e.message}',
      );
    } catch (_) {
      return AuthResult.fail(
        'Gagal menyimpan profil ke server. Periksa koneksi internet Anda.',
      );
    }
  }

  Future<AuthResult> deleteOwnAccount({
    required String confirmText,
    String? currentPassword,
  }) async {
    try {
      final resp = await _client.functions.invoke(
        'delete-account',
        body: <String, dynamic>{
          'confirm_text': confirmText.trim(),
          if (currentPassword != null && currentPassword.isNotEmpty)
            'current_password': currentPassword,
        },
      );
      final data = resp.data;
      if (resp.status == 200 && data is Map && data['ok'] == true) {
        return AuthResult.ok(const UserSession.guest());
      }
      final code = data is Map ? data['code']?.toString() : null;
      if (code == 'ADMIN_CANNOT_SELF_DELETE') {
        return AuthResult.fail(
          'Akun administrator tidak dapat dihapus melalui jalur mandiri.',
        );
      }
      if (code == 'INVALID_PASSWORD') {
        return AuthResult.fail('Kata sandi saat ini tidak cocok.');
      }
      if (code == 'REAUTH_PASSWORD_REQUIRED' || code == 'REAUTH_REQUIRED') {
        return AuthResult.fail(
          'Autentikasi ulang diperlukan. Silakan masukkan kata sandi atau login ulang.',
        );
      }
      return AuthResult.fail(
        'Gagal menghapus akun (${code ?? resp.status}).',
      );
    } on FunctionException catch (e) {
      return AuthResult.fail(
        e.details?['message']?.toString() ?? 'Gagal menghapus akun di server.',
      );
    } catch (_) {
      return AuthResult.fail(
        'Tidak dapat terhubung ke layanan penghapusan akun.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (_) {}
  }
}

class _ResumeWatcher with WidgetsBindingObserver {
  final VoidCallback onResume;
  bool _triggered = false;

  _ResumeWatcher(this.onResume);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_triggered) {
      _triggered = true;
      onResume();
    }
  }
}
