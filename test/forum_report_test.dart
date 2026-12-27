// test/forum_report_test.dart
// Pengujian Fase 4 (Forum Warga 2.0 & Create Report kamera-only):
// FORUM-01..03 & REPORT-01..03 menggunakan MockForumRepository.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blastsafe/app/theme/app_theme.dart';
import 'package:blastsafe/core/models/blast_models.dart';
import 'package:blastsafe/features/auth/auth_controller.dart';
import 'package:blastsafe/features/auth/auth_repository.dart';
import 'package:blastsafe/features/forum/forum_controller.dart';
import 'package:blastsafe/features/forum/forum_models.dart';
import 'package:blastsafe/features/forum/forum_repository.dart';
import 'package:blastsafe/features/forum/forum_screen.dart';
import 'package:blastsafe/features/public_data/public_data_controller.dart';
import 'package:blastsafe/features/public_data/public_data_repository.dart';
import 'package:blastsafe/features/report_submission/create_report_screen.dart';
import 'package:blastsafe/models/app_models.dart';

class MockForumRepository implements ForumRepository {
  final Set<String> _submittedKeys = {};
  bool simulateUploadFailure = false;

  final List<ForumPost> _posts = [
    ForumPost(
      id: 'p1',
      authorId: 'u1',
      authorName: 'Andi Pratama',
      authorUsername: 'andipratama',
      authorEmailVerified: true,
      description: 'Genangan air di Jl. Yos Sudarso mulai naik.',
      location: 'Teluk Betung Selatan',
      createdAt: DateTime.now().subtract(const Duration(minutes: 10)),
      category: ReportCategory.banjir,
      publicationState: PublicationState.published,
      publicationSource: PublicationSource.ai,
      officialVerification: OfficialVerification.verified,
      likeCount: 5,
      commentCount: 1,
    ),
    // Laporan privat yang tidak boleh muncul di feed publik
    ForumPost(
      id: 'p_private',
      authorId: 'u2',
      authorName: 'Budi',
      authorUsername: 'budi',
      description: 'Laporan masih ditahan',
      location: 'Rajabasa',
      createdAt: DateTime.now(),
      category: ReportCategory.banjir,
      publicationState: PublicationState.pendingAdmin,
      publicationSource: PublicationSource.none,
    ),
  ];

  final List<ForumComment> _comments = [
    ForumComment(
      id: 'c1',
      reportId: 'p1',
      authorId: 'u3',
      authorName: 'Siti',
      authorUsername: 'siti',
      body: 'Terima kasih infonya!',
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
    ),
  ];

  @override
  Future<List<ForumPost>> fetchPublicFeed({String? currentUserId}) async {
    return _posts.where((p) => p.isPublic).toList();
  }

  @override
  Future<List<ForumPost>> fetchMyReports({
    required String userId,
    required String displayName,
  }) async {
    return _posts.where((p) => p.authorId == userId).toList();
  }

  @override
  Future<List<ForumPost>> fetchSavedReports({required String userId}) async =>
      [];

  @override
  Future<void> toggleLike({
    required String reportId,
    required String userId,
    required bool like,
  }) async {}

  @override
  Future<void> toggleBookmark({
    required String reportId,
    required String userId,
    required bool bookmark,
  }) async {}

  @override
  Future<List<ForumComment>> fetchComments(String reportId) async =>
      _comments.where((c) => c.reportId == reportId).toList();

  @override
  Future<ForumComment> addComment({
    required String reportId,
    required String authorId,
    required String authorName,
    required String authorUsername,
    required String body,
    String? parentId,
  }) async {
    final c = ForumComment(
      id: 'c_${_comments.length + 1}',
      reportId: reportId,
      authorId: authorId,
      authorName: authorName,
      authorUsername: authorUsername,
      parentId: parentId,
      body: body,
      createdAt: DateTime.now(),
    );
    _comments.add(c);
    return c;
  }

  @override
  Future<void> submitAbuseReport({
    required String reporterId,
    required String targetType,
    required String targetId,
    required String reason,
  }) async {}

  @override
  Future<ReportSubmissionResult> submitReport({
    required ReportSubmissionDraft draft,
    required UserSession session,
    required void Function(double progress) onProgress,
  }) async {
    if (!session.canPerformCitizenActions) {
      return const ReportSubmissionResult(
        success: false,
        errorMessage: 'Email harus terverifikasi.',
      );
    }
    if (simulateUploadFailure) {
      onProgress(0.4);
      return const ReportSubmissionResult(
        success: false,
        errorMessage: 'Koneksi terputus saat mengunggah.',
      );
    }
    if (_submittedKeys.contains(draft.idempotencyKey)) {
      return const ReportSubmissionResult(
        success: false,
        errorMessage: 'Duplikasi dicegah.',
      );
    }
    _submittedKeys.add(draft.idempotencyKey);
    onProgress(1.0);
    return ReportSubmissionResult(
      success: true,
      createdPost: ForumPost(
        id: draft.idempotencyKey,
        authorId: session.userId,
        authorName: session.displayName ?? 'Warga',
        authorUsername: session.username ?? 'warga',
        description: draft.description,
        location: draft.locationLabel,
        createdAt: draft.capturedAt,
        category: draft.category,
        publicationState: PublicationState.pendingValidation,
        publicationSource: PublicationSource.none,
        officialVerification: OfficialVerification.unverified,
      ),
    );
  }
}

class _MockAuthRepo implements AuthRepository {
  @override
  Future<bool> checkUsernameAvailability(String username) async => true;

  final UserSession session;
  _MockAuthRepo(this.session);

  @override
  Future<UserSession> restoreSession() async => session;
  @override
  Future<AuthResult> registerWithEmail({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> resendVerificationEmail(String email) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> sendPasswordResetEmail(String email) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> sendPhoneOtp(String phoneNumber) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> signInWithGoogle() async => AuthResult.fail('mock');
  @override
  Future<void> signOut() async {}
  @override
  Future<AuthResult> updatePassword(String newPassword) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> updateProfile({
    required String userId,
    required String displayName,
    required String username,
    String? bio,
    String? domicileDistrictId,
  }) async =>
      AuthResult.fail('mock');
  @override
  Future<AuthResult> verifyPhoneOtp({
    required String phoneNumber,
    required String otpCode,
  }) async =>
      AuthResult.fail('mock');
}

class _MockPubRepo implements PublicDataRepository {
  @override
  Future<List<AdminNotification>> fetchAnnouncements() async => [];
  @override
  Future<List<CctvCamera>> fetchCctvCameras() async => [];
  @override
  Future<GpsLocationResult> fetchCurrentGps() async =>
      const GpsLocationResult(permissionDenied: true);
  @override
  Future<List<DistrictInfo>> fetchDistricts() async => const [
        DistrictInfo(id: '18.71.05', name: 'Tanjung Karang Pusat'),
      ];
  @override
  Future<List<PublicReportItem>> fetchPublicReports() async => [];
  @override
  Future<List<PublicReportItem>> fetchActiveMapReports() async => [];
  @override
  Future<List<Shelter>> fetchShelters() async => [];
  @override
  Future<WeatherFetchResult> fetchWeatherForAdm4(String adm4Code) async =>
      const WeatherFetchResult(isUnavailable: true);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const verifiedUser = UserSession(
    role: AccessRole.citizen,
    userId: 'u-verified',
    displayName: 'Warga Terverifikasi',
    username: 'wargaverif',
    email: 'warga@example.com',
    emailVerified: true,
  );

  group('FORUM-01..03: Feed, Guest Gate, & Interactions', () {
    test('Public feed excludes pending/private reports', () async {
      final forum = ForumController(repository: MockForumRepository());
      await forum.loadFeed();

      expect(forum.allPublicPosts.length, 1);
      expect(forum.allPublicPosts.first.id, 'p1');
      expect(
        forum.allPublicPosts.any((p) => p.id == 'p_private'),
        isFalse,
      );
    });

    test('Verified citizen can like, bookmark, and reply to comment', () async {
      final forum = ForumController(repository: MockForumRepository());
      await forum.loadFeed(currentUserId: verifiedUser.userId);
      final post = forum.allPublicPosts.first;

      await forum.toggleLike(post, verifiedUser);
      expect(forum.allPublicPosts.first.isLikedByMe, isTrue);
      expect(forum.allPublicPosts.first.likeCount, 6);

      await forum.toggleBookmark(forum.allPublicPosts.first, verifiedUser);
      expect(forum.allPublicPosts.first.isBookmarkedByMe, isTrue);
      expect(forum.savedReports.length, 1);

      final added = await forum.addComment(
        reportId: post.id,
        session: verifiedUser,
        body: 'Balasan uji',
        parentId: 'c1',
      );
      expect(added, isTrue);
      expect(forum.commentsFor(post.id).first.parentId, 'c1');
    });

    testWidgets('Guest tapping Like triggers contextual login sheet',
        (tester) async {
      final forum = ForumController(repository: MockForumRepository());
      await forum.loadFeed();
      final auth = AuthController(
        repository: _MockAuthRepo(const UserSession.guest()),
      );
      await auth.initialize();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: forum),
          ],
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const ForumScreenV2(),
          ),
        ),
      );

      expect(find.text('Forum Warga'), findsOneWidget);
      expect(find.text('Buat Laporan'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.favorite_border_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Masuk untuk Melanjutkan'), findsOneWidget);
    });
  });

  group('REPORT-01..03: Camera-only, Validation, Idempotency & Fail-Closed', () {
    test('New report stays private (pendingValidation) and prevents duplicates',
        () async {
      final repo = MockForumRepository();
      final forum = ForumController(repository: repo);
      await forum.loadFeed();

      final draft = ReportSubmissionDraft(
        idempotencyKey: 'rep_unique_1',
        category: ReportCategory.banjir,
        description: 'Air setinggi betis di jalan utama',
        locationLabel: 'Jl. Kartini',
        mediaFilePath: '/tmp/cam.jpg',
        isVideo: false,
        captureLat: -5.42,
        captureLng: 105.26,
        captureAccuracyMeters: 8,
        capturedAt: DateTime.now(),
        incidentLat: -5.42,
        incidentLng: 105.26,
      );

      // Simulasi gagal lalu retry dengan idempotencyKey yang sama
      repo.simulateUploadFailure = true;
      final failRes = await forum.submitNewReport(
        draft: draft,
        session: verifiedUser,
        onProgress: (_) {},
      );
      expect(failRes.success, isFalse);

      repo.simulateUploadFailure = false;
      final okRes = await forum.submitNewReport(
        draft: draft,
        session: verifiedUser,
        onProgress: (_) {},
      );
      expect(okRes.success, isTrue);
      expect(
        okRes.createdPost?.publicationState,
        PublicationState.pendingValidation,
      );
      // Masuk ke Laporan Saya (privat), TIDAK ke feed publik
      expect(forum.myReports.length, 1);
      expect(
        forum.allPublicPosts.any((p) => p.id == 'rep_unique_1'),
        isFalse,
      );

      // Kirim ulang idempotencyKey yang sama -> ditolak (no duplicate)
      final dupRes = await forum.submitNewReport(
        draft: draft,
        session: verifiedUser,
        onProgress: (_) {},
      );
      expect(dupRes.success, isFalse);
    });

    testWidgets('CreateReportScreen has no gallery option and validates media',
        (tester) async {
      final auth = AuthController(repository: _MockAuthRepo(verifiedUser));
      await auth.initialize();
      final pub = PublicDataController(repository: _MockPubRepo());
      final forum = ForumController(repository: MockForumRepository());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: pub),
            ChangeNotifierProvider.value(value: forum),
          ],
          child: MaterialApp(
            theme: BlastSafeTheme.lightTheme,
            home: const CreateReportScreen(),
          ),
        ),
      );

      expect(find.text('Ambil Foto'), findsOneWidget);
      expect(find.text('Rekam Video'), findsOneWidget);
      expect(find.text('Pilih dari Galeri'), findsNothing);
      expect(find.text('Upload File'), findsNothing);

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Kondisi genangan air cukup tinggi di persimpangan jalan',
      );
      await tester.scrollUntilVisible(
        find.text('Kirim Laporan'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Jl. Kartini, Bandar Lampung',
      );
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -400),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Kirim Laporan'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Dokumentasi foto atau video dari kamera langsung'),
        findsOneWidget,
      );
    });
  });
}
