import {
  hasSubstantiveText,
  hasText,
  isRecord,
  isSha256,
  sameStringSet,
  semanticTokens,
  textSimilarity,
} from "../evidence/primitives.mjs";
import { evaluateInventionPortfolio, INVENTION_ASSESSMENT_DIMENSIONS } from "./invention-engine.mjs";
import { planInventionStrategy } from "./invention-strategy.mjs";
import { validateMotionContract } from "./motion-contract.mjs";
import { INTERNAL_IDENTITY, VERSION, VISIBLE_IDENTITY } from "./identity.mjs";
import { validateSourceEvidenceRecords, validateTargetBinding } from "./source-evidence.mjs";

export const PRODUCT_DNA_FIELDS = Object.freeze([
  "productPurpose",
  "primaryOutcome",
  "dominantAction",
  "audienceContext",
  "emotionalTone",
  "brandTruth",
  "existingBehavior",
  "nativeExpectations",
  "informationDensity",
  "signatureOpportunity",
  "localization",
  "accessibility",
  "technicalConstraints",
]);

export const CRITICAL_PRODUCT_DNA_FIELDS = Object.freeze([
  "productPurpose",
  "primaryOutcome",
  "dominantAction",
  "audienceContext",
  "existingBehavior",
  "technicalConstraints",
]);

export const CONCEPT_ASSESSMENT_DIMENSIONS = INVENTION_ASSESSMENT_DIMENSIONS;

// Retained as a compatibility export; V8 never accepts author-entered numeric scores.
export const CONCEPT_SCORE_DIMENSIONS = CONCEPT_ASSESSMENT_DIMENSIONS;

export const STRUCTURAL_SIGNATURE_FIELDS = Object.freeze([
  "informationTopology",
  "dominantRegion",
  "navigationFocusModel",
  "disclosureStrategy",
  "signatureInteraction",
  "motionModel",
  "stateRecoveryModel",
  "adaptationModel",
]);

export const PERCEPTUAL_AUTOPSY_DIMENSIONS = Object.freeze([
  "attentionOrder",
  "squintHierarchy",
  "readingPath",
  "density",
  "whitespaceRhythm",
  "typeLadder",
  "semanticColorPressure",
  "affordanceClarity",
  "brandSpecificity",
  "responsiveFailurePoints",
]);

export const CREATIVE_REVIEW_DIMENSIONS = Object.freeze([
  "productSpecificity",
  "hierarchyAtAGlance",
  "compositionRhythm",
  "typographicExpression",
  "colorMaterialRestraint",
  "iconographicCoherence",
  "interactionClarity",
  "motionChoreography",
  "rtlAccessibilityAdaptation",
  "stateAndRecoveryCraft",
]);

export const CREATIVE_MODES = Object.freeze([
  "implement",
  "redesign",
  "refactor",
  "review",
  "animate",
  "audit",
  "spec",
]);

const CLAIM_KEYS = Object.freeze(["status", "value", "evidenceIds", "reasoning"]);
const CLAIM_STATUSES = new Set(["observed", "inferred", "unknown"]);
const SCOPE_KEYS = Object.freeze([
  "mode",
  "target",
  "runId",
  "promptSha256",
  "targetSha256",
  "repositoryCommit",
  "worktreeSha256",
  "platform",
  "materialChange",
  "creativeAuthorId",
  "implementationOwnerId",
]);
const TOP_LEVEL_KEYS = Object.freeze([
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
const CONCEPT_TEXT_FIELDS = Object.freeze([
  "composition",
  "interaction",
  "states",
  "accessibility",
  "rtlLocalization",
  "performance",
  "migration",
  "artDirection",
  "typography",
  "colorMaterial",
  "iconography",
  "motionLanguage",
  "adaptiveComposition",
]);
const DESIGN_DIRECTION_FIELDS = Object.freeze([
  "northStar",
  "signatureMoment",
  "hierarchy",
  "composition",
  "typography",
  "colorMaterial",
  "iconography",
  "interaction",
  "motion",
  "hapticsAudio",
  "copyTone",
  "adaptation",
]);
const PLATFORMS = new Set(["ios", "ipados", "macos"]);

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

function validateEvidenceIds(value, knownIds, label, errors, minimum = 1) {
  push(errors, Array.isArray(value), `${label} must be an array`);
  if (!Array.isArray(value)) return;
  push(errors, value.length >= minimum && value.length <= 32, `${label} must contain ${minimum}..32 entries`);
  push(errors, new Set(value).size === value.length, `${label} must contain unique IDs`);
  value.forEach((id, index) => push(errors,
    hasText(id, 256) && knownIds.has(id),
    `${label}[${index}] must reference resolved source evidence`));
}

function validateSubstantiveArray(value, label, errors, minimum, maximum) {
  push(errors, Array.isArray(value), `${label} must be an array`);
  if (!Array.isArray(value)) return;
  push(errors, value.length >= minimum && value.length <= maximum, `${label} must contain ${minimum}..${maximum} entries`);
  value.forEach((entry, index) => push(errors, hasSubstantiveText(entry), `${label}[${index}] must be substantive`));
  const normalized = value.map((entry) => semanticTokens(entry).join(" "));
  push(errors, new Set(normalized).size === normalized.length, `${label} must not repeat equivalent filler`);
}

function validateScope(value, errors) {
  if (!exactKeys(value, SCOPE_KEYS, "scope", errors)) return null;
  push(errors, CREATIVE_MODES.includes(value.mode), "scope.mode must be one of the seven bounded modes");
  push(errors, hasText(value.target, 1024), "scope.target is required");
  push(errors, hasText(value.runId, 256), "scope.runId is required");
  push(errors, isSha256(value.promptSha256), "scope.promptSha256 must be SHA-256");
  push(errors, isSha256(value.targetSha256), "scope.targetSha256 must be SHA-256");
  push(errors, hasText(value.repositoryCommit, 256), "scope.repositoryCommit is required");
  push(errors, isSha256(value.worktreeSha256), "scope.worktreeSha256 must be SHA-256");
  push(errors, PLATFORMS.has(value.platform), "scope.platform must be ios, ipados, or macos");
  push(errors, typeof value.materialChange === "boolean", "scope.materialChange must be boolean");
  push(errors, hasText(value.creativeAuthorId, 256), "scope.creativeAuthorId is required");
  push(errors, hasText(value.implementationOwnerId, 256), "scope.implementationOwnerId is required");
  return value.mode;
}

export function requirementsForCreativeMode(mode, materialChange = true) {
  switch (mode) {
    case "redesign":
      return { productDNA: true, perceptualAutopsy: true, concepts: 3, selection: true, designDirection: true, motion: true, visualReview: true };
    case "implement":
      return { productDNA: true, perceptualAutopsy: false, concepts: materialChange ? 3 : 1, selection: true, designDirection: true, motion: true, visualReview: true };
    case "spec":
      return { productDNA: true, perceptualAutopsy: materialChange, concepts: materialChange ? 3 : 1, selection: true, designDirection: true, motion: true, visualReview: false };
    case "refactor":
      return { productDNA: materialChange, perceptualAutopsy: false, concepts: materialChange ? 3 : 0, selection: materialChange, designDirection: materialChange, motion: false, visualReview: materialChange };
    case "animate":
      return { productDNA: false, perceptualAutopsy: false, concepts: 0, selection: false, designDirection: false, motion: true, visualReview: false };
    case "review":
    case "audit":
      return { productDNA: false, perceptualAutopsy: false, concepts: 0, selection: false, designDirection: false, motion: false, visualReview: false };
    default:
      return { productDNA: false, perceptualAutopsy: false, concepts: 0, selection: false, designDirection: false, motion: false, visualReview: false };
  }
}

function validateClaim(value, field, knownIds, errors, unknowns) {
  const label = `productDNA.${field}`;
  if (!exactKeys(value, CLAIM_KEYS, label, errors)) return;
  push(errors, CLAIM_STATUSES.has(value.status), `${label}.status is invalid`);
  if (value.status === "unknown") {
    push(errors, value.value === null, `${label}.value must be null when unknown`);
    validateEvidenceIds(value.evidenceIds, knownIds, `${label}.evidenceIds`, errors, 0);
    push(errors, hasSubstantiveText(value.reasoning), `${label}.reasoning must explain the unknown`);
    unknowns.push(field);
    return;
  }
  push(errors, hasSubstantiveText(value.value), `${label}.value must be substantive product reasoning`);
  validateEvidenceIds(value.evidenceIds, knownIds, `${label}.evidenceIds`, errors);
  if (value.status === "inferred") {
    push(errors, hasSubstantiveText(value.reasoning), `${label}.reasoning must explain the inference`);
  } else {
    push(errors, value.reasoning === null, `${label}.reasoning must be null for an observed claim`);
  }
}

function validateProductDNA(value, knownIds, errors, unknowns) {
  const expected = [...PRODUCT_DNA_FIELDS, "constraints"];
  if (!exactKeys(value, expected, "productDNA", errors)) return;
  for (const field of PRODUCT_DNA_FIELDS) validateClaim(value[field], field, knownIds, errors, unknowns);
  validateSubstantiveArray(value.constraints, "productDNA.constraints", errors, 1, 32);
  for (const critical of CRITICAL_PRODUCT_DNA_FIELDS) {
    push(errors, value[critical]?.status !== "unknown", `productDNA.${critical} cannot be unknown for material creative work`);
  }
  const claimValues = PRODUCT_DNA_FIELDS
    .map((field) => value[field]?.value)
    .filter((entry) => typeof entry === "string");
  for (let left = 0; left < claimValues.length; left += 1) {
    for (let right = left + 1; right < claimValues.length; right += 1) {
      push(errors, textSimilarity(claimValues[left], claimValues[right]) < 0.92,
        "Product DNA fields must not repeat equivalent filler");
    }
  }
}

function validateRegion(value, label, errors) {
  const keys = ["captureId", "x", "y", "width", "height"];
  if (!exactKeys(value, keys, label, errors)) return;
  push(errors, hasText(value.captureId, 256), `${label}.captureId is required`);
  for (const field of ["x", "y", "width", "height"]) {
    push(errors, typeof value[field] === "number" && Number.isFinite(value[field]) && value[field] >= 0 && value[field] <= 1,
      `${label}.${field} must be normalized from 0 to 1`);
  }
  if (["x", "width"].every((field) => Number.isFinite(value[field]))) push(errors, value.x + value.width <= 1, `${label} exceeds horizontal bounds`);
  if (["y", "height"].every((field) => Number.isFinite(value[field]))) push(errors, value.y + value.height <= 1, `${label} exceeds vertical bounds`);
  push(errors, value.width > 0 && value.height > 0, `${label} must cover a visible region`);
}

function validatePerceptualAutopsy(value, errors, blocking) {
  if (!exactKeys(value, PERCEPTUAL_AUTOPSY_DIMENSIONS, "perceptualAutopsy", errors)) return;
  for (const dimension of PERCEPTUAL_AUTOPSY_DIMENSIONS) {
    const entry = value[dimension];
    const label = `perceptualAutopsy.${dimension}`;
    if (!exactKeys(entry, ["status", "captureIds", "regions", "observation", "userImpact", "designResponse"], label, errors)) continue;
    push(errors, ["observed", "unavailable"].includes(entry.status), `${label}.status must be observed or unavailable`);
    push(errors, hasSubstantiveText(entry.observation), `${label}.observation must be substantive`);
    push(errors, hasSubstantiveText(entry.userImpact), `${label}.userImpact must be substantive`);
    push(errors, hasSubstantiveText(entry.designResponse), `${label}.designResponse must be substantive`);
    if (entry.status === "observed") {
      push(errors, Array.isArray(entry.captureIds) && entry.captureIds.length >= 1 && entry.captureIds.every((id) => hasText(id, 256)), `${label}.captureIds must name observed baseline captures`);
      push(errors, Array.isArray(entry.regions) && entry.regions.length >= 1 && entry.regions.length <= 8, `${label}.regions must identify visible evidence`);
      for (const [index, region] of (Array.isArray(entry.regions) ? entry.regions : []).entries()) {
        validateRegion(region, `${label}.regions[${index}]`, errors);
        push(errors, entry.captureIds?.includes(region.captureId), `${label}.regions[${index}] must reference a named capture`);
      }
    } else {
      push(errors, Array.isArray(entry.captureIds) && entry.captureIds.length === 0, `${label}.captureIds must be empty when unavailable`);
      push(errors, Array.isArray(entry.regions) && entry.regions.length === 0, `${label}.regions must be empty when unavailable`);
      blocking.push(`perceptualAutopsy.${dimension}`);
    }
  }
}

function validateSignatureInteractions(value, knownIds, label, errors) {
  push(errors, Array.isArray(value) && value.length >= 1 && value.length <= 2, `${label} must contain one or two behavior-tied interactions`);
  for (const [index, entry] of (Array.isArray(value) ? value : []).entries()) {
    const item = `${label}[${index}]`;
    if (!exactKeys(entry, ["behavior", "userValue", "fallback", "evidenceIds"], item, errors)) continue;
    for (const field of ["behavior", "userValue", "fallback"]) push(errors, hasSubstantiveText(entry[field]), `${item}.${field} must be substantive`);
    validateEvidenceIds(entry.evidenceIds, knownIds, `${item}.evidenceIds`, errors);
  }
}

function validateAntiGenericity(value, knownIds, label, errors) {
  if (!exactKeys(value, ["productSpecificSignals", "genericPatternsRejected", "transplantTest"], label, errors)) return;
  push(errors, Array.isArray(value.productSpecificSignals) && value.productSpecificSignals.length >= 3, `${label}.productSpecificSignals requires at least three signals`);
  for (const [index, entry] of (Array.isArray(value.productSpecificSignals) ? value.productSpecificSignals : []).entries()) {
    const item = `${label}.productSpecificSignals[${index}]`;
    if (!exactKeys(entry, ["signal", "evidenceIds"], item, errors)) continue;
    push(errors, hasSubstantiveText(entry.signal), `${item}.signal must be substantive`);
    validateEvidenceIds(entry.evidenceIds, knownIds, `${item}.evidenceIds`, errors);
  }
  validateSubstantiveArray(value.genericPatternsRejected, `${label}.genericPatternsRejected`, errors, 3, 16);
  if (exactKeys(value.transplantTest, ["otherProduct", "failureReasons"], `${label}.transplantTest`, errors)) {
    push(errors, hasSubstantiveText(value.transplantTest.otherProduct), `${label}.transplantTest.otherProduct must be specific`);
    validateSubstantiveArray(value.transplantTest.failureReasons, `${label}.transplantTest.failureReasons`, errors, 3, 12);
  }
}

function validateConcepts(value, expectedCount, knownIds, errors, adaptiveStrategy = null) {
  const countValid = Array.isArray(value) && (adaptiveStrategy
    ? value.length >= adaptiveStrategy.minimumConcepts && value.length <= adaptiveStrategy.maximumConcepts
    : value.length === expectedCount);
  push(errors, countValid, `concepts must contain exactly ${expectedCount} concept${expectedCount === 1 ? "" : "s"} for this mode`);
  if (!Array.isArray(value)) return { ids: [], signatures: [] };
  const ids = new Set();
  const signatures = [];
  for (const [index, concept] of value.entries()) {
    const label = `concepts[${index}]`;
    const required = [
      "id", "name", ...CONCEPT_TEXT_FIELDS, "structuralSignature", "signatureInteractions",
      "antiGenericity", "strengths", "risks", "evidenceIds", ...(adaptiveStrategy ? ["invention"] : []),
    ];
    if (!exactKeys(concept, required, label, errors)) continue;
    push(errors, hasText(concept.id, 256) && !ids.has(concept.id), `${label}.id must be present and unique`);
    if (hasText(concept.id, 256)) ids.add(concept.id);
    push(errors, hasSubstantiveText(concept.name, { minimumLength: 4, minimumUniqueTokens: 1 }), `${label}.name must be meaningful`);
    for (const field of CONCEPT_TEXT_FIELDS) push(errors, hasSubstantiveText(concept[field]), `${label}.${field} must be substantive`);
    validateSubstantiveArray(concept.strengths, `${label}.strengths`, errors, 2, 12);
    validateSubstantiveArray(concept.risks, `${label}.risks`, errors, 1, 12);
    validateEvidenceIds(concept.evidenceIds, knownIds, `${label}.evidenceIds`, errors);
    validateSignatureInteractions(concept.signatureInteractions, knownIds, `${label}.signatureInteractions`, errors);
    validateAntiGenericity(concept.antiGenericity, knownIds, `${label}.antiGenericity`, errors);
    if (exactKeys(concept.structuralSignature, STRUCTURAL_SIGNATURE_FIELDS, `${label}.structuralSignature`, errors)) {
      const values = STRUCTURAL_SIGNATURE_FIELDS.map((field) => concept.structuralSignature[field]);
      values.forEach((entry, fieldIndex) => push(errors, hasSubstantiveText(entry), `${label}.structuralSignature.${STRUCTURAL_SIGNATURE_FIELDS[fieldIndex]} must be substantive`));
      signatures.push({ index, values, tokens: semanticTokens(values.join(" ")) });
    }
  }
  for (let left = 0; !adaptiveStrategy && left < signatures.length; left += 1) {
    for (let right = left + 1; right < signatures.length; right += 1) {
      const a = signatures[left];
      const b = signatures[right];
      const differing = a.values.filter((entry, index) => semanticTokens(entry).join(" ") !== semanticTokens(b.values[index]).join(" ")).length;
      push(errors, differing >= 6, `concepts[${a.index}] and concepts[${b.index}] must differ in at least six structural dimensions`);
      push(errors, textSimilarity(a.values.join(" "), b.values.join(" ")) <= 0.58, `concepts[${a.index}] and concepts[${b.index}] are semantically too similar`);
    }
  }
  return { ids: [...ids], signatures };
}

function validateAssessment(value, conceptIds, knownIds, scope, errors) {
  if (!exactKeys(value, ["creativeAuthorId", "assessmentReviewerId", "implementationOwnerId", "criteriaFrozenBeforeConcepts", "assessments", "selectedConceptId", "rejectedConcepts", "rationale"], "selection", errors)) return [];
  push(errors, value.creativeAuthorId === scope.creativeAuthorId, "selection.creativeAuthorId must match scope");
  push(errors, value.implementationOwnerId === scope.implementationOwnerId, "selection.implementationOwnerId must match scope");
  push(errors, hasText(value.assessmentReviewerId, 256), "selection.assessmentReviewerId is required");
  push(errors, value.assessmentReviewerId !== value.creativeAuthorId && value.assessmentReviewerId !== value.implementationOwnerId, "concept assessment reviewer must be independent from creative and implementation owners");
  push(errors, value.criteriaFrozenBeforeConcepts === true, "selection criteria must be frozen before concepts are assessed");
  push(errors, conceptIds.includes(value.selectedConceptId), "selection.selectedConceptId must reference a concept");
  push(errors, hasSubstantiveText(value.rationale), "selection.rationale must be substantive");
  push(errors, Array.isArray(value.assessments) && value.assessments.length === conceptIds.length, "selection.assessments must cover every concept once");
  const results = [];
  const assessedIds = new Set();
  for (const [index, assessment] of (Array.isArray(value.assessments) ? value.assessments : []).entries()) {
    const label = `selection.assessments[${index}]`;
    if (!exactKeys(assessment, ["conceptId", "dimensions"], label, errors)) continue;
    push(errors, conceptIds.includes(assessment.conceptId) && !assessedIds.has(assessment.conceptId), `${label}.conceptId must be unique and known`);
    assessedIds.add(assessment.conceptId);
    if (!exactKeys(assessment.dimensions, CONCEPT_ASSESSMENT_DIMENSIONS, `${label}.dimensions`, errors)) continue;
    let passed = 0;
    let blocking = 0;
    for (const dimension of CONCEPT_ASSESSMENT_DIMENSIONS) {
      const row = assessment.dimensions[dimension];
      const rowLabel = `${label}.dimensions.${dimension}`;
      if (!exactKeys(row, ["status", "evidenceIds", "observation"], rowLabel, errors)) continue;
      push(errors, ["pass", "fail", "unverified"].includes(row.status), `${rowLabel}.status is invalid`);
      validateEvidenceIds(row.evidenceIds, knownIds, `${rowLabel}.evidenceIds`, errors);
      push(errors, hasSubstantiveText(row.observation), `${rowLabel}.observation must be substantive`);
      if (row.status === "pass") passed += 1;
      else blocking += 1;
    }
    results.push({ id: assessment.conceptId, passed, blocking, eligible: passed === CONCEPT_ASSESSMENT_DIMENSIONS.length && blocking === 0 });
  }
  const selected = results.find((entry) => entry.id === value.selectedConceptId);
  push(errors, selected?.eligible === true, "selected concept must pass every independently assessed dimension");
  const strongest = Math.max(...results.map((entry) => entry.passed), -1);
  push(errors, selected?.passed === strongest, "selection must choose the strongest independently assessed concept");
  const expectedRejected = conceptIds.length - 1;
  push(errors, Array.isArray(value.rejectedConcepts) && value.rejectedConcepts.length === expectedRejected, `selection.rejectedConcepts must explain exactly ${expectedRejected} rejected concept(s)`);
  const rejected = new Set();
  for (const [index, entry] of (Array.isArray(value.rejectedConcepts) ? value.rejectedConcepts : []).entries()) {
    const label = `selection.rejectedConcepts[${index}]`;
    if (!exactKeys(entry, ["conceptId", "rationale"], label, errors)) continue;
    push(errors, conceptIds.includes(entry.conceptId) && entry.conceptId !== value.selectedConceptId && !rejected.has(entry.conceptId), `${label}.conceptId must be a unique non-selected concept`);
    rejected.add(entry.conceptId);
    push(errors, hasSubstantiveText(entry.rationale), `${label}.rationale must be substantive`);
  }
  return results;
}

function validateDesignDirection(value, knownIds, errors) {
  const keys = [...DESIGN_DIRECTION_FIELDS, "antiGoals", "approvedPrimitives", "evidenceIds"];
  if (!exactKeys(value, keys, "designDirection", errors)) return;
  for (const field of DESIGN_DIRECTION_FIELDS) push(errors, hasSubstantiveText(value[field]), `designDirection.${field} must be substantive`);
  validateSubstantiveArray(value.antiGoals, "designDirection.antiGoals", errors, 3, 16);
  validateSubstantiveArray(value.approvedPrimitives, "designDirection.approvedPrimitives", errors, 3, 32);
  validateEvidenceIds(value.evidenceIds, knownIds, "designDirection.evidenceIds", errors);
}

function validateVisualLink(value, errors, maximumIterations = 2) {
  if (!exactKeys(value, ["iterationCount", "visualReview"], "firstRenderReview", errors)) return;
  push(errors, Number.isInteger(value.iterationCount) && value.iterationCount >= 1 && value.iterationCount <= maximumIterations, `firstRenderReview.iterationCount must be between 1 and ${maximumIterations}`);
  if (!exactKeys(value.visualReview, ["bundlePath", "bundleSha256"], "firstRenderReview.visualReview", errors)) return;
  push(errors, hasText(value.visualReview.bundlePath, 1024), "firstRenderReview.visualReview.bundlePath is required");
  push(errors, isSha256(value.visualReview.bundleSha256), "firstRenderReview.visualReview.bundleSha256 must be SHA-256");
}

function validateModeDeliverable(value, mode, knownIds, errors) {
  if (!["review", "audit"].includes(mode)) return;
  if (!exactKeys(value, ["summary", "findings", "evidenceIds", "proofBoundary"], "modeDeliverable", errors)) return;
  push(errors, hasSubstantiveText(value.summary), "modeDeliverable.summary must be substantive");
  validateSubstantiveArray(value.findings, "modeDeliverable.findings", errors, 1, 64);
  validateEvidenceIds(value.evidenceIds, knownIds, "modeDeliverable.evidenceIds", errors);
  push(errors, hasSubstantiveText(value.proofBoundary), "modeDeliverable.proofBoundary must be explicit");
}

export function verifyCreativeDirection(input) {
  const errors = [];
  const blocking = [];
  if (!isRecord(input)) {
    return {
      valid: false,
      structurallyValid: false,
      workflowEligible: false,
      firstPassReady: false,
      targetCertified: false,
      conceptResults: [],
      reviewBlocking: [],
      errors: ["creative direction input must be an object"],
    };
  }
  exactKeys(input, [...TOP_LEVEL_KEYS, ...(Object.hasOwn(input, "invention") ? ["invention"] : [])], "creative direction", errors);
  push(errors, input.schemaVersion === "8.0", "creative direction schemaVersion must be 8.0");
  if (exactKeys(input.identity, ["internal", "visible", "version"], "identity", errors)) {
    push(errors, input.identity.internal === INTERNAL_IDENTITY, `identity.internal must be ${INTERNAL_IDENTITY}`);
    push(errors, input.identity.visible === VISIBLE_IDENTITY, `identity.visible must be ${VISIBLE_IDENTITY}`);
    push(errors, input.identity.version === VERSION, `identity.version must be ${VERSION}`);
  }
  validateTargetBinding(input.targetBinding, errors, "targetBinding");
  const mode = validateScope(input.scope, errors);
  if (isRecord(input.scope) && isRecord(input.targetBinding)) {
    push(errors, input.scope.runId === input.targetBinding.runId, "scope.runId must match targetBinding.runId");
    push(errors, input.scope.promptSha256 === input.targetBinding.promptSha256, "scope.promptSha256 must match targetBinding.promptSha256");
    push(errors, input.scope.targetSha256 === input.targetBinding.subjectSha256, "scope.targetSha256 must match targetBinding.subjectSha256");
    push(errors, input.scope.repositoryCommit === input.targetBinding.repositoryCommit, "scope.repositoryCommit must match targetBinding.repositoryCommit");
    push(errors, input.scope.worktreeSha256 === input.targetBinding.worktreeSha256, "scope.worktreeSha256 must match targetBinding.worktreeSha256");
  }
  const knownIds = validateSourceEvidenceRecords(input.sourceEvidence, errors);
  const requirements = requirementsForCreativeMode(mode, input.scope?.materialChange);
  const unknowns = [];
  if (requirements.productDNA) validateProductDNA(input.productDNA, knownIds, errors, unknowns);
  else push(errors, input.productDNA === null || input.productDNA === undefined, `productDNA must be omitted or null in ${mode} mode`);
  if (requirements.perceptualAutopsy) validatePerceptualAutopsy(input.perceptualAutopsy, errors, blocking);
  else push(errors, input.perceptualAutopsy === null || input.perceptualAutopsy === undefined, `perceptualAutopsy must be omitted or null in ${mode} mode`);

  let conceptResults = [];
  let inventionReport = null;
  const adaptive = Object.hasOwn(input, "invention");
  const adaptivePlan = adaptive ? planInventionStrategy(input.invention?.request) : null;
  if (requirements.concepts > 0) {
    if (adaptive) {
      exactKeys(input.invention, ["request", "explorationLog", ...(["MAX","OMEGA"].includes(input.invention?.request?.profile)?["qualityPacket","supremePacket"]:[])], "invention", errors);
      inventionReport = evaluateInventionPortfolio({
        request: input.invention?.request, concepts: input.concepts,
        selection: input.selection, explorationLog: input.invention?.explorationLog,
        ...(["MAX","OMEGA"].includes(input.invention?.request?.profile)?{qualityPacket:input.invention?.qualityPacket,supremePacket:input.invention?.supremePacket}:{}),
      });
      errors.push(...inventionReport.errors.map((error) => `invention.${error}`));
      const request = input.invention?.request;
      push(errors, request?.mode === input.scope?.mode && request?.target === input.scope?.target, "invention request must match the Creative scope");
      push(errors, request?.purpose === input.productDNA?.productPurpose?.value
        && request?.primaryOutcome === input.productDNA?.primaryOutcome?.value, "invention must use the same source-bound Product DNA");
      push(errors, Array.isArray(request?.sourceEvidenceIds) && request.sourceEvidenceIds.every((id) => knownIds.has(id)), "invention source references must exist in the Creative evidence graph");
      if(["MAX","OMEGA"].includes(input.invention?.request?.profile) && inventionReport.creativeQuality?.readyForPrototype!==true) blocking.push("MAX creative quality packet incomplete");
      if (!inventionReport.readyForImplementation) blocking.push("invention requires convergence or unresolved gate repair");
    }
    const concepts = validateConcepts(input.concepts, requirements.concepts, knownIds, errors, adaptivePlan?.strategy);
    if (requirements.selection) conceptResults = validateAssessment(input.selection, concepts.ids, knownIds, input.scope ?? {}, errors);
  } else {
    push(errors, !adaptive, "invention must be omitted in focused modes without concepts");
    push(errors, input.concepts === null || input.concepts === undefined, `concepts must be omitted or null in ${mode} mode`);
    push(errors, input.selection === null || input.selection === undefined, `selection must be omitted or null in ${mode} mode`);
  }
  if (requirements.designDirection) validateDesignDirection(input.designDirection, knownIds, errors);
  else push(errors, input.designDirection === null || input.designDirection === undefined, `designDirection must be omitted or null in ${mode} mode`);

  let motionReport = null;
  if (requirements.motion) {
    motionReport = validateMotionContract(input.motionContract, {
      mode,
      required: true,
      canonicalSourceEvidence: input.sourceEvidence,
    });
    errors.push(...motionReport.errors.map((error) => `motionContract.${error}`));
    if (!motionReport.valid) {
      blocking.push(...motionReport.findingIds.map((findingId) => `motionContract.${findingId}`));
    }
  } else push(errors, input.motionContract === null || input.motionContract === undefined, `motionContract must be omitted or null in ${mode} mode`);

  if (requirements.visualReview) validateVisualLink(input.firstRenderReview, errors, adaptivePlan?.strategy ? adaptivePlan.strategy.maximumCorrectionPasses + 1 : 2);
  else push(errors, input.firstRenderReview === null || input.firstRenderReview === undefined, `firstRenderReview must be omitted or null in ${mode} mode`);
  validateModeDeliverable(input.modeDeliverable, mode, knownIds, errors);
  if (!["review", "audit"].includes(mode)) {
    push(errors, input.modeDeliverable === null || input.modeDeliverable === undefined, `modeDeliverable must be omitted or null in ${mode} mode`);
  }

  const structurallyValid = errors.length === 0;
  return {
    valid: structurallyValid,
    structurallyValid,
    workflowEligible: false,
    firstPassReady: false,
    targetCertified: false,
    proofBoundary: "STRUCTURE_AND_REFERENCE_GRAPH_ONLY",
    requiresResolvedSourceEvidence: true,
    requiresResolvedVisualEvidence: requirements.visualReview,
    requirements,
    unknownProductDnaFields: unknowns,
    conceptResults,
    inventionReport,
    creativeSystem: adaptive ? "ADAPTIVE_INVENTION" : "COMPATIBILITY_DIRECTION",
    motionReport,
    reviewBlocking: [...new Set(blocking)],
    errors,
  };
}
