// supabase/functions/ai-moderate-report/hybrid_ai_adapter.ts
// BlastSafe 2.0 — Fase 2 & 3: Adapter Integrasi BlastSafe Hybrid AI Engine V1.0
//
// Kontrak referensi:
//   - BlastSafe_AI_Engine_V1.0/server/blastsafe_api.py
//   - BlastSafe_AI_Engine_V1.0/server/blastsafe_api_config.json
//   - BlastSafe_AI_Engine_V1.0/engine/blastsafe_moderation_engine.py
//
// Kebijakan keselamatan keras (wajib ditegakkan di backend):
//   automatic_publication = false
//   automatic_rejection   = false
//   officially_verified   = false
//   requires_manual_review = true
//   Kriteria `not_assessed` berarti belum dinilai, BUKAN lolos.

export const HYBRID_MODEL_VERSION = "blastsafe-hybrid-v1.0";
export const HYBRID_POLICY_VERSION = "hybrid-advisory-v1.0";

export const HYBRID_CRITERIA_NAMES = [
  "media_relevance",
  "description_consistency",
  "category_consistency",
  "policy_compliance",
  "spam_duplicate",
  "metadata_consistency",
  "uncertainty",
] as const;

export type HybridCriterionName = typeof HYBRID_CRITERIA_NAMES[number];

export const HYBRID_SUPPORTED_INTERNAL_CATEGORIES = new Set<string>([
  "flood_report",
  "weather_report",
  "road_access",
  "normal_or_recovery",
]);

export const HYBRID_VALID_REVIEW_ROUTES = new Set<string>([
  "standard_review",
  "evidence_review",
  "context_review",
  "discrepancy_review",
  "input_review",
  "engine_error_review",
]);

export const HYBRID_ALLOWED_VIDEO_EXTENSIONS = new Set<string>([
  ".mp4",
  ".mov",
  ".avi",
  ".mkv",
  ".webm",
  ".m4v",
]);

export const HYBRID_MAX_TEXT_LENGTH = 2000;
export const HYBRID_MAX_IMAGE_BYTES = 4 * 1024 * 1024; // 4 MiB (Vercel Hobby safe)
export const HYBRID_MAX_VIDEO_BYTES = 4 * 1024 * 1024; // 4 MiB (Vercel Hobby safe)
export const HYBRID_MAX_MULTIPART_BYTES = 4_400_000; // 4.400.000 bytes (< 4.5 MB Vercel limit)
export const HYBRID_MAX_VIDEO_SECONDS = 30; // 30 detik maksimum untuk Hybrid AI V1.0

export interface CategoryMappingResult {
  originalCategory: string;
  internalCategory: string | null;
  isManyToOne: boolean;
  semanticCaveat: string | null;
}

/**
 * Pemetaan resmi 6 kategori laporan Flutter ke 4 kategori internal AI Engine V1.0.
 * Kategori asli laporan di database TIDAK PERNAH diubah.
 */
export function mapFlutterCategoryToHybridInternal(
  rawCategory: string | null | undefined,
): CategoryMappingResult {
  const normalized = (rawCategory ?? "").trim().toLowerCase();
  switch (normalized) {
    case "banjir":
      return {
        originalCategory: normalized,
        internalCategory: "flood_report",
        isManyToOne: false,
        semanticCaveat: null,
      };
    case "potensi_banjir":
      return {
        originalCategory: normalized,
        internalCategory: "flood_report",
        isManyToOne: true,
        semanticCaveat: "potensi_banjir_mapped_to_flood_report_not_active_flood",
      };
    case "hujan":
      return {
        originalCategory: normalized,
        internalCategory: "weather_report",
        isManyToOne: false,
        semanticCaveat: null,
      };
    case "cuaca_ekstrem":
      return {
        originalCategory: normalized,
        internalCategory: "weather_report",
        isManyToOne: true,
        semanticCaveat: "cuaca_ekstrem_mapped_to_weather_report_severity_unverified",
      };
    case "gangguan_jalan":
      return {
        originalCategory: normalized,
        internalCategory: "road_access",
        isManyToOne: false,
        semanticCaveat: null,
      };
    case "kondisi_pulih":
      return {
        originalCategory: normalized,
        internalCategory: "normal_or_recovery",
        isManyToOne: false,
        semanticCaveat: null,
      };
    default:
      return {
        originalCategory: normalized,
        internalCategory: null,
        isManyToOne: false,
        semanticCaveat: "unmapped_application_category",
      };
  }
}

export interface HybridCriterionEntry {
  status: string;
  reason: string;
  reasons?: string[];
}

export interface ValidatedHybridAssessment {
  engine_version: string;
  assessment_type: string;
  assessment_status: "completed" | "failed";
  recommendation: "manual_review";
  review_route: string;
  routing_reason: string;
  declared_category: string | null;
  context_candidate: string | null;
  criteria: Record<HybridCriterionName, HybridCriterionEntry>;
  criteria_total: number;
  criteria_not_assessed: number;
  review_reasons: string[];
  processing_seconds: number | null;
  safety_policy: {
    moderation_status: "pending_validation";
    requires_manual_review: true;
    officially_verified: false;
    automatic_publication: false;
    automatic_rejection: false;
    real_world_verification: false;
    overall_truth_score: null;
    severity_assessment: null;
  };
}

/**
 * Decode secret hex menjadi raw bytes (identik dengan Python `bytes.fromhex(api_secret)`).
 * Mengembalikan null jika bukan hex valid atau panjang < 32 byte.
 */
export function hexToBytes(hex: string): Uint8Array | null {
  const trimmed = hex.trim();
  if (trimmed.length < 64 || trimmed.length % 2 !== 0) return null;
  if (!/^[0-9a-fA-F]+$/.test(trimmed)) return null;
  const out = new Uint8Array(trimmed.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = Number.parseInt(trimmed.slice(i * 2, i * 2 + 2), 16);
  }
  return out.length >= 32 ? out : null;
}

function bytesToLowerHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export async function sha256HexBytes(data: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new Uint8Array(data));
  return bytesToLowerHex(new Uint8Array(digest));
}

export function generateNonceHex(byteLen = 16): string {
  const buf = new Uint8Array(Math.max(8, Math.min(64, byteLen)));
  crypto.getRandomValues(buf);
  return bytesToLowerHex(buf);
}

/**
 * Menghasilkan nama file upload aman dengan ekstensi yang diterima AI Server.
 */
export function resolveSafeUploadFilename(
  objectKey: string,
  mediaType: "image" | "video",
  mimeType: string,
): string {
  const lower = objectKey.toLowerCase();
  if (mediaType === "video") {
    for (const ext of HYBRID_ALLOWED_VIDEO_EXTENSIONS) {
      if (lower.endsWith(ext)) return `report${ext}`;
    }
    return "report.mp4";
  }
  if (mimeType === "image/png" || lower.endsWith(".png")) return "report.png";
  if (mimeType === "image/webp" || lower.endsWith(".webp")) return "report.webp";
  return "report.jpg";
}

export interface RawMultipartResult {
  bodyBytes: Uint8Array;
  contentType: string;
  contentLength: number;
  boundary: string;
}

/**
 * Merakit body `multipart/form-data` menjadi satu `Uint8Array` persis seperti yang
 * akan ditransmisikan lewat HTTP sehingga Content-Length & X-BlastSafe-Body-SHA256
 * identik byte-per-byte.
 */
export function buildRawMultipartFormData(params: {
  text: string;
  mediaType: "image" | "video";
  mediaBytes: Uint8Array;
  filename: string;
  mediaContentType?: string;
  declaredCategory?: string | null;
  boundary?: string;
}): RawMultipartResult {
  const encoder = new TextEncoder();
  const boundary = params.boundary ??
    `----BlastSafeAI${generateNonceHex(12)}`;

  if (!/^[\x21-\x7E]{8,70}$/.test(boundary)) {
    throw new Error("INVALID_MULTIPART_BOUNDARY");
  }

  const sanitizedFilename = params.filename
    .replace(/["\\\r\n]/g, "")
    .trim() || (params.mediaType === "video" ? "report.mp4" : "report.jpg");
  const partMediaMime = (params.mediaContentType ?? "application/octet-stream")
    .replace(/[\r\n]/g, "")
    .trim();

  const chunks: Uint8Array[] = [];
  const pushStr = (s: string) => chunks.push(encoder.encode(s));

  const appendTextField = (name: string, value: string) => {
    pushStr(`--${boundary}\r\n`);
    pushStr(`Content-Disposition: form-data; name="${name}"\r\n\r\n`);
    pushStr(value);
    pushStr("\r\n");
  };

  appendTextField("text", params.text);
  appendTextField("media_type", params.mediaType);
  if (
    typeof params.declaredCategory === "string" &&
    params.declaredCategory.trim().length > 0
  ) {
    appendTextField("declared_category", params.declaredCategory.trim());
  }

  pushStr(`--${boundary}\r\n`);
  pushStr(
    `Content-Disposition: form-data; name="media"; filename="${sanitizedFilename}"\r\n`,
  );
  pushStr(`Content-Type: ${partMediaMime}\r\n\r\n`);
  chunks.push(params.mediaBytes);
  pushStr("\r\n");
  pushStr(`--${boundary}--\r\n`);

  const totalLength = chunks.reduce((acc, c) => acc + c.byteLength, 0);
  const bodyBytes = new Uint8Array(totalLength);
  let offset = 0;
  for (const chunk of chunks) {
    bodyBytes.set(chunk, offset);
    offset += chunk.byteLength;
  }

  const contentType = `multipart/form-data; boundary=${boundary}`;
  return {
    bodyBytes,
    contentType,
    contentLength: totalLength,
    boundary,
  };
}

export interface SignedHybridHeaders {
  "Content-Type": string;
  "Content-Length": string;
  "X-BlastSafe-Timestamp": string;
  "X-BlastSafe-Nonce": string;
  "X-BlastSafe-Body-SHA256": string;
  "X-BlastSafe-Signature": string;
}

/**
 * Menandatangani request `POST /v1/assess` sesuai `canonical_request()` pada
 * `server/blastsafe_api.py` (6 nilai dipisah `\n`, secret hex didekode raw bytes).
 */
export async function signHybridAiRequest(params: {
  secretHex: string;
  contentType: string;
  bodyBytes: Uint8Array;
  timestampSeconds?: number;
  nonce?: string;
}): Promise<{
  headers: SignedHybridHeaders;
  bodySha256: string;
  timestamp: string;
  nonce: string;
  signature: string;
}> {
  const secretBytes = hexToBytes(params.secretHex);
  if (!secretBytes) {
    throw new Error("INVALID_HYBRID_API_SECRET");
  }

  const tsNum = params.timestampSeconds ?? Math.floor(Date.now() / 1000);
  const timestamp = String(tsNum);
  const nonce = params.nonce ?? generateNonceHex(16);
  const bodySha256 = await sha256HexBytes(params.bodyBytes);

  const canonical = [
    "POST",
    "/v1/assess",
    timestamp,
    nonce,
    params.contentType,
    bodySha256,
  ].join("\n");

  const hmacKey = await crypto.subtle.importKey(
    "raw",
    new Uint8Array(secretBytes),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sigBuf = await crypto.subtle.sign(
    "HMAC",
    hmacKey,
    new TextEncoder().encode(canonical),
  );
  const signature = bytesToLowerHex(new Uint8Array(sigBuf));

  return {
    headers: {
      "Content-Type": params.contentType,
      "Content-Length": String(params.bodyBytes.byteLength),
      "X-BlastSafe-Timestamp": timestamp,
      "X-BlastSafe-Nonce": nonce,
      "X-BlastSafe-Body-SHA256": bodySha256,
      "X-BlastSafe-Signature": signature,
    },
    bodySha256,
    timestamp,
    nonce,
    signature,
  };
}

/**
 * Validasi ketat struktur & safety gate respons dari BlastSafe Hybrid AI Engine V1.0.
 * Menolak setiap respons yang melanggar kebijakan keselamatan atau tidak memiliki
 * 7 kriteria lengkap.
 */
export function validateHybridAssessmentResponse(raw: unknown): {
  ok: boolean;
  errorCode?: string;
  assessment?: ValidatedHybridAssessment;
} {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
    return { ok: false, errorCode: "INVALID_SCHEMA_FROM_HYBRID_AI" };
  }
  const envelope = raw as Record<string, unknown>;
  const rawAssessment = envelope.assessment;
  if (
    !rawAssessment ||
    typeof rawAssessment !== "object" ||
    Array.isArray(rawAssessment)
  ) {
    return { ok: false, errorCode: "INVALID_SCHEMA_FROM_HYBRID_AI" };
  }
  const a = rawAssessment as Record<string, unknown>;

  // Hard backend safety gate: tolak respons jika mencoba mengaktifkan publikasi/penolakan/verifikasi otomatis
  const safetyValid =
    a.moderation_status === "pending_validation" &&
    a.requires_manual_review === true &&
    a.officially_verified === false &&
    a.automatic_publication === false &&
    a.automatic_rejection === false &&
    a.recommendation === "manual_review" &&
    a.real_world_verification === false &&
    a.overall_truth_score === null &&
    a.severity_assessment === null;

  if (!safetyValid) {
    return { ok: false, errorCode: "UNSAFE_AI_RESPONSE" };
  }

  const engineVersion = typeof envelope.engine_version === "string" &&
      envelope.engine_version.trim().length > 0
    ? envelope.engine_version.trim()
    : (typeof a.engine_version === "string" && a.engine_version.trim().length > 0
      ? a.engine_version.trim()
      : "");

  const assessmentStatus = a.assessment_status;
  if (assessmentStatus !== "completed" && assessmentStatus !== "failed") {
    return { ok: false, errorCode: "INVALID_SCHEMA_FROM_HYBRID_AI" };
  }

  const reviewRoute = typeof a.review_route === "string" ? a.review_route : "";
  if (!HYBRID_VALID_REVIEW_ROUTES.has(reviewRoute)) {
    return { ok: false, errorCode: "INVALID_SCHEMA_FROM_HYBRID_AI" };
  }

  const routingReason = typeof a.routing_reason === "string" &&
      a.routing_reason.trim().length > 0
    ? a.routing_reason.trim()
    : "";
  if (!engineVersion || !routingReason) {
    return { ok: false, errorCode: "INVALID_SCHEMA_FROM_HYBRID_AI" };
  }

  const rawCriteria = a.criteria;
  if (
    !rawCriteria ||
    typeof rawCriteria !== "object" ||
    Array.isArray(rawCriteria)
  ) {
    return { ok: false, errorCode: "INVALID_SCHEMA_FROM_HYBRID_AI" };
  }
  const criteriaObj = rawCriteria as Record<string, unknown>;
  const parsedCriteria = {} as Record<HybridCriterionName, HybridCriterionEntry>;
  let notAssessedCount = 0;

  for (const name of HYBRID_CRITERIA_NAMES) {
    const entry = criteriaObj[name];
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
      return { ok: false, errorCode: "INVALID_SCHEMA_FROM_HYBRID_AI" };
    }
    const e = entry as Record<string, unknown>;
    if (
      typeof e.status !== "string" ||
      e.status.trim().length === 0 ||
      typeof e.reason !== "string" ||
      e.reason.trim().length === 0
    ) {
      return { ok: false, errorCode: "INVALID_SCHEMA_FROM_HYBRID_AI" };
    }
    const status = e.status.trim();
    const reason = e.reason.trim();
    if (status === "not_assessed") notAssessedCount++;
    const parsedEntry: HybridCriterionEntry = { status, reason };
    if (Array.isArray(e.reasons)) {
      parsedEntry.reasons = e.reasons
        .filter((r): r is string => typeof r === "string" && r.trim().length > 0)
        .map((r) => r.trim())
        .slice(0, 12);
    }
    parsedCriteria[name] = parsedEntry;
  }

  const rawReasons = Array.isArray(a.review_reasons)
    ? a.review_reasons
      .filter((r): r is string => typeof r === "string" && r.trim().length > 0)
      .map((r) => r.trim())
    : [];
  const dedupedReasons = Array.from(new Set(rawReasons)).slice(0, 20);

  const declaredCategory = typeof a.declared_category === "string"
    ? a.declared_category.trim()
    : null;
  const contextCandidate = typeof a.context_candidate === "string"
    ? a.context_candidate.trim()
    : null;
  const processingSeconds =
    typeof a.processing_seconds === "number" &&
      Number.isFinite(a.processing_seconds) &&
      a.processing_seconds >= 0
      ? Number(a.processing_seconds.toFixed(4))
      : null;

  return {
    ok: true,
    assessment: {
      engine_version: engineVersion,
      assessment_type: typeof a.assessment_type === "string"
        ? a.assessment_type.trim()
        : "experimental_advisory",
      assessment_status: assessmentStatus,
      recommendation: "manual_review",
      review_route: reviewRoute,
      routing_reason: routingReason,
      declared_category: declaredCategory,
      context_candidate: contextCandidate,
      criteria: parsedCriteria,
      criteria_total: HYBRID_CRITERIA_NAMES.length,
      criteria_not_assessed: notAssessedCount,
      review_reasons: dedupedReasons,
      processing_seconds: processingSeconds,
      safety_policy: {
        moderation_status: "pending_validation",
        requires_manual_review: true,
        officially_verified: false,
        automatic_publication: false,
        automatic_rejection: false,
        real_world_verification: false,
        overall_truth_score: null,
        severity_assessment: null,
      },
    },
  };
}

/**
 * Menyusun ringkasan alasan berbahasa Indonesia (maks 280 karakter) secara jujur
 * tanpa menyembunyikan kriteria yang berstatus `not_assessed`.
 */
export function buildHybridAnalysisReasonText(
  assessment: ValidatedHybridAssessment,
  mapping: CategoryMappingResult,
): string {
  const routeDesc: Record<string, string> = {
    standard_review: "Sinyal teks dan media sejalan; tetap wajib tinjauan manual admin.",
    evidence_review: "Bukti visual perlu diperiksa langsung oleh admin.",
    context_review: "Konteks teks laporan perlu ditafsirkan oleh admin.",
    discrepancy_review: "Terindikasi potensi ketidaksesuaian antara teks, kategori, atau media.",
    input_review: "Input teks atau media laporan tidak memadai untuk evaluasi otomatis.",
    engine_error_review: "Mesin analisis mengalami kendala internal; dialihkan ke admin.",
  };
  const base = routeDesc[assessment.review_route] ??
    "Laporan memerlukan pemeriksaan manual administrator.";
  const caveatNote = mapping.originalCategory === "potensi_banjir"
    ? " Catatan: kategori potensi_banjir dipetakan ke flood_report (bukan verifikasi banjir aktif)."
    : (mapping.originalCategory === "cuaca_ekstrem"
      ? " Catatan: kategori cuaca_ekstrem dipetakan ke weather_report (tingkat ekstrem belum diverifikasi)."
      : "");
  const notAssessedNote =
    ` [${assessment.criteria_not_assessed}/${assessment.criteria_total} kriteria belum dinilai (not_assessed).]`;
  return `${base}${notAssessedNote}${caveatNote}`.slice(0, 280);
}

/**
 * Membangun objek JSONB aman yang disimpan pada kolom `token_usage`
 * dengan namespace `hybrid_assessment` (tanpa secret, raw media, atau PII).
 */
export function buildHybridStorageMetadata(
  assessment: ValidatedHybridAssessment,
  mapping: CategoryMappingResult,
): Record<string, unknown> {
  return {
    provider: "hybrid_v1",
    hybrid_assessment: {
      engine_version: assessment.engine_version,
      assessment_type: assessment.assessment_type,
      assessment_status: assessment.assessment_status,
      recommendation: assessment.recommendation,
      review_route: assessment.review_route,
      routing_reason: assessment.routing_reason,
      original_category: mapping.originalCategory || null,
      declared_category: assessment.declared_category,
      category_mapping_caveat: mapping.semanticCaveat,
      context_candidate: assessment.context_candidate,
      criteria: assessment.criteria,
      criteria_total: assessment.criteria_total,
      criteria_not_assessed: assessment.criteria_not_assessed,
      review_reasons: assessment.review_reasons,
      safety_policy: assessment.safety_policy,
      processing_seconds: assessment.processing_seconds,
    },
  };
}

export function normalizeHybridServerUrl(rawUrl: string): string | null {
  const trimmed = rawUrl.trim();
  if (!trimmed) return null;
  let parsed: URL;
  try {
    parsed = new URL(trimmed);
  } catch {
    return null;
  }
  if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
    return null;
  }
  if (parsed.username || parsed.password) {
    return null;
  }
  const cleanPath = parsed.pathname.replace(/\/+$/, "");
  return `${parsed.origin}${cleanPath}`;
}

export interface HybridEvaluateResult {
  ok: boolean;
  httpStatus?: number;
  transient?: boolean;
  errorCode?: string;
  inputReviewFallback?: boolean;
  assessment?: ValidatedHybridAssessment;
  mapping: CategoryMappingResult;
  storageMetadata?: Record<string, unknown>;
  analysisReason?: string;
  reasonCodes?: string[];
}

export class BlastSafeHybridAiAdapter {
  readonly modelVersion = HYBRID_MODEL_VERSION;
  readonly policyVersion = HYBRID_POLICY_VERSION;
  readonly providerName = "hybrid_v1";

  private readonly baseUrl: string;
  private readonly apiSecretHex: string;
  private readonly fetchFn: typeof fetch;
  private readonly nowSecondsFn: () => number;
  private readonly nonceFn: () => string;

  constructor(params: {
    serverUrl: string;
    apiSecretHex: string;
    fetchFn?: typeof fetch;
    nowSecondsFn?: () => number;
    nonceFn?: () => string;
  }) {
    const normalized = normalizeHybridServerUrl(params.serverUrl);
    if (!normalized) {
      throw new Error("INVALID_HYBRID_SERVER_URL");
    }
    if (!hexToBytes(params.apiSecretHex)) {
      throw new Error("INVALID_HYBRID_API_SECRET");
    }
    this.baseUrl = normalized;
    this.apiSecretHex = params.apiSecretHex.trim();
    this.fetchFn = params.fetchFn ?? fetch;
    this.nowSecondsFn = params.nowSecondsFn ?? (() => Math.floor(Date.now() / 1000));
    this.nonceFn = params.nonceFn ?? (() => generateNonceHex(16));
  }

  async evaluate(params: {
    category: string;
    sanitizedDescription: string;
    isVideo: boolean;
    mimeType: string;
    objectKey: string;
    mediaBytes: Uint8Array;
    timeoutMs: number;
  }): Promise<HybridEvaluateResult> {
    const mapping = mapFlutterCategoryToHybridInternal(params.category);
    const mediaType: "image" | "video" = params.isVideo ? "video" : "image";
    const textForApi = params.sanitizedDescription.trim().slice(0, HYBRID_MAX_TEXT_LENGTH);

    if (!textForApi) {
      return {
        ok: false,
        transient: false,
        errorCode: "HYBRID_EMPTY_REPORT_TEXT",
        mapping,
      };
    }

    const maxMediaBytes = params.isVideo
      ? HYBRID_MAX_VIDEO_BYTES
      : HYBRID_MAX_IMAGE_BYTES;
    if (params.mediaBytes.byteLength > maxMediaBytes) {
      return {
        ok: false,
        transient: false,
        errorCode: "MEDIA_TOO_LARGE_FOR_AI",
        mapping,
      };
    }

    const filename = resolveSafeUploadFilename(
      params.objectKey,
      mediaType,
      params.mimeType,
    );

    const multipart = buildRawMultipartFormData({
      text: textForApi,
      mediaType,
      mediaBytes: params.mediaBytes,
      filename,
      mediaContentType: "application/octet-stream",
      declaredCategory: mapping.internalCategory,
    });

    if (multipart.contentLength > HYBRID_MAX_MULTIPART_BYTES) {
      return {
        ok: false,
        transient: false,
        errorCode: "HYBRID_REQUEST_TOO_LARGE",
        mapping,
      };
    }

    const signed = await signHybridAiRequest({
      secretHex: this.apiSecretHex,
      contentType: multipart.contentType,
      bodyBytes: multipart.bodyBytes,
      timestampSeconds: this.nowSecondsFn(),
      nonce: this.nonceFn(),
    });

    const endpoint = `${this.baseUrl}/v1/assess`;
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), params.timeoutMs);

    try {
      const resp = await this.fetchFn(endpoint, {
        method: "POST",
        signal: controller.signal,
        headers: signed.headers as unknown as Record<string, string>,
        body: new Uint8Array(multipart.bodyBytes),
      });

      if (resp.status === 401) {
        return {
          ok: false,
          httpStatus: 401,
          transient: false,
          errorCode: "HYBRID_AI_AUTH_FAILED",
          mapping,
        };
      }

      if (resp.status === 409) {
        return {
          ok: false,
          httpStatus: 409,
          transient: true,
          errorCode: "HYBRID_AI_REPLAY_409",
          mapping,
        };
      }

      if (resp.status === 429) {
        return {
          ok: false,
          httpStatus: 429,
          transient: true,
          errorCode: "HYBRID_AI_BUSY_429",
          mapping,
        };
      }

      if (resp.status === 400 || resp.status === 411 || resp.status === 413 || resp.status === 415) {
        return {
          ok: false,
          httpStatus: resp.status,
          transient: false,
          errorCode: `HYBRID_AI_HTTP_${resp.status}`,
          mapping,
        };
      }

      if (resp.status === 503 || resp.status >= 500) {
        return {
          ok: false,
          httpStatus: resp.status,
          transient: true,
          errorCode: `HYBRID_AI_HTTP_${resp.status}`,
          mapping,
        };
      }

      if (resp.status !== 200 && resp.status !== 422) {
        return {
          ok: false,
          httpStatus: resp.status,
          transient: false,
          errorCode: `HYBRID_AI_HTTP_${resp.status}`,
          mapping,
        };
      }

      let decoded: unknown;
      try {
        decoded = await resp.json();
      } catch {
        return {
          ok: false,
          httpStatus: resp.status,
          transient: false,
          errorCode: "INVALID_JSON_FROM_HYBRID_AI",
          mapping,
        };
      }

      // 422 tanpa assessment object (mis. INVALID_REPORT_TEXT / INVALID_MEDIA_TYPE)
      if (
        resp.status === 422 &&
        decoded &&
        typeof decoded === "object" &&
        !("assessment" in (decoded as Record<string, unknown>))
      ) {
        return {
          ok: false,
          httpStatus: 422,
          transient: false,
          errorCode: "HYBRID_AI_HTTP_422",
          mapping,
        };
      }

      const validated = validateHybridAssessmentResponse(decoded);
      if (!validated.ok || !validated.assessment) {
        return {
          ok: false,
          httpStatus: resp.status,
          transient: false,
          errorCode: validated.errorCode ?? "INVALID_SCHEMA_FROM_HYBRID_AI",
          mapping,
        };
      }

      const assessment = validated.assessment;
      const storageMetadata = buildHybridStorageMetadata(assessment, mapping);
      const analysisReason = buildHybridAnalysisReasonText(assessment, mapping);
      const reasonCodes = Array.from(
        new Set([assessment.review_route, ...assessment.review_reasons]),
      ).slice(0, 20);

      if (assessment.assessment_status === "failed") {
        return {
          ok: false,
          httpStatus: resp.status,
          transient: true,
          errorCode: "HYBRID_ENGINE_ASSESSMENT_FAILED",
          assessment,
          mapping,
          storageMetadata,
          analysisReason,
          reasonCodes,
        };
      }

      return {
        ok: true,
        httpStatus: resp.status,
        transient: false,
        inputReviewFallback: resp.status === 422 || assessment.review_route === "input_review",
        assessment,
        mapping,
        storageMetadata,
        analysisReason,
        reasonCodes,
      };
    } catch (err) {
      const isAbort = err instanceof DOMException && err.name === "AbortError";
      return {
        ok: false,
        transient: true,
        errorCode: isAbort ? "HYBRID_AI_TIMEOUT" : "HYBRID_AI_SERVER_OFFLINE",
        mapping,
      };
    } finally {
      clearTimeout(timer);
    }
  }
}
