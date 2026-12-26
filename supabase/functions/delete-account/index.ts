// supabase/functions/delete-account/index.ts
// BlastSafe 2.0 — Self-Service Account Deletion Endpoint (verify_jwt: true)

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return jsonResponse({ ok: false, code: "METHOD_NOT_ALLOWED" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")?.trim() ?? "";
  const supabaseServiceRoleKey =
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ?? "";

  if (!supabaseUrl || !supabaseAnonKey || !supabaseServiceRoleKey) {
    return jsonResponse({ ok: false, code: "SERVER_NOT_CONFIGURED" }, 503);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) {
    return jsonResponse({ ok: false, code: "UNAUTHORIZED" }, 401);
  }

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return jsonResponse({ ok: false, code: "INVALID_JSON" }, 400);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return jsonResponse({ ok: false, code: "INVALID_JSON" }, 400);
  }

  const confirmText = typeof body.confirm_text === "string"
    ? body.confirm_text.trim()
    : "";
  if (confirmText !== "HAPUS AKUN") {
    return jsonResponse({ ok: false, code: "CONFIRMATION_REQUIRED" }, 400);
  }

  const userClient = createClient(supabaseUrl, supabaseAnonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: { user }, error: userErr } = await userClient.auth.getUser();
  if (userErr || !user) {
    return jsonResponse({ ok: false, code: "UNAUTHORIZED" }, 401);
  }

  const { data: isAdmin } = await userClient.rpc("is_active_admin");
  if (isAdmin === true) {
    return jsonResponse({
      ok: false,
      code: "ADMIN_CANNOT_SELF_DELETE",
      message: "Akun administrator tidak dapat dihapus melalui jalur mandiri.",
    }, 403);
  }

  // Re-autentikasi wajib: password untuk akun email, atau sesi baru (<10 menit) untuk OAuth
  const providers = Array.isArray(user.app_metadata?.providers)
    ? (user.app_metadata.providers as string[])
    : [];
  const hasEmailProvider = providers.includes("email") ||
    user.app_metadata?.provider === "email";

  if (hasEmailProvider) {
    const currentPassword = typeof body.current_password === "string"
      ? body.current_password
      : "";
    if (!currentPassword || !user.email) {
      return jsonResponse({ ok: false, code: "REAUTH_PASSWORD_REQUIRED" }, 401);
    }
    const verifyClient = createClient(supabaseUrl, supabaseAnonKey);
    const { error: signErr } = await verifyClient.auth.signInWithPassword({
      email: user.email,
      password: currentPassword,
    });
    if (signErr) {
      return jsonResponse({ ok: false, code: "INVALID_PASSWORD" }, 401);
    }
  } else {
    const lastSignIn = user.last_sign_in_at
      ? Date.parse(user.last_sign_in_at)
      : 0;
    const ageMs = Date.now() - lastSignIn;
    if (!lastSignIn || ageMs > 10 * 60 * 1000) {
      return jsonResponse({
        ok: false,
        code: "REAUTH_REQUIRED",
        message: "Silakan login ulang terlebih dahulu sebelum menghapus akun.",
      }, 401);
    }
  }

  const serviceClient = createClient(supabaseUrl, supabaseServiceRoleKey);

  // Hapus objek Storage milik pengguna secara terotorisasi (termasuk subfolder report_media_private)
  for (const bucket of [
    "avatars",
    "laporan_images",
    "laporan_videos",
    "report_media_private",
  ]) {
    try {
      const { data: entries } = await serviceClient.storage.from(bucket).list(
        user.id,
        { limit: 1000 },
      );
      if (!entries || entries.length === 0) continue;

      const paths: string[] = [];
      for (const entry of entries) {
        if (!entry.name) continue;
        // Jika entry adalah subfolder (e.g. <user_id>/<report_id>), list isinya
        if (entry.id === null) {
          const { data: nested } = await serviceClient.storage.from(bucket)
            .list(`${user.id}/${entry.name}`, { limit: 200 });
          if (nested) {
            for (const sub of nested) {
              if (sub.name && sub.id !== null) {
                paths.push(`${user.id}/${entry.name}/${sub.name}`);
              }
            }
          }
        } else {
          paths.push(`${user.id}/${entry.name}`);
        }
      }
      if (paths.length > 0) {
        await serviceClient.storage.from(bucket).remove(paths);
      }
    } catch {
      // Lanjutkan cleanup bucket lain
    }
  }

  const { data: delData, error: delErr } = await serviceClient.rpc(
    "delete_own_account_data",
    { p_user_id: user.id },
  );
  if (delErr) {
    return jsonResponse({ ok: false, code: "DATA_DELETE_FAILED" }, 500);
  }

  const { error: authDelErr } = await serviceClient.auth.admin.deleteUser(
    user.id,
  );
  if (authDelErr) {
    return jsonResponse({ ok: false, code: "AUTH_DELETE_FAILED" }, 500);
  }

  return jsonResponse({
    ok: true,
    deleted: delData ?? true,
  }, 200);
});
