import { assessSupremeForPortfolio } from "./supreme-intelligence.mjs";
import {
  hasSubstantiveText, hasText, isRecord, sameStringSet, semanticTokens, sha256Canonical, textSimilarity,
} from "../evidence/primitives.mjs";
import { resolveInventionExecutionPolicy } from "./execution-policy.mjs";
import { nativeUXObligationsForInvention } from "./native-ux-contract.mjs";
import { motionObligationsForInvention } from "./motion-contract.mjs";
import { planInventionStrategy } from "./invention-strategy.mjs";
import { evaluateCreativeQuality } from "./creative-quality.mjs";

export const INVENTION_ASSESSMENT_DIMENSIONS = Object.freeze([
  "taskClarity", "productDnaFit", "informationArchitecture", "visualHierarchy", "typographyCraft",
  "colorMaterialIconography", "nativeAppleBehavior", "interactionDelight", "accessibilityRtlResilience",
  "reachableStateCompleteness", "motionMeaning", "animationCraft", "performanceFeasibility",
  "migrationSafety", "antiGenericity", "longTermProductLeverage",
]);
export const INVENTION_SIGNATURE_FIELDS = Object.freeze([
  "informationTopology", "dominantRegion", "navigationFocusModel", "disclosureStrategy",
  "signatureInteraction", "motionModel", "stateRecoveryModel", "adaptationModel",
]);

const CONVENTIONAL_PATTERNS = Object.freeze([
  { id: "card-wall", pattern: /\b(?:card (?:wall|grid)|bento|dashboard tiles)\b/iu },
  { id: "fashion-material", pattern: /\b(?:glassmorphism|neumorphism|glowing gradient|gradient mesh)\b/iu },
  { id: "ceremonial-hero", pattern: /\b(?:oversized hero|hero headline|giant greeting)\b/iu },
  { id: "hidden-gesture", pattern: /\b(?:gesture[- ]only|hidden swipe|secret gesture)\b/iu },
]);

function substantive(value) {
  return hasSubstantiveText(value, { minimumLength: 16, minimumUniqueTokens: 3 });
}

function stringList(value, minimum = 1, maximum = 64) {
  return Array.isArray(value) && value.length >= minimum && value.length <= maximum
    && value.every((entry) => hasText(entry, 4096)) && new Set(value).size === value.length;
}

export function detectConventionalPatterns(concepts, domain = "") {
  if (!Array.isArray(concepts)) return [];
  const hints = [];
  for (const concept of concepts) {
    if (!isRecord(concept)) continue;
    // Only inspect proposed treatment, not the concept's rejected-pattern list.
    const surface = [concept.composition, concept.artDirection, concept.interaction, concept.colorMaterial].join(" ");
    for (const { id, pattern } of CONVENTIONAL_PATTERNS) {
      if (pattern.test(surface)) hints.push({ conceptId: concept.id, id, severity: "review", kind: "STATIC_HINT",
        observation: "A conventional motif is proposed. Judge its domain benefit, discoverability, and alternatives; a familiar pattern can still be the right choice." });
    }
    const signals = concept.antiGenericity?.productSpecificSignals;
    if (!Array.isArray(signals) || signals.length === 0) hints.push({ conceptId: concept.id, id: "missing-domain-mechanism", severity: "review", kind: "STATIC_HINT",
      observation: `No product-specific signals were supplied for ${domain}. A reviewer must apply the transplant test.` });
  }
  return hints;
}

function inspectMechanisms(concept, request, errors) {
  const label = `concept ${concept.id ?? "unknown"}.invention`;
  const invention = concept.invention;
  if (!isRecord(invention)) { errors.push(`${label} is required`); return []; }
  for (const field of ["hypothesis", "counterfactual", "crossDomainTransfer", "falsificationTest"]) {
    if (!substantive(invention[field])) errors.push(`${label}.${field} must record a useful, falsifiable design decision`);
  }
  if (!Array.isArray(invention.mechanisms) || invention.mechanisms.length < 1 || invention.mechanisms.length > 8) {
    errors.push(`${label}.mechanisms must contain 1..8 implementable mechanisms`); return [];
  }
  const ids = new Set();
  for (const mechanism of invention.mechanisms) {
    if (!isRecord(mechanism)) { errors.push(`${label} mechanism must be an object`); continue; }
    if (!hasText(mechanism.id, 128) || ids.has(mechanism.id)) errors.push(`${label} mechanism IDs must be unique and bounded`);
    ids.add(mechanism.id);
    for (const field of ["stateOwner", "navigationOwner"]) {
      if (!hasText(mechanism[field], 256) || /\b(?:unknown|unverified|placeholder|todo|tbd|not supplied|not provided)\b/iu.test(mechanism[field])) errors.push(`${label}.${mechanism.id}.${field} must identify the actual source owner`);
    }
    for (const field of ["userBenefit", "nativePrimitive", "integrationSeam", "availability", "fallback", "validation"]) {
      if (!substantive(mechanism[field])) errors.push(`${label}.${mechanism.id}.${field} must explain a concrete implementation decision`);
    }
    if (!stringList(mechanism.sourceEvidenceIds)
      || mechanism.sourceEvidenceIds.some((id) => !request.sourceEvidenceIds.includes(id))) errors.push(`${label}.${mechanism.id} must reference declared source evidence`);
    const primitive = String(mechanism.nativePrimitive ?? "");
    if (request.platform === "android" && /\b(?:SwiftUI|UIKit|Objective-C|UIView|ScrollViewReader)\b/iu.test(primitive))
      errors.push(`${label}.${mechanism.id}: Apple primitive conflicts with Android platform`);
    if (["ios","ipados"].includes(request.platform) && /\b(?:Jetpack Compose|LazyColumn|Android Activity|Composable)\b/iu.test(primitive))
      errors.push(`${label}.${mechanism.id}: Android primitive conflicts with Apple platform`);
    if (typeof mechanism.requiresNewBackend !== "boolean") errors.push(`${label}.${mechanism.id}.requiresNewBackend must be explicit`);
    if (!stringList(mechanism.incompatibleWith, 0, 16)) errors.push(`${label}.${mechanism.id}.incompatibleWith must name incompatible mechanism IDs`);
  }
  const feasibility = invention.feasibility;
  if (!isRecord(feasibility)) errors.push(`${label}.feasibility is required`);
  else {
    if (!["feasible", "risky", "unverified", "infeasible"].includes(feasibility.status)) errors.push(`${label}.feasibility.status is invalid`);
    for (const field of ["deploymentCompatibility", "performance", "stateAndConcurrency", "accessibilityAndRtl", "rollback"]) {
      if (!substantive(feasibility[field])) errors.push(`${label}.feasibility.${field} must be substantive`);
    }
  }
  return invention.mechanisms.filter(isRecord);
}

function inspectConcepts(concepts, request, strategy, errors) {
  const ids = new Set();
  if (!Array.isArray(concepts) || concepts.length < strategy.minimumConcepts || concepts.length > strategy.maximumConcepts) {
    errors.push(`concepts must contain ${strategy.minimumConcepts}..${strategy.maximumConcepts} task-appropriate alternatives`);
    return [];
  }
  for (const concept of concepts) {
    if (!isRecord(concept)) { errors.push("each concept must be an object"); continue; }
    if (!hasText(concept.id, 256) || ids.has(concept.id)) errors.push("concept IDs must be unique and bounded");
    ids.add(concept.id);
    if (!hasText(concept.name, 256)) errors.push(`concept ${concept.id} needs a name`);
    if (!isRecord(concept.structuralSignature)
      || INVENTION_SIGNATURE_FIELDS.some((field) => !substantive(concept.structuralSignature[field]))) {
      errors.push(`concept ${concept.id} requires eight concrete structural signature decisions`);
    }
    inspectMechanisms(concept, request, errors);
  }
  const validConcepts = concepts.filter(isRecord);
  for (let left = 0; left < validConcepts.length; left += 1) {
    for (let right = left + 1; right < validConcepts.length; right += 1) {
      const a = validConcepts[left];
      const b = validConcepts[right];
      const differences = INVENTION_SIGNATURE_FIELDS.filter((field) => (
        textSimilarity(a.structuralSignature?.[field] ?? "", b.structuralSignature?.[field] ?? "") < 0.8
      )).length;
      if (differences < strategy.structuralDifferenceMinimum) errors.push(`concepts ${a.id} and ${b.id} are surface variants; change at least ${strategy.structuralDifferenceMinimum} structural mechanisms`);
    }
  }
  return validConcepts;
}

function inspectSelection(selection, concepts, request, errors) {
  if (!isRecord(selection)) { errors.push("selection requires independent comparative model or human judgment"); return []; }
  if (!sameStringSet(Object.keys(selection), ["creativeAuthorId", "assessmentReviewerId", "implementationOwnerId", "criteriaFrozenBeforeConcepts",
    "assessments", "selectedConceptId", "rejectedConcepts", "rationale"])) errors.push("selection must use the qualitative comparative contract without numeric scores or unknown fields");
  for (const field of ["creativeAuthorId", "implementationOwnerId", "assessmentReviewerId"]) {
    if (!hasText(selection[field], 256)) errors.push(`selection.${field} must identify the declared owner`);
  }
  const owners = [selection.creativeAuthorId, selection.implementationOwnerId].map((value) => semanticTokens(value).join(" "));
  const reviewer = semanticTokens(selection.assessmentReviewerId).join(" ");
  if (!reviewer || owners.includes(reviewer)) errors.push("selection reviewer must differ from creative and implementation owners");
  if (selection.criteriaFrozenBeforeConcepts !== true) errors.push("selection dimensions must be frozen before concept generation");
  if (!substantive(selection.rationale)) errors.push("selection must explain the comparative product tradeoff");
  const ids = concepts.map((concept) => concept.id);
  if (!ids.includes(selection.selectedConceptId)) errors.push("selectedConceptId must reference a known concept");
  if (!Array.isArray(selection.assessments) || !sameStringSet(selection.assessments.map((row) => row?.conceptId), ids)) {
    errors.push("selection.assessments must cover each concept exactly once");
  }
  const eligible = [];
  const dimensions = INVENTION_ASSESSMENT_DIMENSIONS.map(d => request.platform === "android" && d === "nativeAppleBehavior" ? "nativeAndroidBehavior" : d);
  for (const assessment of (Array.isArray(selection.assessments) ? selection.assessments : [])) {
    if (!isRecord(assessment?.dimensions) || !sameStringSet(Object.keys(assessment.dimensions), dimensions)) {
      errors.push(`assessment ${assessment?.conceptId} requires exactly sixteen qualitative dimensions`); continue;
    }
    let passed = true;
    for (const dimension of dimensions) {
      const row = assessment.dimensions[dimension];
      if (!isRecord(row) || !sameStringSet(Object.keys(row), ["status", "evidenceIds", "observation"])
        || !["pass", "fail", "unverified"].includes(row.status) || !substantive(row.observation)
        || !stringList(row.evidenceIds) || row.evidenceIds.some((id) => !request.sourceEvidenceIds.includes(id))) {
        errors.push(`assessment ${assessment.conceptId}.${dimension} needs a qualitative finding and known source references`);
      }
      if (row?.status !== "pass") passed = false;
    }
    const concept = concepts.find((entry) => entry.id === assessment.conceptId);
    if (passed && concept?.invention?.feasibility?.status === "feasible"
      && Array.isArray(concept.invention.mechanisms) && !concept.invention.mechanisms.some((mechanism) => mechanism?.requiresNewBackend === true)) eligible.push(assessment.conceptId);
  }
  const rejectedIds = ids.filter((id) => id !== selection.selectedConceptId);
  if (!Array.isArray(selection.rejectedConcepts)
    || !sameStringSet(selection.rejectedConcepts.map((row) => row?.conceptId), rejectedIds)
    || selection.rejectedConcepts.some((row) => !substantive(row?.rationale))) errors.push("selection must explain every rejected alternative once");
  return eligible;
}

function inspectExploration(log, concepts, strategy, errors) {
  if (!Array.isArray(log) || log.length < (strategy.minimumRounds ?? 1) || log.length > strategy.maximumRounds) {
    errors.push("explorationLog must record 1..maximumRounds actual rounds"); return null;
  }
  const seen = new Set();
  for (const [index, row] of log.entries()) {
    if (!isRecord(row) || row.round !== index + 1 || !["high", "low", "none"].includes(row.marginalValue)
      || !substantive(row.rationale) || !stringList(row.conceptIds)
      || row.conceptIds.some((id) => !concepts.some((concept) => concept.id === id) || seen.has(id))
      || !stringList(row.unresolvedQuestions, 0, 32)) errors.push(`explorationLog[${index}] must record a sequential round, new known concepts, marginal value, and unresolved questions`);
    if (Array.isArray(row?.conceptIds)) row.conceptIds.forEach((id) => seen.add(id));
  }
  if (!sameStringSet([...seen], concepts.map((concept) => concept.id))) errors.push("explorationLog must account for every concept");
  return log.at(-1);
}

export function evaluateInventionPortfolio(input = {}) {
  const { request, concepts, selection, explorationLog } = isRecord(input) ? input : {};
  const plan = planInventionStrategy(request);
  const errors = [...plan.errors];
  if (!plan.valid) return { valid: false, readyForImplementation: false, targetCertified: false, errors };
  if (plan.strategy.minimumConcepts === 0) {
    return { valid: true, readyForImplementation: false, nextAction: "USE_FOCUSED_MODE_CONTRACT", strategy: plan.strategy, targetCertified: false, errors: [] };
  }
  const inspected = inspectConcepts(concepts, request, plan.strategy, errors);
  const eligibleConceptIds = inspectSelection(selection, inspected, request, errors);
  const lastRound = inspectExploration(explorationLog, inspected, plan.strategy, errors);
  const selectedEligible = eligibleConceptIds.includes(selection?.selectedConceptId);
  const unresolvedQuestions = lastRound?.unresolvedQuestions ?? [];
  const diminished = ["low", "none"].includes(lastRound?.marginalValue);
  const atBudget = (Array.isArray(concepts) && concepts.length >= plan.strategy.maximumConcepts)
    || (Array.isArray(explorationLog) && explorationLog.length >= plan.strategy.maximumRounds);
  const supremeAssessment = plan.strategy.supremeRequired ? assessSupremeForPortfolio(input) : null;
  if (supremeAssessment && !supremeAssessment.readyForReview) errors.push(...supremeAssessment.errors);
  const ready = errors.length === 0 && selectedEligible && unresolvedQuestions.length === 0
    && (diminished || atBudget) && request.capabilities.modelReasoning;
  const creativeQuality = evaluateCreativeQuality(input.qualityPacket, request, plan.strategy, ready ? selection.selectedConceptId : null, inspected);
  const nextAction = ready ? creativeQuality.readyForPrototype ? "IMPLEMENT_SELECTED_DIRECTION" : "COMPLETE_SOVEREIGN_QUALITY_GATE"
    : atBudget ? "STOP_WITH_UNRESOLVED_GATES" : selectedEligible ? "EXPLORE_REMAINING_UNCERTAINTY" : "REVISE_OR_DIVERGE";
  return {
    valid: errors.length === 0, strategy: plan.strategy,
    portfolioSha256: sha256Canonical(input), eligibleConceptIds,
    selectedConceptId: selectedEligible ? selection.selectedConceptId : null,
    readyForImplementation: ready, nextAction, creativeQuality, supremeAssessment,
    convergence: { diminished, atBudget, unresolvedQuestions },
    conventionalPatternHints: detectConventionalPatterns(inspected, request.domain),
    selectionBasis: "Independent comparative judgment plus non-negotiable product/native gates; no numeric artistic ranking.",
    executionGate: "ADVISORY_ONLY",
    judgmentProvenanceVerified: false,
    sourceEvidenceResolved: false,
    implementationAuthorized: false,
    proofBoundary: "ADVISORY_MODEL_OR_HUMAN_DECISIONS_AND_STRUCTURAL_FEASIBILITY_NOT_ARTISTIC_OR_RUNTIME_CERTIFICATION",
    targetCertified: false, errors,
  };
}

/** @param {{portfolio?: any, synthesis?: any}} options */
export function synthesizeInvention({ portfolio, synthesis } = {}) {
  const assessment = evaluateInventionPortfolio(portfolio);
  const errors = [...assessment.errors];
  const mechanisms = [];
  if (!assessment.readyForImplementation) errors.push("portfolio has not converged on an eligible implementation direction");
  if (!isRecord(synthesis)) errors.push("synthesis must be an explicit model-reviewed mechanism composition");
  if (errors.length) return {
    valid: false, readyForImplementation: false,
    portfolioSha256: assessment.portfolioSha256 ?? null, baseConceptId: synthesis?.baseConceptId ?? null,
    mechanisms: [], judgmentProvenanceVerified: false, sourceEvidenceResolved: false, implementationAuthorized: false, targetCertified: false,
    proofBoundary: "ADVISORY_COHERENCE_AND_OWNER_COMPATIBILITY_ONLY", errors,
  };
  if (isRecord(synthesis)) {
    if (synthesis.baseConceptId !== assessment.selectedConceptId) errors.push("synthesis must retain the selected concept's task model");
    if (!Array.isArray(synthesis.contributions) || synthesis.contributions.length < 1 || synthesis.contributions.length > 8) errors.push("synthesis requires 1..8 bounded contributions");
    const used = new Set();
    for (const row of (Array.isArray(synthesis.contributions) ? synthesis.contributions : [])) {
      const concept = portfolio?.concepts?.find((entry) => entry.id === row?.conceptId);
      const mechanism = concept?.invention?.mechanisms?.find((entry) => entry.id === row?.mechanismId);
      const key = `${row?.conceptId}/${row?.mechanismId}`;
      if (!assessment.eligibleConceptIds?.includes(row?.conceptId) || !mechanism || used.has(key) || !substantive(row?.compatibilityRationale)) {
        errors.push(`synthesis contribution ${key} must be unique, eligible, and justified`); continue;
      }
      used.add(key);
      mechanisms.push({ ...mechanism, conceptId: concept.id, key });
    }
    if (!mechanisms.some((row) => row.conceptId === synthesis.baseConceptId)) errors.push("synthesis must include a mechanism from its base concept");
    for (const mechanism of mechanisms) {
      if (mechanism.incompatibleWith.some((id) => mechanisms.some((row) => row.id === id || row.key === id))) errors.push(`synthesis contains an incompatible mechanism: ${mechanism.key}`);
    }
    for (const field of ["stateOwner", "navigationOwner"]) {
      if (new Set(mechanisms.map((row) => row[field])).size > 1) errors.push(`synthesis introduces conflicting ${field} responsibilities`);
    }
    const review = synthesis.coherenceReview;
    if (!isRecord(review) || review.status !== "pass" || !substantive(review.observation)
      || review.reviewerId !== portfolio?.selection?.assessmentReviewerId) errors.push("synthesis coherence requires the independent comparative reviewer");
  }
  return {
    valid: errors.length === 0, readyForImplementation: errors.length === 0,
    portfolioSha256: assessment.portfolioSha256 ?? null,
    baseConceptId: synthesis?.baseConceptId ?? null, mechanisms,
    creativeQuality: assessment.creativeQuality, supremeAssessment: assessment.supremeAssessment,
    nextAction: errors.length ? "REVISE_OR_DIVERGE" : assessment.creativeQuality?.readyForPrototype ? "IMPLEMENT_SELECTED_DIRECTION" : "COMPLETE_SOVEREIGN_QUALITY_GATE",
    judgmentProvenanceVerified: false, sourceEvidenceResolved: false, implementationAuthorized: false, targetCertified: false,
    proofBoundary: "ADVISORY_COHERENCE_AND_OWNER_COMPATIBILITY_ONLY", errors,
  };
}

/** @param {{portfolio?: any, synthesis?: any}} options */
export function planInventionImplementation({ portfolio, synthesis } = {}) {
  const result = synthesizeInvention({ portfolio, synthesis });
  if (!result.valid) return { ...result, steps: [] };
  const strategy=evaluateInventionPortfolio(portfolio).strategy;
  return {
    ...result,
    executionPolicy: resolveInventionExecutionPolicy(strategy, portfolio.request.capabilities, result.creativeQuality),
    ...(strategy.supremeRequired && result.creativeQuality?.readyForPrototype ? {nextAction:"VERIFY_SUPREME_ARTIFACTS"} : {}),
    nativeUXObligations: result.mechanisms.map((mechanism) => nativeUXObligationsForInvention(mechanism, portfolio.request.platform)),
    motionObligations: result.mechanisms.map(motionObligationsForInvention),
    executionOrder: ["minimal-inspection", "maximum-invention", "intelligent-synthesis", "direct-implementation", "real-verification"],
    steps: result.mechanisms.map((mechanism) => ({
      mechanismId: mechanism.key, nativePrimitive: mechanism.nativePrimitive,
      integrationSeam: mechanism.integrationSeam, stateOwner: mechanism.stateOwner, navigationOwner: mechanism.navigationOwner,
      availability: mechanism.availability, fallback: mechanism.fallback, validation: mechanism.validation,
      sourceEvidenceIds: [...mechanism.sourceEvidenceIds],
    })),
    preservedContracts: [...portfolio.request.preservedContracts],
    requiredHandoffs: ["source-bound-brand", "native-ux-contract", "motion-contract", "behavior-ledger", "studio-delivery", "visual-review", "independent-proof"],
    validation: {
      source: "Check current owners, availability guards, localization, lifecycle cancellation, and source/distribution parity.",
      behavior: "Exercise reachable loading, empty, partial, disabled, denied, offline, error, recovery, and success paths.",
      native: portfolio.request.platform === "android"
        ? "Verify TalkBack, font scaling, RTL/LTR, touch targets, predictive back, IME, reduced motion and device performance."
        : "Verify VoiceOver, Dynamic Type through AX5, Arabic RTL/English LTR, touch targets, Reduce Motion, and performance on an authorized native path.",
      rendered: "Inspect actual capture pixels against the selected hypothesis and implementation details; correct concrete defects.",
    },
    unavailableValidation: Object.entries(portfolio.request.capabilities).filter(([, available]) => !available).map(([capability]) => capability),
  };
}
