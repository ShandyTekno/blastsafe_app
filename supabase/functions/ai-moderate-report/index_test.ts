// supabase/functions/ai-moderate-report/index_test.ts
// Pengujian unit Deno untuk helper sanitasi, validasi JSON Gemini, dan ekstraksi durasi MP4.
// Jalankan bila Deno CLI tersedia: `deno test supabase/functions/ai-moderate-report/index_test.ts`

import {
  assertEquals,
  assertNotEquals,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  extractMp4DurationSeconds,
  sanitizeDescriptionForAi,
  validateGeminiJson,
} from "./index.ts";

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

Deno.test("extractMp4DurationSeconds reads mvhd box duration", () => {
  const bytes = new Uint8Array(40);
  // mvhd at offset 4, version 0
  bytes[4] = 0x6d;
  bytes[5] = 0x76;
  bytes[6] = 0x68;
  bytes[7] = 0x64;
  const view = new DataView(bytes.buffer, 4);
  view.setUint32(16, 1000, false); // timescale = 1000
  view.setUint32(20, 12500, false); // duration = 12.5s
  assertEquals(extractMp4DurationSeconds(bytes), 12.5);
});
