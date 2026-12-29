// lib/features/moderation_status/moderation_models.dart
// Model kanonik hasil pemeriksaan AI (BlastSafe Hybrid AI V1.0 & kompatibilitas Gemini/legacy)
// serta audit moderasi administrator.

import 'dart:convert';
import '../../core/models/blast_models.dart';
import '../forum/forum_models.dart';

enum AiAssessmentOutcome {
  pass,
  reviewRequired,
  error,
  timeout,
}

/// Tujuh kriteria resmi BlastSafe Hybrid AI Engine V1.0 (urutan kanonik).
const List<String> kHybridCriteriaKeys = [
  'media_relevance',
  'description_consistency',
  'category_consistency',
  'policy_compliance',
  'spam_duplicate',
  'metadata_consistency',
  'uncertainty',
];

class HybridCriterionDetail {
  final String key;
  final String status;
  final String reason;
  final List<String> reasons;

  const HybridCriterionDetail({
    required this.key,
    required this.status,
    required this.reason,
    this.reasons = const [],
  });

  bool get isNotAssessed => status == 'not_assessed';

  /// Hanya status pendukung/selaras eksplisit yang dianggap positif;
  /// `not_assessed` dan status tidak dikenal TIDAK PERNAH dianggap lolos.
  bool get isSupportive =>
      status == 'candidate_support' || status == 'candidate_agreement';

  String get label => criterionLabel(key);
  String get statusLabel => mapStatusLabel(status);

  static String criterionLabel(String key) {
    switch (key) {
      case 'media_relevance':
        return 'Relevansi media';
      case 'description_consistency':
        return 'Konsistensi deskripsi';
      case 'category_consistency':
        return 'Kesesuaian kategori';
      case 'policy_compliance':
        return 'Kepatuhan kebijakan';
      case 'spam_duplicate':
        return 'Spam dan duplikasi';
      case 'metadata_consistency':
        return 'Konsistensi metadata';
      case 'uncertainty':
        return 'Ketidakpastian';
      default:
        return 'Kriteria lainnya';
    }
  }

  /// Pemetaan jujur status kriteria ke bahasa Indonesia.
  /// Status tidak dikenal ditampilkan sebagai "Belum dapat dinilai" dan tidak dianggap berhasil.
  static String mapStatusLabel(String? rawStatus) {
    switch (rawStatus?.trim().toLowerCase()) {
      case 'candidate_support':
        return 'Mendukung';
      case 'candidate_agreement':
        return 'Selaras';
      case 'partial_visual_support':
        return 'Mendukung sebagian';
      case 'candidate_difference':
        return 'Perlu ditinjau';
      case 'visual_signal_not_observed':
        return 'Indikasi tidak ditemukan';
      case 'insufficient_evidence':
        return 'Bukti belum memadai';
      case 'review_required':
        return 'Perlu ditinjau';
      case 'not_assessed':
      case '':
      case null:
        return 'Belum dinilai';
      default:
        return 'Belum dapat dinilai';
    }
  }
}

class HybridSafetyPolicy {
  final String? moderationStatus;
  final bool? requiresManualReview;
  final bool? officiallyVerified;
  final bool? automaticPublication;
  final bool? automaticRejection;
  final bool? realWorldVerification;
  final bool hasOverallTruthScoreKey;
  final Object? overallTruthScore;
  final bool hasSeverityAssessmentKey;
  final Object? severityAssessment;

  const HybridSafetyPolicy({
    required this.moderationStatus,
    required this.requiresManualReview,
    required this.officiallyVerified,
    required this.automaticPublication,
    required this.automaticRejection,
    required this.realWorldVerification,
    required this.hasOverallTruthScoreKey,
    required this.overallTruthScore,
    required this.hasSeverityAssessmentKey,
    required this.severityAssessment,
  });

  /// Validasi ketat: seluruh field keselamatan wajib ada, bertipe sesuai,
  /// dan nilai null yang diwajibkan (`overall_truth_score`, `severity_assessment`)
  /// wajib benar-benar hadir sebagai key bernilai null (bukan field hilang).
  bool get isSafe =>
      moderationStatus == 'pending_validation' &&
      requiresManualReview == true &&
      officiallyVerified == false &&
      automaticPublication == false &&
      automaticRejection == false &&
      realWorldVerification == false &&
      hasOverallTruthScoreKey &&
      overallTruthScore == null &&
      hasSeverityAssessmentKey &&
      severityAssessment == null;

  static HybridSafetyPolicy? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final m = raw.map((k, v) => MapEntry(k.toString(), v));
    return HybridSafetyPolicy(
      moderationStatus: _asNonEmptyString(m['moderation_status']),
      requiresManualReview: m['requires_manual_review'] is bool
          ? m['requires_manual_review'] as bool
          : null,
      officiallyVerified: m['officially_verified'] is bool
          ? m['officially_verified'] as bool
          : null,
      automaticPublication: m['automatic_publication'] is bool
          ? m['automatic_publication'] as bool
          : null,
      automaticRejection: m['automatic_rejection'] is bool
          ? m['automatic_rejection'] as bool
          : null,
      realWorldVerification: m['real_world_verification'] is bool
          ? m['real_world_verification'] as bool
          : null,
      hasOverallTruthScoreKey: m.containsKey('overall_truth_score'),
      overallTruthScore: m['overall_truth_score'],
      hasSeverityAssessmentKey: m.containsKey('severity_assessment'),
      severityAssessment: m['severity_assessment'],
    );
  }
}

class HybridAssessmentData {
  final String provider;
  final String? engineVersion;
  final String? assessmentType;
  final String? assessmentStatus;
  final String? recommendation;
  final String? reviewRoute;
  final String? routingReason;
  final String? originalCategory;
  final String? declaredCategory;
  final String? contextCandidate;
  final String? categoryMappingCaveat;
  final Map<String, HybridCriterionDetail> criteria;
  final int criteriaTotal;
  final int criteriaNotAssessed;
  final List<String> reviewReasons;
  final HybridSafetyPolicy? safetyPolicy;
  final double? processingSeconds;

  const HybridAssessmentData({
    required this.provider,
    this.engineVersion,
    this.assessmentType,
    this.assessmentStatus,
    this.recommendation,
    this.reviewRoute,
    this.routingReason,
    this.originalCategory,
    this.declaredCategory,
    this.contextCandidate,
    this.categoryMappingCaveat,
    required this.criteria,
    required this.criteriaTotal,
    required this.criteriaNotAssessed,
    required this.reviewReasons,
    this.safetyPolicy,
    this.processingSeconds,
  });

  /// Field keselamatan yang hilang, bertipe tidak sesuai, atau `recommendation`
  /// selain `manual_review` wajib diperlakukan sebagai pelanggaran keselamatan.
  bool get safetyPolicyViolated =>
      safetyPolicy == null ||
      !safetyPolicy!.isSafe ||
      recommendation != 'manual_review';

  List<HybridCriterionDetail> get orderedCriteria => [
        for (final k in kHybridCriteriaKeys)
          criteria[k] ??
              HybridCriterionDetail(
                key: k,
                status: 'not_assessed',
                reason: 'not_assessed',
              ),
      ];

  String get reviewRouteLabel => mapReviewRouteLabel(reviewRoute);

  static String mapReviewRouteLabel(String? route) {
    switch (route?.trim().toLowerCase()) {
      case 'standard_review':
        return 'Pemeriksaan standar';
      case 'discrepancy_review':
        return 'Pemeriksaan ketidaksesuaian';
      case 'evidence_review':
        return 'Pemeriksaan bukti visual';
      case 'context_review':
        return 'Pemeriksaan konteks laporan';
      case 'input_review':
        return 'Pemeriksaan data laporan';
      case 'engine_error_review':
        return 'Analisis AI belum tersedia';
      default:
        return 'Pemeriksaan manual admin';
    }
  }

  static String mapCategoryLabel(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'banjir':
        return 'Banjir';
      case 'potensi_banjir':
        return 'Potensi Banjir';
      case 'hujan':
        return 'Hujan';
      case 'cuaca_ekstrem':
        return 'Cuaca Ekstrem';
      case 'gangguan_jalan':
        return 'Gangguan Jalan';
      case 'kondisi_pulih':
        return 'Kondisi Pulih';
      case 'flood_report':
        return 'Laporan Banjir (flood_report)';
      case 'weather_report':
        return 'Laporan Cuaca (weather_report)';
      case 'road_access':
        return 'Gangguan Akses Jalan (road_access)';
      case 'normal_or_recovery':
        return 'Normal / Pemulihan (normal_or_recovery)';
      case 'needs_review':
        return 'Perlu Peninjauan Konteks';
      case 'off_topic':
        return 'Di Luar Topik Banjir/Cuaca';
      case '':
      case null:
        return 'Belum tersedia';
      default:
        return 'Belum dapat diklasifikasikan';
    }
  }

  static String translateReasonCode(String rawCode) {
    final code = rawCode.trim();
    switch (code) {
      case 'candidate_signals_agree':
        return 'Sinyal teks dan media sejalan; tetap memerlukan tinjauan manual admin.';
      case 'potential_report_inconsistency':
        return 'Terdapat indikasi ketidaksesuaian antara teks, kategori, atau media.';
      case 'visual_evidence_requires_inspection':
        return 'Bukti visual pada media perlu diperiksa langsung oleh admin.';
      case 'report_context_requires_interpretation':
        return 'Konteks teks laporan perlu ditafsirkan lebih lanjut oleh admin.';
      case 'missing_or_invalid_report_input':
        return 'Data teks atau media laporan belum memadai untuk dianalisis AI.';
      case 'assessment_engine_failure':
        return 'Layanan analisis AI mengalami kendala sementara.';
      case 'visual_signal_supports_text_candidate':
        return 'Indikasi visual pada media mendukung keterangan laporan.';
      case 'potential_visual_text_discrepancy':
        return 'Indikasi visual berbeda dari keterangan teks laporan.';
      case 'expected_visual_signal_not_observed':
        return 'Indikasi visual yang diharapkan tidak terlihat pada media.';
      case 'visual_relevance_not_established':
        return 'Relevansi media belum dapat dipastikan oleh sistem.';
      case 'visual_media_unavailable':
        return 'Media visual tidak tersedia untuk dianalisis.';
      case 'text_and_visual_candidates_align':
        return 'Indikasi teks dan media saling selaras.';
      case 'declared_category_matches_context':
        return 'Kategori laporan selaras dengan konteks teks.';
      case 'declared_category_differs_from_context':
        return 'Kategori laporan berbeda dari konteks teks yang terdeteksi.';
      case 'declared_category_not_provided':
        return 'Kategori laporan belum disertakan saat analisis.';
      case 'category_mapping_not_supported':
        return 'Pemetaan kategori laporan belum didukung oleh mesin AI.';
      case 'text_context_not_sufficiently_clear':
        return 'Konteks teks belum cukup jelas untuk pencocokan kategori.';
      case 'content_policy_moderation_not_implemented':
        return 'Pemeriksaan kepatuhan kebijakan konten belum tersedia pada versi ini.';
      case 'trusted_report_history_unavailable':
        return 'Riwayat laporan untuk pemeriksaan spam dan duplikasi belum tersedia.';
      case 'trusted_location_time_and_source_unverified':
        return 'Verifikasi metadata lokasi, waktu, dan sumber belum dilakukan.';
      case 'model_scores_not_calibrated':
        return 'Skor model belum terkalibrasi sebagai ukuran kebenaran lapangan.';
      case 'independent_multimodal_validation_unavailable':
        return 'Validasi multimodal independen belum tersedia.';
      case 'real_world_conditions_not_verified':
        return 'Kondisi nyata di lapangan belum terverifikasi.';
      case 'multimodal_agreement_incomplete':
        return 'Keselarasan antara teks dan media belum lengkap.';
      case 'uncertain_text_context':
        return 'Konteks teks masih mengandung ketidakpastian.';
      case 'visual_quality_limitations':
        return 'Kualitas visual media memiliki keterbatasan.';
      case 'incomplete_video_sampling':
        return 'Cuplikan frame video yang berhasil dianalisis belum lengkap.';
      case 'manual_review_required':
        return 'Diperlukan peninjauan manual oleh administrator.';
      case 'potensi_banjir_mapped_to_flood_report_not_active_flood':
        return 'Kategori Potensi Banjir dipetakan ke kategori internal laporan banjir — tidak berarti banjir sedang terjadi.';
      case 'cuaca_ekstrem_mapped_to_weather_report_severity_unverified':
        return 'Kategori Cuaca Ekstrem dipetakan ke kategori internal laporan cuaca — tingkat ekstrem belum diverifikasi AI.';
      case 'unmapped_application_category':
        return 'Kategori laporan tidak memiliki padanan langsung di mesin AI.';
      case 'HYBRID_AI_SERVER_OFFLINE':
      case 'HYBRID_AI_HTTP_503':
      case 'HYBRID_AI_BUSY_429':
      case 'HYBRID_AI_TIMEOUT':
      case 'HYBRID_AI_NOT_CONFIGURED':
      case 'AI_PROVIDER_NOT_CONFIGURED':
      case 'HYBRID_ENGINE_ASSESSMENT_FAILED':
        return 'Layanan analisis AI sedang tidak tersedia; laporan tetap tersimpan untuk pemeriksaan admin.';
      case 'HYBRID_AI_AUTH_FAILED':
        return 'Autentikasi layanan analisis AI terkendala; laporan diteruskan ke pemeriksaan admin.';
      case 'UNSAFE_AI_RESPONSE':
        return 'Respons AI ditolak oleh penjaga keselamatan; laporan wajib ditinjau manual admin.';
      case 'INVALID_AI_PROVIDER':
        return 'Provider AI tidak valid; laporan dialihkan ke pemeriksaan manual admin.';
      case 'MEDIA_TOO_LARGE_FOR_AI':
      case 'HYBRID_REQUEST_TOO_LARGE':
      case 'VIDEO_DURATION_EXCEEDED':
      case 'UNSUPPORTED_MEDIA_FORMAT':
      case 'INVALID_MEDIA_MAGIC_BYTES':
        return 'Media melebihi batas atau format analisis otomatis; laporan diteruskan ke admin.';
      case 'FIXTURE_ALLOWLIST_REQUIRED':
        return 'Laporan berada di luar mode uji terbatas; diteruskan ke pemeriksaan manual admin.';
      default:
        // Jangan pernah membocorkan raw JSON, exception, path file, atau secret.
        return 'Laporan memerlukan pemeriksaan manual oleh administrator.';
    }
  }

  /// Parse aman dari `token_usage` (`Map` atau JSON `String`). Mengembalikan `null`
  /// jika namespace `hybrid_assessment` tidak tersedia atau malformed.
  static HybridAssessmentData? tryParseFromTokenUsage(Object? rawTokenUsage) {
    final tokenMap = _asStringMap(rawTokenUsage);
    if (tokenMap == null) return null;
    final rawHybrid = tokenMap['hybrid_assessment'];
    final ha = _asStringMap(rawHybrid);
    if (ha == null) return null;

    final provider = _asNonEmptyString(tokenMap['provider']) ?? 'hybrid_v1';
    final rawCriteria = _asStringMap(ha['criteria']) ?? const <String, dynamic>{};

    final criteriaMap = <String, HybridCriterionDetail>{};
    var notAssessedCount = 0;
    for (final key in kHybridCriteriaKeys) {
      final entryMap = _asStringMap(rawCriteria[key]);
      if (entryMap == null) {
        criteriaMap[key] = HybridCriterionDetail(
          key: key,
          status: 'not_assessed',
          reason: 'not_assessed',
        );
        notAssessedCount++;
        continue;
      }
      final status = _asNonEmptyString(entryMap['status']) ?? 'not_assessed';
      final reason = _asNonEmptyString(entryMap['reason']) ?? 'not_assessed';
      final rawSubReasons = entryMap['reasons'];
      final subReasons = rawSubReasons is List
          ? rawSubReasons
              .map((e) => e?.toString().trim() ?? '')
              .where((s) => s.isNotEmpty)
              .toList()
          : const <String>[];
      if (status == 'not_assessed') notAssessedCount++;
      criteriaMap[key] = HybridCriterionDetail(
        key: key,
        status: status,
        reason: reason,
        reasons: subReasons,
      );
    }

    final rawReasons = ha['review_reasons'];
    final reviewReasons = rawReasons is List
        ? rawReasons
            .map((e) => e?.toString().trim() ?? '')
            .where((s) => s.isNotEmpty)
            .toList()
        : const <String>[];

    final procRaw = ha['processing_seconds'];
    final procSeconds = procRaw is num && procRaw.isFinite && procRaw >= 0
        ? procRaw.toDouble()
        : null;

    return HybridAssessmentData(
      provider: provider,
      engineVersion: _asNonEmptyString(ha['engine_version']),
      assessmentType: _asNonEmptyString(ha['assessment_type']),
      assessmentStatus: _asNonEmptyString(ha['assessment_status']),
      recommendation: _asNonEmptyString(ha['recommendation']),
      reviewRoute: _asNonEmptyString(ha['review_route']),
      routingReason: _asNonEmptyString(ha['routing_reason']),
      originalCategory: _asNonEmptyString(ha['original_category']),
      declaredCategory: _asNonEmptyString(ha['declared_category']),
      contextCandidate: _asNonEmptyString(ha['context_candidate']),
      categoryMappingCaveat: _asNonEmptyString(ha['category_mapping_caveat']),
      criteria: criteriaMap,
      criteriaTotal: kHybridCriteriaKeys.length,
      criteriaNotAssessed: notAssessedCount,
      reviewReasons: reviewReasons,
      safetyPolicy: HybridSafetyPolicy.tryParse(ha['safety_policy']),
      processingSeconds: procSeconds,
    );
  }
}

class AiAssessmentSummary {
  final String idempotencyKey;
  final AiAssessmentOutcome outcome;
  final String mediaRelevance;
  final String descriptionConsistency;
  final String categoryConsistency;
  final String policyCompliance;
  final String spamOrDuplicate;
  final String metadataConsistency;
  final bool uncertaintyFlag;
  final List<String> reasonCodes;
  final String modelVersion;
  final String policyVersion;
  final DateTime evaluatedAt;
  final String? decision;
  final String? detectedCategory;
  final double? confidence;
  final String? analysisReason;
  final String status;
  final Map<String, dynamic>? tokenUsage;
  final String? provider;
  final HybridAssessmentData? hybridAssessment;

  const AiAssessmentSummary({
    required this.idempotencyKey,
    required this.outcome,
    required this.mediaRelevance,
    required this.descriptionConsistency,
    required this.categoryConsistency,
    required this.policyCompliance,
    required this.spamOrDuplicate,
    required this.metadataConsistency,
    required this.uncertaintyFlag,
    required this.reasonCodes,
    required this.modelVersion,
    required this.policyVersion,
    required this.evaluatedAt,
    this.decision,
    this.detectedCategory,
    this.confidence,
    this.analysisReason,
    this.status = 'completed',
    this.tokenUsage,
    this.provider,
    this.hybridAssessment,
  });

  bool get isHybridProvider {
    final p = provider?.trim().toLowerCase();
    final mv = modelVersion.trim().toLowerCase();
    final pv = policyVersion.trim().toLowerCase();
    return p == 'hybrid_v1' ||
        hybridAssessment != null ||
        mv.contains('hybrid') ||
        pv.contains('hybrid');
  }

  bool get isAiUnavailable =>
      status == 'error' ||
      status == 'timeout' ||
      status == 'fallback_manual' ||
      hybridAssessment?.reviewRoute == 'engine_error_review' ||
      reasonCodes.any(
        (c) =>
            c.contains('OFFLINE') ||
            c.contains('NOT_CONFIGURED') ||
            c.contains('503') ||
            c.contains('TIMEOUT') ||
            c.contains('BUSY'),
      );

  String get displayProviderLabel {
    if (isHybridProvider) return 'BlastSafe Hybrid AI (hybrid_v1)';
    if (provider == 'gemini' || modelVersion.toLowerCase().contains('gemini')) {
      return 'Gemini Advisory (Legacy)';
    }
    return provider ?? 'AI Moderasi';
  }

  /// Untuk provider hybrid_v1, `shouldAutoPublish` WAJIB selalu `false`.
  /// Kriteria berstatus `not_assessed` tidak pernah dianggap lolos.
  bool get shouldAutoPublish {
    if (isHybridProvider) return false;
    if (hybridAssessment?.safetyPolicyViolated == true) return false;
    return outcome == AiAssessmentOutcome.pass &&
        !uncertaintyFlag &&
        mediaRelevance == 'relevant' &&
        descriptionConsistency == 'consistent' &&
        categoryConsistency == 'consistent' &&
        policyCompliance == 'compliant' &&
        spamOrDuplicate == 'clean' &&
        metadataConsistency == 'consistent';
  }

  factory AiAssessmentSummary.fromRow(Map<String, dynamic> m) {
    final outcomeStr = _asNonEmptyString(m['outcome']) ?? 'error';
    final outcome = switch (outcomeStr) {
      'pass' => AiAssessmentOutcome.pass,
      'review_required' => AiAssessmentOutcome.reviewRequired,
      'timeout' => AiAssessmentOutcome.timeout,
      _ => AiAssessmentOutcome.error,
    };

    final decisionStr = _asNonEmptyString(m['decision']);
    final rawReasons = m['reason_codes'];
    final reasons = rawReasons is List
        ? rawReasons
            .map((e) => e?.toString().trim() ?? '')
            .where((s) => s.isNotEmpty)
            .toList()
        : const <String>[];

    final tokenMap = _asStringMap(m['token_usage']);
    final hybrid = HybridAssessmentData.tryParseFromTokenUsage(tokenMap);
    final modelVersion =
        _asNonEmptyString(m['model_version']) ?? 'tidak_diketahui';
    final policyVersion =
        _asNonEmptyString(m['policy_version']) ?? 'tidak_diketahui';

    final tokenProvider = _asNonEmptyString(tokenMap?['provider']);
    final mvLower = modelVersion.toLowerCase();
    final pvLower = policyVersion.toLowerCase();
    final isHybridByMeta = tokenProvider?.toLowerCase() == 'hybrid_v1' ||
        hybrid != null ||
        mvLower.contains('hybrid') ||
        pvLower.contains('hybrid');
    final provider = isHybridByMeta
        ? 'hybrid_v1'
        : (tokenProvider ??
            (mvLower.contains('gemini') ? 'gemini' : null));

    final rawConf = m['confidence'];
    final double? confidence = rawConf is num &&
            rawConf.isFinite &&
            rawConf >= 0.0 &&
            rawConf <= 1.0
        ? rawConf.toDouble()
        : null;

    // Tidak ada hardcode `compliant` / `consistent` ketika data tidak tersedia.
    final mediaRelevance = hybrid != null
        ? (hybrid.criteria['media_relevance']?.status ?? 'not_assessed')
        : (decisionStr == 'RELEVANT'
            ? 'relevant'
            : (decisionStr == 'IRRELEVANT' ? 'unrelated' : 'not_assessed'));
    final descriptionConsistency = hybrid != null
        ? (hybrid.criteria['description_consistency']?.status ?? 'not_assessed')
        : (decisionStr == 'RELEVANT'
            ? 'consistent'
            : (decisionStr == 'IRRELEVANT' ? 'mismatch' : 'not_assessed'));
    final categoryConsistency = hybrid != null
        ? (hybrid.criteria['category_consistency']?.status ?? 'not_assessed')
        : (decisionStr == 'RELEVANT'
            ? 'consistent'
            : (decisionStr == 'IRRELEVANT' ? 'mismatch' : 'not_assessed'));
    final policyCompliance = hybrid != null
        ? (hybrid.criteria['policy_compliance']?.status ?? 'not_assessed')
        : 'not_assessed';
    final spamOrDuplicate = hybrid != null
        ? (hybrid.criteria['spam_duplicate']?.status ?? 'not_assessed')
        : (decisionStr == 'IRRELEVANT' ? 'suspected' : 'not_assessed');
    final metadataConsistency = hybrid != null
        ? (hybrid.criteria['metadata_consistency']?.status ?? 'not_assessed')
        : 'not_assessed';
    final uncertaintyFlag =
        hybrid != null || provider == 'hybrid_v1' || decisionStr != 'RELEVANT';

    return AiAssessmentSummary(
      idempotencyKey: _asNonEmptyString(m['idempotency_key']) ?? '',
      outcome: outcome,
      mediaRelevance: mediaRelevance,
      descriptionConsistency: descriptionConsistency,
      categoryConsistency: categoryConsistency,
      policyCompliance: policyCompliance,
      spamOrDuplicate: spamOrDuplicate,
      metadataConsistency: metadataConsistency,
      uncertaintyFlag: uncertaintyFlag,
      reasonCodes: reasons,
      modelVersion: modelVersion,
      policyVersion: policyVersion,
      evaluatedAt: DateTime.tryParse(_asNonEmptyString(m['created_at']) ?? '') ??
          DateTime.now(),
      decision: decisionStr,
      detectedCategory: _asNonEmptyString(m['detected_category']),
      confidence: provider == 'hybrid_v1' ? null : confidence,
      analysisReason: _asNonEmptyString(m['analysis_reason']),
      status: _asNonEmptyString(m['status']) ?? 'completed',
      tokenUsage: tokenMap,
      provider: provider,
      hybridAssessment: hybrid,
    );
  }
}

Map<String, dynamic>? _asStringMap(Object? raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((k, v) => MapEntry(k.toString(), v));
  }
  if (raw is String && raw.trim().startsWith('{')) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {
      return null;
    }
  }
  return null;
}

String? _asNonEmptyString(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

class ModerationQueueItem {
  final ForumPost post;
  final double? captureLat;
  final double? captureLng;
  final double? captureAccuracyMeters;
  final bool isPinAdjusted;
  final AiAssessmentSummary? aiAssessment;

  const ModerationQueueItem({
    required this.post,
    this.captureLat,
    this.captureLng,
    this.captureAccuracyMeters,
    this.isPinAdjusted = false,
    this.aiAssessment,
  });

  ModerationQueueItem copyWith({
    ForumPost? post,
    AiAssessmentSummary? aiAssessment,
  }) {
    return ModerationQueueItem(
      post: post ?? this.post,
      captureLat: captureLat,
      captureLng: captureLng,
      captureAccuracyMeters: captureAccuracyMeters,
      isPinAdjusted: isPinAdjusted,
      aiAssessment: aiAssessment ?? this.aiAssessment,
    );
  }
}

class ModerationActionRecord {
  final String id;
  final String reportId;
  final String actorName;
  final String action;
  final String reason;
  final String? evidenceNote;
  final PublicationState? beforeState;
  final PublicationState? afterState;
  final DateTime createdAt;

  const ModerationActionRecord({
    required this.id,
    required this.reportId,
    required this.actorName,
    required this.action,
    required this.reason,
    this.evidenceNote,
    this.beforeState,
    this.afterState,
    required this.createdAt,
  });

  String get actionLabel {
    switch (action) {
      case 'publish_manual':
        return 'Dipublikasikan oleh Admin';
      case 'official_verify':
        return 'Verifikasi Resmi Admin';
      case 'reject':
        return 'Laporan Ditolak';
      case 'remove':
        return 'Laporan Dihapus dari Publik';
      case 'remove_comment':
        return 'Komentar Dihapus';
      case 'keep_comment':
        return 'Komentar Dipertahankan';
      default:
        return action;
    }
  }
}

class ReportedCommentItem {
  final String abuseReportId;
  final String commentId;
  final String reportId;
  final String commentBody;
  final String commentAuthorName;
  final String abuseReason;
  final String state; // open | resolved | dismissed
  final DateTime createdAt;

  const ReportedCommentItem({
    required this.abuseReportId,
    required this.commentId,
    required this.reportId,
    required this.commentBody,
    required this.commentAuthorName,
    required this.abuseReason,
    this.state = 'open',
    required this.createdAt,
  });

  ReportedCommentItem copyWith({String? state}) {
    return ReportedCommentItem(
      abuseReportId: abuseReportId,
      commentId: commentId,
      reportId: reportId,
      commentBody: commentBody,
      commentAuthorName: commentAuthorName,
      abuseReason: abuseReason,
      state: state ?? this.state,
      createdAt: createdAt,
    );
  }
}
