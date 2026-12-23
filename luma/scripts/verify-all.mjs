#!/usr/bin/env node
import { spawn } from "node:child_process";
import path from "node:path";

import { PACKAGE_ROOT } from "./lib/release-utils.mjs";

// The documented aggregate gate now runs the same stages as the release
// pipeline, including lint and the coverage thresholds. Earlier versions ran
// run-tests without --coverage, so the documented command never enforced them.
const stages = [
  { script: "build.mjs", args: [] },
  { script: "static-analysis.mjs", args: [] },
  { script: "lint.mjs", args: [] },
  { script: "verify-package.mjs", args: [] },
  { script: "verify-source-dist.mjs", args: [] },
  { script: "run-tests.mjs", args: ["--coverage"] },
  { script: "capability-audit.mjs", args: [] },
  { script: "verify-routing.mjs", args: [] },
  { script: "run-evals.mjs", args: [] },
  { script: "run-evals.mjs", args: ["--transfer"] },
  { script: "run-evals.mjs", args: ["--bilingual"] },
  { script: "run-invention-evals.mjs", args: [] },
  { script: "run-v8-evals.mjs", args: [] },
  { script: "run-v10-evals.mjs", args: [] },
  { script: "mcp-smoke.mjs", args: [] },
];

const completed = [];
for (const { script, args } of stages) {
  const scriptPath = path.join(PACKAGE_ROOT, "scripts", script);
  const code = await new Promise((resolve, reject) => {
    const child = spawn(process.execPath, [scriptPath, ...args], { cwd: PACKAGE_ROOT, stdio: "inherit" });
    child.once("error", reject);
    child.once("exit", (exitCode, signal) => resolve(signal ? 1 : (exitCode ?? 1)));
  });
  if (code !== 0) throw new Error(`Verification stopped at scripts/${script}`);
  completed.push(args.length ? `${script} ${args.join(" ")}` : script);
}

process.stdout.write(`${JSON.stringify({
  pass: true,
  stages: completed,
  scope: "Package build, isolated ESLint/typecheck, repository lint, identity/hygiene, source/dist parity, regression with coverage, routing, invention, V8 adversarial, V10 computational and real MCP smoke evals",
  targetEvidence: "SEPARATE; remains BLOCKED/UNVERIFIED until npm run evidence passes for the current target bundle",
}, null, 2)}\n`);
