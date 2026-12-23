import test from "node:test";
import assert from "node:assert/strict";
import { calibrateOpticalTypography } from "../src/analyzers/typography.mjs";
import { analyzeSemanticTopology } from "../src/core/topology-graph.mjs";
import { simulateSpringPhysics } from "../src/core/spring-physics.mjs";

test("typography validates font names, Dynamic Type category and explicit booleans", () => {
  const invalid = calibrateOpticalTypography({
    latinFont: "", arabicFont: "", contentSizeCategory: "", hasTashkeel: "yes",
    mixedStringSample: "Arabic",
  });
  assert.equal(invalid.valid, false);
  assert.ok(invalid.errors.some((error) => error.includes("latinFont")));
  assert.ok(invalid.errors.some((error) => error.includes("arabicFont")));
  assert.ok(invalid.errors.some((error) => error.includes("contentSizeCategory")));
  assert.ok(invalid.errors.some((error) => error.includes("explicit boolean")));
});

test("typography rejects malformed metric objects and every invalid measured bound", () => {
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: [] }).valid, false);
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: { arabicAscentDescent: 0 } }).valid, false);
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: { measuredLineHeightPt: 501 } }).valid, false);
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: { baselineOffsetPt: 51 } }).valid, false);
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", nominalPointSize: 120, measuredMetrics: { xHeightRatio: 2 } }).valid, false);
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "العربية", arabicPointSize: 5 }).valid, false);
});

test("typography reports no sample, Latin-only and Arabic tashkeel states without false certification", () => {
  assert.equal(calibrateOpticalTypography({}).evaluationStatus, "INSUFFICIENT_EVIDENCE");
  assert.equal(calibrateOpticalTypography({ mixedStringSample: "Pure Pets" }).script, "latin-only");
  const arabic = calibrateOpticalTypography({ mixedStringSample: "السَّلَام", hasTashkeel: true, lineHeightMultiplier: 1.1 });
  assert.equal(arabic.valid, true);
  assert.equal(arabic.fontConfiguration.arabic.measurementStatus, "MEASUREMENT_REQUIRED");
  assert.equal(arabic.fontConfiguration.arabic.baselineOffsetPt, null);
  assert.equal(arabic.lineHeightCalibration.nativeLineBoundsVerified, false);
  assert.ok(arabic.hazards.some((hazard) => hazard.kind === "potential-tashkeel-clipping-risk"));
});

test("topology rejects malformed domains, concept identity, fields and mechanism payloads", () => {
  assert.equal(analyzeSemanticTopology({ domain: "", concepts: [] }).valid, false);
  assert.equal(analyzeSemanticTopology({ domain: "Triage", concepts: [null, { id: "" }] }).valid, false);
  assert.equal(analyzeSemanticTopology({ domain: "Triage", concepts: [
    { id: "same" }, { id: "same" },
  ] }).valid, false);
  const invalid = analyzeSemanticTopology({ domain: "Triage", concepts: [
    { id: "a", name: "", topology: "modal", mechanisms: ["ok"], stateOwner: "", permissionBoundary: "" },
    { id: "b", topology: { dominantContainer: "", unknownField: "x" }, mechanisms: [null] },
  ] });
  assert.equal(invalid.valid, false);
  assert.ok(invalid.errors.length >= 5);
});

test("topology distinguishes empty evidence, known duplicates and missing mechanisms", () => {
  const empty = analyzeSemanticTopology({ domain: "Triage", concepts: [{ id: "a" }, { id: "b" }] });
  assert.equal(empty.valid, true);
  assert.equal(empty.comparisons[0].verdict, "INSUFFICIENT_EVIDENCE");

  const duplicate = analyzeSemanticTopology({ domain: "Triage", concepts: [
    { id: "a", topology: { dominantContainer: "sheet", interactionModel: "drag", navigationFlow: "modal" } },
    { id: "b", topology: { dominantContainer: "bottom sheet", interactionModel: "swipe", navigationFlow: "dialog" } },
  ] });
  assert.equal(duplicate.comparisons[0].verdict, "SEMANTIC_DUPLICATE_SYNONYM_TRAP");

  const noMechanism = analyzeSemanticTopology({ domain: "Triage", concepts: [
    { id: "a", topology: { dominantContainer: "sheet", interactionModel: "drag", navigationFlow: "modal" } },
    { id: "b", topology: { dominantContainer: "grid", interactionModel: "scrub", navigationFlow: "feed" } },
  ] });
  assert.equal(noMechanism.comparisons[0].verdict, "INSUFFICIENT_EVIDENCE");
});

test("topology keeps unknown state clusters and custom mechanisms evidence-bounded", () => {
  const custom = analyzeSemanticTopology({ domain: "Triage", concepts: [
    { id: "a", topology: { dominantContainer: "floating constellation of contextual choices", navigationFlow: "unfamiliar orbiting route", stateDistribution: "unfamiliar isolated graph" }, mechanisms: ["select contextual node reveal connected actions"] },
    { id: "b", topology: { dominantContainer: "floating constellation of contextual choices", navigationFlow: "unfamiliar orbiting route", stateDistribution: "unfamiliar isolated graph" }, mechanisms: ["select contextual node reveal connected actions"] },
  ] });
  assert.equal(custom.valid, true);
  assert.equal(custom.comparisons[0].verdict, "SEMANTIC_DUPLICATE_SYNONYM_TRAP");
  assert.equal(custom.synonymBypassClosed, false);
});

test("spring validates velocity, frequency, overshoot policy, mass and response parameters", () => {
  assert.equal(simulateSpringPhysics({ spring: { stiffness: 100, damping: 10, initialVelocity: Infinity } }).valid, false);
  assert.equal(simulateSpringPhysics({ spring: { stiffness: 100, damping: 10, frequency: "instant" } }).valid, false);
  assert.equal(simulateSpringPhysics({ spring: { stiffness: 100, damping: 10, allowOvershoot: "false" } }).valid, false);
  assert.equal(simulateSpringPhysics({ spring: { stiffness: 100, damping: 10, mass: 0 } }).valid, false);
  assert.equal(simulateSpringPhysics({ spring: { response: 0, dampingRatio: 1 } }).valid, false);
  assert.equal(simulateSpringPhysics({ spring: { response: 0.4, dampingRatio: -1 } }).valid, false);
  assert.equal(simulateSpringPhysics({ spring: { stiffness: 0, damping: 10, mass: 1 } }).valid, false);
  assert.equal(simulateSpringPhysics({ spring: { stiffness: 100, damping: -1, mass: 1 } }).valid, false);
  assert.equal(simulateSpringPhysics({ spring: { stiffness: 100, damping: 10, mass: 0 } }).valid, false);
});

test("spring catches derived numerical overflow and long-period underdamped overshoot", () => {
  const derivedInvalid = simulateSpringPhysics({ spring: { stiffness: 1, damping: 10000, mass: 1 } });
  assert.equal(derivedInvalid.valid, false);
  assert.match(derivedInvalid.errors[0], /derived spring parameters/u);

  const longPeriod = simulateSpringPhysics({ spring: { response: 10, dampingRatio: 0.8, frequency: "rare" } });
  assert.equal(longPeriod.valid, true);
  assert.ok(longPeriod.analyticalParameters.overshootPercent > 0);
});
