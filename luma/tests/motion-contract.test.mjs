import assert from "node:assert/strict";
import test from "node:test";

import {
  ANIMATION_MECHANICS_TAXONOMY,
  ANIMATION_MECHANISMS,
  MOTION_CONTRACT_CLASSIFICATION,
  MOTION_CONTRACT_MODES,
  MOTION_DECISIONS,
  MOTION_DURATION_HARD_CEILING_MS,
  MOTION_DURATION_LIMITS_MS,
  MOTION_INTENT_TAXONOMY,
  MOTION_PHASE_LIMITS,
  validateMotionContract,
} from "../src/core/motion-contract.mjs";

const HASH = "a".repeat(64);
const SOURCE_OBSERVATION = "The route is owned by stable careItem.id and supports interactive dismissal.";

function canonicalSourceEvidence() {
  return [{
    id: "care-route-source",
    authority: "target-source",
    path: "Sources/Care/CareDetailRoute.swift",
    sha256: HASH,
    bytes: 2_048,
    locator: { startLine: 42, endLine: 42 },
    excerptSha256: "b".repeat(64),
    observation: SOURCE_OBSERVATION,
  }];
}

function baseContract(overrides = {}) {
  const contract = {
    schemaVersion: "8.0",
    mode: "animate",
    decision: "transition",
    trigger: {
      event: "The user opens a pet care detail from the current care item.",
      modality: "touch",
      frequency: "occasional",
      estimatedUsesPerDay: 4,
      userInitiated: true,
    },
    intent: {
      purpose: "spatial-continuity",
      userBenefit: "Preserve the selected care item's identity while context changes.",
      causalStory: "The selected item remains the source of the detail destination.",
      attentionCost: "low",
      attentionCostRationale: "One bounded handoff follows the user's explicit selection.",
      spatial: true,
      decorative: false,
    },
    phases: [{
      id: "connect",
      intent: "Carry the selected item's identity into its detail destination.",
      owner: "CareDetailMotionOwner",
      startCondition: "The route owner accepts the selected stable item ID.",
      completionCondition: "The detail destination is settled and focused.",
      interactive: true,
      properties: ["transform", "opacity"],
    }],
    ownership: {
      stateOwner: "CareDetailStore",
      animationOwner: "CareDetailMotionOwner",
      singleOwner: true,
    },
    interaction: {
      interruptible: true,
      interruptionBehavior: "Retarget from the currently rendered state without restarting.",
      reversible: true,
      reversalBehavior: "Interactive dismissal returns toward the source item.",
      cancellationBehavior: "Restore source focus and suppress duplicate route analytics.",
      completionState: "No transient animation-only state remains after settlement.",
      interactionDuringMotion: "Dismissal remains available and the dominant action is not delayed.",
    },
    lifecycle: {
      startsWhen: "The route owner commits the destination transition.",
      stopsWhen: "The transition settles, cancels, disappears, or backgrounds.",
      stopsOnDisappear: true,
      stopsOnBackground: true,
      staticAlternative: "Present the destination immediately with the same identity and focus result.",
    },
    accessibility: {
      reduceMotionStrategy: "cross-fade",
      equivalentMeaning: "Source and destination identity remain explicit without spatial travel.",
      liveChangeHandling: "Observe the environment value and retarget the active transition safely.",
      haptics: {
        used: false,
        purpose: "No haptic is required for navigation meaning.",
        meaningIndependent: true,
        fallback: "The visual, focus, and accessibility states remain complete.",
      },
      audio: {
        used: false,
        purpose: "No audio is required for navigation meaning.",
        meaningIndependent: true,
        fallback: "The visual, focus, and accessibility states remain complete.",
      },
    },
    mechanics: {
      mechanism: "swiftui-matched-geometry",
      valueScope: ["selectedCareID", "routeState"],
      broadImplicitAnimation: false,
      loop: "none",
      timingHypothesis: {
        kind: "duration",
        durationMs: 240,
        rationale: "A short bounded handoff maintains responsiveness across the measured distance.",
      },
      easingHypothesis: {
        family: "ease-out",
        parameters: "target-owned ease-out curve",
        rationale: "The destination responds immediately and settles without ornamental overshoot.",
      },
      springHypothesis: {
        used: false,
        parameters: null,
        rationale: "No direct manipulation or measured velocity requires a spring.",
      },
      identityHypothesis: {
        stable: true,
        key: "careItem.id",
        rationale: "Both endpoints bind to the same source-backed domain identifier.",
      },
      performanceHypothesis: {
        animatedProperties: ["transform", "opacity"],
        continuousWork: false,
        lifecycleBound: true,
        expectedFrameBudget: "Measure against the required physical device refresh cadence.",
        measurementPlan: "Capture frame pacing during start, interruption, reversal, and completion with representative content.",
        expensiveEffects: [],
      },
    },
    sourceEvidence: [{
      id: "care-route-source",
      locator: "Sources/Care/CareDetailRoute.swift:42-42",
      sha256: HASH,
      observation: SOURCE_OBSERVATION,
    }],
  };
  return Object.assign(contract, overrides);
}

function findingIds(contract, options) {
  return new Set(validateMotionContract(contract, options).findingIds);
}

test("exports a frozen decision taxonomy that separates product motion intent from animation mechanics", () => {
  assert.deepEqual(MOTION_DECISIONS, ["none", "delete", "reduce", "feedback", "transition", "direct-manipulation", "ambient"]);
  assert.ok(MOTION_CONTRACT_MODES.includes("animate"));
  assert.ok(ANIMATION_MECHANISMS.includes("swiftui-with-animation"));
  assert.ok(ANIMATION_MECHANISMS.includes("swiftui-navigation-transition"));
  assert.ok(ANIMATION_MECHANISMS.includes("uikit-property-animator"));
  assert.ok(ANIMATION_MECHANISMS.includes("uikit-view-controller-transition"));
  assert.ok(ANIMATION_MECHANISMS.includes("core-animation-basic"));
  assert.ok(ANIMATION_MECHANISMS.includes("core-animation-transition"));
  assert.equal(MOTION_DURATION_LIMITS_MS.feedback, 300);
  assert.equal(MOTION_PHASE_LIMITS.none.maximum, 0);
  assert.ok(MOTION_INTENT_TAXONOMY.owns.includes("whether motion should exist"));
  assert.ok(ANIMATION_MECHANICS_TAXONOMY.owns.includes("native mechanism"));
  assert.throws(() => MOTION_DECISIONS.push("spectacle"), TypeError);
});

test("requires a contract in animate mode but permits an absent contract when motion is not required", () => {
  const required = validateMotionContract(null, { mode: "animate" });
  assert.equal(required.valid, false);
  assert.ok(required.findingIds.includes("motion-contract-required"));

  const optional = validateMotionContract(null, { mode: "review" });
  assert.equal(optional.valid, true);
  assert.equal(optional.status, "NOT_REQUIRED");
  assert.equal(optional.notRequired, true);

  const explicitlyRequired = validateMotionContract(null, { mode: "review", required: true });
  assert.equal(explicitlyRequired.valid, false);

  const cannotOptOut = validateMotionContract(null, { mode: "animate", required: false });
  assert.equal(cannotOptOut.valid, false);
  assert.ok(cannotOptOut.findingIds.includes("motion-contract-required"));
});

test("accepts a complete transition while declaring its structural-only proof boundary", () => {
  const result = validateMotionContract(baseContract());
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.status, "VALID_MOTION_CONTRACT");
  assert.equal(result.classification, MOTION_CONTRACT_CLASSIFICATION);
  assert.equal(result.executableMotion, true);
  assert.equal(result.sourceEvidenceBound, false);
  assert.equal(result.sourceEvidenceBinding, "DECLARED_SOURCE_EVIDENCE_UNRESOLVED");
  assert.equal(result.requiresCanonicalSourceEvidence, true);
  assert.match(result.proofBoundary, /NOT_RUNTIME/);
});

test("binds nested motion evidence exactly to canonical Creative records", () => {
  const canonical = canonicalSourceEvidence();
  const matched = validateMotionContract(baseContract(), { canonicalSourceEvidence: canonical });
  assert.equal(matched.valid, true, matched.errors.join("\n"));
  assert.equal(matched.sourceEvidenceBound, true);
  assert.equal(matched.sourceEvidenceBinding, "CANONICAL_SOURCE_EVIDENCE_MATCHED");
  assert.equal(matched.requiresCanonicalSourceEvidence, false);

  const mutations = [
    ["rogue ID", (entry) => { entry.id = "rogue-motion-source"; }, "rogue-motion-source-evidence"],
    ["locator", (entry) => { entry.locator = "Sources/Care/Other.swift:42-42"; }, "motion-source-locator-mismatch"],
    ["hash", (entry) => { entry.sha256 = "c".repeat(64); }, "motion-source-hash-mismatch"],
    ["observation", (entry) => { entry.observation = "A different source statement claims unrelated ownership and lifecycle behavior."; }, "motion-source-observation-mismatch"],
  ];
  for (const [label, mutate, expected] of mutations) {
    const candidate = baseContract();
    mutate(candidate.sourceEvidence[0]);
    const report = validateMotionContract(candidate, { canonicalSourceEvidence: canonical });
    assert.equal(report.valid, false, `${label} unexpectedly passed`);
    assert.ok(report.findingIds.includes(expected), `${label} did not report ${expected}`);
    assert.equal(report.sourceEvidenceBound, false);
    assert.equal(report.requiresCanonicalSourceEvidence, true);
  }

  const invalidCanonical = canonicalSourceEvidence();
  invalidCanonical[0].path = "../escape.swift";
  const invalid = validateMotionContract(baseContract(), { canonicalSourceEvidence: invalidCanonical });
  assert.ok(invalid.findingIds.includes("canonical-source-evidence-invalid"));
  assert.equal(invalid.sourceEvidenceBound, false);
  assert.equal(invalid.requiresCanonicalSourceEvidence, true);
});

test("allows none and delete decisions with zero phases and no animation mechanism", () => {
  for (const decision of ["none", "delete"]) {
    const candidate = baseContract({ decision, phases: [] });
    candidate.trigger = {
      event: "A high-frequency keyboard command changes selection.",
      modality: "keyboard",
      frequency: "high-frequency",
      estimatedUsesPerDay: 180,
      userInitiated: true,
    };
    candidate.intent = {
      purpose: "none",
      userBenefit: decision === "delete" ? "Remove latency and attention tax from repeated input." : "Keep repeated input immediate.",
      causalStory: "State updates without animated spatial travel.",
      attentionCost: "none",
      attentionCostRationale: "No animation is produced.",
      spatial: false,
      decorative: false,
    };
    candidate.accessibility.reduceMotionStrategy = "not-applicable";
    candidate.mechanics = {
      ...candidate.mechanics,
      mechanism: "none",
      valueScope: [],
      timingHypothesis: { kind: "none", durationMs: null, rationale: "No timing mechanism remains." },
      easingHypothesis: { family: "none", parameters: "not applicable", rationale: "No animation interpolation remains after the direct static state update." },
      identityHypothesis: { stable: true, key: "careItem.id", rationale: "Static updates retain stable domain identity." },
      performanceHypothesis: {
        ...candidate.mechanics.performanceHypothesis,
        animatedProperties: [],
        expectedFrameBudget: "No animation frame budget is consumed.",
        measurementPlan: "Verify the state change is immediate and contains no animation transaction.",
      },
    };
    const result = validateMotionContract(candidate);
    assert.equal(result.valid, true, `${decision}: ${result.errors.join("\n")}`);
    assert.equal(result.executableMotion, false);
  }
});

test("none and delete reject every animated Reduce Motion fallback", () => {
  for (const decision of ["none", "delete"]) {
    for (const strategy of ["cross-fade", "reduced-distance", "system"]) {
      const candidate = baseContract({ decision, phases: [] });
      candidate.intent = {
        ...candidate.intent,
        purpose: "none",
        attentionCost: "none",
        spatial: false,
      };
      candidate.mechanics = {
        ...candidate.mechanics,
        mechanism: "none",
        valueScope: [],
        timingHypothesis: {
          kind: "none",
          durationMs: null,
          rationale: "No animation timing remains after the direct state update completes.",
        },
        easingHypothesis: {
          family: "none",
          parameters: "not applicable",
          rationale: "No animation interpolation remains after the direct state update completes.",
        },
        performanceHypothesis: {
          ...candidate.mechanics.performanceHypothesis,
          animatedProperties: [],
          continuousWork: false,
        },
      };
      candidate.accessibility.reduceMotionStrategy = strategy;
      assert.ok(findingIds(candidate).has("non-motion-has-reduced-motion-animation"), `${decision}/${strategy} escaped validation`);
    }
  }
});

test("accepts feedback, reduced motion, direct manipulation, and controlled ambient contracts", () => {
  const feedback = baseContract({ decision: "feedback" });
  feedback.intent = { ...feedback.intent, purpose: "feedback", spatial: false };
  feedback.phases[0] = { ...feedback.phases[0], properties: ["opacity"] };
  feedback.mechanics = {
    ...feedback.mechanics,
    mechanism: "swiftui-value-animation",
    performanceHypothesis: { ...feedback.mechanics.performanceHypothesis, animatedProperties: ["opacity"] },
    identityHypothesis: { stable: true, key: "actionState", rationale: "Feedback follows the action's stable state owner." },
  };
  assert.equal(validateMotionContract(feedback).valid, true);

  const reduce = structuredClone(feedback);
  reduce.decision = "reduce";
  assert.equal(validateMotionContract(reduce).valid, true);

  const direct = baseContract({ decision: "direct-manipulation" });
  direct.trigger = { ...direct.trigger, modality: "gesture", frequency: "frequent", estimatedUsesPerDay: 20 };
  direct.intent = { ...direct.intent, purpose: "direct-manipulation" };
  direct.mechanics.mechanism = "uikit-property-animator";
  direct.mechanics.timingHypothesis = { kind: "interactive", durationMs: null, rationale: "Input velocity and distance drive progress." };
  direct.mechanics.easingHypothesis = { family: "interactive", parameters: "fractionComplete with measured completion curve", rationale: "The rendered value follows input and retargets." };
  assert.equal(validateMotionContract(direct).valid, true);

  const ambient = structuredClone(feedback);
  ambient.decision = "ambient";
  ambient.trigger = { event: "A live care session becomes active.", modality: "lifecycle", frequency: "rare", estimatedUsesPerDay: 1, userInitiated: false };
  ambient.intent = { ...ambient.intent, purpose: "ambient-status", spatial: false, decorative: false };
  ambient.mechanics.mechanism = "swiftui-timeline";
  ambient.mechanics.loop = "infinite";
  ambient.mechanics.easingHypothesis = { family: "linear", parameters: "constant status progress", rationale: "Constant rate reflects elapsed live-session progress." };
  ambient.mechanics.performanceHypothesis.continuousWork = true;
  assert.equal(validateMotionContract(ambient).valid, true);
});

test("rejects mode, schema, unknown field, decision, purpose, and phase contradictions", () => {
  const mode = baseContract();
  assert.ok(findingIds(mode, { mode: "review" }).has("motion-mode-mismatch"));

  const schema = baseContract({ schemaVersion: "4.0", surprise: true });
  const schemaIds = findingIds(schema);
  assert.ok(schemaIds.has("motion-schema-version-mismatch"));
  assert.ok(schemaIds.has("unknown-contract-field"));

  const decision = baseContract({ decision: "delight" });
  assert.ok(findingIds(decision).has("invalid-enum"));

  const purpose = baseContract();
  purpose.intent.purpose = "feedback";
  assert.ok(findingIds(purpose).has("decision-purpose-mismatch"));

  const zero = baseContract({ phases: [] });
  assert.ok(findingIds(zero).has("decision-phase-count"));

  const noneWithPhase = baseContract({ decision: "none" });
  noneWithPhase.intent = { ...noneWithPhase.intent, purpose: "none", spatial: false, attentionCost: "none" };
  assert.ok(findingIds(noneWithPhase).has("decision-phase-count"));
});

test("rejects animation mechanics hidden behind none or delete decisions", () => {
  const candidate = baseContract({ decision: "delete", phases: [] });
  candidate.intent = { ...candidate.intent, purpose: "none", spatial: false, attentionCost: "none" };
  candidate.mechanics.broadImplicitAnimation = true;
  candidate.mechanics.loop = "finite";
  candidate.mechanics.springHypothesis = {
    used: true,
    parameters: { response: 0.3, dampingFraction: 0.8, blendDuration: 0, initialVelocity: 0 },
    rationale: "Contradictory retained spring.",
  };
  candidate.mechanics.performanceHypothesis.continuousWork = true;
  const ids = findingIds(candidate);
  assert.ok(ids.has("non-motion-has-mechanism"));
  assert.ok(ids.has("broad-implicit-animation"));
  assert.ok(ids.has("non-motion-has-value-scope"));
  assert.ok(ids.has("non-motion-has-loop"));
  assert.ok(ids.has("non-motion-has-interpolation"));
  assert.ok(ids.has("non-motion-has-spring"));
  assert.ok(ids.has("non-motion-has-rendering-work"));
});

test("rejects keyboard and high-frequency spatial motion even when spatial intent is disguised", () => {
  const keyboard = baseContract();
  keyboard.trigger = { ...keyboard.trigger, modality: "keyboard" };
  assert.ok(findingIds(keyboard).has("keyboard-spatial-motion"));

  const frequent = baseContract();
  frequent.trigger = { ...frequent.trigger, frequency: "high-frequency", estimatedUsesPerDay: 100 };
  assert.ok(findingIds(frequent).has("high-frequency-spatial-motion"));

  const disguised = baseContract();
  disguised.trigger = { ...disguised.trigger, modality: "keyboard" };
  disguised.intent.spatial = false;
  const disguisedIds = findingIds(disguised);
  assert.ok(disguisedIds.has("spatial-intent-contradiction"));
  assert.ok(disguisedIds.has("keyboard-spatial-motion"));
});

test("rejects dishonest frequency buckets and attention cost that exceeds use frequency", () => {
  const bucket = baseContract();
  bucket.trigger = { ...bucket.trigger, frequency: "rare", estimatedUsesPerDay: 50 };
  assert.ok(findingIds(bucket).has("frequency-bucket-mismatch"));

  const attention = baseContract();
  attention.intent.attentionCost = "high";
  assert.ok(findingIds(attention).has("attention-cost-too-high-for-frequency"));
});

test("rejects unowned, broad, competing-owner, and unprofiled phase motion", () => {
  const unowned = baseContract();
  unowned.ownership.animationOwner = "TBD";
  assert.ok(findingIds(unowned).has("unowned-motion"));

  const broad = baseContract();
  broad.mechanics.broadImplicitAnimation = true;
  assert.ok(findingIds(broad).has("broad-implicit-animation"));

  const competing = baseContract();
  competing.phases[0].owner = "SecondMotionOwner";
  assert.ok(findingIds(competing).has("competing-motion-owner"));

  const unprofiled = baseContract();
  unprofiled.phases[0].properties.push("shadowOpacity");
  assert.ok(findingIds(unprofiled).has("phase-property-not-profiled"));
});

test("requires direct manipulation to be user-driven, interactive, interruptible, and reversible", () => {
  const candidate = baseContract({ decision: "direct-manipulation" });
  candidate.intent.purpose = "direct-manipulation";
  candidate.trigger = { ...candidate.trigger, modality: "programmatic", userInitiated: false };
  candidate.phases[0].interactive = false;
  candidate.interaction.interruptible = false;
  candidate.interaction.reversible = false;
  const ids = findingIds(candidate);
  assert.ok(ids.has("direct-manipulation-trigger-invalid"));
  assert.ok(ids.has("direct-manipulation-phase-not-interactive"));
  assert.ok(ids.has("direct-manipulation-not-interruptible"));
  assert.ok(ids.has("direct-manipulation-not-reversible"));
});

test("requires lifecycle stop, Reduce Motion equivalence, and independent haptic/audio meaning", () => {
  const candidate = baseContract();
  candidate.lifecycle.stopsOnDisappear = false;
  candidate.accessibility.reduceMotionStrategy = "not-applicable";
  candidate.accessibility.haptics = { used: true, purpose: "Confirm success.", meaningIndependent: false, fallback: "Visual success remains." };
  candidate.accessibility.audio = { used: true, purpose: "Announce success.", meaningIndependent: false, fallback: "Text success remains." };
  const ids = findingIds(candidate);
  assert.ok(ids.has("lifecycle-stop-missing"));
  assert.ok(ids.has("reduce-motion-missing"));
  assert.ok(ids.has("exclusive-sensory-cue"));
});

test("rejects decorative or uncontrolled infinite ambient work", () => {
  const candidate = baseContract({ decision: "ambient" });
  candidate.trigger = { event: "The screen appears.", modality: "lifecycle", frequency: "rare", estimatedUsesPerDay: 1, userInitiated: false };
  candidate.intent = { ...candidate.intent, purpose: "brand-expression", spatial: false, decorative: true };
  candidate.phases[0].properties = ["opacity"];
  candidate.mechanics = {
    ...candidate.mechanics,
    mechanism: "swiftui-timeline",
    loop: "infinite",
    easingHypothesis: { family: "linear", parameters: "constant loop", rationale: "Continuous ambient interpolation." },
    performanceHypothesis: {
      ...candidate.mechanics.performanceHypothesis,
      animatedProperties: ["opacity"],
      continuousWork: false,
      lifecycleBound: false,
    },
  };
  candidate.lifecycle.stopsOnDisappear = false;
  candidate.lifecycle.staticAlternative = "";
  const ids = findingIds(candidate);
  assert.ok(ids.has("decorative-infinite-ambient"));
  assert.ok(ids.has("infinite-ambient-lifecycle-missing"));
  assert.ok(ids.has("ambient-static-alternative-missing"));
  assert.ok(ids.has("continuous-work-not-declared"));
});

test("rejects absent mechanics, invalid timing/easing/spring hypotheses, unstable identity, and unbound performance", () => {
  const candidate = baseContract();
  candidate.mechanics.mechanism = "none";
  candidate.mechanics.timingHypothesis = { kind: "duration", durationMs: -1, rationale: "Invalid on purpose." };
  candidate.mechanics.easingHypothesis = { family: "linear", parameters: "linear", rationale: "Invalid for navigation." };
  candidate.mechanics.springHypothesis = {
    used: true,
    parameters: { response: 0, dampingFraction: 2, blendDuration: -1, initialVelocity: 101 },
    rationale: "Invalid on purpose.",
  };
  candidate.mechanics.identityHypothesis.stable = false;
  candidate.mechanics.performanceHypothesis.lifecycleBound = false;
  const ids = findingIds(candidate);
  assert.ok(ids.has("animation-mechanism-missing"));
  assert.ok(ids.has("invalid-duration-hypothesis"));
  assert.ok(ids.has("linear-spatial-ui-motion"));
  assert.ok(ids.has("invalid-spring-hypothesis"));
  assert.ok(ids.has("unused-spring-hypothesis"));
  assert.ok(ids.has("stable-identity-missing"));
  assert.ok(ids.has("performance-lifecycle-unbound"));
});

test("requires spring hypotheses whenever timing or easing selects spring mechanics", () => {
  for (const selector of ["timing", "easing"]) {
    const candidate = baseContract();
    if (selector === "timing") {
      candidate.mechanics.timingHypothesis = {
        kind: "spring",
        durationMs: null,
        rationale: "Measured interactive settling requires a bounded spring timing model.",
      };
    } else {
      candidate.mechanics.easingHypothesis = {
        family: "spring",
        parameters: "measured native spring response",
        rationale: "Measured interactive settling requires a bounded spring easing model.",
      };
    }
    assert.ok(findingIds(candidate).has("spring-hypothesis-required"), `${selector} spring escaped its hypothesis`);
  }
});

test("parses cubic bezier hypotheses and rejects ease-in interface response", () => {
  const delayed = baseContract();
  delayed.mechanics.easingHypothesis = {
    family: "cubic-bezier",
    parameters: "cubic-bezier(0.42, 0, 1, 1)",
    rationale: "This deliberately delayed response is used to exercise the policy gate.",
  };
  assert.ok(findingIds(delayed).has("ease-in-cubic-bezier"));

  const malformed = baseContract();
  malformed.mechanics.easingHypothesis = {
    family: "cubic-bezier",
    parameters: "cubic-bezier(2, 0, 1, 1)",
    rationale: "This malformed response is used to exercise bounded control point validation.",
  };
  assert.ok(findingIds(malformed).has("invalid-cubic-bezier"));

  const responsive = baseContract();
  responsive.mechanics.easingHypothesis = {
    family: "cubic-bezier",
    parameters: "cubic-bezier(0.23, 1, 0.32, 1)",
    rationale: "The interface responds immediately and settles progressively without delayed feedback.",
  };
  assert.equal(validateMotionContract(responsive).valid, true);
});

test("caps explicit interface durations by intent and observed trigger frequency", () => {
  const feedback = baseContract({ decision: "feedback" });
  feedback.intent = { ...feedback.intent, purpose: "feedback", spatial: false };
  feedback.phases[0] = { ...feedback.phases[0], properties: ["opacity"] };
  feedback.mechanics.mechanism = "swiftui-value-animation";
  feedback.mechanics.performanceHypothesis.animatedProperties = ["opacity"];
  feedback.mechanics.identityHypothesis = {
    stable: true,
    key: "actionState",
    rationale: "The feedback animation follows the action state owner across updates.",
  };
  feedback.mechanics.timingHypothesis.durationMs = 301;
  assert.ok(findingIds(feedback).has("implausible-interface-duration"));

  const frequent = structuredClone(feedback);
  frequent.trigger = { ...frequent.trigger, frequency: "frequent", estimatedUsesPerDay: 20 };
  frequent.mechanics.timingHypothesis.durationMs = 201;
  assert.ok(findingIds(frequent).has("implausible-interface-duration"));

  const ambient = structuredClone(feedback);
  ambient.decision = "ambient";
  ambient.trigger = {
    event: "A live care session enters the active tracked status.",
    modality: "lifecycle",
    frequency: "rare",
    estimatedUsesPerDay: 1,
    userInitiated: false,
  };
  ambient.intent = { ...ambient.intent, purpose: "ambient-status", decorative: false };
  ambient.mechanics.mechanism = "swiftui-timeline";
  ambient.mechanics.timingHypothesis.durationMs = 10_000;
  ambient.mechanics.easingHypothesis = {
    family: "linear",
    parameters: "constant status progress rate",
    rationale: "A constant rate truthfully represents elapsed live care session progress.",
  };
  assert.equal(validateMotionContract(ambient).valid, true);
});

test("rejects filler owners, rationales, observations, and validator options", () => {
  const candidate = baseContract();
  candidate.trigger.event = "x";
  candidate.ownership.animationOwner = "TBD";
  candidate.phases[0].owner = "TBD";
  candidate.mechanics.timingHypothesis.rationale = "placeholder";
  candidate.sourceEvidence[0].observation = "dummy";
  const result = validateMotionContract(candidate, { surprise: true });
  assert.ok(result.findingIds.includes("non-substantive-text"));
  assert.ok(result.findingIds.includes("invalid-motion-owner"));
  assert.ok(result.findingIds.includes("unknown-validator-option"));
});

test("rejects fabricated or duplicate source evidence and malformed input without throwing", () => {
  const candidate = baseContract();
  candidate.sourceEvidence = [
    { ...candidate.sourceEvidence[0], sha256: "fake" },
    { ...candidate.sourceEvidence[0] },
  ];
  const ids = findingIds(candidate);
  assert.ok(ids.has("source-evidence-hash-invalid"));
  assert.ok(ids.has("duplicate-source-evidence-id"));

  const malformed = validateMotionContract("not an object", { mode: "animate" });
  assert.equal(malformed.valid, false);
  assert.ok(malformed.findingIds.includes("invalid-object"));
  assert.doesNotThrow(() => validateMotionContract({}, { mode: "animate" }));
});

test("a target may declare its own motion ceilings only with source-bound justification", () => {
  const canonical = canonicalSourceEvidence();
  // 820 ms exceeds the 600 ms package default ceiling for a transition.
  const contract = baseContract();
  contract.mechanics.timingHypothesis = {
    kind: "duration",
    durationMs: 820,
    rationale: "The sheet travels the full screen height, so the default transition ceiling is too tight for this distance.",
  };

  const defaulted = validateMotionContract(contract, { mode: "animate", canonicalSourceEvidence: canonical });
  assert.equal(defaulted.valid, false);
  assert.ok(defaulted.findingIds.includes("implausible-interface-duration"));
  assert.equal(defaulted.durationLimitsSource, "PACKAGE_DEFAULT_HYPOTHESIS");
  assert.equal(defaulted.durationLimitsMs.transition, MOTION_DURATION_LIMITS_MS.transition);

  // A source-bound motion language raises the ceiling for this target only.
  const declared = validateMotionContract(contract, {
    mode: "animate",
    canonicalSourceEvidence: canonical,
    motionLanguage: {
      sourceEvidenceId: canonical[0].id,
      rationale: "The target motion language file defines a 900 ms ceiling for full-height sheet transitions on this surface.",
      durationLimitsMs: { transition: 900 },
      highFrequencyLimitMs: 180,
    },
  });
  assert.equal(declared.valid, true, declared.errors.join("\n"));
  assert.equal(declared.durationLimitsSource, "TARGET_DECLARED_MOTION_LANGUAGE");
  assert.equal(declared.durationLimitsMs.transition, 900);

  // An override that references no canonical source record is refused.
  const unbound = validateMotionContract(contract, {
    mode: "animate",
    canonicalSourceEvidence: canonical,
    motionLanguage: {
      sourceEvidenceId: "not-a-real-evidence-id",
      rationale: "The target motion language file defines a 900 ms ceiling for full-height sheet transitions on this surface.",
      durationLimitsMs: { transition: 900 },
      highFrequencyLimitMs: 180,
    },
  });
  assert.equal(unbound.valid, false);
  assert.ok(unbound.findingIds.includes("motion-language-unbound"));

  // An override with filler justification is refused.
  const filler = validateMotionContract(contract, {
    mode: "animate",
    canonicalSourceEvidence: canonical,
    motionLanguage: {
      sourceEvidenceId: canonical[0].id,
      rationale: "slower",
      durationLimitsMs: { transition: 900 },
      highFrequencyLimitMs: 180,
    },
  });
  assert.equal(filler.valid, false);
  assert.ok(filler.findingIds.includes("motion-language-rationale-missing"));

  // The hard ceiling holds no matter what the target declares.
  const beyondCeiling = validateMotionContract(contract, {
    mode: "animate",
    canonicalSourceEvidence: canonical,
    motionLanguage: {
      sourceEvidenceId: canonical[0].id,
      rationale: "The target motion language file claims a ceiling far beyond any credible interface duration.",
      durationLimitsMs: { transition: MOTION_DURATION_HARD_CEILING_MS + 1 },
    },
  });
  assert.equal(beyondCeiling.valid, false);
  assert.ok(beyondCeiling.findingIds.includes("invalid-motion-language"));

  // An unknown duration class or malformed language object is refused.
  const unknownClass = validateMotionContract(contract, {
    mode: "animate",
    canonicalSourceEvidence: canonical,
    motionLanguage: {
      sourceEvidenceId: canonical[0].id,
      rationale: "The target motion language file names a duration class this contract does not recognize.",
      durationLimitsMs: { hover: 400 },
    },
  });
  assert.ok(unknownClass.findingIds.includes("invalid-motion-language"));
  assert.ok(validateMotionContract(contract, {
    mode: "animate",
    canonicalSourceEvidence: canonical,
    motionLanguage: "faster",
  }).findingIds.includes("invalid-motion-language"));
});

test("a high-frequency trigger keeps the tighter ceiling even when a target raises the base", () => {
  const canonical = canonicalSourceEvidence();
  const contract = baseContract();
  contract.trigger.frequency = "high-frequency";
  contract.trigger.estimatedUsesPerDay = 240;
  contract.intent.spatial = false;
  contract.phases[0].properties = ["opacity"];
  contract.mechanics.performanceHypothesis.animatedProperties = ["opacity"];
  contract.mechanics.timingHypothesis = {
    kind: "duration",
    durationMs: 260,
    rationale: "A cross-fade at this cadence must stay well inside the responsive window for repeated use.",
  };

  // 260 ms is inside the 600 ms transition base but outside the 200 ms
  // high-frequency ceiling, so it fails by default.
  const defaulted = validateMotionContract(contract, { mode: "animate", canonicalSourceEvidence: canonical });
  assert.equal(defaulted.valid, false);
  assert.ok(defaulted.findingIds.includes("implausible-interface-duration"));

  // Raising only the base ceiling does not relax the high-frequency ceiling.
  const raisedBase = validateMotionContract(contract, {
    mode: "animate",
    canonicalSourceEvidence: canonical,
    motionLanguage: {
      sourceEvidenceId: canonical[0].id,
      rationale: "The target motion language raises the base transition ceiling but says nothing about repeated-use motion.",
      durationLimitsMs: { transition: 900 },
    },
  });
  assert.equal(raisedBase.valid, false);
  assert.ok(raisedBase.findingIds.includes("implausible-interface-duration"));

  // Declaring the repeated-use ceiling explicitly is what permits it.
  const raisedHighFrequency = validateMotionContract(contract, {
    mode: "animate",
    canonicalSourceEvidence: canonical,
    motionLanguage: {
      sourceEvidenceId: canonical[0].id,
      rationale: "The target motion language sets a 280 ms ceiling for repeated cross-fades on this dense surface.",
      highFrequencyLimitMs: 280,
    },
  });
  assert.equal(raisedHighFrequency.valid, true, raisedHighFrequency.errors.join("\n"));
});
