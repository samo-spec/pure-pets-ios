// LUMA V8 Experience Physics Lab: bounded task-graph inspection and descriptive, non-attested observations.
import { isRecord } from "../evidence/primitives.mjs";

const bounded = (value, min = 1, max = 512) =>
  typeof value === "string" && value.trim().length >= min && value.length <= max;
const unique = (values) => new Set(values).size === values.length;
const EDGE_KINDS = new Set(["continue", "success", "failure", "retry", "cancel", "back", "alternate"]);
const failed = (errors) => ({
  valid: false,
  status: "BLOCKED/UNVERIFIED",
  targetCertified: false,
  errors,
});

/**
 * Inspects a bounded directed task graph. Legacy nextId links remain supported;
 * explicit edges add branching and typed recovery paths without changing the
 * meaning of caller-supplied usability observations.
 */
/** @param {{ journey?: any }} options */
export function analyzeExperiencePath({ journey } = {}) {
  const errors = [];
  if (!isRecord(journey)) return failed(["journey must be an object"]);
  if (!bounded(journey.id) || !bounded(journey.goal, 12)) {
    errors.push("journey requires a bounded id and meaningful user goal");
  }
  if (!Array.isArray(journey.steps) || journey.steps.length < 1 || journey.steps.length > 64) {
    errors.push("journey.steps must contain 1..64 steps");
  }

  const steps = Array.isArray(journey.steps) ? journey.steps.slice(0, 64) : [];
  const ids = steps.map((step) => step?.id);
  if (!unique(ids)) errors.push("step IDs must be unique");

  for (const [index, step] of steps.entries()) {
    if (!isRecord(step) || !bounded(step.id) || !bounded(step.title)) {
      errors.push(`step ${index}: id/title are required`);
      continue;
    }
    if (typeof step.primaryActionVisible !== "boolean" ||
        typeof step.accessible !== "boolean" ||
        !["available", "missing", "not-needed"].includes(step.recovery)) {
      errors.push(`step ${step.id}: visibility, accessibility and recovery must be explicit`);
    }
    if (step.nextId !== null && step.nextId !== undefined && !ids.includes(step.nextId)) {
      errors.push(`step ${step.id}: nextId refers to an unknown step`);
    }
  }

  const entryStepId = journey.entryStepId ?? steps[0]?.id ?? null;
  if (entryStepId !== null && !ids.includes(entryStepId)) {
    errors.push("entryStepId must reference an existing journey step");
  }

  const edges = [];
  for (const step of steps) {
    if (step?.nextId !== null && step?.nextId !== undefined) {
      edges.push({ from: step.id, to: step.nextId, kind: "continue" });
    }
  }
  if (journey.edges !== undefined && !Array.isArray(journey.edges)) {
    errors.push("journey.edges must be an array when provided");
  } else if (Array.isArray(journey.edges)) {
    if (journey.edges.length > 256) errors.push("journey.edges must contain at most 256 transitions");
    for (const [index, edge] of journey.edges.slice(0, 256).entries()) {
      if (!isRecord(edge) || !ids.includes(edge.from) || !ids.includes(edge.to) ||
          !EDGE_KINDS.has(edge.kind)) {
        errors.push(`edge ${index}: from/to must reference steps and kind must be a supported transition`);
        continue;
      }
      edges.push({ from: edge.from, to: edge.to, kind: edge.kind });
    }
  }
  const edgeKeys = edges.map((edge) => `${edge.from}|${edge.to}|${edge.kind}`);
  if (!unique(edgeKeys)) errors.push("journey transitions must be unique by from/to/kind");

  if (journey.observations !== undefined &&
      (!Array.isArray(journey.observations) || journey.observations.length > 500)) {
    errors.push("observations must be <=500 records");
  }
  const observations = Array.isArray(journey.observations) ? journey.observations.slice(0, 500) : [];
  const participants = observations.map((observation) => observation?.participantId);
  if (!unique(participants)) errors.push("each participant must have one journey observation");
  for (const [index, observation] of observations.entries()) {
    if (!isRecord(observation) || !bounded(observation.participantId) ||
        typeof observation.completed !== "boolean" ||
        !Number.isFinite(observation.durationSeconds) ||
        observation.durationSeconds < 0 || observation.durationSeconds > 86400 ||
        !Number.isInteger(observation.errors) || observation.errors < 0 || observation.errors > 100) {
      errors.push(`observation ${index}: invalid trial record`);
    }
  }

  if (errors.length) return failed(errors);

  const hazards = [];
  for (const step of steps) {
    if (!step.primaryActionVisible) {
      hazards.push({ stepId: step.id, kind: "hidden-primary-action", severity: "high",
        check: "First-time user finds the action without instruction" });
    }
    if (!step.accessible) {
      hazards.push({ stepId: step.id, kind: "accessibility-gap", severity: "high",
        check: "Assistive input can complete the step" });
    }
    if (step.recovery === "missing") {
      hazards.push({ stepId: step.id, kind: "recovery-gap", severity: "high",
        check: "User can recover from a failed or mistaken action" });
    }
  }

  const adjacency = new Map(steps.map((step) => [step.id, []]));
  for (const edge of edges) adjacency.get(edge.from).push(edge);

  const reachable = new Set();
  const queue = entryStepId === null ? [] : [entryStepId];
  while (queue.length) {
    const current = queue.shift();
    if (reachable.has(current)) continue;
    reachable.add(current);
    for (const edge of adjacency.get(current) ?? []) {
      if (!reachable.has(edge.to)) queue.push(edge.to);
    }
  }

  const colors = new Map();
  let hasCycle = false;
  function visit(stepId) {
    colors.set(stepId, 1);
    for (const edge of adjacency.get(stepId) ?? []) {
      if (!reachable.has(edge.to)) continue;
      const color = colors.get(edge.to) ?? 0;
      if (color === 1) hasCycle = true;
      else if (color === 0) visit(edge.to);
    }
    colors.set(stepId, 2);
  }
  if (entryStepId !== null) visit(entryStepId);
  if (hasCycle) {
    hazards.push({ stepId: entryStepId, kind: "cyclic-journey", severity: "high",
      check: "Every task path can reach a terminal outcome without an infinite loop" });
  }

  const unreachableSteps = steps.filter((step) => !reachable.has(step.id)).map((step) => step.id);
  for (const stepId of unreachableSteps) {
    hazards.push({ stepId, kind: "unreachable-step", severity: "high",
      check: "The task step is reachable from the declared journey entry point" });
  }
  const terminalSteps = steps.filter((step) => reachable.has(step.id) && adjacency.get(step.id).length === 0)
    .map((step) => step.id);
  if (reachable.size > 0 && terminalSteps.length === 0) {
    hazards.push({ stepId: entryStepId, kind: "no-terminal-outcome", severity: "high",
      check: "At least one reachable path ends in an explicit terminal step" });
  }

  const ready = observations.length >= 5;
  const completions = observations.filter((observation) => observation.completed);
  const median = (values) => {
    if (!values.length) return null;
    const sorted = [...values].sort((a, b) => a - b);
    const middle = Math.floor(sorted.length / 2);
    return sorted.length % 2 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
  };

  return {
    valid: true,
    status: !observations.length ? "NEEDS_USER_OBSERVATIONS"
      : !ready ? "SMALL_SAMPLE_REQUIRES_MORE_OBSERVATIONS" : "SUPPLIED_TRIALS_ANALYZED",
    journeyId: journey.id,
    stepsAnalyzed: steps.length,
    hazards,
    graphAnalysis: {
      entryStepId,
      edgeCount: edges.length,
      reachableSteps: reachable.size,
      unreachableSteps,
      terminalSteps,
      branchPoints: [...adjacency.entries()].filter(([, outgoing]) => outgoing.length > 1).map(([id]) => id),
      hasReachableTerminal: terminalSteps.length > 0,
      hasCycle,
    },
    sampleSize: observations.length,
    observedCompletionRate: observations.length ? completions.length / observations.length : null,
    medianCompletionSeconds: median(completions.map((observation) => observation.durationSeconds)),
    averageErrors: observations.length
      ? observations.reduce((total, observation) => total + observation.errors, 0) / observations.length
      : null,
    observationProvenanceVerified: false,
    targetCertified: false,
    limitations: [
      "Observations are caller supplied; participant identity, device environment, independence and representativeness have not been verified.",
      "Static step flags and graph transitions are declarations, not observed usability results.",
      "The graph models declared transitions; it does not execute app state, asynchronous work, cancellation, or backend recovery.",
    ],
    errors: [],
  };
}
