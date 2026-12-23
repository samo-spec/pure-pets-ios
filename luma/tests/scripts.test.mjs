import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdtemp, mkdir, readFile, realpath, rm, symlink, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import {
  PACKAGE_ROOT,
  assertSafeRelative,
  atomicWrite,
  copyFileTree,
  inventory,
  inventoryDigest,
  isWithin,
  loadAllowlist,
  pathExists,
  readJson,
  stableJson,
  walkFiles,
} from "../scripts/lib/release-utils.mjs";
import { verifyPackage } from "../scripts/verify-package.mjs";
import { MCP_TOOL_NAMES, SKILL_IDS } from "../src/core/manifest.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));

function runNode(scriptRelative, args = []) {
  return new Promise((resolve) => {
    const child = spawn(process.execPath, [path.join(PACKAGE_ROOT, scriptRelative), ...args], {
      cwd: PACKAGE_ROOT,
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => { stdout += chunk.toString(); });
    child.stderr.on("data", (chunk) => { stderr += chunk.toString(); });
    child.on("close", (exitCode) => resolve({ exitCode, stdout, stderr }));
  });
}

function parseReport(stdout) {
  const start = stdout.indexOf("{");
  assert.notEqual(start, -1, `expected a JSON report, received: ${stdout.slice(0, 400)}`);
  return JSON.parse(stdout.slice(start));
}

test("release-utils rejects every unsafe relative path form", () => {
  for (const value of [
    "../escape",
    "/absolute",
    "C:/drive",
    "a/../../b",
    "./leading",
    "trailing/",
    "double//segment",
    "",
    ".",
    "..",
    "back\\slash",
  ]) {
    assert.throws(() => assertSafeRelative(value), undefined, `${JSON.stringify(value)} must be rejected`);
  }
  for (const value of ["a", "a/b", "a/b/c.mjs", "skills/x-v8/SKILL.md"]) {
    assert.equal(assertSafeRelative(value), value);
  }
});

test("isWithin distinguishes containment from a shared name prefix", () => {
  assert.equal(isWithin("/tmp/root", "/tmp/root/child"), true);
  assert.equal(isWithin("/tmp/root", "/tmp/root"), true);
  assert.equal(isWithin("/tmp/root", "/tmp/rootless/child"), false);
  assert.equal(isWithin("/tmp/root", "/tmp/other"), false);
});

test("walkFiles returns sorted POSIX paths and refuses symlinks", async (t) => {
  const root = await realpath(await mkdtemp(path.join(os.tmpdir(), "v6-walk-")));
  t.after(() => rm(root, { recursive: true, force: true }));
  await mkdir(path.join(root, "nested", "deep"), { recursive: true });
  await writeFile(path.join(root, "b.txt"), "b\n");
  await writeFile(path.join(root, "a.txt"), "a\n");
  await writeFile(path.join(root, "nested", "deep", "c.txt"), "c\n");

  const files = await walkFiles(root);
  assert.deepEqual(files, ["a.txt", "b.txt", "nested/deep/c.txt"]);
  for (const relative of files) assert.equal(relative.includes("\\"), false);

  await symlink(path.join(root, "a.txt"), path.join(root, "link.txt"));
  await assert.rejects(walkFiles(root), /[Ss]ymbolic link/u);
});

test("inventory and inventoryDigest bind content, and the digest changes with content", async (t) => {
  const root = await realpath(await mkdtemp(path.join(os.tmpdir(), "v6-inventory-")));
  t.after(() => rm(root, { recursive: true, force: true }));
  await writeFile(path.join(root, "one.txt"), "one\n");
  await writeFile(path.join(root, "two.txt"), "two\n");

  const first = await inventory(root, await walkFiles(root));
  assert.equal(first.length, 2);
  for (const entry of first) {
    assert.match(entry.sha256, /^[a-f0-9]{64}$/u);
    assert.ok(entry.bytes > 0);
  }
  const firstDigest = inventoryDigest(first);
  assert.match(firstDigest, /^[a-f0-9]{64}$/u);
  // A stable input yields a stable digest.
  assert.equal(inventoryDigest(await inventory(root, await walkFiles(root))), firstDigest);

  await writeFile(path.join(root, "two.txt"), "two changed\n");
  assert.notEqual(inventoryDigest(await inventory(root, await walkFiles(root))), firstDigest);
});

test("copyFileTree reproduces content exactly and atomicWrite replaces in place", async (t) => {
  const root = await realpath(await mkdtemp(path.join(os.tmpdir(), "v6-copy-")));
  t.after(() => rm(root, { recursive: true, force: true }));
  const source = path.join(root, "source");
  const destination = path.join(root, "destination");
  await mkdir(path.join(source, "nested"), { recursive: true });
  await writeFile(path.join(source, "nested", "file.txt"), "content\n");
  await writeFile(path.join(source, "root.json"), '{"a":1}\n');

  const sourceFiles = await walkFiles(source);
  await copyFileTree(source, destination, sourceFiles);
  assert.equal(await readFile(path.join(destination, "nested", "file.txt"), "utf8"), "content\n");
  assert.equal(
    inventoryDigest(await inventory(destination, await walkFiles(destination))),
    inventoryDigest(await inventory(source, sourceFiles)),
  );

  // A copy path that escapes either root is refused.
  await assert.rejects(copyFileTree(source, destination, ["../escape.txt"]));

  const target = path.join(root, "atomic.txt");
  await atomicWrite(target, "first\n");
  assert.equal(await readFile(target, "utf8"), "first\n");
  await atomicWrite(target, "second\n");
  assert.equal(await readFile(target, "utf8"), "second\n");
  assert.deepEqual((await walkFiles(root)).filter((entry) => entry.includes(".tmp")), []);
});

test("readJson, stableJson, and pathExists behave predictably", async (t) => {
  const root = await realpath(await mkdtemp(path.join(os.tmpdir(), "v6-json-")));
  t.after(() => rm(root, { recursive: true, force: true }));
  const file = path.join(root, "value.json");
  await writeFile(file, '{"b":2,"a":1}\n');

  assert.deepEqual(await readJson(file), { b: 2, a: 1 });
  // Stable serialization is key-order independent.
  assert.equal(stableJson({ b: 2, a: 1 }), stableJson({ a: 1, b: 2 }));
  assert.notEqual(stableJson({ a: 1 }), stableJson({ a: 2 }));

  assert.equal(await pathExists(file), true);
  assert.equal(await pathExists(path.join(root, "absent.json")), false);

  await writeFile(path.join(root, "broken.json"), "{not json");
  await assert.rejects(readJson(path.join(root, "broken.json")));
});

test("the release allowlist loads and covers every shipped root entry", async () => {
  const allowlist = await loadAllowlist();
  assert.equal(allowlist.identity.internal, "luma");
  assert.equal(allowlist.identity.version, "1.0.0");
  for (const required of allowlist.requiredRootFiles) {
    assert.ok(await pathExists(path.join(PACKAGE_ROOT, required)), `${required} is required but missing`);
  }
  for (const required of allowlist.requiredRootDirectories) {
    assert.ok(await pathExists(path.join(PACKAGE_ROOT, required)), `${required} is required but missing`);
  }
  // Every required top-level entry must also be allowed, or the release can
  // never pass. Nested required paths are covered by their root directory.
  for (const required of allowlist.requiredRootFiles) {
    if (required.includes("/")) {
      const [topLevel] = required.split("/");
      assert.ok(allowlist.allowedRootDirectories.includes(topLevel), `${required} lives outside an allowed directory`);
      continue;
    }
    assert.ok(
      allowlist.allowedRootFiles.includes(required) || allowlist.generatedReleaseFiles.includes(required),
      `${required} is required but not allowlisted`,
    );
  }
});

test("the dependency-free lint runs clean over the shipped source", async () => {
  const { exitCode, stdout } = await runNode("scripts/lint.mjs");
  const report = parseReport(stdout);
  assert.equal(report.errors, 0, JSON.stringify(report.results, null, 2));
  assert.equal(report.pass, true);
  assert.equal(exitCode, 0);
  for (const rule of ["no-var", "no-console", "no-unused-import", "no-loose-equality", "no-focused-test"]) {
    assert.ok(report.rules.includes(rule), `${rule} should be an enforced rule`);
  }
});

test("the lint reports real defects in a fixture file", async (t) => {
  // Prove the lint is not vacuously passing by feeding it a known-bad file.
  const scratch = path.join(HERE, "..", "src", "__lint_probe__.mjs");
  t.after(() => rm(scratch, { force: true }));
  await writeFile(scratch, [
    "var legacy = 1;",
    "if (legacy == 1) { legacy += 1; }",
    "export const probe = legacy;",
    "",
  ].join("\n"));
  const { exitCode, stdout } = await runNode("scripts/lint.mjs");
  const report = parseReport(stdout);
  assert.equal(exitCode, 1);
  assert.equal(report.pass, false);
  const probe = report.results.find((entry) => entry.file.endsWith("__lint_probe__.mjs"));
  assert.ok(probe, "the probe file should be linted");
  const ids = probe.problems.map((problem) => problem.id);
  assert.ok(ids.includes("no-var"));
  assert.ok(ids.includes("no-loose-equality"));
});

test("routing verification reports the exact skill inventory and eval coverage", async () => {
  const { exitCode, stdout } = await runNode("scripts/verify-routing.mjs");
  const report = parseReport(stdout);
  assert.equal(exitCode, 0, JSON.stringify(report.failures));
  assert.deepEqual(report.failures, []);
  assert.deepEqual([...report.discovered].sort(), [...SKILL_IDS].sort());
  assert.ok(report.evalCases >= 24);
});

test("source and dist stay byte-identical", async () => {
  const { exitCode, stdout } = await runNode("scripts/verify-source-dist.mjs");
  const report = parseReport(stdout);
  assert.equal(exitCode, 0, JSON.stringify(report));
  assert.equal(report.pass, true);
});

test("package verification passes and covers the manifest, tools, and hygiene", async () => {
  const { exitCode, stdout } = await runNode("scripts/verify-package.mjs");
  const report = parseReport(stdout);
  assert.equal(exitCode, 0, JSON.stringify(report.checks.filter((check) => !check.pass), null, 2));
  assert.equal(report.pass, true);
  const ids = new Set(report.checks.map((check) => check.id));
  for (const expected of [
    "mcp-tool-inventory",
    "skill-inventory",
    "plugin-manifest-parity",
    "plugin-manifest-identity",
    "plugin-manifest-skill-references",
  ]) {
    assert.ok(ids.has(expected), `verify-package should run ${expected}`);
  }
  assert.ok(report.checks.length > 500, "package verification should be broad");
});

test("the live MCP server exposes exactly the declared tool surface", async () => {
  const { exitCode, stdout } = await runNode("scripts/mcp-smoke.mjs");
  const report = parseReport(stdout);
  assert.equal(exitCode, 0, JSON.stringify(report));
  assert.deepEqual([...report.tools].sort(), [...MCP_TOOL_NAMES].sort());
  assert.equal(report.identityValid, true);
});

test("evidence verification fails closed without host-injected trust", async () => {
  const { exitCode, stdout, stderr } = await runNode("scripts/verify-evidence.mjs");
  // No host trust config is exported here, so this must refuse rather than pass.
  assert.notEqual(exitCode, 0);
  assert.match(`${stdout}${stderr}`, /HOST_TRUST_CONFIG|BLOCKED\/UNVERIFIED|bundle/u);
});

test("the visual-review assembler produces a bundle its own verifier accepts", async (t) => {
  const { encodeSyntheticScreenPng } = await import("./helpers/png.mjs");
  const root = await realpath(await mkdtemp(path.join(os.tmpdir(), "v6-assemble-")));
  t.after(() => rm(root, { recursive: true, force: true }));

  const compact = { width: 393, height: 852 };
  const regular = { width: 1440, height: 960 };
  const specs = [
    ["baseline-ar", compact, "ar", "rtl", "light", "ready"],
    ["candidate-ar-compact", compact, "ar", "rtl", "light", "ready"],
    ["candidate-en-compact", compact, "en", "ltr", "light", "ready"],
    ["candidate-ar-regular", regular, "ar", "rtl", "dark", "expanded"],
    ["candidate-en-regular", regular, "en", "ltr", "dark", "expanded"],
  ];
  const descriptors = [];
  for (const [index, [id, viewport, locale, layoutDirection, colorScheme, state]] of specs.entries()) {
    const file = `${id}.png`;
    await writeFile(path.join(root, file), encodeSyntheticScreenPng({
      ...viewport,
      colorScheme,
      layoutDirection,
      seed: (index + 1) * 977,
    }));
    descriptors.push({ id, file, viewport, state, locale, layoutDirection, colorScheme });
  }
  await writeFile(path.join(root, "captures.json"), `${JSON.stringify({
    mode: "redesign",
    evidenceOrigin: "fixture",
    reviewerId: "independent-fixture-reviewer",
    implementationOwnerId: "fixture-implementation-owner",
    localeRequirements: { arabicRtl: true, englishLtr: true },
    baseline: descriptors[0],
    candidates: descriptors.slice(1),
  }, null, 2)}\n`);

  const { exitCode, stdout } = await runNode("scripts/assemble-visual-review.mjs", ["--root", root]);
  const report = parseReport(stdout);
  assert.equal(exitCode, 0, JSON.stringify(report.errors, null, 2));
  assert.equal(report.pass, true);
  assert.equal(report.structuralVisualReady, true);
  assert.equal(report.measuredCaptures.length, 4);
  assert.ok(report.mirroredCellComparisons >= 1);

  // The emitted bundle is a real file that verifies on its own.
  const written = JSON.parse(await readFile(path.join(root, "visual-review.json"), "utf8"));
  assert.equal(written.schemaVersion, "8.0");
  assert.equal(written.candidates.length, 4);
  for (const capture of written.candidates) assert.equal(capture.mediaType, "image/png");
  // Reviewer observations are explicit templates, not fabricated findings.
  assert.match(written.inspection.dimensions.productSpecificity.observation, /^TEMPLATE/u);
});

test("the assembler refuses an unmeasurable capture instead of emitting a bad bundle", async (t) => {
  const { encodeFlatPng } = await import("./helpers/png.mjs");
  const root = await realpath(await mkdtemp(path.join(os.tmpdir(), "v6-assemble-bad-")));
  t.after(() => rm(root, { recursive: true, force: true }));

  const compact = { width: 393, height: 852 };
  const descriptors = [];
  for (const id of ["baseline", "c1", "c2", "c3", "c4"]) {
    const file = `${id}.png`;
    await writeFile(path.join(root, file), encodeFlatPng(compact.width, compact.height, [247, 247, 249]));
    descriptors.push({
      id,
      file,
      viewport: compact,
      state: "ready",
      locale: "en",
      layoutDirection: "ltr",
      colorScheme: "light",
    });
  }
  await writeFile(path.join(root, "captures.json"), `${JSON.stringify({
    mode: "redesign",
    baseline: descriptors[0],
    candidates: descriptors.slice(1),
  }, null, 2)}\n`);

  const { exitCode, stdout, stderr } = await runNode("scripts/assemble-visual-review.mjs", ["--root", root]);
  assert.notEqual(exitCode, 0);
  assert.match(`${stdout}${stderr}`, /flat colour field|4\.5:1|distinct rendered|perceptually identical/u);
});

test("the assembler requires an explicit absolute root and a captures descriptor", async (t) => {
  const root = await realpath(await mkdtemp(path.join(os.tmpdir(), "v6-assemble-usage-")));
  t.after(() => rm(root, { recursive: true, force: true }));

  const noArguments = await runNode("scripts/assemble-visual-review.mjs");
  assert.notEqual(noArguments.exitCode, 0);
  assert.match(`${noArguments.stdout}${noArguments.stderr}`, /Usage: assemble-visual-review/u);

  const noDescriptor = await runNode("scripts/assemble-visual-review.mjs", ["--root", root]);
  assert.notEqual(noDescriptor.exitCode, 0);
  assert.match(`${noDescriptor.stdout}${noDescriptor.stderr}`, /captures\.json was not found/u);
});

test("the routing evals gate on discrimination, not substring presence", async () => {
  const { exitCode, stdout } = await runNode("scripts/run-evals.mjs");
  const report = parseReport(stdout);
  assert.equal(exitCode, 0, JSON.stringify(report.failures));
  assert.deepEqual(report.failures, []);
  assert.ok(report.cases >= 54, `expected a broad eval set, got ${report.cases}`);
  assert.ok(report.accuracy >= report.thresholds.minimumAccuracy);
  assert.ok(report.meanWinningMargin > report.thresholds.minimumMeanMargin);
  // Every skill must be represented, and the confusion list must be reported.
  assert.ok(Array.isArray(report.confusions));
  for (const skill of SKILL_IDS) {
    assert.ok(!report.failures.some((entry) => entry.includes(skill)), `${skill} is uncovered`);
  }
});

test("package verification inspects the requested root manifests rather than its own source root", async (t) => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), "v8-package-root-"));
  t.after(() => rm(temporary, { recursive: true, force: true }));
  const root = path.join(temporary, "swiftymax-nextgen-category-defining-v8");
  const config = await loadAllowlist(PACKAGE_ROOT);
  const files = await walkFiles(PACKAGE_ROOT, { ignoredTopLevel: config.releaseExcludedTopLevel });
  await copyFileTree(PACKAGE_ROOT, root, files);
  const changed = JSON.parse(await readFile(path.join(root, "plugin.json"), "utf8"));
  changed.description = "A changed extracted manifest must be compared with this extracted package's compatibility manifest.";
  await writeFile(path.join(root, "plugin.json"), JSON.stringify(changed));
  const report = await verifyPackage(root);
  assert.equal(report.pass, false);
  assert.equal(report.checks.find((check) => check.id === "plugin-manifest-parity").pass, false);
});
