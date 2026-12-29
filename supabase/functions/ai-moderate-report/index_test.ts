// supabase/functions/ai-moderate-report/index_test.ts
// Pengujian unit & handler HTTP Deno untuk Edge Function ai-moderate-report (Fase 11B.2).
// Seluruh dependensi eksternal di-mock; 0 panggilan eksternal nyata ke Gemini/Supabase.

import {
  assertEquals,
  assertNotEquals,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  detectMimeType,
  estimateInputTokens,
  extractMp4DurationSeconds,
  handleModerationRequest,
  isCanonicalMediaObjectKey,
  sanitizeDescriptionForAi,
  validateGeminiJson,
  validateImageMagicBytes,
  validateMp4Container,
} from "./index.ts";

function makeValidJpegBytes(): Uint8Array {
  const b = new Uint8Array(32);
  b[0] = 0xff;
  b[1] = 0xd8;
  b[2] = 0xff;
  b[3] = 0xe0;
  return b;
}

function makeValidMp4Bytes(durationMs: number): Uint8Array {
  // ftyp (20 bytes) + moov (36 bytes: 8-byte header + 28-byte mvhd v0) = 56 bytes
  const buf = new Uint8Array(56);
  const view = new DataView(buf.buffer);
  // Box 1: ftyp (size 20)
  view.setUint32(0, 20, false);
  buf.set([0x66, 0x74, 0x79, 0x70], 4); // "ftyp"
  buf.set([0x69, 0x73, 0x6f, 0x6d], 8); // "isom"
  // Box 2: moov (size 36)
  view.setUint32(20, 36, false);
  buf.set([0x6d, 0x6f, 0x6f, 0x76], 24); // "moov"
  // Child: mvhd (size 28, header 8 + 20 bytes)
  view.setUint32(28, 28, false);
  buf.set([0x6d, 0x76, 0x68, 0x64], 32); // "mvhd"
  buf[36] = 0; // version 0
  view.setUint32(36 + 12, 1000, false); // timescale = 1000
  view.setUint32(36 + 16, durationMs, false); // duration
  return buf;
}

interface MockScenario {
  aiEnabled?: string;
  aiAutoPublish?: string;
  aiMode?: string;
  geminiKey?: string;
  authUser?: { id: string } | null;
  authError?: boolean;
  isActiveAdmin?: boolean;
  reportRow?: Record<string, unknown> | null;
  mediaBytes?: Uint8Array | null;
  fixtureAllow?: boolean;
  claimResult?: Record<string, unknown>;
  quotaStatus?: string;
  recordResult?: Record<string, unknown> | null;
  recordError?: boolean;
  geminiHandler?: () => Promise<Response>;
}

function createHarness(scenario: MockScenario) {
  let geminiCalls = 0;
  let lastRecordedArgs: Record<string, unknown> | null = null;

  const envMap: Record<string, string | undefined> = {
    AI_MODERATION_ENABLED: scenario.aiEnabled ?? "true",
    AI_AUTO_PUBLISH_ENABLED: scenario.aiAutoPublish ?? "false",
    AI_MODERATION_MODE: scenario.aiMode ?? "fixture_only",
    SUPABASE_URL: "https://mock.supabase.co",
    SUPABASE_ANON_KEY: "mock-anon",
    SUPABASE_SERVICE_ROLE_KEY: "mock-service-role",
    AI_OUTBOX_WORKER_SECRET: "mock-worker-secret",
    GEMINI_API_KEY: scenario.geminiKey ?? "mock-gemini-key",
  };

  const defaultReport = {
    report_id: "rep_fixture_01",
    author_id: "user-1",
    category: "banjir",
    description: "Banjir di Sukabumi",
    media_object_key: "user-1/rep_fixture_01.jpg",
    is_video: false,
    publication_state: "pending_validation",
  };

  const deps = {
    envGet: (k: string) => envMap[k],
    createUserClient: () => ({
      auth: {
        getUser: async () => ({
          data: { user: scenario.authError ? null : (scenario.authUser ?? { id: "admin-1" }) },
          error: scenario.authError ? new Error("bad jwt") : null,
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
                  data: scenario.reportRow === undefined ? defaultReport : scenario.reportRow,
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
                  decision: "RELEVANT",
                  detected_category: "banjir",
                  confidence: 0.91,
                  analysis_reason: "Replay assessment dari DB.",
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
          return {
            data: scenario.claimResult ?? {
              claim_status: "claimed",
              claim_token: "11111111-1111-1111-1111-111111111111",
            },
            error: null,
          };
        }
        if (fn === "consume_ai_moderation_quota") {
          return { data: scenario.quotaStatus ?? "ok", error: null };
        }
        if (fn === "ai_record_token_usage") {
          return { data: null, error: null };
        }
        if (fn === "ai_record_recommendation") {
          lastRecordedArgs = args;
          if (scenario.recordError) {
            return { data: null, error: new Error("db write failed") };
          }
          return {
            data: scenario.recordResult ?? {
              save_status: "saved",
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
    fetchFn: async (_url: string | URL | Request, _init?: RequestInit) => {
      geminiCalls++;
      if (scenario.geminiHandler) {
        return await scenario.geminiHandler();
      }
      return new Response(
        JSON.stringify({
          candidates: [
            {
              content: {
                parts: [
                  {
                    text: JSON.stringify({
                      decision: "RELEVANT",
                      detected_category: "banjir",
                      confidence: 0.92,
                      analysis_reason: "Genangan air sesuai kategori banjir.",
                    }),
                  },
                ],
              },
            },
          ],
          usageMetadata: { promptTokenCount: 900, candidatesTokenCount: 45 },
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      );
    },
  };

  function makeReq(body: unknown = { report_id: "rep_fixture_01" }, auth = "Bearer valid-jwt") {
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
    getGeminiCalls: () => geminiCalls,
    getLastRecordedArgs: () => lastRecordedArgs,
  };
}

// --- Unit helper tests ---

Deno.test("sanitizeDescriptionForAi strips email, phone, and URL", () => {
  const res = sanitizeDescriptionForAi(
    "Hubungi admin@example.com atau 081234567890 di https://evil.test",
  );
  assertEquals(res.includes("admin@example.com"), false);
  assertEquals(res.includes("081234567890"), false);
  assertEquals(res.includes("https://evil.test"), false);
});

Deno.test("validateGeminiJson enforces schema & downgrades low confidence to NEEDS_REVIEW", () => {
  const valid = validateGeminiJson({
    decision: "RELEVANT",
    detected_category: "banjir",
    confidence: 0.45,
    analysis_reason: "Foto agak buram",
  });
  assertNotEquals(valid, null);
  assertEquals(valid?.decision, "NEEDS_REVIEW");

  const invalid = validateGeminiJson({
    decision: "AUTO_PUBLISH",
    detected_category: "banjir",
    confidence: 0.9,
    analysis_reason: "Invalid enum",
  });
  assertEquals(invalid, null);
});

Deno.test("validateMp4Container & extractMp4DurationSeconds enforce ftyp + moov/mvhd + positive duration", () => {
  const validMp4 = makeValidMp4Bytes(12500);
  assertEquals(extractMp4DurationSeconds(validMp4), 12.5);

  const corruptNoFtyp = makeValidMp4Bytes(5000);
  corruptNoFtyp[4] = 0x78; // "xtyp"
  assertEquals(validateMp4Container(corruptNoFtyp).valid, false);
  assertEquals(extractMp4DurationSeconds(corruptNoFtyp), null);

  const zeroDuration = makeValidMp4Bytes(0);
  assertEquals(validateMp4Container(zeroDuration).valid, false);
});

Deno.test("validateImageMagicBytes & isCanonicalMediaObjectKey enforce strict media checks", () => {
  assertEquals(validateImageMagicBytes(makeValidJpegBytes(), "image/jpeg"), true);
  assertEquals(validateImageMagicBytes(makeValidJpegBytes(), "image/png"), false);
  assertEquals(detectMimeType("a/b.mp4", true), "video/mp4");
  assertEquals(detectMimeType("a/b.jpg", true), null);

  assertEquals(isCanonicalMediaObjectKey("user-1/rep_1.jpg", "user-1", "rep_1"), true);
  assertEquals(isCanonicalMediaObjectKey("user-1/rep_10.jpg", "user-1", "rep_1"), false);
  assertEquals(isCanonicalMediaObjectKey("user-2/rep_1.jpg", "user-1", "rep_1"), false);
});

Deno.test("estimateInputTokens produces conservative positive integer", () => {
  const imgTokens = estimateInputTokens({
    descriptionLength: 100,
    isVideo: false,
    mediaByteLength: 400_000,
  });
  const vidTokens = estimateInputTokens({
    descriptionLength: 100,
    isVideo: true,
    videoDurationSeconds: 10,
    mediaByteLength: 2_000_000,
  });
  assertEquals(imgTokens > 1200, true);
  assertEquals(vidTokens > 3500, true);
});

// --- Handler & Security Guard Tests ---

Deno.test("Flag disabled skips with 200 and zero Gemini calls", async () => {
  const h = createHarness({ aiEnabled: "false" });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 200);
  assertEquals(body.skipped, true);
  assertEquals(body.reason_code, "AI_MODERATION_DISABLED");
  assertEquals(h.getGeminiCalls(), 0);
});

Deno.test("Fail-closed rejects invalid modes (production, typo_mode) with 403 and zero Gemini calls", async () => {
  for (const mode of ["production", "typo_mode", ""]) {
    const h = createHarness({ aiMode: mode });
    const resp = await handleModerationRequest(h.makeReq(), h.deps);
    const body = await resp.json();
    assertEquals(resp.status, 403);
    assertEquals(body.code, "INVALID_AI_MODERATION_MODE");
    assertEquals(h.getGeminiCalls(), 0);
  }
});

Deno.test("Rejects missing/invalid JWT and non-admin / blocked accounts with zero Gemini calls", async () => {
  const noAuth = createHarness({});
  const r1 = await handleModerationRequest(noAuth.makeReq({ report_id: "rep_fixture_01" }, ""), noAuth.deps);
  assertEquals(r1.status, 401);
  assertEquals(noAuth.getGeminiCalls(), 0);

  const badJwt = createHarness({ authError: true });
  const r2 = await handleModerationRequest(badJwt.makeReq(), badJwt.deps);
  assertEquals(r2.status, 401);
  assertEquals(badJwt.getGeminiCalls(), 0);

  const nonAdmin = createHarness({ isActiveAdmin: false });
  const r3 = await handleModerationRequest(nonAdmin.makeReq(), nonAdmin.deps);
  assertEquals(r3.status, 403);
  assertEquals(nonAdmin.getGeminiCalls(), 0);
});

Deno.test("Rejects non-allowlisted fixture with HTTP 403 and zero DB/Gemini mutations", async () => {
  const h = createHarness({ fixtureAllow: false });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 403);
  assertEquals(body.ok, false);
  assertEquals(body.code, "FIXTURE_ALLOWLIST_REQUIRED");
  assertEquals(h.getGeminiCalls(), 0);
  assertEquals(h.getLastRecordedArgs(), null);
});

Deno.test("Valid fixture calls Gemini once and stays pending_admin (recommendation_only)", async () => {
  const h = createHarness({ fixtureAllow: true });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 200);
  assertEquals(body.mode, "recommendation_only");
  assertEquals(body.publication_state, "pending_admin");
  assertEquals(body.assessment.decision, "RELEVANT");
  assertEquals(h.getGeminiCalls(), 1);
});

Deno.test("Gemini HTTP 429 does NOT retry and falls back to pending_admin", async () => {
  const h = createHarness({
    geminiHandler: async () => new Response("rate limit", { status: 429 }),
  });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 200);
  assertEquals(body.fallback_manual, true);
  assertEquals(body.reason_code, "GEMINI_HTTP_429");
  assertEquals(h.getGeminiCalls(), 1);
});

Deno.test("Gemini timeout (AbortError) falls back cleanly without auto-publish", async () => {
  const h = createHarness({
    geminiHandler: async () => {
      throw new DOMException("Timed out", "AbortError");
    },
  });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 200);
  assertEquals(body.fallback_manual, true);
  assertEquals(body.reason_code, "GEMINI_TIMEOUT");
  assertEquals(body.publication_state, "pending_admin");
});

Deno.test("Gemini invalid JSON falls back to NEEDS_REVIEW", async () => {
  const h = createHarness({
    geminiHandler: async () =>
      new Response(
        JSON.stringify({
          candidates: [{ content: { parts: [{ text: "{not-json" }] } }],
        }),
        { status: 200 },
      ),
  });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 200);
  assertEquals(body.reason_code, "INVALID_JSON_FROM_GEMINI");
  assertEquals(body.assessment.decision, "NEEDS_REVIEW");
});

Deno.test("DB persistence failure returns HTTP 500 instead of fake 200", async () => {
  const h = createHarness({ recordError: true });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 500);
  assertEquals(body.code, "DB_PERSISTENCE_FAILED");
});

Deno.test("Duplicate in-flight job claim returns 202 with zero Gemini calls", async () => {
  const h = createHarness({
    claimResult: { claim_status: "already_claimed", claim_token: null },
  });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 202);
  assertEquals(body.in_progress, true);
  assertEquals(h.getGeminiCalls(), 0);
});

Deno.test("Stale fencing token returns 409 and null assessment", async () => {
  const h = createHarness({
    recordResult: {
      save_status: "stale_claim",
      publication_state: "pending_validation",
      assessment: null,
    },
  });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 409);
  assertEquals(body.code, "STALE_MODERATION_CLAIM");
  assertEquals(body.assessment, null);
});

Deno.test("Finalized report returns skipped with assessment=null (never fabricates assessment)", async () => {
  const h = createHarness({
    recordResult: {
      save_status: "finalized",
      publication_state: "rejected",
      assessment: null,
    },
  });
  const resp = await handleModerationRequest(h.makeReq(), h.deps);
  const body = await resp.json();
  assertEquals(resp.status, 200);
  assertEquals(body.skipped, true);
  assertEquals(body.code, "REPORT_ALREADY_FINALIZED");
  assertEquals(body.publication_state, "rejected");
  assertEquals(body.assessment, null);
});

Deno.test("Corrupt MP4 or mismatched image magic bytes fall back without calling Gemini", async () => {
  const badJpg = createHarness({ mediaBytes: new Uint8Array([0x00, 0x01, 0x02, 0x03, 0, 0, 0, 0, 0, 0, 0, 0]) });
  const r1 = await handleModerationRequest(badJpg.makeReq(), badJpg.deps);
  const b1 = await r1.json();
  assertEquals(r1.status, 200);
  assertEquals(b1.reason_code, "INVALID_MEDIA_MAGIC_BYTES");
  assertEquals(badJpg.getGeminiCalls(), 0);

  const over15sMp4 = createHarness({
    reportRow: {
      report_id: "rep_vid_01",
      author_id: "user-1",
      category: "banjir",
      description: "Video banjir",
      media_object_key: "user-1/rep_vid_01.mp4",
      is_video: true,
      publication_state: "pending_validation",
    },
    mediaBytes: makeValidMp4Bytes(18_000),
  });
  const r2 = await handleModerationRequest(over15sMp4.makeReq({ report_id: "rep_vid_01" }), over15sMp4.deps);
  const b2 = await r2.json();
  assertEquals(r2.status, 200);
  assertEquals(b2.fallback_manual, true);
  assertEquals(over15sMp4.getGeminiCalls(), 0);
});

Deno.test("AI_AUTO_PUBLISH_ENABLED=true sets p_auto_publish_eligible=true only for RELEVANT >= 0.85 matching category", async () => {
  const hEnabled = createHarness({
    aiAutoPublish: "true",
    fixtureAllow: true,
    recordResult: {
      save_status: "saved",
      auto_published: true,
      publication_state: "published",
      assessment: { decision: "RELEVANT", confidence: 0.92, status: "completed" },
    },
  });
  const rOk = await handleModerationRequest(hEnabled.makeReq(), hEnabled.deps);
  const bOk = await rOk.json();
  assertEquals(rOk.status, 200);
  assertEquals(bOk.auto_published, true);
  assertEquals(hEnabled.getLastRecordedArgs()?.p_auto_publish_eligible, true);

  const hDisabled = createHarness({
    aiAutoPublish: "false",
    fixtureAllow: true,
  });
  const rOff = await handleModerationRequest(hDisabled.makeReq(), hDisabled.deps);
  const bOff = await rOff.json();
  assertEquals(rOff.status, 200);
  assertEquals(bOff.auto_published, false);
  assertEquals(hDisabled.getLastRecordedArgs()?.p_auto_publish_eligible, false);
});

Deno.test("process_outbox requires valid timestamped worker HMAC and executes pluggable AiProviderAdapter", async () => {
  let outboxCompleted = false;
  const h = createHarness({ aiAutoPublish: "true" });
  const baseServiceClient = h.deps.createServiceClient;
  const depsWithOutbox = {
    ...h.deps,
    createServiceClient: (_url: string, _key: string) => {
      const client = baseServiceClient();
      const origRpc = client.rpc;
      return {
        ...client,
        rpc: async (fn: string, args: Record<string, unknown>) => {
          if (fn === "ai_claim_outbox_batch") {
            return {
              data: [{ report_id: "rep_fixture_01", worker_token: "22222222-2222-2222-2222-222222222222", attempts: 1 }],
              error: null,
            };
          }
          if (fn === "ai_complete_outbox_job") {
            outboxCompleted = args.p_status === "completed";
            return { data: true, error: null };
          }
          return await origRpc(fn, args);
        },
      };
    },
    providerAdapter: {
      modelVersion: "blastsafe-local-test",
      evaluate: async () => ({
        ok: true,
        parsed: {
          decision: "RELEVANT" as const,
          detected_category: "banjir",
          confidence: 0.94,
          analysis_reason: "Evaluasi adapter lokal berhasil.",
        },
        tokenUsage: { promptTokenCount: 100, candidatesTokenCount: 20 },
      }),
    },
  };

  // Non-worker caller rejected
  const nonSvc = createHarness({ isActiveAdmin: false });
  const r403 = await handleModerationRequest(
    nonSvc.makeReq({ action: "process_outbox" }, "Bearer user-jwt"),
    nonSvc.deps,
  );
  assertEquals(r403.status, 403);

  // Even service_role Bearer without valid worker HMAC cannot bypass into process_outbox
  const rNoHmac = await handleModerationRequest(
    h.makeReq({ action: "process_outbox" }, "Bearer mock-service-role"),
    depsWithOutbox,
  );
  assertEquals(rNoHmac.status >= 400, true);
  assertEquals(outboxCompleted, false);

  // Expired or invalid HMAC rejected with 401
  const rawBody = JSON.stringify({ action: "process_outbox" });
  const rBadHmac = await handleModerationRequest(
    new Request("https://mock.supabase.co/functions/v1/ai-moderate-report", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer mock-anon",
        "x-worker-timestamp": String(Math.floor(Date.now() / 1000) - 600),
        "x-worker-signature": "deadbeef",
      },
      body: rawBody,
    }),
    depsWithOutbox,
  );
  assertEquals(rBadHmac.status, 401);

  // Valid timestamped HMAC executes batch using anon JWT for gateway
  const ts = String(Math.floor(Date.now() / 1000));
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode("mock-worker-secret"),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sigBuf = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(`${ts}.${rawBody}`),
  );
  const sigHex = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");

  const rOk = await handleModerationRequest(
    new Request("https://mock.supabase.co/functions/v1/ai-moderate-report", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer mock-anon",
        "x-worker-timestamp": ts,
        "x-worker-signature": sigHex,
      },
      body: rawBody,
    }),
    depsWithOutbox,
  );
  const bOk = await rOk.json();
  assertEquals(rOk.status, 200);
  assertEquals(bOk.claimed, 1);
  assertEquals(outboxCompleted, true);
});

Deno.test("Worker HMAC is verified even when AI_MODERATION_ENABLED=false", async () => {
  const hDisabled = createHarness({ aiEnabled: "false" });
  const rawBody = JSON.stringify({ action: "process_outbox" });

  const rBad = await handleModerationRequest(
    new Request("https://mock.supabase.co/functions/v1/ai-moderate-report", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer mock-anon",
        "x-worker-timestamp": String(Math.floor(Date.now() / 1000)),
        "x-worker-signature": "0000",
      },
      body: rawBody,
    }),
    hDisabled.deps,
  );
  assertEquals(rBad.status, 401);

  const ts = String(Math.floor(Date.now() / 1000));
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode("mock-worker-secret"),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sigBuf = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(`${ts}.${rawBody}`),
  );
  const sigHex = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");

  const rOk = await handleModerationRequest(
    new Request("https://mock.supabase.co/functions/v1/ai-moderate-report", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer mock-anon",
        "x-worker-timestamp": ts,
        "x-worker-signature": sigHex,
      },
      body: rawBody,
    }),
    hDisabled.deps,
  );
  const bOk = await rOk.json();
  assertEquals(rOk.status, 200);
  assertEquals(bOk.reason_code, "AI_MODERATION_DISABLED");
  assertEquals(bOk.worker_hmac_verified, true);
});
