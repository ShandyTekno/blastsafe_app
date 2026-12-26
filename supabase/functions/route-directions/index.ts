// supabase/functions/route-directions/index.ts
// BlastSafe 2.0 — Smart Maps In-App Road Routing via OpenRouteService (HeiGIT)
// Endpoint resmi terkini: https://api.heigit.org/openrouteservice/v2/directions/{profile}/geojson
// Keamanan:
//   - Wajib sesi autentikasi Supabase Auth yang valid (Authorization: Bearer <jwt>).
//   - Rate limit per pengguna + kuota harian global lintas-instance di PostgreSQL (`public.consume_routing_quota`).
//   - `ORS_API_KEY` hanya dibaca dari Supabase Edge Function Secrets (tidak pernah di client/APK/Git).

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const ALLOWED_PROFILES = new Set([
  "driving-car",
  "foot-walking",
  "cycling-regular",
]);

const MAX_DISTANCE_KM = 150;
const QUOTA_MAX_REQUESTS = 20;
const QUOTA_WINDOW_SECONDS = 300; // 20 permintaan / 5 menit per pengguna
const GLOBAL_DAILY_QUOTA_MAX = 1800; // Batas harian global (cadangan di bawah batas 2.000/hari Free Tier)

function jsonResponse(payload: Record<string, unknown>, status: number) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

function isValidCoord(lat: unknown, lng: unknown): boolean {
  return (
    typeof lat === "number" &&
    typeof lng === "number" &&
    Number.isFinite(lat) &&
    Number.isFinite(lng) &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180
  );
}

function haversineKm(
  lat1: number,
  lng1: number,
  lat2: number,
  lng2: number,
): number {
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const r = 6371;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * r * Math.asin(Math.sqrt(a));
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }

  if (req.method !== "POST") {
    return jsonResponse({ ok: false, code: "METHOD_NOT_ALLOWED" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL")?.trim();
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")?.trim();
  const supabaseServiceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")
    ?.trim();
  const orsApiKey = Deno.env.get("ORS_API_KEY")?.trim();

  if (!supabaseUrl || !supabaseAnonKey || !supabaseServiceRoleKey) {
    return jsonResponse(
      {
        ok: false,
        code: "SERVER_ENV_INCOMPLETE",
        message: "Konfigurasi backend routing belum lengkap.",
      },
      503,
    );
  }

  // 1. Wajib autentikasi pengguna aktual (bukan proxy routing publik terbuka)
  const authHeader = req.headers.get("Authorization") ?? "";
  const token = authHeader.startsWith("Bearer ")
    ? authHeader.slice(7).trim()
    : "";
  if (!token) {
    return jsonResponse(
      {
        ok: false,
        code: "UNAUTHORIZED",
        message:
          "Masuk ke akun BlastSafe untuk menggunakan pratinjau rute in-app, atau gunakan Google Maps eksternal.",
      },
      401,
    );
  }

  const userClient = createClient(supabaseUrl, supabaseAnonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userErr } = await userClient.auth.getUser(
    token,
  );
  if (userErr || !userData?.user) {
    return jsonResponse(
      {
        ok: false,
        code: "INVALID_SESSION",
        message: "Sesi autentikasi tidak valid atau telah kedaluwarsa.",
      },
      401,
    );
  }

  const userId = userData.user.id;

  // 2. Pembatasan kuota per pengguna + kuota harian global lintas-instance di PostgreSQL (service_role)
  const adminClient = createClient(supabaseUrl, supabaseServiceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: quotaStatus, error: quotaErr } = await adminClient.rpc(
    "consume_routing_quota",
    {
      p_user_id: userId,
      p_max_requests: QUOTA_MAX_REQUESTS,
      p_window_seconds: QUOTA_WINDOW_SECONDS,
      p_global_daily_max: GLOBAL_DAILY_QUOTA_MAX,
    },
  );
  if (quotaErr) {
    return jsonResponse(
      {
        ok: false,
        code: "QUOTA_CHECK_UNAVAILABLE",
        message: "Pemeriksaan kuota routing belum tersedia di server.",
      },
      503,
    );
  }
  if (quotaStatus === "global_quota_exceeded") {
    return jsonResponse(
      {
        ok: false,
        code: "GLOBAL_QUOTA_EXCEEDED",
        message:
          "Kuota harian layanan rute dalam aplikasi telah tercapai. Silakan gunakan tombol Google Maps untuk navigasi eksternal.",
      },
      429,
    );
  }
  if (quotaStatus !== "ok") {
    return jsonResponse(
      {
        ok: false,
        code: "RATE_LIMITED",
        message:
          "Batas permintaan rute Anda tercapai (maks. 20 permintaan per 5 menit). Coba lagi nanti atau gunakan Google Maps.",
      },
      429,
    );
  }

  // 3. Pastikan ORS_API_KEY sudah dikonfigurasi di Supabase Secrets
  if (!orsApiKey) {
    return jsonResponse(
      {
        ok: false,
        code: "ORS_NOT_CONFIGURED",
        message:
          "Layanan rute jalan di dalam aplikasi belum dikonfigurasi di server.",
      },
      503,
    );
  }

  try {
    const body = await req.json();
    const origin = body?.origin;
    const destination = body?.destination;
    const rawProfile = typeof body?.profile === "string"
      ? body.profile.trim()
      : "driving-car";

    if (!ALLOWED_PROFILES.has(rawProfile)) {
      return jsonResponse(
        {
          ok: false,
          code: "INVALID_PROFILE",
          message: "Mode transportasi tidak didukung.",
        },
        400,
      );
    }

    if (
      !isValidCoord(origin?.lat, origin?.lng) ||
      !isValidCoord(destination?.lat, destination?.lng)
    ) {
      return jsonResponse(
        {
          ok: false,
          code: "INVALID_COORDINATES",
          message: "Koordinat asal atau tujuan tidak valid.",
        },
        400,
      );
    }

    const directKm = haversineKm(
      origin.lat,
      origin.lng,
      destination.lat,
      destination.lng,
    );
    if (directKm > MAX_DISTANCE_KM) {
      return jsonResponse(
        {
          ok: false,
          code: "DISTANCE_EXCEEDED",
          message:
            "Jarak rute melebihi batas pratinjau dalam aplikasi (150 km). Gunakan Google Maps eksternal.",
        },
        400,
      );
    }

    // Endpoint resmi OpenRouteService HeiGIT terkini (HTTP POST, urutan koordinat: [longitude, latitude])
    const orsUrl =
      `https://api.heigit.org/openrouteservice/v2/directions/${rawProfile}/geojson`;
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), 10_000);

    const orsResp = await fetch(orsUrl, {
      method: "POST",
      headers: {
        Authorization: orsApiKey,
        "Content-Type": "application/json",
        Accept: "application/geo+json, application/json",
      },
      body: JSON.stringify({
        coordinates: [
          [origin.lng, origin.lat],
          [destination.lng, destination.lat],
        ],
        language: "id",
        instructions: true,
      }),
      signal: controller.signal,
    });
    clearTimeout(timeoutId);

    if (!orsResp.ok) {
      return jsonResponse(
        {
          ok: false,
          code: "ORS_UPSTREAM_ERROR",
          status: orsResp.status,
          message: "Gagal menghitung rute jalan dari penyedia navigasi.",
        },
        502,
      );
    }

    const geo = await orsResp.json();
    const feature = geo?.features?.[0];
    const coordsRaw: number[][] = feature?.geometry?.coordinates ?? [];
    const summary = feature?.properties?.summary ?? {};
    const segments = feature?.properties?.segments ?? [];
    const rawSteps = segments?.[0]?.steps ?? [];

    // Konversi [lng, lat] GeoJSON -> [lat, lng] untuk flutter_map
    const coordinates = coordsRaw
      .filter((c) => Array.isArray(c) && c.length >= 2)
      .map((c) => [c[1], c[0]]);

    const steps = rawSteps.map((s: Record<string, unknown>) => ({
      instruction: String(s.instruction ?? ""),
      distanceMeters: Number(s.distance ?? 0),
      durationSeconds: Number(s.duration ?? 0),
    }));

    return jsonResponse(
      {
        ok: true,
        profile: rawProfile,
        distanceMeters: Number(summary.distance ?? 0),
        durationSeconds: Number(summary.duration ?? 0),
        coordinates,
        steps,
        attribution: "OpenRouteService (HeiGIT) / OpenStreetMap",
      },
      200,
    );
  } catch (_) {
    return jsonResponse(
      {
        ok: false,
        code: "ROUTING_EXCEPTION",
        message: "Permintaan rute gagal diproses atau timeout.",
      },
      500,
    );
  }
});
