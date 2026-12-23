import assert from "node:assert/strict";
import { createPublicKey, generateKeyPairSync } from "node:crypto";
import { chmod, mkdtemp, mkdir, realpath, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import { NEXTGEN_V8_IDENTITY } from "../src/evidence/contract.mjs";
import { sha256Bytes } from "../src/evidence/primitives.mjs";
import {
  MAX_EVIDENCE_AGE_CEILING_SECONDS,
  MAX_FUTURE_SKEW_CEILING_SECONDS,
  MINIMUM_REGISTRY_PRINCIPALS,
  createHostTrustContext,
  loadAnchoredTrustPolicy,
} from "../src/evidence/trust.mjs";
import {
  HOST_TRUST_CONFIG_ENV,
  loadProductionHostTrustContext,
} from "../src/mcp/host-trust.mjs";

const NOW = Date.parse("2026-08-14T12:00:00.000Z");

function device() {
  return {
    id: "physical-iphone-13-pro-max",
    model: "iPhone 13 Pro Max",
    kind: "physical",
    platform: "ios",
    osVersion: "18.0",
    connection: "connected",
  };
}

function targetBinding() {
  return {
    runId: "run-trust-hardening",
    promptSha256: "1".repeat(64),
    subjectSha256: "2".repeat(64),
    repository: { commit: "abc123", worktreeSha256: "3".repeat(64) },
    device: device(),
  };
}

function keypair() {
  const pair = generateKeyPairSync("ed25519");
  const publicKeyPem = pair.publicKey.export({ type: "spki", format: "pem" }).toString("utf8");
  return {
    publicKeyPem,
    fingerprint: sha256Bytes(createPublicKey(publicKeyPem).export({ type: "spki", format: "der" })),
  };
}

function signerSet() {
  const implementation = keypair();
  const proof = keypair();
  const runner = keypair();
  return {
    keys: { implementation, proof, "native-runner": runner },
    registry: [
      { keyId: "implementation-key", role: "implementation", principalId: "impl-owner", publicKeySha256: implementation.fingerprint },
      { keyId: "proof-key", role: "proof", principalId: "proof-owner", publicKeySha256: proof.fingerprint },
      { keyId: "native-runner-key", role: "native-runner", principalId: "runner-owner", publicKeySha256: runner.fingerprint },
    ],
    policyKeys: [
      { keyId: "implementation-key", role: "implementation", principalId: "impl-owner", publicKeyPem: implementation.publicKeyPem },
      { keyId: "proof-key", role: "proof", principalId: "proof-owner", publicKeyPem: proof.publicKeyPem },
      { keyId: "native-runner-key", role: "native-runner", principalId: "runner-owner", publicKeyPem: runner.publicKeyPem },
    ],
  };
}

function policyDocument(policyKeys, overrides = {}) {
  return {
    schemaVersion: "8.0",
    identity: NEXTGEN_V8_IDENTITY,
    policyId: "trust-hardening-policy",
    issuedAt: new Date(NOW - 60_000).toISOString(),
    maxEvidenceAgeSeconds: 3600,
    maxFutureSkewSeconds: 5,
    synthetic: false,
    claimScope: "production-evidence",
    allowedTools: [{ name: "xcodebuild", version: "26.0" }],
    keys: policyKeys,
    ...overrides,
  };
}

async function writePolicy(root, document) {
  const body = `${JSON.stringify(document, null, 2)}\n`;
  await writeFile(path.join(root, "policy.json"), body);
  return sha256Bytes(Buffer.from(body));
}

test("production trust is refused without a host-anchored signer registry", () => {
  assert.throws(() => createHostTrustContext({
    expectedPolicySha256: "a".repeat(64),
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
  }), /requires an expectedSigners registry supplied outside the evidence bundle/u);

  // A synthetic-test context may omit it, because it can never certify anything.
  const synthetic = createHostTrustContext({
    expectedPolicySha256: "a".repeat(64),
    purpose: "synthetic-test",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
  });
  assert.equal(synthetic.expectedSigners, null);
});

test("a signer registry cannot collapse every role into one principal", () => {
  const { registry } = signerSet();
  const single = registry.map((entry) => ({ ...entry, principalId: "one-actor" }));
  assert.throws(() => createHostTrustContext({
    expectedPolicySha256: "a".repeat(64),
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
    expectedSigners: single,
  }), new RegExp(`at least ${MINIMUM_REGISTRY_PRINCIPALS} distinct principals`, "u"));

  // Proof and implementation specifically may never be the same principal.
  const sharedProof = registry.map((entry) => (
    entry.role === "proof" ? { ...entry, principalId: "impl-owner" } : entry
  ));
  assert.throws(() => createHostTrustContext({
    expectedPolicySha256: "a".repeat(64),
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
    expectedSigners: sharedProof,
  }), /assigns proof and implementation to the same principal/u);
});

test("a signer registry rejects duplicate key IDs, reused public keys, and unknown fields", () => {
  const { registry } = signerSet();
  const base = {
    expectedPolicySha256: "a".repeat(64),
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
  };
  assert.throws(() => createHostTrustContext({
    ...base,
    expectedSigners: [registry[0], { ...registry[1], keyId: registry[0].keyId }],
  }), /duplicate keyId/u);
  assert.throws(() => createHostTrustContext({
    ...base,
    expectedSigners: [registry[0], { ...registry[1], publicKeySha256: registry[0].publicKeySha256 }],
  }), /reuses one public key/u);
  assert.throws(() => createHostTrustContext({
    ...base,
    expectedSigners: [{ ...registry[0], extra: true }, registry[1]],
  }), /exactly keyId, role, principalId, and publicKeySha256/u);
  assert.throws(() => createHostTrustContext({ ...base, expectedSigners: [] }), /non-empty host-anchored signer registry/u);
});

test("a bundle-resident key is unusable unless the host registry already names it", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v6-trust-registry-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const { registry, policyKeys } = signerSet();

  const policySha256 = await writePolicy(root, policyDocument(policyKeys));
  const context = createHostTrustContext({
    expectedPolicySha256: policySha256,
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
    expectedSigners: registry,
  });
  const loaded = await loadAnchoredTrustPolicy(root, "policy.json", context);
  assert.equal(loaded.keys.size, 3);

  // The forgery V5 permitted: mint a fresh keypair, list it in the bundle policy,
  // and sign with it. V8 refuses because the host never declared that key.
  const rogue = keypair();
  const rogueSha256 = await writePolicy(root, policyDocument([
    ...policyKeys,
    { keyId: "rogue-key", role: "proof", principalId: "proof-owner", publicKeyPem: rogue.publicKeyPem },
  ]));
  const rogueContext = createHostTrustContext({
    expectedPolicySha256: rogueSha256,
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
    expectedSigners: registry,
  });
  await assert.rejects(
    loadAnchoredTrustPolicy(root, "policy.json", rogueContext),
    /rogue-key is not present in the host-anchored signer registry/u,
  );
});

test("a policy key cannot claim a role, principal, or public key the host did not bind", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v6-trust-rebind-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const { registry, policyKeys } = signerSet();

  const swappedRole = policyKeys.map((entry) => (
    entry.keyId === "proof-key" ? { ...entry, role: "implementation" } : entry
  ));
  const roleSha = await writePolicy(root, policyDocument(swappedRole));
  await assert.rejects(loadAnchoredTrustPolicy(root, "policy.json", createHostTrustContext({
    expectedPolicySha256: roleSha,
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
    expectedSigners: registry,
  })), /claims role implementation but the host registry binds it to proof/u);

  const swappedPrincipal = policyKeys.map((entry) => (
    entry.keyId === "proof-key" ? { ...entry, principalId: "impl-owner" } : entry
  ));
  const principalSha = await writePolicy(root, policyDocument(swappedPrincipal));
  await assert.rejects(loadAnchoredTrustPolicy(root, "policy.json", createHostTrustContext({
    expectedPolicySha256: principalSha,
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
    expectedSigners: registry,
  })), /claims principal impl-owner but the host registry binds it to proof-owner/u);

  // Substituting the key material while keeping the declared identity fails on
  // the SPKI digest the host pinned.
  const substituted = policyKeys.map((entry) => (
    entry.keyId === "proof-key" ? { ...entry, publicKeyPem: keypair().publicKeyPem } : entry
  ));
  const substitutedSha = await writePolicy(root, policyDocument(substituted));
  await assert.rejects(loadAnchoredTrustPolicy(root, "policy.json", createHostTrustContext({
    expectedPolicySha256: substitutedSha,
    purpose: "target",
    currentTimeMs: NOW,
    expectedTarget: targetBinding(),
    expectedSigners: registry,
  })), /does not match the host-anchored public key digest/u);
});

test("freshness windows are capped in code so a policy cannot make staleness vacuous", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v6-trust-window-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const { registry, policyKeys } = signerSet();

  const context = async (overrides) => {
    const sha = await writePolicy(root, policyDocument(policyKeys, overrides));
    return createHostTrustContext({
      expectedPolicySha256: sha,
      purpose: "target",
      currentTimeMs: NOW,
      expectedTarget: targetBinding(),
      expectedSigners: registry,
    });
  };

  await assert.rejects(
    loadAnchoredTrustPolicy(root, "policy.json", await context({ maxEvidenceAgeSeconds: 999_999_999 })),
    new RegExp(`must not exceed the ${MAX_EVIDENCE_AGE_CEILING_SECONDS}-second ceiling`, "u"),
  );
  await assert.rejects(
    loadAnchoredTrustPolicy(root, "policy.json", await context({ maxFutureSkewSeconds: 86_400 })),
    new RegExp(`must not exceed the ${MAX_FUTURE_SKEW_CEILING_SECONDS}-second ceiling`, "u"),
  );

  // The ceilings themselves remain usable.
  const atCeiling = await loadAnchoredTrustPolicy(root, "policy.json", await context({
    maxEvidenceAgeSeconds: MAX_EVIDENCE_AGE_CEILING_SECONDS,
    maxFutureSkewSeconds: MAX_FUTURE_SKEW_CEILING_SECONDS,
  }));
  assert.equal(atCeiling.policy.maxEvidenceAgeSeconds, MAX_EVIDENCE_AGE_CEILING_SECONDS);
});

test("the host trust config carries the signer registry and stays outside the evidence root", async (t) => {
  // macOS resolves the temp directory through a symlink, and the loader
  // legitimately refuses symlinked components, so resolve it up front.
  const base = await realpath(await mkdtemp(path.join(os.tmpdir(), "v6-host-config-")));
  t.after(() => rm(base, { recursive: true, force: true }));
  const evidenceRoot = path.join(base, "evidence");
  await mkdir(evidenceRoot, { recursive: true });
  const { registry } = signerSet();

  const write = async (relative, value, mode = 0o600) => {
    const absolute = path.join(base, relative);
    await mkdir(path.dirname(absolute), { recursive: true });
    await writeFile(absolute, `${JSON.stringify(value, null, 2)}\n`);
    await chmod(absolute, mode);
    return absolute;
  };
  const config = {
    schemaVersion: "8.0",
    expectedPolicySha256: "a".repeat(64),
    expectedSigners: registry,
    purpose: "target",
    expectedTarget: targetBinding(),
  };

  const outside = await write("trust.json", config);
  const context = await loadProductionHostTrustContext(evidenceRoot, ["target"], {
    environment: { [HOST_TRUST_CONFIG_ENV]: outside },
    currentTimeMs: NOW,
  });
  assert.equal(context.purpose, "target");
  assert.equal(context.expectedSigners.size, 3);
  assert.equal(context.expectedSigners.get("proof-key").principalId, "proof-owner");

  // Inside the bundle it is refused, so the artifact cannot anchor itself.
  const inside = await write("evidence/trust.json", config);
  await assert.rejects(loadProductionHostTrustContext(evidenceRoot, ["target"], {
    environment: { [HOST_TRUST_CONFIG_ENV]: inside },
    currentTimeMs: NOW,
  }), /must be outside the evidence bundle root/u);

  // A group- or world-writable config is refused.
  const loose = await write("loose-trust.json", config, 0o666);
  await assert.rejects(loadProductionHostTrustContext(evidenceRoot, ["target"], {
    environment: { [HOST_TRUST_CONFIG_ENV]: loose },
    currentTimeMs: NOW,
  }), /must not be group- or world-writable/u);

  // A config without a registry cannot unlock production verification.
  const registryless = await write("no-registry.json", {
    schemaVersion: "8.0",
    expectedPolicySha256: "a".repeat(64),
    purpose: "target",
    expectedTarget: targetBinding(),
  });
  await assert.rejects(loadProductionHostTrustContext(evidenceRoot, ["target"], {
    environment: { [HOST_TRUST_CONFIG_ENV]: registryless },
    currentTimeMs: NOW,
  }), /requires an expectedSigners registry/u);

  // Synthetic trust is never accepted through the production path.
  const syntheticConfig = await write("synthetic-trust.json", { ...config, purpose: "synthetic-test" });
  await assert.rejects(loadProductionHostTrustContext(evidenceRoot, ["target"], {
    environment: { [HOST_TRUST_CONFIG_ENV]: syntheticConfig },
    currentTimeMs: NOW,
  }), /synthetic trust is unit-test-only/u);

  // A missing environment variable fails closed with no package default.
  await assert.rejects(loadProductionHostTrustContext(evidenceRoot, ["target"], {
    environment: {},
    currentTimeMs: NOW,
  }), new RegExp(`host must inject ${HOST_TRUST_CONFIG_ENV}`, "u"));
});

test("signRoleStatement is not part of the published evidence API surface", async () => {
  const api = await import("../src/evidence/index.mjs");
  assert.equal(api.signRoleStatement, undefined,
    "signing must not be reachable from the package entry point that also verifies");
  const internal = await import("../src/evidence/signing.mjs");
  assert.equal(typeof internal.signRoleStatement, "function");
});
