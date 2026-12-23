import assert from "node:assert/strict";
import test from "node:test";

import {
  BEHAVIOR_DOMAINS,
  validateBehaviorLedger,
} from "../src/core/behavior-ledger.mjs";

function passingRow(domain) {
  return {
    id: `${domain}-contract`,
    requirement: `Preserve the verified ${domain} behavior.`,
    status: "pass",
    sourceEvidence: [{
      sourceId: "canonical-source",
      locator: `Sources/${domain}.swift:1`,
      observation: `The canonical source defines ${domain}.`,
    }],
    targetVerification: {
      method: "native-runtime",
      status: "pass",
      evidenceId: `E-${domain}`,
      observation: `${domain} executed on the target.`,
    },
  };
}

function completeLedger() {
  return {
    schemaVersion: "8.0",
    scope: { target: "CheckoutFlow", mode: "redesign", platform: "ios" },
    sources: [{
      id: "canonical-source",
      name: "Existing Checkout implementation",
      kind: "source-code",
      locator: "Sources/Checkout",
      sha256: "a".repeat(64),
    }],
    contracts: Object.fromEntries(BEHAVIOR_DOMAINS.map((domain) => [domain, [passingRow(domain)]])),
  };
}

test("accepts a complete source-bound and target-verified ledger", () => {
  const result = validateBehaviorLedger(completeLedger());
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.structurallyValid, true);
  assert.equal(result.readyForProof, true);
  assert.equal(result.targetCertified, false);
  assert.equal(result.proofBoundary, "BEHAVIOR_LEDGER_STRUCTURE_ONLY");
  assert.equal(result.coverage, 100);
  assert.deepEqual(result.presentDomains, [...BEHAVIOR_DOMAINS]);
  assert.deepEqual(result.blockingRows, []);
});

test("accepts an explicit authorized change without treating it as preserved behavior", () => {
  const ledger = completeLedger();
  const row = ledger.contracts.analytics[0];
  row.status = "authorized-change";
  row.targetVerification.status = "authorized-change";
  row.authorization = {
    sourceId: "canonical-source",
    locator: "ProductDecision/analytics-nextgen-v8",
    decision: "Replace the legacy event with the NextGen V8 event after downstream migration.",
    evidenceId: "AUTH-analytics-nextgen-v8",
  };
  const result = validateBehaviorLedger(ledger);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.readyForProof, true);
  assert.equal(result.targetCertified, false);
});

test("rejects authorized-change without named authorization evidence", () => {
  const ledger = completeLedger();
  const row = ledger.contracts.analytics[0];
  row.status = "authorized-change";
  row.targetVerification.status = "authorized-change";
  const result = validateBehaviorLedger(ledger);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("authorization is required")));
});

test("keeps failed and unverified rows structurally valid but certification-blocking", () => {
  for (const status of ["failed", "unverified"]) {
    const ledger = completeLedger();
    const row = ledger.contracts.offline[0];
    row.status = status;
    row.targetVerification = { method: "native-runtime", status, reason: "Required target state was not observed." };
    const result = validateBehaviorLedger(ledger);
    assert.equal(result.valid, true, result.errors.join("\n"));
    assert.equal(result.readyForProof, false);
    assert.equal(result.targetCertified, false);
    assert.deepEqual(result.blockingRows, [`offline:${row.id}`]);
  }
});

test("allows target-specific not-applicable only with explicit source and reason", () => {
  const ledger = completeLedger();
  const row = ledger.contracts.uploads[0];
  row.status = "not-applicable";
  row.reason = "The frozen target has no upload entry point.";
  row.targetVerification = { method: "contract-test", status: "not-applicable", reason: "No upload route exists in the named source." };
  const result = validateBehaviorLedger(ledger);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.readyForProof, true);
  assert.equal(result.targetCertified, false);

  delete row.reason;
  assert.equal(validateBehaviorLedger(ledger).valid, false);
});

test("rejects anonymous, dangling, or incomplete source evidence", () => {
  const ledger = completeLedger();
  ledger.contracts.backendContracts[0].sourceEvidence[0].sourceId = "invented-source";
  let result = validateBehaviorLedger(ledger);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("must reference a named source")));

  const missingObservation = completeLedger();
  delete missingObservation.contracts.backendContracts[0].sourceEvidence[0].observation;
  result = validateBehaviorLedger(missingObservation);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("observation is required")));
});

test("rejects pass rows without concrete target evidence and runtime rows verified only by source scan", () => {
  const noEvidence = completeLedger();
  delete noEvidence.contracts.routesAndDeepLinks[0].targetVerification.evidenceId;
  let result = validateBehaviorLedger(noEvidence);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("evidenceId is required")));

  const staticRuntime = completeLedger();
  staticRuntime.contracts.loading[0].targetVerification.method = "source-audit";
  result = validateBehaviorLedger(staticRuntime);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("cannot use source-audit for runtime behavior")));
});

test("rejects missing domains, unknown domains, and duplicate identifiers", () => {
  const missing = completeLedger();
  delete missing.contracts.motionLifecycle;
  assert.equal(validateBehaviorLedger(missing).coverage < 100, true);
  assert.equal(validateBehaviorLedger(missing).valid, false);

  const unknown = completeLedger();
  unknown.contracts.magic = [passingRow("magic")];
  assert.ok(validateBehaviorLedger(unknown).errors.some((error) => error.includes("unknown behavior domains")));

  const duplicate = completeLedger();
  duplicate.contracts.analytics.push({ ...duplicate.contracts.analytics[0] });
  assert.ok(validateBehaviorLedger(duplicate).errors.some((error) => error.includes("must be unique within the domain")));
});

test("fails closed for malformed top-level input", () => {
  const result = validateBehaviorLedger(null);
  assert.equal(result.valid, false);
  assert.equal(result.structurallyValid, false);
  assert.equal(result.readyForProof, false);
  assert.equal(result.targetCertified, false);
  assert.equal(result.coverage, 0);
  assert.match(result.errors[0], /must be an object/);
});
