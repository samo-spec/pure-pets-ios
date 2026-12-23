import test from "node:test";
import assert from "node:assert/strict";
import { planInventionStrategy, prepareInventionRound } from "../src/core/invention-strategy.mjs";
import { planInventionImplementation, evaluateInventionPortfolio } from "../src/core/invention-engine.mjs";
import { inventionRequest, inventionPortfolio, inventionSynthesis } from "./helpers/invention-fixture.mjs";

test("Sovereign prioritizes ambitious redesign independently of risk", () => {
  const result = planInventionStrategy(inventionRequest({ risk: "low", uncertainty: "low", budgetMinutes: 60 }));
  assert.equal(result.strategy.tier, "SOVEREIGN");
  assert.ok(result.strategy.maximumConcepts >= 8);
  assert.ok(result.strategy.creativeLenses.includes("art-direction"));
});
test("Sovereign does not expand focused repairs", () => {
  const result = planInventionStrategy(inventionRequest({ mode: "implement", kind: "repair", budgetMinutes: 60 }));
  assert.equal(result.strategy.maximumConcepts, 1);
});
test("Android reasoning packets use platform-specific craft", () => {
  const request = inventionRequest({ platform: "android" });
  const result = prepareInventionRound({ request });
  assert.equal(result.execution.platform, "android");
  assert.match(result.execution.platformCraft, /TalkBack/);
  assert.doesNotMatch(result.execution.platformCraft, /VoiceOver|AX5/);
});
test("unsupported platform is rejected", () => {
  assert.equal(planInventionStrategy(inventionRequest({ platform: "unknown" })).valid, false);
});
test("advisory readiness never becomes authorization", () => {
  const p = inventionPortfolio();
  const result = evaluateInventionPortfolio(p);
  assert.equal(result.executionGate, "ADVISORY_ONLY");
  assert.equal(result.implementationAuthorized, false);
});
test("Android implementation plan never emits Apple accessibility requirements", () => {
  const portfolio = inventionPortfolio();
  portfolio.request.platform = "android";
  for (const a of portfolio.selection.assessments) { a.dimensions.nativeAndroidBehavior = a.dimensions.nativeAppleBehavior; delete a.dimensions.nativeAppleBehavior; }
  for (const c of portfolio.concepts) {
    for (const m of c.invention.mechanisms) {
      m.nativePrimitive = "Jetpack Compose LazyColumn with accessible anchored task actions.";
      m.availability = "Use the actual Android deployment target and a native list fallback.";
      m.validation = "Exercise duplicate taps, denied ownership, offline retry, TalkBack and font scaling.";
    }
  }
  const result = planInventionImplementation({ portfolio, synthesis: inventionSynthesis() });
  assert.equal(result.valid, true, result.errors.join("; "));
  assert.match(result.validation.native, /TalkBack/);
  assert.doesNotMatch(JSON.stringify(result.nativeUXObligations), /VoiceOver|AX5/);
});
