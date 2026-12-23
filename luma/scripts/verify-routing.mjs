#!/usr/bin/env node
import { readFile, readdir } from "node:fs/promises";
import path from "node:path";

import { PACKAGE_ROOT, pathExists } from "./lib/release-utils.mjs";

import { pathToFileURL } from "node:url";

// Routing expectations come from the shared manifest so a new skill cannot be
// added without declaring what it is responsible for.
const { SKILL_REQUIRED_CONCEPTS, LEGACY_IDENTITY_PATTERN } = await import(
  pathToFileURL(path.join(PACKAGE_ROOT, "src", "core", "manifest.mjs")).href
);
const expected = SKILL_REQUIRED_CONCEPTS;
const skillsRoot = path.join(PACKAGE_ROOT, "skills");
const failures = [];
const discovered = (await readdir(skillsRoot, { withFileTypes: true })).filter((entry) => entry.isDirectory()).map((entry) => entry.name).sort();
if (JSON.stringify(discovered) !== JSON.stringify(Object.keys(expected).sort())) failures.push(`unexpected skill inventory: ${discovered.join(", ")}`);

for (const [name, concepts] of Object.entries(expected)) {
  const target = path.join(skillsRoot, name, "SKILL.md");
  if (!(await pathExists(target))) {
    failures.push(`${name}/SKILL.md is missing`);
    continue;
  }
  const text = await readFile(target, "utf8");
  const frontmatter = /^---\n([\s\S]*?)\n---(?:\n|$)/.exec(text.replaceAll("\r\n", "\n"));
  if (!frontmatter || !new RegExp(`^name:\\s*["']?${name}["']?\\s*$`, "m").test(frontmatter[1])) failures.push(`${name} frontmatter name is not exact`);
  for (const concept of concepts) if (!text.toLowerCase().includes(concept)) failures.push(`${name} does not state its ${concept} routing responsibility`);
}

const evalPath = path.join(PACKAGE_ROOT, "evals", "cases.jsonl");
const evalCases = [];
if (!(await pathExists(evalPath))) failures.push("evals/cases.jsonl is missing");
else {
  const lines = (await readFile(evalPath, "utf8")).split("\n").filter((line) => line.trim());
  for (const [index, line] of lines.entries()) {
    try {
      const entry = JSON.parse(line);
      if (!entry || typeof entry.id !== "string" || typeof entry.prompt !== "string" || !Object.hasOwn(expected, entry.expectedSkill)) {
        failures.push(`routing eval ${index + 1} is invalid`);
      } else evalCases.push(entry);
    } catch (error) {
      failures.push(`routing eval ${index + 1} is invalid JSON: ${error instanceof Error ? error.message : String(error)}`);
    }
  }
if (evalCases.length < 24) failures.push("routing evals must cover at least twenty-four LUMA cases");
  if (new Set(evalCases.map((entry) => entry.id)).size !== evalCases.length) failures.push("routing eval IDs must be unique");
  for (const skill of Object.keys(expected)) {
    if (!evalCases.some((entry) => entry.expectedSkill === skill)) failures.push(`routing evals do not cover ${skill}`);
  }
}

for (const sourceRoot of ["src", "skills", "evals"]) {
  const root = path.join(PACKAGE_ROOT, sourceRoot);
  if (!(await pathExists(root))) continue;
  const files = await (await import("./lib/release-utils.mjs")).walkFiles(root);
  for (const relative of files.filter((entry) => /\.(?:md|mjs|jsonl|yaml)$/.test(entry))) {
    const text = await readFile(path.join(root, ...relative.split("/")), "utf8");
    if (LEGACY_IDENTITY_PATTERN.test(text)) {
      failures.push(`${sourceRoot}/${relative} contains an earlier-generation identity dependency`);
    }
  }
}

const result = {
  pass: failures.length === 0,
  scope: "Structural skill inventory and explicit single-owner routing responsibilities; this does not invoke or grade a model",
  discovered,
  evalCases: evalCases.length,
  failures,
};
process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
if (!result.pass) process.exitCode = 1;
