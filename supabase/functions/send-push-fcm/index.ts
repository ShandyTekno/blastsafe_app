// supabase/functions/send-push-fcm/index.ts
// BlastSafe 2.0 — Edge Function Pengiriman Push Notification via FCM HTTP v1 (Fase 15E.1).
// Mendukung pemanggilan langsung Admin terotorisasi dan worker outbox terautentikasi HMAC.
// Fail-closed ketika PUSH_FCM_ENABLED != "true".

import { createClient, SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-worker-signature, x-worker-timestamp",
};

const WORKER_HMAC_MAX_SKEW_SECONDS = 180;

interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id?: string;
}

export function normalizeNotificationPreferenceKey(raw: string): string {
  const v = raw.trim();
  if (v === "official_announcements" || v === "official_alerts") {
    return "official_alerts";
  }
  if (v === "nearby_incidents") return "nearby_incidents";
  if (v === "social_activity") return "social_activity";
  return "official_alerts";
}

function timingSafeEqualHex(a: string, b: string): boolean {
  const x = a.trim().toLowerCase();
  const y = b.trim().toLowerCase();
  if (x.length !== y.length || x.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < x.length; i++) {
    diff |= x.charCodeAt(i) ^ y.charCodeAt(i);
  }
  return diff === 0;
}

export async function verifyWorkerHmac(
  secret: string,
  timestampHeader: string,
  signatureHeader: string,
  rawBody: string,
  nowEpochSeconds = Math.floor(Date.now() / 1000),
): Promise<boolean> {
  if (!secret || !timestampHeader || !signatureHeader) return false;
  const trimmedTs = timestampHeader.trim();
  if (!/^\d{10,13}$/.test(trimmedTs)) return false;
  const ts = Number.parseInt(trimmedTs, 10);
  if (!Number.isFinite(ts)) return false;
  if (Math.abs(nowEpochSeconds - ts) > WORKER_HMAC_MAX_SKEW_SECONDS) {
    return false;
  }
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const msgBytes = new TextEncoder().encode(`${ts}.${rawBody}`);
  const sigBuf = await crypto.subtle.sign("HMAC", key, msgBytes);
  const expectedHex = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
  return timingSafeEqualHex(expectedHex, signatureHeader);
}

function base64UrlEncode(data: Uint8Array | string): string {
  const bytes =
    typeof data === "string" ? new TextEncoder().encode(data) : data;
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function importPkcs8PrivateKey(pem: string): Promise<CryptoKey> {
  const clean = pem
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s+/g, "");
  const raw = Uint8Array.from(atob(clean), (c) => c.charCodeAt(0));
  return await crypto.subtle.importKey(
    "pkcs8",
    raw.buffer,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
}

async function getFcmAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsigned = `${header}.${claim}`;
  const key = await importPkcs8PrivateKey(sa.private_key);
  const sig = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(unsigned),
    ),
  );
  const assertion = `${unsigned}.${base64UrlEncode(sig)}`;

  const resp = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!resp.ok) {
    throw new Error(`OAuth token exchange failed: HTTP ${resp.status}`);
  }
  const json = await resp.json();
  return json.access_token as string;
}

async function dispatchFcmMessage(
  adminClient: SupabaseClient,
  accessToken: string,
  projectId: string,
  params: {
    title: string;
    body: string;
    notificationType: string;
    deepLinkType: string;
    deepLinkTargetId: string;
    targetUserIds: string[] | null;
    targetDistrictIds?: string[];
  },
): Promise<{ sent: number; failed: number; revoked: number }> {
  const prefKey = normalizeNotificationPreferenceKey(params.notificationType);

  let effectiveUserIds = params.targetUserIds;
  if (
    (!effectiveUserIds || effectiveUserIds.length === 0) &&
    params.targetDistrictIds &&
    params.targetDistrictIds.length > 0
  ) {
    const { data: districtProfiles } = await adminClient
      .from("profiles")
      .select("id")
      .in("domicile_district_id", params.targetDistrictIds);
    effectiveUserIds = (districtProfiles ?? []).map((p) => String(p.id));
    if (effectiveUserIds.length === 0) {
      return { sent: 0, failed: 0, revoked: 0 };
    }
  }

  let tokenQuery = adminClient
    .from("user_device_tokens")
    .select("id, user_id, token")
    .eq("is_active", true);
  if (effectiveUserIds && effectiveUserIds.length > 0) {
    tokenQuery = tokenQuery.in("user_id", effectiveUserIds);
  }

  const { data: tokens, error: tokErr } = await tokenQuery;
  if (tokErr) {
    throw new Error(tokErr.message);
  }

  const seenTokens = new Set<string>();
  const uniqueTokens = (tokens ?? []).filter((row) => {
    const t = String(row.token ?? "").trim();
    if (!t || seenTokens.has(t)) return false;
    seenTokens.add(t);
    return true;
  });

  const fcmUrl = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;
  let sentCount = 0;
  let failedCount = 0;
  const invalidTokenIds: string[] = [];
  const prefCache = new Map<string, Record<string, unknown> | null>();

  for (const row of uniqueTokens) {
    const uid = String(row.user_id);
    if (!prefCache.has(uid)) {
      const { data: pref } = await adminClient
        .from("user_notification_preferences")
        .select("*")
        .eq("user_id", uid)
        .maybeSingle();
      prefCache.set(uid, (pref as Record<string, unknown> | null) ?? null);
    }
    const pref = prefCache.get(uid);
    if (pref && pref[prefKey] === false) {
      continue;
    }

    let delivered = false;
    for (let attempt = 0; attempt < 2 && !delivered; attempt++) {
      const fcmResp = await fetch(fcmUrl, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token: row.token,
            notification: { title: params.title, body: params.body },
            data: {
              deep_link_type: params.deepLinkType,
              deep_link_target_id: params.deepLinkTargetId,
              notification_type: prefKey,
            },
            android: { priority: "high" },
          },
        }),
      });

      if (fcmResp.ok) {
        delivered = true;
        sentCount++;
      } else {
        const errText = await fcmResp.text();
        if (
          fcmResp.status === 404 ||
          errText.includes("UNREGISTERED") ||
          errText.includes("INVALID_ARGUMENT")
        ) {
          invalidTokenIds.push(String(row.id));
          break;
        }
        if (fcmResp.status < 500 && fcmResp.status !== 429) {
          break;
        }
      }
    }
    if (!delivered) failedCount++;
  }

  if (invalidTokenIds.length > 0) {
    await adminClient
      .from("user_device_tokens")
      .update({
        is_active: false,
        revoked_at: new Date().toISOString(),
      })
      .in("id", invalidTokenIds);
  }

  return {
    sent: sentCount,
    failed: failedCount,
    revoked: invalidTokenIds.length,
  };
}

if (import.meta.main) {
  Deno.serve(async (req: Request) => {
    if (req.method === "OPTIONS") {
      return new Response("ok", { headers: corsHeaders });
    }
    if (req.method !== "POST") {
      return new Response(JSON.stringify({ error: "METHOD_NOT_ALLOWED" }), {
        status: 405,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const pushEnabled =
      (Deno.env.get("PUSH_FCM_ENABLED") ?? "false").toLowerCase() === "true";
    if (!pushEnabled) {
      return new Response(
        JSON.stringify({
          ok: false,
          reason_code: "PUSH_FCM_DISABLED",
          message: "Push notification FCM belum diaktifkan di server.",
        }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const saRaw = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON") ?? "";
    const projectId = Deno.env.get("FCM_PROJECT_ID") ?? "blastsafe-app";
    if (!saRaw.trim()) {
      return new Response(
        JSON.stringify({
          ok: false,
          reason_code: "FCM_CREDENTIALS_MISSING",
        }),
        {
          status: 500,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const rawBody = await req.text();

    let body: Record<string, unknown> = {};
    try {
      body = rawBody ? (JSON.parse(rawBody) as Record<string, unknown>) : {};
    } catch {
      return new Response(JSON.stringify({ error: "INVALID_JSON" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey);
    const workerSig = req.headers.get("x-worker-signature")?.trim() ?? "";
    const workerTs = req.headers.get("x-worker-timestamp")?.trim() ?? "";
    const workerSecret =
      Deno.env.get("FCM_OUTBOX_WORKER_SECRET") ??
      Deno.env.get("AI_OUTBOX_WORKER_SECRET") ??
      "";

    if (body.action === "process_outbox") {
      const validWorker = await verifyWorkerHmac(
        workerSecret,
        workerTs,
        workerSig,
        rawBody,
      );
      if (!validWorker) {
        return new Response(JSON.stringify({ error: "FORBIDDEN_WORKER" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const privateClient = createClient(supabaseUrl, serviceRoleKey, {
        db: { schema: "private" },
      });
      const limit = Number(body.limit ?? 10);
      const { data: jobs, error: claimErr } = await privateClient.rpc(
        "claim_fcm_outbox_batch",
        { p_limit: Number.isFinite(limit) ? limit : 10 },
      );
      if (claimErr) {
        return new Response(JSON.stringify({ error: claimErr.message }), {
          status: 500,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const claimed = (jobs ?? []) as Array<Record<string, unknown>>;
      if (claimed.length === 0) {
        return new Response(
          JSON.stringify({ ok: true, processed: 0, sent: 0 }),
          {
            status: 200,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          },
        );
      }

      const sa = JSON.parse(saRaw) as ServiceAccount;
      const accessToken = await getFcmAccessToken(sa);
      let totalSent = 0;

      for (const job of claimed) {
        const jobId = Number(job.id);
        const fencingToken = Number(job.fencing_token);
        try {
          const res = await dispatchFcmMessage(
            adminClient,
            accessToken,
            projectId,
            {
              title: String(job.title ?? ""),
              body: String(job.body ?? ""),
              notificationType: String(
                job.notification_type ?? "official_alerts",
              ),
              deepLinkType: String(job.deep_link_type ?? "announcement"),
              deepLinkTargetId: String(job.deep_link_target_id ?? ""),
              targetUserIds: Array.isArray(job.target_user_ids)
                ? job.target_user_ids.map(String)
                : null,
              targetDistrictIds: Array.isArray(job.target_district_ids)
                ? job.target_district_ids.map(String)
                : [],
            },
          );
          totalSent += res.sent;
          const finalStatus =
            res.failed > 0 && res.sent === 0 ? "failed" : "sent";
          await privateClient.rpc("complete_fcm_outbox_job", {
            p_id: jobId,
            p_fencing_token: fencingToken,
            p_status: finalStatus,
            p_sent_count: res.sent,
            p_last_error:
              finalStatus === "failed" ? "FCM_DELIVERY_FAILED" : null,
          });
        } catch (err) {
          await privateClient.rpc("complete_fcm_outbox_job", {
            p_id: jobId,
            p_fencing_token: fencingToken,
            p_status: "failed",
            p_sent_count: 0,
            p_last_error: String(err),
          });
        }
      }

      return new Response(
        JSON.stringify({
          ok: true,
          processed: claimed.length,
          sent: totalSent,
        }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    // Direct Admin invocation
    const authHeader = req.headers.get("Authorization") ?? "";
    if (!authHeader.startsWith("Bearer ")) {
      return new Response(JSON.stringify({ error: "UNAUTHORIZED" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return new Response(JSON.stringify({ error: "INVALID_JWT" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: isAdmin } = await userClient.rpc("is_active_admin");
    if (!isAdmin) {
      return new Response(JSON.stringify({ error: "FORBIDDEN_ADMIN_ONLY" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const title = String(body.title ?? "").trim();
    const messageBody = String(body.body ?? "").trim();
    if (!title || !messageBody) {
      return new Response(JSON.stringify({ error: "MISSING_TITLE_OR_BODY" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const sa = JSON.parse(saRaw) as ServiceAccount;
    const accessToken = await getFcmAccessToken(sa);
    const res = await dispatchFcmMessage(adminClient, accessToken, projectId, {
      title,
      body: messageBody,
      notificationType: String(body.notification_type ?? "official_alerts"),
      deepLinkType: String(body.deep_link_type ?? "announcement"),
      deepLinkTargetId: body.deep_link_target_id
        ? String(body.deep_link_target_id)
        : "",
      targetUserIds: Array.isArray(body.user_ids)
        ? body.user_ids.map(String)
        : null,
      targetDistrictIds: Array.isArray(body.target_district_ids)
        ? body.target_district_ids.map(String)
        : [],
    });

    return new Response(
      JSON.stringify({
        ok: true,
        sent: res.sent,
        failed: res.failed,
        revoked_invalid_tokens: res.revoked,
      }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  });
}
