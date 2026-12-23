import assert from "node:assert/strict";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import {
  verifyEvidenceBundle,
  verifyNativeRuntimeBundle,
} from "../src/evidence/bundle.mjs";
import { verifyCategoryResult } from "../src/evidence/category-result.mjs";
import { categoryContractReport } from "../src/evidence/contract.mjs";
import { invalidateStaleEvidence } from "../src/evidence/invalidation.mjs";
import { createHostTrustContext } from "../src/evidence/trust.mjs";
import { createSyntheticEvidenceFixture } from "./helpers/evidence-fixture.mjs";

test("synthetic evidence validates structurally but can never certify or release", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-evidence-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const fixture = await createSyntheticEvidenceFixture(root);
  const bundle = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, fixture.hostContext);
  assert.equal(bundle.valid, true, bundle.errors.join("\n"));
  assert.equal(bundle.synthetic, true);
  assert.equal(bundle.certificationEligible, false);
  assert.equal(bundle.implementationOwnerId, fixture.implementationOwnerId);
  assert.equal(bundle.creativeAuthorId, fixture.creativeAuthorId);
  assert.notEqual(bundle.attestationPrincipals.proof, fixture.implementationOwnerId);
  assert.notEqual(bundle.attestationPrincipals.proof, fixture.creativeAuthorId);
  assert.equal(bundle.evidenceCount, 14);
  // 18: runtime-state now carries two measurable state captures rather than one
  // 1x1 stub, and performance-profile carries a parsed metrics document.
  assert.equal(bundle.artifactCount, 18);
  assert.equal(bundle.measuredDesignClaimsConsistent, true);
  assert.deepEqual(bundle.measurementErrors, []);
  assert.equal(bundle.measuredPerformanceScenarios.length, 2);
  const runtime = await verifyNativeRuntimeBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, fixture.hostContext);
  assert.equal(runtime.valid, true, runtime.errors.join("\n"));
  const result = await verifyCategoryResult({ evidenceRoot: root, resultPath: "category-result.json" }, fixture.hostContext);
  assert.equal(result.certified, false);
  assert.equal(result.internalScore, 1000, result.errors.join("\n"));
  assert.equal(result.score, null);
  assert.equal(result.releaseEligible, false);
  assert.equal(result.creativeAuthorId, fixture.creativeAuthorId);
});

test("proof principal cannot self-attest as the declared creative author", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-creative-author-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const creativeAuthorId = "creative-author";
  const fixture = await createSyntheticEvidenceFixture(root, Date.now(), {
    creativeAuthorId,
    proofPrincipalId: creativeAuthorId,
  });

  const bundle = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, fixture.hostContext);
  assert.equal(bundle.valid, false);
  assert.ok(bundle.errors.some((entry) => /evidence\[0\]\.attestations.*self-attested by forbidden principal creative-author/.test(entry)));
  assert.ok(bundle.errors.some((entry) => /evidence bundle attestations.*self-attested by forbidden principal creative-author/.test(entry)));

  const result = await verifyCategoryResult({ evidenceRoot: root, resultPath: "category-result.json" }, fixture.hostContext);
  assert.equal(result.certified, false);
  assert.ok(result.errors.some((entry) => /category result attestations.*self-attested by forbidden principal creative-author/.test(entry)));
});

test("creative author must be a distinct declared owner", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-owner-separation-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const sharedOwnerId = "shared-creative-implementation-owner";
  const fixture = await createSyntheticEvidenceFixture(root, Date.now(), {
    implementationOwnerId: sharedOwnerId,
    creativeAuthorId: sharedOwnerId,
  });

  const bundle = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, fixture.hostContext);
  assert.equal(bundle.valid, false);
  assert.ok(bundle.errors.includes("evidence bundle creativeAuthorId must differ from implementationOwnerId"));
});

test("replayed evidence is rejected when capture, observation, attestation, bundle, and result times are out of order", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-time-order-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const nowMs = Date.now();
  const fixture = await createSyntheticEvidenceFixture(root, nowMs, {
    timestamps: {
      runStartedAt: new Date(nowMs - 5_000).toISOString(),
      capturedAt: new Date(nowMs - 7_000).toISOString(),
      manifestObservedAt: new Date(nowMs - 8_000).toISOString(),
      evidenceSignedAt: new Date(nowMs - 9_000).toISOString(),
      bundleGeneratedAt: new Date(nowMs - 10_000).toISOString(),
      bundleSignedAt: new Date(nowMs - 11_000).toISOString(),
      resultGeneratedAt: new Date(nowMs - 12_000).toISOString(),
      resultSignedAt: new Date(nowMs - 13_000).toISOString(),
    },
  });

  const bundle = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, fixture.hostContext);
  assert.equal(bundle.valid, false);
  assert.ok(bundle.errors.some((entry) => /capture\.capturedAt must not be before bundle run startedAt/.test(entry)));
  assert.ok(bundle.errors.some((entry) => /capture\.capturedAt must not be after .* manifest observedAt/.test(entry)));
  assert.ok(bundle.errors.some((entry) => /manifest observedAt must not be before bundle run startedAt/.test(entry)));
  assert.ok(bundle.errors.some((entry) => /attestations.*signedAt must not be before .* manifest observedAt/.test(entry)));
  assert.ok(bundle.errors.some((entry) => /evidence bundle generatedAt must not be before bundle run startedAt/.test(entry)));
  assert.ok(bundle.errors.some((entry) => /evidence bundle generatedAt must not be before evidence .* manifest observedAt/.test(entry)));
  assert.ok(bundle.errors.some((entry) => /evidence bundle attestations.*signedAt must not be before evidence bundle generatedAt/.test(entry)));

  const result = await verifyCategoryResult({ evidenceRoot: root, resultPath: "category-result.json" }, fixture.hostContext);
  assert.equal(result.certified, false);
  assert.ok(result.errors.some((entry) => /category result generatedAt must not be before evidence bundle generatedAt/.test(entry)));
  assert.ok(result.errors.some((entry) => /category result attestations.*signedAt must not be before category result generatedAt/.test(entry)));
});

test("capture timestamps must satisfy the anchored strict freshness policy", async (t) => {
  const staleRoot = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-stale-capture-"));
  const strictRoot = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-strict-capture-"));
  t.after(() => rm(staleRoot, { recursive: true, force: true }));
  t.after(() => rm(strictRoot, { recursive: true, force: true }));
  const nowMs = Date.now();

  const staleFixture = await createSyntheticEvidenceFixture(staleRoot, nowMs, {
    timestamps: { capturedAt: new Date(nowMs - 7_200_000).toISOString() },
  });
  const stale = await verifyEvidenceBundle({ evidenceRoot: staleRoot, bundlePath: "bundle.json" }, staleFixture.hostContext);
  assert.equal(stale.valid, false);
  assert.ok(stale.errors.some((entry) => /capture\.capturedAt is stale/.test(entry)));

  const strictFixture = await createSyntheticEvidenceFixture(strictRoot, nowMs, {
    timestamps: { capturedAt: new Date(nowMs - 10_000).toISOString().replace(/\.\d{3}Z$/u, "Z") },
  });
  const strict = await verifyEvidenceBundle({ evidenceRoot: strictRoot, bundlePath: "bundle.json" }, strictFixture.hostContext);
  assert.equal(strict.valid, false);
  assert.ok(strict.errors.some((entry) => /capture\.capturedAt must be a canonical ISO timestamp/.test(entry)));
});

test("tampering, traversal, missing host trust, and simulator binding fail closed", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-tamper-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const fixture = await createSyntheticEvidenceFixture(root);
  const artifact = path.join(root, "artifacts", "runtime-state-loaded.png");
  await writeFile(artifact, Buffer.concat([await readFile(artifact), Buffer.from("tampered\n")]));
  const tampered = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, fixture.hostContext);
  assert.equal(tampered.valid, false);
  assert.ok(tampered.errors.some((entry) => /hash mismatch|byte count mismatch/.test(entry)));
  const noTrust = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, null);
  assert.equal(noTrust.valid, false);
  assert.ok(noTrust.errors.some((entry) => /host-created trust context/.test(entry)));
  const traversal = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "../bundle.json" }, fixture.hostContext);
  assert.equal(traversal.valid, false);
  assert.ok(traversal.errors.some((entry) => /traversal/.test(entry)));
  assert.throws(() => createHostTrustContext({
    expectedPolicySha256: fixture.policyFile.sha256,
    purpose: "synthetic-test",
    currentTimeMs: fixture.nowMs,
    expectedTarget: {
      ...fixture.target,
      device: {
        ...fixture.target.device,
        id: "ios-simulator",
        model: "iPhone 16 Pro Simulator",
        kind: "simulator",
      },
    },
  }), /physically connected iPhone or iPad; simulator evidence is forbidden/);
});

test("rejects text or mislabeled bytes as visual and motion evidence", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-semantic-media-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const fixture = await createSyntheticEvidenceFixture(root);
  const manifestPath = path.join(root, "manifests", "motion-runtime.json");
  const manifest = JSON.parse(await readFile(manifestPath, "utf8"));
  manifest.artifacts[0].mediaType = "text/plain";
  await writeFile(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
  const result = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => /bytes do not match declared mediaType|requires at least 1 artifact.*video/.test(entry)));
});

test("fixed score architecture remains ten dimensions, fifty criteria, and exactly 1000 internal points", () => {
  const report = categoryContractReport();
  assert.equal(report.dimensionCount, 10);
  assert.equal(report.criteriaCount, 50);
  assert.equal(report.internalPoints, 1000);
  assert.equal(report.visiblePoints, 1000);
});

test("dependency invalidation rejects inconsistent graph hashes and propagates staleness", () => {
  const a = "a".repeat(64);
  const b = "b".repeat(64);
  const result = invalidateStaleEvidence({
    nodes: [
      { id: "source", kind: "native-source", sha256: a, dependencies: [] },
      { id: "runtime", kind: "runtime-state", sha256: b, dependencies: [{ id: "source", sha256: a }] },
    ],
    currentHashes: { source: "c".repeat(64), runtime: b },
    changedKinds: [],
  });
  assert.equal(result.validInput, true);
  assert.deepEqual(result.invalidated.map((entry) => entry.id), ["runtime", "source"]);
  const inconsistent = invalidateStaleEvidence({
    nodes: [
      { id: "source", kind: "native-source", sha256: a, dependencies: [] },
      { id: "runtime", kind: "runtime-state", sha256: b, dependencies: [{ id: "source", sha256: "d".repeat(64) }] },
    ],
    currentHashes: { source: a, runtime: b },
  });
  assert.equal(inconsistent.validInput, false);
  assert.ok(inconsistent.errors.some((entry) => /recorded SHA-256/.test(entry)));

  const unsupported = invalidateStaleEvidence({
    nodes: [{ id: "source", kind: "native-source", sha256: a, dependencies: [] }],
    currentHashes: { source: a },
    changedKinds: ["source", "bogus"],
  });
  assert.equal(unsupported.validInput, false);
  assert.ok(unsupported.errors.some((entry) => /unsupported or duplicate/.test(entry)));
  assert.equal(unsupported.invalidated.some((entry) => entry.id === "source"), true);
});
