import { REQUIRED_BENCHMARK_PROOF_KINDS, NEXTGEN_V10_IDENTITY } from "./contract.mjs";
import {
  errorMessage,
  hasText,
  isRecord,
  isSha256,
  readRegularFile,
  readRegularJson,
  sameStringSet,
} from "./primitives.mjs";
import {
  assertHostTrustContext,
  isToolAllowed,
  loadAnchoredTrustPolicy,
  validateFreshTimestamp,
  verifyRoleAttestations,
} from "./trust.mjs";

const BUNDLE_KEYS = Object.freeze([
  "schemaVersion", "identity", "synthetic", "claimScope", "generatedAt", "policyPath",
  "benchmarkId", "mode", "prompt", "runs", "grades", "proofLayers", "attestations",
]);
const FILE_KEYS = Object.freeze(["path", "sha256", "bytes", "mediaType"]);
const PROMPT_KEYS = Object.freeze(["path", "sha256", "bytes"]);
const RUN_KEYS = Object.freeze([
  "id", "condition", "agentTier", "repetition", "sessionId", "promptSha256", "subjectSha256",
  "repository", "device", "tool", "observedAt", "output", "attestations",
]);
const GRADE_KEYS = Object.freeze(["id", "runId", "tool", "observedAt", "artifact", "attestations"]);
const GRADE_ARTIFACT_KEYS = Object.freeze(["schemaVersion", "runId", "condition", "score", "rationale"]);
const PROOF_KEYS = Object.freeze(["id", "kind", "tool", "observedAt", "artifact", "attestations"]);

function push(errors, condition, message) {
  if (!condition) errors.push(message);
}

function exactKeys(value, expected, label, errors) {
  if (!isRecord(value)) {
    errors.push(`${label} must be an object`);
    return false;
  }
  if (!sameStringSet(Object.keys(value), expected)) {
    errors.push(`${label} fields must be exactly: ${expected.join(", ")}`);
    return false;
  }
  return true;
}

function validIdentity(identity) {
  return isRecord(identity)
    && identity.internal === NEXTGEN_V10_IDENTITY.internal
    && identity.visible === NEXTGEN_V10_IDENTITY.visible
    && identity.version === NEXTGEN_V10_IDENTITY.version;
}

function sameRepository(actual, expected) {
  return isRecord(actual)
    && actual.commit === expected.commit
    && actual.worktreeSha256 === expected.worktreeSha256;
}

function sameDevice(actual, expected) {
  return isRecord(actual)
    && actual.id === expected.id
    && actual.model === expected.model
    && actual.kind === expected.kind
    && actual.platform === expected.platform
    && actual.osVersion === expected.osVersion
    && actual.connection === "connected";
}

async function verifyFileReference(root, reference, label, errors, expectedKeys = FILE_KEYS) {
  if (!exactKeys(reference, expectedKeys, label, errors)) return null;
  if (!hasText(reference.path, 1024)
    || !isSha256(reference.sha256)
    || !Number.isSafeInteger(reference.bytes)
    || reference.bytes < 1
    || (expectedKeys.includes("mediaType") && !hasText(reference.mediaType, 256))) {
    errors.push(`${label} requires path, SHA-256, positive bytes${expectedKeys.includes("mediaType") ? ", and mediaType" : ""}`);
    return null;
  }
  try {
    const file = await readRegularFile(root, reference.path);
    push(errors, file.sha256 === reference.sha256, `${label} hash mismatch`);
    push(errors, file.bytes === reference.bytes, `${label} byte count mismatch`);
    return file;
  } catch (error) {
    errors.push(`${label}: ${errorMessage(error)}`);
    return null;
  }
}

function validateBoundEnvironment(entry, expected, policyRecord, hostContext, label, errors) {
  push(errors, entry.promptSha256 === expected.promptSha256, `${label} prompt hash mismatch`);
  push(errors, entry.subjectSha256 === expected.subjectSha256, `${label} subject hash mismatch`);
  push(errors, sameRepository(entry.repository, expected.repository), `${label} repository binding mismatch`);
  push(errors, sameDevice(entry.device, expected.device), `${label} device binding mismatch`);
  push(errors, isToolAllowed(entry.tool, policyRecord), `${label} tool is not allowed by the anchored policy`);
  validateFreshTimestamp(entry.observedAt, policyRecord, hostContext, `${label} observedAt`, errors);
}

export function benchmarkRunAttestationStatement(benchmarkId, run) {
  return {
    type: "swiftymax-nextgen-v10-benchmark-run",
    benchmarkId,
    run: Object.fromEntries(Object.entries(run).filter(([key]) => key !== "attestations")),
  };
}

export function benchmarkGradeAttestationStatement(benchmarkId, grade, gradeArtifact) {
  return {
    type: "swiftymax-nextgen-v10-benchmark-grade",
    benchmarkId,
    grade: Object.fromEntries(Object.entries(grade).filter(([key]) => key !== "attestations")),
    gradeArtifact,
  };
}

export function benchmarkProofAttestationStatement(benchmarkId, proofLayer) {
  return {
    type: "swiftymax-nextgen-v10-benchmark-proof-layer",
    benchmarkId,
    proofLayer: Object.fromEntries(Object.entries(proofLayer).filter(([key]) => key !== "attestations")),
  };
}

export function benchmarkBundleAttestationStatement(bundle) {
  return {
    type: "swiftymax-nextgen-v10-benchmark-bundle",
    bundle: Object.fromEntries(Object.entries(bundle).filter(([key]) => key !== "attestations")),
  };
}

function failedBenchmark(errors, extras = {}) {
  return {
    valid: false,
    synthetic: false,
    releaseEligible: false,
    identicalPrompt: false,
    observedRuns: 0,
    matchedPairs: 0,
    grades: 0,
    proofLayers: 0,
    observedScoreDelta: null,
    universalEligible: false,
    universalBlockers: ["invalid-benchmark-bundle"],
    ...extras,
    errors,
  };
}

export async function verifyBenchmarkBundle(input, hostContext) {
  const errors = [];
  let context;
  try {
    context = assertHostTrustContext(hostContext, ["benchmark", "synthetic-test"]);
  } catch (error) {
    return failedBenchmark([errorMessage(error)]);
  }
  if (!isRecord(input) || !hasText(input.evidenceRoot, 8192)) {
    return failedBenchmark(["verifyBenchmarkBundle requires evidenceRoot and an optional bundlePath"]);
  }
  if (!context.expectedBenchmark) return failedBenchmark(["host trust context lacks an expected benchmark binding"]);
  const bundlePath = input.bundlePath ?? "benchmark.json";
  let bundleFile;
  try {
    bundleFile = await readRegularJson(input.evidenceRoot, bundlePath);
  } catch (error) {
    return failedBenchmark([`benchmark bundle: ${errorMessage(error)}`]);
  }
  const bundle = bundleFile.value;
  if (!exactKeys(bundle, BUNDLE_KEYS, "benchmark bundle", errors)) return failedBenchmark(errors);
  push(errors, bundle.schemaVersion === "8.0", "benchmark schemaVersion must be 8.0");
  push(errors, validIdentity(bundle.identity), "benchmark LUMA identity mismatch");
  push(errors, bundle.benchmarkId === context.expectedBenchmark.benchmarkId, "benchmark ID mismatch");
  push(errors, ["artifact-before-after", "isolated-model-a-b"].includes(bundle.mode), "benchmark mode is unsupported");
  const synthetic = bundle.synthetic === true && bundle.claimScope === "unit-test-only";
  if (context.purpose === "synthetic-test") push(errors, synthetic, "synthetic benchmark must be labeled synthetic and unit-test-only");
  else push(errors, bundle.synthetic === false && bundle.claimScope === "observed-sample-only",
    "production benchmark must be explicitly non-synthetic and observed-sample-only");
  push(errors, hasText(bundle.policyPath, 1024), "benchmark policyPath is required");

  let policyRecord;
  try {
    policyRecord = await loadAnchoredTrustPolicy(input.evidenceRoot, bundle.policyPath, context);
  } catch (error) {
    return failedBenchmark([...errors, `trust policy: ${errorMessage(error)}`], { synthetic });
  }
  validateFreshTimestamp(bundle.generatedAt, policyRecord, context, "benchmark generatedAt", errors);
  const promptFile = await verifyFileReference(input.evidenceRoot, bundle.prompt, "benchmark prompt", errors, PROMPT_KEYS);
  push(errors, bundle.prompt?.sha256 === context.expectedBenchmark.promptSha256, "benchmark prompt does not match host expectation");

  const runs = Array.isArray(bundle.runs) ? bundle.runs : [];
  push(errors, runs.length >= 2, "benchmark requires at least one baseline and one plugin run");
  const runIds = new Set();
  const sessionIds = new Set();
  const outputPaths = new Set();
  const outputHashes = new Set();
  const verifiedRuns = [];
  for (const [index, run] of runs.entries()) {
    const label = `benchmark run ${index}`;
    if (!exactKeys(run, RUN_KEYS, label, errors)) continue;
    push(errors, hasText(run.id, 256) && !runIds.has(run.id), `${label} requires a unique ID`);
    push(errors, ["baseline", "plugin"].includes(run.condition), `${label} condition must be baseline or plugin`);
    push(errors, hasText(run.agentTier, 256), `${label} agentTier is required`);
    push(errors, Number.isSafeInteger(run.repetition) && run.repetition >= 1, `${label} repetition must be positive`);
    push(errors, hasText(run.sessionId, 256) && !sessionIds.has(run.sessionId), `${label} requires a unique isolated sessionId`);
    if (hasText(run.id, 256)) runIds.add(run.id);
    if (hasText(run.sessionId, 256)) sessionIds.add(run.sessionId);
    validateBoundEnvironment(run, context.expectedBenchmark, policyRecord, context, label, errors);
    push(errors, run.promptSha256 === promptFile?.sha256, `${label} does not use the verified canonical prompt`);
    const output = await verifyFileReference(input.evidenceRoot, run.output, `${label} output`, errors);
    if (output) {
      push(errors, !outputPaths.has(output.relativePath), `${label} reuses an output path`);
      push(errors, !outputHashes.has(output.sha256), `${label} reuses copied output bytes`);
      outputPaths.add(output.relativePath);
      outputHashes.add(output.sha256);
    }
    const attestation = verifyRoleAttestations({
      attestations: run.attestations,
      requiredRoles: ["benchmark-runner", "benchmark-proof"],
      domain: "swiftymax-nextgen-v10/benchmark-run",
      statement: benchmarkRunAttestationStatement(bundle.benchmarkId, run),
      policyRecord,
      hostContext: context,
      label: `${label}.attestations`,
    });
    errors.push(...attestation.errors);
    if (attestation.principals["benchmark-runner"]
      && attestation.principals["benchmark-runner"] === attestation.principals["benchmark-proof"]) {
      errors.push(`${label} runner cannot attest benchmark proof`);
    }
    if (output && attestation.valid) verifiedRuns.push({
      ...run,
      outputSha256: output.sha256,
      runnerPrincipal: attestation.principals["benchmark-runner"],
      proofPrincipal: attestation.principals["benchmark-proof"],
    });
  }

  const runById = new Map(verifiedRuns.map((run) => [run.id, run]));
  const grades = Array.isArray(bundle.grades) ? bundle.grades : [];
  const gradeIds = new Set();
  const gradedRunIds = new Set();
  const verifiedGrades = new Map();
  for (const [index, grade] of grades.entries()) {
    const label = `benchmark grade ${index}`;
    if (!exactKeys(grade, GRADE_KEYS, label, errors)) continue;
    push(errors, hasText(grade.id, 256) && !gradeIds.has(grade.id), `${label} requires a unique ID`);
    push(errors, hasText(grade.runId, 256) && runById.has(grade.runId), `${label} references an unknown or invalid run`);
    push(errors, !gradedRunIds.has(grade.runId), `${label} duplicates a run grade`);
    gradeIds.add(grade.id);
    gradedRunIds.add(grade.runId);
    push(errors, isToolAllowed(grade.tool, policyRecord), `${label} tool is not allowed by the anchored policy`);
    validateFreshTimestamp(grade.observedAt, policyRecord, context, `${label} observedAt`, errors);
    const artifact = await verifyFileReference(input.evidenceRoot, grade.artifact, `${label} artifact`, errors);
    let gradeArtifact = null;
    if (artifact) {
      try {
        const parsed = JSON.parse(artifact.buffer.toString("utf8"));
        if (!exactKeys(parsed, GRADE_ARTIFACT_KEYS, `${label} artifact body`, errors)) continue;
        push(errors, parsed.schemaVersion === "8.0", `${label} artifact schemaVersion must be 8.0`);
        push(errors, parsed.runId === grade.runId, `${label} artifact run ID mismatch`);
        push(errors, parsed.condition === runById.get(grade.runId)?.condition, `${label} artifact condition mismatch`);
        push(errors, Number.isInteger(parsed.score) && parsed.score >= 0 && parsed.score <= 100, `${label} score must be an integer from 0 to 100`);
        push(errors, hasText(parsed.rationale, 4000), `${label} rationale is required`);
        gradeArtifact = parsed;
      } catch (error) {
        errors.push(`${label} artifact JSON: ${errorMessage(error)}`);
      }
    }
    if (!gradeArtifact) continue;
    const run = runById.get(grade.runId);
    const attestation = verifyRoleAttestations({
      attestations: grade.attestations,
      requiredRoles: ["benchmark-grader", "benchmark-proof"],
      domain: "swiftymax-nextgen-v10/benchmark-grade",
      statement: benchmarkGradeAttestationStatement(bundle.benchmarkId, grade, gradeArtifact),
      policyRecord,
      hostContext: context,
      forbiddenPrincipalsByRole: {
        "benchmark-grader": [run?.runnerPrincipal].filter(Boolean),
        "benchmark-proof": [run?.runnerPrincipal].filter(Boolean),
      },
      label: `${label}.attestations`,
    });
    errors.push(...attestation.errors);
    if (attestation.principals["benchmark-grader"]
      && attestation.principals["benchmark-grader"] === attestation.principals["benchmark-proof"]) {
      errors.push(`${label} grader cannot attest benchmark proof`);
    }
    if (attestation.valid) verifiedGrades.set(grade.runId, {
      ...gradeArtifact,
      graderPrincipal: attestation.principals["benchmark-grader"],
    });
  }
  push(errors, verifiedRuns.length > 0 && verifiedRuns.every((run) => verifiedGrades.has(run.id)),
    "every verified benchmark run requires one signed independent grade");

  const proofLayers = Array.isArray(bundle.proofLayers) ? bundle.proofLayers : [];
  const proofIds = new Set();
  const proofKinds = new Set();
  const verifiedProofKinds = new Set();
  for (const [index, proofLayer] of proofLayers.entries()) {
    const label = `benchmark proof layer ${index}`;
    if (!exactKeys(proofLayer, PROOF_KEYS, label, errors)) continue;
    push(errors, hasText(proofLayer.id, 256) && !proofIds.has(proofLayer.id), `${label} requires a unique ID`);
    push(errors, REQUIRED_BENCHMARK_PROOF_KINDS.includes(proofLayer.kind) && !proofKinds.has(proofLayer.kind),
      `${label} requires a unique supported proof kind`);
    proofIds.add(proofLayer.id);
    proofKinds.add(proofLayer.kind);
    push(errors, isToolAllowed(proofLayer.tool, policyRecord), `${label} tool is not allowed by the anchored policy`);
    validateFreshTimestamp(proofLayer.observedAt, policyRecord, context, `${label} observedAt`, errors);
    const artifact = await verifyFileReference(input.evidenceRoot, proofLayer.artifact, `${label} artifact`, errors);
    const attestation = verifyRoleAttestations({
      attestations: proofLayer.attestations,
      requiredRoles: ["native-runner", "benchmark-proof"],
      domain: "swiftymax-nextgen-v10/benchmark-proof-layer",
      statement: benchmarkProofAttestationStatement(bundle.benchmarkId, proofLayer),
      policyRecord,
      hostContext: context,
      label: `${label}.attestations`,
    });
    errors.push(...attestation.errors);
    if (attestation.principals["native-runner"]
      && attestation.principals["native-runner"] === attestation.principals["benchmark-proof"]) {
      errors.push(`${label} native runner cannot attest benchmark proof`);
    }
    if (artifact && attestation.valid) verifiedProofKinds.add(proofLayer.kind);
  }

  const bundleAttestation = verifyRoleAttestations({
    attestations: bundle.attestations,
    requiredRoles: ["benchmark-proof"],
    domain: "swiftymax-nextgen-v10/benchmark-bundle",
    statement: benchmarkBundleAttestationStatement(bundle),
    policyRecord,
    hostContext: context,
    label: "benchmark bundle attestations",
  });
  errors.push(...bundleAttestation.errors);

  const pairs = new Map();
  for (const run of verifiedRuns) {
    const key = `${run.agentTier}\0${run.repetition}`;
    const pair = pairs.get(key) || {};
    pair[run.condition] = run;
    pairs.set(key, pair);
  }
  const matchedPairs = [...pairs.values()].filter((pair) => pair.baseline && pair.plugin);
  push(errors, matchedPairs.length >= 1, "benchmark has no verified matched baseline/plugin pair");
  for (const pair of matchedPairs) {
    push(errors, pair.baseline.sessionId !== pair.plugin.sessionId, "matched baseline/plugin runs must use isolated sessions");
    push(errors, pair.baseline.outputSha256 !== pair.plugin.outputSha256, "matched baseline/plugin outputs are copied or identical");
  }

  const tiers = new Set(verifiedRuns.map((run) => run.agentTier));
  const repetitionsByTier = new Map();
  for (const run of verifiedRuns) {
    const repetitions = repetitionsByTier.get(run.agentTier) || new Set();
    repetitions.add(run.repetition);
    repetitionsByTier.set(run.agentTier, repetitions);
  }
  const universalChecks = {
    nonSynthetic: !synthetic && context.purpose === "benchmark",
    isolatedModelAB: bundle.mode === "isolated-model-a-b",
    threeAgentTiers: tiers.size >= 3,
    twoRepetitionsPerTier: tiers.size >= 3 && [...repetitionsByTier.values()].every((values) => values.size >= 2),
    sixIsolatedPairs: matchedPairs.length >= 6,
    gradeEveryRun: verifiedRuns.length === runs.length && verifiedRuns.every((run) => verifiedGrades.has(run.id)),
    nativeRuntimeProof: verifiedProofKinds.has("native-runtime"),
    nativeMotionProof: verifiedProofKinds.has("native-motion"),
    signedBundleProof: bundleAttestation.valid,
    hostAnchoredRunPlan: false,
    genuinelyBlindGradeAssignments: false,
    perRunNativeProofBindings: false,
  };
  const universalBlockers = Object.entries(universalChecks).filter(([, value]) => !value).map(([key]) => key);
  const mean = (values) => values.length === 0 ? null : values.reduce((sum, value) => sum + value, 0) / values.length;
  const baselineMean = mean(verifiedRuns
    .filter((run) => run.condition === "baseline" && verifiedGrades.has(run.id))
    .map((run) => verifiedGrades.get(run.id).score));
  const pluginMean = mean(verifiedRuns
    .filter((run) => run.condition === "plugin" && verifiedGrades.has(run.id))
    .map((run) => verifiedGrades.get(run.id).score));
  const valid = errors.length === 0;
  return {
    valid,
    synthetic,
    releaseEligible: valid && !synthetic && context.purpose === "benchmark",
    identicalPrompt: Boolean(promptFile)
      && promptFile.sha256 === context.expectedBenchmark.promptSha256
      && verifiedRuns.length === runs.length,
    observedRuns: verifiedRuns.length,
    matchedPairs: matchedPairs.length,
    grades: verifiedGrades.size,
    proofLayers: verifiedProofKinds.size,
    observedScoreDelta: baselineMean === null || pluginMean === null ? null : Number((pluginMean - baselineMean).toFixed(2)),
    // Observed benchmark evidence cannot by itself prove universal consistency.
    // LUMA intentionally keeps this locked until a future host-anchored run plan,
    // sealed blind-grade assignments, and per-run native proof contract exists.
    universalEligible: false,
    universalChecks,
    universalBlockers,
    bundleSha256: bundleFile.sha256,
    bundleBytes: bundleFile.bytes,
    policySha256: policyRecord.policySha256,
    errors,
  };
}
