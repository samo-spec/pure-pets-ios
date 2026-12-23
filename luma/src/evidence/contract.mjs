import { VERSION } from "../core/identity.mjs";

export const NEXTGEN_V10_IDENTITY = Object.freeze({
  internal: "luma",
  visible: "LUMA",
  version: VERSION,
});

export const NEXTGEN_V8_IDENTITY = NEXTGEN_V10_IDENTITY;

function criterion(id, evidenceKinds) {
  return Object.freeze({ id, evidenceKinds: Object.freeze([...evidenceKinds]), internalPoints: 20 });
}

function dimension(id, label, criteria) {
  return Object.freeze({ id, label, criteria: Object.freeze(criteria) });
}

export const CATEGORY_DIMENSIONS = Object.freeze([
  dimension("creative-product-specificity", "Creative and Product Specificity", [
    criterion("thirteen-field-product-dna", ["product-dna"]),
    criterion("three-materially-divergent-concepts", ["concept-selection"]),
    criterion("hard-threshold-evidence-selection", ["concept-selection"]),
    criterion("signature-and-transplant-test", ["concept-selection", "runtime-state"]),
    criterion("bounded-first-render-critique", ["concept-selection", "studio-handoff"]),
  ]),
  dimension("ui-craft", "UI Craft", [
    criterion("hierarchy-composition-and-rhythm", ["runtime-state"]),
    criterion("typographic-expression-and-scaling", ["runtime-state", "accessibility-runtime"]),
    criterion("semantic-color-and-material-restraint", ["runtime-state"]),
    criterion("iconography-copy-and-component-detail", ["runtime-state", "studio-handoff"]),
    criterion("adaptive-state-polish", ["runtime-state", "rtl-localization-runtime"]),
  ]),
  dimension("ux-seamlessness", "UX and Seamlessness", [
    criterion("dominant-task-clarity", ["behavior-parity", "runtime-state"]),
    criterion("continuity-and-disclosure", ["behavior-parity", "runtime-state"]),
    criterion("reachable-state-coverage", ["behavior-parity", "runtime-state"]),
    criterion("recovery-without-dead-ends", ["recovery"]),
    criterion("repeated-input-safety", ["behavior-parity", "test-run"]),
  ]),
  dimension("native-apple-behavior", "Native SwiftUI, UIKit, and Objective-C Behavior", [
    criterion("navigation-and-presentation", ["native-source", "runtime-state"]),
    criterion("native-control-semantics", ["native-source", "accessibility-runtime"]),
    criterion("gesture-focus-and-scroll", ["runtime-state"]),
    criterion("keyboard-and-restoration", ["runtime-state", "test-run"]),
    criterion("lifecycle-and-single-ownership", ["native-source", "behavior-parity"]),
  ]),
  dimension("motion", "Motion", [
    criterion("causal-state-and-hierarchy-story", ["motion-runtime"]),
    criterion("spatial-temporal-attention-order", ["motion-runtime"]),
    criterion("interruption-and-reversal", ["motion-runtime"]),
    criterion("cancellation-lifecycle-and-feedback", ["motion-runtime"]),
    criterion("reduce-motion-equivalence", ["motion-runtime", "accessibility-runtime"]),
  ]),
  dimension("animation-core-animation", "Animation and Core Animation", [
    criterion("purposeful-bounded-phase-model", ["animation-runtime"]),
    criterion("target-derived-timing-and-velocity", ["animation-runtime"]),
    criterion("stable-animation-owner", ["animation-runtime", "native-source"]),
    criterion("completion-and-cancellation", ["animation-runtime"]),
    criterion("measured-rendering-impact", ["animation-runtime", "performance-profile"]),
  ]),
  dimension("accessibility", "Accessibility", [
    criterion("dynamic-type-through-ax5", ["accessibility-runtime"]),
    criterion("voiceover", ["accessibility-runtime"]),
    criterion("voice-control-and-switch-control", ["accessibility-runtime"]),
    criterion("contrast-non-color-and-targets", ["accessibility-runtime"]),
    criterion("focus-keyboard-and-errors", ["accessibility-runtime", "recovery"]),
  ]),
  dimension("rtl-localization-adaptation", "RTL, Localization, and Adaptation", [
    criterion("supported-language-directions", ["rtl-localization-runtime"]),
    criterion("logical-layout-and-directional-semantics", ["rtl-localization-runtime"]),
    criterion("mixed-script-content", ["rtl-localization-runtime"]),
    criterion("locale-aware-formatting", ["rtl-localization-runtime"]),
    criterion("size-class-orientation-and-device-layout", ["rtl-localization-runtime", "runtime-state"]),
  ]),
  dimension("resilience-performance-engineering", "Resilience, Performance, and Engineering", [
    criterion("complete-reachable-states", ["behavior-parity", "runtime-state"]),
    criterion("stable-domain-identity", ["native-source", "test-run"]),
    criterion("cancellation-and-stale-result-safety", ["native-source", "test-run"]),
    criterion("measured-target-performance", ["performance-profile"]),
    criterion("maintainable-migration-boundary", ["native-source", "behavior-parity"]),
  ]),
  dimension("evidence-integrity-handoff", "Evidence Integrity and Studio Handoff", [
    criterion("artifact-hash-and-byte-binding", ["studio-handoff"]),
    criterion("independent-role-attestation", ["studio-handoff"]),
    criterion("native-proof-coverage", ["xcode-build", "runtime-state", "performance-profile"]),
    criterion("dependency-freshness", ["studio-handoff"]),
    criterion("complete-target-handoff", ["studio-handoff"]),
  ]),
]);

export const CATEGORY_CRITERIA = Object.freeze(
  CATEGORY_DIMENSIONS.flatMap((item) => item.criteria.map((entry) => Object.freeze({
    ...entry,
    dimensionId: item.id,
  }))),
);

export const REQUIRED_EVIDENCE_KINDS = Object.freeze([
  "product-dna",
  "concept-selection",
  "behavior-parity",
  "native-source",
  "xcode-build",
  "test-run",
  "runtime-state",
  "recovery",
  "accessibility-runtime",
  "rtl-localization-runtime",
  "motion-runtime",
  "animation-runtime",
  "performance-profile",
  "studio-handoff",
]);

export const REQUIRED_NATIVE_EVIDENCE_KINDS = Object.freeze([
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

export const EVIDENCE_ROLE_REQUIREMENTS = Object.freeze(
  Object.fromEntries(REQUIRED_EVIDENCE_KINDS.map((kind) => [
    kind,
    Object.freeze(REQUIRED_NATIVE_EVIDENCE_KINDS.includes(kind)
      ? ["implementation", "native-runner", "proof"]
      : ["implementation", "proof"]),
  ])),
);

export const TRUST_ROLES = Object.freeze([
  "implementation",
  "native-runner",
  "proof",
  "benchmark-runner",
  "benchmark-grader",
  "benchmark-proof",
]);

export const REQUIRED_BENCHMARK_PROOF_KINDS = Object.freeze([
  "native-runtime",
  "native-motion",
]);

export const CERTIFIED_NEXTGEN_V8_RESULT = Object.freeze({
  identity: NEXTGEN_V10_IDENTITY.internal,
  visibleIdentity: NEXTGEN_V10_IDENTITY.visible,
  certified: true,
  score: 1000,
  allDimensionsFull: true,
  reviewUnlocked: true,
  targetHashesCurrent: true,
  independentAttestationsValid: true,
});

const CRITERION_COUNT = CATEGORY_CRITERIA.length;
const INTERNAL_TOTAL = CATEGORY_CRITERIA.reduce((sum, item) => sum + item.internalPoints, 0);
if (CATEGORY_DIMENSIONS.length !== 10 || CRITERION_COUNT !== 50 || INTERNAL_TOTAL !== 1000) {
  throw new Error("The LUMA category result contract must remain exactly 10 dimensions, 50 criteria, and 1,000 internal points");
}

export function categoryContractReport() {
  return {
    identity: { ...NEXTGEN_V10_IDENTITY },
    dimensionCount: CATEGORY_DIMENSIONS.length,
    criteriaCount: CRITERION_COUNT,
    internalPoints: INTERNAL_TOTAL,
    visiblePoints: INTERNAL_TOTAL,
    internalCriterionPoints: 20,
    visibleCriterionPoints: 20,
    exactCertificationOnly: true,
    dimensions: CATEGORY_DIMENSIONS.map((item) => ({
      id: item.id,
      label: item.label,
      internalPoints: item.criteria.reduce((sum, entry) => sum + entry.internalPoints, 0),
      visiblePoints: 100,
      criteria: item.criteria.map((entry) => ({ ...entry, evidenceKinds: [...entry.evidenceKinds] })),
    })),
    requiredEvidenceKinds: [...REQUIRED_EVIDENCE_KINDS],
    requiredNativeEvidenceKinds: [...REQUIRED_NATIVE_EVIDENCE_KINDS],
  };
}
