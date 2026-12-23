import test from "node:test";
import assert from "node:assert/strict";
import { createHash, createHmac } from "node:crypto";

import { verifyCryptoCrucible } from "../src/core/crypto-crucible.mjs";
import { calibrateOpticalTypography } from "../src/analyzers/typography.mjs";
import { stressDynamicTypeReflow } from "../src/core/type-stress.mjs";
import { harmonizePerceptualChroma } from "../src/core/chroma-harmonizer.mjs";
import { analyzeSemanticTopology } from "../src/core/topology-graph.mjs";
import { validateStudioMaterial } from "../src/core/studio-materials.mjs";
import { createToolRegistry } from "../src/mcp/tool-registry.mjs";

test("V10-001: direct API cannot elevate caller-owned reviewer keys into independent provenance", () => {
  const hash = (x) => createHash("sha256").update(x).digest("hex");
  const assignments = ["A", "B"].map((blindId) => ({ blindId, candidateSha256: hash(blindId) }));
  const reviewers = ["A", "B"].map((suffix) => ({
    reviewerId: `reviewer-${suffix}`, principalId: `person-${suffix}`, authorizedKey: `synthetic-key-${suffix}`, role: "reviewer",
  }));
  const attestations = reviewers.map((reviewer, i) => {
    const assignment = assignments[i];
    const rationale = "Synthetic signed statement";
    const payload = `v10-crucible-attestation:v1:brief:${assignment.blindId}:true:${assignment.candidateSha256}:${hash(rationale)}`;
    return { reviewerId: reviewer.reviewerId, blindId: assignment.blindId, candidateSha256: assignment.candidateSha256, preferred: true, rationale,
      signature: createHmac("sha256", reviewer.authorizedKey).update(payload).digest("hex") };
  });
  const result = verifyCryptoCrucible({ crucible: { briefId: "brief", authorId: "another-author", blindAssignments: assignments, reviewers, attestations }, trustedReviewers: reviewers });
  assert.equal(result.independentReviewProvenanceVerified, false);
  assert.equal(result.reviewerIdentityVerified, false);
  assert.notEqual(result.evaluationStatus, "VERIFIED");
});

test("V10-001: public MCP rejects injectable trusted reviewer registry", async () => {
  const registry = createToolRegistry();
  await assert.rejects(() => registry.call("verify_crypto_crucible", { crucible: { briefId: "a" }, trustedReviewers: [] }), /unknown fields/);
});

test("V10-002: claimed native measurement without actual metrics stays unverified", () => {
  const result = calibrateOpticalTypography({ mixedStringSample: "العربية Hello", measuredMetrics: { nativeMeasured: true, source: "caller-declared" } });
  assert.notEqual(result.evaluationStatus, "VERIFIED");
  assert.notEqual(result.typographicVerdict, "OPTICALLY_BALANCED");
  assert.equal(result.targetCertified, false);
});

test("V10-003: nonphysical measured metrics cannot produce negative font sizes", () => {
  const result = calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: { nativeMeasured: true, xHeightRatio: -9 } });
  assert.equal(result.valid, false);
  assert.equal(result.evaluationStatus, "REJECTED");
});

test("V10-010: generated typography uses native SwiftUI fonts and only safe style tokens", () => {
  const normal = calibrateOpticalTypography({ mixedStringSample: "بيور بيتس", textStyle: "body" });
  assert.ok(normal.swiftUIImplementationGuidance.includes(".font(.body)"));
  assert.ok(!normal.swiftUIImplementationGuidance.includes(".preferredFont("));
  assert.ok(!normal.swiftUIImplementationGuidance.includes(".environment("));
  const injected = calibrateOpticalTypography({ mixedStringSample: "Arabic", textStyle: 'body); fatalError("injected")' });
  assert.equal(injected.valid, false);
});

test("V10-004: vertical one-line overflowing text cannot be Dynamic Type resilient", () => {
  const result = stressDynamicTypeReflow({ container: { id: "narrow-column", orientation: "vertical", availableWidthPt: 320,
    elements: [{ id: "text", type: "text", baseWidthPt: 900, baseHeightPt: 25, numberOfLines: 1 }] } });
  assert.equal(result.scaleEvaluations.large.fitsInSingleRow, false);
  assert.notEqual(result.accessibilityComplianceVerdict, "DYNAMIC_TYPE_RESILIENT");
  assert.ok(result.hazards.some((h) => h.kind.includes("clipping") || h.kind.includes("overflow")));
});

test("V10-004: adaptive container also reports individual clipping and respects height bounds", () => {
  const result = stressDynamicTypeReflow({ container: { id: "adaptive", orientation: "adaptive", availableWidthPt: 320, availableHeightPt: 70,
    elements: [{ id: "text", type: "text", baseWidthPt: 700, baseHeightPt: 60, numberOfLines: 1 }] } });
  assert.ok(result.hazards.some((h) => h.kind.includes("clipping") || h.kind.includes("overflow")));
});

test("V10-005: a two-token palette cannot claim 100-point semantic color harmony", () => {
  const result = harmonizePerceptualChroma({ palette: { ppBackground: "#ffffff", ppTextPrimary: "#000000" }, mode: "light" });
  assert.equal(result.evaluationStatus, "INSUFFICIENT_EVIDENCE");
  assert.ok(result.coverage.missing.includes("ppPrimary"));
  assert.ok(result.harmonicScore < 100);
  assert.notEqual(result.paletteVerdict, "CHROMATICALLY_HARMONIOUS");
});

test("V10-006: unfamiliar Arabic overlay synonyms are ambiguous, not proven divergent", () => {
  const result = analyzeSemanticTopology({ domain: "اختيار خدمة", concepts: [
    { id: "A", topology: { dominantContainer: "طبقة اختيار عائمة تظهر فوق التفاصيل", interactionModel: "فتح منطقة للاختيار", navigationFlow: "تعليق فوق المحتوى" }, mechanisms: ["يفتح الخيارات ثم يغلقها"] },
    { id: "B", topology: { dominantContainer: "مساحة تطفو أمام الصفحة", interactionModel: "إبراز البدائل للتحديد", navigationFlow: "ظهور واجهة مؤقتة" }, mechanisms: ["إظهار البدائل والرجوع بعد الاختيار"] },
  ] });
  assert.notEqual(result.comparisons[0].verdict, "GENUINE_PARADIGM_DIVERGENCE");
  assert.equal(result.structuralDiversitySatisfied, false);
});

test("V10 shader specification refuses unsanitized Metal entry-point identifiers", () => {
  const result = validateStudioMaterial({ material: { id: "unsafe", name: "Unsafe", shaderFile: "Demo.metal", metalFunction: 'shade); fatalError("injected")',
    fallbackStyle: "regularMaterial", reduceTransparencyEquivalent: "solidBackground", gpuPerformanceBudgetMs: 1 } });
  assert.equal(result.valid, false);
});
