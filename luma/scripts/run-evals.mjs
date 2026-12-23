#!/usr/bin/env node
import { readFile } from "node:fs/promises";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { PACKAGE_ROOT, pathExists } from "./lib/release-utils.mjs";

/**
 * Deterministic routing eval.
 *
 * `verify-routing.mjs` only checks that each SKILL.md contains some expected
 * substrings, which a single stray word satisfies. This harness asks the harder
 * question: given a task prompt, do the shipped skill surfaces actually
 * discriminate between the nine roles?
 *
 * It builds a TF-IDF model over each skill's frontmatter description and body,
 * scores every eval prompt against all nine skills, and requires the correct
 * skill to win by a positive margin. A pair of skills whose descriptions overlap
 * so much that prompts tie is a real routing defect, and this reports it.
 *
 * This grader is deterministic and invokes no model. It measures the routing
 * surface, not model behaviour, and it cannot certify a user target.
 */

const { SKILL_IDS } = await import(
  pathToFileURL(path.join(PACKAGE_ROOT, "src", "core", "manifest.mjs")).href
);

const MINIMUM_ACCURACY = 0.9;
const MINIMUM_MEAN_MARGIN = 0.01;
const STOP_WORDS = new Set([
  "a", "an", "and", "are", "as", "at", "be", "before", "but", "by", "can", "do", "does", "for", "from",
  "has", "have", "how", "i", "in", "is", "it", "its", "must", "my", "no", "not", "of", "on", "one", "only",
  "or", "our", "out", "over", "should", "so", "than", "that", "the", "their", "them", "then", "there",
  "these", "this", "to", "up", "use", "using", "was", "we", "what", "when", "where", "which", "who",
  "why", "will", "with", "without", "you", "your", "swiftymax", "nextgen", "v8", "skill",
]);

function tokenize(text) {
  return String(text)
    .normalize("NFKC").toLocaleLowerCase("en")
    .replace(/\u0640|[\u064B-\u065F]|\u0670/gu,"").replace(/[إأآٱ]/gu,"ا")
    .replace(/(^|[^\p{L}])(?:وال|بال|لل|ال)(?=\p{Script=Arabic}{3})/gu,"$1")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim()
    .split(/\s+/u)
    .filter((token) => token.length >= 3 && !STOP_WORDS.has(token));
}

function termFrequency(tokens) {
  const counts = new Map();
  for (const token of tokens) counts.set(token, (counts.get(token) ?? 0) + 1);
  const total = tokens.length || 1;
  return new Map([...counts].map(([token, count]) => [token, count / total]));
}

function cosineSimilarity(left, right, idf) {
  let dot = 0;
  let leftNorm = 0;
  let rightNorm = 0;
  for (const [token, weight] of left) {
    const scaled = weight * (idf.get(token) ?? 0);
    leftNorm += scaled * scaled;
    const other = right.get(token);
    if (other !== undefined) dot += scaled * other * (idf.get(token) ?? 0);
  }
  for (const [token, weight] of right) {
    const scaled = weight * (idf.get(token) ?? 0);
    rightNorm += scaled * scaled;
  }
  if (leftNorm === 0 || rightNorm === 0) return 0;
  return dot / Math.sqrt(leftNorm * rightNorm);
}

const failures = [];

// Build the skill corpus. The frontmatter description carries the routing intent
// and is weighted more heavily than the body, which is implementation guidance.
const documents = new Map();
for (const skill of SKILL_IDS) {
  const skillPath = path.join(PACKAGE_ROOT, "skills", skill, "SKILL.md");
  if (!(await pathExists(skillPath))) {
    failures.push(`${skill}/SKILL.md is missing`);
    continue;
  }
  const text = (await readFile(skillPath, "utf8")).replaceAll("\r\n", "\n");
  const frontmatter = /^---\n([\s\S]*?)\n---\n/u.exec(text);
  const description = /description:\s*([\s\S]*?)(?:\n[a-z]+:|$)/u.exec(frontmatter?.[1] ?? "")?.[1] ?? "";
  const body = text.slice(frontmatter?.[0]?.length ?? 0);
  // Routing is driven by what the host actually shows a model: the frontmatter
  // description. The body is implementation guidance and is included only as a
  // weak signal, sampled from its section headings rather than its full prose so
  // that a long document cannot outrank a precise description.
  const headings = body.split("\n").filter((line) => line.startsWith("#")).join(" ");
  const descriptionTokens = tokenize(description);
  const headingTokens = tokenize(headings);
  const tokens = [
    ...descriptionTokens, ...descriptionTokens, ...descriptionTokens,
    ...headingTokens, ...headingTokens,
    ...tokenize(body),
  ];
  documents.set(skill, tokens);
}

const documentFrequency = new Map();
for (const tokens of documents.values()) {
  for (const token of new Set(tokens)) {
    documentFrequency.set(token, (documentFrequency.get(token) ?? 0) + 1);
  }
}
const corpusSize = documents.size || 1;
const idf = new Map(
  [...documentFrequency].map(([token, count]) => [token, Math.log((corpusSize + 1) / (count + 0.5))]),
);
const skillVectors = new Map([...documents].map(([skill, tokens]) => [skill, termFrequency(tokens)]));

const casesPath = path.join(PACKAGE_ROOT, "evals", process.argv.includes("--bilingual") ? "bilingual.jsonl" : process.argv.includes("--transfer") ? "transfer.jsonl" : "cases.jsonl");
if (!(await pathExists(casesPath))) failures.push("evals/cases.jsonl is missing");

const cases = [];
if (failures.length === 0) {
  const lines = (await readFile(casesPath, "utf8")).split("\n").filter((line) => line.trim());
  for (const [index, line] of lines.entries()) {
    try {
      const entry = JSON.parse(line);
      if (typeof entry?.id !== "string" || typeof entry?.prompt !== "string" || !SKILL_IDS.includes(entry.expectedSkill)) {
        failures.push(`eval case ${index + 1} is malformed`);
        continue;
      }
      cases.push(entry);
    } catch (error) {
      failures.push(`eval case ${index + 1} is invalid JSON: ${error instanceof Error ? error.message : String(error)}`);
    }
  }
}

const graded = [];
for (const entry of cases) {
  const promptVector = termFrequency(tokenize(entry.prompt));
  const scored = [...skillVectors]
    .map(([skill, vector]) => ({ skill, score: cosineSimilarity(promptVector, vector, idf) }))
    .sort((left, right) => right.score - left.score || left.skill.localeCompare(right.skill, "en"));
  const [best, runnerUp] = scored;
  const expected = scored.find((item) => item.skill === entry.expectedSkill);
  graded.push({
    id: entry.id,
    expectedSkill: entry.expectedSkill,
    predictedSkill: best.skill,
    correct: best.skill === entry.expectedSkill,
    margin: Number((best.score - runnerUp.score).toFixed(6)),
    expectedRank: scored.findIndex((item) => item.skill === entry.expectedSkill) + 1,
    expectedScore: Number(expected.score.toFixed(6)),
  });
}

const correct = graded.filter((entry) => entry.correct);
const accuracy = graded.length === 0 ? 0 : correct.length / graded.length;
const top2Accuracy = graded.length === 0 ? 0 : graded.filter((entry) => entry.expectedRank <= 2).length / graded.length;
const meanMargin = correct.length === 0
  ? 0
  : correct.reduce((sum, entry) => sum + entry.margin, 0) / correct.length;
const ties = graded.filter((entry) => entry.margin <= 0);

if (graded.length < 24) failures.push("routing evals must cover at least twenty-four cases");
if (accuracy < MINIMUM_ACCURACY) {
  failures.push(`routing accuracy ${(accuracy * 100).toFixed(1)}% is below the ${(MINIMUM_ACCURACY * 100).toFixed(0)}% floor`);
}
if (meanMargin < MINIMUM_MEAN_MARGIN) {
  failures.push(`mean winning margin ${meanMargin.toFixed(4)} is below the ${MINIMUM_MEAN_MARGIN} separation floor`);
}
for (const tie of ties) failures.push(`eval ${tie.id} produced an ambiguous routing tie`);
for (const skill of SKILL_IDS) {
  if (!graded.some((entry) => entry.expectedSkill === skill)) failures.push(`no eval case targets ${skill}`);
}

// Which skill surfaces are hardest to tell apart? Useful even when the gate passes.
const confusions = new Map();
for (const entry of graded.filter((item) => !item.correct)) {
  const key = `${entry.expectedSkill} -> ${entry.predictedSkill}`;
  confusions.set(key, (confusions.get(key) ?? 0) + 1);
}

const report = {
  pass: failures.length === 0,
  scope: "Deterministic TF-IDF routing eval over the shipped skill surfaces. It invokes no model, grades no model output, and cannot certify a user target.",
  cases: graded.length,
  paired: graded.filter(x=>x.id.startsWith("paired-")).map(({id,predictedSkill,correct,margin})=>({id,predictedSkill,correct,margin})),
  accuracy: Number(accuracy.toFixed(4)),
  top2Accuracy: Number(top2Accuracy.toFixed(4)),
  meanWinningMargin: Number(meanMargin.toFixed(6)),
  thresholds: { minimumAccuracy: MINIMUM_ACCURACY, minimumMeanMargin: MINIMUM_MEAN_MARGIN },
  confusions: [...confusions].map(([pair, count]) => ({ pair, count })),
  misrouted: graded.filter((entry) => !entry.correct),
  failures,
};
process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
process.exit(report.pass ? 0 : 1);
