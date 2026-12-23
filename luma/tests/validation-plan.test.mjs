import assert from "node:assert/strict";
import test from "node:test";

import { DEFAULT_MODE, planVisualValidation } from "../src/core/validation-plan.mjs";

const webCapabilities = {
  browserCapture: true,
  browserDomInspection: true,
  responsiveViewportControl: true,
  localRenderer: true,
  imageInspection: true,
};

test("defaults an eligible visual plan to redesign and a real web review path", () => {
  const result = planVisualValidation({
    target: { platform: "web", hasBaseline: true, requiresArabicEnglish: true },
    capabilities: webCapabilities,
  });
  assert.equal(DEFAULT_MODE, "redesign");
  assert.equal(result.validInput, true);
  assert.equal(result.mode, "redesign");
  assert.equal(result.status, "READY_FOR_RENDERED_VALIDATION");
  assert.deepEqual(result.blockers, []);
  assert.ok(result.recommendedTools.some((tool) => tool.startsWith("Browser:")));
});

test("accepts the Browser as the web renderer when no separate local renderer is present", () => {
  const result = planVisualValidation({
    target: { platform: "web", hasBaseline: true },
    capabilities: {
      browserCapture: true,
      browserDomInspection: true,
      responsiveViewportControl: true,
      imageInspection: true,
    },
  });
  assert.equal(result.status, "READY_FOR_RENDERED_VALIDATION");
  assert.deepEqual(result.blockers, []);
});

test("fails closed when a native target lacks physical runtime evidence", () => {
  const result = planVisualValidation({
    target: { platform: "ios", hasBaseline: true, requiresMotion: true },
    capabilities: { browserCapture: true, imageInspection: true },
  });
  assert.equal(result.status, "BLOCKED/UNVERIFIED");
  assert.ok(result.blockers.some((blocker) => blocker.includes("physical-device")));
  assert.ok(result.blockers.some((blocker) => blocker.includes("assistive-technology")));
  assert.match(result.nativeProofBoundary, /physical-device/);
});

test("rejects invented capabilities and missing redesign baselines", () => {
  const result = planVisualValidation({
    mode: "redesign",
    target: { platform: "web", hasBaseline: false },
    capabilities: { browserCapture: "yes" },
  });
  assert.equal(result.validInput, false);
  assert.equal(result.status, "BLOCKED/UNVERIFIED");
  assert.ok(result.errors.some((error) => error.includes("browserCapture must be boolean")));
  assert.ok(result.blockers.some((blocker) => blocker.includes("baseline")));
});
