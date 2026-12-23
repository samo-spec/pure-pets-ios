import test from "node:test";
import assert from "node:assert/strict";

import { analyzeExperiencePath } from "../src/core/experience-lab.mjs";
import { evaluateBlindArena } from "../src/core/blind-arena.mjs";
import { reviewLivingArtDirection } from "../src/core/art-studio.mjs";
import { planPurposefulDelight } from "../src/core/delight-intelligence.mjs";

const SHA = "a".repeat(64);
const OTHER = "b".repeat(64);
const step = (id) => ({
  id,
  title: `Complete ${id}`,
  primaryActionVisible: true,
  accessible: true,
  recovery: "available",
});

function validTrace() {
  return {
    screenId: "checkout",
    requiredStates: ["ready", "error"],
    requiredLocales: ["ar", "en"],
    requiredThemes: ["light", "dark"],
    captures: [
      { id: "ready-ar", state: "ready", locale: "ar", theme: "light", sha256: SHA },
      { id: "error-en", state: "error", locale: "en", theme: "dark", sha256: OTHER },
    ],
    mappings: [
      { elementId: "confirm", ownerFile: "Sources/Checkout.swift", tokenSource: "DesignTokens/Colors.swift",
        captureId: "ready-ar", sourceSha256: SHA, region: [0.1, 0.1, 0.3, 0.2] },
      { elementId: "retry", ownerFile: "Sources/Checkout.swift", tokenSource: "DesignTokens/Colors.swift",
        captureId: "error-en", sourceSha256: SHA, region: [0.1, 0.1, 0.3, 0.2] },
    ],
  };
}

test("experience graph supports reachable success and failure branches", () => {
  const journey = {
    id: "checkout",
    goal: "Complete checkout and recover safely from payment failure",
    entryStepId: "confirm",
    steps: [step("confirm"), step("success"), step("retry")],
    edges: [
      { from: "confirm", to: "success", kind: "success" },
      { from: "confirm", to: "retry", kind: "failure" },
    ],
  };
  const result = analyzeExperiencePath({ journey });
  assert.equal(result.valid, true);
  assert.deepEqual(result.graphAnalysis.branchPoints, ["confirm"]);
  assert.equal(result.graphAnalysis.reachableSteps, 3);
  assert.deepEqual(result.graphAnalysis.terminalSteps.sort(), ["retry", "success"]);
  assert.equal(result.graphAnalysis.hasCycle, false);
});

test("experience graph rejects an edge to an unknown step and flags a branch cycle", () => {
  const journey = {
    id: "checkout",
    goal: "Complete checkout and recover safely from payment failure",
    entryStepId: "confirm",
    steps: [step("confirm"), step("retry")],
    edges: [
      { from: "confirm", to: "retry", kind: "failure" },
      { from: "retry", to: "confirm", kind: "retry" },
    ],
  };
  const cycle = analyzeExperiencePath({ journey });
  assert.equal(cycle.valid, true);
  assert.equal(cycle.graphAnalysis.hasCycle, true);
  assert.equal(cycle.graphAnalysis.hasReachableTerminal, false);
  assert.ok(cycle.hazards.some((hazard) => hazard.kind === "cyclic-journey"));
  journey.edges[0].to = "missing";
  assert.equal(analyzeExperiencePath({ journey }).valid, false);
});

test("blind arena rejects the same participant appearing in two between-subjects arms", () => {
  const arena = {
    briefId: "checkout",
    blindIds: ["A", "B"],
    trials: [
      { blindId: "A", participantId: "same-person", completed: true, durationSeconds: 20, errors: 0 },
      { blindId: "B", participantId: "same-person", completed: false, durationSeconds: 40, errors: 2 },
    ],
    critiques: [],
  };
  const result = evaluateBlindArena({ arena });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("between-subjects arms require unique participants")));
});

test("blind arena publishes uncertainty intervals and labels its winner as descriptive only", () => {
  const trials = [
    ...Array.from({ length: 12 }, (_, index) => ({
      blindId: "A", participantId: `a-${index}`, completed: index < 10, durationSeconds: 20 + index, errors: 0,
    })),
    ...Array.from({ length: 12 }, (_, index) => ({
      blindId: "B", participantId: `b-${index}`, completed: index < 6, durationSeconds: 30 + index, errors: 1,
    })),
  ];
  const result = evaluateBlindArena({ arena: { briefId: "checkout", blindIds: ["A", "B"], trials, critiques: [] } });
  assert.equal(result.valid, true);
  assert.equal(result.sampleDesign, "BETWEEN_SUBJECTS");
  assert.deepEqual(result.candidates.A.completionRate95PercentInterval.length, 2);
  assert.ok(result.candidates.A.completionRate95PercentInterval[0] < result.candidates.A.completionRate);
  assert.ok(result.candidates.A.completionRate95PercentInterval[1] > result.candidates.A.completionRate);
  assert.equal(result.comparativeWinner, "A");
  assert.equal(result.comparativeWinnerBasis, "DESCRIPTIVE_COMPLETION_RATE_ONLY");
  assert.match(result.outcome, /no significance/u);
});

test("blind arena supports counterbalanced paired crossover without claiming causal superiority", () => {
  const trials = [];
  for (let index = 0; index < 10; index += 1) {
    const first = index % 2 === 0 ? "A" : "B";
    const second = first === "A" ? "B" : "A";
    const scores = {
      A: { completed: true, durationSeconds: 20 + index, errors: 0 },
      B: { completed: index < 7, durationSeconds: 28 + index, errors: index < 7 ? 1 : 2 },
    };
    trials.push({ blindId: first, participantId: `paired-${index}`, sequence: 1, ...scores[first] });
    trials.push({ blindId: second, participantId: `paired-${index}`, sequence: 2, ...scores[second] });
  }
  const result = evaluateBlindArena({ arena: {
    briefId: "checkout-crossover", blindIds: ["A", "B"],
    sampleDesign: "COUNTERBALANCED_CROSSOVER", trials, critiques: [],
  } });
  assert.equal(result.valid, true);
  assert.equal(result.sampleDesign, "COUNTERBALANCED_CROSSOVER");
  assert.equal(result.pairedAnalysis.pairedParticipants, 10);
  assert.equal(result.pairedAnalysis.firstSequenceCounts.A, 5);
  assert.equal(result.pairedAnalysis.firstSequenceCounts.B, 5);
  assert.equal(result.pairedAnalysis.completionWinsA, 3);
  assert.equal(result.reviewProvenanceVerified, false);
  assert.match(result.outcome, /descriptive only/u);
});

test("blind arena rejects crossover participants with missing pair or repeated sequence", () => {
  const trials = [];
  for (let index = 0; index < 10; index += 1) {
    trials.push({ blindId: "A", participantId: `paired-${index}`, sequence: 1, completed: true, durationSeconds: 20, errors: 0 });
    trials.push({ blindId: "B", participantId: `paired-${index}`, sequence: index === 0 ? 1 : 2, completed: true, durationSeconds: 22, errors: 0 });
  }
  const result = evaluateBlindArena({ arena: {
    briefId: "checkout-crossover", blindIds: ["A", "B"],
    sampleDesign: "COUNTERBALANCED_CROSSOVER", trials, critiques: [],
  } });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => /sequence 1 and sequence 2/u.test(error)));
});

test("living studio rejects absolute and traversal source paths", () => {
  for (const unsafePath of ["/private/secret.swift", "../outside.swift", "Sources/../../outside.swift", "C:/private/file.swift"]) {
    const trace = validTrace();
    trace.mappings[0].ownerFile = unsafePath;
    const result = reviewLivingArtDirection({ trace });
    assert.equal(result.valid, false, unsafePath);
  }
});

test("living studio flags reused capture bytes across distinct state-locale-theme cells", () => {
  const trace = validTrace();
  trace.captures[1].sha256 = SHA;
  const result = reviewLivingArtDirection({ trace });
  assert.equal(result.valid, true);
  assert.ok(result.warnings.some((warning) => warning.kind === "reused-capture-hash"));
  assert.equal(result.pixelInspectionVerified, false);
});

test("living studio rejects conflicting source hashes for one source file", () => {
  const trace = validTrace();
  trace.mappings[1].sourceSha256 = OTHER;
  const result = reviewLivingArtDirection({ trace });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("conflicting source hashes")));
});

test("delight intelligence rejects placeholder text rather than treating it as a valid design rationale", () => {
  const interaction = {
    id: "success",
    userOutcome: "foo bar",
    trigger: "tap",
    frequency: "occasional",
    motion: "confirm pop",
    causalBenefit: "abc abc",
    reducedMotionEquivalent: "instant status replacement",
    nonMotionFeedback: "Order number visible",
    interruptible: true,
    accessibleAlternative: "VoiceOver status announcement",
  };
  const result = planPurposefulDelight({ interaction });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("userOutcome")));
  assert.ok(result.errors.some((error) => error.includes("causalBenefit")));
});

test("frequent delight requires a substantive measurement plan", () => {
  const interaction = {
    id: "success",
    userOutcome: "Understand successful order completion",
    trigger: "tap",
    frequency: "frequent",
    motion: "confirm pop",
    causalBenefit: "Shows the order was successfully accepted",
    reducedMotionEquivalent: "instant status replacement",
    nonMotionFeedback: "Order number visible",
    interruptible: true,
    accessibleAlternative: "VoiceOver status announcement",
    measurementPlan: "foo bar",
  };
  const result = planPurposefulDelight({ interaction });
  assert.equal(result.valid, true);
  assert.equal(result.decision, "REVISE_OR_REMOVE");
  assert.ok(result.hazards.some((hazard) => hazard.includes("measurement plan")));
});
