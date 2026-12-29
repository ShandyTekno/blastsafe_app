// supabase/functions/ai-moderate-report/hybrid_ai_adapter_test.ts
// Pengujian Fase 2 & 3 untuk BlastSafe Hybrid AI Engine V1.0 adapter & handler.
// Mencakup: pemetaan 6->4 kategori, multipart+HMAC-SHA256, verifikasi wire Deno fetch
// via local HTTP server, valid image/video, invalid media, 401/409/422/429/503,
// timeout, server offline, unsafe AI response, duplicate/replay, otorisasi, & outbox retry.

import {
  assertEquals,
  assertNotEquals,
  assertStringIncludes,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  BlastSafeHybridAiAdapter,
  buildRawMultipartFormData,
  handleModerationRequest,
  hexToBytes,
  HYBRID_MAX_IMAGE_BYTES,
  HYBRID_MAX_MULTIPART_BYTES,
  HYBRID_MAX_VIDEO_BYTES,
  HYBRID_MAX_VIDEO_SECONDS,
  HYBRID_MODEL_VERSION,
  HYBRID_POLICY_VERSION,
  mapFlutterCategoryToHybridInternal,
  normalizeHybridServerUrl,
  signHybridAiRequest,
  validateHybridAssessmentResponse,
} from "./index.ts";

const TEST_HEX_SECRET =
  "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";

function makeValidJpegBytes(): Uint8Array {
  const b = new Uint8Array(48);
  b[0] = 0xff;
  b[1] = 0xd8;
  b[2] = 0xff;
  b[3] = 0xe0;
  return b;
}

function makeValidMp4Bytes(durationMs: number): Uint8Array {
  const buf = new Uint8Array(56);
  const view = new DataView(buf.buffer);
  view.setUint32(0, 20, false);
  buf.set([0x66, 0x74, 0x79, 0x70], 4); // ftyp
  buf.set([0x69, 0x73, 0x6f, 0x6d], 8); // isom
  view.setUint32(20, 36, false);
  buf.set([0x6d, 0x6f, 0x6f, 0x76], 24); // moov
  view.setUint32(28, 28, false);
  buf.set([0x6d, 0x76, 0x68, 0x64], 32); // mvhd
  buf[36] = 0;
  view.setUint32(36 + 12, 1000, false);
  view.setUint32(36 + 16, durationMs, false);
  return buf;
}

function makeSafeHybridResponse(
  overrides: Record<string, unknown> = {},
): Record<string, unknown> {
  return {
    engine_version: "1.0",
    assessment: {
      engine_version: "1.0",
      assessment_type: "experimental_advisory",
      assessment_status: "completed",
      recommendation: "manual_review",
      review_route: "standard_review",
      routing_reason: "candidate_signals_agree",
      declared_category: "flood_report",
      context_candidate: "flood_report",
      criteria: {
        media_relevance: {
          status: "candidate_support",
          reason: "visual_signal_supports_text_candidate",
        },
        description_consistency: {
          status: "candidate_agreement",
          reason: "text_and_visual_candidates_align",
        },
        category_consistency: {
          status: "candidate_agreement",
          reason: "declared_category_matches_context",
        },
        policy_compliance: {
          status: "not_assessed",
          reason: "content_policy_moderation_not_implemented",
        },
        spam_duplicate: {
          status: "not_assessed",
          reason: "trusted_report_history_unavailable",
        },
        metadata_consistency: {
          status: "not_assessed",
          reason: "trusted_location_time_and_source_unverified",
        },
        uncertainty: {
          status: "review_required",
          reason: "model_scores_not_calibrated",
          reasons: [
            "model_scores_not_calibrated",
            "independent_multimodal_validation_unavailable",
            "real_world_conditions_not_verified",
          ],
        },
      },
      criteria_total: 7,
      criteria_not_assessed: 3,
      review_reasons: [
        "candidate_signals_agree",
        "content_policy_moderation_not_implemented",
        "trusted_report_history_unavailable",
        "trusted_location_time_and_source_unverified",
        "model_scores_not_calibrated",
      ],
      real_world_verification: false,
      overall_truth_score: null,
      severity_assessment: null,
      moderation_status: "pending_validation",
      requires_manual_review: true,
      officially_verified: false,
      automatic_publication: false,
      automatic_rejection: false,
      processing_seconds: 0.34,
      ...overrides,
    },
  };
}

interface HybridScenario {
  aiEnabled?: string;
  aiAutoPublish?: string;
  aiMode?: string;
  aiProvider?: string;
  hybridUrl?: string;
  hybridSecret?: string;
  isActiveAdmin?: boolean;
  reportRow?: Record<string, unknown> | null;
  mediaBytes?: Uint8Array | null;
  fixtureAllow?: boolean;
  claimResult?: Record<string, unknown>;
  recordResult?: Record<string, unknown>;
  fetchHandler?: (
    url: string | URL | Request,
    init?: RequestInit,
  ) => Promise<Response>;
  outboxBatch?: Array<Record<string, unknown>>;
}

function createHybridHarness(scenario: HybridScenario = {}) {
  let fetchCalls = 0;
  let lastClaimArgs: Record<string, unknown> | null = null;
  let lastRecordedArgs: Record<string, unknown> | null = null;
  let lastOutboxCompleteArgs: Record<string, unknown> | null = null;

  const envMap: Record<string, string | undefined> = {
    AI_MODERATION_ENABLED: scenario.aiEnabled ?? "true",
    AI_AUTO_PUBLISH_ENABLED: scenario.aiAutoPublish ?? "false",
    AI_MODERATION_MODE: scenario.aiMode ?? "advisory_only",
    AI_PROVIDER: scenario.aiProvider ?? "hybrid_v1",
    SUPABASE_URL: "https://mock.supabase.co",
    SUPABASE_ANON_KEY: "mock-anon",
    SUPABASE_SERVICE_ROLE_KEY: "mock-service-role",
    AI_OUTBOX_WORKER_SECRET: "mock-worker-secret",
    // Sengaja TIDAK mengisi GEMINI_API_KEY untuk membuktikan hybrid_v1 independen
    BLASTSAFE_AI_SERVER_URL: scenario.hybridUrl === undefined
      ? "http://127.0.0.1:8000"
      : scenario.hybridUrl,
    BLASTSAFE_AI_API_SECRET: scenario.hybridSecret === undefined
      ? TEST_HEX_SECRET
      : scenario.hybridSecret,
  };

  const defaultReport = {
    report_id: "rep_hybrid_01",
    author_id: "user-1",
    category: "potensi_banjir",
    description: "Air parit mulai meluap ke jalan dekat rumah warga",
    media_object_key: "user-1/rep_hybrid_01.jpg",
    is_video: false,
    publication_state: "pending_validation",
  };

  const deps = {
    envGet: (k: string) => envMap[k],
    createUserClient: () => ({
      auth: {
        getUser: async () => ({
          data: { user: { id: "admin-1" } },
          error: null,
        }),
      },
      rpc: async (fn: string) => {
        if (fn === "is_active_admin") {
          return { data: scenario.isActiveAdmin ?? true, error: null };
        }
        return { data: null, error: null };
      },
    }),
    createServiceClient: () => ({
      from: (table: string) => {
        if (table === "report_capture_metadata") {
          return {
            select: () => ({
              eq: () => ({
                maybeSingle: async () => ({
                  data: scenario.reportRow === undefined
                    ? defaultReport
                    : scenario.reportRow,
                  error: null,
                }),
              }),
            }),
          };
        }
        return {
          select: () => ({
            eq: () => ({
              maybeSingle: async () => ({
                data: {
                  decision: "NEEDS_REVIEW",
                  detected_category: "flood_report",
                  confidence: null,
                  analysis_reason: "Replay assessment Hybrid V1.",
                  status: "completed",
                },
                error: null,
              }),
            }),
          }),
        };
      },
      storage: {
        from: () => ({
          download: async () => {
            const bytes = scenario.mediaBytes === undefined
              ? makeValidJpegBytes()
              : scenario.mediaBytes;
            if (!bytes) return { data: null, error: new Error("not found") };
            return { data: new Blob([new Uint8Array(bytes)]), error: null };
          },
        }),
      },
      rpc: async (fn: string, args: Record<string, unknown>) => {
        if (fn === "ai_verify_fixture_allowlist") {
          return { data: scenario.fixtureAllow ?? true, error: null };
        }
        if (fn === "ai_claim_moderation_job") {
          lastClaimArgs = args;
          return {
            data: scenario.claimResult ?? {
              claim_status: "claimed",
              claim_token: "11111111-1111-1111-1111-111111111111",
            },
            error: null,
          };
        }
        if (fn === "consume_ai_moderation_quota") {
          return { data: "ok", error: null };
        }
        if (fn === "ai_claim_outbox_batch") {
          return { data: scenario.outboxBatch ?? [], error: null };
        }
        if (fn === "ai_complete_outbox_job") {
          lastOutboxCompleteArgs = args;
          return { data: true, error: null };
        }
        if (fn === "ai_record_recommendation") {
          lastRecordedArgs = args;
          return {
            data: scenario.recordResult ?? {
              save_status: "saved",
              auto_published: false,
              publication_state: "pending_admin",
              assessment: {
                decision: args.p_decision,
                detected_category: args.p_detected_category,
                confidence: args.p_confidence,
                analysis_reason: args.p_analysis_reason,
                model_version: args.p_model_version,
                policy_version: args.p_policy_version,
                status: args.p_status,
                recommendation_only: true,
              },
            },
            error: null,
          };
        }
        return { data: null, error: null };
      },
    }),
    fetchFn: async (url: string | URL | Request, init?: RequestInit) => {
      fetchCalls++;
      if (scenario.fetchHandler) {
        return await scenario.fetchHandler(url, init);
      }
      return new Response(JSON.stringify(makeSafeHybridResponse()), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    },
  };

  function makeReq(
    body: unknown = { report_id: "rep_hybrid_01" },
    auth = "Bearer admin-jwt",
  ) {
    return new Request("http://localhost/ai-moderate-report", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        ...(auth ? { Authorization: auth } : {}),
      },
      body: JSON.stringify(body),
    });
  }

  return {
    deps,
    makeReq,
    getFetchCalls: () => fetchCalls,
    getLastClaimArgs: () => lastClaimArgs,
    getLastRecordedArgs: () => lastRecordedArgs,
    getLastOutboxCompleteArgs: () => lastOutboxCompleteArgs,
  };
}

// --- 1. Category mapping tests ---

Deno.test("Category mapping maps all 6 Flutter categories to 4 Hybrid internal categories with honest caveats", () => {
  assertEquals(mapFlutterCategoryToHybridInternal("banjir").internalCategory, "flood_report");
  assertEquals(mapFlutterCategoryToHybridInternal("banjir").isManyToOne, false);

  const pot = mapFlutterCategoryToHybridInternal("potensi_banjir");
  assertEquals(pot.internalCategory, "flood_report");
  assertEquals(pot.isManyToOne, true);
  assertNotEquals(pot.semanticCaveat, null);

  assertEquals(mapFlutterCategoryToHybridInternal("hujan").internalCategory, "weather_report");

  const ext = mapFlutterCategoryToHybridInternal("cuaca_ekstrem");
  assertEquals(ext.internalCategory, "weather_report");
  assertEquals(ext.isManyToOne, true);
  assertNotEquals(ext.semanticCaveat, null);

  assertEquals(mapFlutterCategoryToHybridInternal("gangguan_jalan").internalCategory, "road_access");
  assertEquals(mapFlutterCategoryToHybridInternal("kondisi_pulih").internalCategory, "normal_or_recovery");
  assertEquals(mapFlutterCategoryToHybridInternal("unknown_cat").internalCategory, null);
});

// --- 2. Hex secret & HMAC signing tests ---

Deno.test("hexToBytes enforces valid hex >= 32 bytes and matches Python bytes.fromhex", () => {
  const bytes = hexToBytes(TEST_HEX_SECRET);
  assertNotEquals(bytes, null);
  assertEquals(bytes?.length, 32);
  assertEquals(bytes?.[0], 0x01);
  assertEquals(bytes?.[1], 0x23);

  assertEquals(hexToBytes("not-a-hex-string"), null);
  assertEquals(hexToBytes("abcd"), null); // < 32 bytes
  assertEquals(hexToBytes(TEST_HEX_SECRET.slice(0, 63)), null); // odd length
});

Deno.test("signHybridAiRequest computes exact 6-line canonical HMAC-SHA256 over raw multipart bytes", async () => {
  const mp = buildRawMultipartFormData({
    text: "air masuk rumah warga",
    mediaType: "image",
    mediaBytes: makeValidJpegBytes(),
    filename: "report.jpg",
    declaredCategory: "flood_report",
    boundary: "----BlastSafeTestBoundary1234",
  });

  const signed1 = await signHybridAiRequest({
    secretHex: TEST_HEX_SECRET,
    contentType: mp.contentType,
    bodyBytes: mp.bodyBytes,
    timestampSeconds: 1700000000,
    nonce: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  });
  const signed2 = await signHybridAiRequest({
    secretHex: TEST_HEX_SECRET,
    contentType: mp.contentType,
    bodyBytes: mp.bodyBytes,
  });

  assertEquals(signed1.headers["Content-Length"], String(mp.bodyBytes.byteLength));
  assertEquals(signed1.headers["Content-Type"], "multipart/form-data; boundary=----BlastSafeTestBoundary1234");
  assertEquals(/^[0-9a-f]{64}$/.test(signed1.bodySha256), true);
  assertEquals(/^[0-9a-f]{64}$/.test(signed1.signature), true);
  assertNotEquals(signed1.nonce, signed2.nonce);
});

// --- 3. Real local HTTP server test verifying Deno fetch wire headers & exact body hash ---

Deno.test("Real local HTTP server verifies Deno fetch sends exact Content-Length, no chunked TE, valid multipart & HMAC-SHA256", async () => {
  let verifiedOnWire = false;
  let receivedFields: Record<string, string> = {};
  let receivedFileSize = 0;
  let receivedFileName = "";

  const server = Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, async (req) => {
    const rawBytes = new Uint8Array(await req.arrayBuffer());
    const contentLength = req.headers.get("content-length");
    const transferEncoding = req.headers.get("transfer-encoding");
    const contentType = req.headers.get("content-type") ?? "";
    const ts = req.headers.get("x-blastsafe-timestamp") ?? "";
    const nonce = req.headers.get("x-blastsafe-nonce") ?? "";
    const bodyHash = req.headers.get("x-blastsafe-body-sha256") ?? "";
    const sig = req.headers.get("x-blastsafe-signature") ?? "";

    // Verifikasi ketat sama persis dengan blastsafe_api.py
    assertEquals(transferEncoding, null);
    assertEquals(contentLength, String(rawBytes.byteLength));
    assertEquals(contentType.toLowerCase().startsWith("multipart/form-data;"), true);

    const actualHashBuf = await crypto.subtle.digest("SHA-256", rawBytes);
    const actualHash = Array.from(new Uint8Array(actualHashBuf))
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");
    assertEquals(bodyHash, actualHash);

    const canonical = ["POST", "/v1/assess", ts, nonce, contentType, actualHash].join("\n");
    const secretBytes = hexToBytes(TEST_HEX_SECRET)!;
    const key = await crypto.subtle.importKey(
      "raw",
      new Uint8Array(secretBytes),
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const expectedSigBuf = await crypto.subtle.sign(
      "HMAC",
      key,
      new TextEncoder().encode(canonical),
    );
    const expectedSig = Array.from(new Uint8Array(expectedSigBuf))
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");
    assertEquals(sig, expectedSig);

    // Parse multipart ulang dari rawBytes
    const reconstructed = new Request("http://127.0.0.1/v1/assess", {
      method: "POST",
      headers: { "Content-Type": contentType },
      body: rawBytes,
    });
    const form = await reconstructed.formData();
    receivedFields = {
      text: String(form.get("text") ?? ""),
      media_type: String(form.get("media_type") ?? ""),
      declared_category: String(form.get("declared_category") ?? ""),
    };
    const file = form.get("media") as File;
    receivedFileSize = file.size;
    receivedFileName = file.name;
    verifiedOnWire = true;

    return new Response(JSON.stringify(makeSafeHybridResponse()), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  });

  try {
    const addr = server.addr as Deno.NetAddr;
    const adapter = new BlastSafeHybridAiAdapter({
      serverUrl: `http://127.0.0.1:${addr.port}`,
      apiSecretHex: TEST_HEX_SECRET,
    });
    const jpeg = makeValidJpegBytes();
    const res = await adapter.evaluate({
      category: "banjir",
      sanitizedDescription: "Genangan banjir di jalan raya",
      isVideo: false,
      mimeType: "image/jpeg",
      objectKey: "user-1/rep_live.jpg",
      mediaBytes: jpeg,
      timeoutMs: 5000,
    });

    assertEquals(verifiedOnWire, true);
    assertEquals(res.ok, true);
    assertEquals(receivedFields.text, "Genangan banjir di jalan raya");
    assertEquals(receivedFields.media_type, "image");
    assertEquals(receivedFields.declared_category, "flood_report");
    assertEquals(receivedFileName, "report.jpg");
    assertEquals(receivedFileSize, jpeg.byteLength);
  } finally {
    await server.shutdown();
  }
});

// --- 4. Valid image & video assessment through handleModerationRequest ---

Deno.test("Valid image assessment with hybrid_v1 stores 7 criteria, confidence=null, never auto-publishes even if flag=true", async () => {
  const h = createHybridHarness({ aiAutoPublish: "true" });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();

  assertEquals(resp.status, 200);
  assertEquals(body.auto_published, false);
  assertEquals(body.publication_state, "pending_admin");
  assertEquals(h.getFetchCalls(), 1);

  const claimArgs = h.getLastClaimArgs();
  assertEquals(claimArgs?.p_model_version, HYBRID_MODEL_VERSION);

  const recArgs = h.getLastRecordedArgs()!;
  assertEquals(recArgs.p_model_version, HYBRID_MODEL_VERSION);
  assertEquals(recArgs.p_policy_version, HYBRID_POLICY_VERSION);
  assertEquals(recArgs.p_decision, "NEEDS_REVIEW");
  assertEquals(recArgs.p_confidence, null);
  assertEquals(recArgs.p_auto_publish_eligible, false);
  assertEquals(recArgs.p_status, "completed");

  const tokenUsage = recArgs.p_token_usage as Record<string, unknown>;
  assertEquals(tokenUsage.provider, "hybrid_v1");
  const ha = tokenUsage.hybrid_assessment as Record<string, unknown>;
  assertEquals(ha.review_route, "standard_review");
  assertEquals(ha.routing_reason, "candidate_signals_agree");
  assertEquals(ha.original_category, "potensi_banjir");
  assertEquals(ha.declared_category, "flood_report");
  assertEquals(ha.criteria_total, 7);
  assertEquals(ha.criteria_not_assessed, 3);
  const criteria = ha.criteria as Record<string, Record<string, unknown>>;
  assertEquals(criteria.policy_compliance.status, "not_assessed");
  assertEquals(criteria.spam_duplicate.status, "not_assessed");
  assertEquals(criteria.metadata_consistency.status, "not_assessed");
  // Pastikan tidak ada secret bocor ke penyimpanan DB
  assertEquals(JSON.stringify(recArgs).includes(TEST_HEX_SECRET), false);
});

Deno.test("Valid video assessment with hybrid_v1 sends video multipart and transitions to pending_admin", async () => {
  let capturedMediaType = "";
  const h = createHybridHarness({
    reportRow: {
      report_id: "rep_vid_h1",
      author_id: "user-1",
      category: "cuaca_ekstrem",
      description: "Hujan angin kencang di depan jalan",
      media_object_key: "user-1/rep_vid_h1.mp4",
      is_video: true,
      publication_state: "pending_validation",
    },
    mediaBytes: makeValidMp4Bytes(10_000),
    fetchHandler: async (_url, init) => {
      const textBody = new TextDecoder().decode(init?.body as Uint8Array);
      if (textBody.includes('name="media_type"\r\n\r\nvideo')) {
        capturedMediaType = "video";
      }
      return new Response(
        JSON.stringify(
          makeSafeHybridResponse({
            declared_category: "weather_report",
            context_candidate: "weather_report",
            review_route: "evidence_review",
            routing_reason: "visual_evidence_requires_inspection",
          }),
        ),
        { status: 200, headers: { "Content-Type": "application/json" } },
      );
    },
  });

  const resp = await handleModerationRequest(
    h.makeReq({ report_id: "rep_vid_h1" }),
    h.deps,
  );
  const body = await resp.json();

  assertEquals(resp.status, 200);
  assertEquals(capturedMediaType, "video");
  assertEquals(body.publication_state, "pending_admin");
  const recArgs = h.getLastRecordedArgs()!;
  assertEquals(recArgs.p_confidence, null);
  assertEquals(recArgs.p_auto_publish_eligible, false);
  assertStringIncludes(
    String(recArgs.p_analysis_reason),
    "cuaca_ekstrem",
  );
});

// --- 5. Error, safety gate, invalid media, invalid provider, & outbox tests ---

Deno.test("Rejects unsafe AI response violating safety policy with UNSAFE_AI_RESPONSE and never auto-publishes", async () => {
  const unsafe = validateHybridAssessmentResponse(
    makeSafeHybridResponse({ automatic_publication: true }),
  );
  assertEquals(unsafe.ok, false);
  assertEquals(unsafe.errorCode, "UNSAFE_AI_RESPONSE");

  const h = createHybridHarness({
    fetchHandler: async () =>
      new Response(
        JSON.stringify(makeSafeHybridResponse({ officially_verified: true })),
        { status: 200, headers: { "Content-Type": "application/json" } },
      ),
  });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 200);
  assertEquals(body.fallback_manual, true);
  assertEquals(body.reason_code, "UNSAFE_AI_RESPONSE");
  assertEquals(h.getLastRecordedArgs()?.p_auto_publish_eligible, false);
});

Deno.test("Handles HTTP 401, 409 (single nonce retry), 422 (input_review), 429, 503, timeout, and server offline", async () => {
  // 401 Auth failed -> no retry
  const h401 = createHybridHarness({
    fetchHandler: async () => new Response('{"detail":"INVALID_SIGNATURE"}', { status: 401 }),
  });
  const r401 = await handleModerationRequest(h401.makeReq(), h401.deps);
  assertEquals((await r401.json()).reason_code, "HYBRID_AI_AUTH_FAILED");
  assertEquals(h401.getFetchCalls(), 1);

  // 409 Replay -> retries once with fresh nonce and succeeds
  let attempt409 = 0;
  const h409 = createHybridHarness({
    fetchHandler: async () => {
      attempt409++;
      if (attempt409 === 1) {
        return new Response('{"detail":"REPLAY_DETECTED"}', { status: 409 });
      }
      return new Response(JSON.stringify(makeSafeHybridResponse()), { status: 200 });
    },
  });
  const r409 = await handleModerationRequest(h409.makeReq(), h409.deps);
  const b409 = await r409.json();
  assertEquals(attempt409, 2);
  assertEquals(b409.fallback_manual, false);

  // 422 input_review -> saves 7 criteria with fallback_manual
  const h422 = createHybridHarness({
    fetchHandler: async () =>
      new Response(
        JSON.stringify(
          makeSafeHybridResponse({
            review_route: "input_review",
            routing_reason: "missing_or_invalid_report_input",
          }),
        ),
        { status: 422, headers: { "Content-Type": "application/json" } },
      ),
  });
  const r422 = await handleModerationRequest(h422.makeReq(), h422.deps);
  const b422 = await r422.json();
  assertEquals(b422.fallback_manual, true);
  assertEquals(b422.reason_code, "input_review");

  // 429 Busy -> fallback manual on direct call
  const h429 = createHybridHarness({
    fetchHandler: async () => new Response('{"detail":"ENGINE_BUSY"}', { status: 429 }),
  });
  const r429 = await handleModerationRequest(h429.makeReq(), h429.deps);
  assertEquals((await r429.json()).reason_code, "HYBRID_AI_BUSY_429");

  // 503 Server failure -> fallback manual on direct call
  const h503 = createHybridHarness({
    fetchHandler: async () => new Response('{"detail":"ENGINE_ERROR"}', { status: 503 }),
  });
  const r503 = await handleModerationRequest(h503.makeReq(), h503.deps);
  assertEquals((await r503.json()).reason_code, "HYBRID_AI_HTTP_503");

  // Timeout (AbortError) -> status=timeout
  const hTimeout = createHybridHarness({
    fetchHandler: async () => {
      throw new DOMException("Timed out", "AbortError");
    },
  });
  const rTimeout = await handleModerationRequest(hTimeout.makeReq(), hTimeout.deps);
  assertEquals((await rTimeout.json()).reason_code, "HYBRID_AI_TIMEOUT");
  assertEquals(hTimeout.getLastRecordedArgs()?.p_status, "timeout");

  // Server offline (network error) -> HYBRID_AI_SERVER_OFFLINE
  const hOffline = createHybridHarness({
    fetchHandler: async () => {
      throw new TypeError("error sending request: connection refused");
    },
  });
  const rOffline = await handleModerationRequest(hOffline.makeReq(), hOffline.deps);
  assertEquals((await rOffline.json()).reason_code, "HYBRID_AI_SERVER_OFFLINE");
});

Deno.test("Invalid provider, incomplete config, and invalid media fall back cleanly with zero AI calls", async () => {
  const hBadProv = createHybridHarness({ aiProvider: "unknown_v99" });
  const r1 = await handleModerationRequest(hBadProv.makeReq(), hBadProv.deps);
  assertEquals((await r1.json()).reason_code, "INVALID_AI_PROVIDER");
  assertEquals(hBadProv.getFetchCalls(), 0);

  const hBadSec = createHybridHarness({ hybridSecret: "short-invalid-secret" });
  const r2 = await handleModerationRequest(hBadSec.makeReq(), hBadSec.deps);
  assertEquals((await r2.json()).reason_code, "HYBRID_AI_NOT_CONFIGURED");
  assertEquals(hBadSec.getFetchCalls(), 0);

  // Oversized image (> 4 MB)
  const over4Mb = new Uint8Array(4 * 1024 * 1024 + 16);
  over4Mb.set(makeValidJpegBytes(), 0);
  const hBigImg = createHybridHarness({ mediaBytes: over4Mb });
  const r3 = await handleModerationRequest(hBigImg.makeReq(), hBigImg.deps);
  assertEquals((await r3.json()).reason_code, "MEDIA_TOO_LARGE_FOR_AI");
  assertEquals(hBigImg.getFetchCalls(), 0);

  // Arbitrary media_url in body forbidden
  const hUrl = createHybridHarness();
  const r4 = await handleModerationRequest(
    hUrl.makeReq({ report_id: "rep_hybrid_01", media_url: "https://evil.example/a.jpg" }),
    hUrl.deps,
  );
  assertEquals(r4.status, 400);
  assertEquals(hUrl.getFetchCalls(), 0);
});

Deno.test("Outbox worker schedules retry on transient 429/offline (<3 attempts) and persists fallback on attempt 3", async () => {
  const rawBody = JSON.stringify({ action: "process_outbox" });
  const ts = String(Math.floor(Date.now() / 1000));
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode("mock-worker-secret"),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sigBuf = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${ts}.${rawBody}`));
  const sigHex = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");

  const makeWorkerReq = () =>
    new Request("https://mock.supabase.co/functions/v1/ai-moderate-report", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer mock-anon",
        "x-worker-timestamp": ts,
        "x-worker-signature": sigHex,
      },
      body: rawBody,
    });

  // Attempt 1 with 429 -> retry_scheduled without moving report prematurely to pending_admin
  const hRetry = createHybridHarness({
    outboxBatch: [{ report_id: "rep_hybrid_01", worker_token: "22222222-2222-2222-2222-222222222222", attempts: 1 }],
    fetchHandler: async () => new Response('{"detail":"ENGINE_BUSY"}', { status: 429 }),
  });
  const rRetry = await handleModerationRequest(makeWorkerReq(), hRetry.deps);
  const bRetry = await rRetry.json();
  assertEquals(rRetry.status, 200);
  assertEquals(bRetry.processed[0].outbox_status, "retry_scheduled");
  assertEquals(hRetry.getLastOutboxCompleteArgs()?.p_status, "retry_scheduled");
  assertEquals(hRetry.getLastRecordedArgs(), null);

  // Attempt 3 with 429 -> persists fallback_manual/error record
  const hFinal = createHybridHarness({
    outboxBatch: [{ report_id: "rep_hybrid_01", worker_token: "33333333-3333-3333-3333-333333333333", attempts: 3 }],
    fetchHandler: async () => new Response('{"detail":"ENGINE_BUSY"}', { status: 429 }),
  });
  const rFinal = await handleModerationRequest(makeWorkerReq(), hFinal.deps);
  assertEquals(rFinal.status, 200);
  assertNotEquals(hFinal.getLastRecordedArgs(), null);
  assertEquals(hFinal.getLastRecordedArgs()?.p_auto_publish_eligible, false);
});

Deno.test("Fase 6 Vercel Hobby limits: HTTPS URL, 4 MiB video/image cap, 4.4MB multipart guard, and 30s video duration", async () => {
  // 1. HTTPS Vercel URL normalization
  assertEquals(
    normalizeHybridServerUrl("https://blastsafe-ai-engine.vercel.app/"),
    "https://blastsafe-ai-engine.vercel.app",
  );
  assertEquals(HYBRID_MAX_IMAGE_BYTES, 4 * 1024 * 1024);
  assertEquals(HYBRID_MAX_VIDEO_BYTES, 4 * 1024 * 1024);
  assertEquals(HYBRID_MAX_MULTIPART_BYTES, 4_400_000);
  assertEquals(HYBRID_MAX_VIDEO_SECONDS, 30);

  // 2. Video > 4 MiB rejected pre-AI with fallback_manual and provider=hybrid_v1 metadata
  const over4MbVid = new Uint8Array(4 * 1024 * 1024 + 64);
  over4MbVid.set(makeValidMp4Bytes(10_000), 0);
  const hBigVid = createHybridHarness({
    hybridUrl: "https://blastsafe-ai-engine.vercel.app",
    reportRow: {
      report_id: "rep_hybrid_vid_big",
      author_id: "user-1",
      category: "banjir",
      description: "Video banjir melebihi 4 MiB",
      media_object_key: "user-1/rep_hybrid_vid_big.mp4",
      is_video: true,
      publication_state: "pending_validation",
    },
    mediaBytes: over4MbVid,
  });
  const rBigVid = await handleModerationRequest(
    hBigVid.makeReq({ report_id: "rep_hybrid_vid_big" }),
    hBigVid.deps,
  );
  const bBigVid = await rBigVid.json();
  assertEquals(rBigVid.status, 200);
  assertEquals(bBigVid.reason_code, "MEDIA_TOO_LARGE_FOR_AI");
  assertEquals(bBigVid.fallback_manual, true);
  assertEquals(hBigVid.getFetchCalls(), 0);
  assertEquals(
    (hBigVid.getLastRecordedArgs()?.p_token_usage as Record<string, unknown>)?.provider,
    "hybrid_v1",
  );

  // 3. Video 25s (<= 30s) accepted by hybrid_v1
  const vid25s = makeValidMp4Bytes(25_000);
  const hVid25 = createHybridHarness({
    hybridUrl: "https://blastsafe-ai-engine.vercel.app",
    reportRow: {
      report_id: "rep_hybrid_vid_25s",
      author_id: "user-1",
      category: "hujan",
      description: "Video hujan 25 detik",
      media_object_key: "user-1/rep_hybrid_vid_25s.mp4",
      is_video: true,
      publication_state: "pending_validation",
    },
    mediaBytes: vid25s,
  });
  const rVid25 = await handleModerationRequest(
    hVid25.makeReq({ report_id: "rep_hybrid_vid_25s" }),
    hVid25.deps,
  );
  assertEquals(rVid25.status, 200);
  assertEquals(hVid25.getFetchCalls(), 1);
  assertEquals(hVid25.getLastRecordedArgs()?.p_auto_publish_eligible, false);

  // 4. Video 31s (> 30s) rejected pre-AI with VIDEO_DURATION_EXCEEDED
  const vid31s = makeValidMp4Bytes(31_000);
  const hVid31 = createHybridHarness({
    hybridUrl: "https://blastsafe-ai-engine.vercel.app",
    reportRow: {
      report_id: "rep_hybrid_vid_31s",
      author_id: "user-1",
      category: "hujan",
      description: "Video hujan 31 detik",
      media_object_key: "user-1/rep_hybrid_vid_31s.mp4",
      is_video: true,
      publication_state: "pending_validation",
    },
    mediaBytes: vid31s,
  });
  const rVid31 = await handleModerationRequest(
    hVid31.makeReq({ report_id: "rep_hybrid_vid_31s" }),
    hVid31.deps,
  );
  const bVid31 = await rVid31.json();
  assertEquals(rVid31.status, 200);
  assertEquals(bVid31.reason_code, "VIDEO_DURATION_EXCEEDED");
  assertEquals(bVid31.fallback_manual, true);
  assertEquals(hVid31.getFetchCalls(), 0);

  // 5. Adapter multipart body check: 4 MiB image + max 2000-char text stays safely <= 4.400.000 bytes
  const maxImg = new Uint8Array(HYBRID_MAX_IMAGE_BYTES);
  maxImg.set(makeValidJpegBytes(), 0);
  const mp = buildRawMultipartFormData({
    text: "a".repeat(2000),
    mediaType: "image",
    mediaBytes: maxImg,
    filename: "report.jpg",
    declaredCategory: "flood_report",
  });
  assertEquals(mp.contentLength <= HYBRID_MAX_MULTIPART_BYTES, true);
});

Deno.test("Fase 8D Opsi A: fixture_only fail-closed isolation (zero DB/job/quota mutation for non-allowlisted reports)", async () => {
  // 1. Non-allowlist valid media (manual admin) -> HTTP 403 FIXTURE_ALLOWLIST_REQUIRED, zero DB/job/fetch
  const hNonAllow = createHybridHarness({
    aiMode: "fixture_only",
    fixtureAllow: false,
  });
  const r1 = await handleModerationRequest(hNonAllow.makeReq(), hNonAllow.deps);
  const b1 = await r1.json();
  assertEquals(r1.status, 403);
  assertEquals(b1.ok, false);
  assertEquals(b1.code, "FIXTURE_ALLOWLIST_REQUIRED");
  assertEquals(hNonAllow.getLastRecordedArgs(), null);
  assertEquals(hNonAllow.getLastClaimArgs(), null);
  assertEquals(hNonAllow.getFetchCalls(), 0);

  // 2. Non-allowlist oversized media (> 4 MiB) in fixture_only -> HTTP 403 FIXTURE_ALLOWLIST_REQUIRED (NOT MEDIA_TOO_LARGE_FOR_AI, zero mutation)
  const bigBytes = new Uint8Array(HYBRID_MAX_IMAGE_BYTES + 1024);
  bigBytes.set(makeValidJpegBytes(), 0);
  const hBigNonAllow = createHybridHarness({
    aiMode: "fixture_only",
    fixtureAllow: false,
    mediaBytes: bigBytes,
  });
  const r2 = await handleModerationRequest(hBigNonAllow.makeReq(), hBigNonAllow.deps);
  const b2 = await r2.json();
  assertEquals(r2.status, 403);
  assertEquals(b2.code, "FIXTURE_ALLOWLIST_REQUIRED");
  assertEquals(hBigNonAllow.getLastRecordedArgs(), null);
  assertEquals(hBigNonAllow.getFetchCalls(), 0);

  // 3. Allowlisted oversized synthetic media (> 4 MiB) in fixture_only -> records MEDIA_TOO_LARGE_FOR_AI without loosening 4 MiB limit
  const hBigAllow = createHybridHarness({
    aiMode: "fixture_only",
    fixtureAllow: true,
    mediaBytes: bigBytes,
  });
  const r3 = await handleModerationRequest(hBigAllow.makeReq(), hBigAllow.deps);
  const b3 = await r3.json();
  assertEquals(r3.status, 200);
  assertEquals(b3.reason_code, "MEDIA_TOO_LARGE_FOR_AI");
  assertEquals(b3.fallback_manual, true);
  assertEquals(hBigAllow.getFetchCalls(), 0);

  // 4. Non-allowlist invalid media magic bytes & unsupported extension in fixture_only -> HTTP 403, zero DB mutation
  const hInvalidMedia = createHybridHarness({
    aiMode: "fixture_only",
    fixtureAllow: false,
    reportRow: {
      report_id: "rep_invalid_non_allow",
      author_id: "user-1",
      category: "banjir",
      description: "Laporan warga asli dengan ekstensi tidak didukung",
      media_object_key: "user-1/rep_invalid_non_allow.bmp",
      is_video: false,
      publication_state: "pending_validation",
    },
    mediaBytes: new Uint8Array([0x42, 0x4D, 0x00, 0x00]),
  });
  const r4 = await handleModerationRequest(
    hInvalidMedia.makeReq({ report_id: "rep_invalid_non_allow" }),
    hInvalidMedia.deps,
  );
  const b4 = await r4.json();
  assertEquals(r4.status, 403);
  assertEquals(b4.code, "FIXTURE_ALLOWLIST_REQUIRED");
  assertEquals(hInvalidMedia.getLastRecordedArgs(), null);
  assertEquals(hInvalidMedia.getFetchCalls(), 0);

  // 5. Allowlist RPC error -> fail-closed HTTP 403, zero DB mutation
  const hRpcErr = createHybridHarness({ aiMode: "fixture_only" });
  const origServiceClient = hRpcErr.deps.createServiceClient!;
  hRpcErr.deps.createServiceClient = () => {
    const sc = origServiceClient();
    const origRpc = sc.rpc;
    sc.rpc = (async (fn: string, args: Record<string, unknown>) => {
      if (fn === "ai_verify_fixture_allowlist") {
        return { data: null, error: { message: "rpc_unavailable" } };
      }
      return await origRpc(fn, args);
    }) as unknown as typeof sc.rpc;
    return sc;
  };
  const r5 = await handleModerationRequest(hRpcErr.makeReq(), hRpcErr.deps);
  const b5 = await r5.json();
  assertEquals(r5.status, 403);
  assertEquals(b5.code, "FIXTURE_ALLOWLIST_REQUIRED");
  assertEquals(hRpcErr.getLastRecordedArgs(), null);
  assertEquals(hRpcErr.getFetchCalls(), 0);

  // 6. Worker process_outbox path with non-allowlisted report -> HTTP 403 per-item, zero assessment/job/fetch mutation
  const hWorker = createHybridHarness({
    aiMode: "fixture_only",
    fixtureAllow: false,
  });
  const origScWorker = hWorker.deps.createServiceClient!;
  hWorker.deps.createServiceClient = () => {
    const sc = origScWorker();
    const origRpc = sc.rpc;
    sc.rpc = (async (fn: string, args: Record<string, unknown>) => {
      if (fn === "ai_claim_outbox_batch") {
        return {
          data: [{ report_id: "rep_hybrid_01", worker_token: "tok-w1", attempts: 1 }],
          error: null,
        };
      }
      if (fn === "ai_complete_outbox_job") {
        return { data: true, error: null };
      }
      return await origRpc(fn, args);
    }) as unknown as typeof sc.rpc;
    return sc;
  };
  const workerBody = JSON.stringify({ action: "process_outbox" });
  const ts = String(Math.floor(Date.now() / 1000));
  const hmacKey = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode("mock-worker-secret"),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sigBuf = await crypto.subtle.sign(
    "HMAC",
    hmacKey,
    new TextEncoder().encode(`${ts}.${workerBody}`),
  );
  const sigHex = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
  const workerReq = new Request("https://mock.supabase.co/functions/v1/ai-moderate-report", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Authorization": "Bearer mock-anon",
      "x-worker-timestamp": ts,
      "x-worker-signature": sigHex,
    },
    body: workerBody,
  });
  const r6 = await handleModerationRequest(workerReq, hWorker.deps);
  const b6 = await r6.json();
  assertEquals(r6.status, 200);
  assertEquals(b6.claimed, 1);
  assertEquals(b6.processed[0].http_status, 403);
  assertEquals(hWorker.getLastRecordedArgs(), null);
  assertEquals(hWorker.getLastClaimArgs(), null);
  assertEquals(hWorker.getFetchCalls(), 0);
});
