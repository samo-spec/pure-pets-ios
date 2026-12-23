import { verifySupremeArtifacts } from "./supreme-intelligence.mjs";
import {
  errorMessage,
  hasText,
  isRecord,
  readRegularJson,
  sameStringSet,
} from "../evidence/primitives.mjs";
import { assertHostTrustContext } from "../evidence/trust.mjs";
import { verifyCreativeDirection } from "./creative-direction.mjs";
import { INTERNAL_IDENTITY, VERSION, VISIBLE_IDENTITY } from "./identity.mjs";
import {
  validateTargetBinding,
  verifySourceEvidenceRecords,
} from "./source-evidence.mjs";
import { verifyVisualReviewBundle } from "./visual-review.mjs";

export const CREATIVE_BUNDLE_SCHEMA_VERSION = "8.0";
export const CREATIVE_BUNDLE_PROOF_BOUNDARY =
  "CURRENT_DIRECTION_SOURCE_AND_STRUCTURAL_VISUAL_FILES_ONLY_NOT_TARGET_CAPTURE_OR_REVIEWER_PROVENANCE";

const DIRECTION_KEYS = Object.freeze([
  "schemaVersion",
  "identity",
  "targetBinding",
  "scope",
  "sourceEvidence",
  "productDNA",
  "perceptualAutopsy",
  "concepts",
  "selection",
  "designDirection",
  "motionContract",
  "firstRenderReview",
  "modeDeliverable",
]);
const FIXTURE_PATH_SEGMENTS = new Set(["fixture", "fixtures", "mock", "mocks", "sample", "samples", "demo", "demos"]);
const IDENTITY_KEYS = Object.freeze(["internal", "visible", "version"]);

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

function fixtureLikePath(relativePath) {
  if (typeof relativePath !== "string") return false;
  return relativePath
    .replaceAll("\\", "/")
    .split("/")
    .some((segment) => FIXTURE_PATH_SEGMENTS.has(segment.toLowerCase()));
}

function expectedBindingFromHost(hostTrust, errors) {
  let trust;
  try {
    trust = assertHostTrustContext(hostTrust, ["target", "synthetic-test"]);
  } catch (error) {
    errors.push(`hostTrust: ${errorMessage(error)}`);
    return { trust: null, expected: null, expectedDevice: null };
  }
  if (!isRecord(trust.expectedTarget)) {
    errors.push("hostTrust.expectedTarget is required for creative direction verification");
    return { trust, expected: null, expectedDevice: null, expectedCreativeScope: null };
  }
  if (!isRecord(trust.expectedCreativeScope)) {
    errors.push("hostTrust.expectedCreativeScope is required for creative direction verification");
  }
  return {
    trust,
    expected: {
      runId: trust.expectedTarget.runId,
      promptSha256: trust.expectedTarget.promptSha256,
      subjectSha256: trust.expectedTarget.subjectSha256,
      repositoryCommit: trust.expectedTarget.repository?.commit,
      worktreeSha256: trust.expectedTarget.repository?.worktreeSha256,
    },
    expectedDevice: trust.expectedTarget.device,
    expectedCreativeScope: trust.expectedCreativeScope ?? null,
  };
}

function validateIdentity(identity, errors) {
  if (!exactKeys(identity, IDENTITY_KEYS, "creative direction identity", errors)) return;
  if (identity.internal !== INTERNAL_IDENTITY
    || identity.visible !== VISIBLE_IDENTITY
    || identity.version !== VERSION) {
    errors.push("creative direction identity does not match NextGen V8");
  }
}

function validateBinding(direction, expected, expectedDevice, expectedCreativeScope, errors) {
  const bindingErrors = [];
  const binding = direction?.targetBinding;
  validateTargetBinding(binding, bindingErrors, "creative direction targetBinding");
  errors.push(...bindingErrors);
  if (bindingErrors.length || !expected) return false;

  let verified = true;
  for (const field of Object.keys(expected)) {
    if (binding[field] !== expected[field]) {
      errors.push(`creative direction targetBinding.${field} does not match host trust`);
      verified = false;
    }
  }
  if (direction.scope?.platform !== expectedDevice?.platform) {
    errors.push("creative direction scope.platform does not match the host-trusted target device platform");
    verified = false;
  }
  if (!expectedCreativeScope) {
    verified = false;
  } else {
    for (const field of ["mode", "materialChange"]) {
      if (direction.scope?.[field] !== expectedCreativeScope[field]) {
        errors.push(`creative direction scope.${field} does not match host-trusted expectedCreativeScope`);
        verified = false;
      }
    }
  }
  const scopeBinding = {
    runId: direction.scope?.runId,
    promptSha256: direction.scope?.promptSha256,
    subjectSha256: direction.scope?.targetSha256,
    repositoryCommit: direction.scope?.repositoryCommit,
    worktreeSha256: direction.scope?.worktreeSha256,
  };
  for (const field of Object.keys(expected)) {
    if (scopeBinding[field] !== expected[field]) {
      errors.push(`creative direction scope ${field} does not match host trust`);
      verified = false;
    }
  }
  return verified;
}

function uniqueStrings(values) {
  return [...new Set(values.filter((value) => hasText(value, 256)))];
}

export function visualVerificationMatchesSnapshot(snapshot, report, expectedCaptureIds) {
  return Boolean(
    snapshot
    && report?.valid === true
    && report.bundle?.path === snapshot.relativePath
    && report.bundle?.sha256 === snapshot.sha256
    && report.bundle?.bytes === snapshot.bytes
    && sameStringSet(report.captureIds, expectedCaptureIds)
  );
}

function autopsyCaptureIds(direction) {
  if (!isRecord(direction?.perceptualAutopsy)) return [];
  const ids = [];
  for (const entry of Object.values(direction.perceptualAutopsy)) {
    if (!isRecord(entry) || entry.status !== "observed") continue;
    if (Array.isArray(entry.captureIds)) ids.push(...entry.captureIds);
    if (Array.isArray(entry.regions)) ids.push(...entry.regions.map((region) => region?.captureId));
  }
  return uniqueStrings(ids);
}

function inspectVisualBundle(direction, visualFile, hostTrust, errors) {
  const bundle = visualFile?.value;
  const captureIds = [];
  const baselineIds = [];
  if (!isRecord(bundle)) {
    errors.push("visual review bundle must be an object");
    return { captureIds, baselineIds, evidenceOrigin: null, mode: null };
  }

  if (bundle.mode !== direction.scope?.mode) {
    errors.push("visual review bundle mode does not match creative direction scope.mode");
  }
  if (hostTrust?.purpose === "target" && bundle.evidenceOrigin !== "target") {
    errors.push("target creative work requires visual review evidenceOrigin target; fixture evidence is forbidden");
  }
  if (bundle.inspection?.implementationOwnerId !== direction.scope?.implementationOwnerId) {
    errors.push("visual review implementationOwnerId does not match creative direction scope");
  }

  if (isRecord(bundle.baseline) && hasText(bundle.baseline.id, 256)) {
    captureIds.push(bundle.baseline.id);
    baselineIds.push(bundle.baseline.id);
  }
  for (const candidate of (Array.isArray(bundle.candidates) ? bundle.candidates : [])) {
    if (isRecord(candidate) && hasText(candidate.id, 256)) captureIds.push(candidate.id);
  }
  if (new Set(captureIds).size !== captureIds.length) {
    errors.push("visual review capture IDs must be unique across baseline and candidates");
  }

  const verifiedCaptureIds = new Set(captureIds);
  const verifiedBaselineIds = new Set(baselineIds);
  for (const id of autopsyCaptureIds(direction)) {
    if (!verifiedCaptureIds.has(id)) {
      errors.push(`perceptual autopsy capture ID ${id} is absent from the verified visual review bundle`);
    } else if (!verifiedBaselineIds.has(id)) {
      errors.push(`perceptual autopsy capture ID ${id} must reference a verified baseline capture`);
    }
  }
  return {
    captureIds: uniqueStrings(captureIds),
    baselineIds: uniqueStrings(baselineIds),
    evidenceOrigin: bundle.evidenceOrigin ?? null,
    mode: bundle.mode ?? null,
  };
}

function emptyResult(errors) {
  return {
    valid: false,
    structurallyValid: false,
    sourceResolved: false,
    targetBindingVerified: false,
    visualRequired: false,
    structuralVisualReady: false,
    visualFilesResolved: false,
    visualResolved: false,
    visualTargetProvenanceVerified: false,
    reviewerProvenanceVerified: false,
    workflowEligible: false,
    firstPassReady: false,
    targetCertified: false,
    synthetic: false,
    proofBoundary: CREATIVE_BUNDLE_PROOF_BOUNDARY,
    direction: null,
    resolvedSourceIds: [],
    sourceEvidence: [],
    visualReview: null,
    hostExpectedDevice: null,
    workflowBlockers: [],
    reviewBlocking: [],
    errors,
  };
}

/**
 * Resolves a creative-direction document against current source bytes, a
 * host-owned target binding, and (when required by mode) a current visual
 * review bundle. This wrapper can unlock workflow progression, but it never
 * attests or certifies the product target.
 */
export async function verifyCreativeDirectionBundle(input) {
  const errors = [];
  if (!isRecord(input)
    || !hasText(input.evidenceRoot, 8192)
    || !hasText(input.directionPath, 1024)) {
    return emptyResult(["verifyCreativeDirectionBundle requires evidenceRoot and directionPath"]);
  }

  const {
    trust,
    expected,
    expectedDevice,
    expectedCreativeScope,
  } = expectedBindingFromHost(input.hostTrust, errors);
  let directionFile;
  try {
    directionFile = await readRegularJson(input.evidenceRoot, input.directionPath, { maximumBytes: 4 * 1024 * 1024 });
  } catch (error) {
    errors.push(`creative direction: ${errorMessage(error)}`);
    return { ...emptyResult(errors), synthetic: trust?.purpose === "synthetic-test" };
  }

  const direction = directionFile.value;
  if (!exactKeys(direction, [...DIRECTION_KEYS, ...(Object.hasOwn(direction ?? {}, "invention") ? ["invention"] : [])], "creative direction", errors)) {
    return {
      ...emptyResult(errors),
      synthetic: trust?.purpose === "synthetic-test",
      direction: { path: directionFile.relativePath, sha256: directionFile.sha256, bytes: directionFile.bytes },
    };
  }
  if (direction.schemaVersion !== CREATIVE_BUNDLE_SCHEMA_VERSION) {
    errors.push(`creative direction schemaVersion must be ${CREATIVE_BUNDLE_SCHEMA_VERSION}`);
  }
  validateIdentity(direction.identity, errors);
  if (trust?.purpose === "target" && fixtureLikePath(directionFile.relativePath)) {
    errors.push("target creative direction must not be loaded from a fixture, mock, sample, or demo path");
  }

  const structure = verifyCreativeDirection(direction);
  if(["MAX","OMEGA"].includes(direction.invention?.request?.profile)){
    const maxArtifacts=await verifySupremeArtifacts(direction.invention?.supremePacket,input.evidenceRoot);
    errors.push(...maxArtifacts.errors.map(e=>"MAX artifact: "+e));
    const snapshot=direction.invention?.supremePacket?.sourceSnapshot;
    if(!Array.isArray(snapshot)||snapshot.some(a=>!direction.sourceEvidence?.some(e=>e.id===a.evidenceId&&e.path===a.artifactPath&&e.sha256===a.artifactSha256)))errors.push("MAX snapshot does not match creative source records");
  }
  errors.push(...structure.errors.map((entry) => `creative direction structure: ${entry}`));
  if (!["review", "audit"].includes(direction.scope?.mode) && direction.modeDeliverable !== null) {
    errors.push(`modeDeliverable must be null in ${direction.scope?.mode ?? "unknown"} mode`);
  }

  const targetBindingVerified = validateBinding(
    direction,
    expected,
    expectedDevice,
    expectedCreativeScope,
    errors,
  );

  let sourceReport = { valid: false, resolved: [], resolvedIds: [], errors: [] };
  try {
    sourceReport = await verifySourceEvidenceRecords(input.evidenceRoot, direction.sourceEvidence);
  } catch (error) {
    sourceReport = { valid: false, resolved: [], resolvedIds: [], errors: [errorMessage(error)] };
  }
  errors.push(...sourceReport.errors.map((entry) => `source resolution: ${entry}`));
  const declaredIds = Array.isArray(direction.sourceEvidence)
    ? direction.sourceEvidence.map((entry) => entry?.id).filter((id) => typeof id === "string")
    : [];
  if (!sameStringSet(sourceReport.resolvedIds, declaredIds)) {
    errors.push("resolved source IDs do not exactly match every declared source evidence record");
  }
  if (!direction.sourceEvidence?.some((entry) => entry?.authority === "target-source")) {
    errors.push("creative direction requires at least one target-source evidence record");
  }
  for (const [index, entry] of (Array.isArray(direction.sourceEvidence) ? direction.sourceEvidence : []).entries()) {
    if (entry?.path === directionFile.relativePath) {
      errors.push(`sourceEvidence[${index}] must not cite the creative direction manifest itself`);
    }
    if (trust?.purpose === "target" && fixtureLikePath(entry?.path)) {
      errors.push(`sourceEvidence[${index}] target evidence must not use a fixture, mock, sample, or demo path`);
    }
  }

  const visualRequired = structure.requirements?.visualReview === true;
  let structuralVisualReady = !visualRequired;
  let visualFilesResolved = !visualRequired;
  let visualResolved = !visualRequired;
  let visualTargetProvenanceVerified = false;
  let reviewerProvenanceVerified = false;
  let visualReview = null;
  const workflowBlockers = [];
  if (visualRequired) {
    const visualPath = direction.firstRenderReview?.visualReview?.bundlePath;
    const declaredHash = direction.firstRenderReview?.visualReview?.bundleSha256;
    let before = null;
    try {
      before = await readRegularJson(input.evidenceRoot, visualPath, { maximumBytes: 4 * 1024 * 1024 });
    } catch (error) {
      errors.push(`visual review bundle: ${errorMessage(error)}`);
    }

    let report;
    try {
      report = await verifyVisualReviewBundle({ evidenceRoot: input.evidenceRoot, bundlePath: visualPath });
    } catch (error) {
      report = { valid: false, structuralVisualReady: false, visualReady: false, errors: [errorMessage(error)] };
    }
    errors.push(...(Array.isArray(report?.errors) ? report.errors : ["visual review verifier returned no error details"])
      .map((entry) => `visual review verification: ${entry}`));

    let after = null;
    try {
      after = await readRegularJson(input.evidenceRoot, visualPath, { maximumBytes: 4 * 1024 * 1024 });
    } catch (error) {
      errors.push(`visual review bundle stability check: ${errorMessage(error)}`);
    }
    if (before && after && before.sha256 !== after.sha256) {
      errors.push("visual review bundle changed while creative evidence was being verified");
    }
    if (before && before.sha256 !== declaredHash) {
      errors.push("firstRenderReview visual bundle SHA-256 does not match current bytes");
    }
    if (after && after.sha256 !== declaredHash) {
      errors.push("firstRenderReview visual bundle SHA-256 does not match stability-check bytes");
    }
    if (before && before.relativePath === directionFile.relativePath) {
      errors.push("visual review bundle must be separate from the creative direction manifest");
    }

    const visualErrorCount = errors.length;
    const inspected = before
      ? inspectVisualBundle(direction, before, trust, errors)
      : { captureIds: [], baselineIds: [], evidenceOrigin: null, mode: null };
    if (report?.valid === true && !sameStringSet(report.captureIds, inspected.captureIds)) {
      errors.push("visual verifier capture IDs do not exactly match the declared baseline and candidates");
    }
    if (report?.valid === true && !visualVerificationMatchesSnapshot(before, report, inspected.captureIds)) {
      errors.push("visual verifier bundle path, SHA-256, and byte count do not match the creative bundle snapshot");
    }
    structuralVisualReady = Boolean(
      before
      && after
      && before.sha256 === after.sha256
      && before.sha256 === declaredHash
      && report?.valid === true
      && report?.structuralVisualReady === true
      && visualVerificationMatchesSnapshot(before, report, inspected.captureIds)
      && errors.length === visualErrorCount,
    );
    visualFilesResolved = structuralVisualReady;
    // The visual JSON contains no signed capture-device or reviewer
    // attestation. A self-declared target origin therefore cannot resolve
    // target provenance or unlock visual workflow readiness.
    visualResolved = false;
    visualTargetProvenanceVerified = false;
    reviewerProvenanceVerified = false;
    if (structuralVisualReady) {
      workflowBlockers.push("Required visual captures lack host-attested target device provenance");
      workflowBlockers.push("Required visual inspection lacks independently authenticated reviewer provenance");
    } else {
      workflowBlockers.push("Required visual review files are not structurally resolved");
    }
    visualReview = {
      path: before?.relativePath ?? null,
      sha256: before?.sha256 ?? null,
      bytes: before?.bytes ?? null,
      evidenceOrigin: inspected.evidenceOrigin,
      mode: inspected.mode,
      captureIds: inspected.captureIds,
      baselineIds: inspected.baselineIds,
      valid: report?.valid === true,
      structuralVisualReady: report?.structuralVisualReady === true,
      visualReady: false,
      targetProvenanceVerified: false,
      reviewerProvenanceVerified: false,
      certificationEligible: false,
    };
  }

  const sourceResolved = sourceReport.valid === true
    && sourceReport.resolved.length === declaredIds.length
    && sameStringSet(sourceReport.resolvedIds, declaredIds);
  const structurallyValid = structure.structurallyValid === true;
  const reviewUnblocked = Array.isArray(structure.reviewBlocking) && structure.reviewBlocking.length === 0;
  const valid = errors.length === 0
    && structurallyValid
    && sourceResolved
    && targetBindingVerified
    && structuralVisualReady;
  if (!reviewUnblocked) workflowBlockers.push("Creative review findings remain blocking");
  if (trust?.purpose !== "target") workflowBlockers.push("Host trust purpose is not target workflow");
  const workflowEligible = valid
    && reviewUnblocked
    && trust?.purpose === "target"
    && (!visualRequired || (
      visualResolved
      && visualTargetProvenanceVerified
      && reviewerProvenanceVerified
    ));

  return {
    valid,
    structurallyValid,
    sourceResolved,
    targetBindingVerified,
    visualRequired,
    structuralVisualReady,
    visualFilesResolved,
    visualResolved,
    visualTargetProvenanceVerified,
    reviewerProvenanceVerified,
    workflowEligible,
    firstPassReady: workflowEligible,
    targetCertified: false,
    synthetic: trust?.purpose === "synthetic-test",
    proofBoundary: CREATIVE_BUNDLE_PROOF_BOUNDARY,
    direction: { path: directionFile.relativePath, sha256: directionFile.sha256, bytes: directionFile.bytes },
    resolvedSourceIds: sourceReport.resolvedIds,
    sourceEvidence: sourceReport.resolved,
    visualReview,
    hostExpectedDevice: expectedDevice ? {
      id: expectedDevice.id,
      kind: expectedDevice.kind,
      platform: expectedDevice.platform,
      model: expectedDevice.model,
      osVersion: expectedDevice.osVersion,
      connection: expectedDevice.connection,
    } : null,
    hostExpectedCreativeScope: expectedCreativeScope ? { ...expectedCreativeScope } : null,
    workflowBlockers: uniqueStrings(workflowBlockers),
    reviewBlocking: structure.reviewBlocking ?? [],
    structure,
    errors,
  };
}
