// LUMA V8 Blind Arena: deterministic experiment assignment and descriptive statistics, NOT evidence provenance.
import { createHash } from "node:crypto";
import { isRecord } from "../evidence/primitives.mjs";

const txt = (value, min = 1, max = 512) =>
  typeof value === "string" && value.trim().length >= min && value.length <= max;
const hex = (value) => typeof value === "string" && /^[a-f0-9]{64}$/iu.test(value);
const blocked = (errors) => ({ valid: false, status: "BLOCKED/UNVERIFIED", targetCertified: false, errors });
const hash = (value) => createHash("sha256").update(value).digest("hex");

/** @param {{ brief?: any }} options */
export function prepareBlindArena({ brief } = {}) {
  if (!isRecord(brief)) return blocked(["brief required"]);
  const errors = [];
  if (!txt(brief.id) || !txt(brief.seed, 12)) errors.push("id and nontrivial private study seed required");
  if (!Array.isArray(brief.candidates) || brief.candidates.length < 2 || brief.candidates.length > 12) {
    errors.push("provide 2..12 candidates");
  }
  const items = Array.isArray(brief.candidates) ? brief.candidates : [];
  for (const [index, candidate] of items.entries()) {
    if (!isRecord(candidate) || !txt(candidate.id) || !txt(candidate.authorId) || !hex(candidate.artifactSha256)) {
      errors.push(`candidate ${index} requires id, author and exact artifact SHA-256`);
    }
  }
  if (new Set(items.map((candidate) => candidate?.id)).size !== items.length ||
      new Set(items.map((candidate) => candidate?.artifactSha256)).size !== items.length) {
    errors.push("duplicate identities or identical artifact bytes are disallowed");
  }
  if (errors.length) return blocked(errors);

  const shuffled = [...items].sort((left, right) =>
    hash(`${brief.seed}:${left.artifactSha256}`).localeCompare(hash(`${brief.seed}:${right.artifactSha256}`)));
  const letter = (index) => String.fromCharCode(65 + index);
  const assignments = shuffled.map((candidate, index) => ({
    blindId: letter(index),
    sourceCandidateId: candidate.id,
    authorId: candidate.authorId,
    artifactSha256: candidate.artifactSha256,
  }));
  return {
    valid: true,
    status: "BLIND_PACKET_PREPARED",
    reviewPacket: {
      briefId: brief.id,
      candidates: assignments.map(({ blindId }) => ({ blindId })),
      instructions: "Distribute only this reviewPacket with separately anonymized artifacts. Keep ownerOnlyAssignments away from reviewers.",
    },
    ownerOnlyAssignments: assignments,
    blindnessVerified: false,
    targetCertified: false,
    errors: [],
    limitations: [
      "The caller must actually separate identity mapping from reviewers. Same-response preparation does not independently prove blinding.",
      "The study seed should remain private until submission closes.",
    ],
  };
}

function wilsonInterval(successes, sampleSize) {
  if (!sampleSize) return null;
  const z = 1.96;
  const proportion = successes / sampleSize;
  const denominator = 1 + (z * z) / sampleSize;
  const center = (proportion + (z * z) / (2 * sampleSize)) / denominator;
  const margin = (z * Math.sqrt((proportion * (1 - proportion) / sampleSize) +
    (z * z) / (4 * sampleSize * sampleSize))) / denominator;
  return [
    Math.max(0, Number((center - margin).toFixed(4))),
    Math.min(1, Number((center + margin).toFixed(4))),
  ];
}

/** @param {{ arena?: any }} options */
export function evaluateBlindArena({ arena } = {}) {
  if (!isRecord(arena)) return blocked(["arena required"]);
  const errors = [];
  const sampleDesign = arena.sampleDesign ?? "BETWEEN_SUBJECTS";
  if (!["BETWEEN_SUBJECTS", "COUNTERBALANCED_CROSSOVER"].includes(sampleDesign)) {
    errors.push("sampleDesign must be BETWEEN_SUBJECTS or COUNTERBALANCED_CROSSOVER");
  }
  if (sampleDesign === "COUNTERBALANCED_CROSSOVER" && arena.blindIds?.length !== 2) {
    errors.push("counterbalanced crossover requires exactly two blind candidates");
  }
  if (!txt(arena.briefId)) errors.push("briefId is required");
  if (!Array.isArray(arena.blindIds) || arena.blindIds.length < 2 || arena.blindIds.length > 12 ||
      arena.blindIds.some((id) => !txt(id) || !/^[A-L]$/u.test(id)) ||
      new Set(arena.blindIds).size !== arena.blindIds.length) {
    errors.push("blindIds must be distinct anonymous labels A-L");
  }

  const known = new Set(arena.blindIds ?? []);
  const trials = Array.isArray(arena.trials) ? arena.trials : [];
  const critiques = Array.isArray(arena.critiques) ? arena.critiques : [];
  if (!Array.isArray(arena.trials) || trials.length > 2500 ||
      !Array.isArray(arena.critiques) || critiques.length > 200) {
    errors.push("trials/critiques must be bounded arrays");
  }

  const participantIds = new Set();
  const participantTrials = new Map();
  for (const [index, trial] of trials.entries()) {
    const allowedKeys = sampleDesign === "COUNTERBALANCED_CROSSOVER"
      ? ["blindId", "participantId", "completed", "durationSeconds", "errors", "sequence"]
      : ["blindId", "participantId", "completed", "durationSeconds", "errors"];
    if (!isRecord(trial) || !known.has(trial.blindId) || !txt(trial.participantId) ||
        typeof trial.completed !== "boolean" ||
        !Number.isFinite(trial.durationSeconds) || trial.durationSeconds < 0 || trial.durationSeconds > 86400 ||
        !Number.isInteger(trial.errors) || trial.errors < 0 || trial.errors > 100 ||
        Object.keys(trial).some((key) => !allowedKeys.includes(key)) ||
        (sampleDesign === "COUNTERBALANCED_CROSSOVER" && ![1, 2].includes(trial.sequence))) {
      errors.push(`trial ${index} is invalid or unblinded`);
      continue;
    }
    if (sampleDesign === "BETWEEN_SUBJECTS") {
      if (participantIds.has(trial.participantId)) {
        errors.push(`participant ${trial.participantId} appears more than once; between-subjects arms require unique participants`);
      }
      participantIds.add(trial.participantId);
    } else {
      const rows = participantTrials.get(trial.participantId) ?? new Map();
      if (rows.has(trial.blindId)) errors.push(`participant ${trial.participantId} repeats candidate ${trial.blindId}`);
      rows.set(trial.blindId, trial);
      participantTrials.set(trial.participantId, rows);
    }
  }
  if (sampleDesign === "COUNTERBALANCED_CROSSOVER") {
    for (const [participantId, rows] of participantTrials) {
      if (rows.size !== 2 || arena.blindIds.some((id) => !rows.has(id))) {
        errors.push(`participant ${participantId} must complete exactly one trial for each candidate`);
        continue;
      }
      const sequences = [...rows.values()].map((trial) => trial.sequence).sort();
      if (sequences[0] !== 1 || sequences[1] !== 2) {
        errors.push(`participant ${participantId} must have sequence 1 and sequence 2 exactly once`);
      }
    }
  }

  const reviewIds = new Set();
  for (const [index, critique] of critiques.entries()) {
    if (!isRecord(critique) || !known.has(critique.blindId) || !txt(critique.reviewerId) ||
        typeof critique.preferred !== "boolean" || !txt(critique.rationale, 12) ||
        Object.keys(critique).some((key) => !["blindId", "reviewerId", "preferred", "rationale"].includes(key))) {
      errors.push(`critique ${index} invalid or unblinded`);
      continue;
    }
    const key = `${critique.blindId}|${critique.reviewerId}`;
    if (reviewIds.has(key)) errors.push(`duplicate critique for ${critique.blindId}`);
    reviewIds.add(key);
  }
  if (errors.length) return blocked(errors);

  const candidates = {};
  for (const blindId of arena.blindIds) {
    const samples = trials.filter((trial) => trial.blindId === blindId);
    const completed = samples.filter((trial) => trial.completed);
    const durations = completed.map((trial) => trial.durationSeconds).sort((a, b) => a - b);
    const middle = Math.floor(durations.length / 2);
    const median = durations.length
      ? durations.length % 2 ? durations[middle] : (durations[middle - 1] + durations[middle]) / 2
      : null;
    candidates[blindId] = {
      trials: samples.length,
      completions: completed.length,
      completionRate: samples.length ? completed.length / samples.length : null,
      completionRate95PercentInterval: wilsonInterval(completed.length, samples.length),
      medianSuccessfulSeconds: median,
      meanErrors: samples.length ? samples.reduce((total, sample) => total + sample.errors, 0) / samples.length : null,
      independentReviewerClaims: critiques.filter((critique) => critique.blindId === blindId).length,
    };
  }

  const counts = Object.values(candidates).map((candidate) => candidate.trials);
  let enough = counts.every((count) => count >= 5);
  let balanceRatio = counts.every((count) => count > 0) ? Math.max(...counts) / Math.min(...counts) : null;
  let balanced = enough && balanceRatio <= 1.25;
  let pairedAnalysis = null;
  if (sampleDesign === "COUNTERBALANCED_CROSSOVER") {
    const firstSequenceCounts = Object.fromEntries(arena.blindIds.map((id) => [id,
      [...participantTrials.values()].filter((rows) => rows.get(id)?.sequence === 1).length]));
    const sequenceSizes = Object.values(firstSequenceCounts);
    const minimumSequence = Math.min(...sequenceSizes);
    const maximumSequence = Math.max(...sequenceSizes);
    enough = participantTrials.size >= 10 && minimumSequence >= 5;
    balanceRatio = minimumSequence > 0 ? maximumSequence / minimumSequence : null;
    balanced = enough && balanceRatio <= 1.25;
    const pairs = [...participantTrials.values()].map((rows) => ({
      A: rows.get(arena.blindIds[0]), B: rows.get(arena.blindIds[1]),
    }));
    const winsA = pairs.filter((pair) => pair.A.completed && !pair.B.completed).length;
    const winsB = pairs.filter((pair) => pair.B.completed && !pair.A.completed).length;
    const bothCompleted = pairs.filter((pair) => pair.A.completed && pair.B.completed);
    const median = (values) => {
      if (!values.length) return null;
      const sorted = [...values].sort((a, b) => a - b);
      const middle = Math.floor(sorted.length / 2);
      return sorted.length % 2 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
    };
    pairedAnalysis = {
      pairedParticipants: pairs.length,
      completionWinsA: winsA,
      completionWinsB: winsB,
      completionTies: pairs.length - winsA - winsB,
      meanCompletionDifferenceAminusB: pairs.length
        ? pairs.reduce((sum, pair) => sum + Number(pair.A.completed) - Number(pair.B.completed), 0) / pairs.length : null,
      medianDurationDifferenceSecondsAminusB: median(bothCompleted.map((pair) => pair.A.durationSeconds - pair.B.durationSeconds)),
      medianErrorDifferenceAminusB: median(pairs.map((pair) => pair.A.errors - pair.B.errors)),
      firstSequenceCounts,
    };
  }
  const comparable = enough && balanced;
  const rates = arena.blindIds.map((id) => [id, candidates[id].completionRate]);
  const sorted = [...rates].sort((left, right) => right[1] - left[1]);
  const winner = comparable && sorted[0][1] > sorted[1][1] ? sorted[0][0] : null;

  return {
    valid: true,
    status: comparable ? "COMPARATIVE_OBSERVATIONS_RECORDED"
      : enough ? "INCOMPARABLE_SAMPLE_SIZES" : "INSUFFICIENT_EVIDENCE",
    sampleDesign,
    balanceRatio,
    ...(pairedAnalysis ? { pairedAnalysis } : {}),
    candidates,
    comparativeWinner: winner,
    comparativeWinnerBasis: winner ? "DESCRIPTIVE_COMPLETION_RATE_ONLY" : null,
    outcome: sampleDesign === "COUNTERBALANCED_CROSSOVER"
      ? "Paired differences are descriptive only; counterbalancing reduces simple order imbalance but does not establish significance, causal attribution, independent identity, or artistic superiority."
      : "Completion differences and Wilson intervals are descriptive only; no significance, causal attribution, independent identity, or artistic superiority is established.",
    reviewProvenanceVerified: false,
    blindnessVerified: false,
    targetCertified: false,
    errors: [],
  };
}
