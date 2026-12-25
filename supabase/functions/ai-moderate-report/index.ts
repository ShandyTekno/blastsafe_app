// supabase/functions/ai-moderate-report/index.ts
// BlastSafe 2.0 — Server-Side AI Moderation Worker (Draft Edge Function)
//
// Prinsip arsitektur:
// 1. Berjalan 100% di server (API key AI TIDAK pernah ada di aplikasi Flutter).
// 2. Provider Adapter Pattern: penyedia AI dapat diganti tanpa mengubah Flutter.
// 3. Fail-Closed: jika AI belum dikonfigurasi, timeout, atau output invalid -> pending_validation.
// 4. Tidak pernah auto-reject permanen dan tidak pernah mengubah status banjir kecamatan.
// 5. Atomic state transition: jika admin sudah reject/remove, AI pass TIDAK boleh memublikasikan ulang.

export interface AiModerationInput {
  reportId: string;
  idempotencyKey: string;
  category: string;
  description: string;
  mediaObjectKey: string;
  captureLat: number;
  captureLng: number;
  incidentLat: number;
  incidentLng: number;
  capturedAtIso: string;
}

export interface AiStructuredAssessment {
  outcome: "pass" | "review_required" | "error" | "timeout";
  mediaRelevance: "relevant" | "uncertain" | "unrelated";
  descriptionConsistency: "consistent" | "uncertain" | "mismatch";
  categoryConsistency: "consistent" | "uncertain" | "mismatch";
  policyCompliance: "compliant" | "flagged";
  spamOrDuplicate: "clean" | "suspected";
  metadataConsistency: "consistent" | "flagged";
  uncertaintyFlag: boolean;
  reasonCodes: string[];
  modelVersion: string;
  policyVersion: string;
}

export interface AiProviderAdapter {
  evaluate(input: AiModerationInput): Promise<AiStructuredAssessment>;
}

/// Adapter jujur saat provider AI belum dikonfigurasi (fail-closed -> pending_validation).
export class UnconfiguredAiAdapter implements AiProviderAdapter {
  async evaluate(_input: AiModerationInput): Promise<AiStructuredAssessment> {
    return {
      outcome: "error",
      mediaRelevance: "uncertain",
      descriptionConsistency: "uncertain",
      categoryConsistency: "uncertain",
      policyCompliance: "compliant",
      spamOrDuplicate: "clean",
      metadataConsistency: "consistent",
      uncertaintyFlag: true,
      reasonCodes: ["AI_PROVIDER_NOT_CONFIGURED"],
      modelVersion: "none",
      policyVersion: "v1.0",
    };
  }
}

export function validateStructuredAssessment(raw: unknown): raw is AiStructuredAssessment {
  if (!raw || typeof raw !== "object") return false;
  const obj = raw as Record<string, unknown>;
  const validOutcomes = ["pass", "review_required", "error", "timeout"];
  return (
    typeof obj.outcome === "string" &&
    validOutcomes.includes(obj.outcome) &&
    Array.isArray(obj.reasonCodes) &&
    typeof obj.policyVersion === "string"
  );
}

/// Memetakan hasil AI terstruktur ke state publikasi kanonik.
export function resolveTargetPublicationState(
  assessment: AiStructuredAssessment,
): "published" | "pending_admin" | "pending_validation" {
  if (assessment.outcome === "error" || assessment.outcome === "timeout") {
    return "pending_validation";
  }
  if (
    assessment.outcome === "pass" &&
    !assessment.uncertaintyFlag &&
    assessment.mediaRelevance === "relevant" &&
    assessment.descriptionConsistency === "consistent" &&
    assessment.categoryConsistency === "consistent" &&
    assessment.policyCompliance === "compliant" &&
    assessment.spamOrDuplicate === "clean" &&
    assessment.metadataConsistency === "consistent"
  ) {
    return "published";
  }
  return "pending_admin";
}
