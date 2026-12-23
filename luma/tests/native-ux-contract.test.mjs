import assert from "node:assert/strict";
import test from "node:test";

import {
  CRITICAL_NATIVE_UX_DOMAINS,
  NATIVE_UX_CLAIM_STATUSES,
  NATIVE_UX_DOMAIN_CONTRACTS,
  NATIVE_UX_DOMAINS,
  validateNativeUXContract,
} from "../src/core/native-ux-contract.mjs";

const HASH_CHARACTERS = Object.freeze(["a", "b", "c", "d", "e", "f", "1", "2", "3", "4", "5"]);

function sourceEvidence(domain, index) {
  return {
    id: `source-${index + 1}`,
    path: `Sources/${domain}.swift`,
    sha256: HASH_CHARACTERS[index].repeat(64),
    bytes: 2_000 + index,
    locator: `lines ${index + 1}-${index + 40}`,
    observation: `The verified ${domain} source defines the live owner and reachable behavior for this native UX domain.`,
  };
}

function observedClaim(domain, claim, evidenceId) {
  return {
    status: "observed",
    value: `The ${claim} decision for ${domain} is explicitly owned by the inspected target implementation.`,
    evidenceIds: [evidenceId],
    reasoning: null,
  };
}

function passingSafetyCheck(domain, check, evidenceId) {
  return {
    status: "pass",
    evidenceIds: [evidenceId],
    observation: `The ${check} invariant for ${domain} is satisfied by the cited owner and reachable source path.`,
  };
}

function applicableDomain(domain, index) {
  const definition = NATIVE_UX_DOMAIN_CONTRACTS[domain];
  const evidenceId = `source-${index + 1}`;
  return {
    applicability: "applicable",
    claims: Object.fromEntries(definition.requiredClaims.map((claim) => [
      claim,
      observedClaim(domain, claim, evidenceId),
    ])),
    safetyChecks: Object.fromEntries(definition.requiredSafetyChecks.map((check) => [
      check,
      passingSafetyCheck(domain, check, evidenceId),
    ])),
    verification: {
      status: "verified",
      method: "source-audit",
      evidenceIds: [evidenceId],
      observation: `The ${domain} decisions were compared with the cited target source and its reachable integration owner.`,
    },
    notApplicable: null,
  };
}

function notApplicableDomain(domain, index) {
  const evidenceId = `source-${index + 1}`;
  return {
    applicability: "not-applicable",
    claims: {},
    safetyChecks: {},
    verification: {
      status: "verified",
      method: "source-audit",
      evidenceIds: [evidenceId],
      observation: `The cited ${domain} source was inspected to confirm that this behavior has no reachable entry in the target.`,
    },
    notApplicable: {
      reason: `The frozen target exposes no reachable ${domain} capability, according to the cited route and state owner.`,
      evidenceIds: [evidenceId],
      reachabilityEvidenceIds: [evidenceId],
    },
  };
}

function completeContract() {
  return {
    schemaVersion: "8.0",
    target: {
      id: "PurePetsCareFeature",
      platform: "ios",
      deploymentTarget: "18.0",
    },
    sourceEvidence: NATIVE_UX_DOMAINS.map(sourceEvidence),
    domains: Object.fromEntries(NATIVE_UX_DOMAINS.map((domain, index) => [
      domain,
      applicableDomain(domain, index),
    ])),
  };
}

test("accepts a complete native MAX UI structure but invented hashes never unlock Studio readiness", () => {
  const result = validateNativeUXContract(completeContract());
  assert.equal(NATIVE_UX_DOMAINS.length, 11);
  assert.deepEqual(NATIVE_UX_CLAIM_STATUSES, ["observed", "inferred", "unknown"]);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.structurallyValid, true);
  assert.equal(result.structurallyReadyForStudio, true);
  assert.equal(result.readyForStudio, false);
  assert.equal(result.sourceEvidenceResolved, false);
  assert.equal(result.targetBindingVerified, false);
  assert.equal(result.requiresSourceResolution, true);
  assert.equal(result.targetCertified, false);
  assert.equal(result.coverage, 100);
  assert.equal(result.sourceEvidenceCount, NATIVE_UX_DOMAINS.length);
  assert.deepEqual(result.blockingDomains, []);
  assert.match(result.proofBoundary, /STRUCTURE_AND_EVIDENCE_REFERENCES_ONLY/);
});

test("rejects one-character filler in claims and source observations", () => {
  const claimFiller = completeContract();
  claimFiller.domains.taskFrequencyRisk.claims.primaryTaskAndOutcome.value = "x";
  let result = validateNativeUXContract(claimFiller);
  assert.equal(result.valid, false);
  assert.equal(result.readyForStudio, false);
  assert.ok(result.errors.some((error) => error.includes("primaryTaskAndOutcome.value must be substantive")));

  const evidenceFiller = completeContract();
  evidenceFiller.sourceEvidence[0].observation = "x";
  result = validateNativeUXContract(evidenceFiller);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("observation must be substantive source evidence")));
});

test("N01 rejects an all-not-applicable contract instead of erasing critical UX responsibilities", () => {
  const candidate = completeContract();
  candidate.domains = Object.fromEntries(NATIVE_UX_DOMAINS.map((domain, index) => [
    domain,
    notApplicableDomain(domain, index),
  ]));
  const result = validateNativeUXContract(candidate);
  assert.equal(result.valid, false);
  assert.equal(result.readyForStudio, false);
  assert.ok(result.errors.some((error) => error.includes("critical native UX domain")));
  for (const domain of CRITICAL_NATIVE_UX_DOMAINS) {
    assert.ok(result.errors.some((error) => error.includes(`domains.${domain} is a critical`)), domain);
  }
});

test("rejects dangling claim and verification evidence references", () => {
  const candidate = completeContract();
  candidate.domains.ownershipAsync.claims.stateOwnerAndLifetime.evidenceIds = ["missing-owner-source"];
  candidate.domains.ownershipAsync.verification.evidenceIds = ["missing-verification-source"];
  const result = validateNativeUXContract(candidate);
  assert.equal(result.valid, false);
  assert.equal(result.readyForStudio, false);
  assert.deepEqual(new Set(result.unresolvedEvidenceIds), new Set([
    "missing-owner-source",
    "missing-verification-source",
  ]));
  assert.ok(result.errors.some((error) => error.includes("references unknown source evidence")));
});

test("allows distinct evidence locators to bind multiple UX claims to one verified source file", () => {
  const candidate = completeContract();
  candidate.sourceEvidence[1].path = candidate.sourceEvidence[0].path;
  candidate.sourceEvidence[1].sha256 = candidate.sourceEvidence[0].sha256;
  candidate.sourceEvidence[1].bytes = candidate.sourceEvidence[0].bytes;
  candidate.sourceEvidence[1].locator = "lines 90-140";
  const result = validateNativeUXContract(candidate);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.structurallyReadyForStudio, true);
  assert.equal(result.readyForStudio, false);
});

test("blocks unsafe navigation, gesture-only interaction, and inadequate touch targets", () => {
  const candidate = completeContract();
  const navigation = candidate.domains.navigationPresentationDismissalRestoration.safetyChecks;
  navigation.singleNavigationOwner.status = "fail";
  navigation.systemBackAndDismissalPreserved.status = "fail";
  const touch = candidate.domains.touchErgonomicsSystemGesturesSafeAreas.safetyChecks;
  touch.gestureAlternativeAvailable.status = "fail";
  touch.platformTargetAndHitRegionPass.status = "fail";

  const result = validateNativeUXContract(candidate);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.readyForStudio, false);
  assert.ok(result.blockingClaims.some((blocker) => blocker.includes("singleNavigationOwner:fail")));
  assert.ok(result.blockingClaims.some((blocker) => blocker.includes("systemBackAndDismissalPreserved:fail")));
  assert.ok(result.blockingClaims.some((blocker) => blocker.includes("gestureAlternativeAvailable:fail")));
  assert.ok(result.blockingClaims.some((blocker) => blocker.includes("platformTargetAndHitRegionPass:fail")));
  assert.deepEqual(new Set(result.blockingDomains), new Set([
    "navigationPresentationDismissalRestoration",
    "touchErgonomicsSystemGesturesSafeAreas",
  ]));
});

test("keeps evidence-bound unknown and unverified decisions structurally honest but Studio-blocking", () => {
  const candidate = completeContract();
  const claim = candidate.domains.accessibilitySemanticsFocus.claims.focusAnnouncementsErrorsAndRecovery;
  claim.status = "unknown";
  claim.value = null;
  claim.reasoning = "The inspected source does not expose runtime accessibility focus restoration evidence for this reachable error path.";
  candidate.domains.accessibilitySemanticsFocus.verification.status = "unverified";

  const result = validateNativeUXContract(candidate);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.readyForStudio, false);
  assert.ok(result.blockingClaims.some((blocker) => blocker.includes("focusAnnouncementsErrorsAndRecovery:unknown")));
  assert.ok(result.blockingClaims.some((blocker) => blocker.includes("accessibilitySemanticsFocus.verification:unverified")));
  assert.deepEqual(result.blockingDomains, ["accessibilitySemanticsFocus"]);
});

test("allows only the optional scroll domain to be N/A with a substantive reason and reachability evidence", () => {
  const candidate = completeContract();
  const index = NATIVE_UX_DOMAINS.indexOf("scrollSelection");
  candidate.domains.scrollSelection = notApplicableDomain("scrollSelection", index);
  let result = validateNativeUXContract(candidate);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.structurallyReadyForStudio, true);
  assert.equal(result.readyForStudio, false);

  candidate.domains.scrollSelection.notApplicable.reachabilityEvidenceIds = [];
  result = validateNativeUXContract(candidate);
  assert.equal(result.valid, false);
  assert.equal(result.readyForStudio, false);
  assert.ok(result.errors.some((error) => error.includes("reachabilityEvidenceIds must contain 1..32")));
});

test("rejects duplicate boilerplate substituted for distinct UX decisions", () => {
  const candidate = completeContract();
  const repeated = "The same generic interface decision is reused without distinct target reasoning or ownership evidence.";
  candidate.domains.taskFrequencyRisk.claims.primaryTaskAndOutcome.value = repeated;
  candidate.domains.taskFrequencyRisk.claims.frequencyUrgencyAndContext.value = repeated;
  const result = validateNativeUXContract(candidate);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("UX claim text is duplicated")));
});

test("fails closed for malformed input and unsafe evidence paths", () => {
  const malformed = validateNativeUXContract(null);
  assert.equal(malformed.valid, false);
  assert.equal(malformed.readyForStudio, false);

  const traversal = completeContract();
  traversal.sourceEvidence[0].path = "../Secrets.swift";
  const result = validateNativeUXContract(traversal);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("traversal")));
});
