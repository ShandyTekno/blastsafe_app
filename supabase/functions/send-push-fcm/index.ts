// supabase/functions/send-push-fcm/index.ts
// BlastSafe 2.0 — Edge Function Pengiriman Push Notification via FCM HTTP v1 (Fase 14H).
// Arsitektur: Supabase Database -> Edge Function -> FCM HTTP v1 -> Perangkat pengguna.
// Membutuhkan secret server-side: FCM_PROJECT_ID, FCM_SERVICE_ACCOUNT_JSON, PUSH_FCM_ENABLED.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id?: string;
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

  const adminClient = createClient(supabaseUrl, serviceRoleKey);
  const { data: isAdmin } = await userClient.rpc("is_active_admin");
  if (!isAdmin) {
    return new Response(JSON.stringify({ error: "FORBIDDEN_ADMIN_ONLY" }), {
      status: 403,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const body = await req.json();
  const title = String(body.title ?? "").trim();
  const messageBody = String(body.body ?? "").trim();
  const notificationType = String(body.notification_type ?? "official_announcements");
  const deepLinkType = String(body.deep_link_type ?? "announcement");
  const deepLinkTargetId = body.deep_link_target_id
    ? String(body.deep_link_target_id)
    : "";
  const targetUserIds: string[] | null = Array.isArray(body.user_ids)
    ? body.user_ids.map(String)
    : null;

  if (!title || !messageBody) {
    return new Response(JSON.stringify({ error: "MISSING_TITLE_OR_BODY" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  let tokenQuery = adminClient
    .from("user_device_tokens")
    .select("id, user_id, token")
    .eq("is_active", true);
  if (targetUserIds && targetUserIds.length > 0) {
    tokenQuery = tokenQuery.in("user_id", targetUserIds);
  }
  const { data: tokens, error: tokErr } = await tokenQuery;
  if (tokErr) {
    return new Response(JSON.stringify({ error: tokErr.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const sa = JSON.parse(saRaw) as ServiceAccount;
  const accessToken = await getFcmAccessToken(sa);
  const fcmUrl = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;

  let sentCount = 0;
  let failedCount = 0;
  const invalidTokenIds: string[] = [];

  for (const row of tokens ?? []) {
    // Cek preferensi granular pengguna sebelum kirim.
    const { data: pref } = await adminClient
      .from("user_notification_preferences")
      .select("*")
      .eq("user_id", row.user_id)
      .maybeSingle();

    if (pref && pref[notificationType] === false) {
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
            notification: { title, body: messageBody },
            data: {
              deep_link_type: deepLinkType,
              deep_link_target_id: deepLinkTargetId,
              notification_type: notificationType,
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
          invalidTokenIds.push(row.id);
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

  return new Response(
    JSON.stringify({
      ok: true,
      sent: sentCount,
      failed: failedCount,
      revoked_invalid_tokens: invalidTokenIds.length,
    }),
    {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    },
  );
});
