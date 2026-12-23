import {
  CATEGORY_CRITERIA,
  EVIDENCE_ROLE_REQUIREMENTS,
  REQUIRED_EVIDENCE_KINDS,
  REQUIRED_NATIVE_EVIDENCE_KINDS,
  NEXTGEN_V10_IDENTITY,
} from "./contract.mjs";
import {
  errorMessage,
  hasSubstantiveText,
  hasText,
  isRecord,
  isSha256,
  readRegularFile,
  readRegularJson,
  sameStringSet,
} from "./primitives.mjs";
import { verifyPerformanceMetrics } from "../core/performance-policy.mjs";
import {
  APPEARANCE_SENSITIVE_EVIDENCE_KINDS,
  VISUAL_METRICS_POLICY,
  appearanceContradictions,
  measurePngCapture,
  mirrorContradictions,
  perceptualDistinctnessContradictions,
} from "../core/visual-metrics-policy.mjs";
import {
  assertHostTrustContext,
  isToolAllowed,
  loadAnchoredTrustPolicy,
  validateFreshTimestamp,
  verifyRoleAttestations,
} from "./trust.mjs";

const BUNDLE_KEYS = Object.freeze([
  "schemaVersion",
  "identity",
  "synthetic",
  "claimScope",
  "generatedAt",
  "implementationOwnerId",
  "creativeAuthorId",
  "policyPath",
  "run",
  "evidence",
  "attestations",
]);
const EVIDENCE_REFERENCE_KEYS = Object.freeze([
  "id",
  "kind",
  "path",
  "sha256",
  "bytes",
  "implementationOwnerId",
  "creativeAuthorId",
  "attestations",
]);
const MANIFEST_KEYS = Object.freeze([
  "schemaVersion",
  "identity",
  "id",
  "kind",
  "status",
  "binding",
  "criteria",
  "checks",
  "artifacts",
]);
const ARTIFACT_KEYS = Object.freeze(["id", "path", "sha256", "bytes", "mediaType", "capture"]);
const CHECK_KEYS = Object.freeze(["id", "status", "artifactIds", "criteria", "observation"]);
const CRITERION_BY_ID = new Map(CATEGORY_CRITERIA.map((item) => [item.id, item]));
const NATIVE_CAPTURE_KINDS = new Set(REQUIRED_NATIVE_EVIDENCE_KINDS);
const REQUIRED_CHECKS_BY_KIND = Object.freeze({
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
const REQUIRED_MEDIA_GROUPS_BY_KIND = Object.freeze({
  "product-dna": [{ mediaTypes: ["application/json"], minimum: 1 }],
  "concept-selection": [
    { mediaTypes: ["application/json"], minimum: 1 },
    { mediaTypes: ["image/png"], minimum: 2 },
  ],
  "behavior-parity": [{ mediaTypes: ["application/json", "text/markdown"], minimum: 1 }],
  "native-source": [{ mediaTypes: ["text/plain", "text/markdown", "application/json"], minimum: 1 }],
  "xcode-build": [{ mediaTypes: ["text/plain", "application/json"], minimum: 1 }],
  "test-run": [{ mediaTypes: ["text/plain", "application/json"], minimum: 1 }],
  "runtime-state": [{ mediaTypes: ["image/png"], minimum: 1 }],
  recovery: [{ mediaTypes: ["image/png", "video/mp4", "video/quicktime"], minimum: 1 }],
  "accessibility-runtime": [{ mediaTypes: ["application/json", "video/mp4", "video/quicktime"], minimum: 1 }],
  "rtl-localization-runtime": [{ mediaTypes: ["image/png"], minimum: 2 }],
  "motion-runtime": [{ mediaTypes: ["video/mp4", "video/quicktime"], minimum: 1 }],
  "animation-runtime": [{ mediaTypes: ["video/mp4", "video/quicktime"], minimum: 1 }],
  "performance-profile": [{ mediaTypes: ["application/json"], minimum: 1 }],
  "studio-handoff": [{ mediaTypes: ["application/json", "text/markdown"], minimum: 1 }],
});
/**
 * V5 accepted a 24-character free-text observation as an "artifact-backed
 * semantic check", and never applied its own placeholder detector on the
 * certification path. V8 uses the substantive-text gate with a materially higher
 * floor so a criterion cannot pass on a sentence fragment.
 */
export const MINIMUM_CHECK_OBSERVATION_LENGTH = 120;
export const MINIMUM_CHECK_OBSERVATION_TOKENS = 12;

const APPEARANCE_SENSITIVE_KINDS = new Set(APPEARANCE_SENSITIVE_EVIDENCE_KINDS);
const APPEARANCE_KIND_ALIASES = Object.freeze({
  "accessibility-runtime": "accessibility",
  "rtl-localization-runtime": "rtl-localization",
  recovery: "recovery-interruption",
});

const CAPTURE_KEYS = Object.freeze([
  "deviceId",
  "state",
  "locale",
  "layoutDirection",
  "colorScheme",
  "contentSizeCategory",
  "reduceMotion",
  "capturedAt",
]);

function addError(state, category, message) {
  state.errors.push(message);
  state[category].push(message);
}

function exactKeys(value, expected, label, state, category = "schemaErrors") {
  if (!isRecord(value)) {
    addError(state, category, `${label} must be an object`);
    return false;
  }
  const actual = Object.keys(value);
  if (!sameStringSet(actual, expected)) {
    addError(state, category, `${label} fields must be exactly: ${expected.join(", ")}`);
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

function validateRun(run, expected, policyRecord, hostContext, state) {
  if (!isRecord(run)) {
    addError(state, "bindingErrors", "bundle run binding is required");
    return;
  }
  if (run.id !== expected.runId) addError(state, "bindingErrors", "bundle run ID mismatch");
  if (run.promptSha256 !== expected.promptSha256) addError(state, "bindingErrors", "bundle prompt hash mismatch");
  if (run.subjectSha256 !== expected.subjectSha256) addError(state, "bindingErrors", "bundle subject hash mismatch");
  if (!sameRepository(run.repository, expected.repository)) addError(state, "bindingErrors", "bundle repository binding mismatch");
  if (!sameDevice(run.device, expected.device)) addError(state, "bindingErrors", "bundle device binding mismatch");
  const timestampErrors = [];
  validateFreshTimestamp(run.startedAt, policyRecord, hostContext, "bundle run startedAt", timestampErrors);
  for (const error of timestampErrors) addError(state, "staleErrors", error);
}

function validateTimestampNotBefore(value, minimum, valueLabel, minimumLabel, state) {
  const valueMs = Date.parse(value);
  const minimumMs = Date.parse(minimum);
  if (Number.isFinite(valueMs) && Number.isFinite(minimumMs) && valueMs < minimumMs) {
    addError(state, "staleErrors", `${valueLabel} must not be before ${minimumLabel}`);
  }
}

function validateTimestampNotAfter(value, maximum, valueLabel, maximumLabel, state) {
  const valueMs = Date.parse(value);
  const maximumMs = Date.parse(maximum);
  if (Number.isFinite(valueMs) && Number.isFinite(maximumMs) && valueMs > maximumMs) {
    addError(state, "staleErrors", `${valueLabel} must not be after ${maximumLabel}`);
  }
}

function validateAttestationsNotBefore(attestations, minimum, label, minimumLabel, state) {
  if (!Array.isArray(attestations)) return;
  for (const [index, attestation] of attestations.entries()) {
    if (!isRecord(attestation)) continue;
    validateTimestampNotBefore(
      attestation.signedAt,
      minimum,
      `${label}[${index}].signedAt`,
      minimumLabel,
      state,
    );
  }
}

function validateManifestBinding(binding, expected, policyRecord, hostContext, label, state) {
  if (!isRecord(binding)) {
    addError(state, "bindingErrors", `${label} binding is required`);
    return;
  }
  if (binding.runId !== expected.runId) addError(state, "bindingErrors", `${label} run ID mismatch`);
  if (binding.promptSha256 !== expected.promptSha256) addError(state, "bindingErrors", `${label} prompt hash mismatch`);
  if (binding.subjectSha256 !== expected.subjectSha256) addError(state, "bindingErrors", `${label} subject hash mismatch`);
  if (!sameRepository(binding.repository, expected.repository)) addError(state, "bindingErrors", `${label} repository binding mismatch`);
  if (!sameDevice(binding.device, expected.device)) addError(state, "bindingErrors", `${label} device binding mismatch`);
  if (!isToolAllowed(binding.tool, policyRecord)) addError(state, "bindingErrors", `${label} tool is not allowed by the anchored policy`);
  const timestampErrors = [];
  validateFreshTimestamp(binding.observedAt, policyRecord, hostContext, `${label} observedAt`, timestampErrors);
  for (const error of timestampErrors) addError(state, "staleErrors", error);
}

function createState() {
  return {
    errors: [],
    schemaErrors: [],
    hashErrors: [],
    bindingErrors: [],
    staleErrors: [],
    attestationErrors: [],
    missingKindErrors: [],
    // Contradictions between a declared design claim and the measured pixels or
    // measured frame pacing. These are computed facts, not review opinions.
    measurementErrors: [],
    performanceScenarios: [],
  };
}

function failureResult(state, extras = {}) {
  return {
    valid: false,
    certificationEligible: false,
    releaseEligible: false,
    synthetic: false,
    targetHashesCurrent: state.hashErrors.length === 0
      && state.bindingErrors.length === 0
      && state.staleErrors.length === 0,
    independentAttestationsValid: state.attestationErrors.length === 0,
    // Declared explicitly so a caller that reads an owner on the failure path
    // sees an unmistakable null rather than an absent property. Passing an
    // undefined owner into an independence check silently disables it.
    implementationOwnerId: null,
    creativeAuthorId: null,
    measuredDesignClaimsConsistent: state.measurementErrors.length === 0,
    measurementErrors: state.measurementErrors,
    measuredPerformanceScenarios: state.performanceScenarios,
    evidenceCount: 0,
    artifactCount: 0,
    evidence: [],
    ...extras,
    errors: state.errors,
  };
}

export function evidenceAttestationStatement(reference, manifest) {
  if (!isRecord(reference) || !isRecord(manifest)) throw new Error("evidence reference and manifest are required");
  const unsignedReference = Object.fromEntries(
    Object.entries(reference).filter(([key]) => key !== "attestations"),
  );
  return {
    type: "swiftymax-nextgen-v10-evidence-manifest",
    reference: unsignedReference,
    manifest,
  };
}

export function bundleAttestationStatement(bundle) {
  if (!isRecord(bundle)) throw new Error("evidence bundle is required");
  return {
    type: "swiftymax-nextgen-v10-evidence-bundle",
    bundle: Object.fromEntries(Object.entries(bundle).filter(([key]) => key !== "attestations")),
  };
}

function contentMatchesMediaType(file, mediaType) {
  if (mediaType === "image/png") return file.buffer.subarray(0, 8).equals(Buffer.from("89504e470d0a1a0a", "hex"));
  if (mediaType === "image/jpeg") return file.buffer.length >= 3
    && file.buffer[0] === 0xff && file.buffer[1] === 0xd8 && file.buffer[2] === 0xff;
  if (["video/mp4", "video/quicktime"].includes(mediaType)) {
    if (file.buffer.length < 12) return false;
    const box = file.buffer.subarray(4, 8).toString("ascii");
    return mediaType === "video/mp4"
      ? box === "ftyp"
      : ["ftyp", "moov", "mdat", "wide", "free", "skip"].includes(box);
  }
  if (mediaType === "application/json") {
    try {
      return isRecord(JSON.parse(file.buffer.toString("utf8")));
    } catch {
      return false;
    }
  }
  if (["text/plain", "text/markdown"].includes(mediaType)) {
    const text = file.buffer.toString("utf8").trim();
    return text.length >= 80 && !text.includes("\u0000");
  }
  // A proprietary trace container cannot be parsed here, so it is accepted only
  // as a supporting attachment with a credible size. The measurement of record
  // for performance is the machine-readable JSON metrics document.
  return mediaType === "application/x-instruments-trace" && file.bytes >= 4096;
}

function validateCapture({
  capture,
  kind,
  expectedTarget,
  label,
  policyRecord,
  hostContext,
  runStartedAt,
  manifestObservedAt,
  state,
}) {
  const required = NATIVE_CAPTURE_KINDS.has(kind)
    || ["concept-selection"].includes(kind);
  if (!required && capture === null) return;
  if (!exactKeys(capture, CAPTURE_KEYS, `${label}.capture`, state)) return;
  if (capture.deviceId !== expectedTarget.device.id) addError(state, "bindingErrors", `${label}.capture device ID mismatch`);
  if (!hasText(capture.state, 256)) addError(state, "schemaErrors", `${label}.capture.state is required`);
  if (!hasText(capture.locale, 64)) addError(state, "schemaErrors", `${label}.capture.locale is required`);
  if (!["rtl", "ltr"].includes(capture.layoutDirection)) addError(state, "schemaErrors", `${label}.capture.layoutDirection must be rtl or ltr`);
  if (!["light", "dark"].includes(capture.colorScheme)) addError(state, "schemaErrors", `${label}.capture.colorScheme must be light or dark`);
  if (!hasText(capture.contentSizeCategory, 64)) addError(state, "schemaErrors", `${label}.capture.contentSizeCategory is required`);
  if (typeof capture.reduceMotion !== "boolean") addError(state, "schemaErrors", `${label}.capture.reduceMotion must be boolean`);
  const timestampErrors = [];
  validateFreshTimestamp(capture.capturedAt, policyRecord, hostContext, `${label}.capture.capturedAt`, timestampErrors);
  for (const error of timestampErrors) addError(state, "staleErrors", error);
  validateTimestampNotBefore(
    capture.capturedAt,
    runStartedAt,
    `${label}.capture.capturedAt`,
    "bundle run startedAt",
    state,
  );
  validateTimestampNotAfter(
    capture.capturedAt,
    manifestObservedAt,
    `${label}.capture.capturedAt`,
    `${label} manifest observedAt`,
    state,
  );
}

async function verifyArtifact({
  root,
  artifact,
  label,
  state,
  kind,
  expectedTarget,
  policyRecord,
  hostContext,
  runStartedAt,
  manifestObservedAt,
}) {
  if (!exactKeys(artifact, ARTIFACT_KEYS, label, state)) return null;
  if (!hasText(artifact.id, 256)
    || !hasText(artifact.path, 1024)
    || !isSha256(artifact.sha256)
    || !Number.isSafeInteger(artifact.bytes)
    || artifact.bytes < 1
      || !hasText(artifact.mediaType, 256)
      || !Object.hasOwn(artifact, "capture")) {
    addError(state, "schemaErrors", `${label} requires id, path, SHA-256, positive bytes, mediaType, and capture metadata or null`);
    return null;
  }
  validateCapture({
    capture: artifact.capture,
    kind,
    expectedTarget,
    label,
    policyRecord,
    hostContext,
    runStartedAt,
    manifestObservedAt,
    state,
  });
  try {
    const file = await readRegularFile(root, artifact.path);
    if (file.sha256 !== artifact.sha256) addError(state, "hashErrors", `${label} hash mismatch`);
    if (file.bytes !== artifact.bytes) addError(state, "hashErrors", `${label} byte count mismatch`);
    if (!contentMatchesMediaType(file, artifact.mediaType)) {
      addError(state, "schemaErrors", `${label} bytes do not match declared mediaType ${artifact.mediaType}`);
    }

    // Measure the pixels rather than trusting the capture metadata. An inverted
    // appearance claim, a flat colour field, or sub-AA contrast is a factual
    // contradiction, not a stylistic disagreement.
    let measurement = null;
    if (artifact.mediaType === "image/png"
      && APPEARANCE_SENSITIVE_KINDS.has(APPEARANCE_KIND_ALIASES[kind] ?? kind)
      && isRecord(artifact.capture)) {
      try {
        measurement = measurePngCapture(file.buffer);
        for (const message of appearanceContradictions(measurement, artifact.capture, label)) {
          addError(state, "measurementErrors", message);
        }
      } catch (error) {
        addError(state, "measurementErrors", `${label} is not a measurable PNG: ${errorMessage(error)}`);
      }
    }

    // Performance is the measurement of record: parse the metrics document and
    // hold it to the refresh rate the host-anchored device actually reports.
    if (kind === "performance-profile" && artifact.mediaType === "application/json") {
      let document = null;
      try {
        document = JSON.parse(file.buffer.toString("utf8"));
      } catch (error) {
        addError(state, "measurementErrors", `${label} performance metrics are not valid JSON: ${errorMessage(error)}`);
      }
      if (document !== null) {
        const performance = verifyPerformanceMetrics(document, expectedTarget.device, `${label} performance metrics`);
        for (const message of performance.errors) addError(state, "measurementErrors", message);
        state.performanceScenarios.push(...performance.scenarios);
      }
    }

    return {
      id: artifact.id,
      path: file.relativePath,
      sha256: file.sha256,
      bytes: file.bytes,
      mediaType: artifact.mediaType,
      capture: artifact.capture,
      measurement,
    };
  } catch (error) {
    addError(state, "hashErrors", `${label}: ${errorMessage(error)}`);
    return null;
  }
}

function cellKey(capture) {
  return [capture.state, capture.colorScheme, capture.contentSizeCategory].join("|");
}

/**
 * Cross-artifact measurement for a single evidence manifest: distinct captures
 * must be perceptually distinct, and an RTL capture paired with its LTR twin
 * must measure as a mirrored composition rather than a relabeled reuse.
 */
function verifyManifestMeasurements(kind, artifacts, label, state) {
  const measured = artifacts.filter((artifact) => artifact.measurement && isRecord(artifact.capture));
  if (measured.length > 1) {
    for (const message of perceptualDistinctnessContradictions(
      new Map(measured.map((artifact) => [artifact.id, artifact.measurement])),
      `${label} captures`,
    )) {
      addError(state, "measurementErrors", message);
    }
  }
  if (kind !== "rtl-localization-runtime") return;
  const byCell = new Map();
  for (const artifact of measured) {
    const key = cellKey(artifact.capture);
    const group = byCell.get(key) ?? {};
    group[artifact.capture.layoutDirection] = artifact;
    byCell.set(key, group);
  }
  let compared = 0;
  for (const [key, group] of byCell) {
    if (!group.ltr || !group.rtl) continue;
    compared += 1;
    for (const message of mirrorContradictions(
      group.ltr.measurement,
      group.rtl.measurement,
      `${label} RTL/LTR pair for ${key}`,
    )) {
      addError(state, "measurementErrors", message);
    }
  }
  if (compared === 0) {
    addError(state, "measurementErrors",
      `${label} rtl-localization-runtime requires one state captured in both directions at the same appearance and content size so mirroring can be measured`);
  }
}

async function verifyEvidenceReference({
  root,
  reference,
  index,
  policyRecord,
  hostContext,
  expectedTarget,
  implementationOwnerId,
  creativeAuthorId,
  runStartedAt,
  state,
}) {
  const label = `evidence[${index}]`;
  if (!exactKeys(reference, EVIDENCE_REFERENCE_KEYS, label, state)) return null;
  if (!hasText(reference.id, 256)
    || !REQUIRED_EVIDENCE_KINDS.includes(reference.kind)
    || !hasText(reference.path, 1024)
    || !isSha256(reference.sha256)
    || !Number.isSafeInteger(reference.bytes)
    || reference.bytes < 1
    || !hasText(reference.implementationOwnerId, 256)
    || !hasText(reference.creativeAuthorId, 256)) {
    addError(state, "schemaErrors", `${label} requires a supported kind, path, SHA-256, positive bytes, implementation owner, and creative author`);
    return null;
  }
  if (reference.implementationOwnerId !== implementationOwnerId) {
    addError(state, "bindingErrors", `${label} implementation owner mismatch`);
  }
  if (reference.creativeAuthorId !== creativeAuthorId) {
    addError(state, "bindingErrors", `${label} creative author mismatch`);
  }

  let file;
  try {
    file = await readRegularJson(root, reference.path);
    if (file.sha256 !== reference.sha256) addError(state, "hashErrors", `${label} manifest hash mismatch`);
    if (file.bytes !== reference.bytes) addError(state, "hashErrors", `${label} manifest byte count mismatch`);
  } catch (error) {
    addError(state, "hashErrors", `${label}: ${errorMessage(error)}`);
    return null;
  }

  const manifest = file.value;
  if (!exactKeys(manifest, MANIFEST_KEYS, `${label} manifest`, state)) return null;
  if (manifest.schemaVersion !== "8.0") addError(state, "schemaErrors", `${label} manifest schemaVersion must be 8.0`);
  if (!validIdentity(manifest.identity)) addError(state, "schemaErrors", `${label} manifest LUMA identity mismatch`);
  if (manifest.id !== reference.id) addError(state, "schemaErrors", `${label} manifest ID mismatch`);
  if (manifest.kind !== reference.kind) addError(state, "schemaErrors", `${label} manifest kind mismatch`);
  if (manifest.status !== "pass") addError(state, "schemaErrors", `${label} manifest status must be pass`);
  validateManifestBinding(manifest.binding, expectedTarget, policyRecord, hostContext, label, state);
  validateTimestampNotBefore(
    manifest.binding?.observedAt,
    runStartedAt,
    `${label} manifest observedAt`,
    "bundle run startedAt",
    state,
  );

  const criteria = Array.isArray(manifest.criteria) ? manifest.criteria : [];
  if (criteria.length === 0 || new Set(criteria).size !== criteria.length) {
    addError(state, "schemaErrors", `${label} criteria must be a non-empty unique array`);
  }
  for (const criterionId of criteria) {
    const criterion = CRITERION_BY_ID.get(criterionId);
    if (!criterion) addError(state, "schemaErrors", `${label} references unknown criterion ${criterionId}`);
    else if (!criterion.evidenceKinds.includes(reference.kind)) {
      addError(state, "schemaErrors", `${label} kind ${reference.kind} cannot prove criterion ${criterionId}`);
    }
  }

  const artifacts = Array.isArray(manifest.artifacts) ? manifest.artifacts : [];
  if (artifacts.length === 0) addError(state, "schemaErrors", `${label} requires at least one captured artifact`);
  const artifactIds = new Set();
  const artifactPaths = new Set();
  const verifiedArtifacts = [];
  for (const [artifactIndex, artifact] of artifacts.entries()) {
    if (isRecord(artifact) && artifactIds.has(artifact.id)) addError(state, "schemaErrors", `${label} has duplicate artifact ID ${artifact.id}`);
    if (isRecord(artifact) && artifactPaths.has(artifact.path)) addError(state, "schemaErrors", `${label} has duplicate artifact path ${artifact.path}`);
    if (isRecord(artifact)) {
      artifactIds.add(artifact.id);
      artifactPaths.add(artifact.path);
    }
    const verified = await verifyArtifact({
      root,
      artifact,
      label: `${label}.artifacts[${artifactIndex}]`,
      state,
      kind: reference.kind,
      expectedTarget,
      policyRecord,
      hostContext,
      runStartedAt,
      manifestObservedAt: manifest.binding?.observedAt,
    });
    if (verified) verifiedArtifacts.push(verified);
  }

  verifyManifestMeasurements(reference.kind, verifiedArtifacts, label, state);

  for (const group of REQUIRED_MEDIA_GROUPS_BY_KIND[reference.kind] ?? []) {
    const count = verifiedArtifacts.filter((artifact) => group.mediaTypes.includes(artifact.mediaType)).length;
    if (count < group.minimum) {
      addError(state, "schemaErrors",
        `${label} kind ${reference.kind} requires at least ${group.minimum} artifact(s) with media type ${group.mediaTypes.join(" or ")}`);
    }
  }

  const checks = Array.isArray(manifest.checks) ? manifest.checks : [];
  if (checks.length === 0) addError(state, "schemaErrors", `${label} requires at least one artifact-backed check`);
  const checkIds = new Set();
  const passedCheckIds = new Set();
  for (const [checkIndex, check] of checks.entries()) {
    const checkLabel = `${label}.checks[${checkIndex}]`;
    if (!exactKeys(check, CHECK_KEYS, checkLabel, state)) continue;
    if (!hasText(check.id, 256) || checkIds.has(check.id) || check.status !== "pass"
      || !Array.isArray(check.artifactIds) || check.artifactIds.length === 0
      || check.artifactIds.some((id) => !artifactIds.has(id))
      || !Array.isArray(check.criteria) || check.criteria.length === 0
      || check.criteria.some((id) => !criteria.includes(id))
      || !hasSubstantiveText(check.observation, {
        maximumLength: 2048,
        minimumLength: MINIMUM_CHECK_OBSERVATION_LENGTH,
        minimumUniqueTokens: MINIMUM_CHECK_OBSERVATION_TOKENS,
      })) {
      addError(state, "schemaErrors", `${checkLabel} requires a unique ID, pass status, known artifact IDs, claimed criteria, and an observation of at least ${MINIMUM_CHECK_OBSERVATION_LENGTH} characters with ${MINIMUM_CHECK_OBSERVATION_TOKENS} distinct terms`);
    }
    checkIds.add(check.id);
    if (check.status === "pass") passedCheckIds.add(check.id);
  }
  for (const requiredCheck of REQUIRED_CHECKS_BY_KIND[reference.kind] ?? []) {
    if (!passedCheckIds.has(requiredCheck)) {
      addError(state, "schemaErrors", `${label} ${reference.kind} requires signed pass check ${requiredCheck}`);
    }
  }
  for (const criterionId of criteria) {
    if (!checks.some((check) => check.status === "pass" && check.criteria?.includes(criterionId))) {
      addError(state, "schemaErrors", `${label} criterion ${criterionId} lacks an artifact-backed semantic check`);
    }
  }
  for (const artifactId of artifactIds) {
    if (!checks.some((check) => check.status === "pass" && check.artifactIds?.includes(artifactId))) {
      addError(state, "schemaErrors", `${label} artifact ${artifactId} is not used by a passing semantic check`);
    }
  }

  validateAttestationsNotBefore(
    reference.attestations,
    manifest.binding?.observedAt,
    `${label}.attestations`,
    `${label} manifest observedAt`,
    state,
  );

  const attestation = verifyRoleAttestations({
    attestations: reference.attestations,
    requiredRoles: EVIDENCE_ROLE_REQUIREMENTS[reference.kind],
    domain: "swiftymax-nextgen-v10/evidence-manifest",
    statement: evidenceAttestationStatement(reference, manifest),
    policyRecord,
    hostContext,
    implementationOwnerId,
    requiredPrincipalByRole: { implementation: implementationOwnerId },
    forbiddenPrincipalsByRole: { proof: [implementationOwnerId, creativeAuthorId] },
    label: `${label}.attestations`,
  });
  for (const error of attestation.errors) addError(state, "attestationErrors", error);

  return {
    id: reference.id,
    kind: reference.kind,
    criteria,
    observedAt: manifest.binding?.observedAt ?? null,
    manifestSha256: file.sha256,
    manifestBytes: file.bytes,
    artifactCount: verifiedArtifacts.length,
    artifacts: verifiedArtifacts,
    attestationPrincipals: attestation.principals,
    valid: attestation.valid,
  };
}

async function verifyBundle(input, hostContext, requiredKinds) {
  const state = createState();
  let context;
  try {
    context = assertHostTrustContext(hostContext, ["target", "synthetic-test"]);
  } catch (error) {
    addError(state, "bindingErrors", errorMessage(error));
    return failureResult(state);
  }
  if (!isRecord(input) || !hasText(input.evidenceRoot, 8192)) {
    addError(state, "schemaErrors", "verifyEvidenceBundle requires evidenceRoot and an optional bundlePath");
    return failureResult(state);
  }
  if (!context.expectedTarget) {
    addError(state, "bindingErrors", "host trust context lacks an expected target binding");
    return failureResult(state);
  }
  const bundlePath = input.bundlePath ?? "bundle.json";
  let bundleFile;
  try {
    bundleFile = await readRegularJson(input.evidenceRoot, bundlePath);
  } catch (error) {
    addError(state, "hashErrors", `evidence bundle: ${errorMessage(error)}`);
    return failureResult(state);
  }
  const bundle = bundleFile.value;
  if (!exactKeys(bundle, BUNDLE_KEYS, "evidence bundle", state)) return failureResult(state);
  if (bundle.schemaVersion !== "8.0") addError(state, "schemaErrors", "evidence bundle schemaVersion must be 8.0");
  if (!validIdentity(bundle.identity)) addError(state, "schemaErrors", "evidence bundle LUMA identity mismatch");
  const synthetic = bundle.synthetic === true && bundle.claimScope === "unit-test-only";
  if (context.purpose === "synthetic-test" && !synthetic) {
    addError(state, "schemaErrors", "synthetic evidence bundle must be labeled synthetic and unit-test-only");
  }
  if (context.purpose !== "synthetic-test" && (bundle.synthetic !== false || bundle.claimScope !== "target-evidence")) {
    addError(state, "schemaErrors", "production evidence bundle must be explicitly non-synthetic target evidence");
  }
  if (!hasText(bundle.implementationOwnerId, 256)) {
    addError(state, "schemaErrors", "evidence bundle implementationOwnerId is required");
  }
  if (!hasText(bundle.creativeAuthorId, 256)) {
    addError(state, "schemaErrors", "evidence bundle creativeAuthorId is required");
  }
  if (hasText(bundle.implementationOwnerId, 256)
    && hasText(bundle.creativeAuthorId, 256)
    && bundle.creativeAuthorId === bundle.implementationOwnerId) {
    addError(state, "attestationErrors", "evidence bundle creativeAuthorId must differ from implementationOwnerId");
  }
  if (!hasText(bundle.policyPath, 1024)) addError(state, "schemaErrors", "evidence bundle policyPath is required");

  let policyRecord;
  try {
    policyRecord = await loadAnchoredTrustPolicy(input.evidenceRoot, bundle.policyPath, context);
  } catch (error) {
    addError(state, "attestationErrors", `trust policy: ${errorMessage(error)}`);
    return failureResult(state, { synthetic });
  }
  const timestampErrors = [];
  validateFreshTimestamp(bundle.generatedAt, policyRecord, context, "evidence bundle generatedAt", timestampErrors);
  for (const error of timestampErrors) addError(state, "staleErrors", error);
  validateRun(bundle.run, context.expectedTarget, policyRecord, context, state);
  validateTimestampNotBefore(
    bundle.generatedAt,
    bundle.run?.startedAt,
    "evidence bundle generatedAt",
    "bundle run startedAt",
    state,
  );

  const references = Array.isArray(bundle.evidence) ? bundle.evidence : [];
  if (references.length === 0) addError(state, "schemaErrors", "evidence bundle evidence array is empty");
  const ids = new Set();
  const paths = new Set();
  const verifiedEvidence = [];
  for (const [index, reference] of references.entries()) {
    if (isRecord(reference) && ids.has(reference.id)) addError(state, "schemaErrors", `duplicate evidence ID: ${reference.id}`);
    if (isRecord(reference) && paths.has(reference.path)) addError(state, "schemaErrors", `duplicate evidence manifest path: ${reference.path}`);
    if (isRecord(reference)) {
      ids.add(reference.id);
      paths.add(reference.path);
    }
    const verified = await verifyEvidenceReference({
      root: input.evidenceRoot,
      reference,
      index,
      policyRecord,
      hostContext: context,
      expectedTarget: context.expectedTarget,
      implementationOwnerId: bundle.implementationOwnerId,
      creativeAuthorId: bundle.creativeAuthorId,
      runStartedAt: bundle.run?.startedAt,
      state,
    });
    if (verified) verifiedEvidence.push(verified);
  }
  for (const entry of verifiedEvidence) {
    validateTimestampNotBefore(
      bundle.generatedAt,
      entry.observedAt,
      "evidence bundle generatedAt",
      `evidence ${entry.id} manifest observedAt`,
      state,
    );
  }
  for (const kind of requiredKinds) {
    if (!verifiedEvidence.some((entry) => entry.kind === kind)) {
      addError(state, "missingKindErrors", `required evidence kind missing or invalid: ${kind}`);
    }
  }

  validateAttestationsNotBefore(
    bundle.attestations,
    bundle.generatedAt,
    "evidence bundle attestations",
    "evidence bundle generatedAt",
    state,
  );
  const bundleAttestation = verifyRoleAttestations({
    attestations: bundle.attestations,
    requiredRoles: ["implementation", "proof"],
    domain: "swiftymax-nextgen-v10/evidence-bundle",
    statement: bundleAttestationStatement(bundle),
    policyRecord,
    hostContext: context,
    implementationOwnerId: bundle.implementationOwnerId,
    requiredPrincipalByRole: { implementation: bundle.implementationOwnerId },
    forbiddenPrincipalsByRole: {
      proof: [bundle.implementationOwnerId, bundle.creativeAuthorId],
    },
    label: "evidence bundle attestations",
  });
  for (const error of bundleAttestation.errors) addError(state, "attestationErrors", error);

  const valid = state.errors.length === 0;
  const certificationEligible = valid && !synthetic && context.purpose === "target";
  return {
    valid,
    certificationEligible,
    releaseEligible: certificationEligible,
    synthetic,
    policySha256: policyRecord.policySha256,
    bundleSha256: bundleFile.sha256,
    bundleBytes: bundleFile.bytes,
    implementationOwnerId: bundle.implementationOwnerId,
    creativeAuthorId: bundle.creativeAuthorId,
    attestationPrincipals: bundleAttestation.principals,
    targetHashesCurrent: state.hashErrors.length === 0
      && state.bindingErrors.length === 0
      && state.staleErrors.length === 0,
    independentAttestationsValid: state.attestationErrors.length === 0,
    // Measured, not asserted: appearance, contrast, perceptual distinctness,
    // RTL mirroring, and frame pacing all had to survive computation.
    measuredDesignClaimsConsistent: state.measurementErrors.length === 0,
    measurementErrors: state.measurementErrors,
    measuredPerformanceScenarios: state.performanceScenarios,
    pixelMeasurementPolicy: VISUAL_METRICS_POLICY,
    evidenceCount: verifiedEvidence.length,
    artifactCount: verifiedEvidence.reduce((sum, entry) => sum + entry.artifactCount, 0),
    requiredEvidenceKinds: [...requiredKinds],
    evidence: verifiedEvidence,
    errors: state.errors,
  };
}

export async function verifyEvidenceBundle(input, hostContext) {
  return verifyBundle(input, hostContext, REQUIRED_EVIDENCE_KINDS);
}

export async function verifyNativeRuntimeBundle(input, hostContext) {
  return verifyBundle(input, hostContext, REQUIRED_NATIVE_EVIDENCE_KINDS);
}
