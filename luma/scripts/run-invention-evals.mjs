#!/usr/bin/env node
import { readFile } from "node:fs/promises";
import path from "node:path";

import { evaluateInventionPortfolio, planInventionImplementation, synthesizeInvention } from "../src/core/invention-engine.mjs";
import { planInventionStrategy, prepareInventionRound } from "../src/core/invention-strategy.mjs";
import { PACKAGE_ROOT } from "./lib/release-utils.mjs";

const fixture = JSON.parse(await readFile(path.join(PACKAGE_ROOT, "fixtures/invention/implementation-input.json"), "utf8"));
const museum = JSON.parse(await readFile(path.join(PACKAGE_ROOT, "fixtures/invention/museum-portfolio.json"), "utf8"));
const cases = [];
function check(id, predicate) {
  const input = structuredClone(fixture);
  try { cases.push({ id, pass: predicate(input) === true }); }
  catch (error) { cases.push({ id, pass: false, error: error instanceof Error ? error.message : String(error) }); }
}
check("domain-specific-horizon-converges", ({ portfolio }) => evaluateInventionPortfolio(portfolio).readyForImplementation);
check("native-implementation-plan-is-executable", (input) => planInventionImplementation(input).steps[0]?.stateOwner === "CareTaskStore");
check("counterfactual-and-cross-domain-packets", ({ portfolio }) => {
  const round = prepareInventionRound({ request: portfolio.request });
  return round.execution.tasks.some((task) => task.operator === "cross-domain") && round.execution.automaticModelCall === false;
});
check("conventional-patterns-are-hints", ({ portfolio }) => {
  portfolio.concepts[0].composition = "A bento card grid with an oversized hero and a glowing gradient organizes the care action.";
  const result = evaluateInventionPortfolio(portfolio);
  return result.conventionalPatternHints.length >= 2 && result.targetCertified === false;
});
check("palette-only-variation-is-insufficient", ({ portfolio }) => {
  portfolio.concepts[1].structuralSignature = { ...portfolio.concepts[0].structuralSignature };
  return !evaluateInventionPortfolio(portfolio).valid;
});
for (const [id, dimension] of [
  ["attractive-but-unusable", "taskClarity"], ["overdecorated", "visualHierarchy"],
  ["inaccessible-gesture-only", "accessibilityRtlResilience"], ["interchangeable-domain", "antiGenericity"],
  ["decorative-motion", "motionMeaning"], ["unsafe-contract-change", "migrationSafety"],
]) check(id, ({ portfolio }) => {
  portfolio.selection.assessments[0].dimensions[dimension].status = "fail";
  return !evaluateInventionPortfolio(portfolio).readyForImplementation;
});
check("technically-unrealistic", ({ portfolio }) => {
  portfolio.concepts[0].invention.feasibility.status = "infeasible";
  return !evaluateInventionPortfolio(portfolio).readyForImplementation;
});
check("self-reported-perfect-scores", ({ portfolio }) => {
  portfolio.selection.assessments[0].dimensions.antiGenericity.score = 100;
  return !evaluateInventionPortfolio(portfolio).valid;
});
check("missing-host-model", ({ portfolio }) => {
  portfolio.request.capabilities.modelReasoning = false;
  return !evaluateInventionPortfolio(portfolio).readyForImplementation;
});
check("missing-renderer-stays-unverified", ({ portfolio }) => {
  const plan = planInventionStrategy(portfolio.request);
  return plan.capabilityGaps.includes("renderer") && plan.targetCertified === false;
});
check("cost-bound-does-not-waive-uncertainty", ({ portfolio }) => {
  portfolio.request.budgetMinutes = 5;
  portfolio.explorationLog[0].unresolvedQuestions = ["The caregiver cancellation behavior remains unresolved."];
  return evaluateInventionPortfolio(portfolio).nextAction === "STOP_WITH_UNRESOLVED_GATES";
});
check("synthesis-owner-collision", (input) => {
  input.synthesis.contributions.push({ conceptId: "responsibility", mechanismId: "responsibility-handoff",
    compatibilityRationale: "The role marker clarifies the responsible household caregiver beside the due action." });
  input.portfolio.concepts[1].invention.mechanisms[0].stateOwner = "SecondCareWriter";
  return !synthesizeInvention(input).valid;
});
check("no-synthetic-target-certification", (input) => planInventionImplementation(input).targetCertified === false);

const museumResult = evaluateInventionPortfolio(museum);
cases.push({ id: "unconventional-museum-field-invention", pass: museumResult.valid === true
  && museumResult.readyForImplementation === true && museum.concepts.length === 3 });
cases.push({ id: "museum-synthetic-source-and-review-not-certified", pass: museumResult.targetCertified === false
  && museumResult.judgmentProvenanceVerified === false && museumResult.sourceEvidenceResolved === false
  && museumResult.implementationAuthorized === false });

const report = {
  pass: cases.every((entry) => entry.pass), cases: cases.length,
  passed: cases.filter((entry) => entry.pass).length, results: cases,
  scope: "Deterministic synthetic workflow/adversarial evaluation, including qualitative fixture judgments. No model was invoked and no artistic or product-target excellence was measured.",
};
process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
if (!report.pass) process.exitCode = 1;
