import { IDENTITY_FIELDS, validateLumaIdentity } from "./identity.mjs";
import {
  CONCEPT_SCORE_DIMENSIONS,
  verifyCreativeDirection,
} from "./creative-direction.mjs";
import { validateNativeUXContract } from "./native-ux-contract.mjs";
import { validateSourceEvidenceRecords } from "./source-evidence.mjs";
import {
  assertSafeRelativePath,
  hasSubstantiveText,
  hasText,
  isRecord,
  isSha256,
  sameStringSet,
  semanticTokens,
} from "../evidence/primitives.mjs";

export const STUDIO_MODES = Object.freeze([
  "implement",
  "redesign",
  "refactor",
  "review",
  "animate",
  "audit",
  "spec",
]);

export const STUDIO_STATE_STATUSES = Object.freeze([
  "pass",
  "planned",
  "unverified",
  "not-applicable",
]);

export const STUDIO_MUTATING_MODES = Object.freeze([
  "implement",
  "redesign",
  "refactor",
  "animate",
]);

export const STUDIO_READ_ONLY_MODES = Object.freeze(["review", "audit"]);

export const STUDIO_NON_MUTATING_MODES = Object.freeze([
  ...STUDIO_READ_ONLY_MODES,
  "spec",
]);

// Compatibility export for consumers that previously imported the concept
// dimensions from Studio. V8 concept assessment remains Creative-owned.
export { CONCEPT_SCORE_DIMENSIONS };

const PLATFORMS = Object.freeze(["ios", "ipados", "macos"]);
const TOP_LEVEL_KEYS = Object.freeze([
  "schemaVersion",
  "identity",
  "scope",
  "sourceEvidence",
  "creativeDirection",
  "nativeUXContract",
  "reachability",
  "stateMatrix",
  "handoff",
]);
const SCOPE_KEYS = Object.freeze([
  "target",
  "runId",
  "mode",
  "platform",
  "promptSha256",
  "targetSha256",
  "repositoryCommit",
  "worktreeSha256",
  "materialChange",
  "implementationOwnerId",
]);
const REACHABILITY_KEYS = Object.freeze([
  "completenessRationale",
  "enumerationSourceEvidenceIds",
  "states",
]);
const REACHABILITY_STATE_KEYS = Object.freeze([
  "id",
  "reachable",
  "entryCondition",
  "owner",
  "rationale",
  "sourceEvidenceIds",
]);
const STATE_MATRIX_KEYS = Object.freeze([
  "stateId",
  "status",
  "entry",
  "experience",
  "recovery",
  "verificationMethod",
  "sourceEvidenceIds",
  "runtimeEvidenceIds",
  "blocker",
  "notApplicableReason",
]);
const HANDOFF_KEYS = Object.freeze([
  "mode",
  "targetIdentity",
  "summary",
  "behaviorLedgerId",
  "changedFiles",
  "sourceEvidenceIds",
  "implementationOwnerId",
  "proofOwnerId",
  "evidenceIds",
  "blockers",
  "verdict",
]);
const TARGET_IDENTITY_KEYS = Object.freeze([
  "requestSha256",
  "repositoryCommit",
  "worktreeSha256",
  "platform",
  "deploymentTarget",
  "scope",
  "devices",
]);
const CHANGED_FILE_KEYS = Object.freeze(["path", "sha256"]);
const PLACEHOLDER_ID = /^(?:x+|n\/?a|none|unknown|todo|tbd|placeholder|test|dummy|sample)$/iu;

function push(errors, condition, message) {
  if (!condition) errors.push(message);
}

function exactKeys(value, expected, label, errors) {
  push(errors, isRecord(value), `${label} must be an object`);
  if (!isRecord(value)) return false;
  push(errors, sameStringSet(Object.keys(value), expected), `${label} fields must be exactly: ${expected.join(", ")}`);
  return sameStringSet(Object.keys(value), expected);
}

function meaningfulId(value, maximum = 256) {
  return hasText(value, maximum)
    && value.length >= 3
    && !PLACEHOLDER_ID.test(value)
    && semanticTokens(value).length >= 1;
}

function sameOwner(left, right) {
  return meaningfulId(left)
    && meaningfulId(right)
    && left.normalize("NFKC").toLocaleLowerCase("en").trim()
      === right.normalize("NFKC").toLocaleLowerCase("en").trim();
}

function validateIdArray(value, label, knownIds, errors, options = {}) {
  const minimum = options.minimum ?? 1;
  const maximum = options.maximum ?? 64;
  push(errors, Array.isArray(value), `${label} must be an array`);
  if (!Array.isArray(value)) return [];
  push(errors, value.length >= minimum && value.length <= maximum, `${label} must contain ${minimum}..${maximum} IDs`);
  push(errors, new Set(value).size === value.length, `${label} must contain unique IDs`);
  value.forEach((id, index) => {
    push(errors, meaningfulId(id), `${label}[${index}] must be a meaningful bounded ID`);
    if (knownIds && meaningfulId(id)) push(errors, knownIds.has(id), `${label}[${index}] must reference declared source evidence`);
  });
  return value;
}

function validateScope(value, errors) {
  if (!exactKeys(value, SCOPE_KEYS, "scope", errors)) return null;
  push(errors, hasText(value.target, 1024), "scope.target is required");
  push(errors, meaningfulId(value.runId), "scope.runId must be meaningful");
  push(errors, STUDIO_MODES.includes(value.mode), "scope.mode must be one of the seven bounded Studio modes");
  push(errors, PLATFORMS.includes(value.platform), "scope.platform must be ios, ipados, or macos");
  push(errors, isSha256(value.promptSha256), "scope.promptSha256 must be SHA-256");
  push(errors, isSha256(value.targetSha256), "scope.targetSha256 must be SHA-256");
  push(errors, hasText(value.repositoryCommit, 256), "scope.repositoryCommit is required");
  push(errors, isSha256(value.worktreeSha256), "scope.worktreeSha256 must be SHA-256");
  push(errors, typeof value.materialChange === "boolean", "scope.materialChange must be boolean");
  push(errors, meaningfulId(value.implementationOwnerId), "scope.implementationOwnerId must be meaningful");
  return value.mode;
}

function sourceMap(records) {
  return new Map((Array.isArray(records) ? records : []).map((entry) => [entry?.id, entry]));
}

function validateSourceAlignment(delivery, declaredSources, errors) {
  const creativeSources = Array.isArray(delivery.creativeDirection?.sourceEvidence)
    ? delivery.creativeDirection.sourceEvidence
    : [];
  for (const [index, source] of creativeSources.entries()) {
    const declared = declaredSources.get(source?.id);
    push(errors, Boolean(declared), `creativeDirection.sourceEvidence[${index}] must be declared by Studio sourceEvidence`);
    if (declared) {
      push(errors, source.path === declared.path, `creativeDirection.sourceEvidence[${index}].path must match Studio evidence`);
      push(errors, source.sha256 === declared.sha256, `creativeDirection.sourceEvidence[${index}].sha256 must match Studio evidence`);
      push(errors, source.bytes === declared.bytes, `creativeDirection.sourceEvidence[${index}].bytes must match Studio evidence`);
      push(errors, source.excerptSha256 === declared.excerptSha256, `creativeDirection.sourceEvidence[${index}].excerptSha256 must match Studio evidence`);
    }
  }

  const nativeSources = Array.isArray(delivery.nativeUXContract?.sourceEvidence)
    ? delivery.nativeUXContract.sourceEvidence
    : [];
  for (const [index, source] of nativeSources.entries()) {
    const declared = declaredSources.get(source?.id);
    push(errors, Boolean(declared), `nativeUXContract.sourceEvidence[${index}] must be declared by Studio sourceEvidence`);
    if (declared) {
      push(errors, source.path === declared.path, `nativeUXContract.sourceEvidence[${index}].path must match Studio evidence`);
      push(errors, source.sha256 === declared.sha256, `nativeUXContract.sourceEvidence[${index}].sha256 must match Studio evidence`);
      push(errors, source.bytes === declared.bytes, `nativeUXContract.sourceEvidence[${index}].bytes must match Studio evidence`);
    }
  }
}

function validateCreativeScopeAlignment(scope, creativeDirection, errors) {
  const creativeScope = creativeDirection?.scope;
  if (!isRecord(scope) || !isRecord(creativeScope)) return;
  for (const field of [
    "target",
    "runId",
    "mode",
    "platform",
    "promptSha256",
    "targetSha256",
    "repositoryCommit",
    "worktreeSha256",
    "materialChange",
    "implementationOwnerId",
  ]) {
    push(errors, creativeScope[field] === scope[field], `creativeDirection.scope.${field} must match Studio scope`);
  }
}

function validateNativeTargetAlignment(scope, nativeUXContract, handoff, errors) {
  if (isRecord(scope) && isRecord(nativeUXContract?.target)) {
    push(errors, nativeUXContract.target.id === scope.target, "nativeUXContract.target.id must match scope.target");
    push(errors, nativeUXContract.target.platform === scope.platform, "nativeUXContract.target.platform must match scope.platform");
  }
  if (isRecord(handoff?.targetIdentity) && isRecord(nativeUXContract?.target)) {
    push(errors, nativeUXContract.target.deploymentTarget === handoff.targetIdentity.deploymentTarget,
      "nativeUXContract.target.deploymentTarget must match handoff targetIdentity");
  }
}

function validateReachability(value, sourceIds, errors) {
  const reachabilityById = new Map();
  if (!exactKeys(value, REACHABILITY_KEYS, "reachability", errors)) return reachabilityById;
  push(errors, hasSubstantiveText(value.completenessRationale), "reachability.completenessRationale must substantively explain how the exact state list was derived");
  validateIdArray(value.enumerationSourceEvidenceIds, "reachability.enumerationSourceEvidenceIds", sourceIds, errors);
  push(errors, Array.isArray(value.states), "reachability.states must be an array");
  if (!Array.isArray(value.states)) return reachabilityById;
  push(errors, value.states.length >= 1 && value.states.length <= 64, "reachability.states must contain 1..64 exact states");

  for (const [index, state] of value.states.entries()) {
    const label = `reachability.states[${index}]`;
    if (!exactKeys(state, REACHABILITY_STATE_KEYS, label, errors)) continue;
    push(errors, meaningfulId(state.id), `${label}.id must be meaningful`);
    if (meaningfulId(state.id)) {
      push(errors, !reachabilityById.has(state.id), `${label}.id must be unique`);
      if (!reachabilityById.has(state.id)) reachabilityById.set(state.id, state);
    }
    push(errors, typeof state.reachable === "boolean", `${label}.reachable must be boolean`);
    push(errors, hasSubstantiveText(state.rationale), `${label}.rationale must be substantive source-backed reasoning`);
    validateIdArray(state.sourceEvidenceIds, `${label}.sourceEvidenceIds`, sourceIds, errors);
    if (state.reachable === true) {
      push(errors, hasSubstantiveText(state.entryCondition), `${label}.entryCondition must describe the reachable entry`);
      push(errors, hasSubstantiveText(state.owner), `${label}.owner must identify the reachable state owner`);
    } else if (state.reachable === false) {
      push(errors, state.entryCondition === null, `${label}.entryCondition must be null when unreachable`);
      push(errors, state.owner === null, `${label}.owner must be null when unreachable`);
    }
  }

  const reachableCount = [...reachabilityById.values()].filter((state) => state.reachable === true).length;
  push(errors, reachableCount > 0, "reachability cannot mark every declared state unreachable");
  return reachabilityById;
}

function validateRuntimeIds(value, label, errors, minimum = 0) {
  return validateIdArray(value, label, null, errors, { minimum, maximum: 64 });
}

function validateStateMatrix(value, reachabilityById, sourceIds, errors, blockingStates) {
  push(errors, Array.isArray(value), "stateMatrix must be an array");
  if (!Array.isArray(value)) return;
  push(errors, value.length === reachabilityById.size, "stateMatrix must contain exactly one row for every declared reachability state");
  const seen = new Set();
  let notApplicableCount = 0;
  const experienceSignatures = new Set();

  for (const [index, entry] of value.entries()) {
    const label = `stateMatrix[${index}]`;
    if (!exactKeys(entry, STATE_MATRIX_KEYS, label, errors)) continue;
    push(errors, meaningfulId(entry.stateId), `${label}.stateId must be meaningful`);
    push(errors, reachabilityById.has(entry.stateId), `${label}.stateId must reference the exact reachability list`);
    if (meaningfulId(entry.stateId)) {
      push(errors, !seen.has(entry.stateId), `${label}.stateId must be unique`);
      seen.add(entry.stateId);
    }
    push(errors, STUDIO_STATE_STATUSES.includes(entry.status), `${label}.status is invalid`);
    for (const field of ["entry", "experience", "recovery", "verificationMethod"]) {
      push(errors, hasSubstantiveText(entry[field]), `${label}.${field} must be substantive and non-placeholder`);
    }
    if (hasSubstantiveText(entry.experience)) {
      const signature = semanticTokens(entry.experience).join(" ");
      push(errors, !experienceSignatures.has(signature), `${label}.experience must not repeat filler from another state`);
      experienceSignatures.add(signature);
    }
    validateIdArray(entry.sourceEvidenceIds, `${label}.sourceEvidenceIds`, sourceIds, errors);
    const reachability = reachabilityById.get(entry.stateId);
    if (reachability && Array.isArray(entry.sourceEvidenceIds) && Array.isArray(reachability.sourceEvidenceIds)) {
      const reachabilityEvidence = new Set(reachability.sourceEvidenceIds);
      push(errors,
        entry.sourceEvidenceIds.some((id) => reachabilityEvidence.has(id)),
        `${label}.sourceEvidenceIds must include evidence supporting its reachability decision`);
    }
    if (entry.status === "not-applicable") {
      notApplicableCount += 1;
      push(errors, reachability?.reachable === false, `${label} can be not-applicable only when reachability marks the state unreachable`);
      push(errors, hasSubstantiveText(entry.notApplicableReason), `${label}.notApplicableReason must substantively explain the unreachable state`);
      push(errors, entry.blocker === null, `${label}.blocker must be null when not-applicable`);
      validateRuntimeIds(entry.runtimeEvidenceIds, `${label}.runtimeEvidenceIds`, errors, 0);
      push(errors, entry.runtimeEvidenceIds?.length === 0, `${label}.runtimeEvidenceIds must be empty when not-applicable`);
    } else {
      push(errors, reachability?.reachable === true, `${label} must be not-applicable when reachability marks the state unreachable`);
      push(errors, entry.notApplicableReason === null, `${label}.notApplicableReason must be null for reachable states`);
      if (entry.status === "pass") {
        validateRuntimeIds(entry.runtimeEvidenceIds, `${label}.runtimeEvidenceIds`, errors, 1);
        push(errors, entry.blocker === null, `${label}.blocker must be null for pass`);
      } else if (["planned", "unverified"].includes(entry.status)) {
        validateRuntimeIds(entry.runtimeEvidenceIds, `${label}.runtimeEvidenceIds`, errors, 0);
        push(errors, hasSubstantiveText(entry.blocker), `${label}.blocker must explain planned or unverified evidence`);
        blockingStates.push(entry.stateId);
      }
    }
  }

  for (const id of reachabilityById.keys()) push(errors, seen.has(id), `stateMatrix is missing reachability state ${id}`);
  push(errors, value.length === 0 || notApplicableCount < value.length, "stateMatrix cannot mark every declared state not-applicable");
}

function validateChangedFiles(value, mode, errors) {
  push(errors, Array.isArray(value), "handoff.changedFiles must be an array");
  if (!Array.isArray(value)) return;
  if (STUDIO_MUTATING_MODES.includes(mode)) push(errors, value.length > 0, `handoff.changedFiles must contain hashed changes for ${mode} mode`);
  if (STUDIO_NON_MUTATING_MODES.includes(mode)) push(errors, value.length === 0, `handoff.changedFiles must be empty for ${mode} mode`);
  const paths = new Set();
  value.forEach((entry, index) => {
    const label = `handoff.changedFiles[${index}]`;
    if (!exactKeys(entry, CHANGED_FILE_KEYS, label, errors)) return;
    try {
      assertSafeRelativePath(entry.path, `${label}.path`);
    } catch (error) {
      errors.push(error instanceof Error ? error.message : String(error));
    }
    push(errors, !paths.has(entry.path), `${label}.path must be unique`);
    paths.add(entry.path);
    push(errors, isSha256(entry.sha256), `${label}.sha256 must be SHA-256`);
  });
}

function validateHandoff(value, mode, scope, creativeDirection, sourceIds, errors) {
  if (!exactKeys(value, HANDOFF_KEYS, "handoff", errors)) return { independentProofOwner: false };
  push(errors, value.mode === mode, "handoff.mode must match scope.mode");
  if (exactKeys(value.targetIdentity, TARGET_IDENTITY_KEYS, "handoff.targetIdentity", errors)) {
    push(errors, isSha256(value.targetIdentity.requestSha256), "handoff.targetIdentity.requestSha256 must be SHA-256");
    push(errors, hasText(value.targetIdentity.repositoryCommit, 256), "handoff.targetIdentity.repositoryCommit is required");
    push(errors, isSha256(value.targetIdentity.worktreeSha256), "handoff.targetIdentity.worktreeSha256 must be SHA-256");
    push(errors, PLATFORMS.includes(value.targetIdentity.platform), "handoff.targetIdentity.platform is invalid");
    push(errors, /^\d+(?:\.\d+){1,2}$/u.test(value.targetIdentity.deploymentTarget), "handoff.targetIdentity.deploymentTarget must be dotted numeric text");
    push(errors, hasSubstantiveText(value.targetIdentity.scope), "handoff.targetIdentity.scope must be substantive");
    push(errors, Array.isArray(value.targetIdentity.devices), "handoff.targetIdentity.devices must be an array");
    if (Array.isArray(value.targetIdentity.devices)) {
      value.targetIdentity.devices.forEach((device, index) => push(errors, hasSubstantiveText(device), `handoff.targetIdentity.devices[${index}] must be substantive`));
    }
    if (isRecord(scope)) {
      push(errors, value.targetIdentity.requestSha256 === scope.promptSha256, "handoff target request hash must match scope.promptSha256");
      push(errors, value.targetIdentity.repositoryCommit === scope.repositoryCommit, "handoff target repository commit must match scope.repositoryCommit");
      push(errors, value.targetIdentity.worktreeSha256 === scope.worktreeSha256, "handoff target worktree hash must match scope.worktreeSha256");
      push(errors, value.targetIdentity.platform === scope.platform, "handoff target platform must match scope.platform");
    }
  }
  push(errors, hasSubstantiveText(value.summary), "handoff.summary must be substantive");
  if (STUDIO_MUTATING_MODES.includes(mode)) {
    push(errors, meaningfulId(value.behaviorLedgerId), `handoff.behaviorLedgerId is required for ${mode} mode`);
  } else {
    push(errors, value.behaviorLedgerId === null, `handoff.behaviorLedgerId must be null for ${mode} mode`);
  }
  validateChangedFiles(value.changedFiles, mode, errors);
  validateIdArray(value.sourceEvidenceIds, "handoff.sourceEvidenceIds", sourceIds, errors);
  push(errors, meaningfulId(value.implementationOwnerId), "handoff.implementationOwnerId must be meaningful");
  push(errors, meaningfulId(value.proofOwnerId), "handoff.proofOwnerId must be meaningful");
  push(errors, !sameOwner(value.implementationOwnerId, value.proofOwnerId), "handoff proof owner must be independent from implementation owner");
  if (meaningfulId(creativeDirection?.scope?.creativeAuthorId)) {
    push(errors, !sameOwner(creativeDirection.scope.creativeAuthorId, value.proofOwnerId), "handoff proof owner must be independent from creative author");
  }
  if (isRecord(scope)) push(errors, value.implementationOwnerId === scope.implementationOwnerId, "handoff.implementationOwnerId must match scope");
  validateIdArray(value.evidenceIds, "handoff.evidenceIds", null, errors, { minimum: 0, maximum: 128 });
  push(errors, Array.isArray(value.blockers) && value.blockers.length > 0, "handoff.blockers must declare unresolved proof boundaries");
  if (Array.isArray(value.blockers)) value.blockers.forEach((entry, index) => {
    push(errors, hasSubstantiveText(entry), `handoff.blockers[${index}] must be substantive`);
  });
  push(errors, value.verdict === "BLOCKED/UNVERIFIED", "Studio handoff verdict must remain BLOCKED/UNVERIFIED");
  return {
    independentProofOwner: meaningfulId(value.implementationOwnerId)
      && meaningfulId(value.proofOwnerId)
      && !sameOwner(value.implementationOwnerId, value.proofOwnerId)
      && (!meaningfulId(creativeDirection?.scope?.creativeAuthorId)
        || !sameOwner(creativeDirection.scope.creativeAuthorId, value.proofOwnerId)),
  };
}

function malformedResult(message) {
  return {
    valid: false,
    structurallyComplete: false,
    workflowEligible: false,
    targetReadyForProof: false,
    targetCertified: false,
    sourceEvidenceResolved: false,
    requiresSourceResolution: true,
    nativeUXStructurallyReady: false,
    nativeUXReadyForStudio: false,
    proofBoundary: "STRUCTURAL_STUDIO_ENVELOPE_ONLY",
    blockingStates: [],
    certificationBlockers: [message, "Current source bytes and native runtime evidence remain unresolved"],
    errors: [message],
  };
}

/**
 * Validates a mode-aware V8 Studio delivery envelope. This synchronous gate
 * validates structure and internal source-reference alignment only. It cannot
 * resolve filesystem paths, attest current bytes, exercise native behavior, or
 * advance a target to proof readiness or certification.
 */
export function verifyStudioDelivery(delivery) {
  if (!isRecord(delivery)) return malformedResult("delivery must be an object");

  const errors = [];
  const blockingStates = [];
  exactKeys(delivery, TOP_LEVEL_KEYS, "delivery", errors);
  push(errors, delivery.schemaVersion === "8.0", "schemaVersion must be 8.0");
  exactKeys(delivery.identity, IDENTITY_FIELDS, "identity", errors);
  const identity = validateLumaIdentity(delivery.identity);
  errors.push(...identity.errors.map((error) => `identity.${error}`));
  const mode = validateScope(delivery.scope, errors);

  const sourceIds = validateSourceEvidenceRecords(delivery.sourceEvidence, errors, "sourceEvidence");
  const declaredSources = sourceMap(delivery.sourceEvidence);

  const creativeDirection = verifyCreativeDirection(delivery.creativeDirection);
  errors.push(...creativeDirection.errors.map((error) => `creativeDirection.${error}`));
  validateCreativeScopeAlignment(delivery.scope, delivery.creativeDirection, errors);

  const nativeUXContract = validateNativeUXContract(delivery.nativeUXContract);
  errors.push(...nativeUXContract.errors.map((error) => `nativeUXContract.${error}`));

  validateSourceAlignment(delivery, declaredSources, errors);
  const reachabilityById = validateReachability(delivery.reachability, sourceIds, errors);
  validateStateMatrix(delivery.stateMatrix, reachabilityById, sourceIds, errors, blockingStates);
  const handoff = validateHandoff(delivery.handoff, mode, delivery.scope, delivery.creativeDirection, sourceIds, errors);
  validateNativeTargetAlignment(delivery.scope, delivery.nativeUXContract, delivery.handoff, errors);

  const structurallyComplete = errors.length === 0;
  const certificationBlockers = [];
  if (!structurallyComplete) certificationBlockers.push("Studio delivery structure or reference alignment is incomplete");
  if (!creativeDirection.valid) certificationBlockers.push("Creative Direction mode contract is invalid");
  if (!nativeUXContract.valid) certificationBlockers.push("Native UX contract is structurally invalid");
  if (!nativeUXContract.structurallyReadyForStudio) {
    certificationBlockers.push("Native UX structural decisions contain unknown, failed, or unverified claims");
  }
  certificationBlockers.push("Native UX source evidence and target binding have not been independently resolved");
  if (blockingStates.length) certificationBlockers.push(`Reachable states remain planned or unverified: ${[...new Set(blockingStates)].join(", ")}`);
  if (!handoff.independentProofOwner) certificationBlockers.push("An independent proof owner is not established");
  certificationBlockers.push("Declared source paths and hashes have not been resolved against current filesystem bytes");
  certificationBlockers.push("Native runtime, accessibility, RTL, motion, and performance evidence require independent verification");

  return {
    valid: structurallyComplete,
    structurallyComplete,
    workflowEligible: false,
    targetReadyForProof: false,
    targetCertified: false,
    sourceEvidenceResolved: false,
    nativeUXStructurallyReady: nativeUXContract.structurallyReadyForStudio === true,
    nativeUXReadyForStudio: false,
    requiresSourceResolution: true,
    proofBoundary: "STRUCTURAL_STUDIO_ENVELOPE_ONLY_NOT_SOURCE_RESOLUTION_OR_NATIVE_PROOF",
    mode,
    creativeDirection,
    inventionExecution: creativeDirection.inventionReport ? {
      ready: creativeDirection.inventionReport.readyForImplementation,
      selectedConceptId: creativeDirection.inventionReport.selectedConceptId,
      nextAction: creativeDirection.inventionReport.nextAction,
      proofBoundary: "ADVISORY_DIRECTION_ONLY; source, visual, and native proof gates remain separate",
    } : null,
    nativeUXContract,
    reachability: {
      declared: reachabilityById.size,
      reachable: [...reachabilityById.values()].filter((state) => state.reachable === true).length,
      unreachable: [...reachabilityById.values()].filter((state) => state.reachable === false).length,
    },
    blockingStates: [...new Set(blockingStates)],
    blockingDomains: nativeUXContract.blockingDomains ?? [],
    certificationBlockers,
    errors,
  };
}
