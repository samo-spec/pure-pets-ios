import assert from "node:assert/strict";
import test from "node:test";

import { createToolRegistry } from "../src/mcp/tool-registry.mjs";
import { runCli } from "../src/cli.mjs";
import { detectConventionalPatterns, evaluateInventionPortfolio, planInventionImplementation, synthesizeInvention } from "../src/core/invention-engine.mjs";
import { planInventionStrategy, prepareInventionRound } from "../src/core/invention-strategy.mjs";
import { inventionDetails, inventionPortfolio, inventionRequest, inventionSelection, inventionSynthesis } from "./helpers/invention-fixture.mjs";

test("task strategy adapts exploration to a repair, redesign, or uncertain invention", () => {
  const repair = planInventionStrategy(inventionRequest({ mode: "implement", kind: "repair", risk: "low", uncertainty: "low", budgetMinutes: 5 }));
  const redesign = planInventionStrategy(inventionRequest());
  const invent = planInventionStrategy(inventionRequest({ kind: "invent", risk: "high", budgetMinutes: 90 }));
  assert.equal(repair.strategy.minimumConcepts, 1);
  assert.equal(redesign.strategy.minimumConcepts, 2);
  assert.ok(invent.strategy.maximumConcepts > redesign.strategy.maximumConcepts);
  assert.ok(invent.strategy.operators.includes("cross-domain"));
  assert.equal(invent.targetCertified, false);
  assert.deepEqual(redesign.capabilityGaps, ["imageInspection", "renderer", "nativeBuild", "deviceRuntime"]);
});

test("focused review, audit, animation and behavior-only refactor skip invention", () => {
  for (const mode of ["review", "audit", "animate", "refactor"]) {
    const request = inventionRequest({ mode, kind: "repair" });
    assert.equal(planInventionStrategy(request).strategy.minimumConcepts, 0);
    assert.equal(evaluateInventionPortfolio({ request }).nextAction, "USE_FOCUSED_MODE_CONTRACT");
  }
});

test("host-model packets contain product-specific questions without inventing execution", () => {
  const packet = prepareInventionRound({ request: inventionRequest(), priorDiscoveries: ["Household handoff matters more than ornamental completion feedback."] });
  assert.equal(packet.status, "READY_FOR_HOST_REASONING");
  assert.equal(packet.execution.automaticModelCall, false);
  assert.ok(packet.execution.tasks.every((task) => task.productQuestion.includes("Companion animal care")));
  assert.equal(prepareInventionRound({ request: inventionRequest(), round: 99 }).valid, false);
  assert.equal(prepareInventionRound({ request: inventionRequest(), priorDiscoveries: ["TODO"] }).valid, false);
  const request = inventionRequest();
  request.capabilities.modelReasoning = false;
  assert.equal(prepareInventionRound({ request }).status, "BLOCKED/UNVERIFIED");
});

test("invalid brief fields fail without a hidden default or exception", () => {
  for (const input of [null, [], {}, { mode: "unknown" }]) assert.equal(planInventionStrategy(input).valid, false);
  for (const field of ["purpose", "primaryOutcome", "risk", "uncertainty", "constraints", "preservedContracts", "sourceEvidenceIds", "budgetMinutes", "capabilities"]) {
    const request = inventionRequest();
    request[field] = null;
    assert.equal(planInventionStrategy(request).valid, false, field);
  }
});

test("two materially different ideas can converge without a fixed third concept", () => {
  const result = evaluateInventionPortfolio(inventionPortfolio());
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.readyForImplementation, true);
  assert.equal(result.selectedConceptId, "horizon");
  assert.equal(result.targetCertified, false);
  assert.equal(result.judgmentProvenanceVerified, false);
});

test("palette-only variants do not satisfy structural divergence", () => {
  const portfolio = inventionPortfolio();
  portfolio.concepts[1].structuralSignature = { ...portfolio.concepts[0].structuralSignature };
  portfolio.concepts[1].colorMaterial = "An elegant violet palette adds a warmer presentation without changing interaction.";
  const result = evaluateInventionPortfolio(portfolio);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("surface variants")));
});

test("conventional pattern detection is an advisory hint and does not ban useful familiar controls", () => {
  const portfolio = inventionPortfolio();
  portfolio.concepts[0].composition = "A bento card grid provides a readable set of familiar care task choices.";
  portfolio.concepts[0].interaction = "A secret gesture can reveal the redundant optional action beside a visible control.";
  const hints = detectConventionalPatterns(portfolio.concepts, portfolio.request.domain);
  assert.ok(hints.some((hint) => hint.id === "card-wall"));
  assert.ok(hints.some((hint) => hint.id === "hidden-gesture"));
  assert.ok(hints.every((hint) => hint.kind === "STATIC_HINT"));
  assert.equal(evaluateInventionPortfolio(portfolio).valid, true);
  delete portfolio.concepts[1].antiGenericity;
  assert.ok(detectConventionalPatterns(portfolio.concepts).some((hint) => hint.id === "missing-domain-mechanism"));
  assert.deepEqual(detectConventionalPatterns(null), []);
});

for (const [name, dimension] of [
  ["attractive but unusable", "taskClarity"], ["gesture-only inaccessible", "accessibilityRtlResilience"],
  ["overdecorated", "visualHierarchy"], ["interchangeable", "antiGenericity"],
  ["unsafe backend", "migrationSafety"], ["decorative motion", "motionMeaning"],
]) {
  test(`independent critique blocks a selected ${name} concept`, () => {
    const portfolio = inventionPortfolio();
    portfolio.selection.assessments[0].dimensions[dimension].status = "fail";
    const result = evaluateInventionPortfolio(portfolio);
    assert.equal(result.readyForImplementation, false);
    assert.equal(result.selectedConceptId, null);
    assert.equal(result.targetCertified, false);
  });
}

test("author scores, unknown references, self-review and omitted comparative judgments are rejected", () => {
  for (const mutate of [
    (portfolio) => { portfolio.selection.assessments[0].dimensions.taskClarity.score = 100; },
    (portfolio) => { portfolio.selection.assessments[0].dimensions.taskClarity.evidenceIds = ["invented-reference"]; },
    (portfolio) => { portfolio.selection.assessmentReviewerId = portfolio.selection.creativeAuthorId.toUpperCase(); },
    (portfolio) => { portfolio.selection.rejectedConcepts = []; },
    (portfolio) => { portfolio.selection.assessments = []; },
    (portfolio) => { delete portfolio.selection.creativeAuthorId; },
    (portfolio) => { portfolio.selection.score = 100; },
  ]) {
    const portfolio = inventionPortfolio();
    mutate(portfolio);
    assert.equal(evaluateInventionPortfolio(portfolio).valid, false);
  }
});

test("unproven, impossible or backend-changing mechanisms cannot be selected", () => {
  for (const status of ["risky", "infeasible", "unverified"]) {
    const portfolio = inventionPortfolio();
    portfolio.concepts[0].invention.feasibility.status = status;
    assert.equal(evaluateInventionPortfolio(portfolio).readyForImplementation, false);
  }
  const portfolio = inventionPortfolio();
  portfolio.concepts[0].invention.mechanisms[0].requiresNewBackend = true;
  assert.equal(evaluateInventionPortfolio(portfolio).readyForImplementation, false);
});

test("discovery continues while it adds value and stops with unresolved gates at budget bounds", () => {
  const portfolio = inventionPortfolio();
  portfolio.explorationLog[0].marginalValue = "high";
  assert.equal(evaluateInventionPortfolio(portfolio).nextAction, "EXPLORE_REMAINING_UNCERTAINTY");
  portfolio.request.budgetMinutes = 5;
  portfolio.explorationLog[0].unresolvedQuestions = ["Can all household roles recover a disputed completion safely?"];
  const result = evaluateInventionPortfolio(portfolio);
  assert.equal(result.nextAction, "STOP_WITH_UNRESOLVED_GATES");
  assert.equal(result.readyForImplementation, false);
  portfolio.explorationLog[0].unresolvedQuestions = [];
  assert.equal(evaluateInventionPortfolio(portfolio).readyForImplementation, true);
});

test("missing model capability and fabricated round history never close convergence", () => {
  const portfolio = inventionPortfolio();
  portfolio.request.capabilities.modelReasoning = false;
  assert.equal(evaluateInventionPortfolio(portfolio).readyForImplementation, false);
  portfolio.explorationLog[0].round = 2;
  assert.equal(evaluateInventionPortfolio(portfolio).valid, false);
  portfolio.explorationLog = [];
  assert.equal(evaluateInventionPortfolio(portfolio).valid, false);
});

test("malformed concepts and mechanisms report errors rather than crashing an MCP call", () => {
  for (const mutate of [
    (portfolio) => { portfolio.concepts = null; },
    (portfolio) => { portfolio.concepts[0] = null; },
    (portfolio) => { portfolio.concepts[0].invention = null; },
    (portfolio) => { portfolio.concepts[0].invention.mechanisms = null; },
    (portfolio) => { portfolio.concepts[0].invention.mechanisms[0] = null; },
    (portfolio) => { portfolio.concepts[0].invention.feasibility = null; },
    (portfolio) => { portfolio.selection = null; },
    (portfolio) => { portfolio.explorationLog = [null]; },
  ]) {
    const portfolio = inventionPortfolio();
    mutate(portfolio);
    assert.equal(evaluateInventionPortfolio(portfolio).valid, false);
  }
  assert.equal(evaluateInventionPortfolio(null).valid, false);
});

test("synthesis preserves one selected task model and rejects owner collisions", () => {
  const portfolio = inventionPortfolio();
  const synthesis = inventionSynthesis();
  assert.equal(synthesizeInvention({ portfolio, synthesis }).valid, true);
  synthesis.contributions.push({ conceptId: "responsibility", mechanismId: "responsibility-handoff",
    compatibilityRationale: "The optional caregiver marker clarifies ownership without adding a second dominant task." });
  assert.equal(synthesizeInvention({ portfolio, synthesis }).valid, true);
  portfolio.concepts[1].invention.mechanisms[0].stateOwner = "CompetingStateStore";
  assert.ok(synthesizeInvention({ portfolio, synthesis }).errors.some((error) => error.includes("conflicting stateOwner")));
});

test("synthesis rejects duplicate, incompatible, unknown or independently unreviewed contributions", () => {
  for (const mutate of [
    (portfolio, synthesis) => { synthesis.contributions.push(synthesis.contributions[0]); },
    (portfolio, synthesis) => { synthesis.contributions[0].mechanismId = "unknown-mechanism"; },
    (portfolio, synthesis) => { synthesis.coherenceReview.reviewerId = "care-concept-author"; },
    (portfolio, synthesis) => { synthesis.baseConceptId = "responsibility"; },
    (portfolio) => { portfolio.concepts[0].invention.mechanisms[0].incompatibleWith = ["horizon-handoff"]; },
  ]) {
    const portfolio = inventionPortfolio();
    const synthesis = inventionSynthesis();
    mutate(portfolio, synthesis);
    assert.equal(synthesizeInvention({ portfolio, synthesis }).valid, false);
  }
  assert.equal(synthesizeInvention({ portfolio: inventionPortfolio() }).valid, false);
});

test("implementation plans contain real seams, native obligations, fallbacks and evidence boundaries", () => {
  const result = planInventionImplementation({ portfolio: inventionPortfolio(), synthesis: inventionSynthesis() });
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.steps[0].stateOwner, "CareTaskStore");
  assert.ok(result.steps[0].fallback.includes("labeled native buttons"));
  assert.equal(result.nativeUXObligations[0].runtimeVerified, false);
  assert.equal(result.motionObligations[0].runtimeVerified, false);
  assert.equal(result.executionPolicy.skippedChecksMayPass, false);
  assert.ok(result.unavailableValidation.includes("renderer"));
  assert.equal(planInventionImplementation({}).valid, false);
});

test("the live tool registry and CLI expose the working invention pipeline", async () => {
  const registry = createToolRegistry();
  const portfolio = inventionPortfolio();
  const synthesis = inventionSynthesis();
  assert.equal((await registry.call("plan_invention_strategy", { request: portfolio.request })).valid, true);
  assert.equal((await registry.call("prepare_invention_round", { request: portfolio.request })).valid, true);
  assert.equal((await registry.call("evaluate_invention_portfolio", { portfolio })).readyForImplementation, true);
  assert.equal((await registry.call("synthesize_invention", { portfolio, synthesis })).valid, true);
  assert.equal((await registry.call("plan_invention_implementation", { portfolio, synthesis })).valid, false);
  assert.equal((await registry.call("evaluate_rendered_invention", { evidenceRoot: "/absent-v8-fixture", bundlePath: "visual.json", portfolioPath: "portfolio.json" })).valid, false);
  await assert.rejects(registry.call("plan_invention_strategy", { request: portfolio.request, injected: true }), /unknown fields/);
  assert.ok((await runCli(["help"])).output.includes("invention-implement"));
});

test("a single repair direction reuses the same model interface without forced divergence", () => {
  const portfolio = inventionPortfolio();
  portfolio.request = inventionRequest({ mode: "implement", kind: "repair", uncertainty: "low", budgetMinutes: 5 });
  portfolio.concepts = [portfolio.concepts[0]];
  portfolio.concepts[0].invention = inventionDetails("horizon");
  portfolio.selection = inventionSelection(portfolio.concepts);
  portfolio.explorationLog[0].conceptIds = ["horizon"];
  assert.equal(evaluateInventionPortfolio(portfolio).readyForImplementation, true);
});

test("forward-test regression: malformed compatibility cannot crash synthesis and unknown owners cannot converge", () => {
  const portfolio = inventionPortfolio();
  delete portfolio.concepts[0].invention.mechanisms[0].incompatibleWith;
  const result = synthesizeInvention({ portfolio, synthesis: inventionSynthesis() });
  assert.equal(result.valid, false);
  assert.deepEqual(result.mechanisms, []);
  portfolio.concepts[0].invention.mechanisms[0].incompatibleWith = [];
  portfolio.concepts[0].invention.mechanisms[0].stateOwner = "UNVERIFIED actual source owner not supplied";
  const unknownOwner = evaluateInventionPortfolio(portfolio);
  assert.equal(unknownOwner.readyForImplementation, false);
  assert.equal(unknownOwner.sourceEvidenceResolved, false);
  assert.equal(unknownOwner.implementationAuthorized, false);
});
