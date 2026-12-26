// supabase/functions/route-directions/index.ts
// BlastSafe 2.0 — Smart Maps In-App Road Routing via OpenRouteService (HeiGIT)
// Rahasia ORS_API_KEY hanya disimpan di Supabase Edge Function Secrets (tidak pernah di Flutter/APK/Git).

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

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

// Rate limit ringan per IP (maks 30 permintaan / menit)
const rateMap = new Map<string, { count: number; resetAt: number }>();

function checkRateLimit(key: string): boolean {
  const now = Date.now();
  const entry = rateMap.get(key);
  if (!entry || now > entry.resetAt) {
    rateMap.set(key, { count: 1, resetAt: now + 60_000 });
    return true;
  }
  if (entry.count >= 30) return false;
  entry.count += 1;
  return true;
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

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }

  if (req.method !== "POST") {
    return new Response(
      JSON.stringify({ ok: false, code: "METHOD_NOT_ALLOWED" }),
      {
        status: 405,
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      },
    );
  }

  const clientIp =
    req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ?? "unknown";
  if (!checkRateLimit(clientIp)) {
    return new Response(
      JSON.stringify({
        ok: false,
        code: "RATE_LIMITED",
        message: "Terlalu banyak permintaan rute. Coba lagi dalam 1 menit.",
      }),
      {
        status: 429,
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      },
    );
  }

  const orsApiKey = Deno.env.get("ORS_API_KEY")?.trim();
  if (!orsApiKey) {
    return new Response(
      JSON.stringify({
        ok: false,
        code: "ORS_NOT_CONFIGURED",
        message:
          "Layanan rute jalan di dalam aplikasi belum dikonfigurasi di server.",
      }),
      {
        status: 503,
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      },
    );
  }

  try {
    const body = await req.json();
    const origin = body?.origin;
    const destination = body?.destination;
    const profile = ALLOWED_PROFILES.has(body?.profile)
      ? String(body.profile)
      : "driving-car";

    if (
      !isValidCoord(origin?.lat, origin?.lng) ||
      !isValidCoord(destination?.lat, destination?.lng)
    ) {
      return new Response(
        JSON.stringify({
          ok: false,
          code: "INVALID_COORDINATES",
          message: "Koordinat asal atau tujuan tidak valid.",
        }),
        {
          status: 400,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        },
      );
    }

    const orsUrl = `https://api.openrouteservice.org/v2/directions/${profile}/geojson`;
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
      return new Response(
        JSON.stringify({
          ok: false,
          code: "ORS_UPSTREAM_ERROR",
          status: orsResp.status,
          message: "Gagal menghitung rute jalan dari penyedia navigasi.",
        }),
        {
          status: 502,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        },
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

    return new Response(
      JSON.stringify({
        ok: true,
        profile,
        distanceMeters: Number(summary.distance ?? 0),
        durationSeconds: Number(summary.duration ?? 0),
        coordinates,
        steps,
        attribution: "OpenRouteService (HeiGIT) / OpenStreetMap",
      }),
      {
        status: 200,
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      },
    );
  } catch (_) {
    return new Response(
      JSON.stringify({
        ok: false,
        code: "ROUTING_EXCEPTION",
        message: "Permintaan rute gagal diproses atau timeout.",
      }),
      {
        status: 500,
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      },
    );
  }
});
