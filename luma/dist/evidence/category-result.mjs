import {
  CATEGORY_DIMENSIONS,
  CERTIFIED_NEXTGEN_V8_RESULT,
  NEXTGEN_V10_IDENTITY,
} from "./contract.mjs";
import { verifyEvidenceBundle } from "./bundle.mjs";
import {
  errorMessage,
  hasText,
  isRecord,
  readRegularJson,
  sameStringSet,
} from "./primitives.mjs";
import {
  assertHostTrustContext,
  loadAnchoredTrustPolicy,
  validateFreshTimestamp,
  verifyRoleAttestations,
} from "./trust.mjs";

const RESULT_KEYS = Object.freeze([
  "schemaVersion",
  "identity",
  "synthetic",
  "claimScope",
  "generatedAt",
  "policyPath",
  "evidenceBundle",
  "claimedScore",
  "claimedInternalScore",
  "dimensions",
  "attestations",
]);
const BUNDLE_REFERENCE_KEYS = Object.freeze(["path", "sha256", "bytes"]);
const DIMENSION_KEYS = Object.freeze(["id", "criteria"]);
const CRITERION_KEYS = Object.freeze(["id", "status", "evidenceIds"]);
const CRITERION_STATUSES = new Set(["pass", "fail", "unverified", "blocked", "not-applicable"]);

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

function pushTimestampNotBefore(errors, value, minimum, valueLabel, minimumLabel) {
  const valueMs = Date.parse(value);
  const minimumMs = Date.parse(minimum);
  if (Number.isFinite(valueMs) && Number.isFinite(minimumMs) && valueMs < minimumMs) {
    errors.push(`${valueLabel} must not be before ${minimumLabel}`);
  }
}

function validateAttestationsNotBefore(attestations, minimum, label, minimumLabel, errors) {
  if (!Array.isArray(attestations)) return;
  for (const [index, attestation] of attestations.entries()) {
    if (!isRecord(attestation)) continue;
    pushTimestampNotBefore(
      errors,
      attestation.signedAt,
      minimum,
      `${label}[${index}].signedAt`,
      minimumLabel,
    );
  }
}

export function categoryResultAttestationStatement(result) {
  if (!isRecord(result)) throw new Error("category result is required");
  return {
    type: "swiftymax-nextgen-v10-category-result",
    result: Object.fromEntries(Object.entries(result).filter(([key]) => key !== "attestations")),
  };
}

function lockedResult(errors, extras = {}) {
  return {
    identity: NEXTGEN_V10_IDENTITY.internal,
    visibleIdentity: NEXTGEN_V10_IDENTITY.visible,
    certified: false,
    score: null,
    allDimensionsFull: false,
    reviewUnlocked: false,
    targetHashesCurrent: false,
    independentAttestationsValid: false,
    internalScore: 0,
    visibleRawScore: 0,
    dimensionCount: 10,
    criteriaCount: 50,
    dimensionResults: {},
    synthetic: false,
    releaseEligible: false,
    implementationOwnerId: null,
    creativeAuthorId: null,
    ...extras,
    errors,
  };
}

function evaluateDimensions(submitted, verifiedEvidence, errors) {
  const expectedDimensionIds = CATEGORY_DIMENSIONS.map((item) => item.id);
  if (!Array.isArray(submitted)
    || submitted.some((item) => !isRecord(item))
    || !sameStringSet(submitted.map((item) => item.id), expectedDimensionIds)) {
    errors.push("category result must contain the exact ten fixed dimensions");
  }
  const submittedById = new Map((Array.isArray(submitted) ? submitted : [])
    .filter(isRecord)
    .map((item) => [item.id, item]));
  const evidenceById = new Map(verifiedEvidence.map((item) => [item.id, item]));
  const dimensionResults = {};
  let internalScore = 0;

  for (const dimension of CATEGORY_DIMENSIONS) {
    const entry = submittedById.get(dimension.id);
    if (!entry || !exactKeys(entry, DIMENSION_KEYS, `dimension ${dimension.id}`, errors)) {
      dimensionResults[dimension.id] = { internalScore: 0, visibleScore: 0, full: false, criteria: {} };
      continue;
    }
    const expectedCriterionIds = dimension.criteria.map((item) => item.id);
    const submittedCriteria = Array.isArray(entry.criteria) ? entry.criteria : [];
    if (submittedCriteria.some((item) => !isRecord(item))
      || !sameStringSet(submittedCriteria.map((item) => item.id), expectedCriterionIds)) {
      errors.push(`${dimension.id} must contain its exact five fixed criteria`);
    }
    const criteriaById = new Map(submittedCriteria.filter(isRecord).map((item) => [item.id, item]));
    const criterionResults = {};
    let dimensionScore = 0;
    for (const expected of dimension.criteria) {
      const criterion = criteriaById.get(expected.id);
      if (!criterion || !exactKeys(criterion, CRITERION_KEYS, `${dimension.id}.${expected.id}`, errors)) {
        criterionResults[expected.id] = { pass: false, internalPoints: 0, evidenceIds: [] };
        continue;
      }
      push(errors, CRITERION_STATUSES.has(criterion.status), `${dimension.id}.${expected.id} has an invalid status`);
      const evidenceIds = Array.isArray(criterion.evidenceIds) ? criterion.evidenceIds : [];
      push(errors,
        evidenceIds.every((id) => hasText(id, 256)) && new Set(evidenceIds).size === evidenceIds.length,
        `${dimension.id}.${expected.id} evidenceIds must be a unique string array`);
      const entries = evidenceIds.map((id) => evidenceById.get(id)).filter(Boolean);
      const allReferencesValid = evidenceIds.length > 0 && entries.length === evidenceIds.length;
      const allClaimCriterion = entries.every((item) => item.criteria.includes(expected.id));
      const requiredKindPresent = entries.some((item) => expected.evidenceKinds.includes(item.kind));
      const pass = criterion.status === "pass"
        && allReferencesValid
        && allClaimCriterion
        && requiredKindPresent;
      if (criterion.status === "pass") {
        push(errors, evidenceIds.length > 0, `${dimension.id}.${expected.id} requires evidence`);
        for (const id of evidenceIds) push(errors, evidenceById.has(id), `${dimension.id}.${expected.id} references invalid evidence ${id}`);
        push(errors, allClaimCriterion, `${dimension.id}.${expected.id} evidence does not claim this criterion`);
        push(errors, requiredKindPresent, `${dimension.id}.${expected.id} lacks a required evidence kind`);
      } else {
        errors.push(`${dimension.id}.${expected.id} is ${criterion.status}; every fixed criterion must pass`);
      }
      const points = pass ? expected.internalPoints : 0;
      dimensionScore += points;
      criterionResults[expected.id] = { pass, internalPoints: points, evidenceIds };
    }
    internalScore += dimensionScore;
    dimensionResults[dimension.id] = {
      internalScore: dimensionScore,
      visibleScore: dimensionScore,
      full: dimensionScore === 100,
      criteria: criterionResults,
    };
  }
  return { internalScore, dimensionResults };
}

export async function verifyCategoryResult(input, hostContext) {
  const errors = [];
  let context;
  try {
    context = assertHostTrustContext(hostContext, ["target", "synthetic-test"]);
  } catch (error) {
    return lockedResult([errorMessage(error)]);
  }
  if (!isRecord(input) || !hasText(input.evidenceRoot, 8192)) {
    return lockedResult(["verifyCategoryResult requires evidenceRoot and an optional resultPath"]);
  }
  const resultPath = input.resultPath ?? "category-result.json";
  let resultFile;
  try {
    resultFile = await readRegularJson(input.evidenceRoot, resultPath);
  } catch (error) {
    return lockedResult([`category result: ${errorMessage(error)}`]);
  }
  const submitted = resultFile.value;
  if (!exactKeys(submitted, RESULT_KEYS, "category result", errors)) return lockedResult(errors);
  push(errors, submitted.schemaVersion === "8.0", "category result schemaVersion must be 8.0");
  push(errors, validIdentity(submitted.identity), "category result LUMA identity mismatch");
  const synthetic = submitted.synthetic === true && submitted.claimScope === "unit-test-only";
  if (context.purpose === "synthetic-test") {
    push(errors, synthetic, "synthetic category result must be labeled synthetic and unit-test-only");
  } else {
    push(errors, submitted.synthetic === false && submitted.claimScope === "target-category-result",
      "production category result must be explicitly non-synthetic target evidence");
  }
  push(errors, hasText(submitted.policyPath, 1024), "category result policyPath is required");
  push(errors, submitted.claimedScore === 1000 || submitted.claimedScore === null,
    "claimedScore must be exactly 1000 or null; 999 and rounded scores are rejected");
  push(errors, submitted.claimedInternalScore === 1000 || submitted.claimedInternalScore === null,
    "claimedInternalScore must be exactly 1000 or null; 999 is rejected");

  let policyRecord;
  try {
    policyRecord = await loadAnchoredTrustPolicy(input.evidenceRoot, submitted.policyPath, context);
  } catch (error) {
    return lockedResult([...errors, `trust policy: ${errorMessage(error)}`], { synthetic });
  }
  const timestampErrors = [];
  validateFreshTimestamp(submitted.generatedAt, policyRecord, context, "category result generatedAt", timestampErrors);
  errors.push(...timestampErrors);

  if (!exactKeys(submitted.evidenceBundle, BUNDLE_REFERENCE_KEYS, "category result evidenceBundle", errors)) {
    return lockedResult(errors, { synthetic });
  }
  let bundleFile = null;
  try {
    bundleFile = await readRegularJson(input.evidenceRoot, submitted.evidenceBundle.path);
    push(errors, bundleFile.sha256 === submitted.evidenceBundle.sha256, "category result evidence bundle hash mismatch");
    push(errors, bundleFile.bytes === submitted.evidenceBundle.bytes, "category result evidence bundle byte count mismatch");
    pushTimestampNotBefore(
      errors,
      submitted.generatedAt,
      bundleFile.value.generatedAt,
      "category result generatedAt",
      "evidence bundle generatedAt",
    );
  } catch (error) {
    errors.push(`category result evidence bundle: ${errorMessage(error)}`);
  }
  const bundleReport = await verifyEvidenceBundle({
    evidenceRoot: input.evidenceRoot,
    bundlePath: submitted.evidenceBundle.path,
  }, context);
  errors.push(...bundleReport.errors.map((error) => `evidence bundle: ${error}`));

  const evaluation = evaluateDimensions(submitted.dimensions, bundleReport.evidence, errors);
  const allDimensionsFull = CATEGORY_DIMENSIONS.every((item) => evaluation.dimensionResults[item.id]?.full === true);

  validateAttestationsNotBefore(
    submitted.attestations,
    submitted.generatedAt,
    "category result attestations",
    "category result generatedAt",
    errors,
  );
  // If bundle verification did not resolve both owners, proof independence
  // cannot be evaluated at all. Say so rather than running a check whose
  // forbidden set is empty and would therefore always pass.
  const ownersResolved = typeof bundleReport.implementationOwnerId === "string"
    && typeof bundleReport.creativeAuthorId === "string";
  if (!ownersResolved) {
    errors.push("category result proof independence is UNVERIFIED: the evidence bundle did not resolve both the implementation owner and the creative author");
  }
  const resultAttestation = verifyRoleAttestations({
    attestations: submitted.attestations,
    requiredRoles: ["proof"],
    domain: "swiftymax-nextgen-v10/category-result",
    statement: categoryResultAttestationStatement(submitted),
    policyRecord,
    hostContext: context,
    implementationOwnerId: bundleReport.implementationOwnerId,
    forbiddenPrincipalsByRole: {
      proof: [bundleReport.implementationOwnerId, bundleReport.creativeAuthorId],
    },
    label: "category result attestations",
  });
  errors.push(...resultAttestation.errors);

  const targetHashesCurrent = Boolean(bundleFile)
    && bundleFile.sha256 === submitted.evidenceBundle.sha256
    && bundleFile.bytes === submitted.evidenceBundle.bytes
    && bundleReport.targetHashesCurrent;
  const independentAttestationsValid = bundleReport.independentAttestationsValid && resultAttestation.valid;
  const claimedExact = submitted.claimedScore === 1000 && submitted.claimedInternalScore === 1000;
  const certified = errors.length === 0
    && !synthetic
    && context.purpose === "target"
    && bundleReport.certificationEligible
    && evaluation.internalScore === 1000
    && allDimensionsFull
    && claimedExact
    && targetHashesCurrent
    && independentAttestationsValid;

  return {
    ...(certified ? CERTIFIED_NEXTGEN_V8_RESULT : {
      identity: NEXTGEN_V10_IDENTITY.internal,
      visibleIdentity: NEXTGEN_V10_IDENTITY.visible,
      certified: false,
      score: null,
      allDimensionsFull,
      reviewUnlocked: false,
      targetHashesCurrent,
      independentAttestationsValid,
    }),
    internalScore: evaluation.internalScore,
    visibleRawScore: evaluation.internalScore,
    dimensionCount: CATEGORY_DIMENSIONS.length,
    criteriaCount: CATEGORY_DIMENSIONS.reduce((sum, item) => sum + item.criteria.length, 0),
    dimensionResults: evaluation.dimensionResults,
    synthetic,
    releaseEligible: certified,
    implementationOwnerId: bundleReport.implementationOwnerId ?? null,
    creativeAuthorId: bundleReport.creativeAuthorId ?? null,
    resultSha256: resultFile.sha256,
    resultBytes: resultFile.bytes,
    evidenceBundle: bundleReport,
    errors,
  };
}
