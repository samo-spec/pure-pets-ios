import {
  createPublicKey,
  verify as ed25519Verify,
} from "node:crypto";

import { TRUST_ROLES, NEXTGEN_V10_IDENTITY } from "./contract.mjs";
import {
  canonicalJson,
  errorMessage,
  hasText,
  isRecord,
  isSha256,
  isStrictIsoTimestamp,
  readRegularJson,
  sha256Bytes,
} from "./primitives.mjs";

const HOST_CONTEXT_BRAND = Symbol("swiftymax-nextgen-v10-host-trust-context");
const PURPOSES = new Set(["target", "benchmark", "synthetic-test", "supreme-target"]);
const DEVICE_KINDS = new Set(["physical", "simulator", "mac-host"]);
const CREATIVE_MODES = new Set(["implement", "redesign", "refactor", "review", "animate", "audit", "spec"]);

/**
 * Freshness windows are supplied by the trust policy but bounded here. V5 let a
 * policy declare an arbitrarily large evidence age, which made staleness
 * detection vacuous; V8 caps both windows in code so a policy cannot widen them.
 */
export const MAX_EVIDENCE_AGE_CEILING_SECONDS = 86_400;
export const MAX_FUTURE_SKEW_CEILING_SECONDS = 120;

/**
 * Minimum number of distinct principals a host signer registry must name for
 * production purposes. Implementation, native runtime, and proof cannot collapse
 * into one actor.
 */
export const MINIMUM_REGISTRY_PRINCIPALS = 2;

function requireCreativeScope(scope) {
  if (!isRecord(scope)
    || !CREATIVE_MODES.has(scope.mode)
    || typeof scope.materialChange !== "boolean"
    || Object.keys(scope).length !== 2) {
    throw new Error("expectedCreativeScope must contain exactly a supported mode and boolean materialChange");
  }
  return Object.freeze({ mode: scope.mode, materialChange: scope.materialChange });
}

function requireBinding(binding, label, allowAndroid = false) {
  if (!isRecord(binding)) throw new Error(`${label} binding is required`);
  for (const field of ["promptSha256", "subjectSha256"]) {
    if (!isSha256(binding[field])) throw new Error(`${label}.${field} must be SHA-256`);
  }
  if (label === "target" && !hasText(binding.runId, 256)) throw new Error("target.runId is required");
  if (label === "benchmark" && !hasText(binding.benchmarkId, 256)) throw new Error("benchmark.benchmarkId is required");
  if (!isRecord(binding.repository)
    || !hasText(binding.repository.commit, 128)
    || !isSha256(binding.repository.worktreeSha256)) {
    throw new Error(`${label}.repository requires commit and worktreeSha256`);
  }
  if (!isRecord(binding.device)
    || !hasText(binding.device.id, 256)
    || !DEVICE_KINDS.has(binding.device.kind)
    || !["ios", "ipados", "macos", ...(allowAndroid ? ["android"] : [])].includes(binding.device.platform)
    || !hasText(binding.device.model, 256)
    || !hasText(binding.device.osVersion, 128)
    || binding.device.connection !== "connected") {
    throw new Error(`${label}.device requires id, model, kind, Apple platform, osVersion, and connection=connected`);
  }
  if (["ios", "ipados", "android"].includes(binding.device.platform) && binding.device.kind !== "physical") {
    throw new Error(`${label}.device must be a physically connected iPhone or iPad; simulator evidence is forbidden`);
  }
  if (binding.device.platform === "macos" && !["physical", "mac-host"].includes(binding.device.kind)) {
    throw new Error(`${label}.device must be the physical Mac host for macOS evidence`);
  }
  return Object.freeze({
    ...(label === "target" ? { runId: binding.runId } : { benchmarkId: binding.benchmarkId }),
    promptSha256: binding.promptSha256,
    subjectSha256: binding.subjectSha256,
    repository: Object.freeze({ ...binding.repository }),
    device: Object.freeze({ ...binding.device }),
  });
}

/**
 * Validates the host-supplied signer registry. Because this arrives through the
 * host trust config — which must live outside the evidence root — the bundle can
 * no longer mint the keys that will be used to judge it.
 */
function requireSignerRegistry(signers, purpose) {
  if (!Array.isArray(signers) || signers.length === 0) {
    throw new Error("expectedSigners must be a non-empty host-anchored signer registry");
  }
  if (signers.length > 32) throw new Error("expectedSigners must contain at most 32 entries");
  const byKeyId = new Map();
  const fingerprints = new Set();
  const principalsByRole = new Map();
  for (const [index, entry] of signers.entries()) {
    if (!isRecord(entry)
      || !hasText(entry.keyId, 256)
      || !TRUST_ROLES.includes(entry.role)
      || !hasText(entry.principalId, 256)
      || !isSha256(entry.publicKeySha256)
      || Object.keys(entry).length !== 4) {
      throw new Error(`expectedSigners[${index}] must contain exactly keyId, role, principalId, and publicKeySha256`);
    }
    if (byKeyId.has(entry.keyId)) throw new Error(`expectedSigners contains a duplicate keyId: ${entry.keyId}`);
    if (fingerprints.has(entry.publicKeySha256)) {
      throw new Error(`expectedSigners reuses one public key for more than one entry: ${entry.keyId}`);
    }
    byKeyId.set(entry.keyId, Object.freeze({ ...entry }));
    fingerprints.add(entry.publicKeySha256);
    const principals = principalsByRole.get(entry.role) ?? new Set();
    principals.add(entry.principalId);
    principalsByRole.set(entry.role, principals);
  }
  const distinctPrincipals = new Set([...byKeyId.values()].map((entry) => entry.principalId));
  if (purpose !== "synthetic-test" && distinctPrincipals.size < MINIMUM_REGISTRY_PRINCIPALS) {
    throw new Error(`expectedSigners must name at least ${MINIMUM_REGISTRY_PRINCIPALS} distinct principals; one actor cannot hold every role`);
  }
  const implementationPrincipals = principalsByRole.get("implementation") ?? new Set();
  const proofPrincipals = principalsByRole.get("proof") ?? new Set();
  for (const principal of proofPrincipals) {
    if (implementationPrincipals.has(principal)) {
      throw new Error(`expectedSigners assigns proof and implementation to the same principal: ${principal}`);
    }
  }
  return Object.freeze(byKeyId);
}

export function createHostTrustContext(options) {
  if (!isRecord(options)) throw new Error("host trust options are required");
  if (!isSha256(options.expectedPolicySha256)) {
    throw new Error("host-injected expectedPolicySha256 is required; no package or bundle default is permitted");
  }
  if (!PURPOSES.has(options.purpose)) throw new Error("host trust purpose must be target, benchmark, or synthetic-test");
  const currentTimeMs = options.currentTimeMs ?? Date.now();
  if (!Number.isSafeInteger(currentTimeMs) || currentTimeMs < 0) throw new Error("currentTimeMs must be a non-negative safe integer");
  if (options.purpose !== "synthetic-test" && options.expectedSigners === undefined) {
    throw new Error("production host trust requires an expectedSigners registry supplied outside the evidence bundle");
  }
  const context = {
    expectedPolicySha256: options.expectedPolicySha256,
    purpose: options.purpose,
    currentTimeMs,
    expectedSigners: options.expectedSigners === undefined
      ? null
      : requireSignerRegistry(options.expectedSigners, options.purpose),
    expectedTarget: options.expectedTarget ? requireBinding(options.expectedTarget, "target", options.purpose === "supreme-target" || options.purpose === "synthetic-test") : null,
    expectedBenchmark: options.expectedBenchmark ? requireBinding(options.expectedBenchmark, "benchmark") : null,
    expectedCreativeScope: options.expectedCreativeScope
      ? requireCreativeScope(options.expectedCreativeScope)
      : null,
  };
  if (["target","supreme-target"].includes(options.purpose) && !context.expectedTarget) throw new Error("target host trust requires expectedTarget");
  if (options.purpose === "benchmark" && !context.expectedBenchmark) throw new Error("benchmark host trust requires expectedBenchmark");
  if (options.purpose === "synthetic-test" && !context.expectedTarget && !context.expectedBenchmark) {
    throw new Error("synthetic-test host trust requires an expected target or benchmark binding");
  }
  Object.defineProperty(context, HOST_CONTEXT_BRAND, { value: true, enumerable: false });
  return Object.freeze(context);
}

export function assertHostTrustContext(context, acceptedPurposes) {
  if (!context || context[HOST_CONTEXT_BRAND] !== true) {
    throw new Error("a host-created trust context is required");
  }
  if (acceptedPurposes && !acceptedPurposes.includes(context.purpose)) {
    throw new Error(`host trust purpose ${context.purpose} is not valid for this verifier`);
  }
  return context;
}

function keyFingerprint(publicKey) {
  return sha256Bytes(publicKey.export({ type: "spki", format: "der" }));
}

function parseCanonicalPublicKeyPem(value, keyId) {
  if (typeof value !== "string" || value.length < 64 || value.length > 16_384) {
    throw new Error(`trust policy key ${keyId} publicKeyPem must be a bounded canonical SPKI PEM string`);
  }
  if (/\r|[\u0000-\u0009\u000b-\u001f\u007f]/u.test(value)
    || !value.startsWith("-----BEGIN PUBLIC KEY-----\n")
    || !value.endsWith("-----END PUBLIC KEY-----\n")) {
    throw new Error(`trust policy key ${keyId} publicKeyPem must use canonical LF-only SPKI PEM`);
  }
  const publicKey = createPublicKey(value);
  if (publicKey.asymmetricKeyType !== "ed25519") throw new Error(`trust policy key ${keyId} must be Ed25519`);
  const canonicalPem = publicKey.export({ type: "spki", format: "pem" }).toString("utf8");
  if (canonicalPem !== value) throw new Error(`trust policy key ${keyId} publicKeyPem is not canonical SPKI PEM`);
  return publicKey;
}

function parsePolicyKey(value, index) {
  if (!isRecord(value)
    || !hasText(value.keyId, 256)
    || !TRUST_ROLES.includes(value.role)
    || !hasText(value.principalId, 256)
    || typeof value.publicKeyPem !== "string") {
    throw new Error(`trust policy key ${index} requires keyId, role, principalId, and publicKeyPem`);
  }
  const publicKey = parseCanonicalPublicKeyPem(value.publicKeyPem, value.keyId);
  return Object.freeze({
    keyId: value.keyId,
    role: value.role,
    principalId: value.principalId,
    publicKey,
    fingerprint: keyFingerprint(publicKey),
  });
}

function validatePolicyShape(policy, context) {
  if (policy.schemaVersion !== "8.0" && policy.schemaVersion !== "9.0") throw new Error("trust policy schemaVersion must be 8.0 or 9.0");
  if (policy.identity?.internal !== NEXTGEN_V10_IDENTITY.internal
    || policy.identity?.visible !== NEXTGEN_V10_IDENTITY.visible
    || policy.identity?.version !== NEXTGEN_V10_IDENTITY.version) {
    throw new Error("trust policy LUMA identity mismatch");
  }
  if (!hasText(policy.policyId, 256)) throw new Error("trust policy policyId is required");
  if (!isStrictIsoTimestamp(policy.issuedAt)) throw new Error("trust policy issuedAt must be a canonical ISO timestamp");
  if (policy.expiresAt !== undefined && !isStrictIsoTimestamp(policy.expiresAt)) {
    throw new Error("trust policy expiresAt must be a canonical ISO timestamp");
  }
  if (!Number.isSafeInteger(policy.maxEvidenceAgeSeconds) || policy.maxEvidenceAgeSeconds < 1) {
    throw new Error("trust policy maxEvidenceAgeSeconds must be a positive safe integer");
  }
  if (policy.maxEvidenceAgeSeconds > MAX_EVIDENCE_AGE_CEILING_SECONDS) {
    throw new Error(`trust policy maxEvidenceAgeSeconds must not exceed the ${MAX_EVIDENCE_AGE_CEILING_SECONDS}-second ceiling enforced by LUMA`);
  }
  if (!Number.isSafeInteger(policy.maxFutureSkewSeconds) || policy.maxFutureSkewSeconds < 0) {
    throw new Error("trust policy maxFutureSkewSeconds must be a non-negative safe integer");
  }
  if (policy.maxFutureSkewSeconds > MAX_FUTURE_SKEW_CEILING_SECONDS) {
    throw new Error(`trust policy maxFutureSkewSeconds must not exceed the ${MAX_FUTURE_SKEW_CEILING_SECONDS}-second ceiling enforced by LUMA`);
  }
  const synthetic = policy.synthetic === true && policy.claimScope === "unit-test-only";
  if (context.purpose === "synthetic-test" && !synthetic) {
    throw new Error("synthetic-test trust policy must be labeled synthetic and unit-test-only");
  }
  if (context.purpose !== "synthetic-test" && (policy.synthetic !== false || policy.claimScope !== "production-evidence")) {
    throw new Error("production trust policy must be explicitly non-synthetic production evidence");
  }
  const now = context.currentTimeMs;
  const issuedAt = Date.parse(policy.issuedAt);
  if (issuedAt > now + policy.maxFutureSkewSeconds * 1000) throw new Error("trust policy is issued in the future");
  if (policy.expiresAt !== undefined && Date.parse(policy.expiresAt) < now) throw new Error("trust policy has expired");
  if (!Array.isArray(policy.allowedTools) || policy.allowedTools.length === 0) {
    throw new Error("trust policy requires at least one allowed tool");
  }
  const allowedTools = new Set();
  for (const [index, tool] of policy.allowedTools.entries()) {
    if (!isRecord(tool) || !hasText(tool.name, 256) || !hasText(tool.version, 128)) {
      throw new Error(`trust policy tool ${index} requires name and version`);
    }
    const token = `${tool.name}\0${tool.version}`;
    if (allowedTools.has(token)) throw new Error(`duplicate trust policy tool: ${tool.name} ${tool.version}`);
    allowedTools.add(token);
  }
  if (!Array.isArray(policy.keys) || policy.keys.length === 0) throw new Error("trust policy requires Ed25519 keys");
  const keys = new Map();
  const fingerprints = new Set();
  for (const [index, rawKey] of policy.keys.entries()) {
    const key = parsePolicyKey(rawKey, index);
    if (keys.has(key.keyId)) throw new Error(`duplicate trust policy keyId: ${key.keyId}`);
    if (fingerprints.has(key.fingerprint)) throw new Error(`duplicate trust policy public key: ${key.keyId}`);
    keys.set(key.keyId, key);
    fingerprints.add(key.fingerprint);
  }

  // The registry is the root of trust. A bundle-resident key is only usable when
  // the host independently declared its identity, role, and exact SPKI digest.
  if (context.expectedSigners) {
    for (const [keyId, key] of keys) {
      const expected = context.expectedSigners.get(keyId);
      if (!expected) {
        throw new Error(`trust policy key ${keyId} is not present in the host-anchored signer registry`);
      }
      if (expected.role !== key.role) {
        throw new Error(`trust policy key ${keyId} claims role ${key.role} but the host registry binds it to ${expected.role}`);
      }
      if (expected.principalId !== key.principalId) {
        throw new Error(`trust policy key ${keyId} claims principal ${key.principalId} but the host registry binds it to ${expected.principalId}`);
      }
      if (expected.publicKeySha256 !== key.fingerprint) {
        throw new Error(`trust policy key ${keyId} does not match the host-anchored public key digest`);
      }
    }
  } else if (context.purpose !== "synthetic-test") {
    throw new Error("production trust policy verification requires a host-anchored signer registry");
  }
  return { allowedTools, keys };
}

export async function loadAnchoredTrustPolicy(evidenceRoot, policyPath, hostContext) {
  const context = assertHostTrustContext(hostContext);
  const file = await readRegularJson(evidenceRoot, policyPath, { maximumBytes: 1024 * 1024 });
  if (file.sha256 !== context.expectedPolicySha256) {
    throw new Error("trust policy hash does not match the host-injected expected policy SHA-256");
  }
  const parsed = validatePolicyShape(file.value, context);
  return Object.freeze({
    policy: file.value,
    policySha256: file.sha256,
    policyPath: file.relativePath,
    allowedTools: parsed.allowedTools,
    keys: parsed.keys,
    synthetic: file.value.synthetic === true,
  });
}

export function validateFreshTimestamp(value, policyRecord, hostContext, label, errors = []) {
  const context = assertHostTrustContext(hostContext);
  if (!isStrictIsoTimestamp(value)) {
    errors.push(`${label} must be a canonical ISO timestamp`);
    return false;
  }
  const timestamp = Date.parse(value);
  const futureLimit = context.currentTimeMs + policyRecord.policy.maxFutureSkewSeconds * 1000;
  const staleLimit = context.currentTimeMs - policyRecord.policy.maxEvidenceAgeSeconds * 1000;
  const added = [];
  if (timestamp > futureLimit) added.push(`${label} is in the future`);
  if (timestamp < staleLimit) added.push(`${label} is stale`);
  if (timestamp < Date.parse(policyRecord.policy.issuedAt)) added.push(`${label} predates the anchored trust policy`);
  errors.push(...added);
  return added.length === 0;
}

export function isToolAllowed(tool, policyRecord) {
  return isRecord(tool)
    && hasText(tool.name, 256)
    && hasText(tool.version, 128)
    && policyRecord.allowedTools.has(`${tool.name}\0${tool.version}`);
}

export function roleSignaturePayload({ domain, policySha256, keyId, role, signedAt, statement }) {
  if (!hasText(domain, 256) || !isSha256(policySha256) || !hasText(keyId, 256)
    || !TRUST_ROLES.includes(role) || !isStrictIsoTimestamp(signedAt) || !isRecord(statement)) {
    throw new Error("role signature payload fields are invalid");
  }
  return Buffer.from(canonicalJson({
    domain,
    identity: NEXTGEN_V10_IDENTITY,
    keyId,
    policySha256,
    role,
    signedAt,
    statement,
  }), "utf8");
}

function decodeEd25519Signature(value) {
  if (!hasText(value, 256) || !/^[A-Za-z0-9+/]+={0,2}$/u.test(value)) throw new Error("signature must be canonical base64");
  const buffer = Buffer.from(value, "base64");
  if (buffer.length !== 64 || buffer.toString("base64") !== value) throw new Error("signature must be a 64-byte Ed25519 signature");
  return buffer;
}

export function verifyRoleAttestations({
  attestations,
  requiredRoles,
  domain,
  statement,
  policyRecord,
  hostContext,
  implementationOwnerId = null,
  requiredPrincipalByRole = {},
  forbiddenPrincipalsByRole = {},
  label = "attestations",
}) {
  const errors = [];
  if (!Array.isArray(attestations)) {
    return { valid: false, errors: [`${label} must be an array`], principals: {}, validRoles: [] };
  }
  const expectedRoles = new Set(requiredRoles);
  if (expectedRoles.size !== requiredRoles.length || requiredRoles.some((role) => !TRUST_ROLES.includes(role))) {
    throw new Error("verifier requiredRoles are invalid");
  }
  const principals = {};
  const validRoles = new Set();
  const seenRoles = new Set();
  for (const [index, attestation] of attestations.entries()) {
    const itemLabel = `${label}[${index}]`;
    if (!isRecord(attestation)
      || !hasText(attestation.keyId, 256)
      || !TRUST_ROLES.includes(attestation.role)
      || !isStrictIsoTimestamp(attestation.signedAt)) {
      errors.push(`${itemLabel} requires keyId, role, signedAt, and signature`);
      continue;
    }
    if (!expectedRoles.has(attestation.role)) {
      errors.push(`${itemLabel} has an unexpected role: ${attestation.role}`);
      continue;
    }
    if (seenRoles.has(attestation.role)) {
      errors.push(`${label} contains duplicate role: ${attestation.role}`);
      continue;
    }
    seenRoles.add(attestation.role);
    const key = policyRecord.keys.get(attestation.keyId);
    if (!key || key.role !== attestation.role) {
      errors.push(`${itemLabel} is not anchored to a policy key with role ${attestation.role}`);
      continue;
    }
    const timestampErrors = [];
    validateFreshTimestamp(attestation.signedAt, policyRecord, hostContext, `${itemLabel}.signedAt`, timestampErrors);
    errors.push(...timestampErrors);
    if (requiredPrincipalByRole[attestation.role]
      && key.principalId !== requiredPrincipalByRole[attestation.role]) {
      errors.push(`${itemLabel} principal does not match the required ${attestation.role} owner`);
      continue;
    }
    // Nullish entries are dropped deliberately: a forbidden set holding
    // undefined matches nothing and would turn the self-attestation guard into a
    // no-op without any visible failure.
    const forbidden = new Set(
      (forbiddenPrincipalsByRole[attestation.role] || []).filter((principal) => typeof principal === "string"),
    );
    if ((attestation.role === "proof" || attestation.role === "benchmark-proof")
      && typeof implementationOwnerId === "string") forbidden.add(implementationOwnerId);
    if (forbidden.has(key.principalId)) {
      errors.push(`${itemLabel} is self-attested by forbidden principal ${key.principalId}`);
      continue;
    }
    try {
      const signature = decodeEd25519Signature(attestation.signature);
      const payload = roleSignaturePayload({
        domain,
        policySha256: policyRecord.policySha256,
        keyId: attestation.keyId,
        role: attestation.role,
        signedAt: attestation.signedAt,
        statement,
      });
      if (!ed25519Verify(null, payload, key.publicKey, signature)) {
        errors.push(`${itemLabel} has an invalid Ed25519 signature`);
        continue;
      }
      validRoles.add(attestation.role);
      principals[attestation.role] = key.principalId;
    } catch (error) {
      errors.push(`${itemLabel}: ${errorMessage(error)}`);
    }
  }
  for (const role of requiredRoles) {
    if (!validRoles.has(role)) errors.push(`${label} requires a valid ${role} signature`);
  }
  return {
    valid: errors.length === 0,
    errors,
    principals,
    validRoles: [...validRoles].sort(),
  };
}
