import assert from "node:assert/strict";
import test from "node:test";

import {
  PERFORMANCE_METRICS_SCHEMA_VERSION,
  PERFORMANCE_POLICY,
  verifyPerformanceMetrics,
} from "../src/core/performance-policy.mjs";

const DEVICE = Object.freeze({
  id: "physical-iphone-13-pro-max",
  model: "iPhone 13 Pro Max",
  osVersion: "18.0",
});

function scenario(overrides = {}) {
  return {
    id: "primary-list-scroll",
    description: "Continuous flick scroll through the primary list at full row density on the connected device.",
    sampledFrames: 1_800,
    p50FrameMs: 4.1,
    p99FrameMs: 7.9,
    droppedFrames: 6,
    hitchTimeRatioPerSecond: 0.011,
    launchToFirstFrameMs: 620,
    ...overrides,
  };
}

function metrics(overrides = {}, scenarioOverrides = {}) {
  return {
    schemaVersion: PERFORMANCE_METRICS_SCHEMA_VERSION,
    device: { ...DEVICE, refreshRateHz: 120, ...overrides.device },
    scenarios: [scenario(scenarioOverrides)],
    ...Object.fromEntries(Object.entries(overrides).filter(([key]) => key !== "device")),
  };
}

test("accepts a measured metrics document that meets every device-bound budget", () => {
  const result = verifyPerformanceMetrics(metrics(), DEVICE);
  assert.deepEqual(result.errors, []);
  assert.equal(result.valid, true);
  assert.equal(result.refreshRateHz, 120);
  assert.ok(Math.abs(result.frameBudgetMs - (1000 / 120)) < 1e-9);
  assert.equal(result.scenarios.length, 1);
});

test("holds a ProMotion device to its real 120Hz budget rather than a 60Hz assumption", () => {
  // 12ms is comfortable at 60Hz and a clear overrun at 120Hz.
  const promotion = verifyPerformanceMetrics(metrics({}, { p99FrameMs: 12 }), DEVICE);
  assert.equal(promotion.valid, false);
  assert.ok(promotion.errors.some((entry) => /exceeds the 8.33ms budget for a 120Hz device/u.test(entry)));

  const sixtyHertz = verifyPerformanceMetrics(
    metrics({ device: { refreshRateHz: 60 } }, { p99FrameMs: 12 }),
    DEVICE,
  );
  assert.deepEqual(sixtyHertz.errors, []);
  assert.equal(sixtyHertz.valid, true);
});

test("rejects metrics claiming a device other than the host-anchored capture device", () => {
  const wrongModel = verifyPerformanceMetrics(
    metrics({ device: { model: "iPhone 17 Pro Max" } }),
    DEVICE,
  );
  assert.equal(wrongModel.valid, false);
  assert.ok(wrongModel.errors.some((entry) => /device.model does not match the host-anchored capture device/u.test(entry)));

  const wrongId = verifyPerformanceMetrics(metrics({ device: { id: "some-other-device" } }), DEVICE);
  assert.ok(wrongId.errors.some((entry) => /device.id does not match/u.test(entry)));

  const wrongOs = verifyPerformanceMetrics(metrics({ device: { osVersion: "17.0" } }), DEVICE);
  assert.ok(wrongOs.errors.some((entry) => /device.osVersion does not match/u.test(entry)));

  const unanchored = verifyPerformanceMetrics(metrics(), null);
  assert.equal(unanchored.valid, false);
  assert.ok(unanchored.errors.some((entry) => /requires a host-anchored capture device binding/u.test(entry)));
});

test("rejects an unsupported refresh rate instead of inventing a budget", () => {
  const result = verifyPerformanceMetrics(metrics({ device: { refreshRateHz: 240 } }), DEVICE);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => /refreshRateHz must be one of 60, 90, 120/u.test(entry)));
  assert.equal(result.refreshRateHz, null);
});

test("rejects dropped frames, hitch time, and launch time above budget", () => {
  const dropped = verifyPerformanceMetrics(metrics({}, { droppedFrames: 200 }), DEVICE);
  assert.equal(dropped.valid, false);
  assert.ok(dropped.errors.some((entry) => /dropped 11.11% of frames, above the 1.00% budget/u.test(entry)));

  const hitch = verifyPerformanceMetrics(metrics({}, { hitchTimeRatioPerSecond: 0.4 }), DEVICE);
  assert.ok(hitch.errors.some((entry) => /hitchTimeRatioPerSecond 0.4 exceeds the 0.05 budget/u.test(entry)));

  const launch = verifyPerformanceMetrics(metrics({}, { launchToFirstFrameMs: 4_000 }), DEVICE);
  assert.ok(launch.errors.some((entry) => new RegExp(`4000ms exceeds the ${PERFORMANCE_POLICY.maximumLaunchToFirstFrameMs}ms budget`, "u").test(entry)));
});

test("rejects an undersampled or internally contradictory measurement", () => {
  const undersampled = verifyPerformanceMetrics(metrics({}, { sampledFrames: 30, droppedFrames: 0 }), DEVICE);
  assert.equal(undersampled.valid, false);
  assert.ok(undersampled.errors.some((entry) => new RegExp(`below the ${PERFORMANCE_POLICY.minimumSampledFrames}-frame minimum sample`, "u").test(entry)));

  // A p99 below the p50 is arithmetically impossible.
  const impossible = verifyPerformanceMetrics(metrics({}, { p50FrameMs: 7, p99FrameMs: 2 }), DEVICE);
  assert.ok(impossible.errors.some((entry) => /p99FrameMs cannot be lower than p50FrameMs/u.test(entry)));
});

test("rejects filler descriptions, duplicate scenario IDs, and malformed documents", () => {
  const filler = verifyPerformanceMetrics(metrics({}, { description: "fast" }), DEVICE);
  assert.equal(filler.valid, false);
  assert.ok(filler.errors.some((entry) => /description must substantively name the measured interaction/u.test(entry)));

  const duplicate = verifyPerformanceMetrics({
    ...metrics(),
    scenarios: [scenario(), scenario()],
  }, DEVICE);
  assert.ok(duplicate.errors.some((entry) => /id must be unique/u.test(entry)));

  assert.equal(verifyPerformanceMetrics(null, DEVICE).valid, false);
  assert.equal(verifyPerformanceMetrics([], DEVICE).valid, false);
  assert.ok(verifyPerformanceMetrics({ ...metrics(), schemaVersion: "5.0" }, DEVICE)
    .errors.some((entry) => /schemaVersion must be 8.0/u.test(entry)));
  assert.ok(verifyPerformanceMetrics({ ...metrics(), unexpected: true }, DEVICE)
    .errors.some((entry) => /contains unsupported fields: unexpected/u.test(entry)));
  assert.ok(verifyPerformanceMetrics({ ...metrics(), scenarios: [] }, DEVICE)
    .errors.some((entry) => /must contain 1..32 measured scenarios/u.test(entry)));
  assert.ok(verifyPerformanceMetrics({ ...metrics(), device: { ...DEVICE } }, DEVICE)
    .errors.some((entry) => /device is missing: refreshRateHz/u.test(entry)));
});

test("non-numeric or out-of-range measurements are refused rather than coerced", () => {
  for (const [field, value] of [
    ["sampledFrames", "1800"],
    ["p50FrameMs", Number.NaN],
    ["p99FrameMs", Number.POSITIVE_INFINITY],
    ["droppedFrames", -1],
    ["hitchTimeRatioPerSecond", 99],
  ]) {
    const result = verifyPerformanceMetrics(metrics({}, { [field]: value }), DEVICE);
    assert.equal(result.valid, false, `${field} should not be accepted as ${String(value)}`);
    assert.ok(result.errors.some((entry) => entry.includes(field)), `${field} error missing`);
  }
});
