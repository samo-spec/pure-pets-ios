import test from "node:test";
import assert from "node:assert/strict";
import { createHmac, createHash } from "node:crypto";
import { verifyCryptoCrucible } from "../src/core/crypto-crucible.mjs";
import { validateStudioMaterial } from "../src/core/studio-materials.mjs";
import { calibrateOpticalTypography } from "../src/analyzers/typography.mjs";
import { harmonizePerceptualChroma } from "../src/core/chroma-harmonizer.mjs";

const sha = (s) => createHash("sha256").update(s).digest("hex");
function signedFixture() {
  const briefId = "review-studio";
  const blindAssignments = [{ blindId: "one", candidateSha256: sha("one") }, { blindId: "two", candidateSha256: sha("two") }];
  const reviewers = [{ reviewerId: "reviewer-one", principalId: "p1", authorizedKey: "secret-key-1", role: "UX" }, { reviewerId: "reviewer-two", principalId: "p2", authorizedKey: "secret-key-2", role: "Native" }];
  const attestations = reviewers.map((r, i) => {
    const a = blindAssignments[i], rationale = "A reversible, clear experience";
    const payload = ["v10-crucible-attestation", "v1", briefId, a.blindId, "true", a.candidateSha256, sha(rationale)].join(":");
    return { reviewerId: r.reviewerId, blindId: a.blindId, candidateSha256: a.candidateSha256,
      rationale, preferred: true, signature: createHmac("sha256", r.authorizedKey).update(payload).digest("hex") };
  });
  return { briefId, authorId: "unrelated-author", blindAssignments, reviewers, attestations };
}
function rejected(input, label) {
  const r = verifyCryptoCrucible(input);
  assert.equal(r.valid, false, label);
  assert.equal(r.independentReviewProvenanceVerified, false);
  assert.equal(r.targetCertified, false);
}

test("trust: malformed input, missing quorum and duplicates fail closed", () => {
  rejected({}, "missing crucible");
  const missing = signedFixture(); missing.attestations.length = 0;
  rejected({ crucible: missing }, "no attestations");
  const duplicateBlind = signedFixture(); duplicateBlind.blindAssignments[1].blindId = "one";
  rejected({ crucible: duplicateBlind }, "duplicate blind ID");
  const duplicateHash = signedFixture(); duplicateHash.blindAssignments[1].candidateSha256 = duplicateHash.blindAssignments[0].candidateSha256;
  rejected({ crucible: duplicateHash }, "duplicate candidate hash");
});

test("trust: duplicate identity, principal, or key never creates independence", () => {
  const duplicateId = signedFixture(); duplicateId.reviewers[1].reviewerId = duplicateId.reviewers[0].reviewerId;
  rejected({ crucible: duplicateId }, "duplicate reviewer ID");
  const duplicatePrincipal = signedFixture(); duplicatePrincipal.reviewers[1].principalId = duplicatePrincipal.reviewers[0].principalId;
  rejected({ crucible: duplicatePrincipal }, "duplicate principal");
  const duplicateKey = signedFixture(); duplicateKey.reviewers[1].authorizedKey = duplicateKey.reviewers[0].authorizedKey;
  rejected({ crucible: duplicateKey }, "duplicate key");
});

test("trust: mismatched, unknown, duplicate, and author reviews rejected", () => {
  const badSig = signedFixture(); badSig.attestations[0].signature = "00".repeat(32);
  rejected({ crucible: badSig }, "bad HMAC");
  const badDigest = signedFixture(); badDigest.attestations[0].candidateSha256 = sha("mismatch");
  rejected({ crucible: badDigest }, "candidate hash mismatch");
  const unknownBlind = signedFixture(); unknownBlind.attestations[0].blindId = "unregistered";
  rejected({ crucible: unknownBlind }, "unknown blind assignment");
  const unknownReviewer = signedFixture(); unknownReviewer.attestations[0].reviewerId = "unregistered";
  rejected({ crucible: unknownReviewer }, "unknown reviewer");
  const duplicateAtt = signedFixture(); duplicateAtt.attestations[1] = { ...duplicateAtt.attestations[0] };
  rejected({ crucible: duplicateAtt }, "repeat attestation by one reviewer");
  const authorAtt = signedFixture(); authorAtt.authorId = "reviewer-one";
  rejected({ crucible: authorAtt }, "author self-attestation");
});

test("trust: hostTrustContext passed by JS caller is never independent proof", () => {
  const c = signedFixture();
  const expectedSigners = new Map(c.reviewers.map((r) => [r.reviewerId, {
    role: r.role, principalId: r.principalId, publicKeySha256: r.authorizedKey,
  }]));
  const r = verifyCryptoCrucible({ crucible: c, hostTrustContext: { expectedSigners } });
  assert.equal(r.independentReviewProvenanceVerified, false);
  assert.notEqual(r.evaluationStatus, "VERIFIED");
});

function material(overrides = {}) {
  return { id: "film", name: "Surface", shaderFile: "Shaders/Caustic.metal", metalFunction: "causticSurface",
    parameters: { power: 0.4 }, fallbackStyle: "regularMaterial", reduceTransparencyEquivalent: "solidBackground",
    gpuPerformanceBudgetMs: 2.4, ...overrides };
}
test("materials: absent fallback, budget, malformed parameters rejected", () => {
  assert.equal(validateStudioMaterial({ material: material({ fallbackStyle: "nonexistent" }) }).valid, false);
  assert.equal(validateStudioMaterial({ material: material({ reduceTransparencyEquivalent: "" }) }).valid, false);
  assert.equal(validateStudioMaterial({ material: material({ gpuPerformanceBudgetMs: Infinity }) }).valid, false);
  assert.equal(validateStudioMaterial({ material: material({ gpuPerformanceBudgetMs: -1 }) }).valid, false);
  assert.equal(validateStudioMaterial({ material: material({ parameters: { intensity: Infinity } }) }).valid, false);
});

test("materials: unsafe resource paths and shader identifiers rejected", () => {
  for (const shaderFile of ["/tmp/evil.metal", "../evil.metal", "Shaders/../evil.metal", "demo.txt"]) {
    const result = validateStudioMaterial({ material: material({ shaderFile }) });
    assert.equal(result.valid, false, shaderFile);
  }
  const invalid = validateStudioMaterial({ material: material({ metalFunction: "gradient()" }) });
  assert.equal(invalid.valid, false);
  const advisory = validateStudioMaterial({ material: material() });
  assert.equal(advisory.valid, true);
  assert.equal(advisory.compilationStatus, "COMPILATION_UNVERIFIED");
});

test("typography: unsupported metrics or scripts never become verified", () => {
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: { xHeightRatio: Infinity } }).valid, false);
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: { xHeightRatio: 0.01 } }).valid, false);
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: { xHeightRatio: 1.1, measuredLineHeightPt: -1 } }).valid, false);
  assert.equal(calibrateOpticalTypography({ mixedStringSample: null }).valid, false);
  assert.notEqual(calibrateOpticalTypography({ mixedStringSample: "السَّلَام", hasTashkeel: true }).evaluationStatus, "VERIFIED");
});

test("color: invalid mode and contrast failures retain meaningful hazards", () => {
  assert.equal(harmonizePerceptualChroma({ palette: { ppPrimary: "#CB2654" }, mode: "unknown" }).valid, false);
  assert.equal(harmonizePerceptualChroma({ palette: { ppPrimary: "#xxzzzz" } }).valid, false);
  const low = harmonizePerceptualChroma({ palette: { ppBackground: "#FFFFFF", ppTextPrimary: "#EEEEEE", ppPrimary: "#CB2654" } });
  assert.ok(low.hazards.some((h) => h.kind === "insufficient-text-contrast"));
  assert.ok(low.coverage.missing.length > 0);
});

test("trust: legacy HMAC without candidate binding cannot survive substituted candidate bytes", () => {
  const c = signedFixture();
  const a = c.attestations[0];
  a.signature = createHmac("sha256", c.reviewers[0].authorizedKey)
    .update([c.briefId, a.blindId, "true", sha(a.rationale)].join(":")).digest("hex");
  delete a.candidateSha256;
  c.blindAssignments[0].candidateSha256 = sha("substituted-candidate");
  rejected({ crucible: c }, "candidate-unbound legacy HMAC must not be accepted");
});
