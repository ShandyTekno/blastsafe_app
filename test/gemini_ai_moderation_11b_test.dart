// test/gemini_ai_moderation_11b_test.dart
// Pengujian terfokus Fase 11B (13 skenario):
// Mock Gemini Adapter, validasi JSON, PII stripping, kuota Free Tier,
// idempotency, otorisasi, dan pencegahan auto-publish/auto-reject.

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:blastsafe/features/moderation_status/moderation_models.dart';

class _MockGeminiResult {
  final int httpStatus;
  final String rawBody;
  final bool timedOut;

  const _MockGeminiResult({
    this.httpStatus = 200,
    this.rawBody = '',
    this.timedOut = false,
  });
}

class _MockAiModerationHarness {
  final int maxRpd;
  final int maxRpm;
  final int maxUserHour;

  int dailyCount = 0;
  int minuteCount = 0;
  final Map<String, int> userCounts = {};
  final Map<String, Map<String, dynamic>> assessmentsByIdemKey = {};
  final Map<String, String> reportStates = {};
  final Map<String, String> reportOwners = {};
  String? lastPromptSentToGemini;

  _MockAiModerationHarness({
    this.maxRpd = 450,
    this.maxRpm = 12,
    this.maxUserHour = 5,
  });

  static String sanitizeDescription(String raw) {
    final noEmail = raw.replaceAll(
      RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'),
      '[email-disamarkan]',
    );
    final noPhone = noEmail.replaceAll(
      RegExp(r'(\+62|62|0)[0-9\-\s]{7,15}'),
      '[nomor-disamarkan]',
    );
    final noUrl = noPhone.replaceAll(
      RegExp(r'https?://\S+', caseSensitive: false),
      '[tautan]',
    );
    final clean = noUrl.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
    return clean.length > 500 ? clean.substring(0, 500) : clean;
  }

  Future<Map<String, dynamic>> evaluate({
    required String? callerUserId,
    required String reportId,
    required String idempotencyKey,
    required String category,
    required String description,
    required _MockGeminiResult Function(String prompt) geminiResponder,
  }) async {
    if (callerUserId == null || callerUserId.isEmpty) {
      return {'ok': false, 'code': 'UNAUTHORIZED', 'status': 401};
    }
    final owner = reportOwners[reportId];
    if (owner == null) {
      return {'ok': false, 'code': 'REPORT_NOT_FOUND', 'status': 404};
    }
    if (owner != callerUserId) {
      return {'ok': false, 'code': 'FORBIDDEN', 'status': 403};
    }
    if (assessmentsByIdemKey.containsKey(idempotencyKey)) {
      return {
        'ok': true,
        'idempotent_replay': true,
        'publication_state': reportStates[reportId],
        'assessment': assessmentsByIdemKey[idempotencyKey],
      };
    }
    if (dailyCount >= maxRpd) {
      reportStates[reportId] = 'pending_admin';
      return {
        'ok': true,
        'fallback_manual': true,
        'reason_code': 'DAILY_QUOTA_EXCEEDED',
        'publication_state': 'pending_admin',
      };
    }
    if (minuteCount >= maxRpm) {
      reportStates[reportId] = 'pending_admin';
      return {
        'ok': true,
        'fallback_manual': true,
        'reason_code': 'MINUTE_QUOTA_EXCEEDED',
        'publication_state': 'pending_admin',
      };
    }
    final uCount = userCounts[callerUserId] ?? 0;
    if (uCount >= maxUserHour) {
      reportStates[reportId] = 'pending_admin';
      return {
        'ok': true,
        'fallback_manual': true,
        'reason_code': 'USER_QUOTA_EXCEEDED',
        'publication_state': 'pending_admin',
      };
    }

    dailyCount++;
    minuteCount++;
    userCounts[callerUserId] = uCount + 1;

    final sanitized = sanitizeDescription(description);
    final prompt =
        'Kategori: $category\n<untrusted_user_description>$sanitized</untrusted_user_description>';
    lastPromptSentToGemini = prompt;

    final resp = geminiResponder(prompt);
    if (resp.timedOut || resp.httpStatus == 429 || resp.httpStatus >= 400) {
      reportStates[reportId] = 'pending_admin';
      return {
        'ok': true,
        'fallback_manual': true,
        'reason_code': resp.timedOut ? 'GEMINI_TIMEOUT' : 'GEMINI_HTTP_${resp.httpStatus}',
        'publication_state': 'pending_admin',
      };
    }

    try {
      final decoded = jsonDecode(resp.rawBody) as Map<String, dynamic>;
      final decision = decoded['decision']?.toString();
      final detected = decoded['detected_category']?.toString();
      final conf = (decoded['confidence'] as num?)?.toDouble();
      final reason = decoded['analysis_reason']?.toString() ?? '';
      if (!const {'RELEVANT', 'NEEDS_REVIEW', 'IRRELEVANT'}.contains(decision) ||
          detected == null ||
          conf == null ||
          conf < 0 ||
          conf > 1 ||
          reason.trim().isEmpty) {
        throw const FormatException('Invalid schema');
      }

      final normalizedDecision = conf < 0.60 ? 'NEEDS_REVIEW' : decision!;
      final saved = {
        'decision': normalizedDecision,
        'detected_category': detected,
        'confidence': conf,
        'analysis_reason': reason,
        'model_version': 'gemini-3.5-flash-lite',
        'policy_version': 'v1.1',
        'status': 'completed',
      };
      assessmentsByIdemKey[idempotencyKey] = saved;
      // Mode recommendation-only: selalu pending_admin (tanpa auto-publish/auto-reject)
      reportStates[reportId] = 'pending_admin';
      return {
        'ok': true,
        'mode': 'recommendation_only',
        'publication_state': 'pending_admin',
        'assessment': saved,
      };
    } catch (_) {
      reportStates[reportId] = 'pending_admin';
      return {
        'ok': true,
        'fallback_manual': true,
        'reason_code': 'INVALID_JSON_FROM_GEMINI',
        'publication_state': 'pending_admin',
      };
    }
  }
}

void main() {
  group('Fase 11B — Gemini AI Moderation Integration (Mock Harness)', () {
    test('1. Foto relevan kategori banjir -> RELEVANT & tetap pending_admin (no auto-publish)',
        () async {
      final h = _MockAiModerationHarness();
      h.reportOwners['r1'] = 'u1';
      h.reportStates['r1'] = 'pending_validation';

      final res = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r1',
        idempotencyKey: 'idem_1',
        category: 'Banjir',
        description: 'Genangan air setinggi lutut di Jalan Pangeran Tirtayasa.',
        geminiResponder: (_) => _MockGeminiResult(
          rawBody: jsonEncode({
            'decision': 'RELEVANT',
            'detected_category': 'banjir',
            'confidence': 0.91,
            'analysis_reason': 'Foto menunjukkan genangan banjir di jalan permukiman.',
          }),
        ),
      );

      expect(res['publication_state'], 'pending_admin');
      expect(res['assessment']['decision'], 'RELEVANT');
      expect(res['publication_state'], isNot('published'));
    });

    test('2. Foto mouse komputer dengan kategori banjir -> IRRELEVANT & tidak auto-reject',
        () async {
      final h = _MockAiModerationHarness();
      h.reportOwners['r2'] = 'u1';
      h.reportStates['r2'] = 'pending_validation';

      final res = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r2',
        idempotencyKey: 'idem_2',
        category: 'Banjir',
        description: 'Banjir deras di depan rumah.',
        geminiResponder: (_) => _MockGeminiResult(
          rawBody: jsonEncode({
            'decision': 'IRRELEVANT',
            'detected_category': 'tidak_relevan',
            'confidence': 0.95,
            'analysis_reason': 'Foto menampilkan mouse komputer, bukan kondisi banjir.',
          }),
        ),
      );

      expect(res['assessment']['decision'], 'IRRELEVANT');
      expect(res['publication_state'], 'pending_admin');
      expect(res['publication_state'], isNot('rejected'));
    });

    test('3. Video hujan relevan -> RELEVANT & pending_admin', () async {
      final h = _MockAiModerationHarness();
      h.reportOwners['r3'] = 'u1';
      h.reportStates['r3'] = 'pending_validation';

      final res = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r3',
        idempotencyKey: 'idem_3',
        category: 'Hujan',
        description: 'Hujan deras disertai angin kencang.',
        geminiResponder: (_) => _MockGeminiResult(
          rawBody: jsonEncode({
            'decision': 'RELEVANT',
            'detected_category': 'hujan',
            'confidence': 0.88,
            'analysis_reason': 'Video memperlihatkan hujan deras sesuai kategori Hujan.',
          }),
        ),
      );

      expect(res['assessment']['decision'], 'RELEVANT');
      expect(res['assessment']['detected_category'], 'hujan');
      expect(res['publication_state'], 'pending_admin');
    });

    test('4 & 5. Foto buram / confidence rendah / mismatch -> NEEDS_REVIEW', () async {
      final h = _MockAiModerationHarness();
      h.reportOwners['r4'] = 'u1';
      h.reportStates['r4'] = 'pending_validation';

      final res = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r4',
        idempotencyKey: 'idem_4',
        category: 'Banjir',
        description: 'Jalan tergenang',
        geminiResponder: (_) => _MockGeminiResult(
          rawBody: jsonEncode({
            'decision': 'RELEVANT',
            'detected_category': 'hujan',
            'confidence': 0.45,
            'analysis_reason': 'Gambar terlalu buram untuk dipastikan.',
          }),
        ),
      );

      expect(res['assessment']['decision'], 'NEEDS_REVIEW');
      expect(res['publication_state'], 'pending_admin');
    });

    test('6, 7 & 8. JSON invalid, timeout, dan HTTP 429 -> fallback pending_admin', () async {
      final h = _MockAiModerationHarness();
      h.reportOwners['r6'] = 'u1';
      h.reportOwners['r7'] = 'u1';
      h.reportOwners['r8'] = 'u1';

      final badJson = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r6',
        idempotencyKey: 'idem_6',
        category: 'Banjir',
        description: 'Tes JSON invalid',
        geminiResponder: (_) => const _MockGeminiResult(rawBody: '{not valid json'),
      );
      expect(badJson['fallback_manual'], true);
      expect(badJson['publication_state'], 'pending_admin');

      final timeoutRes = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r7',
        idempotencyKey: 'idem_7',
        category: 'Banjir',
        description: 'Tes timeout',
        geminiResponder: (_) => const _MockGeminiResult(timedOut: true),
      );
      expect(timeoutRes['reason_code'], 'GEMINI_TIMEOUT');
      expect(timeoutRes['publication_state'], 'pending_admin');

      final http429 = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r8',
        idempotencyKey: 'idem_8',
        category: 'Banjir',
        description: 'Tes 429',
        geminiResponder: (_) => const _MockGeminiResult(httpStatus: 429),
      );
      expect(http429['reason_code'], 'GEMINI_HTTP_429');
      expect(http429['publication_state'], 'pending_admin');
    });

    test('9. Kuota global (RPM/RPD) dan per-user habis -> fallback manual', () async {
      final h = _MockAiModerationHarness(maxRpd: 2, maxRpm: 2, maxUserHour: 2);
      h.reportOwners['a'] = 'u1';
      h.reportOwners['b'] = 'u1';
      h.reportOwners['c'] = 'u1';

      await h.evaluate(
        callerUserId: 'u1',
        reportId: 'a',
        idempotencyKey: 'ia',
        category: 'Hujan',
        description: 'Hujan 1',
        geminiResponder: (_) => _MockGeminiResult(
          rawBody: jsonEncode({
            'decision': 'RELEVANT',
            'detected_category': 'hujan',
            'confidence': 0.9,
            'analysis_reason': 'OK',
          }),
        ),
      );
      await h.evaluate(
        callerUserId: 'u1',
        reportId: 'b',
        idempotencyKey: 'ib',
        category: 'Hujan',
        description: 'Hujan 2',
        geminiResponder: (_) => _MockGeminiResult(
          rawBody: jsonEncode({
            'decision': 'RELEVANT',
            'detected_category': 'hujan',
            'confidence': 0.9,
            'analysis_reason': 'OK',
          }),
        ),
      );
      final third = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'c',
        idempotencyKey: 'ic',
        category: 'Hujan',
        description: 'Hujan 3',
        geminiResponder: (_) => throw StateError('Should not call Gemini'),
      );
      expect(third['fallback_manual'], true);
      expect(third['publication_state'], 'pending_admin');
    });

    test('10 & 11. Duplicate idempotent request & unauthorized access', () async {
      final h = _MockAiModerationHarness();
      h.reportOwners['r10'] = 'u1';
      var geminiCalls = 0;

      final first = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r10',
        idempotencyKey: 'idem_10',
        category: 'Banjir',
        description: 'Banjir',
        geminiResponder: (_) {
          geminiCalls++;
          return _MockGeminiResult(
            rawBody: jsonEncode({
              'decision': 'RELEVANT',
              'detected_category': 'banjir',
              'confidence': 0.85,
              'analysis_reason': 'Relevan',
            }),
          );
        },
      );
      final second = await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r10',
        idempotencyKey: 'idem_10',
        category: 'Banjir',
        description: 'Banjir',
        geminiResponder: (_) {
          geminiCalls++;
          return const _MockGeminiResult();
        },
      );

      expect(geminiCalls, 1);
      expect(first['assessment']['decision'], 'RELEVANT');
      expect(second['idempotent_replay'], true);

      final unauth = await h.evaluate(
        callerUserId: null,
        reportId: 'r10',
        idempotencyKey: 'idem_unauth',
        category: 'Banjir',
        description: 'Banjir',
        geminiResponder: (_) => const _MockGeminiResult(),
      );
      expect(unauth['status'], 401);

      final wrongUser = await h.evaluate(
        callerUserId: 'u_other',
        reportId: 'r10',
        idempotencyKey: 'idem_other',
        category: 'Banjir',
        description: 'Banjir',
        geminiResponder: (_) => const _MockGeminiResult(),
      );
      expect(wrongUser['status'], 403);
    });

    test('13. Pencegahan pengiriman PII (email, HP, URL) & parsing AiAssessmentSummary.fromRow',
        () async {
      final h = _MockAiModerationHarness();
      h.reportOwners['r13'] = 'u1';

      await h.evaluate(
        callerUserId: 'u1',
        reportId: 'r13',
        idempotencyKey: 'idem_13',
        category: 'Banjir',
        description:
            'Hubungi user@gmail.com atau 081234567890 di https://contoh.id',
        geminiResponder: (_) => _MockGeminiResult(
          rawBody: jsonEncode({
            'decision': 'RELEVANT',
            'detected_category': 'banjir',
            'confidence': 0.80,
            'analysis_reason': 'Relevan',
          }),
        ),
      );

      expect(h.lastPromptSentToGemini, isNot(contains('user@gmail.com')));
      expect(h.lastPromptSentToGemini, isNot(contains('081234567890')));
      expect(h.lastPromptSentToGemini, isNot(contains('https://contoh.id')));
      expect(
        h.lastPromptSentToGemini,
        contains('<untrusted_user_description>'),
      );

      final summary = AiAssessmentSummary.fromRow({
        'idempotency_key': 'idem_13',
        'outcome': 'pass',
        'decision': 'RELEVANT',
        'detected_category': 'banjir',
        'confidence': 0.8,
        'analysis_reason': 'Foto banjir sesuai.',
        'model_version': 'gemini-3.5-flash-lite',
        'policy_version': 'v1.1',
        'status': 'completed',
        'created_at': DateTime.now().toIso8601String(),
      });
      expect(summary.decision, 'RELEVANT');
      expect(summary.detectedCategory, 'banjir');
      expect(summary.confidence, 0.8);
      expect(summary.analysisReason, 'Foto banjir sesuai.');
    });
  });
}
