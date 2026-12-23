// SwiftyMax LUMA — Cryptographically Blinded Multi-Agent Crucible
// Checks HMAC-SHA256 integrity under caller-provided keys for synthetic review statements.
// This exported analyzer CANNOT authenticate reviewer identity, external trust, actual
// blinding, or human independence. Production evidence uses separate host-trusted verifiers.

import { createHmac, createHash, timingSafeEqual } from "node:crypto";
import { hasText, isRecord, isSha256 } from "../evidence/primitives.mjs";

export const CRYPTO_CRUCIBLE_CLASSIFICATION = "CRYPTOGRAPHIC_BLIND_PROOF_VERIFIER";

function hash(s) {
  return createHash("sha256").update(String(s ?? "")).digest("hex");
}

function verifyHmacConstantTime(payload, key, expectedSig) {
  if (typeof expectedSig !== "string" || !/^[0-9a-fA-F]{64}$/.test(expectedSig)) return false;
  if (typeof key !== "string" || key.length === 0) return false;
  const actualSig = createHmac("sha256", key).update(payload).digest("hex");
  const actualBuf = Buffer.from(actualSig.toLowerCase(), "hex");
  const expectedBuf = Buffer.from(expectedSig.toLowerCase(), "hex");
  if (actualBuf.length !== expectedBuf.length) return false;
  return timingSafeEqual(actualBuf, expectedBuf);
}

/**
 * Validates a cryptographically verified multi-agent blind evaluation crucible.
 * @param {{
 *   crucible?: {
 *     briefId?: string,
 *     authorId?: string,
 *     privateSeed?: string,
 *     blindAssignments?: Array<{ blindId: string, candidateSha256: string, authorId?: string }>,
 *     reviewers?: Array<{ reviewerId: string, role?: string, authorizedKey: string, principalId?: string }>,
 *     attestations?: Array<{
 *       reviewerId: string,
 *       blindId: string,
 *       preferred: boolean,
 *       rationale: string,
 *       signature: string,
 *       candidateSha256?: string
 *     }>
 *   },
 * }} [options]
 */
export function verifyCryptoCrucible({ crucible } = {}) {
  const errors = [];
  if (!isRecord(crucible)) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      signatureIntegrityVerified: false,
      reviewerIdentityVerified: false,
      blindnessVerified: false,
      reviewIndependenceVerified: false,
      independentReviewProvenanceVerified: false,
      antiSpoofingGuaranteed: false,
      targetCertified: false,
      errors: ["crucible record required"],
    };
  }

  const { briefId, blindAssignments, reviewers, attestations, authorId } = crucible;
  if (!hasText(briefId, 256)) errors.push("briefId is required");
  if (!Array.isArray(blindAssignments) || blindAssignments.length < 2) errors.push("at least 2 blind assignments required");
  if (!Array.isArray(attestations) || attestations.length === 0) errors.push("at least 1 signed attestation required");

  const validBlindIds = new Set();
  const candidateHashes = new Set();
  const blindToCandidate = new Map();
  const candidateAuthors = new Set();
  if (hasText(authorId, 256)) candidateAuthors.add(authorId);

  if (Array.isArray(blindAssignments)) {
    for (const [idx, b] of blindAssignments.entries()) {
      if (!isRecord(b) || !hasText(b.blindId, 64) || !isSha256(b.candidateSha256)) {
        errors.push(`blindAssignment[${idx}] requires blindId and valid SHA-256 candidateSha256`);
        continue;
      }
      if (validBlindIds.has(b.blindId)) {
        errors.push(`duplicate blindId: ${b.blindId}`);
      }
      if (candidateHashes.has(b.candidateSha256)) {
        errors.push(`duplicate candidateSha256: ${b.candidateSha256}`);
      }
      validBlindIds.add(b.blindId);
      candidateHashes.add(b.candidateSha256);
      blindToCandidate.set(b.blindId, b.candidateSha256);
      if (hasText(b.authorId, 256)) candidateAuthors.add(b.authorId);
    }
  }

  // Reviewer IDs and shared HMAC keys in this public analyzer are caller-declared.
  // Never promote them into independent reviewer provenance.
  const activeReviewerMap = new Map();

  if (!Array.isArray(reviewers) || reviewers.length < 2) {
    errors.push("at least 2 registered independent reviewers required");
  } else {
    const seenReviewerIds = new Set();
    const seenPrincipals = new Set();
    const seenKeys = new Set();
    for (const [idx, r] of reviewers.entries()) {
      if (!isRecord(r) || !hasText(r.reviewerId, 256) || !hasText(r.authorizedKey, 1024)) {
        errors.push(`invalid reviewer registration at index ${idx}`);
        continue;
      }
      if (seenReviewerIds.has(r.reviewerId)) {
        errors.push(`duplicate reviewerId registration: ${r.reviewerId}`);
      }
      seenReviewerIds.add(r.reviewerId);
      if (r.principalId) {
        if (seenPrincipals.has(r.principalId)) {
          errors.push(`multiple reviewer aliases for principal: ${r.principalId}`);
        }
        seenPrincipals.add(r.principalId);
      }
      if (seenKeys.has(r.authorizedKey)) {
        errors.push(`reused authorizedKey for reviewer: ${r.reviewerId}`);
      }
      seenKeys.add(r.authorizedKey);

      activeReviewerMap.set(r.reviewerId, r);
    }
  }

  if (errors.length > 0) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      signatureIntegrityVerified: false,
      reviewerIdentityVerified: false,
      blindnessVerified: false,
      reviewIndependenceVerified: false,
      independentReviewProvenanceVerified: false,
      antiSpoofingGuaranteed: false,
      targetCertified: false,
      errors,
    };
  }

  const verifiedAttestations = [];
  const signatureFailures = [];
  const seenAttestationReviewers = new Set();

  for (const [idx, att] of attestations.entries()) {
    if (!isRecord(att)) {
      errors.push(`attestation ${idx} must be an object`);
      continue;
    }
    const { reviewerId, blindId, preferred, rationale, signature, candidateSha256 } = att;

    if (typeof preferred !== "boolean") {
      errors.push(`attestation ${idx} preferred must be a boolean`);
      continue;
    }
    const rationaleTokens = typeof rationale === "string"
      ? rationale.trim().split(" ").filter((token) => token.length >= 2)
      : [];
    if (!hasText(rationale, 4096) || rationale.trim().length < 12 || rationaleTokens.length < 3) {
      errors.push(`attestation ${idx} rationale must be substantive and explain the review decision`);
      continue;
    }

    if (!reviewerId || !activeReviewerMap.has(reviewerId)) {
      signatureFailures.push({
        index: idx,
        reviewerId: reviewerId || `unknown_${idx}`,
        reason: "UNREGISTERED_REVIEWER_KEY",
      });
      continue;
    }

    if (seenAttestationReviewers.has(reviewerId)) {
      signatureFailures.push({
        index: idx,
        reviewerId,
        reason: "DUPLICATE_REVIEWER_ATTESTATION_SAME_REVIEWER_ID",
      });
      errors.push(`reviewer ${reviewerId} submitted multiple attestations (must be independent distinct reviewers)`);
      continue;
    }
    seenAttestationReviewers.add(reviewerId);

    const reg = activeReviewerMap.get(reviewerId);
    if (candidateAuthors.has(reviewerId) || (reg.principalId && candidateAuthors.has(reg.principalId))) {
      signatureFailures.push({
        index: idx,
        reviewerId,
        reason: "AUTHOR_CANNOT_ACT_AS_INDEPENDENT_REVIEWER",
      });
      errors.push(`reviewer ${reviewerId} is author of candidate; self-attestation is forbidden`);
      continue;
    }

    if (!validBlindIds.has(blindId)) {
      errors.push(`attestation ${idx} references unknown blindId ${blindId}`);
      continue;
    }

    const expectedCandidateHash = blindToCandidate.get(blindId);
    if (candidateSha256 && candidateSha256 !== expectedCandidateHash) {
      signatureFailures.push({
        index: idx,
        reviewerId,
        reason: "CANDIDATE_HASH_MISMATCH",
      });
      errors.push(`attestation ${idx} candidateSha256 mismatch for blindId ${blindId}`);
      continue;
    }

    const canonicalPayload = `v10-crucible-attestation:v1:${briefId}:${blindId}:${Boolean(preferred)}:${expectedCandidateHash || ""}:${hash(rationale || "")}`;

    const validSig = verifyHmacConstantTime(canonicalPayload, reg.authorizedKey, signature || "");

    if (validSig) {
      verifiedAttestations.push({
        reviewerId,
        blindId,
        preferred: Boolean(preferred),
        role: reg.role,
        verifiedPayloadHash: hash(canonicalPayload),
      });
    } else {
      signatureFailures.push({
        index: idx,
        reviewerId,
        reason: "CRYPTOGRAPHIC_SIGNATURE_MISMATCH_TAMPERED_OR_SPOOFED",
      });
    }
  }

  const distinctReviewers = seenAttestationReviewers.size;
  const coveredBlindIds = new Set(verifiedAttestations.map((attestation) => attestation.blindId));
  const missingBlindIds = [...validBlindIds].filter((blindId) => !coveredBlindIds.has(blindId));
  if (missingBlindIds.length > 0) {
    errors.push(`every candidate must receive at least one valid attestation; missing: ${missingBlindIds.join(", ")}`);
  }
  const signatureIntegrityVerified = signatureFailures.length === 0 && verifiedAttestations.length >= 2 &&
    missingBlindIds.length === 0;
  const passed = signatureIntegrityVerified && distinctReviewers >= 2 && errors.length === 0;

  const reviewIndependenceVerified = false;
  const reviewerIdentityVerified = false;
  const independentReviewProvenanceVerified = false;

  return {
    valid: passed && errors.length === 0,
    evaluationStatus: !passed ? "REJECTED" : "INDEPENDENCE_UNVERIFIED",
    evidenceLevel: "DECLARED",
    briefId,
    totalAttestationsChecked: attestations.length,
    verifiedSignaturesCount: verifiedAttestations.length,
    distinctReviewersCount: distinctReviewers,
    signatureFailures,
    verifiedAttestations,
    signatureIntegrityVerified,
    reviewerIdentityVerified,
    blindnessVerified: false, // Blind IDs alone cannot prove that reviewers were actually blinded.
    blindAssignmentStructureValid: validBlindIds.size >= 2,
    candidateCoverage: {
      required: [...validBlindIds],
      verified: [...coveredBlindIds],
      missing: missingBlindIds,
    },
    signatureScope: "HMAC_SHA256_WITH_CALLER_PROVIDED_KEYS",
    reviewIndependenceVerified,
    independentReviewProvenanceVerified,
    antiSpoofingGuaranteed: false,
    targetCertified: false,
    errors,
  };
}
