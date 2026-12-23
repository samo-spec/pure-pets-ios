import test from "node:test";
import assert from "node:assert/strict";
import { CRITICAL_MODULE_GATES, checkCriticalCoverage } from "../scripts/lib/critical-coverage.mjs";

test("critical coverage gate accepts a complete, above-threshold Node report", () => {
  const rows = Object.keys(CRITICAL_MODULE_GATES).map((name) =>
    "ℹ   " + name + " | 100.00 | 100.00 | 100.00 |").join("\n");
  const result = checkCriticalCoverage(rows);
  assert.equal(result.pass, true);
  assert.equal(result.observed.length, Object.keys(CRITICAL_MODULE_GATES).length);
});

test("critical coverage gate fails closed on absent module or under-tested branch", () => {
  const all = Object.keys(CRITICAL_MODULE_GATES).map((name) =>
    "ℹ   " + name + " | 100.00 | 100.00 | 100.00 |").join("\n");
  assert.ok(checkCriticalCoverage(all.replace("crypto-crucible.mjs", "unknown-module.mjs")).failures.some((s) => s.includes("crypto-crucible")));
  const reduced = all.replace("crypto-crucible.mjs | 100.00 | 100.00", "crypto-crucible.mjs | 100.00 | 10.00");
  assert.ok(checkCriticalCoverage(reduced).failures.some((s) => s.includes("branches")));
});
