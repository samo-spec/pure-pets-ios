import { verifySupremeArtifacts } from "./supreme-intelligence.mjs";
import {
  errorMessage, hasSubstantiveText, hasText, isRecord, readRegularJson, sameStringSet, semanticTokens,
} from "../evidence/primitives.mjs";
import { evaluateInventionPortfolio } from "./invention-engine.mjs";
import { verifyVisualReviewBundle } from "./visual-review.mjs";

export const RENDERED_INVENTION_DIMENSIONS = Object.freeze([
  "originality", "productRelevance", "composition", "typography", "colorAndNoise",
  "legibility", "visibleAffordances", "brandCoherence", "responsiveAdaptation", "implementationFidelity",
]);

function validRegion(region, captureIds) {
  return isRecord(region) && captureIds.includes(region.captureId)
    && ["x", "y", "width", "height"].every((field) => Number.isFinite(region[field]) && region[field] >= 0 && region[field] <= 1)
    && region.width > 0 && region.height > 0 && region.x + region.width <= 1 && region.y + region.height <= 1;
}

/**
 * Joins actual PNG integrity/measurements to a model or human's pixel critique.
 * The host must inspect the returned captures. This tool has no image model,
 * renderer, credentials, or native device hidden behind a deterministic score.
 */
export async function evaluateRenderedInvention(input) {
  const errors = [];
  if (!isRecord(input)) return { valid: false, targetCertified: false, errors: ["render evaluation input must be an object"] };
  try {
    const visualBefore = await readRegularJson(input.evidenceRoot, input.bundlePath);
    const portfolioBefore = await readRegularJson(input.evidenceRoot, input.portfolioPath);
    const portfolio = evaluateInventionPortfolio(portfolioBefore.value);
    const visual = await verifyVisualReviewBundle({ evidenceRoot: input.evidenceRoot, bundlePath: input.bundlePath });
    errors.push(...visual.errors.map((error) => `visual: ${error}`), ...portfolio.errors.map((error) => `portfolio: ${error}`));
    if(["MAX","OMEGA"].includes(portfolioBefore.value?.request?.profile)){
      const maxArtifacts=await verifySupremeArtifacts(portfolioBefore.value.supremePacket,input.evidenceRoot);
      errors.push(...maxArtifacts.errors.map(e=>"MAX artifact: "+e));
      if(portfolio.creativeQuality?.readyForPrototype!==true)errors.push("MAX creative quality packet incomplete");
    }
    if (!portfolio.readyForImplementation) errors.push("rendered critique requires a converged portfolio");
    if (visual.bundle?.sha256 !== visualBefore.sha256) errors.push("visual bundle changed during verification");
    const captureIds = visual.captureIds ?? [];
    const packet = {
      visualBundleSha256: visualBefore.sha256, portfolioSha256: portfolioBefore.sha256,
      selectedConceptId: portfolio.selectedConceptId ?? null,
      captures: [visualBefore.value?.baseline, ...(Array.isArray(visualBefore.value?.candidates) ? visualBefore.value.candidates : [])]
        .filter(isRecord).map((capture) => ({ id: capture.id, file: capture.file, sha256: capture.sha256, viewport: capture.viewport, state: capture.state })),
      dimensions: [...RENDERED_INVENTION_DIMENSIONS],
      hostAction: "Open and inspect actual image files, compare to the selected invention and native source, then record pass/fail/unverified findings with visible regions. Source code and pixel statistics cannot substitute for seeing pixels.",
      adversarialQuestions: [
        "Would the composition remain interchangeable if the logo and labels changed?",
        "Can a first-time user find and complete the dominant action without discovering a hidden gesture?",
        "Do expressive materials, type, or motion obscure meaning, legibility, or recovery?",
        "Does the rendered treatment match the proposed native mechanism, fallback, and product constraints?",
      ],
    };
    if (input.reviewPath === undefined) {
      return {
        valid: errors.length === 0, status: errors.length === 0 ? "AWAITING_PIXEL_JUDGMENT" : "BLOCKED/UNVERIFIED", reviewPacket: packet,
        measured: visual.measuredCaptures ?? [], subjectiveJudgment: "UNVERIFIED", advisoryReady: false,
        targetCertified: false, judgmentProvenanceVerified: false, errors,
      };
    }
    const reviewFile = await readRegularJson(input.evidenceRoot, input.reviewPath);
    const review = reviewFile.value;
    if (!isRecord(review)) errors.push("rendered review must be an object");
    else {
      if (review.visualBundleSha256 !== visualBefore.sha256 || review.portfolioSha256 !== portfolioBefore.sha256) errors.push("rendered review is stale or belongs to another portfolio/bundle");
      if (review.selectedConceptId !== portfolio.selectedConceptId) errors.push("rendered review selected concept is mismatched");
      const reviewer = semanticTokens(review.reviewerId).join(" ");
      const selection = portfolioBefore.value?.selection;
      const owners = [selection?.implementationOwnerId, selection?.creativeAuthorId].map((owner) => semanticTokens(owner).join(" "));
      if (!hasText(review.reviewerId, 256) || owners.includes(reviewer)) errors.push("rendered reviewer must be independent from invention and implementation owners");
      if (!["host-model-image-inspection", "human-image-inspection"].includes(review.method)) errors.push("rendered review must name an actual model/human pixel inspection method");
      if (!isRecord(review.dimensions) || !sameStringSet(Object.keys(review.dimensions), RENDERED_INVENTION_DIMENSIONS)) errors.push("rendered review must assess all ten creative dimensions");
      for (const dimension of RENDERED_INVENTION_DIMENSIONS) {
        const finding = review.dimensions?.[dimension];
        if (!isRecord(finding) || !sameStringSet(Object.keys(finding), ["status", "observation", "regions", "correction"])
          || !["pass", "fail", "unverified"].includes(finding.status) || !hasSubstantiveText(finding.observation)
          || !hasSubstantiveText(finding.correction) || !Array.isArray(finding.regions) || finding.regions.length < 1 || finding.regions.length > 12
          || finding.regions.some((region) => !validRegion(region, captureIds))
          || !finding.regions.some((region) => visual.candidateIds?.includes(region.captureId))) errors.push(`rendered ${dimension} requires a qualitative finding tied to verified image regions`);
      }
    }
    const reviewedCandidateIds = new Set(Object.values(review?.dimensions ?? {}).flatMap((finding) => (
      Array.isArray(finding?.regions) ? finding.regions.map((region) => region?.captureId) : []
    )));
    if (visual.candidateIds?.some((id) => !reviewedCandidateIds.has(id))) errors.push("rendered critique must inspect every candidate capture");
    const snapshots = [
      [input.bundlePath, visualBefore.sha256], [input.portfolioPath, portfolioBefore.sha256], [input.reviewPath, reviewFile.sha256],
    ];
    for (const [relative, expectedHash] of snapshots) {
      if ((await readRegularJson(input.evidenceRoot, relative)).sha256 !== expectedHash) errors.push(`artifact changed during review: ${relative}`);
    }
    const findings = RENDERED_INVENTION_DIMENSIONS.map((dimension) => ({ dimension, ...review?.dimensions?.[dimension] }));
    const advisoryReady = errors.length === 0 && findings.every((finding) => finding.status === "pass");
    return {
      valid: errors.length === 0, advisoryReady, status: advisoryReady ? "ADVISORY_REVIEW_COMPLETE" : "CORRECT_OR_VERIFY_FINDINGS",
      measured: visual.measuredCaptures ?? [], subjectiveJudgment: findings,
      reviewPacket: packet, reviewSha256: reviewFile.sha256,
      nonObservableFromStills: ["gesture-response", "VoiceOver", "motion-quality", "interruptibility", "native-performance"],
      targetCertified: false, judgmentProvenanceVerified: false,
      proofBoundary: "FILE_BOUND_PIXEL_CRITIQUE_ONLY; independent target/device/reviewer attestation and native runtime proof remain required",
      errors,
    };
  } catch (error) {
    return { valid: false, advisoryReady: false, targetCertified: false, status: "BLOCKED/UNVERIFIED", errors: [...errors, errorMessage(error)] };
  }
}
