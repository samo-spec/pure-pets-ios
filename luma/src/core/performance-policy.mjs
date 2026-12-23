import { isRecord } from "../evidence/primitives.mjs";

/**
 * Parses measured runtime performance from a real profiling export and applies
 * fail-closed budgets.
 *
 * V5 accepted `measured-target-performance` as a self-declared `pass` beside an
 * opaque trace blob. V8 requires a machine-readable metrics document whose
 * numbers are checked against the refresh rate the capture device actually
 * reports, so a regression cannot be narrated away.
 */

export const PERFORMANCE_METRICS_SCHEMA_VERSION = "8.0";

export const PERFORMANCE_POLICY = Object.freeze({
  // A frame is late when it exceeds its device budget. ProMotion devices are
  // held to their real 120 Hz budget rather than a fixed 60 Hz assumption.
  supportedRefreshRatesHz: Object.freeze([60, 90, 120]),
  maximumP99FrameOverrunRatio: 1,
  maximumDroppedFrameFraction: 0.01,
  maximumHitchTimeRatioPerSecond: 0.05,
  minimumSampledFrames: 600,
  maximumLaunchToFirstFrameMs: 1_500,
  minimumScenarios: 1,
  maximumScenarios: 32,
});

const METRICS_KEYS = Object.freeze([
  "schemaVersion",
  "device",
  "scenarios",
]);
const DEVICE_KEYS = Object.freeze(["id", "model", "osVersion", "refreshRateHz"]);
const SCENARIO_KEYS = Object.freeze([
  "id",
  "description",
  "sampledFrames",
  "p50FrameMs",
  "p99FrameMs",
  "droppedFrames",
  "hitchTimeRatioPerSecond",
  "launchToFirstFrameMs",
]);

function exactKeys(value, expected, label, errors) {
  if (!isRecord(value)) {
    errors.push(`${label} must be an object`);
    return false;
  }
  const actual = Object.keys(value);
  const missing = expected.filter((key) => !actual.includes(key));
  const unknown = actual.filter((key) => !expected.includes(key));
  if (missing.length) errors.push(`${label} is missing: ${missing.join(", ")}`);
  if (unknown.length) errors.push(`${label} contains unsupported fields: ${unknown.join(", ")}`);
  return missing.length === 0 && unknown.length === 0;
}

function finiteNumber(value, label, errors, { minimum = 0, maximum = Number.MAX_SAFE_INTEGER } = {}) {
  if (typeof value !== "number" || !Number.isFinite(value) || value < minimum || value > maximum) {
    errors.push(`${label} must be a finite number from ${minimum} to ${maximum}`);
    return null;
  }
  return value;
}

/**
 * Verifies a performance metrics document against the device that produced it.
 * `expectedDevice` comes from host-anchored trust, so the metrics cannot claim a
 * more forgiving device than the one bound to the run.
 */
export function verifyPerformanceMetrics(document, expectedDevice, label = "performance metrics") {
  const errors = [];
  if (!exactKeys(document, METRICS_KEYS, label, errors)) return { valid: false, errors, scenarios: [] };
  if (document.schemaVersion !== PERFORMANCE_METRICS_SCHEMA_VERSION) {
    errors.push(`${label}.schemaVersion must be ${PERFORMANCE_METRICS_SCHEMA_VERSION}`);
  }

  let refreshRateHz = null;
  if (exactKeys(document.device, DEVICE_KEYS, `${label}.device`, errors)) {
    if (!PERFORMANCE_POLICY.supportedRefreshRatesHz.includes(document.device.refreshRateHz)) {
      errors.push(`${label}.device.refreshRateHz must be one of ${PERFORMANCE_POLICY.supportedRefreshRatesHz.join(", ")}`);
    } else {
      refreshRateHz = document.device.refreshRateHz;
    }
    if (isRecord(expectedDevice)) {
      for (const field of ["id", "model", "osVersion"]) {
        if (document.device[field] !== expectedDevice[field]) {
          errors.push(`${label}.device.${field} does not match the host-anchored capture device`);
        }
      }
    } else {
      errors.push(`${label} requires a host-anchored capture device binding`);
    }
  }

  if (!Array.isArray(document.scenarios)
    || document.scenarios.length < PERFORMANCE_POLICY.minimumScenarios
    || document.scenarios.length > PERFORMANCE_POLICY.maximumScenarios) {
    errors.push(`${label}.scenarios must contain ${PERFORMANCE_POLICY.minimumScenarios}..${PERFORMANCE_POLICY.maximumScenarios} measured scenarios`);
    return { valid: false, errors, scenarios: [] };
  }

  const frameBudgetMs = refreshRateHz ? 1000 / refreshRateHz : null;
  const scenarios = [];
  const ids = new Set();
  for (const [index, scenario] of document.scenarios.entries()) {
    const scenarioLabel = `${label}.scenarios[${index}]`;
    if (!exactKeys(scenario, SCENARIO_KEYS, scenarioLabel, errors)) continue;
    if (typeof scenario.id !== "string" || scenario.id.trim().length === 0) {
      errors.push(`${scenarioLabel}.id is required`);
    } else if (ids.has(scenario.id)) {
      errors.push(`${scenarioLabel}.id must be unique`);
    } else {
      ids.add(scenario.id);
    }
    if (typeof scenario.description !== "string" || scenario.description.trim().length < 24) {
      errors.push(`${scenarioLabel}.description must substantively name the measured interaction`);
    }

    const sampledFrames = finiteNumber(scenario.sampledFrames, `${scenarioLabel}.sampledFrames`, errors, { minimum: 1, maximum: 10_000_000 });
    const p50 = finiteNumber(scenario.p50FrameMs, `${scenarioLabel}.p50FrameMs`, errors, { minimum: 0.1, maximum: 10_000 });
    const p99 = finiteNumber(scenario.p99FrameMs, `${scenarioLabel}.p99FrameMs`, errors, { minimum: 0.1, maximum: 10_000 });
    const dropped = finiteNumber(scenario.droppedFrames, `${scenarioLabel}.droppedFrames`, errors, { minimum: 0, maximum: 10_000_000 });
    const hitch = finiteNumber(scenario.hitchTimeRatioPerSecond, `${scenarioLabel}.hitchTimeRatioPerSecond`, errors, { minimum: 0, maximum: 10 });
    if (scenario.launchToFirstFrameMs !== null) {
      const launch = finiteNumber(scenario.launchToFirstFrameMs, `${scenarioLabel}.launchToFirstFrameMs`, errors, { minimum: 1, maximum: 120_000 });
      if (launch !== null && launch > PERFORMANCE_POLICY.maximumLaunchToFirstFrameMs) {
        errors.push(`${scenarioLabel}.launchToFirstFrameMs ${launch}ms exceeds the ${PERFORMANCE_POLICY.maximumLaunchToFirstFrameMs}ms budget`);
      }
    }

    if (sampledFrames !== null && sampledFrames < PERFORMANCE_POLICY.minimumSampledFrames) {
      errors.push(`${scenarioLabel}.sampledFrames ${sampledFrames} is below the ${PERFORMANCE_POLICY.minimumSampledFrames}-frame minimum sample`);
    }
    if (p50 !== null && p99 !== null && p99 < p50) {
      errors.push(`${scenarioLabel}.p99FrameMs cannot be lower than p50FrameMs`);
    }
    if (p99 !== null && frameBudgetMs !== null) {
      const limit = frameBudgetMs * PERFORMANCE_POLICY.maximumP99FrameOverrunRatio;
      if (p99 > limit) {
        errors.push(`${scenarioLabel}.p99FrameMs ${p99}ms exceeds the ${limit.toFixed(2)}ms budget for a ${refreshRateHz}Hz device`);
      }
    }
    if (dropped !== null && sampledFrames !== null && sampledFrames > 0) {
      const fraction = dropped / sampledFrames;
      if (fraction > PERFORMANCE_POLICY.maximumDroppedFrameFraction) {
        errors.push(`${scenarioLabel} dropped ${(fraction * 100).toFixed(2)}% of frames, above the ${(PERFORMANCE_POLICY.maximumDroppedFrameFraction * 100).toFixed(2)}% budget`);
      }
    }
    if (hitch !== null && hitch > PERFORMANCE_POLICY.maximumHitchTimeRatioPerSecond) {
      errors.push(`${scenarioLabel}.hitchTimeRatioPerSecond ${hitch} exceeds the ${PERFORMANCE_POLICY.maximumHitchTimeRatioPerSecond} budget`);
    }

    scenarios.push({
      id: scenario.id,
      sampledFrames,
      p50FrameMs: p50,
      p99FrameMs: p99,
      droppedFrames: dropped,
      hitchTimeRatioPerSecond: hitch,
    });
  }

  return {
    valid: errors.length === 0,
    refreshRateHz,
    frameBudgetMs,
    scenarios,
    errors,
  };
}
