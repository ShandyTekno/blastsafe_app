import {
  assertEquals,
  assertFalse,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  normalizeNotificationPreferenceKey,
  verifyWorkerHmac,
} from "./index.ts";

async function signHmac(
  secret: string,
  ts: number,
  body: string,
): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(`${ts}.${body}`),
  );
  return Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

Deno.test("normalizeNotificationPreferenceKey maps legacy and canonical keys", () => {
  assertEquals(
    normalizeNotificationPreferenceKey("official_announcements"),
    "official_alerts",
  );
  assertEquals(
    normalizeNotificationPreferenceKey("official_alerts"),
    "official_alerts",
  );
  assertEquals(
    normalizeNotificationPreferenceKey("nearby_incidents"),
    "nearby_incidents",
  );
  assertEquals(
    normalizeNotificationPreferenceKey("social_activity"),
    "social_activity",
  );
});

Deno.test("verifyWorkerHmac accepts valid timestamp and signature", async () => {
  const secret = "test-worker-secret-123";
  const now = 1798400000;
  const body = '{"action":"process_outbox","limit":5}';
  const sig = await signHmac(secret, now, body);
  assertEquals(
    await verifyWorkerHmac(secret, String(now), sig, body, now + 10),
    true,
  );
});

Deno.test("verifyWorkerHmac rejects expired timestamp and tampered body", async () => {
  const secret = "test-worker-secret-123";
  const now = 1798400000;
  const body = '{"action":"process_outbox","limit":5}';
  const sig = await signHmac(secret, now, body);
  assertFalse(
    await verifyWorkerHmac(secret, String(now), sig, body, now + 300),
  );
  assertFalse(
    await verifyWorkerHmac(secret, String(now), sig, '{"action":"tampered"}', now),
  );
  assertFalse(await verifyWorkerHmac("", String(now), sig, body, now));
});
