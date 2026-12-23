import { INVENTION_ASSESSMENT_DIMENSIONS, INVENTION_SIGNATURE_FIELDS } from "../../src/core/invention-engine.mjs";

export function inventionRequest(overrides = {}) {
  return {
    target: "Sources/Care/CareTimelineView.swift",
    domain: "Companion animal care scheduling",
    purpose: "Help a household coordinate recurring pet care without duplicate completion.",
    primaryOutcome: "Complete the next due care task with clear household ownership and safe undo.",
    mode: "redesign", kind: "redesign", risk: "medium", uncertainty: "high", budgetMinutes: 30,
    constraints: ["Preserve Arabic RTL and English LTR with Dynamic Type through AX5.", "Use the existing source-owned care and navigation stores."],
    preservedContracts: ["Task identities, server-authorized writes, existing routes, and audit events remain unchanged."],
    sourceEvidenceIds: ["care-source"],
    capabilities: { modelReasoning: true, imageInspection: false, renderer: false, nativeBuild: false, deviceRuntime: false },
    ...overrides,
  };
}

export function inventionDetails(id = "timeline") {
  return {
    hypothesis: "A shared care horizon reduces competing household actions by making the next responsible person visible.",
    counterfactual: "Replace the category dashboard with a sequence of commitments; preserve visible controls for actions and undo.",
    crossDomainTransfer: "Borrow the readable handoff markers of a relay race to express household responsibility without gamifying medical urgency.",
    falsificationTest: "Observe whether a new caregiver can find the next task and reverse an accidental completion without explanation.",
    mechanisms: [{
      id: `${id}-handoff`, userBenefit: "Caregivers see who owns the next due task before recording completion.",
      nativePrimitive: "Native SwiftUI ScrollViewReader with accessible anchored task actions.",
      integrationSeam: "Keep CareTimelineView bound to the existing CareTaskStore task identities and mutation methods.",
      stateOwner: "CareTaskStore", navigationOwner: "CareRouteOwner",
      availability: "Use the current deployment target and preserve the UIKit-hosted fallback where SwiftUI APIs are unavailable.",
      fallback: "Expose the same task action and undo as labeled native buttons in a vertically reflowing list.",
      validation: "Exercise duplicate taps, denied ownership, offline retry, VoiceOver actions, RTL order, and AX5 text reflow.",
      sourceEvidenceIds: ["care-source"], requiresNewBackend: false, incompatibleWith: [],
    }],
    feasibility: {
      status: "feasible",
      deploymentCompatibility: "The source deployment target supports the existing scroll and native control primitives.",
      performance: "Use stable task identities and lazy content; avoid geometry updates that trigger remote data work.",
      stateAndConcurrency: "Retain CareTaskStore as the sole writer and reject stale completion callbacks by task identity.",
      accessibilityAndRtl: "Expose labeled actions, logical order, AX5 reflow, and a static Reduce Motion equivalent.",
      rollback: "Keep the existing route and source store seam so the presentation can revert without data migration.",
    },
  };
}

export function inventionConcept(id, index) {
  const signatures = index === 0 ? [
    "Time-ordered commitments follow the next due care event across the household.",
    "The next care commitment anchors a narrow horizon with pet context beside the action.",
    "Existing pet routes open from an anchored task identity and restore the scroll position.",
    "Reveal history after the next due action rather than expanding all household categories.",
    "A visible completion button records ownership and offers inline undo for the same task.",
    "A short causal handoff transition preserves task identity and stops immediately on cancellation.",
    "A failed task retains its owner and retry action while cached commitments stay readable.",
    "Compact screens stack commitments while regular width reveals adjacent household responsibility.",
  ] : [
    "A pet-centered responsibility map groups commitments by caregiver rather than chronological order.",
    "A centered pet dossier grounds a surrounding sequence of clearly named household roles.",
    "A persistent caregiver picker changes local responsibility context without creating new navigation roots.",
    "Selecting a household role reveals only its urgent duties and preserves the shared summary.",
    "Tap a labeled responsibility marker to inspect duties before confirming the next authorized action.",
    "Context changes crossfade locally with a static selected role when reduced motion is enabled.",
    "A disputed completion stays visible with local context and an explicit server-authorized resolution path.",
    "Regular width places responsibilities beside the pet dossier; AX5 becomes an ordered stack of named actions.",
  ];
  return {
    id, name: index === 0 ? "Care horizon" : "Household responsibility map",
    composition: signatures[0], interaction: signatures[4], artDirection: "Use owned care marks and quiet semantic type rather than ornamental status tiles.",
    colorMaterial: "Reserve semantic emphasis for task urgency, ownership, and completion state.",
    structuralSignature: Object.fromEntries(INVENTION_SIGNATURE_FIELDS.map((field, fieldIndex) => [field, signatures[fieldIndex]])),
    antiGenericity: { productSpecificSignals: [{ signal: "Shared caregiver ownership and care-task timing drive the topology.", evidenceIds: ["care-source"] }] },
    invention: inventionDetails(id),
  };
}

export function inventionSelection(concepts) {
  return {
    creativeAuthorId: "care-concept-author", implementationOwnerId: "care-implementation-owner",
    assessmentReviewerId: "independent-care-reviewer", criteriaFrozenBeforeConcepts: true,
    assessments: concepts.map((concept) => ({
      conceptId: concept.id,
      dimensions: Object.fromEntries(INVENTION_ASSESSMENT_DIMENSIONS.map((dimension) => [dimension, {
        status: "pass", evidenceIds: ["care-source"],
        observation: `Fixture judgment for ${dimension}: the care action remains tied to visible responsibility, safe undo, and the existing source owner.`,
      }])),
    })),
    selectedConceptId: concepts[0].id,
    rejectedConcepts: concepts.slice(1).map((concept) => ({ conceptId: concept.id,
      rationale: "The responsibility map is viable but adds role selection before the household can complete its most urgent task." })),
    rationale: "Prefer the care horizon because the next due task and accountable person are immediately visible without a preliminary context choice.",
  };
}

export function inventionPortfolio() {
  const concepts = [inventionConcept("horizon", 0), inventionConcept("responsibility", 1)];
  return {
    request: inventionRequest(), concepts, selection: inventionSelection(concepts),
    explorationLog: [{ round: 1, conceptIds: concepts.map((concept) => concept.id), marginalValue: "low", unresolvedQuestions: [],
      rationale: "The role-centered alternative adds context switching without improving completion safety; further surface variants have diminishing value." }],
  };
}

export function inventionSynthesis() {
  return {
    baseConceptId: "horizon",
    contributions: [{ conceptId: "horizon", mechanismId: "horizon-handoff",
      compatibilityRationale: "The visible handoff remains within the selected care horizon and the existing task and navigation owners." }],
    coherenceReview: { reviewerId: "independent-care-reviewer", status: "pass",
      observation: "The selected mechanisms express one care task model with visible completion, safe undo, and a single source writer." },
  };
}
