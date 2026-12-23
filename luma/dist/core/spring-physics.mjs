// SwiftyMax LUMA — Analytical Spring Dynamics & Phase-Lock Solver
// Computes exact closed-form solutions to second-order differential equation:
// m * x''(t) + c * x'(t) + k * x(t) = 0 for Apple SwiftUI / UIKit springs.
// Accurately derives peak overshoot and settling time accounting for initial velocity.

import { isRecord } from "../evidence/primitives.mjs";

export const SPRING_PHYSICS_CLASSIFICATION = "ANALYTICAL_DYNAMICS_SOLVER";

/**
 * Simulates and validates an Apple native spring configuration against tactile UI budgets.
 * @param {{
 *   spring?: {
 *     mass?: number,
 *     stiffness?: number,
 *     damping?: number,
 *     response?: number,
 *     dampingRatio?: number,
 *     initialVelocity?: number,
 *     frequency?: "frequent" | "occasional" | "rare",
 *     allowOvershoot?: boolean
 *   }
 * }} [options]
 */
export function simulateSpringPhysics({ spring } = {}) {
  const errors = [];
  if (!isRecord(spring)) return { valid: false, targetCertified: false, errors: ["spring object is required"] };

  let mass = spring.mass ?? 1.0;
  let stiffness = spring.stiffness;
  let damping = spring.damping;
  const initialVelocity = spring.initialVelocity === undefined ? 0.0 : spring.initialVelocity;
  const frequency = spring.frequency === undefined ? "frequent" : spring.frequency;
  const allowOvershoot = spring.allowOvershoot === undefined ? true : spring.allowOvershoot;

  if (typeof initialVelocity !== "number" || !Number.isFinite(initialVelocity) || Math.abs(initialVelocity) > 1000) {
    errors.push("initialVelocity must be a finite value within -1000..1000");
  }
  if (!["frequent", "occasional", "rare"].includes(frequency)) {
    errors.push("frequency must be frequent, occasional, or rare");
  }
  if (typeof allowOvershoot !== "boolean") {
    errors.push("allowOvershoot must be an explicit boolean");
  }
  if (spring.mass !== undefined && (typeof spring.mass !== "number" || !Number.isFinite(spring.mass) || spring.mass <= 0 || spring.mass > 100)) {
    errors.push("mass must be a positive finite number no greater than 100");
  }

  if (spring.response !== undefined && spring.dampingRatio !== undefined) {
    if (typeof spring.response !== "number" || !Number.isFinite(spring.response) || spring.response < 0.01 || spring.response > 10) {
      errors.push("response must be a finite number in seconds (0.01 <= response <= 10)");
    }
    if (typeof spring.dampingRatio !== "number" || !Number.isFinite(spring.dampingRatio) || spring.dampingRatio < 0 || spring.dampingRatio > 10) {
      errors.push("dampingRatio must be a non-negative finite number (0 <= dampingRatio <= 10)");
    }
    if (errors.length === 0) {
      mass = spring.mass ?? 1.0;
      stiffness = Math.pow((2 * Math.PI) / spring.response, 2) * mass;
      damping = 2 * spring.dampingRatio * Math.sqrt(stiffness * mass);
    }
  } else {
    if (typeof stiffness !== "number" || !Number.isFinite(stiffness) || stiffness <= 0 || stiffness > 100000) {
      errors.push("stiffness must be positive finite (0 < stiffness <= 100000) or specify response and dampingRatio");
    }
    if (typeof damping !== "number" || !Number.isFinite(damping) || damping < 0 || damping > 10000) {
      errors.push("damping must be non-negative finite (0 <= damping <= 10000)");
    }
    if (typeof mass !== "number" || !Number.isFinite(mass) || mass <= 0 || mass > 100) {
      errors.push("mass must be positive finite (0 < mass <= 100)");
    }
  }

  if (errors.length > 0) return { valid: false, targetCertified: false, errors };

  const omegaN = Math.sqrt(stiffness / mass); // Natural frequency in rad/s
  const zeta = damping / (2 * Math.sqrt(stiffness * mass)); // Damping ratio
  const responseSeconds = (2 * Math.PI) / omegaN;
  if (!Number.isFinite(omegaN) || omegaN <= 0 || !Number.isFinite(zeta) || zeta < 0 || zeta > 10 ||
      !Number.isFinite(responseSeconds)) {
    return { valid: false, targetCertified: false, errors: ["derived spring parameters are outside the supported numerical domain"] };
  }

  let dampingRegime;
  if (zeta < 0.9999) {
    dampingRegime = "underdamped";
  } else if (zeta <= 1.0001) {
    dampingRegime = "critically-damped";
  } else {
    dampingRegime = "overdamped";
  }

  // Exact position function x(t) with target x_final = 1.0 and initial condition x(0) = 0, x'(0) = initialVelocity
  const positionAt = (t) => {
    if (zeta < 0.9999) {
      const omegaD = omegaN * Math.sqrt(1 - Math.pow(zeta, 2));
      const expTerm = Math.exp(-zeta * omegaN * t);
      const cosTerm = Math.cos(omegaD * t);
      const sinTerm = Math.sin(omegaD * t);
      const coeff = (zeta * omegaN - initialVelocity) / omegaD;
      return 1 - expTerm * (cosTerm + coeff * sinTerm);
    } else if (zeta <= 1.0001) {
      return 1 - (1 + (omegaN - initialVelocity) * t) * Math.exp(-omegaN * t);
    } else {
      const r = Math.sqrt(Math.pow(zeta, 2) - 1);
      const s1 = (-zeta + r) * omegaN;
      const s2 = (-zeta - r) * omegaN;
      const c1 = (s2 + initialVelocity) / (s2 - s1);
      const c2 = 1 - c1;
      return 1 - (c1 * Math.exp(s1 * t) + c2 * Math.exp(s2 * t));
    }
  };

  // Bounded high-resolution numerical trajectory sampling over 0 to 3.0 seconds.
  const durationLimit = 3.0;
  // Keep at least 32 samples per undamped period so fast springs cannot hide
  // their peak between coarse samples. The bounded cap prevents pathological work.
  const steps = Math.min(60_000, Math.max(300, Math.ceil(durationLimit * omegaN * 32 / (2 * Math.PI))));
  const dt = durationLimit / steps;
  const trajectory = [];
  let peakVal = 0.0;
  let peakTimeSeconds = 0.0;

  for (let i = 0; i <= steps; i++) {
    const t = i * dt;
    const x = positionAt(t);
    trajectory.push({ t, x });
    if (x > peakVal) {
      peakVal = x;
      peakTimeSeconds = t;
    }
  }

  // Derive overshoot accounting for initial velocity across all regimes
  let overshootPercent = 0.0;
  if (peakVal > 1.0) {
    overshootPercent = (peakVal - 1.0) * 100;
  } else if (zeta < 0.9999 && initialVelocity === 0.0) {
    overshootPercent = Math.exp((-Math.PI * zeta) / Math.sqrt(1 - Math.pow(zeta, 2))) * 100;
  }

  // One reverse scan finds the last sample outside the 1% band in O(n),
  // avoiding repeated suffix scans on long or weakly damped trajectories.
  let lastOutsideIndex = -1;
  for (let i = 0; i <= steps; i++) {
    if (Math.abs(trajectory[i].x - 1.0) > 0.01) lastOutsideIndex = i;
  }
  const settlingTimeSeconds = lastOutsideIndex < 0
    ? 0
    : lastOutsideIndex >= steps ? durationLimit : trajectory[lastOutsideIndex + 1].t;

  const hazards = [];
  const budgets = {
    frequent: { maxSettlingTime: 0.38, maxOvershoot: 3.0 },
    occasional: { maxSettlingTime: 0.65, maxOvershoot: 12.0 },
    rare: { maxSettlingTime: 0.95, maxOvershoot: 25.0 },
  };

  const activeBudget = budgets[frequency];

  if (settlingTimeSeconds > activeBudget.maxSettlingTime) {
    hazards.push({
      kind: "sluggish-feedback-hazard",
      severity: "high",
      observation: `Settling time ${Math.round(settlingTimeSeconds * 1000)}ms exceeds ${frequency} action budget (${Math.round(activeBudget.maxSettlingTime * 1000)}ms). UI will feel unresponsive.`,
    });
  }

  if (overshootPercent > activeBudget.maxOvershoot) {
    hazards.push({
      kind: "bouncy-fatigue-hazard",
      severity: frequency === "frequent" ? "high" : "medium",
      observation: `Overshoot ${overshootPercent.toFixed(1)}% exceeds budget (${activeBudget.maxOvershoot}%). Repeated exposure causes visual fatigue.`,
    });
  }

  if (!allowOvershoot && overshootPercent > 0.5) {
    hazards.push({
      kind: "forbidden-overshoot",
      severity: "high",
      observation: `Spring configuration produces ${overshootPercent.toFixed(1)}% oscillation on an interface where overshoot is disallowed. Peak position reached ${peakVal.toFixed(4)}.`,
    });
  }

  return {
    valid: true,
    evaluationStatus: hazards.length === 0 ? "COMPUTED_WITHIN_MODEL_BUDGET" : "COMPUTED_WITH_LIMITATIONS",
    evidenceLevel: "COMPUTED",
    analyticalParameters: {
      mass: Math.round(mass * 100) / 100,
      stiffness: Math.round(stiffness * 10) / 10,
      damping: Math.round(damping * 10) / 10,
      naturalFrequencyRadSec: Math.round(omegaN * 100) / 100,
      dampingRatio: Math.round(zeta * 1000) / 1000,
      responseSeconds: Math.round(responseSeconds * 1000) / 1000,
      regime: dampingRegime,
      overshootPercent: Math.round(overshootPercent * 10) / 10,
      peakTimeSeconds: Math.round(peakTimeSeconds * 1000) / 1000,
      settlingTimeSeconds,
    },
    tactileAssessment: {
      frequency,
      passedBudget: hazards.length === 0,
      hazards,
    },
    trajectorySummary: {
      samples: trajectory.length,
      initial: trajectory[0],
      peak: { t: Math.round(peakTimeSeconds * 1000) / 1000, x: Math.round(peakVal * 10000) / 10000 },
      settledAt: settlingTimeSeconds,
    },
    // Interpolating springs retain physical parameters and release velocity, including overdamping.
    // JS prints round-trip numeric literals. Swift infers Double from the initializer.
    swiftCodeRecommendation: 'Animation.interpolatingSpring(mass: ' + mass +
      ', stiffness: ' + stiffness + ', damping: ' + damping + ', initialVelocity: ' + initialVelocity + ')',
    physicalInputs: {mass, stiffness, damping, initialVelocity},
    targetCertified: false,
    errors: [],
  };
}
