import assert from "node:assert/strict";
import test from "node:test";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import {
  classifyExecutionOwnership,
  planProjectExecution,
  satisfiesVersionRange,
  verifyExecutionReceipt,
} from "../src/core/execution-intelligence.mjs";
import { sha256Bytes } from "../src/evidence/primitives.mjs";
import { createToolRegistry } from "../src/mcp/tool-registry.mjs";
import { runCli } from "../src/cli.mjs";

async function backendFixture(t, options = {}) {
  const root = await mkdtemp(path.join(os.tmpdir(), "luma-execution-backend-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  await mkdir(path.join(root, "functions"), { recursive: true });
  await mkdir(path.join(root, "functions/src"), { recursive: true });
  await writeFile(path.join(root, "functions/src/index.js"), "export const backendReady = true;\\n");
  const packageManifest = {
    name: "pure-pets-functions",
    private: true,
    engines: { node: "22", npm: ">=10" },
    scripts: options.scripts ?? { build: "tsc", test: "node --test", lint: "eslint ." },
  };
  await writeFile(path.join(root, "functions/package.json"), JSON.stringify(packageManifest, null, 2) + "\n");
  await writeFile(path.join(root, "functions/package-lock.json"), "{\"lockfileVersion\":3}\n");
  await writeFile(path.join(root, "firebase.json"), JSON.stringify({ functions: [{ source: "functions" }] }, null, 2) + "\n");
  await writeFile(path.join(root, ".firebaserc"), JSON.stringify({ projects: { default: options.projectId ?? "pure-pets-49199" } }, null, 2) + "\n");
  return root;
}

function backendRequest(projectRoot, extra = {}) {
  return {
    projectRoot,
    platform: "backend",
    kind: "repair",
    mode: "implement",
    summary: "Fix a Firebase Cloud Function regression",
    ...extra,
  };
}

test("engine range evaluator handles major pins, comparators and rejects ambiguous ranges", () => {
  assert.equal(satisfiesVersionRange("22.18.0", "22").compatible, true);
  assert.equal(satisfiesVersionRange("26.7.0", "22").compatible, false);
  assert.equal(satisfiesVersionRange("22.18.0", ">=22.16.0 <27").compatible, true);
  assert.equal(satisfiesVersionRange("21.9.0", ">=22.16.0 <27").compatible, false);
  assert.equal(satisfiesVersionRange("22.18.0", ">=22 || >=24").compatible, null);
});

test("ownership routes native, backend and cross-boundary tasks to the correct authority", () => {
  const native = classifyExecutionOwnership({ platform: "ios", kind: "repair", summary: "Fix SwiftUI messaging composer" });
  assert.equal(native.owner, "LUMA_NATIVE");
  assert.equal(native.backendHandoff.required, false);
  assert.equal(native.executionMode, "FOCUSED_REPAIR");
  assert.equal(native.materialInventionRequired, false);

  const backend = classifyExecutionOwnership({ platform: "backend", kind: "repair", summary: "Fix Firebase Functions and Firestore rules" });
  assert.equal(backend.owner, "FIRECORE_BACKEND");
  assert.equal(backend.backendHandoff.skill, "pure-pets-firebase-mission-control-v4-sovereign");
  assert.equal(backend.materialInventionRequired, false);

  const mixed = classifyExecutionOwnership({
    platform: "ios",
    kind: "repair",
    summary: "Fix media upload from the iOS chat client and its Firebase Storage authorization",
    paths: ["Pure Pets Infra/functions/src/media.ts", "Pure Pets Users IOS/Chat.swift"],
  });
  assert.equal(mixed.owner, "COORDINATED_LUMA_FIRECORE");
  assert.deepEqual(mixed.domains, ["native", "backend"]);
  assert.equal(mixed.executionMode, "COORDINATED_CONTRACT_FIRST");
});

test("backend plan discovers Functions package, pins FIRECORE ownership and never invents deploy commands", async (t) => {
  const root = await backendFixture(t);
  const plan = await planProjectExecution(backendRequest(root));
  assert.equal(plan.valid, true, plan.blockers.join("; "));
  assert.equal(plan.ownership.owner, "FIRECORE_BACKEND");
  assert.equal(plan.handoff.required, true);
  assert.equal(plan.handoff.deploymentAllowed, false);
  assert.equal(plan.toolchains.node.nodeEngine, "22");
  assert.equal(plan.toolchains.node.packageManager, "npm");
  const build = plan.commands.find((command) => command.id === "node-build");
  assert.equal(build.argv.join(" "), "npm run build");
  assert.deepEqual(build.requiresSuccessful, ["node-version", "package-manager-version"]);
  assert.equal(plan.executionPolicy.preflightMustPassBeforeBuild, true);
  assert.ok(plan.commands.some((command) => command.id === "node-test" && command.argv.join(" ") === "npm run test"));
  assert.ok(plan.commands.every((command) => command.shell === false && command.deployment === false));
  assert.ok(!plan.commands.some((command) => /deploy/i.test(command.argv.join(" "))));
  assert.ok(plan.phases.some((phase) => phase.id === "firecore-preflight" && phase.owner === "FIRECORE"));
  assert.equal(plan.implementationAuthorized, false);
  assert.equal(plan.targetCertified, false);
});

test("backend plan blocks a known Node mismatch and conflicting package manager locks", async (t) => {
  const root = await backendFixture(t);
  const mismatch = await planProjectExecution(backendRequest(root, { runtime: { nodeVersion: "26.7.0" } }));
  assert.equal(mismatch.valid, false);
  assert.match(mismatch.blockers.join(" "), /Node toolchain mismatch/);

  await writeFile(path.join(root, "functions/pnpm-lock.yaml"), "lockfileVersion: '9.0'\n");
  const conflict = await planProjectExecution(backendRequest(root));
  assert.equal(conflict.valid, false);
  assert.match(conflict.blockers.join(" "), /Conflicting package manager lockfiles/);
});

test("backend plan discovers only task-relevant named test scripts and checks changed JavaScript syntax", async (t) => {
  const root = await backendFixture(t, {
    scripts: {
      "test:chat-messages": "node --test tests/chatMessages.test.js",
      "test:chat-media-storage-rules": "firebase emulators:exec --only firestore,storage node tests/chatMediaStorage.rules.test.js",
      "test:order-lifecycle": "node tests/orderLifecycle.test.js",
    },
  });
  await mkdir(path.join(root, "functions/src"), { recursive: true });
  await writeFile(path.join(root, "functions/src/chatMedia.js"), "export const mediaReady = true;\\n");
  const plan = await planProjectExecution(backendRequest(root, {
    summary: "Fix chat messages media upload and Firebase Storage rules",
    paths: ["functions/src/chatMedia.js"],
  }));
  assert.equal(plan.valid, true, plan.blockers.join("; "));
  assert.equal(plan.status, "READY_WITH_GAPS");
  assert.ok(plan.warnings.some((warning) => /syntax checks were generated/.test(warning)));
  assert.deepEqual(plan.toolchains.node.selectedTestScripts.map((item) => item.name), [
    "test:chat-media-storage-rules",
    "test:chat-messages",
  ]);
  assert.ok(plan.commands.some((command) => command.id === "node-test-chat-media-storage-rules"));
  assert.ok(plan.commands.some((command) => command.id === "node-test-chat-messages"));
  const syntax = plan.commands.find((command) => command.id === "node-syntax-1");
  assert.deepEqual(syntax.argv, ["node", "--check", "src/chatMedia.js"]);
  assert.equal(syntax.role, "syntax");
});

test("backend plan fails closed when Firebase project identity differs from the requested project", async (t) => {
  const root = await backendFixture(t, { projectId: "wrong-project" });
  const plan = await planProjectExecution(backendRequest(root, { expectedFirebaseProject: "pure-pets-49199" }));
  assert.equal(plan.valid, false);
  assert.match(plan.blockers.join(" "), /Firebase project mismatch/);
});

test("native repair plans do not force OMEGA invention and require a real Xcode scheme", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "luma-execution-ios-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  await mkdir(path.join(root, "Pure Pets.xcworkspace"), { recursive: true });
  await writeFile(path.join(root, "Pure Pets.xcworkspace/contents.xcworkspacedata"), "<Workspace/>\n");

  const missingScheme = await planProjectExecution({
    projectRoot: root,
    platform: "ios",
    kind: "repair",
    summary: "Fix SwiftUI messaging interaction",
  });
  assert.equal(missingScheme.valid, false);
  assert.match(missingScheme.blockers.join(" "), /explicit Xcode scheme/);
  assert.ok(missingScheme.commands.some((command) => command.id === "xcode-discover-schemes"));

  const repair = await planProjectExecution({
    projectRoot: root,
    platform: "ios",
    kind: "repair",
    summary: "Fix SwiftUI messaging interaction",
    scheme: "Pure Pets",
  });
  assert.equal(repair.valid, true, repair.blockers.join("; "));
  assert.equal(repair.ownership.materialInventionRequired, false);
  assert.ok(!repair.phases.some((phase) => phase.id === "creative-invention"));
  assert.ok(repair.commands.some((command) => command.id === "xcode-build-for-testing"));
  assert.equal(repair.toolchains.xcode.derivedData, "Xcode default DerivedData only");
  assert.equal(repair.toolchains.xcode.simulatorAllowed, false);
});

test("Android uses the project Gradle wrapper and blocks build/tests behind wrapper preflight", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "luma-execution-android-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  await writeFile(path.join(root, "settings.gradle.kts"), "rootProject.name = \"sample\"\\n");
  await writeFile(path.join(root, "gradlew"), "#!/bin/sh\\nexit 0\\n");
  const plan = await planProjectExecution({
    projectRoot: root,
    platform: "android",
    kind: "repair",
    summary: "Fix Kotlin Compose screen state",
  });
  assert.equal(plan.valid, true, plan.blockers.join("; "));
  assert.equal(plan.toolchains.gradle.wrapper, "bash ./gradlew");
  assert.ok(plan.commands.some((command) => command.id === "gradle-version"));
  assert.deepEqual(plan.commands.find((command) => command.id === "gradle-tests").requiresSuccessful, ["gradle-version"]);
  assert.deepEqual(plan.commands.find((command) => command.id === "gradle-assemble").requiresSuccessful, ["gradle-version"]);
  assert.equal(plan.commands.some((command) => command.argv[0] === "gradle"), false);
  assert.deepEqual(plan.commands.find((command) => command.id === "gradle-version").argv, ["bash", "./gradlew", "--version"]);
});

test("read-only backend audit never schedules implementation, build or test commands", async (t) => {
  const root = await backendFixture(t);
  const plan = await planProjectExecution(backendRequest(root, { mode: "audit" }));
  assert.equal(plan.valid, true, plan.blockers.join("; "));
  assert.equal(plan.ownership.readOnly, true);
  assert.ok(!plan.commands.some((command) => ["build", "test", "lint"].includes(command.role)));
  assert.ok(!plan.phases.some((phase) => phase.id === "backend-implementation"));
});

test("MCP exposes execution planning and receipt verification as read-only tools", async (t) => {
  const root = await backendFixture(t);
  const registry = createToolRegistry();
  const plan = await registry.call("luma_execution_plan", { request: backendRequest(root) });
  assert.equal(plan.valid, true);
  assert.equal(plan.readOnly, true);
  const invalid = await registry.call("luma_execution_receipt", { receipt: {} });
  assert.equal(invalid.valid, false);
  assert.equal(invalid.status, "BLOCKED/UNVERIFIED");
});

test("CLI exposes execution-plan and execution-verify commands", async (t) => {
  const root = await backendFixture(t);
  const requestPath = path.join(root, "luma-request.json");
  await writeFile(requestPath, JSON.stringify(backendRequest(root)));
  const plan = await runCli(["execution-plan", requestPath]);
  assert.equal(plan.exitCode, 0);
  assert.equal(JSON.parse(plan.output).ownership.owner, "FIRECORE_BACKEND");

  const receiptPath = path.join(root, "luma-receipt.json");
  await writeFile(receiptPath, JSON.stringify({ plan: {}, records: [] }));
  const receipt = await runCli(["execution-verify", receiptPath]);
  assert.equal(receipt.exitCode, 1);
  assert.equal(JSON.parse(receipt.output).valid, false);
});

test("execution receipt verifies exact commands, compatible runtime, hashed logs and stable manifests", async (t) => {
  const root = await backendFixture(t);
  const evidenceRoot = await mkdtemp(path.join(os.tmpdir(), "luma-execution-evidence-"));
  t.after(() => rm(evidenceRoot, { recursive: true, force: true }));
  const plan = await planProjectExecution(backendRequest(root, {
    runtime: { nodeVersion: "22.18.0", packageManagerVersion: "10.9.0" },
    sourceRevision: "abcdef0123456789",
    paths: ["functions/src/index.js"],
  }));
  assert.equal(plan.valid, true, plan.blockers.join("; "));
  assert.equal(plan.status, "READY_TO_EXECUTE");

  await mkdir(path.join(evidenceRoot, "logs"), { recursive: true });
  const records = [];
  const logs = {
    "node-version": "v22.18.0\n",
    "package-manager-version": "10.9.0\n",
    "node-build": "TypeScript build completed\n",
    "node-test": "2 tests passed\n",
    "node-lint": "Lint completed without findings\n",
  };
  let index = 0;
  for (const command of plan.commands.filter((item) => item.required)) {
    const content = logs[command.id];
    assert.ok(content, "missing fixture log for " + command.id);
    const logPath = "logs/" + command.id + ".log";
    await writeFile(path.join(evidenceRoot, logPath), content);
    records.push({
      commandId: command.id,
      argv: command.argv,
      cwd: command.cwd,
      exitCode: 0,
      sourceRevision: plan.sourceRevision,
      startedAt: new Date(Date.parse("2026-12-13T00:00:00.000Z") + index * 2000).toISOString(),
      completedAt: new Date(Date.parse("2026-12-13T00:00:00.000Z") + index * 2000 + 1000).toISOString(),
      logPath,
      logSha256: sha256Bytes(Buffer.from(content)),
      ...(command.role === "test" ? { testSummary: { tests: 2, passed: 2, failed: 0, skipped: 0 } } : {}),
    });
    index += 1;
  }
  assert.ok(index > 0);
  const receipt = await verifyExecutionReceipt({ plan, evidenceRoot, records });
  assert.equal(receipt.valid, true, receipt.errors?.join("; "));
  assert.equal(receipt.status, "RECEIPT_VALIDATED");
  assert.equal(receipt.executionVerified, false);
  assert.equal(receipt.hostExecutionAttested, false);
  assert.equal(receipt.receiptValidated, true);
  assert.equal(receipt.targetCertified, false);
  assert.equal(receipt.productionEligible, false);
  assert.ok(plan.sourceSnapshot.some((item) => item.path === "functions/src/index.js"));

  await writeFile(path.join(root, "functions/src/index.js"), "export const backendReady = false;\\n");
  const staleSource = await verifyExecutionReceipt({ plan, evidenceRoot, records });
  assert.equal(staleSource.valid, false);
  assert.match(staleSource.errors.join(" "), /Project manifest changed after planning: functions\/src\/index.js/);
});

test("execution receipt cannot be forged into readiness after a blocked toolchain plan", async (t) => {
  const root = await backendFixture(t);
  const blockedPlan = await planProjectExecution(backendRequest(root, {
    runtime: { nodeVersion: "26.7.0" },
    sourceRevision: "abcdef0123456789",
    paths: ["functions/src/index.js"],
  }));
  assert.equal(blockedPlan.valid, false);
  const forgedReady = { ...blockedPlan, valid: true, readyToExecute: true };
  const evidenceRoot = await mkdtemp(path.join(os.tmpdir(), "luma-forged-evidence-"));
  t.after(() => rm(evidenceRoot, { recursive: true, force: true }));
  const result = await verifyExecutionReceipt({ plan: forgedReady, evidenceRoot, records: [] });
  assert.equal(result.valid, false);
  assert.equal(result.status, "BLOCKED/UNVERIFIED");
  assert.match(result.errors.join(" "), /blocked or read-only plan/);
});

test("execution receipt rejects tampered logs, altered argv and missing required commands", async (t) => {
  const root = await backendFixture(t);
  const evidenceRoot = await mkdtemp(path.join(os.tmpdir(), "luma-execution-evidence-negative-"));
  t.after(() => rm(evidenceRoot, { recursive: true, force: true }));
  const plan = await planProjectExecution(backendRequest(root, {
    runtime: { nodeVersion: "22.18.0", packageManagerVersion: "10.9.0" },
    sourceRevision: "abcdef0123456789",
    paths: ["functions/src/index.js"],
  }));
  await mkdir(path.join(evidenceRoot, "logs"), { recursive: true });
  const records = [];
  let index = 0;
  for (const command of plan.commands.filter((item) => item.required)) {
    const content = command.id === "node-version" ? "v22.18.0\n"
      : command.id === "package-manager-version" ? "10.9.0\n" : "successful output\n";
    const logPath = "logs/" + command.id + ".log";
    await writeFile(path.join(evidenceRoot, logPath), content);
    records.push({
      commandId: command.id,
      argv: command.argv,
      cwd: command.cwd,
      exitCode: 0,
      sourceRevision: plan.sourceRevision,
      startedAt: new Date(Date.parse("2026-12-13T00:00:00.000Z") + index * 2000).toISOString(),
      completedAt: new Date(Date.parse("2026-12-13T00:00:00.000Z") + index * 2000 + 1000).toISOString(),
      logPath,
      logSha256: sha256Bytes(Buffer.from(content)),
      ...(command.role === "test" ? { testSummary: { tests: 1, passed: 1, failed: 0, skipped: 0 } } : {}),
    });
    index += 1;
  }
  const altered = records.map((record) => record.commandId === "node-build"
    ? { ...record, argv: ["npm", "run", "deploy"] }
    : record);
  const badArgv = await verifyExecutionReceipt({ plan, evidenceRoot, records: altered });
  assert.equal(badArgv.valid, false);
  assert.match(badArgv.errors.join(" "), /argv or working directory differs/);

  const outOfOrder = records.map((record) => record.commandId === "node-build"
    ? { ...record, startedAt: "2026-12-13T00:00:00.000Z", completedAt: "2026-12-13T00:00:00.500Z" }
    : record);
  const orderFailure = await verifyExecutionReceipt({ plan, evidenceRoot, records: outOfOrder });
  assert.equal(orderFailure.valid, false);
  assert.match(orderFailure.errors.join(" "), /prerequisite completed after this command started/);

  const missing = await verifyExecutionReceipt({ plan, evidenceRoot, records: records.slice(0, -1) });
  assert.equal(missing.valid, false);
  assert.match(missing.errors.join(" "), /Missing required command receipt/);

  await writeFile(path.join(evidenceRoot, records[0].logPath), "tampered\n");
  const tampered = await verifyExecutionReceipt({ plan, evidenceRoot, records });
  assert.equal(tampered.valid, false);
  assert.equal(tampered.status, "RECEIPT_FAILED/BLOCKED");
  assert.match(tampered.errors.join(" "), /Log bytes do not match/);
});

test("PP Apple targets preserve the user-owned Xcode session even when given a scheme and device", async t => {
  const base = await mkdtemp(path.join(os.tmpdir(), "luma-pp-policy-"));
  t.after(() => rm(base, { recursive: true, force: true }));
  const root = path.join(base, "PurePetsProjects", "Example");
  await mkdir(path.join(root, "Product.xcworkspace"), { recursive: true });
  await writeFile(path.join(root, "Product.xcworkspace/contents.xcworkspacedata"), "<Workspace/>");
  for (const mode of ["implement","audit"]) {
    const plan = await planProjectExecution({
      projectRoot: root, platform: "ipados", kind: "repair", mode,
      summary: "Review one UIKit navigation action", scheme: "Product", physicalDeviceId: "12345678", physicalDeviceConfirmed: true,
    });
    assert.equal(plan.readyToExecute, false);
    assert.equal(plan.toolchains.xcode.mode, "USER_OWNED_GUI");
    assert.equal(plan.toolchains.xcode.nativeExecution, "NOT_RUN");
    assert.ok(plan.sourceSnapshot.length);
    assert.equal(plan.commands.length, 0);
    assert.equal(plan.valid, mode === "audit");
  }
});
