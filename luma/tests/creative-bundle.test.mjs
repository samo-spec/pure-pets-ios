import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdtemp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import {
  CONCEPT_ASSESSMENT_DIMENSIONS,
  CREATIVE_REVIEW_DIMENSIONS,
  PERCEPTUAL_AUTOPSY_DIMENSIONS,
  PRODUCT_DNA_FIELDS,
  verifyCreativeDirection,
} from "../src/core/creative-direction.mjs";
import {
  verifyCreativeDirectionBundle,
  visualVerificationMatchesSnapshot,
} from "../src/core/creative-bundle.mjs";
import { INTERNAL_IDENTITY, VERSION, VISIBLE_IDENTITY } from "../src/core/identity.mjs";
import { createHostTrustContext } from "../src/evidence/trust.mjs";
import { inventionDetails, inventionRequest } from "./helpers/invention-fixture.mjs";
import { encodeSyntheticScreenPng } from "./helpers/png.mjs";

// Deterministic per-capture seed so each screenshot is a structurally distinct,
// measurable composition rather than a flat colour field.
function seedFor(id) {
  return createHash("sha256").update(id).digest().readUInt32BE(0) % 100_000;
}

const PROMPT_SHA = "a".repeat(64);
const SUBJECT_SHA = "b".repeat(64);
const WORKTREE_SHA = "c".repeat(64);
const POLICY_SHA = "d".repeat(64);
const REPOSITORY_COMMIT = "0123456789abcdef";
const RUN_ID = "creative-target-run-001";
const SOURCE_ID = "target-feature-owner";

function sha256(value) {
  return createHash("sha256").update(value).digest("hex");
}

function identity() {
  return { internal: INTERNAL_IDENTITY, visible: VISIBLE_IDENTITY, version: VERSION };
}

function targetBinding() {
  return {
    runId: RUN_ID,
    promptSha256: PROMPT_SHA,
    subjectSha256: SUBJECT_SHA,
    repositoryCommit: REPOSITORY_COMMIT,
    worktreeSha256: WORKTREE_SHA,
  };
}

// A host-anchored signer registry, supplied outside any evidence bundle. V8
// refuses production trust without one, so every target-purpose context in these
// tests must present a registry naming distinct implementation and proof
// principals.
function signerRegistry() {
  return [
    { keyId: "implementation-key", role: "implementation", principalId: "implementation-owner", publicKeySha256: "a".repeat(64) },
    { keyId: "proof-key", role: "proof", principalId: "proof-owner", publicKeySha256: "b".repeat(64) },
    { keyId: "native-runner-key", role: "native-runner", principalId: "native-runner-owner", publicKeySha256: "c".repeat(64) },
  ];
}

function hostTrust(purpose = "target", expectedCreativeScope = { mode: "review", materialChange: false }) {
  return createHostTrustContext({
    expectedPolicySha256: POLICY_SHA,
    purpose,
    currentTimeMs: Date.parse("2026-08-12T12:00:00.000Z"),
    expectedCreativeScope,
    expectedSigners: signerRegistry(),
    expectedTarget: {
      runId: RUN_ID,
      promptSha256: PROMPT_SHA,
      subjectSha256: SUBJECT_SHA,
      repository: { commit: REPOSITORY_COMMIT, worktreeSha256: WORKTREE_SHA },
      device: {
        id: "physical-review-device",
        kind: "physical",
        platform: "ios",
        model: "iPhone 13 Pro Max",
        osVersion: "18.6",
        connection: "connected",
      },
    },
  });
}

function scope(mode, materialChange) {
  return {
    mode,
    target: "Sources/Care/FeatureView.swift",
    runId: RUN_ID,
    promptSha256: PROMPT_SHA,
    targetSha256: SUBJECT_SHA,
    repositoryCommit: REPOSITORY_COMMIT,
    worktreeSha256: WORKTREE_SHA,
    platform: "ios",
    materialChange,
    creativeAuthorId: "creative-director",
    implementationOwnerId: "feature-implementation-owner",
  };
}

async function writeSource(root, relative = "Sources/Care/FeatureView.swift") {
  const text = [
    "struct CareFeatureOwner {",
    "  let primaryAction = CareAction.openNextDueTask",
    "  let routeOwner = CareRouteOwner.petIdentity",
    "}",
  ].join("\n");
  const bytes = Buffer.from(`${text}\n`, "utf8");
  const absolute = path.join(root, ...relative.split("/"));
  await mkdir(path.dirname(absolute), { recursive: true });
  await writeFile(absolute, bytes);
  return {
    id: SOURCE_ID,
    authority: "target-source",
    path: relative,
    sha256: sha256(bytes),
    bytes: bytes.length,
    locator: { startLine: 1, endLine: 4 },
    excerptSha256: sha256(Buffer.from(text, "utf8")),
    observation: "The target source assigns the next due care task and pet identity route to explicit owners.",
  };
}

function reviewDirection(sourceEvidence) {
  return {
    schemaVersion: "8.0",
    identity: identity(),
    targetBinding: targetBinding(),
    scope: scope("review", false),
    sourceEvidence: [sourceEvidence],
    productDNA: null,
    perceptualAutopsy: null,
    concepts: null,
    selection: null,
    designDirection: null,
    motionContract: null,
    firstRenderReview: null,
    modeDeliverable: {
      summary: "The source-backed review preserves the existing care action, route owner, and pet identity contract.",
      findings: ["The current route owner remains explicit and the dominant care action is reachable without invented state."],
      evidenceIds: [SOURCE_ID],
      proofBoundary: "This review verifies current source bytes and structure, not native runtime behavior or target certification.",
    },
  };
}

async function writeJson(root, relative, value) {
  const text = `${JSON.stringify(value, null, 2)}\n`;
  const absolute = path.join(root, ...relative.split("/"));
  await mkdir(path.dirname(absolute), { recursive: true });
  await writeFile(absolute, text);
  return { relative, sha256: sha256(Buffer.from(text, "utf8")), bytes: Buffer.byteLength(text) };
}

async function writeCapture(root, id, viewport, locale, layoutDirection, colorScheme, state) {
  const file = `captures/${id}.png`;
  const bytes = encodeSyntheticScreenPng({
    width: viewport.width,
    height: viewport.height,
    colorScheme,
    layoutDirection,
    seed: seedFor(id),
  });
  const absolute = path.join(root, ...file.split("/"));
  await mkdir(path.dirname(absolute), { recursive: true });
  await writeFile(absolute, bytes);
  return {
    id,
    file,
    mediaType: "image/png",
    sha256: sha256(bytes),
    bytes: bytes.length,
    viewport,
    state,
    locale,
    layoutDirection,
    colorScheme,
    notes: `Physical target capture covering ${locale}, ${layoutDirection}, ${colorScheme}, and ${state} composition.`,
  };
}

async function createVisualReview(root, evidenceOrigin = "target") {
  const compact = { width: 393, height: 852 };
  const regular = { width: 768, height: 1024 };
  const baseline = await writeCapture(root, "baseline-ar-ready", compact, "ar", "rtl", "light", "ready");
  const candidates = [
    // A mirrored pair: same state, viewport, and appearance in both directions,
    // so RTL mirroring is measurable rather than merely declared.
    await writeCapture(root, "candidate-ar-ready", compact, "ar", "rtl", "light", "ready"),
    await writeCapture(root, "candidate-en-ready", compact, "en", "ltr", "light", "ready"),
    await writeCapture(root, "candidate-ar-error-wide", regular, "ar", "rtl", "dark", "error"),
    await writeCapture(root, "candidate-en-error-wide", regular, "en", "ltr", "dark", "error"),
  ];
  const reviewedCaptures = [baseline, ...candidates];
  const dimensions = Object.fromEntries(CREATIVE_REVIEW_DIMENSIONS.map((dimension) => [dimension,
    dimension === "motionChoreography"
      ? {
        status: "unverified",
        captureIds: [],
        regions: [],
        observation: "Still target screenshots cannot establish runtime motion choreography, interruption, or frame pacing.",
        changeDecision: "not-observable",
        adjustment: "Retain no motion claim until independent runtime evidence verifies the complete animation contract.",
      }
      : {
        status: "pass",
        captureIds: reviewedCaptures.map((capture) => capture.id),
        regions: reviewedCaptures.map((capture) => ({
          captureId: capture.id,
          x: 0.04,
          y: 0.06,
          width: 0.92,
          height: 0.3,
        })),
        observation: `Side-by-side target screenshots expose a concrete ${dimension} decision at native scale.`,
        changeDecision: "retain",
        adjustment: "The bounded comparison retained the verified hierarchy after the final source-backed correction.",
      },
  ]));
  return {
    schemaVersion: "8.0",
    identity: { internal: INTERNAL_IDENTITY, version: VERSION },
    evidenceOrigin,
    mode: "redesign",
    localeRequirements: { arabicRtl: true, englishLtr: true },
    baseline,
    candidates,
    inspection: {
      reviewerId: "independent-visual-reviewer",
      implementationOwnerId: "feature-implementation-owner",
      method: "Side-by-side comparison of baseline and target candidates at their declared native viewport sizes.",
      dimensions,
    },
    checks: [
      { id: "responsive-reflow", status: "pass", evidence: "Compact and regular target captures preserve content order through reflow." },
      { id: "rtl-ltr-composition", status: "pass", evidence: "Arabic RTL and English LTR target captures use authored directional composition." },
      { id: "contrast-hierarchy", status: "pass", evidence: "Light and dark target captures preserve semantic contrast and hierarchy." },
      { id: "reduce-motion-equivalence", status: "pass", evidence: "Static settled captures preserve the same causal outcome when motion is reduced." },
    ],
  };
}

function claim(value) {
  return { status: "observed", value, evidenceIds: [SOURCE_ID], reasoning: null };
}

function productDNA() {
  const values = {
    productPurpose: "Help pet guardians identify and complete the next due care action from current records.",
    primaryOutcome: "A guardian reaches the correct care destination while the selected pet identity remains stable.",
    dominantAction: "Open the next due task through the source-owned primary care action.",
    audienceContext: "Busy guardians check changing care obligations repeatedly in Arabic and English environments.",
    emotionalTone: "Calm reassurance supports urgent comprehension without theatrical decoration or clinical coldness.",
    brandTruth: "Verified pet identity and warm care language carry the product rather than generic visual prestige.",
    existingBehavior: "The established route owner preserves selection, restoration, permissions, analytics, and cancellation.",
    nativeExpectations: "Native navigation, controls, focus, scrolling, presentation, and dismissal remain platform consistent.",
    informationDensity: "One immediate care obligation leads, followed by bounded upcoming context and recovery information.",
    signatureOpportunity: "The selected pet identity can connect the due task to its detail without losing context.",
    localization: "Arabic RTL leads with authored composition while English LTR and mixed identifiers remain legible.",
    accessibility: "Semantic controls, VoiceOver order, AX5 reflow, contrast, and Reduce Motion preserve equivalent outcomes.",
    technicalConstraints: "Existing route, state, model, permission, persistence, and analytics owners cannot be replaced.",
  };
  assert.deepEqual(Object.keys(values), [...PRODUCT_DNA_FIELDS]);
  return {
    ...Object.fromEntries(PRODUCT_DNA_FIELDS.map((field) => [field, claim(values[field])])),
    constraints: [
      "Preserve the current target route and state owner across every visual change.",
      "Use only evidence-backed product data, localization, assets, and native controls.",
    ],
  };
}

const SIGNATURES = [
  {
    informationTopology: "A radial care rhythm groups obligations around the currently selected pet identity.",
    dominantRegion: "A living due-task pulse owns the first viewport and exposes one immediate care action.",
    navigationFocusModel: "Pet context remains fixed while task detail receives explicit native destination focus.",
    disclosureStrategy: "Upcoming obligations unfold progressively beneath the due task after deliberate disclosure.",
    signatureInteraction: "Scrubbing the bounded care rhythm previews scheduled tasks with a labeled button fallback.",
    motionModel: "Stable pet identity bridges pulse selection into detail using one interruptible spatial handoff.",
    stateRecoveryModel: "Inline care repair retains pet and task context across stale, denied, and retry states.",
    adaptationModel: "The orbit becomes a vertical care rail at compact width and a split rhythm when regular.",
  },
  {
    informationTopology: "A chronological evidence ledger orders completed and pending events along a vertical narrative.",
    dominantRegion: "Today's documented care chapter anchors reading before historical entries and future appointments.",
    navigationFocusModel: "Sequential headings move focus through dated evidence before opening a separate event destination.",
    disclosureStrategy: "Expandable chapters reveal clinical notes only after the guardian requests supporting detail.",
    signatureInteraction: "Pinning a meaningful event creates a persistent checkpoint with an accessible menu alternative.",
    motionModel: "Temporal insertion fades new evidence into the ledger without spatial travel or decorative bounce.",
    stateRecoveryModel: "A dated checkpoint restores failed synchronization beside the affected historical entry.",
    adaptationModel: "The ledger pages on phones and separates chronology from notes on wider presentations.",
  },
  {
    informationTopology: "A spatial provider map clusters reachable services by verified location and appointment availability.",
    dominantRegion: "The geographic service canvas leads while an anchored sheet summarizes the closest viable provider.",
    navigationFocusModel: "Map exploration and sheet traversal maintain separate focus regions with explicit transfer controls.",
    disclosureStrategy: "Distance and availability filters narrow results before provider details appear in the sheet.",
    signatureInteraction: "Dragging a service boundary recalculates reachable clinics with stepper and list alternatives.",
    motionModel: "Sheet elevation responds directly to the gesture while map markers remain stable and interruptible.",
    stateRecoveryModel: "Location correction offers manual area entry when permission, precision, or connectivity fails.",
    adaptationModel: "The compact bottom sheet becomes a persistent provider sidebar on regular-width layouts.",
  },
];

function concept(index) {
  const signature = SIGNATURES[index];
  const label = ["Care Rhythm", "Evidence Ledger", "Provider Field"][index];
  return {
    id: ["care-rhythm", "evidence-ledger", "provider-field"][index],
    name: label,
    composition: `${label} creates a product-specific attention order tied to the selected pet and current care outcome.`,
    interaction: `${label} keeps the dominant action reachable through native touch, keyboard, focus, and accessibility paths.`,
    states: `${label} defines loading, empty, stale, denied, offline, error, retry, partial, and success composition.`,
    accessibility: `${label} uses semantic controls, intentional reading order, AX5 reflow, and equivalent VoiceOver actions.`,
    rtlLocalization: `${label} authors Arabic RTL composition separately from English LTR and isolates mixed identifiers.`,
    performance: `${label} limits effects, retains stable identity, cancels work, and requires physical-device measurement.`,
    migration: `${label} preserves routes, callbacks, persistence, analytics, permissions, and the existing state owner.`,
    artDirection: `${label} derives its visual hierarchy from pet care evidence instead of transferable premium cards.`,
    typography: `${label} gives pet identity, care status, timestamps, and actions distinct semantic text roles.`,
    colorMaterial: `${label} reserves semantic care color for status while native materials separate controls from content.`,
    iconography: `${label} uses system symbols for standard actions and verified product artwork for pet identity.`,
    motionLanguage: `${label} expresses causality with bounded interruptible motion and a static Reduce Motion equivalent.`,
    adaptiveComposition: `${label} reflows hierarchy for compact width, regular width, keyboard, RTL, and AX5 text.`,
    structuralSignature: signature,
    signatureInteractions: [{
      behavior: signature.signatureInteraction,
      userValue: `The ${label} interaction connects verified care context to the guardian's next reachable outcome.`,
      fallback: "A labeled native control produces the same result without gesture or animated travel.",
      evidenceIds: [SOURCE_ID],
    }],
    antiGenericity: {
      productSpecificSignals: [
        { signal: `${label} exposes the verified pet identity owner in the primary hierarchy.`, evidenceIds: [SOURCE_ID] },
        { signal: `${label} binds its dominant action to the source-owned next due care task.`, evidenceIds: [SOURCE_ID] },
        { signal: `${label} preserves the existing route owner and recovery contract.`, evidenceIds: [SOURCE_ID] },
      ],
      genericPatternsRejected: [
        `${label} rejects an interchangeable metric card dashboard.`,
        `${label} rejects decorative glass pills without task meaning.`,
        `${label} rejects a gradient hero detached from care state.`,
      ],
      transplantTest: {
        otherProduct: "A generic personal finance spending dashboard with unrelated account goals.",
        failureReasons: [
          `${label} depends on pet identity rather than an interchangeable account avatar.`,
          `${label} depends on a due care action rather than a generic numerical metric.`,
          `${label} depends on the verified care route owner and recovery behavior.`,
        ],
      },
    },
    strengths: [
      `${label} establishes an unmistakable product-specific hierarchy.`,
      `${label} retains reachable recovery and native interaction semantics.`,
    ],
    risks: [`${label} requires representative care density during physical-device review.`],
    evidenceIds: [SOURCE_ID],
  };
}

function selection(concepts) {
  return {
    creativeAuthorId: "creative-director",
    assessmentReviewerId: "independent-concept-reviewer",
    implementationOwnerId: "feature-implementation-owner",
    criteriaFrozenBeforeConcepts: true,
    assessments: concepts.map((entry) => ({
      conceptId: entry.id,
      dimensions: Object.fromEntries(CONCEPT_ASSESSMENT_DIMENSIONS.map((dimension) => [dimension, {
        status: "pass",
        evidenceIds: [SOURCE_ID],
        observation: `${entry.name} passes ${dimension} against the verified target owner and bounded care outcome.`,
      }])),
    })),
    selectedConceptId: concepts[0].id,
    rejectedConcepts: [
      { conceptId: concepts[1].id, rationale: "The ledger preserves evidence but weakens immediate due-task priority." },
      { conceptId: concepts[2].id, rationale: "The provider map adds location complexity outside the dominant care outcome." },
    ],
    rationale: "Care Rhythm most directly connects pet identity, the due task, and the existing route owner.",
  };
}

function designDirection() {
  return {
    northStar: "A calm living care rhythm answers what matters now before exposing supporting detail.",
    signatureMoment: "The selected pet's due task connects into detail without losing identity, focus, or recovery.",
    hierarchy: "Pet identity and care urgency lead, followed by the reachable action and bounded context.",
    composition: "One due-task region anchors the viewport while supporting obligations follow a quiet rhythm.",
    typography: "Semantic text roles distinguish pet identity, care state, timing, evidence, and action.",
    colorMaterial: "Warm neutral surfaces and semantic care accents reserve native material for controls and navigation.",
    iconography: "System symbols communicate standard actions while verified pet imagery owns product identity.",
    interaction: "The due task remains a labeled native control with accessible gesture and keyboard alternatives.",
    motion: "One interruptible identity handoff explains selection while static equivalence preserves reduced motion.",
    hapticsAudio: "A restrained success haptic follows persisted completion and no audio carries exclusive meaning.",
    copyTone: "Arabic-first care language remains short, reassuring, precise, and action oriented.",
    adaptation: "Hierarchy reflows across compact, regular, RTL, keyboard, and AX5 contexts instead of scaling.",
    antiGoals: [
      "Avoid an interchangeable metrics dashboard without care meaning.",
      "Avoid decorative glass surfaces that obscure control hierarchy.",
      "Avoid continuous ornamental motion around the selected pet.",
    ],
    approvedPrimitives: [
      "Use a native navigation destination owned by the current route.",
      "Use semantic buttons with system focus and activation behavior.",
      "Use the verified project pet image while retaining accessible text.",
    ],
    evidenceIds: [SOURCE_ID],
  };
}

function motionContract(source) {
  return {
    schemaVersion: "8.0",
    mode: "redesign",
    decision: "transition",
    trigger: {
      event: "The guardian opens the next due care task from the selected pet context.",
      modality: "touch",
      frequency: "occasional",
      estimatedUsesPerDay: 4,
      userInitiated: true,
    },
    intent: {
      purpose: "spatial-continuity",
      userBenefit: "Keep selected pet identity visible while the care task becomes the active destination.",
      causalStory: "The selected due task remains the source of the detail destination and its recovery path.",
      attentionCost: "low",
      attentionCostRationale: "One bounded handoff follows the guardian's explicit selection without delaying controls.",
      spatial: true,
      decorative: false,
    },
    phases: [{
      id: "connect",
      intent: "Carry stable pet and task identity into the existing detail destination.",
      owner: "CareDetailMotionOwner",
      startCondition: "The route owner commits the selected stable care task identifier.",
      completionCondition: "The detail destination settles and receives accessibility focus.",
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
      interruptionBehavior: "Retarget from the currently rendered state without restarting the transition.",
      reversible: true,
      reversalBehavior: "Interactive dismissal returns continuously toward the selected source task.",
      cancellationBehavior: "Restore source focus and suppress duplicate route analytics after cancellation.",
      completionState: "No transient animation-only state remains after the destination settles.",
      interactionDuringMotion: "Dismissal remains available and the dominant care action is never delayed.",
    },
    lifecycle: {
      startsWhen: "The current route owner commits the task detail transition.",
      stopsWhen: "The transition settles, cancels, disappears, or enters the background.",
      stopsOnDisappear: true,
      stopsOnBackground: true,
      staticAlternative: "Present detail immediately with the same pet identity, task state, and focus outcome.",
    },
    accessibility: {
      reduceMotionStrategy: "cross-fade",
      equivalentMeaning: "Pet and task identity remain explicit without spatial movement between destinations.",
      liveChangeHandling: "Observe the environment value and safely retarget any active transition.",
      haptics: {
        used: false,
        purpose: "Navigation meaning does not require a haptic cue.",
        meaningIndependent: true,
        fallback: "Visual, textual, focus, and accessibility states remain complete.",
      },
      audio: {
        used: false,
        purpose: "Navigation meaning does not require an audio cue.",
        meaningIndependent: true,
        fallback: "Visual, textual, focus, and accessibility states remain complete.",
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
        rationale: "A short bounded handoff maintains response across the measured transition distance.",
      },
      easingHypothesis: {
        family: "ease-out",
        parameters: "target-owned native ease-out curve",
        rationale: "The destination responds immediately and settles without ornamental overshoot.",
      },
      springHypothesis: {
        used: false,
        parameters: null,
        rationale: "No direct manipulation or measured release velocity requires a spring.",
      },
      identityHypothesis: {
        stable: true,
        key: "careTask.id",
        rationale: "Both transition endpoints bind to the same source-backed care task identifier.",
      },
      performanceHypothesis: {
        animatedProperties: ["transform", "opacity"],
        continuousWork: false,
        lifecycleBound: true,
        expectedFrameBudget: "Measure against the physically connected target device refresh cadence.",
        measurementPlan: "Capture frame pacing during start, interruption, reversal, and completion with representative care content.",
        expensiveEffects: [],
      },
    },
    sourceEvidence: [{
      id: source.id,
      locator: `${source.path}:${source.locator.startLine}-${source.locator.endLine}`,
      sha256: source.sha256,
      observation: source.observation,
    }],
  };
}

function redesignDirection(source, visualFile) {
  const concepts = [concept(0), concept(1), concept(2)];
  return {
    schemaVersion: "8.0",
    identity: identity(),
    targetBinding: targetBinding(),
    scope: scope("redesign", true),
    sourceEvidence: [source],
    productDNA: productDNA(),
    perceptualAutopsy: Object.fromEntries(PERCEPTUAL_AUTOPSY_DIMENSIONS.map((dimension) => [dimension, {
      status: "observed",
      captureIds: ["baseline-ar-ready"],
      regions: [{ captureId: "baseline-ar-ready", x: 0.05, y: 0.08, width: 0.9, height: 0.25 }],
      observation: `The baseline capture exposes a concrete ${dimension} weakness in the current care hierarchy.`,
      userImpact: `The observed ${dimension} weakness slows recognition of the next due care action.`,
      designResponse: `The selected direction corrects ${dimension} while preserving route and state ownership.`,
    }])),
    concepts,
    selection: selection(concepts),
    designDirection: designDirection(),
    motionContract: motionContract(source),
    firstRenderReview: {
      iterationCount: 1,
      visualReview: { bundlePath: visualFile.relative, bundleSha256: visualFile.sha256 },
    },
    modeDeliverable: null,
  };
}

async function setupReview(t, options = {}) {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-v8-creative-review-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const source = await writeSource(root, options.sourcePath);
  const direction = reviewDirection(source);
  const directionPath = options.directionPath ?? "creative/direction.json";
  await writeJson(root, directionPath, direction);
  return { root, source, direction, directionPath };
}

async function setupRedesign(t, evidenceOrigin = "target") {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-v8-creative-redesign-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const source = await writeSource(root);
  const visual = await createVisualReview(root, evidenceOrigin);
  const visualFile = await writeJson(root, "reviews/visual-review.json", visual);
  const direction = redesignDirection(source, visualFile);
  const directionPath = "creative/redesign.json";
  await writeJson(root, directionPath, direction);
  return { root, source, visual, visualFile, direction, directionPath };
}

test("resolves every source and host binding before making a review workflow eligible", async (t) => {
  const fixture = await setupReview(t);
  const result = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust(),
  });
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.structurallyValid, true);
  assert.equal(result.sourceResolved, true);
  assert.equal(result.targetBindingVerified, true);
  assert.equal(result.visualRequired, false);
  assert.equal(result.visualResolved, true);
  assert.equal(result.workflowEligible, true);
  assert.equal(result.firstPassReady, true);
  assert.equal(result.targetCertified, false);
  assert.deepEqual(result.resolvedSourceIds, [SOURCE_ID]);
  assert.match(result.direction.sha256, /^[a-f0-9]{64}$/u);
});

test("requires an exact host-trusted creative mode and material-change binding", async (t) => {
  const fixture = await setupReview(t);
  const missingScope = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust("target", null),
  });
  assert.equal(missingScope.valid, false);
  assert.equal(missingScope.targetBindingVerified, false);
  assert.equal(missingScope.workflowEligible, false);
  assert.ok(missingScope.errors.some((entry) => /expectedCreativeScope is required/u.test(entry)));

  const downgraded = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust("target", { mode: "redesign", materialChange: true }),
  });
  assert.equal(downgraded.valid, false);
  assert.equal(downgraded.targetBindingVerified, false);
  assert.equal(downgraded.workflowEligible, false);
  assert.ok(downgraded.errors.some((entry) => /scope\.mode.*expectedCreativeScope/u.test(entry)));
  assert.ok(downgraded.errors.some((entry) => /scope\.materialChange.*expectedCreativeScope/u.test(entry)));

  const trusted = hostTrust();
  assert.equal(Object.isFrozen(trusted.expectedCreativeScope), true);
  assert.throws(() => hostTrust("target", { mode: "review", materialChange: false, extra: true }), /exactly/u);
});

test("rejects verifier output from any visual bundle snapshot other than the one inspected", () => {
  const snapshot = {
    relativePath: "reviews/visual-review.json",
    sha256: "a".repeat(64),
    bytes: 1024,
  };
  const report = {
    valid: true,
    bundle: { path: snapshot.relativePath, sha256: snapshot.sha256, bytes: snapshot.bytes },
    captureIds: ["baseline", "candidate"],
  };
  assert.equal(visualVerificationMatchesSnapshot(snapshot, report, ["baseline", "candidate"]), true);
  for (const bundle of [
    { ...report.bundle, path: "reviews/substituted.json" },
    { ...report.bundle, sha256: "b".repeat(64) },
    { ...report.bundle, bytes: report.bundle.bytes + 1 },
  ]) {
    assert.equal(visualVerificationMatchesSnapshot(snapshot, { ...report, bundle }, report.captureIds), false);
  }
  assert.equal(visualVerificationMatchesSnapshot(snapshot, report, ["baseline", "substituted-candidate"]), false);
});

test("fails closed on missing, tampered, and traversal-resolved source or direction bytes", async (t) => {
  const fixture = await setupReview(t);
  await writeFile(path.join(fixture.root, ...fixture.source.path.split("/")), "tampered source bytes\n");
  const tampered = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust(),
  });
  assert.equal(tampered.valid, false);
  assert.equal(tampered.sourceResolved, false);
  assert.ok(tampered.errors.some((entry) => /hash mismatch|byte count mismatch/u.test(entry)));

  const missing = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: "creative/missing.json",
    hostTrust: hostTrust(),
  });
  assert.equal(missing.valid, false);
  assert.equal(missing.workflowEligible, false);

  const traversal = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: "../creative/direction.json",
    hostTrust: hostTrust(),
  });
  assert.equal(traversal.valid, false);
  assert.ok(traversal.errors.some((entry) => /traversal/u.test(entry)));
});

test("rejects replayed target bindings, one-character filler, and target fixture paths", async (t) => {
  const fixture = await setupReview(t);
  fixture.direction.targetBinding.subjectSha256 = "e".repeat(64);
  fixture.direction.scope.targetSha256 = "e".repeat(64);
  await writeJson(fixture.root, fixture.directionPath, fixture.direction);
  const replayed = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust(),
  });
  assert.equal(replayed.valid, false);
  assert.equal(replayed.targetBindingVerified, false);
  assert.ok(replayed.errors.some((entry) => /does not match host trust/u.test(entry)));

  fixture.direction.targetBinding = targetBinding();
  fixture.direction.scope.targetSha256 = SUBJECT_SHA;
  fixture.direction.scope.platform = "macos";
  await writeJson(fixture.root, fixture.directionPath, fixture.direction);
  const crossPlatformReplay = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust(),
  });
  assert.equal(crossPlatformReplay.valid, false);
  assert.equal(crossPlatformReplay.targetBindingVerified, false);
  assert.equal(crossPlatformReplay.workflowEligible, false);
  assert.ok(crossPlatformReplay.errors.some((entry) => /scope\.platform.*host-trusted target device platform/u.test(entry)));

  fixture.direction.scope.platform = "ios";
  fixture.direction.modeDeliverable.summary = "x";
  await writeJson(fixture.root, fixture.directionPath, fixture.direction);
  const filler = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust(),
  });
  assert.equal(filler.structurallyValid, false);
  assert.equal(filler.workflowEligible, false);

  const fixturePath = await setupReview(t, { directionPath: "fixtures/direction.json" });
  const mislabeled = await verifyCreativeDirectionBundle({
    evidenceRoot: fixturePath.root,
    directionPath: fixturePath.directionPath,
    hostTrust: hostTrust(),
  });
  assert.equal(mislabeled.valid, false);
  assert.ok(mislabeled.errors.some((entry) => /fixture, mock, sample, or demo path/u.test(entry)));
});

test("resolves target-origin visual files structurally but blocks self-declared capture and reviewer provenance", async (t) => {
  const fixture = await setupRedesign(t);
  const result = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust("target", { mode: "redesign", materialChange: true }),
  });
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.visualRequired, true);
  assert.equal(result.structuralVisualReady, true);
  assert.equal(result.visualFilesResolved, true);
  assert.equal(result.visualResolved, false);
  assert.equal(result.visualTargetProvenanceVerified, false);
  assert.equal(result.reviewerProvenanceVerified, false);
  assert.equal(result.visualReview.evidenceOrigin, "target");
  assert.equal(result.visualReview.structuralVisualReady, true);
  assert.equal(result.visualReview.visualReady, false);
  assert.equal(result.visualReview.certificationEligible, false);
  assert.equal(result.visualReview.sha256, fixture.visualFile.sha256);
  assert.ok(result.visualReview.captureIds.includes("baseline-ar-ready"));
  assert.deepEqual(result.visualReview.baselineIds, ["baseline-ar-ready"]);
  assert.equal(result.workflowEligible, false);
  assert.equal(result.firstPassReady, false);
  assert.ok(result.workflowBlockers.some((entry) => /target device provenance/u.test(entry)));
  assert.ok(result.workflowBlockers.some((entry) => /reviewer provenance/u.test(entry)));
  assert.equal(result.hostExpectedDevice.platform, "ios");
  assert.equal(result.hostExpectedDevice.kind, "physical");
  assert.equal(result.targetCertified, false);
});

test("rejects rogue nested motion evidence outside the canonical Creative source set", async (t) => {
  const fixture = await setupRedesign(t);
  fixture.direction.motionContract.sourceEvidence[0].id = "rogue-motion-source";
  await writeJson(fixture.root, fixture.directionPath, fixture.direction);
  const result = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust("target", { mode: "redesign", materialChange: true }),
  });
  assert.equal(result.valid, false);
  assert.equal(result.structurallyValid, false);
  assert.equal(result.workflowEligible, false);
  assert.ok(result.errors.some((error) => error.includes("canonical top-level Creative source evidence ID")));
});

test("rejects visual hash tampering, dangling autopsy captures, traversal, and fixture visual evidence", async (t) => {
  const hashFixture = await setupRedesign(t);
  hashFixture.direction.firstRenderReview.visualReview.bundleSha256 = "0".repeat(64);
  await writeJson(hashFixture.root, hashFixture.directionPath, hashFixture.direction);
  const badHash = await verifyCreativeDirectionBundle({
    evidenceRoot: hashFixture.root,
    directionPath: hashFixture.directionPath,
    hostTrust: hostTrust("target", { mode: "redesign", materialChange: true }),
  });
  assert.equal(badHash.valid, false);
  assert.equal(badHash.visualResolved, false);
  assert.ok(badHash.errors.some((entry) => /visual bundle SHA-256/u.test(entry)));

  const captureFixture = await setupRedesign(t);
  captureFixture.direction.perceptualAutopsy.attentionOrder.captureIds = ["invented-capture"];
  captureFixture.direction.perceptualAutopsy.attentionOrder.regions[0].captureId = "invented-capture";
  await writeJson(captureFixture.root, captureFixture.directionPath, captureFixture.direction);
  const danglingCapture = await verifyCreativeDirectionBundle({
    evidenceRoot: captureFixture.root,
    directionPath: captureFixture.directionPath,
    hostTrust: hostTrust("target", { mode: "redesign", materialChange: true }),
  });
  assert.equal(danglingCapture.valid, false);
  assert.ok(danglingCapture.errors.some((entry) => /invented-capture.*absent/u.test(entry)));

  const traversalFixture = await setupRedesign(t);
  traversalFixture.direction.firstRenderReview.visualReview.bundlePath = "../reviews/visual-review.json";
  await writeJson(traversalFixture.root, traversalFixture.directionPath, traversalFixture.direction);
  const traversal = await verifyCreativeDirectionBundle({
    evidenceRoot: traversalFixture.root,
    directionPath: traversalFixture.directionPath,
    hostTrust: hostTrust("target", { mode: "redesign", materialChange: true }),
  });
  assert.equal(traversal.valid, false);
  assert.ok(traversal.errors.some((entry) => /traversal/u.test(entry)));

  const fixtureVisual = await setupRedesign(t, "fixture");
  const mislabeled = await verifyCreativeDirectionBundle({
    evidenceRoot: fixtureVisual.root,
    directionPath: fixtureVisual.directionPath,
    hostTrust: hostTrust("target", { mode: "redesign", materialChange: true }),
  });
  assert.equal(mislabeled.valid, false);
  assert.equal(mislabeled.workflowEligible, false);
  assert.ok(mislabeled.errors.some((entry) => /fixture evidence is forbidden/u.test(entry)));
});

test("rejects target source evidence placed in a fixture tree and synthetic trust never unlocks workflow", async (t) => {
  const fixture = await setupReview(t, { sourcePath: "fixtures/FeatureView.swift" });
  const target = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust(),
  });
  assert.equal(target.valid, false);
  assert.ok(target.errors.some((entry) => /target evidence must not use a fixture/u.test(entry)));

  const synthetic = await verifyCreativeDirectionBundle({
    evidenceRoot: fixture.root,
    directionPath: fixture.directionPath,
    hostTrust: hostTrust("synthetic-test"),
  });
  assert.equal(synthetic.valid, true, synthetic.errors.join("\n"));
  assert.equal(synthetic.synthetic, true);
  assert.equal(synthetic.workflowEligible, false);
  assert.equal(synthetic.targetCertified, false);
  assert.ok((await readFile(path.join(fixture.root, fixture.directionPath))).length > 0);
});

test("V8 adaptive invention shares Creative concepts, resolves current sources and preserves visual trust gates", async (t) => {
  const fixture = await setupRedesign(t);
  const direction = fixture.direction;
  direction.concepts = direction.concepts.slice(0, 2);
  const ids = direction.concepts.map((entry) => entry.id);
  direction.selection.assessments = direction.selection.assessments.filter((entry) => ids.includes(entry.conceptId));
  direction.selection.rejectedConcepts = direction.selection.rejectedConcepts.filter((entry) => ids.includes(entry.conceptId));
  for (const entry of direction.concepts) {
    entry.invention = inventionDetails(entry.id);
    entry.invention.mechanisms[0].sourceEvidenceIds = [SOURCE_ID];
  }
  direction.invention = {
    request: inventionRequest({ target: direction.scope.target, purpose: direction.productDNA.productPurpose.value,
      primaryOutcome: direction.productDNA.primaryOutcome.value, sourceEvidenceIds: [SOURCE_ID], budgetMinutes: 60 }),
    explorationLog: [{ round: 1, conceptIds: ids, marginalValue: "low", unresolvedQuestions: [],
      rationale: "The source-backed due-task direction resolves the care outcome; extra surface variants add no distinct mechanism." }],
  };
  direction.firstRenderReview.iterationCount = 3;
  const structure = verifyCreativeDirection(direction);
  assert.equal(structure.valid, true, structure.errors.join("\n"));
  assert.equal(structure.creativeSystem, "ADAPTIVE_INVENTION");
  assert.equal(structure.inventionReport.readyForImplementation, true);
  await writeJson(fixture.root, fixture.directionPath, direction);
  const resolved = await verifyCreativeDirectionBundle({ evidenceRoot: fixture.root, directionPath: fixture.directionPath,
    hostTrust: hostTrust("target", { mode: "redesign", materialChange: true }) });
  assert.equal(resolved.valid, true, resolved.errors.join("\n"));
  assert.equal(resolved.sourceResolved, true);
  assert.equal(resolved.workflowEligible, false);
  assert.equal(resolved.targetCertified, false);
  direction.invention.request.target = "Sources/Another/UnrelatedView.swift";
  assert.equal(verifyCreativeDirection(direction).valid, false);
});
