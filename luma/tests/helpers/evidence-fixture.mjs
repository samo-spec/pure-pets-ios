import { createPublicKey, generateKeyPairSync } from "node:crypto";
import { mkdir, writeFile } from "node:fs/promises";
import path from "node:path";

import {
  CATEGORY_DIMENSIONS,
  EVIDENCE_ROLE_REQUIREMENTS,
  REQUIRED_EVIDENCE_KINDS,
  NEXTGEN_V8_IDENTITY,
} from "../../src/evidence/contract.mjs";
import {
  bundleAttestationStatement,
  evidenceAttestationStatement,
} from "../../src/evidence/bundle.mjs";
import { categoryResultAttestationStatement } from "../../src/evidence/category-result.mjs";
import { sha256Bytes } from "../../src/evidence/primitives.mjs";
import { createHostTrustContext } from "../../src/evidence/trust.mjs";
import { signRoleStatement } from "../../src/evidence/signing.mjs";
import { encodeSyntheticScreenPng } from "./png.mjs";

const TOOL = Object.freeze({ name: "nextgen-v8-test-runner", version: "1.0.0" });

async function writeJson(root, relative, value) {
  const body = `${JSON.stringify(value, null, 2)}\n`;
  const absolute = path.join(root, ...relative.split("/"));
  await mkdir(path.dirname(absolute), { recursive: true });
  await writeFile(absolute, body);
  const buffer = Buffer.from(body);
  return { path: relative, sha256: sha256Bytes(buffer), bytes: buffer.length };
}

async function writeArtifact(root, relative, body, mediaType, capture = null, overrides = {}) {
  const replacedBody = overrides.artifactBytes?.(relative) ?? body;
  const replacedCapture = capture === null ? null : (overrides.captureFor?.(relative, capture) ?? capture);
  return writeArtifactExact(root, relative, replacedBody, mediaType, replacedCapture);
}

async function writeArtifactExact(root, relative, body, mediaType, capture) {
  const absolute = path.join(root, ...relative.split("/"));
  await mkdir(path.dirname(absolute), { recursive: true });
  await writeFile(absolute, body);
  const buffer = Buffer.from(body);
  return {
    id: path.basename(relative),
    path: relative,
    sha256: sha256Bytes(buffer),
    bytes: buffer.length,
    mediaType,
    capture,
  };
}

const MP4_STUB = Buffer.from("00000018667479706d703432000000006d70343269736f6d", "hex");

/**
 * V8 measures pixels, so fixtures must render measurable screens. Each seed
 * produces a structurally distinct composition; `layoutDirection: "rtl"` returns
 * a genuinely mirrored arrangement.
 */
function screen(seed, { colorScheme = "light", layoutDirection = "ltr" } = {}) {
  return encodeSyntheticScreenPng({ width: 390, height: 844, colorScheme, layoutDirection, seed });
}

/**
 * A machine-readable performance metrics document. V8 parses these numbers and
 * holds them to the refresh rate of the host-anchored capture device, so a
 * regression cannot be narrated away in prose.
 */
function performanceMetrics(target) {
  return {
    schemaVersion: "8.0",
    device: {
      id: target.device.id,
      model: target.device.model,
      osVersion: target.device.osVersion,
      refreshRateHz: 120,
    },
    scenarios: [
      {
        id: "primary-list-scroll",
        description: "Continuous flick scroll through the primary list at full row density on the connected device.",
        sampledFrames: 1_800,
        p50FrameMs: 4.1,
        p99FrameMs: 7.9,
        droppedFrames: 6,
        hitchTimeRatioPerSecond: 0.011,
        launchToFirstFrameMs: 620,
      },
      {
        id: "detail-presentation",
        description: "Presenting and interactively dismissing the detail sheet twelve consecutive times.",
        sampledFrames: 900,
        p50FrameMs: 4.6,
        p99FrameMs: 8.2,
        droppedFrames: 2,
        hitchTimeRatioPerSecond: 0.008,
        launchToFirstFrameMs: null,
      },
    ],
  };
}

function observation(kind, detail) {
  return `Synthetic schema fixture for evidence kind ${kind}: ${detail} This record exercises NextGen V8 parsing, hashing, capture binding, pixel measurement, and role attestation only, and never supports a product target claim.`;
}
const NATIVE_CAPTURE_KINDS_FOR_FIXTURE = new Set([
  "xcode-build",
  "test-run",
  "runtime-state",
  "recovery",
  "accessibility-runtime",
  "rtl-localization-runtime",
  "motion-runtime",
  "animation-runtime",
  "performance-profile",
]);
const REQUIRED_CHECKS_FOR_FIXTURE = Object.freeze({
  "product-dna": ["thirteen-field-product-dna"],
  "concept-selection": ["creative-director-selection", "anti-genericity-transplant-test", "first-render-critique"],
  "xcode-build": ["connected-physical-device", "xcode-default-derived-data"],
  "runtime-state": ["native-screen-capture", "state-coverage"],
  recovery: ["recovery-sequence"],
  "accessibility-runtime": ["assistive-technology-runtime"],
  "rtl-localization-runtime": ["arabic-rtl-native", "english-ltr-native"],
  "motion-runtime": ["motion-phase-capture", "motion-interruption", "reduce-motion-equivalent"],
  "animation-runtime": ["animation-phase-capture", "animation-cancellation"],
  "performance-profile": ["physical-device-frame-pacing"],
});

function capture(target, observedAt, overrides = {}) {
  return {
    deviceId: target.device.id,
    state: "synthetic-test-state",
    locale: "en-US",
    layoutDirection: "ltr",
    colorScheme: "light",
    contentSizeCategory: "large",
    reduceMotion: false,
    capturedAt: observedAt,
    ...overrides,
  };
}

async function artifactsForKind(root, kind, target, observedAt, overrides = {}) {
  const nativeCapture = capture(target, observedAt, { state: `${kind}-state` });
  const json = Buffer.from(`${JSON.stringify({ kind, synthetic: true, note: "Schema-only fixture; never target evidence." })}\n`);
  const write = (relative, body, mediaType, capture) => writeArtifact(root, relative, body, mediaType, capture, overrides);
  const text = `Synthetic ${kind} structure used only to test NextGen V8 parsing, hashing, binding, and attestation. It is never native target evidence.\n`;
  if (kind === "concept-selection") {
    return [
      await write(`artifacts/${kind}.json`, json, "application/json", nativeCapture),
      await write(`artifacts/${kind}-first.png`, screen(31), "image/png", capture(target, observedAt, { state: "first-render" })),
      await write(`artifacts/${kind}-corrected.png`, screen(47), "image/png", capture(target, observedAt, { state: "corrected-render" })),
    ];
  }
  if (kind === "runtime-state") {
    return [
      await write(`artifacts/${kind}-loaded.png`, screen(11), "image/png", capture(target, observedAt, { state: "list-loaded" })),
      await write(`artifacts/${kind}-empty.png`, screen(23, { colorScheme: "dark" }), "image/png", capture(target, observedAt, { state: "list-empty", colorScheme: "dark" })),
    ];
  }
  if (kind === "recovery") return [await write(`artifacts/${kind}.mp4`, MP4_STUB, "video/mp4", nativeCapture)];
  if (kind === "performance-profile") {
    return [await writeArtifact(
      root,
      `artifacts/${kind}.json`,
      Buffer.from(`${JSON.stringify(overrides.performanceMetrics?.(performanceMetrics(target)) ?? performanceMetrics(target), null, 2)}\n`),
      "application/json",
      nativeCapture,
    )];
  }
  if (kind === "rtl-localization-runtime") {
    // Same state, appearance, and content size in both directions so that the
    // mirroring gate has a comparable pair to measure.
    const shared = { state: "list-loaded", colorScheme: "light", contentSizeCategory: "large" };
    return [
      await write(`artifacts/${kind}-ar.png`, screen(59, { layoutDirection: "rtl" }), "image/png", capture(target, observedAt, { ...shared, locale: "ar", layoutDirection: "rtl" })),
      await write(`artifacts/${kind}-en.png`, screen(59, { layoutDirection: "ltr" }), "image/png", capture(target, observedAt, { ...shared, locale: "en", layoutDirection: "ltr" })),
    ];
  }
  if (["motion-runtime", "animation-runtime"].includes(kind)) {
    return [await write(`artifacts/${kind}.mp4`, MP4_STUB, "video/mp4", nativeCapture)];
  }
  if (["product-dna", "behavior-parity", "accessibility-runtime", "studio-handoff"].includes(kind)) {
    return [await writeArtifact(
      root,
      `artifacts/${kind}.json`,
      json,
      "application/json",
      NATIVE_CAPTURE_KINDS_FOR_FIXTURE.has(kind) ? nativeCapture : null,
    )];
  }
  return [await write(`artifacts/${kind}.txt`, text, "text/plain", nativeCapture)];
}

function attestation(role, statement, state, signedAt) {
  const key = state.keys[role];
  return {
    keyId: key.keyId,
    role,
    signedAt,
    signature: signRoleStatement({
      domain: state.domain,
      policySha256: state.policySha256,
      keyId: key.keyId,
      role,
      signedAt,
      statement,
      privateKey: key.privateKey,
    }),
  };
}

export async function createSyntheticEvidenceFixture(root, nowMs = Date.now(), options = {}) {
  const implementationOwnerId = options.implementationOwnerId ?? "implementation-owner";
  const creativeAuthorId = options.creativeAuthorId ?? "creative-author";
  const proofPrincipalId = options.proofPrincipalId ?? "proof-owner";
  const roles = ["implementation", "native-runner", "proof", "benchmark-runner", "benchmark-grader", "benchmark-proof"];
  const keys = Object.fromEntries(roles.map((role) => {
    const pair = generateKeyPairSync("ed25519");
    return [role, {
      keyId: `${role}-key`,
      principalId: role === "implementation"
        ? implementationOwnerId
        : role === "proof" ? proofPrincipalId : `${role}-owner`,
      privateKey: pair.privateKey,
      publicKeyPem: pair.publicKey.export({ type: "spki", format: "pem" }).toString("utf8"),
    }];
  }));
  const defaultObservedAt = new Date(nowMs - 10_000).toISOString();
  const timestamps = {
    issuedAt: new Date(nowMs - 60_000).toISOString(),
    runStartedAt: defaultObservedAt,
    capturedAt: defaultObservedAt,
    manifestObservedAt: defaultObservedAt,
    evidenceSignedAt: defaultObservedAt,
    bundleGeneratedAt: defaultObservedAt,
    bundleSignedAt: defaultObservedAt,
    resultGeneratedAt: defaultObservedAt,
    resultSignedAt: defaultObservedAt,
    ...options.timestamps,
  };
  const target = {
    runId: "run-nextgen-v8-synthetic",
    promptSha256: "1".repeat(64),
    subjectSha256: "2".repeat(64),
    repository: { commit: "abc123", worktreeSha256: "3".repeat(64) },
    device: {
      id: "physical-iphone-13-pro-max",
      model: "iPhone 13 Pro Max",
      kind: "physical",
      platform: "ios",
      osVersion: "18.0",
      connection: "connected",
    },
  };
  const policy = {
    schemaVersion: "8.0",
    identity: NEXTGEN_V8_IDENTITY,
    policyId: "synthetic-policy",
    issuedAt: timestamps.issuedAt,
    maxEvidenceAgeSeconds: 3600,
    maxFutureSkewSeconds: 5,
    synthetic: true,
    claimScope: "unit-test-only",
    allowedTools: [TOOL],
    keys: roles.map((role) => ({
      keyId: keys[role].keyId,
      role,
      principalId: keys[role].principalId,
      publicKeyPem: keys[role].publicKeyPem,
    })),
  };
  const policyFile = await writeJson(root, "policy.json", policy);
  const expectedSigners = roles.map((role) => ({
    keyId: keys[role].keyId,
    role,
    principalId: keys[role].principalId,
    publicKeySha256: sha256Bytes(
      createPublicKey(keys[role].publicKeyPem).export({ type: "spki", format: "der" }),
    ),
  }));
  const hostContext = createHostTrustContext({
    expectedPolicySha256: policyFile.sha256,
    purpose: "synthetic-test",
    currentTimeMs: nowMs,
    expectedTarget: target,
    expectedSigners,
    ...options.hostTrustOverrides,
  });
  const state = { keys, policySha256: policyFile.sha256, domain: "" };
  const criteriaByKind = Object.fromEntries(REQUIRED_EVIDENCE_KINDS.map((kind) => [kind, []]));
  for (const dimension of CATEGORY_DIMENSIONS) {
    for (const criterion of dimension.criteria) criteriaByKind[criterion.evidenceKinds[0]].push(criterion.id);
  }

  const evidence = [];
  for (const kind of REQUIRED_EVIDENCE_KINDS) {
    const artifacts = await artifactsForKind(root, kind, target, timestamps.capturedAt, options.overrides ?? {});
    const manifest = {
      schemaVersion: "8.0",
      identity: NEXTGEN_V8_IDENTITY,
      id: `evidence-${kind}`,
      kind,
      status: "pass",
      binding: { ...target, runId: target.runId, tool: TOOL, observedAt: timestamps.manifestObservedAt },
      criteria: criteriaByKind[kind].length ? criteriaByKind[kind] : [CATEGORY_DIMENSIONS[0].criteria[0].id],
      checks: [],
      artifacts,
    };
    // If a kind was not the first evidence kind for any criterion, claim one compatible criterion.
    if (!criteriaByKind[kind].length) {
      const compatible = CATEGORY_DIMENSIONS.flatMap((item) => item.criteria).find((item) => item.evidenceKinds.includes(kind));
      manifest.criteria = [compatible.id];
    }
    const checkIds = [`${kind}-artifact-check`, ...(REQUIRED_CHECKS_FOR_FIXTURE[kind] ?? [])];
    manifest.checks = checkIds.map((id) => ({
      id,
      status: "pass",
      artifactIds: artifacts.map((artifact) => artifact.id),
      criteria: [...manifest.criteria],
      observation: (options.overrides?.observationFor?.(kind, id)
        ?? observation(kind, `check ${id} confirmed the declared artifact bytes, capture binding, and measured appearance are mutually consistent.`)),
    }));
    const manifestFile = await writeJson(root, `manifests/${kind}.json`, manifest);
    const reference = {
      id: manifest.id,
      kind,
      path: manifestFile.path,
      sha256: manifestFile.sha256,
      bytes: manifestFile.bytes,
      implementationOwnerId,
      creativeAuthorId,
      attestations: [],
    };
    const statement = evidenceAttestationStatement(reference, manifest);
    state.domain = "swiftymax-nextgen-v10/evidence-manifest";
    reference.attestations = EVIDENCE_ROLE_REQUIREMENTS[kind]
      .map((role) => attestation(role, statement, state, timestamps.evidenceSignedAt));
    evidence.push(reference);
  }

  const bundle = {
    schemaVersion: "8.0",
    identity: NEXTGEN_V8_IDENTITY,
    synthetic: true,
    claimScope: "unit-test-only",
    generatedAt: timestamps.bundleGeneratedAt,
    implementationOwnerId,
    creativeAuthorId,
    policyPath: policyFile.path,
    run: { ...target, id: target.runId, startedAt: timestamps.runStartedAt },
    evidence,
    attestations: [],
  };
  const bundleStatement = bundleAttestationStatement(bundle);
  state.domain = "swiftymax-nextgen-v10/evidence-bundle";
  bundle.attestations = ["implementation", "proof"]
    .map((role) => attestation(role, bundleStatement, state, timestamps.bundleSignedAt));
  const bundleFile = await writeJson(root, "bundle.json", bundle);

  const dimensions = CATEGORY_DIMENSIONS.map((dimension) => ({
    id: dimension.id,
    criteria: dimension.criteria.map((criterion) => ({
      id: criterion.id,
      status: "pass",
      evidenceIds: evidence.filter((entry) => entry.kind === criterion.evidenceKinds[0]).map((entry) => entry.id),
    })),
  }));
  const result = {
    schemaVersion: "8.0",
    identity: NEXTGEN_V8_IDENTITY,
    synthetic: true,
    claimScope: "unit-test-only",
    generatedAt: timestamps.resultGeneratedAt,
    policyPath: policyFile.path,
    evidenceBundle: bundleFile,
    claimedScore: 1000,
    claimedInternalScore: 1000,
    dimensions,
    attestations: [],
  };
  const resultStatement = categoryResultAttestationStatement(result);
  state.domain = "swiftymax-nextgen-v10/category-result";
  result.attestations = [attestation("proof", resultStatement, state, timestamps.resultSignedAt)];
  const resultFile = await writeJson(root, "category-result.json", result);
  return {
    root,
    nowMs,
    hostContext,
    target,
    policyFile,
    bundleFile,
    resultFile,
    keys,
    expectedSigners,
    implementationOwnerId,
    creativeAuthorId,
    timestamps,
  };
}
