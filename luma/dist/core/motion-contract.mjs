import {
  hasSubstantiveText,
  hasText,
  isRecord,
  isSha256,
  semanticTokens,
} from "../evidence/primitives.mjs";
import { validateSourceEvidenceRecords } from "./source-evidence.mjs";

export const MOTION_CONTRACT_SCHEMA_VERSION = "8.0";
export const MOTION_CONTRACT_CLASSIFICATION = "STRUCTURAL_MOTION_POLICY";

export const MOTION_CONTRACT_MODES = Object.freeze([
  "implement",
  "redesign",
  "refactor",
  "review",
  "animate",
  "audit",
  "spec",
]);

export const MOTION_REQUIRED_MODES = Object.freeze(["animate"]);

export const MOTION_DECISIONS = Object.freeze([
  "none",
  "delete",
  "reduce",
  "feedback",
  "transition",
  "direct-manipulation",
  "ambient",
]);

export const MOTION_TRIGGER_MODALITIES = Object.freeze([
  "none",
  "touch",
  "gesture",
  "pointer",
  "keyboard",
  "accessibility-action",
  "system",
  "data",
  "lifecycle",
  "programmatic",
]);

export const MOTION_FREQUENCIES = Object.freeze([
  "not-applicable",
  "rare",
  "occasional",
  "frequent",
  "high-frequency",
]);

export const MOTION_PURPOSES = Object.freeze([
  "none",
  "feedback",
  "state-change",
  "spatial-continuity",
  "hierarchy",
  "causality",
  "direct-manipulation",
  "progress",
  "attention-guidance",
  "ambient-status",
  "brand-expression",
]);

export const MOTION_ATTENTION_COSTS = Object.freeze(["none", "low", "medium", "high"]);

export const ANIMATION_MECHANISMS = Object.freeze([
  "none",
  "system-native",
  "swiftui-value-animation",
  "swiftui-with-animation",
  "swiftui-transaction",
  "swiftui-transition",
  "swiftui-content-transition",
  "swiftui-navigation-transition",
  "swiftui-matched-geometry",
  "swiftui-phase-animator",
  "swiftui-keyframe-animator",
  "swiftui-symbol-effect",
  "swiftui-scroll-transition",
  "swiftui-timeline",
  "uikit-block-animation",
  "uikit-property-animator",
  "uikit-view-controller-transition",
  "core-animation-basic",
  "core-animation-keyframe",
  "core-animation-group",
  "core-animation-spring",
  "core-animation-transition",
  "display-link",
  "other-verified",
]);

export const MOTION_INTENT_TAXONOMY = Object.freeze({
  owns: Object.freeze([
    "whether motion should exist",
    "trigger and observed frequency",
    "user benefit and causal purpose",
    "attention cost and spatial meaning",
  ]),
  excludes: Object.freeze([
    "duration",
    "curve",
    "spring parameters",
    "rendering mechanism",
    "animated properties",
  ]),
});

export const ANIMATION_MECHANICS_TAXONOMY = Object.freeze({
  owns: Object.freeze([
    "native mechanism",
    "explicit value and property scope",
    "timing, easing, and spring hypotheses",
    "stable identity",
    "looping, lifecycle, and rendering cost",
  ]),
  excludes: Object.freeze([
    "product purpose",
    "user benefit",
    "attention priority",
    "decision to animate",
  ]),
});

export const MOTION_PHASE_LIMITS = Object.freeze({
  none: Object.freeze({ minimum: 0, maximum: 0 }),
  delete: Object.freeze({ minimum: 0, maximum: 0 }),
  reduce: Object.freeze({ minimum: 1, maximum: 6 }),
  feedback: Object.freeze({ minimum: 1, maximum: 6 }),
  transition: Object.freeze({ minimum: 1, maximum: 6 }),
  "direct-manipulation": Object.freeze({ minimum: 1, maximum: 6 }),
  ambient: Object.freeze({ minimum: 1, maximum: 6 }),
});

/**
 * Default duration ceilings, in milliseconds.
 *
 * These are the fallback when a target declares no motion language of its own.
 * The studio guidance is explicit that sample values are hypotheses rather than
 * universal tokens, so a contract may supply `motionLanguage` with its own
 * source-backed ceilings; they are clamped to `MOTION_DURATION_HARD_CEILING_MS`
 * so a target cannot license an arbitrarily slow interface.
 */
export const MOTION_DURATION_LIMITS_MS = Object.freeze({
  reduce: 300,
  feedback: 300,
  transition: 600,
  "direct-manipulation": 500,
  "ambient-brand-expression": 1_200,
  "ambient-status": 10_000,
});

export const MOTION_DURATION_HARD_CEILING_MS = 10_000;
export const HIGH_FREQUENCY_DURATION_CEILING_MS = 200;
export const MOTION_LANGUAGE_KEYS = Object.freeze([
  "sourceEvidenceId",
  "rationale",
  "durationLimitsMs",
  "highFrequencyLimitMs",
]);

const TOP_LEVEL_KEYS = Object.freeze([
  "schemaVersion",
  "mode",
  "decision",
  "trigger",
  "intent",
  "phases",
  "ownership",
  "interaction",
  "lifecycle",
  "accessibility",
  "mechanics",
  "sourceEvidence",
]);
const TRIGGER_KEYS = Object.freeze(["event", "modality", "frequency", "estimatedUsesPerDay", "userInitiated"]);
const INTENT_KEYS = Object.freeze(["purpose", "userBenefit", "causalStory", "attentionCost", "attentionCostRationale", "spatial", "decorative"]);
const PHASE_KEYS = Object.freeze(["id", "intent", "owner", "startCondition", "completionCondition", "interactive", "properties"]);
const OWNERSHIP_KEYS = Object.freeze(["stateOwner", "animationOwner", "singleOwner"]);
const INTERACTION_KEYS = Object.freeze([
  "interruptible",
  "interruptionBehavior",
  "reversible",
  "reversalBehavior",
  "cancellationBehavior",
  "completionState",
  "interactionDuringMotion",
]);
const LIFECYCLE_KEYS = Object.freeze(["startsWhen", "stopsWhen", "stopsOnDisappear", "stopsOnBackground", "staticAlternative"]);
const ACCESSIBILITY_KEYS = Object.freeze(["reduceMotionStrategy", "equivalentMeaning", "liveChangeHandling", "haptics", "audio"]);
const CUE_KEYS = Object.freeze(["used", "purpose", "meaningIndependent", "fallback"]);
const MECHANICS_KEYS = Object.freeze([
  "mechanism",
  "valueScope",
  "broadImplicitAnimation",
  "loop",
  "timingHypothesis",
  "easingHypothesis",
  "springHypothesis",
  "identityHypothesis",
  "performanceHypothesis",
]);
const TIMING_KEYS = Object.freeze(["kind", "durationMs", "rationale"]);
const EASING_KEYS = Object.freeze(["family", "parameters", "rationale"]);
const SPRING_KEYS = Object.freeze(["used", "parameters", "rationale"]);
const SPRING_PARAMETER_KEYS = Object.freeze(["response", "dampingFraction", "blendDuration", "initialVelocity"]);
const IDENTITY_KEYS = Object.freeze(["stable", "key", "rationale"]);
const PERFORMANCE_KEYS = Object.freeze([
  "animatedProperties",
  "continuousWork",
  "lifecycleBound",
  "expectedFrameBudget",
  "measurementPlan",
  "expensiveEffects",
]);
const SOURCE_EVIDENCE_KEYS = Object.freeze(["id", "locator", "sha256", "observation"]);

const TIMING_KINDS = new Set(["none", "duration", "spring", "interactive", "system"]);
const EASING_FAMILIES = new Set(["none", "system", "linear", "ease-out", "ease-in-out", "cubic-bezier", "spring", "interactive"]);
const REDUCE_MOTION_STRATEGIES = new Set(["not-applicable", "static", "cross-fade", "reduced-distance", "system"]);
const LOOP_KINDS = new Set(["none", "finite", "infinite"]);
const CONCRETE_DECISIONS = new Set(MOTION_DECISIONS.slice(2));
const NON_MOTION_DECISIONS = new Set(["none", "delete"]);
const SPATIAL_PROPERTY = /(?:position|offset|transform|translation|scale|rotation|frame|bounds|center|path|geometry|move)/iu;
const NON_OWNER = /^(?:none|n\/?a|unknown|unowned|tbd|todo)$/iu;
const PLACEHOLDER_TEXT = /^(?:x+|n\/?a|na|none|unknown|unowned|tbd|todo|placeholder|test|dummy|sample|lorem(?: ipsum)?|generic(?: prose)?)\.?$/iu;
const FREQUENCY_RANGES = Object.freeze({
  "not-applicable": Object.freeze([0, 0]),
  rare: Object.freeze([0, 1]),
  occasional: Object.freeze([2, 9]),
  frequent: Object.freeze([10, 99]),
  "high-frequency": Object.freeze([100, 1_000_000]),
});
const PURPOSES_BY_DECISION = Object.freeze({
  none: new Set(["none"]),
  delete: new Set(["none"]),
  reduce: new Set(MOTION_PURPOSES.filter((purpose) => purpose !== "none")),
  feedback: new Set(["feedback", "state-change", "causality"]),
  transition: new Set(["state-change", "spatial-continuity", "hierarchy", "causality", "attention-guidance"]),
  "direct-manipulation": new Set(["direct-manipulation", "spatial-continuity"]),
  ambient: new Set(["progress", "ambient-status", "brand-expression"]),
});

function result(state, extra = {}) {
  const valid = state.findings.length === 0;
  const sourceEvidenceBound = state.canonicalSourceEvidenceProvided === true
    && state.canonicalSourceEvidenceValid === true
    && state.motionSourceEvidenceCount > 0
    && state.motionSourceEvidenceMatched === state.motionSourceEvidenceCount;
  return {
    valid,
    status: valid ? (extra.notRequired ? "NOT_REQUIRED" : "VALID_MOTION_CONTRACT") : "BLOCKED/UNVERIFIED",
    classification: MOTION_CONTRACT_CLASSIFICATION,
    mode: state.mode,
    decision: state.decision,
    executableMotion: CONCRETE_DECISIONS.has(state.decision),
    notRequired: extra.notRequired === true,
    sourceEvidenceBound,
    sourceEvidenceBinding: sourceEvidenceBound
      ? "CANONICAL_SOURCE_EVIDENCE_MATCHED"
      : state.canonicalSourceEvidenceProvided
        ? "CANONICAL_SOURCE_EVIDENCE_MISMATCH"
        : "DECLARED_SOURCE_EVIDENCE_UNRESOLVED",
    requiresCanonicalSourceEvidence: !sourceEvidenceBound,
    taxonomy: {
      motionIntent: MOTION_INTENT_TAXONOMY,
      animationMechanics: ANIMATION_MECHANICS_TAXONOMY,
    },
    durationLimitsMs: declaredDurationLimits(state),
    durationLimitsSource: state.motionLanguage ? "TARGET_DECLARED_MOTION_LANGUAGE" : "PACKAGE_DEFAULT_HYPOTHESIS",
    findings: state.findings,
    findingIds: [...new Set(state.findings.map((finding) => finding.id))],
    errors: state.findings.map((finding) => `${finding.path}: ${finding.message}`),
    proofBoundary: "STRUCTURAL_POLICY_ONLY_NOT_RUNTIME_MOTION_OR_PERFORMANCE_PROOF",
  };
}

function add(state, id, severity, path, message) {
  const key = `${id}:${path}`;
  if (state.keys.has(key)) return;
  state.keys.add(key);
  state.findings.push({ id, severity, path, message });
}

function exactKeys(state, value, expected, path) {
  if (!isRecord(value)) {
    add(state, "invalid-object", "critical", path, "must be an object");
    return false;
  }
  const actual = Object.keys(value);
  const missing = expected.filter((key) => !Object.hasOwn(value, key));
  const unknown = actual.filter((key) => !expected.includes(key));
  if (missing.length) add(state, "missing-required-field", "critical", path, `is missing: ${missing.join(", ")}`);
  if (unknown.length) add(state, "unknown-contract-field", "high", path, `contains unsupported fields: ${unknown.join(", ")}`);
  return missing.length === 0 && unknown.length === 0;
}

function meaningfulText(value, maximum = 4096) {
  return hasText(value, maximum)
    && value.length >= 3
    && !PLACEHOLDER_TEXT.test(value)
    && semanticTokens(value).length >= 1;
}

function meaningfulField(state, value, path, maximum = 4096) {
  if (!meaningfulText(value, maximum)) {
    add(state, "non-meaningful-text", "critical", path, "must be meaningful bounded text, not filler or a placeholder");
  }
}

function substantiveField(state, value, path, maximum = 4096) {
  if (!hasSubstantiveText(value, { maximumLength: maximum })) {
    add(state, "non-substantive-text", "critical", path, "must contain substantive, non-placeholder reasoning");
  }
}

function ownerField(state, value, path) {
  if (!meaningfulText(value, 512) || NON_OWNER.test(value.trim())) {
    add(state, "invalid-motion-owner", "critical", path, "must name a concrete motion or state owner, not filler");
  }
}

function booleanField(state, value, path) {
  if (typeof value !== "boolean") add(state, "invalid-boolean", "critical", path, "must be boolean");
}

function enumField(state, value, allowed, path) {
  if (!allowed.includes(value)) add(state, "invalid-enum", "critical", path, `must be one of: ${allowed.join(", ")}`);
}

function textArray(state, value, path, { minimum = 0, maximum = 32 } = {}) {
  if (!Array.isArray(value)) {
    add(state, "invalid-array", "critical", path, "must be an array");
    return [];
  }
  if (value.length < minimum || value.length > maximum) {
    add(state, "invalid-array-size", "critical", path, `must contain ${minimum}..${maximum} entries`);
  }
  value.forEach((entry, index) => meaningfulField(state, entry, `${path}[${index}]`, 256));
  return value;
}

function concreteOwner(value) {
  return meaningfulText(value, 512) && !NON_OWNER.test(value.trim());
}

function validateTrigger(state, trigger) {
  if (!exactKeys(state, trigger, TRIGGER_KEYS, "trigger")) return;
  substantiveField(state, trigger.event, "trigger.event", 1024);
  enumField(state, trigger.modality, MOTION_TRIGGER_MODALITIES, "trigger.modality");
  enumField(state, trigger.frequency, MOTION_FREQUENCIES, "trigger.frequency");
  booleanField(state, trigger.userInitiated, "trigger.userInitiated");
  if (!Number.isInteger(trigger.estimatedUsesPerDay) || trigger.estimatedUsesPerDay < 0 || trigger.estimatedUsesPerDay > 1_000_000) {
    add(state, "invalid-frequency-estimate", "critical", "trigger.estimatedUsesPerDay", "must be an integer from 0 through 1000000");
  } else if (Object.hasOwn(FREQUENCY_RANGES, trigger.frequency)) {
    const [minimum, maximum] = FREQUENCY_RANGES[trigger.frequency];
    if (trigger.estimatedUsesPerDay < minimum || trigger.estimatedUsesPerDay > maximum) {
      add(state, "frequency-bucket-mismatch", "high", "trigger.frequency", "does not match estimatedUsesPerDay");
    }
  }
  if (state.decision === "direct-manipulation") {
    if (!["touch", "gesture", "pointer", "accessibility-action"].includes(trigger.modality) || trigger.userInitiated !== true) {
      add(state, "direct-manipulation-trigger-invalid", "critical", "trigger", "direct manipulation requires a user-initiated touch, gesture, pointer, or accessibility action");
    }
  }
  if (state.decision === "ambient" && trigger.modality === "keyboard") {
    add(state, "ambient-keyboard-trigger-invalid", "critical", "trigger.modality", "ambient motion cannot be initiated by a keyboard command");
  }
}

function validateIntent(state, intent) {
  if (!exactKeys(state, intent, INTENT_KEYS, "intent")) return;
  enumField(state, intent.purpose, MOTION_PURPOSES, "intent.purpose");
  substantiveField(state, intent.userBenefit, "intent.userBenefit");
  substantiveField(state, intent.causalStory, "intent.causalStory");
  enumField(state, intent.attentionCost, MOTION_ATTENTION_COSTS, "intent.attentionCost");
  substantiveField(state, intent.attentionCostRationale, "intent.attentionCostRationale");
  booleanField(state, intent.spatial, "intent.spatial");
  booleanField(state, intent.decorative, "intent.decorative");

  const allowedPurposes = PURPOSES_BY_DECISION[state.decision];
  if (allowedPurposes && !allowedPurposes.has(intent.purpose)) {
    add(state, "decision-purpose-mismatch", "critical", "intent.purpose", `is incompatible with decision ${state.decision}`);
  }
  if (NON_MOTION_DECISIONS.has(state.decision) && intent.attentionCost !== "none") {
    add(state, "non-motion-attention-cost", "high", "intent.attentionCost", "none/delete decisions must have no motion attention cost");
  }
  if (intent.attentionCost === "high" && !["rare", "not-applicable"].includes(state.trigger?.frequency)) {
    add(state, "attention-cost-too-high-for-frequency", "critical", "intent.attentionCost", "high-attention motion is allowed only for rare use");
  }
}

function validatePhases(state, phases) {
  if (!Array.isArray(phases)) {
    add(state, "invalid-array", "critical", "phases", "must be an array");
    return [];
  }
  const limits = MOTION_PHASE_LIMITS[state.decision];
  if (limits && (phases.length < limits.minimum || phases.length > limits.maximum)) {
    add(state, "decision-phase-count", "critical", "phases", `${state.decision} requires ${limits.minimum}..${limits.maximum} phases`);
  }
  const ids = new Set();
  phases.forEach((phase, index) => {
    const path = `phases[${index}]`;
    if (!exactKeys(state, phase, PHASE_KEYS, path)) return;
    meaningfulField(state, phase.id, `${path}.id`, 256);
    if (hasText(phase.id, 256)) {
      if (ids.has(phase.id)) add(state, "duplicate-phase-id", "critical", `${path}.id`, "must be unique");
      ids.add(phase.id);
    }
    substantiveField(state, phase.intent, `${path}.intent`, 2048);
    ownerField(state, phase.owner, `${path}.owner`);
    substantiveField(state, phase.startCondition, `${path}.startCondition`, 2048);
    substantiveField(state, phase.completionCondition, `${path}.completionCondition`, 2048);
    booleanField(state, phase.interactive, `${path}.interactive`);
    textArray(state, phase.properties, `${path}.properties`, { minimum: 1, maximum: 16 });
    if (hasText(state.contract?.ownership?.animationOwner, 512) && phase.owner !== state.contract.ownership.animationOwner) {
      add(state, "competing-motion-owner", "critical", `${path}.owner`, "must match ownership.animationOwner");
    }
    if (state.decision === "direct-manipulation" && phase.interactive !== true) {
      add(state, "direct-manipulation-phase-not-interactive", "critical", `${path}.interactive`, "every direct-manipulation phase must remain interactive");
    }
  });
  return phases;
}

function validateOwnership(state, ownership) {
  if (!exactKeys(state, ownership, OWNERSHIP_KEYS, "ownership")) return;
  ownerField(state, ownership.stateOwner, "ownership.stateOwner");
  ownerField(state, ownership.animationOwner, "ownership.animationOwner");
  booleanField(state, ownership.singleOwner, "ownership.singleOwner");
  if (CONCRETE_DECISIONS.has(state.decision)) {
    if (!concreteOwner(ownership.stateOwner) || !concreteOwner(ownership.animationOwner)) {
      add(state, "unowned-motion", "critical", "ownership", "executable motion requires concrete state and animation owners");
    }
    if (ownership.singleOwner !== true) {
      add(state, "competing-motion-owner", "critical", "ownership.singleOwner", "executable motion must have one animation owner");
    }
  }
}

function validateInteraction(state, interaction) {
  if (!exactKeys(state, interaction, INTERACTION_KEYS, "interaction")) return;
  booleanField(state, interaction.interruptible, "interaction.interruptible");
  booleanField(state, interaction.reversible, "interaction.reversible");
  for (const field of ["interruptionBehavior", "reversalBehavior", "cancellationBehavior", "completionState", "interactionDuringMotion"]) {
    substantiveField(state, interaction[field], `interaction.${field}`);
  }
  if (state.decision === "direct-manipulation") {
    if (interaction.interruptible !== true) {
      add(state, "direct-manipulation-not-interruptible", "critical", "interaction.interruptible", "direct manipulation must retarget or stop from its current state");
    }
    if (interaction.reversible !== true) {
      add(state, "direct-manipulation-not-reversible", "critical", "interaction.reversible", "direct manipulation must reverse continuously with user input");
    }
  }
  if (CONCRETE_DECISIONS.has(state.decision)
    && ["frequent", "high-frequency"].includes(state.trigger?.frequency)
    && interaction.interruptible !== true) {
    add(state, "frequent-motion-not-interruptible", "critical", "interaction.interruptible", "frequently triggered motion must be interruptible");
  }
}

function validateLifecycle(state, lifecycle) {
  if (!exactKeys(state, lifecycle, LIFECYCLE_KEYS, "lifecycle")) return;
  for (const field of ["startsWhen", "stopsWhen", "staticAlternative"]) substantiveField(state, lifecycle[field], `lifecycle.${field}`);
  booleanField(state, lifecycle.stopsOnDisappear, "lifecycle.stopsOnDisappear");
  booleanField(state, lifecycle.stopsOnBackground, "lifecycle.stopsOnBackground");
  if (CONCRETE_DECISIONS.has(state.decision)
    && (lifecycle.stopsOnDisappear !== true || lifecycle.stopsOnBackground !== true)) {
    add(state, "lifecycle-stop-missing", "critical", "lifecycle", "executable motion must stop on disappearance and backgrounding");
  }
}

function validateCue(state, cue, path) {
  if (!exactKeys(state, cue, CUE_KEYS, path)) return;
  booleanField(state, cue.used, `${path}.used`);
  substantiveField(state, cue.purpose, `${path}.purpose`, 2048);
  booleanField(state, cue.meaningIndependent, `${path}.meaningIndependent`);
  substantiveField(state, cue.fallback, `${path}.fallback`, 2048);
  if (cue.used === true && cue.meaningIndependent !== true) {
    add(state, "exclusive-sensory-cue", "critical", `${path}.meaningIndependent`, `${path} cannot carry meaning unavailable through the visual and accessibility state`);
  }
}

function validateAccessibility(state, accessibility) {
  if (!exactKeys(state, accessibility, ACCESSIBILITY_KEYS, "accessibility")) return;
  enumField(state, accessibility.reduceMotionStrategy, [...REDUCE_MOTION_STRATEGIES], "accessibility.reduceMotionStrategy");
  substantiveField(state, accessibility.equivalentMeaning, "accessibility.equivalentMeaning");
  substantiveField(state, accessibility.liveChangeHandling, "accessibility.liveChangeHandling");
  validateCue(state, accessibility.haptics, "accessibility.haptics");
  validateCue(state, accessibility.audio, "accessibility.audio");
  if (CONCRETE_DECISIONS.has(state.decision) && accessibility.reduceMotionStrategy === "not-applicable") {
    add(state, "reduce-motion-missing", "critical", "accessibility.reduceMotionStrategy", "executable motion requires an equivalent Reduce Motion strategy");
  }
  if (NON_MOTION_DECISIONS.has(state.decision)
    && !["not-applicable", "static"].includes(accessibility.reduceMotionStrategy)) {
    add(state, "non-motion-has-reduced-motion-animation", "critical", "accessibility.reduceMotionStrategy", "none/delete decisions cannot hide cross-fade, reduced-distance, or system animation in the Reduce Motion path");
  }
}

function declaredDurationLimits(state) {
  const declared = state.motionLanguage?.durationLimitsMs;
  if (!isRecord(declared)) return MOTION_DURATION_LIMITS_MS;
  const merged = { ...MOTION_DURATION_LIMITS_MS };
  for (const [key, value] of Object.entries(declared)) {
    if (!Object.hasOwn(MOTION_DURATION_LIMITS_MS, key)) continue;
    if (!Number.isFinite(value) || value <= 0) continue;
    merged[key] = Math.min(value, MOTION_DURATION_HARD_CEILING_MS);
  }
  return merged;
}

function maximumDurationMs(state) {
  const limits = declaredDurationLimits(state);
  if (state.decision === "ambient") {
    return state.contract?.intent?.purpose === "brand-expression"
      ? limits["ambient-brand-expression"]
      : limits["ambient-status"];
  }
  const base = limits[state.decision] ?? limits.feedback;
  if (["frequent", "high-frequency"].includes(state.contract?.trigger?.frequency)) {
    const highFrequencyCeiling = Number.isFinite(state.motionLanguage?.highFrequencyLimitMs)
      && state.motionLanguage.highFrequencyLimitMs > 0
      ? Math.min(state.motionLanguage.highFrequencyLimitMs, MOTION_DURATION_HARD_CEILING_MS)
      : HIGH_FREQUENCY_DURATION_CEILING_MS;
    return Math.min(base, highFrequencyCeiling);
  }
  return base;
}

/**
 * A target may override the default duration ceilings, but only with a rationale
 * bound to one of its own canonical source-evidence records. An override without
 * that binding is rejected rather than silently applied.
 */
function configureMotionLanguage(state, motionLanguage) {
  if (motionLanguage === undefined) return;
  if (!isRecord(motionLanguage)) {
    add(state, "invalid-motion-language", "critical", "options.motionLanguage", "must be an object when supplied");
    return;
  }
  const unknown = Object.keys(motionLanguage).filter((key) => !MOTION_LANGUAGE_KEYS.includes(key));
  if (unknown.length) {
    add(state, "invalid-motion-language", "critical", "options.motionLanguage", `contains unsupported fields: ${unknown.join(", ")}`);
    return;
  }
  if (!hasSubstantiveText(motionLanguage.rationale, { maximumLength: 2048 })) {
    add(state, "motion-language-rationale-missing", "critical", "options.motionLanguage.rationale",
      "must substantively justify the target's own motion ceilings");
    return;
  }
  if (!state.canonicalSourceEvidenceValid || !state.canonicalSourceById.has(motionLanguage.sourceEvidenceId)) {
    add(state, "motion-language-unbound", "critical", "options.motionLanguage.sourceEvidenceId",
      "must reference a canonical source-evidence record proving the target defines this motion language");
    return;
  }
  const limits = motionLanguage.durationLimitsMs;
  if (limits !== undefined && !isRecord(limits)) {
    add(state, "invalid-motion-language", "critical", "options.motionLanguage.durationLimitsMs", "must be an object when supplied");
    return;
  }
  for (const [key, value] of Object.entries(isRecord(limits) ? limits : {})) {
    if (!Object.hasOwn(MOTION_DURATION_LIMITS_MS, key)) {
      add(state, "invalid-motion-language", "critical", `options.motionLanguage.durationLimitsMs.${key}`,
        `is not a recognized motion duration class: ${Object.keys(MOTION_DURATION_LIMITS_MS).join(", ")}`);
      continue;
    }
    if (!Number.isFinite(value) || value <= 0 || value > MOTION_DURATION_HARD_CEILING_MS) {
      add(state, "invalid-motion-language", "critical", `options.motionLanguage.durationLimitsMs.${key}`,
        `must be a positive duration no greater than ${MOTION_DURATION_HARD_CEILING_MS} ms`);
    }
  }
  if (motionLanguage.highFrequencyLimitMs !== undefined
    && (!Number.isFinite(motionLanguage.highFrequencyLimitMs)
      || motionLanguage.highFrequencyLimitMs <= 0
      || motionLanguage.highFrequencyLimitMs > MOTION_DURATION_HARD_CEILING_MS)) {
    add(state, "invalid-motion-language", "critical", "options.motionLanguage.highFrequencyLimitMs",
      `must be a positive duration no greater than ${MOTION_DURATION_HARD_CEILING_MS} ms`);
    return;
  }
  state.motionLanguage = motionLanguage;
}

function validateTiming(state, value) {
  if (!exactKeys(state, value, TIMING_KEYS, "mechanics.timingHypothesis")) return;
  enumField(state, value.kind, [...TIMING_KINDS], "mechanics.timingHypothesis.kind");
  substantiveField(state, value.rationale, "mechanics.timingHypothesis.rationale");
  if (value.kind === "duration") {
    if (!Number.isFinite(value.durationMs) || value.durationMs <= 0 || value.durationMs > 10_000) {
      add(state, "invalid-duration-hypothesis", "critical", "mechanics.timingHypothesis.durationMs", "duration timing requires a finite value greater than 0 and no more than 10000 ms");
    } else if (CONCRETE_DECISIONS.has(state.decision) && value.durationMs > maximumDurationMs(state)) {
      add(state, "implausible-interface-duration", "critical", "mechanics.timingHypothesis.durationMs", `exceeds the ${maximumDurationMs(state)} ms cap for ${state.decision}/${state.contract?.intent?.purpose ?? "unknown"} motion at ${state.contract?.trigger?.frequency ?? "unknown"} frequency`);
    }
  } else if (value.durationMs !== null) {
    add(state, "unexpected-duration-hypothesis", "high", "mechanics.timingHypothesis.durationMs", "must be null unless timing kind is duration");
  }
  if (CONCRETE_DECISIONS.has(state.decision) && value.kind === "none") {
    add(state, "timing-hypothesis-missing", "critical", "mechanics.timingHypothesis.kind", "executable motion requires a timing hypothesis");
  }
}

function parseCubicBezier(value) {
  if (!hasText(value, 1024)) return null;
  const match = /^cubic-bezier\s*\(\s*(-?(?:\d+(?:\.\d*)?|\.\d+))\s*,\s*(-?(?:\d+(?:\.\d*)?|\.\d+))\s*,\s*(-?(?:\d+(?:\.\d*)?|\.\d+))\s*,\s*(-?(?:\d+(?:\.\d*)?|\.\d+))\s*\)$/iu.exec(value);
  if (!match) return null;
  const [x1, y1, x2, y2] = match.slice(1).map(Number);
  if (![x1, y1, x2, y2].every(Number.isFinite)
    || x1 < 0 || x1 > 1 || x2 < 0 || x2 > 1
    || y1 < -10 || y1 > 10 || y2 < -10 || y2 > 10) return null;
  return [x1, y1, x2, y2];
}

function cubicCoordinate(t, first, second) {
  const inverse = 1 - t;
  return (3 * inverse * inverse * t * first) + (3 * inverse * t * t * second) + (t * t * t);
}

function cubicYAtX(x, curve) {
  const [x1, y1, x2, y2] = curve;
  let lower = 0;
  let upper = 1;
  for (let iteration = 0; iteration < 28; iteration += 1) {
    const midpoint = (lower + upper) / 2;
    if (cubicCoordinate(midpoint, x1, x2) < x) lower = midpoint;
    else upper = midpoint;
  }
  return cubicCoordinate((lower + upper) / 2, y1, y2);
}

function validateEasing(state, value) {
  if (!exactKeys(state, value, EASING_KEYS, "mechanics.easingHypothesis")) return;
  enumField(state, value.family, [...EASING_FAMILIES], "mechanics.easingHypothesis.family");
  meaningfulField(state, value.parameters, "mechanics.easingHypothesis.parameters", 1024);
  substantiveField(state, value.rationale, "mechanics.easingHypothesis.rationale");
  if (CONCRETE_DECISIONS.has(state.decision) && value.family === "none") {
    add(state, "easing-hypothesis-missing", "critical", "mechanics.easingHypothesis.family", "executable motion requires an easing or interactive interpolation hypothesis");
  }
  if (value.family === "linear" && !["progress", "ambient-status"].includes(state.contract?.intent?.purpose)) {
    add(state, "linear-spatial-ui-motion", "high", "mechanics.easingHypothesis.family", "linear interpolation is reserved for constant progress or ambient status motion");
  }
  if (value.family === "cubic-bezier") {
    const curve = parseCubicBezier(value.parameters);
    if (!curve) {
      add(state, "invalid-cubic-bezier", "critical", "mechanics.easingHypothesis.parameters", "must be a parseable cubic-bezier(x1, y1, x2, y2) with bounded control points");
    } else if (cubicYAtX(0.5, curve) < 0.4 && cubicYAtX(0.8, curve) < 0.8) {
      add(state, "ease-in-cubic-bezier", "critical", "mechanics.easingHypothesis.parameters", "encodes an ease-in response that delays visible interface feedback");
    }
  }
}

function validateSpring(state, value) {
  if (!exactKeys(state, value, SPRING_KEYS, "mechanics.springHypothesis")) return;
  booleanField(state, value.used, "mechanics.springHypothesis.used");
  substantiveField(state, value.rationale, "mechanics.springHypothesis.rationale");
  const springSelected = state.contract?.mechanics?.timingHypothesis?.kind === "spring"
    || state.contract?.mechanics?.easingHypothesis?.family === "spring";
  if (value.used === false) {
    if (value.parameters !== null) add(state, "unexpected-spring-parameters", "high", "mechanics.springHypothesis.parameters", "must be null when no spring is used");
    if (springSelected) add(state, "spring-hypothesis-required", "critical", "mechanics.springHypothesis.used", "must be true when timing or easing selects spring mechanics");
    return;
  }
  if (!exactKeys(state, value.parameters, SPRING_PARAMETER_KEYS, "mechanics.springHypothesis.parameters")) return;
  const ranges = {
    response: [0.01, 10],
    dampingFraction: [0.01, 1],
    blendDuration: [0, 10],
    initialVelocity: [-100, 100],
  };
  for (const [field, [minimum, maximum]] of Object.entries(ranges)) {
    const candidate = value.parameters[field];
    if (!Number.isFinite(candidate) || candidate < minimum || candidate > maximum) {
      add(state, "invalid-spring-hypothesis", "critical", `mechanics.springHypothesis.parameters.${field}`, `must be finite within ${minimum}..${maximum}`);
    }
  }
  if (state.contract?.mechanics?.timingHypothesis?.kind !== "spring"
    && state.contract?.mechanics?.easingHypothesis?.family !== "spring") {
    add(state, "unused-spring-hypothesis", "high", "mechanics.springHypothesis", "spring parameters are present but timing/easing does not select a spring");
  }
}

function validateIdentity(state, value, spatialFromProperties) {
  if (!exactKeys(state, value, IDENTITY_KEYS, "mechanics.identityHypothesis")) return;
  booleanField(state, value.stable, "mechanics.identityHypothesis.stable");
  meaningfulField(state, value.key, "mechanics.identityHypothesis.key", 1024);
  substantiveField(state, value.rationale, "mechanics.identityHypothesis.rationale");
  const identitySensitive = spatialFromProperties
    || ["swiftui-matched-geometry", "swiftui-transition", "swiftui-navigation-transition", "uikit-view-controller-transition", "swiftui-keyframe-animator", "core-animation-transition"].includes(state.contract?.mechanics?.mechanism);
  if (CONCRETE_DECISIONS.has(state.decision) && identitySensitive && value.stable !== true) {
    add(state, "stable-identity-missing", "critical", "mechanics.identityHypothesis.stable", "spatial or identity-sensitive motion requires stable product identity");
  }
}

function validatePerformance(state, value) {
  if (!exactKeys(state, value, PERFORMANCE_KEYS, "mechanics.performanceHypothesis")) return [];
  const properties = textArray(state, value.animatedProperties, "mechanics.performanceHypothesis.animatedProperties", {
    minimum: CONCRETE_DECISIONS.has(state.decision) ? 1 : 0,
    maximum: 32,
  });
  booleanField(state, value.continuousWork, "mechanics.performanceHypothesis.continuousWork");
  booleanField(state, value.lifecycleBound, "mechanics.performanceHypothesis.lifecycleBound");
  substantiveField(state, value.expectedFrameBudget, "mechanics.performanceHypothesis.expectedFrameBudget", 2048);
  substantiveField(state, value.measurementPlan, "mechanics.performanceHypothesis.measurementPlan", 4096);
  textArray(state, value.expensiveEffects, "mechanics.performanceHypothesis.expensiveEffects", { minimum: 0, maximum: 16 });
  if (CONCRETE_DECISIONS.has(state.decision) && value.lifecycleBound !== true) {
    add(state, "performance-lifecycle-unbound", "critical", "mechanics.performanceHypothesis.lifecycleBound", "rendering work must be bound to the visible lifecycle");
  }
  return properties;
}

function validateMechanics(state, mechanics, phases) {
  if (!exactKeys(state, mechanics, MECHANICS_KEYS, "mechanics")) return;
  enumField(state, mechanics.mechanism, ANIMATION_MECHANISMS, "mechanics.mechanism");
  textArray(state, mechanics.valueScope, "mechanics.valueScope", {
    minimum: CONCRETE_DECISIONS.has(state.decision) ? 1 : 0,
    maximum: 32,
  });
  booleanField(state, mechanics.broadImplicitAnimation, "mechanics.broadImplicitAnimation");
  enumField(state, mechanics.loop, [...LOOP_KINDS], "mechanics.loop");
  if (CONCRETE_DECISIONS.has(state.decision) && mechanics.mechanism === "none") {
    add(state, "animation-mechanism-missing", "critical", "mechanics.mechanism", "executable motion requires a named native mechanism");
  }
  if (NON_MOTION_DECISIONS.has(state.decision) && mechanics.mechanism !== "none") {
    add(state, "non-motion-has-mechanism", "critical", "mechanics.mechanism", "none/delete decisions cannot retain an animation mechanism");
  }
  if (mechanics.broadImplicitAnimation !== false) {
    add(state, "broad-implicit-animation", "critical", "mechanics.broadImplicitAnimation", "animation must be scoped to explicit state and values");
  }
  validateTiming(state, mechanics.timingHypothesis);
  validateEasing(state, mechanics.easingHypothesis);
  validateSpring(state, mechanics.springHypothesis);
  const performanceProperties = validatePerformance(state, mechanics.performanceHypothesis);
  if (NON_MOTION_DECISIONS.has(state.decision)) {
    if (Array.isArray(mechanics.valueScope) && mechanics.valueScope.length > 0) {
      add(state, "non-motion-has-value-scope", "critical", "mechanics.valueScope", "none/delete decisions cannot retain animated value scope");
    }
    if (mechanics.loop !== "none") {
      add(state, "non-motion-has-loop", "critical", "mechanics.loop", "none/delete decisions cannot retain finite or infinite loops");
    }
    if (mechanics.timingHypothesis?.kind !== "none" || mechanics.easingHypothesis?.family !== "none") {
      add(state, "non-motion-has-interpolation", "critical", "mechanics", "none/delete decisions cannot retain timing or easing interpolation");
    }
    if (mechanics.springHypothesis?.used === true) {
      add(state, "non-motion-has-spring", "critical", "mechanics.springHypothesis", "none/delete decisions cannot retain spring mechanics");
    }
    if (performanceProperties.length > 0 || mechanics.performanceHypothesis?.continuousWork === true) {
      add(state, "non-motion-has-rendering-work", "critical", "mechanics.performanceHypothesis", "none/delete decisions cannot retain animated properties or continuous rendering work");
    }
  }
  const phaseProperties = phases.flatMap((phase) => Array.isArray(phase?.properties) ? phase.properties : []);
  const declaredProperties = new Set(performanceProperties.map((entry) => String(entry).trim().toLocaleLowerCase("en")));
  for (const property of phaseProperties) {
    if (hasText(property, 256) && !declaredProperties.has(property.trim().toLocaleLowerCase("en"))) {
      add(state, "phase-property-not-profiled", "high", "mechanics.performanceHypothesis.animatedProperties", `does not include phase property ${property}`);
    }
  }
  const spatialFromProperties = [...performanceProperties, ...phaseProperties].some((property) => SPATIAL_PROPERTY.test(String(property)));
  if (spatialFromProperties && state.contract?.intent?.spatial !== true) {
    add(state, "spatial-intent-contradiction", "critical", "intent.spatial", "animated properties are spatial but intent.spatial is false");
  }
  const spatial = spatialFromProperties || state.contract?.intent?.spatial === true;
  if (spatial && state.contract?.trigger?.modality === "keyboard") {
    add(state, "keyboard-spatial-motion", "critical", "trigger.modality", "keyboard-triggered operations must not use spatial motion");
  }
  if (spatial && (state.contract?.trigger?.frequency === "high-frequency" || state.contract?.trigger?.estimatedUsesPerDay >= 100)) {
    add(state, "high-frequency-spatial-motion", "critical", "trigger.frequency", "operations used 100 or more times per day must not use spatial motion");
  }
  validateIdentity(state, mechanics.identityHypothesis, spatialFromProperties);

  const looping = mechanics.loop === "infinite";
  if (looping && state.decision !== "ambient") {
    add(state, "infinite-loop-outside-ambient", "critical", "mechanics.loop", "infinite work is allowed only under an ambient decision");
  }
  if (state.decision === "ambient" && looping) {
    if (state.contract?.intent?.decorative === true) {
      add(state, "decorative-infinite-ambient", "critical", "intent.decorative", "decorative motion cannot run forever");
    }
    if (state.contract?.lifecycle?.stopsOnDisappear !== true
      || state.contract?.lifecycle?.stopsOnBackground !== true
      || mechanics.performanceHypothesis?.lifecycleBound !== true) {
      add(state, "infinite-ambient-lifecycle-missing", "critical", "lifecycle", "infinite ambient work requires disappearance, background, and rendering lifecycle stops");
    }
    if (!hasText(state.contract?.lifecycle?.staticAlternative, 4096)) {
      add(state, "ambient-static-alternative-missing", "critical", "lifecycle.staticAlternative", "infinite ambient work requires a complete static alternative");
    }
    if (mechanics.performanceHypothesis?.continuousWork !== true) {
      add(state, "continuous-work-not-declared", "critical", "mechanics.performanceHypothesis.continuousWork", "infinite ambient work must declare continuous rendering cost");
    }
  }
}

function canonicalMotionLocator(entry) {
  return `${entry.path}:${entry.locator.startLine}-${entry.locator.endLine}`;
}

function configureCanonicalSourceEvidence(state, records) {
  state.canonicalSourceEvidenceProvided = records !== undefined;
  state.canonicalSourceEvidenceValid = false;
  state.canonicalSourceById = new Map();
  if (records === undefined) return;
  const errors = [];
  validateSourceEvidenceRecords(records, errors, "options.canonicalSourceEvidence");
  if (errors.length > 0) {
    add(state, "canonical-source-evidence-invalid", "critical", "options.canonicalSourceEvidence", errors.join("; "));
    return;
  }
  state.canonicalSourceEvidenceValid = true;
  state.canonicalSourceById = new Map(records.map((entry) => [entry.id, entry]));
}

function validateSourceEvidence(state, evidence) {
  if (!Array.isArray(evidence) || evidence.length < 1 || evidence.length > 32) {
    add(state, "source-evidence-missing", "critical", "sourceEvidence", "must contain 1..32 current source-bound records");
    return;
  }
  state.motionSourceEvidenceCount = evidence.length;
  const ids = new Set();
  evidence.forEach((entry, index) => {
    const path = `sourceEvidence[${index}]`;
    if (!exactKeys(state, entry, SOURCE_EVIDENCE_KEYS, path)) return;
    meaningfulField(state, entry.id, `${path}.id`, 256);
    meaningfulField(state, entry.locator, `${path}.locator`, 2048);
    substantiveField(state, entry.observation, `${path}.observation`, 4096);
    if (!isSha256(entry.sha256)) add(state, "source-evidence-hash-invalid", "critical", `${path}.sha256`, "must bind to a SHA-256 source hash");
    if (hasText(entry.id, 256)) {
      if (ids.has(entry.id)) add(state, "duplicate-source-evidence-id", "critical", `${path}.id`, "must be unique");
      ids.add(entry.id);
    }
    if (state.canonicalSourceEvidenceProvided && state.canonicalSourceEvidenceValid) {
      const canonical = state.canonicalSourceById.get(entry.id);
      if (!canonical) {
        add(state, "rogue-motion-source-evidence", "critical", `${path}.id`, "must reference a canonical top-level Creative source evidence ID");
        return;
      }
      let matched = true;
      const expectedLocator = canonicalMotionLocator(canonical);
      if (entry.locator !== expectedLocator) {
        matched = false;
        add(state, "motion-source-locator-mismatch", "critical", `${path}.locator`, `must exactly match canonical locator ${expectedLocator}`);
      }
      if (entry.sha256 !== canonical.sha256) {
        matched = false;
        add(state, "motion-source-hash-mismatch", "critical", `${path}.sha256`, "must exactly match the canonical source file SHA-256");
      }
      if (entry.observation !== canonical.observation) {
        matched = false;
        add(state, "motion-source-observation-mismatch", "critical", `${path}.observation`, "must exactly match the canonical source observation");
      }
      if (matched) state.motionSourceEvidenceMatched += 1;
    }
  });
}

/**
 * Validates decision quality and the motion/animation boundary. The result is a
 * structural policy hint only; it cannot establish rendered feel, frame pacing,
 * interruption behavior, accessibility behavior, or native runtime correctness.
 */
export function validateMotionContract(contract, options = {}) {
  const optionRecord = isRecord(options) ? options : {};
  const inferredMode = optionRecord.mode ?? (isRecord(contract) ? contract.mode : undefined) ?? "animate";
  const state = {
    contract,
    mode: inferredMode,
    decision: isRecord(contract) ? contract.decision : null,
    findings: [],
    keys: new Set(),
    canonicalSourceEvidenceProvided: false,
    canonicalSourceEvidenceValid: false,
    canonicalSourceById: new Map(),
    motionSourceEvidenceCount: 0,
    motionSourceEvidenceMatched: 0,
    motionLanguage: null,
  };

  if (!isRecord(options)) add(state, "invalid-validator-options", "critical", "options", "must be an object");
  const unknownOptions = Object.keys(optionRecord).filter((key) => !["mode", "required", "canonicalSourceEvidence", "motionLanguage"].includes(key));
  if (unknownOptions.length) add(state, "unknown-validator-option", "high", "options", `contains unsupported fields: ${unknownOptions.join(", ")}`);
  enumField(state, inferredMode, MOTION_CONTRACT_MODES, "mode");
  if (optionRecord.required !== undefined && typeof optionRecord.required !== "boolean") {
    add(state, "invalid-boolean", "critical", "options.required", "must be boolean");
  }
  configureCanonicalSourceEvidence(state, optionRecord.canonicalSourceEvidence);
  configureMotionLanguage(state, optionRecord.motionLanguage);
  // A caller may require a contract in another mode, but cannot opt out of the
  // animate-mode contract by passing required:false.
  const required = MOTION_REQUIRED_MODES.includes(inferredMode) || optionRecord.required === true;
  if (contract === null || contract === undefined) {
    if (required) add(state, "motion-contract-required", "critical", "motionContract", `${inferredMode} mode requires an explicit motion decision contract`);
    return result(state, { notRequired: !required });
  }
  if (!isRecord(contract)) {
    exactKeys(state, contract, TOP_LEVEL_KEYS, "motionContract");
    return result(state);
  }
  // Unknown fields are reported fail-closed, but a complete object is still
  // traversed so callers receive every independently actionable contradiction.
  exactKeys(state, contract, TOP_LEVEL_KEYS, "motionContract");
  if (contract.schemaVersion !== MOTION_CONTRACT_SCHEMA_VERSION) {
    add(state, "motion-schema-version-mismatch", "critical", "schemaVersion", `must equal ${MOTION_CONTRACT_SCHEMA_VERSION}`);
  }
  enumField(state, contract.mode, MOTION_CONTRACT_MODES, "motionContract.mode");
  if (contract.mode !== inferredMode) add(state, "motion-mode-mismatch", "critical", "motionContract.mode", `must match requested mode ${inferredMode}`);
  enumField(state, contract.decision, MOTION_DECISIONS, "motionContract.decision");

  validateTrigger(state, contract.trigger);
  validateIntent(state, contract.intent);
  validateOwnership(state, contract.ownership);
  const phases = validatePhases(state, contract.phases);
  validateInteraction(state, contract.interaction);
  validateLifecycle(state, contract.lifecycle);
  validateAccessibility(state, contract.accessibility);
  validateMechanics(state, contract.mechanics, phases);
  validateSourceEvidence(state, contract.sourceEvidence);
  return result(state);
}

/** A design-to-code handoff. The existing full motion validator still owns acceptance. */
export function motionObligationsForInvention(mechanism) {
  return {
    mechanismId: mechanism.key ?? mechanism.id,
    decision: "DECIDE_NONE_DELETE_REDUCE_OR_CAUSAL_MOTION",
    meaning: mechanism.userBenefit,
    owner: mechanism.stateOwner,
    primitive: mechanism.nativePrimitive,
    requiredDecisions: ["trigger", "causal-phases", "stable-identity", "interruption", "reversal", "cancellation", "completion", "lifecycle-stop", "reduce-motion-equivalence"],
    springPolicy: "Choose native timing or spring parameters from the interaction's physical hypothesis; measure and retarget from current state instead of prescribing a universal recipe.",
    performancePolicy: "Avoid animation-owned networking, broad implicit transitions, expensive offscreen effects, and input-blocking sequences.",
    fallback: mechanism.fallback,
    runtimeVerified: false,
  };
}
