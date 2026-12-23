import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import { INTERNAL_IDENTITY, VERSION, VISIBLE_IDENTITY } from "../src/core/identity.mjs";
import {
  validateSourceEvidenceRecords,
  verifySourceEvidenceBundle,
} from "../src/core/source-evidence.mjs";

const sha = (value) => createHash("sha256").update(value).digest("hex");

async function fixture(root) {
  const relative = "Sources/Feature.swift";
  const source = Buffer.from([
    "import SwiftUI",
    "struct Feature: View {",
    "  var body: some View { Text(LocalizedStringKey(\"feature.title\")) }",
    "}",
    "",
  ].join("\n"));
  await mkdir(path.join(root, "Sources"), { recursive: true });
  await writeFile(path.join(root, relative), source);
  const excerpt = source.toString("utf8").split("\n").slice(1, 3).join("\n");
  const evidence = [{
    id: "feature-owner",
    authority: "target-source",
    path: relative,
    sha256: sha(source),
    bytes: source.length,
    locator: { startLine: 2, endLine: 3 },
    excerptSha256: sha(Buffer.from(excerpt)),
    observation: "This source region owns the feature body and its localized dominant content hierarchy.",
  }];
  const targetBinding = {
    runId: "run-source-evidence",
    promptSha256: "1".repeat(64),
    subjectSha256: "2".repeat(64),
    repositoryCommit: "working-tree",
    worktreeSha256: "3".repeat(64),
  };
  const bundle = {
    schemaVersion: "8.0",
    identity: { internal: INTERNAL_IDENTITY, visible: VISIBLE_IDENTITY, version: VERSION },
    targetBinding,
    evidence,
  };
  await writeFile(path.join(root, "source-evidence.json"), `${JSON.stringify(bundle, null, 2)}\n`);
  return { bundle, evidence, targetBinding, source };
}

test("resolves source files, exact bytes, line ranges, and excerpts without certifying a target", async () => {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-source-"));
  try {
    const { targetBinding } = await fixture(root);
    const result = await verifySourceEvidenceBundle({
      evidenceRoot: root,
      bundlePath: "source-evidence.json",
      expectedBinding: targetBinding,
    });
    assert.equal(result.valid, true, result.errors.join("\n"));
    assert.equal(result.sourceResolved, true);
    assert.equal(result.workflowEligible, true);
    assert.equal(result.targetCertified, false);
    assert.deepEqual(result.resolvedIds, ["feature-owner"]);
  } finally {
    await rm(root, { recursive: true, force: true });
  }
});

test("keeps an unbound source bundle structural and resolved but never workflow eligible", async () => {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-source-unbound-"));
  try {
    await fixture(root);
    const result = await verifySourceEvidenceBundle({
      evidenceRoot: root,
      bundlePath: "source-evidence.json",
    });
    assert.equal(result.valid, true, result.errors.join("\n"));
    assert.equal(result.structurallyValid, true);
    assert.equal(result.sourceResolved, true);
    assert.equal(result.targetBindingVerified, false);
    assert.equal(result.workflowEligible, false);
    assert.equal(result.requiresExpectedBinding, true);
    assert.equal(result.targetCertified, false);
  } finally {
    await rm(root, { recursive: true, force: true });
  }
});

test("rejects filler, traversal, dangling hashes, changed source, and target-binding drift", async () => {
  const structuralErrors = [];
  validateSourceEvidenceRecords([{
    id: "x",
    authority: "target-source",
    path: "../Feature.swift",
    sha256: "0".repeat(64),
    bytes: 1,
    locator: { startLine: 1, endLine: 1 },
    excerptSha256: "0".repeat(64),
    observation: "x",
  }], structuralErrors);
  assert.ok(structuralErrors.some((entry) => /relative|traversal/.test(entry)));
  assert.ok(structuralErrors.some((entry) => /substantive/.test(entry)));

  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-source-tamper-"));
  try {
    const { targetBinding } = await fixture(root);
    await writeFile(path.join(root, "Sources/Feature.swift"), "changed source\n");
    const result = await verifySourceEvidenceBundle({
      evidenceRoot: root,
      bundlePath: "source-evidence.json",
      expectedBinding: { ...targetBinding, worktreeSha256: "4".repeat(64) },
    });
    assert.equal(result.valid, false);
    assert.equal(result.workflowEligible, false);
    assert.ok(result.errors.some((entry) => /worktreeSha256 mismatch/.test(entry)));
    assert.ok(result.errors.some((entry) => /file hash mismatch|byte count mismatch|line range/.test(entry)));
  } finally {
    await rm(root, { recursive: true, force: true });
  }
});
