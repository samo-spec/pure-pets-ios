#!/usr/bin/env node
import { spawn } from "node:child_process";
import path from "node:path";

import { PACKAGE_ROOT, pathExists, walkFiles } from "./lib/release-utils.mjs";
import { executionPolicyFromEnvironment } from "../src/core/execution-policy.mjs";
import { checkCriticalCoverage } from "./lib/critical-coverage.mjs";

const executionPolicy = executionPolicyFromEnvironment(process.env);
if (executionPolicy.skipTests) {
  process.stderr.write(`${JSON.stringify({
    pass: false,
    skipped: true,
    status: "BLOCKED/UNVERIFIED",
    reason: executionPolicy.skipReason,
    rule: "Skipped tests never count as passing evidence or release validation",
  }, null, 2)}\n`);
  process.exit(3);
}

const coverage = process.argv.slice(2).includes("--coverage");
const testsRoot = path.join(PACKAGE_ROOT, "tests");
if (!(await pathExists(testsRoot))) throw new Error("tests/ is missing");
const tests = (await walkFiles(testsRoot))
  .filter((relative) => /\.test\.(?:js|mjs)$/.test(relative))
  .map((relative) => path.join(testsRoot, ...relative.split("/")));
if (tests.length === 0) throw new Error("No *.test.js or *.test.mjs files were discovered");

const args = [];
if (coverage) {
  args.push(
    "--experimental-test-coverage",
    "--test-coverage-lines=85",
    "--test-coverage-functions=85",
    "--test-coverage-branches=60",
    `--test-coverage-include=${path.join(PACKAGE_ROOT, "src", "**", "*.mjs")}`,
    // scripts/lib holds the reusable release-integrity logic and is measured
    // alongside src. The top-level scripts are process entry points; they are
    // covered behaviourally by tests/scripts.test.mjs, which spawns each one and
    // asserts its exit code and report shape.
    `--test-coverage-include=${path.join(PACKAGE_ROOT, "scripts", "lib", "**", "*.mjs")}`,
  );
}
args.push("--test-concurrency=2", "--test", ...tests);

const child = spawn(process.execPath, args, { cwd: PACKAGE_ROOT, stdio: ["inherit", "pipe", "pipe"] });
let coverageReport = "";
for (const { source, sink } of [{ source: child.stdout, sink: process.stdout }, { source: child.stderr, sink: process.stderr }]) {
  source.on("data", (chunk) => {
    sink.write(chunk);
    if (coverage) coverageReport += chunk.toString("utf8");
  });
}
child.once("error", (error) => {
  process.stderr.write(String(error.stack || error.message) + "\n");
  process.exitCode = 1;
});
child.once("exit", (code, signal) => {
  if (signal) process.stderr.write("Test runner terminated by " + signal + "\n");
  let passed = code === 0 && !signal;
  if (coverage && passed) {
    const criticalCoverageGate = checkCriticalCoverage(coverageReport);
    process.stdout.write(JSON.stringify({ criticalCoverageGate }, null, 2) + "\n");
    if (!criticalCoverageGate.pass) passed = false;
  }
  process.exitCode = passed ? 0 : 1;
});
