import assert from "node:assert/strict";
import test from "node:test";

import {
  STUDIO_MUTATING_MODES,
  STUDIO_READ_ONLY_MODES,
  verifyStudioDelivery,
} from "../src/core/studio-delivery.mjs";
import {
  NATIVE_UX_DOMAIN_CONTRACTS,
  NATIVE_UX_DOMAINS,
} from "../src/core/native-ux-contract.mjs";
import { IDENTITY } from "../src/core/identity.mjs";

const HASH_CHARACTERS = Object.freeze(["a", "b", "c", "d", "e", "f", "1", "2", "3", "4", "5"]);
const PROMPT_HASH = "6".repeat(64);
const TARGET_HASH = "7".repeat(64);
const WORKTREE_HASH = "8".repeat(64);
const REPOSITORY_COMMIT = "abc123";

function studioSource(domain, index) {
  return {
    id: `source-${index + 1}`,
    authority: "target-source",
    path: `Sources/Unresolved/${domain}.swift`,
    sha256: HASH_CHARACTERS[index].repeat(64),
    bytes: 2_000 + index,
    locator: { startLine: index + 1, endLine: index + 40 },
    excerptSha256: "9".repeat(64),
    observation: `The declared ${domain} source records the live owner and reachable behavior for this target-specific Studio contract.`,
  };
}

function nativeSource(domain, index) {
  const source = studioSource(domain, index);
  return {
    id: source.id,
    path: source.path,
    sha256: source.sha256,
    bytes: source.bytes,
    locator: `lines ${source.locator.startLine}-${source.locator.endLine}`,
    observation: source.observation,
  };
}

function observedClaim(domain, claim, evidenceId) {
  return {
    status: "observed",
    value: `The ${claim} decision for ${domain} is explicitly owned by the declared target implementation and reachable route.`,
    evidenceIds: [evidenceId],
    reasoning: null,
  };
}

function applicableDomain(domain, index) {
  const definition = NATIVE_UX_DOMAIN_CONTRACTS[domain];
  const evidenceId = `source-${index + 1}`;
  return {
    applicability: "applicable",
    claims: Object.fromEntries(definition.requiredClaims.map((claim) => [
      claim,
      observedClaim(domain, claim, evidenceId),
    ])),
    safetyChecks: Object.fromEntries(definition.requiredSafetyChecks.map((check) => [
      check,
      {
        status: "pass",
        evidenceIds: [evidenceId],
        observation: `The ${check} invariant for ${domain} is satisfied by the cited owner and reachable source path.`,
      },
    ])),
    verification: {
      status: "verified",
      method: "source-audit",
      evidenceIds: [evidenceId],
      observation: `The ${domain} decisions were compared with the declared target source and its reachable integration owner.`,
    },
    notApplicable: null,
  };
}

function nativeUXContract() {
  return {
    schemaVersion: "8.0",
    target: {
      id: "PurePetsCareFeature",
      platform: "ios",
      deploymentTarget: "18.0",
    },
    sourceEvidence: NATIVE_UX_DOMAINS.map(nativeSource),
    domains: Object.fromEntries(NATIVE_UX_DOMAINS.map((domain, index) => [
      domain,
      applicableDomain(domain, index),
    ])),
  };
}

function creativeScope(mode) {
  return {
    mode,
    target: "PurePetsCareFeature",
    runId: `studio-${mode}-run`,
    promptSha256: PROMPT_HASH,
    targetSha256: TARGET_HASH,
    repositoryCommit: REPOSITORY_COMMIT,
    worktreeSha256: WORKTREE_HASH,
    platform: "ios",
    materialChange: false,
    creativeAuthorId: `${mode}-creative-owner`,
    implementationOwnerId: "studio-implementation-owner",
  };
}

function motionDeleteContract() {
  const canonicalSource = studioSource(NATIVE_UX_DOMAINS[0], 0);
  return {
    schemaVersion: "8.0",
    mode: "animate",
    decision: "delete",
    trigger: {
      event: "A repeated keyboard selection command updates the current care item.",
      modality: "keyboard",
      frequency: "high-frequency",
      estimatedUsesPerDay: 140,
      userInitiated: true,
    },
    intent: {
      purpose: "none",
      userBenefit: "Remove latency and attention cost from a frequently repeated keyboard action.",
      causalStory: "The selected state updates immediately without animated spatial travel or delayed feedback.",
      attentionCost: "none",
      attentionCostRationale: "Deleting the animation leaves no visual attention tax on repeated input.",
      spatial: false,
      decorative: false,
    },
    phases: [],
    ownership: {
      stateOwner: "CareSelectionStore",
      animationOwner: "NoAnimationOwner",
      singleOwner: true,
    },
    interaction: {
      interruptible: false,
      interruptionBehavior: "No animation exists to interrupt because the state update is immediate.",
      reversible: false,
      reversalBehavior: "The next keyboard input changes selection directly without animated reversal.",
      cancellationBehavior: "Cancellation preserves the previously committed selection and focus state.",
      completionState: "The selected care identity and focus are immediately stable after input.",
      interactionDuringMotion: "No motion blocks or delays any subsequent keyboard or accessibility action.",
    },
    lifecycle: {
      startsWhen: "No animation starts when the repeated selection command is received.",
      stopsWhen: "No animation lifecycle exists after the direct state update completes.",
      stopsOnDisappear: true,
      stopsOnBackground: true,
      staticAlternative: "The immediate selected state is the complete static and accessible presentation.",
    },
    accessibility: {
      reduceMotionStrategy: "not-applicable",
      equivalentMeaning: "The static selected state exposes identical text, focus, and semantic meaning.",
      liveChangeHandling: "A preference change requires no retargeting because no animation is active.",
      haptics: {
        used: false,
        purpose: "No haptic is needed for repeated selection state meaning.",
        meaningIndependent: true,
        fallback: "Selection remains explicit through focus, text, and semantic control state.",
      },
      audio: {
        used: false,
        purpose: "No audio is needed for repeated selection state meaning.",
        meaningIndependent: true,
        fallback: "Selection remains explicit through focus, text, and semantic control state.",
      },
    },
    mechanics: {
      mechanism: "none",
      valueScope: [],
      broadImplicitAnimation: false,
      loop: "none",
      timingHypothesis: {
        kind: "none",
        durationMs: null,
        rationale: "No timing mechanism remains after deleting the repeated-input animation.",
      },
      easingHypothesis: {
        family: "none",
        parameters: "not applicable after deletion",
        rationale: "No interpolation remains after deleting the repeated-input animation.",
      },
      springHypothesis: {
        used: false,
        parameters: null,
        rationale: "No spring is appropriate for an immediate repeated keyboard state update.",
      },
      identityHypothesis: {
        stable: true,
        key: "careItem.id",
        rationale: "The immediate state update retains the source-backed domain identifier.",
      },
      performanceHypothesis: {
        animatedProperties: [],
        continuousWork: false,
        lifecycleBound: true,
        expectedFrameBudget: "No animation frame budget is consumed by the immediate state update.",
        measurementPlan: "Verify on the required device that repeated input changes state without animation transactions.",
        expensiveEffects: [],
      },
    },
    sourceEvidence: [{
      id: canonicalSource.id,
      locator: `${canonicalSource.path}:${canonicalSource.locator.startLine}-${canonicalSource.locator.endLine}`,
      sha256: canonicalSource.sha256,
      observation: canonicalSource.observation,
    }],
  };
}

function creativeDirection(mode) {
  const reviewMode = ["review", "audit"].includes(mode);
  const scope = creativeScope(mode);
  return {
    schemaVersion: "8.0",
    identity: {
      internal: IDENTITY.internal,
      visible: IDENTITY.visible,
      version: IDENTITY.version,
    },
    targetBinding: {
      runId: scope.runId,
      promptSha256: scope.promptSha256,
      subjectSha256: scope.targetSha256,
      repositoryCommit: scope.repositoryCommit,
      worktreeSha256: scope.worktreeSha256,
    },
    scope,
    sourceEvidence: NATIVE_UX_DOMAINS.map(studioSource),
    productDNA: null,
    perceptualAutopsy: null,
    concepts: null,
    selection: null,
    designDirection: null,
    motionContract: mode === "animate" ? motionDeleteContract() : null,
    firstRenderReview: null,
    modeDeliverable: reviewMode ? {
      summary: `The ${mode} delivery records evidence-bound findings without redesign concepts, Product DNA, or implementation claims.`,
      findings: [`The ${mode} surface preserves its current owner while unresolved runtime behavior remains explicitly outside structural proof.`],
      evidenceIds: ["source-1"],
      proofBoundary: "This read-only deliverable reports structure and declared evidence references without implementing or certifying the target.",
    } : null,
  };
}

function reachability() {
  return {
    completenessRationale: "The exact state list comes from the declared route, state owner, error branch, and successful completion paths for this target.",
    enumerationSourceEvidenceIds: ["source-1", "source-2"],
    states: [
      {
        id: "loading-care-data",
        reachable: true,
        entryCondition: "The screen owner starts its declared asynchronous care-data request before retained content exists.",
        owner: "CareFeatureStore owns loading state and cancellation for this request lifecycle.",
        rationale: "The cited asynchronous owner exposes a reachable loading branch before data completion.",
        sourceEvidenceIds: ["source-2"],
      },
      {
        id: "care-data-success",
        reachable: true,
        entryCondition: "The declared request succeeds with at least one current care item for the selected pet.",
        owner: "CareFeatureStore owns the successful content and selected stable item identity.",
        rationale: "The cited source routes successful data into the primary reachable care experience.",
        sourceEvidenceIds: ["source-1"],
      },
      {
        id: "scroll-restoration",
        reachable: false,
        entryCondition: null,
        owner: null,
        rationale: "The frozen target contains no scroll container, stored position, or route capable of restoring scroll state.",
        sourceEvidenceIds: ["source-4"],
      },
    ],
  };
}

function stateMatrix() {
  return [
    {
      stateId: "loading-care-data",
      status: "pass",
      entry: "Enter when the declared care-data request begins without retained content on screen.",
      experience: "A semantic progress state preserves navigation and communicates that current care information is loading.",
      recovery: "Cancellation or failure exits loading through the declared recoverable state without stale completion.",
      verificationMethod: "Exercise the asynchronous owner on the required physical device with representative care data.",
      sourceEvidenceIds: ["source-2"],
      runtimeEvidenceIds: ["runtime-loading-video"],
      blocker: null,
      notApplicableReason: null,
    },
    {
      stateId: "care-data-success",
      status: "pass",
      entry: "Enter when the declared request returns a current care item for the selected stable pet identity.",
      experience: "The dominant care outcome, current status, and primary action remain visible and semantically reachable.",
      recovery: "A subsequent refresh retains stable content until replacement data is safely committed by its owner.",
      verificationMethod: "Capture the successful task path on the required physical device in the declared target configuration.",
      sourceEvidenceIds: ["source-1"],
      runtimeEvidenceIds: ["runtime-success-video"],
      blocker: null,
      notApplicableReason: null,
    },
    {
      stateId: "scroll-restoration",
      status: "not-applicable",
      entry: "No route enters this state because the declared target contains no scroll position owner.",
      experience: "The static target remains fully operable without a scroll container or restorable scroll position.",
      recovery: "No scroll recovery is needed because no reachable interaction can create or lose scroll position.",
      verificationMethod: "Inspect the cited target hierarchy and route owner for any reachable scroll container or stored position.",
      sourceEvidenceIds: ["source-4"],
      runtimeEvidenceIds: [],
      blocker: null,
      notApplicableReason: "The cited target hierarchy has no reachable scroll container, scroll owner, or restoration path.",
    },
  ];
}

function handoff(mode) {
  const mutating = STUDIO_MUTATING_MODES.includes(mode);
  return {
    mode,
    targetIdentity: {
      requestSha256: PROMPT_HASH,
      repositoryCommit: REPOSITORY_COMMIT,
      worktreeSha256: WORKTREE_HASH,
      platform: "ios",
      deploymentTarget: "18.0",
      scope: "The bounded PurePets care feature and its directly connected native state owners.",
      devices: ["The required connected physical iPhone target remains the native runtime authority."],
    },
    summary: `The ${mode} Studio envelope binds its deliverable to exact source, reachability, state, UX, and independent-proof owners.`,
    behaviorLedgerId: mutating ? `behavior-ledger-${mode}` : null,
    changedFiles: mutating ? [{ path: "Sources/CareFeature.swift", sha256: "b".repeat(64) }] : [],
    sourceEvidenceIds: ["source-1", "source-2"],
    implementationOwnerId: "studio-implementation-owner",
    proofOwnerId: "independent-studio-proof-owner",
    evidenceIds: ["declared-studio-evidence-bundle"],
    blockers: ["Declared source paths and runtime evidence still require independent byte resolution and native verification."],
    verdict: "BLOCKED/UNVERIFIED",
  };
}

function delivery(mode = "review") {
  const scope = creativeScope(mode);
  delete scope.creativeAuthorId;
  return {
    schemaVersion: "8.0",
    identity: { ...IDENTITY },
    scope,
    sourceEvidence: NATIVE_UX_DOMAINS.map(studioSource),
    creativeDirection: creativeDirection(mode),
    nativeUXContract: nativeUXContract(),
    reachability: reachability(),
    stateMatrix: stateMatrix(),
    handoff: handoff(mode),
  };
}

test("accepts animate delete with zero phases without inheriting redesign concepts or visual review", () => {
  const candidate = delivery("animate");
  const result = verifyStudioDelivery(candidate);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(candidate.creativeDirection.productDNA, null);
  assert.equal(candidate.creativeDirection.concepts, null);
  assert.equal(candidate.creativeDirection.firstRenderReview, null);
  assert.equal(candidate.creativeDirection.motionContract.decision, "delete");
  assert.deepEqual(candidate.creativeDirection.motionContract.phases, []);
  assert.equal(result.creativeDirection.requirements.concepts, 0);
  assert.equal(result.targetReadyForProof, false);
  assert.equal(result.targetCertified, false);
});

test("rejects motion evidence that drifts from Creative canonical source records", () => {
  const candidate = delivery("animate");
  candidate.creativeDirection.motionContract.sourceEvidence[0].sha256 = "f".repeat(64);
  const result = verifyStudioDelivery(candidate);
  assert.equal(result.valid, false);
  assert.equal(result.targetReadyForProof, false);
  assert.ok(result.errors.some((error) => error.includes("canonical source file SHA-256")));
});

test("accepts review and audit envelopes without Product DNA or redesign deliverables", () => {
  for (const mode of ["review", "audit"]) {
    const candidate = delivery(mode);
    const result = verifyStudioDelivery(candidate);
    assert.equal(result.valid, true, `${mode}: ${result.errors.join("\n")}`);
    assert.equal(candidate.creativeDirection.productDNA, null);
    assert.equal(candidate.creativeDirection.designDirection, null);
    assert.equal(candidate.creativeDirection.motionContract, null);
    assert.equal(result.creativeDirection.requirements.productDNA, false);
    assert.equal(result.creativeDirection.requirements.visualReview, false);
    assert.equal(result.targetReadyForProof, false);
    assert.equal(result.targetCertified, false);
    assert.equal(STUDIO_READ_ONLY_MODES.includes(mode), true);
  }
});

test("treats structurally valid fake paths as unresolved declarations and never proof readiness", () => {
  const candidate = delivery("review");
  assert.ok(candidate.sourceEvidence.every((entry) => entry.path.startsWith("Sources/Unresolved/")));
  const result = verifyStudioDelivery(candidate);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.sourceEvidenceResolved, false);
  assert.equal(result.requiresSourceResolution, true);
  assert.equal(result.nativeUXContract.structurallyReadyForStudio, true);
  assert.equal(result.nativeUXContract.readyForStudio, false);
  assert.equal(result.nativeUXStructurallyReady, true);
  assert.equal(result.nativeUXReadyForStudio, false);
  assert.equal(result.workflowEligible, false);
  assert.equal(result.targetReadyForProof, false);
  assert.ok(result.certificationBlockers.some((blocker) => blocker.includes("filesystem bytes")));
  assert.ok(result.certificationBlockers.some((blocker) => blocker.includes("Native UX source evidence and target binding")));
});

test("rejects an all-not-applicable reachability and state matrix", () => {
  const candidate = delivery("review");
  candidate.reachability.states.forEach((state) => {
    state.reachable = false;
    state.entryCondition = null;
    state.owner = null;
    state.rationale = `The declared source is claimed to make ${state.id} unreachable for this target.`;
  });
  candidate.stateMatrix.forEach((state) => {
    state.status = "not-applicable";
    state.runtimeEvidenceIds = [];
    state.blocker = null;
    state.notApplicableReason = `The delivery claims ${state.stateId} has no reachable entry in the declared source graph.`;
  });
  const result = verifyStudioDelivery(candidate);
  assert.equal(result.valid, false);
  assert.equal(result.targetReadyForProof, false);
  assert.ok(result.errors.some((error) => error.includes("every declared state unreachable")));
  assert.ok(result.errors.some((error) => error.includes("every declared state not-applicable")));
});

test("rejects missing changed-file hashes in a mutating animate handoff", () => {
  const candidate = delivery("animate");
  delete candidate.handoff.changedFiles[0].sha256;
  const result = verifyStudioDelivery(candidate);
  assert.equal(result.valid, false);
  assert.equal(result.targetReadyForProof, false);
  assert.ok(result.errors.some((error) => error.includes("changedFiles[0] fields must be exactly")));
});

test("requires the state matrix to exactly follow reachability and permits N/A only for source-backed unreachable states", () => {
  const missing = delivery("review");
  missing.stateMatrix.pop();
  let result = verifyStudioDelivery(missing);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("exactly one row")));

  const falseNA = delivery("review");
  falseNA.stateMatrix[0].status = "not-applicable";
  falseNA.stateMatrix[0].runtimeEvidenceIds = [];
  falseNA.stateMatrix[0].notApplicableReason = "The delivery incorrectly claims this reachable loading state has no entry path.";
  result = verifyStudioDelivery(falseNA);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("only when reachability marks the state unreachable")));
});

test("rejects filler state prose and a non-independent proof owner", () => {
  const candidate = delivery("review");
  candidate.stateMatrix[0].experience = "x";
  candidate.handoff.proofOwnerId = candidate.handoff.implementationOwnerId.toUpperCase();
  const result = verifyStudioDelivery(candidate);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("experience must be substantive")));
  assert.ok(result.errors.some((error) => error.includes("proof owner must be independent")));
});

test("propagates Creative and Native UX structural failures without ever becoming ready", () => {
  const candidate = delivery("review");
  candidate.creativeDirection.modeDeliverable.findings = ["x"];
  candidate.nativeUXContract.domains.taskFrequencyRisk.claims.primaryTaskAndOutcome.value = "x";
  const result = verifyStudioDelivery(candidate);
  assert.equal(result.valid, false);
  assert.equal(result.targetReadyForProof, false);
  assert.equal(result.targetCertified, false);
  assert.ok(result.errors.some((error) => error.startsWith("creativeDirection.")));
  assert.ok(result.errors.some((error) => error.startsWith("nativeUXContract.")));
});

test("rejects target-binding drift, unrelated state evidence, and changed files in spec mode", () => {
  const drifted = delivery("review");
  drifted.handoff.targetIdentity.repositoryCommit = "different-commit";
  drifted.stateMatrix[2].sourceEvidenceIds = ["source-3"];
  let result = verifyStudioDelivery(drifted);
  assert.equal(result.valid, false);
  assert.equal(result.targetReadyForProof, false);
  assert.ok(result.errors.some((error) => error.includes("repository commit must match")));
  assert.ok(result.errors.some((error) => error.includes("evidence supporting its reachability decision")));

  const specification = delivery("spec");
  specification.handoff.changedFiles = [{ path: "Sources/UnownedSpec.swift", sha256: "f".repeat(64) }];
  result = verifyStudioDelivery(specification);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("changedFiles must be empty for spec mode")));
});

test("fails closed for malformed envelopes and surplus identity claims", () => {
  for (const malformed of [null, [], {}]) {
    const result = verifyStudioDelivery(malformed);
    assert.equal(result.valid, false);
    assert.equal(result.targetReadyForProof, false);
    assert.equal(result.targetCertified, false);
  }

  const candidate = delivery("review");
  candidate.identity.unverifiedAlias = "V6 Plus";
  const result = verifyStudioDelivery(candidate);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("identity fields must be exactly")));
});
