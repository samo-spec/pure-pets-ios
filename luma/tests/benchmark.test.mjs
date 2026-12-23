import assert from "node:assert/strict";
import { createPublicKey, generateKeyPairSync } from "node:crypto";
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import {
  benchmarkBundleAttestationStatement,
  benchmarkGradeAttestationStatement,
  benchmarkProofAttestationStatement,
  benchmarkRunAttestationStatement,
  verifyBenchmarkBundle,
} from "../src/evidence/benchmark.mjs";
import {
  NEXTGEN_V10_IDENTITY,
} from "../src/evidence/contract.mjs";
import { sha256Bytes } from "../src/evidence/primitives.mjs";
import { inspectUiRecord, compareUiRuns, UI_CRITERIA, UI_SCHEMA } from "../src/evidence/ui-intelligence.mjs";
import { encodeSyntheticScreenPng } from "./helpers/png.mjs";
import { signRoleStatement } from "../src/evidence/signing.mjs";
import { createHostTrustContext } from "../src/evidence/trust.mjs";

const TOOL = Object.freeze({ name: "nextgen-v10-benchmark-runner", version: "1.0.0" });

async function writeJson(root, relative, value) {
  const body = `${JSON.stringify(value, null, 2)}\n`;
  const absolute = path.join(root, ...relative.split("/"));
  await mkdir(path.dirname(absolute), { recursive: true });
  await writeFile(absolute, body);
  const buffer = Buffer.from(body);
  return { path: relative, sha256: sha256Bytes(buffer), bytes: buffer.length };
}

async function writeText(root, relative, content, mediaType = "text/plain") {
  const absolute = path.join(root, ...relative.split("/"));
  await mkdir(path.dirname(absolute), { recursive: true });
  await writeFile(absolute, content);
  const buffer = Buffer.from(content);
  return { path: relative, sha256: sha256Bytes(buffer), bytes: buffer.length, mediaType };
}

function makeAttestation(role, statement, state, signedAt) {
  const key = state.keys[role];
  return {
    keyId: key.keyId,
    role,
    signedAt,
    signature: signRoleStatement({
      domain: state.domain,
      policySha256: state.policySha256,
      keyId: key.keyId,
      role,
      signedAt,
      statement,
      privateKey: key.privateKey,
    }),
  };
}

async function createSyntheticBenchmarkFixture(root, nowMs = Date.now(), options = {}) {
  const roles = ["benchmark-runner", "benchmark-grader", "benchmark-proof", "native-runner"];
  const keys = Object.fromEntries(roles.map((role) => {
    const pair = generateKeyPairSync("ed25519");
    return [role, {
      keyId: `${role}-key`,
      principalId: options.principalOverrides?.[role] ?? `${role}-principal`,
      privateKey: pair.privateKey,
      publicKeyPem: pair.publicKey.export({ type: "spki", format: "pem" }).toString("utf8"),
    }];
  }));

  const defaultObservedAt = new Date(nowMs - 5_000).toISOString();
  const timestamps = {
    issuedAt: new Date(nowMs - 60_000).toISOString(),
    observedAt: defaultObservedAt,
    ...options.timestamps,
  };

  const benchmarkId = options.benchmarkId ?? "benchmark-v10-synthetic";
  const promptFile = await writeText(root, "prompt.txt", "Refactor market item editor with responsive craft.\n");

  const expectedBenchmark = {
    benchmarkId,
    promptSha256: promptFile.sha256,
    subjectSha256: "2".repeat(64),
    repository: { commit: "abc1234", worktreeSha256: "3".repeat(64) },
    device: {
      id: "physical-iphone-13-pro-max",
      model: "iPhone 13 Pro Max",
      kind: "physical",
      platform: "ios",
      osVersion: "18.0",
      connection: "connected",
    },
    ...options.expectedBenchmarkOverrides,
  };

  const isSynthetic = options.synthetic ?? true;
  const claimScope = isSynthetic ? "unit-test-only" : "observed-sample-only";

  const policy = {
    schemaVersion: "8.0",
    identity: NEXTGEN_V10_IDENTITY,
    policyId: "synthetic-benchmark-policy",
    issuedAt: timestamps.issuedAt,
    maxEvidenceAgeSeconds: 3600,
    maxFutureSkewSeconds: 5,
    synthetic: isSynthetic,
    claimScope,
    allowedTools: [TOOL],
    keys: roles.map((role) => ({
      keyId: keys[role].keyId,
      role,
      principalId: keys[role].principalId,
      publicKeyPem: keys[role].publicKeyPem,
    })),
    ...options.policyOverrides,
  };
  const policyFile = await writeJson(root, "policy.json", policy);

  const expectedSigners = roles.map((role) => ({
    keyId: keys[role].keyId,
    role,
    principalId: keys[role].principalId,
    publicKeySha256: sha256Bytes(
      createPublicKey(keys[role].publicKeyPem).export({ type: "spki", format: "der" }),
    ),
  }));

  const hostContext = createHostTrustContext({
    expectedPolicySha256: policyFile.sha256,
    purpose: isSynthetic ? "synthetic-test" : "benchmark",
    currentTimeMs: nowMs,
    expectedBenchmark,
    expectedSigners,
    ...options.hostTrustOverrides,
  });

  const state = { keys, policySha256: policyFile.sha256, domain: "" };

  // Outputs
  const baselineOutput = await writeText(root, "runs/baseline-out.txt", options.uiPair ? JSON.stringify(options.uiPair[0]) : "Baseline screen output v1\n");
  const pluginOutput = await writeText(root, "runs/plugin-out.txt", options.uiPair ? JSON.stringify(options.uiPair[1]) : "Plugin screen output v1\n");

  // Runs
  const runBaseline = {
    id: "run-baseline-1",
    condition: "baseline",
    agentTier: "standard",
    repetition: 1,
    sessionId: "session-baseline-1",
    promptSha256: promptFile.sha256,
    subjectSha256: expectedBenchmark.subjectSha256,
    repository: expectedBenchmark.repository,
    device: expectedBenchmark.device,
    tool: TOOL,
    observedAt: timestamps.observedAt,
    output: baselineOutput,
    attestations: [],
  };
  state.domain = "swiftymax-nextgen-v10/benchmark-run";
  runBaseline.attestations = [
    makeAttestation("benchmark-runner", benchmarkRunAttestationStatement(benchmarkId, runBaseline), state, timestamps.observedAt),
    makeAttestation("benchmark-proof", benchmarkRunAttestationStatement(benchmarkId, runBaseline), state, timestamps.observedAt),
  ];

  const runPlugin = {
    id: "run-plugin-1",
    condition: "plugin",
    agentTier: "standard",
    repetition: 1,
    sessionId: "session-plugin-1",
    promptSha256: promptFile.sha256,
    subjectSha256: expectedBenchmark.subjectSha256,
    repository: expectedBenchmark.repository,
    device: expectedBenchmark.device,
    tool: TOOL,
    observedAt: timestamps.observedAt,
    output: pluginOutput,
    attestations: [],
  };
  runPlugin.attestations = [
    makeAttestation("benchmark-runner", benchmarkRunAttestationStatement(benchmarkId, runPlugin), state, timestamps.observedAt),
    makeAttestation("benchmark-proof", benchmarkRunAttestationStatement(benchmarkId, runPlugin), state, timestamps.observedAt),
  ];

  // Grades
  const gradeArtifactBaseline = {
    schemaVersion: "8.0",
    runId: "run-baseline-1",
    condition: "baseline",
    score: 65,
    rationale: options.uiPair ? UI_SCHEMA + "/" + baselineOutput.sha256 : "Adequate baseline implementation without polish.",
  };
  const gradeArtifactPlugin = {
    schemaVersion: "8.0",
    runId: "run-plugin-1",
    condition: "plugin",
    score: 95,
    rationale: options.uiPair ? UI_SCHEMA + "/" + pluginOutput.sha256 : "Exceptional category-defining implementation.",
  };
  const gradeArtFileBaseline = await writeText(root, "grades/baseline-grade.json", JSON.stringify(gradeArtifactBaseline, null, 2), "application/json");
  const gradeArtFilePlugin = await writeText(root, "grades/plugin-grade.json", JSON.stringify(gradeArtifactPlugin, null, 2), "application/json");

  const gradeBaseline = {
    id: "grade-baseline-1",
    runId: "run-baseline-1",
    tool: TOOL,
    observedAt: timestamps.observedAt,
    artifact: gradeArtFileBaseline,
    attestations: [],
  };
  state.domain = "swiftymax-nextgen-v10/benchmark-grade";
  gradeBaseline.attestations = [
    makeAttestation("benchmark-grader", benchmarkGradeAttestationStatement(benchmarkId, gradeBaseline, gradeArtifactBaseline), state, timestamps.observedAt),
    makeAttestation("benchmark-proof", benchmarkGradeAttestationStatement(benchmarkId, gradeBaseline, gradeArtifactBaseline), state, timestamps.observedAt),
  ];

  const gradePlugin = {
    id: "grade-plugin-1",
    runId: "run-plugin-1",
    tool: TOOL,
    observedAt: timestamps.observedAt,
    artifact: gradeArtFilePlugin,
    attestations: [],
  };
  gradePlugin.attestations = [
    makeAttestation("benchmark-grader", benchmarkGradeAttestationStatement(benchmarkId, gradePlugin, gradeArtifactPlugin), state, timestamps.observedAt),
    makeAttestation("benchmark-proof", benchmarkGradeAttestationStatement(benchmarkId, gradePlugin, gradeArtifactPlugin), state, timestamps.observedAt),
  ];

  // Proof Layers
  const outputs = { [runBaseline.id]:baselineOutput.sha256, [runPlugin.id]:pluginOutput.sha256 };
  const runtimeProofFile = await writeText(root, "proofs/runtime.txt", options.uiPair ? JSON.stringify({kind:"native-runtime",outputs}) : "native runtime proof ok\n");
  const motionProofFile = await writeText(root, "proofs/motion.txt", options.uiPair ? JSON.stringify({kind:"native-motion",outputs}) : "native motion proof ok\n");

  const proofRuntime = {
    id: "proof-native-runtime-1",
    kind: "native-runtime",
    tool: TOOL,
    observedAt: timestamps.observedAt,
    artifact: runtimeProofFile,
    attestations: [],
  };
  state.domain = "swiftymax-nextgen-v10/benchmark-proof-layer";
  proofRuntime.attestations = [
    makeAttestation("native-runner", benchmarkProofAttestationStatement(benchmarkId, proofRuntime), state, timestamps.observedAt),
    makeAttestation("benchmark-proof", benchmarkProofAttestationStatement(benchmarkId, proofRuntime), state, timestamps.observedAt),
  ];

  const proofMotion = {
    id: "proof-native-motion-1",
    kind: "native-motion",
    tool: TOOL,
    observedAt: timestamps.observedAt,
    artifact: motionProofFile,
    attestations: [],
  };
  proofMotion.attestations = [
    makeAttestation("native-runner", benchmarkProofAttestationStatement(benchmarkId, proofMotion), state, timestamps.observedAt),
    makeAttestation("benchmark-proof", benchmarkProofAttestationStatement(benchmarkId, proofMotion), state, timestamps.observedAt),
  ];

  // Bundle
  const bundle = {
    schemaVersion: "8.0",
    identity: NEXTGEN_V10_IDENTITY,
    synthetic: isSynthetic,
    claimScope,
    generatedAt: timestamps.observedAt,
    policyPath: policyFile.path,
    benchmarkId,
    mode: "artifact-before-after",
    prompt: { path: promptFile.path, sha256: promptFile.sha256, bytes: promptFile.bytes },
    runs: [runBaseline, runPlugin],
    grades: [gradeBaseline, gradePlugin],
    proofLayers: [proofRuntime, proofMotion],
    attestations: [],
  };
  state.domain = "swiftymax-nextgen-v10/benchmark-bundle";
  bundle.attestations = [
    makeAttestation("benchmark-proof", benchmarkBundleAttestationStatement(bundle), state, timestamps.observedAt),
  ];

  const bundleFile = await writeJson(root, "benchmark.json", bundle);

  return {
    root,
    nowMs,
    hostContext,
    bundleFile,
    policyFile,
    keys,
    state,
    timestamps,
    expectedBenchmark,
    benchmarkId,
    promptFile,
  };
}

test("verifyBenchmarkBundle: validates a well-formed synthetic benchmark fixture", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v10-benchmark-test-"));
  t.after(() => rm(root, { recursive: true, force: true }));

  const fixture = await createSyntheticBenchmarkFixture(root);
  const result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);

  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.synthetic, true);
  assert.equal(result.releaseEligible, false);
  assert.equal(result.identicalPrompt, true);
  assert.equal(result.observedRuns, 2);
  assert.equal(result.matchedPairs, 1);
  assert.equal(result.grades, 2);
  assert.equal(result.proofLayers, 2);
  assert.equal(result.observedScoreDelta, 30.0);
  assert.equal(result.universalEligible, false);
  assert.deepEqual(result.errors, []);
});

test("verifyBenchmarkBundle: fails closed on invalid host trust and missing input", async () => {
  const noContext = await verifyBenchmarkBundle(null, null);
  assert.equal(noContext.valid, false);
  assert.ok(noContext.errors.some((e) => /host-created trust context is required/.test(e)));

  const root = await mkdtemp(path.join(os.tmpdir(), "v10-benchmark-fail-"));
  const fixture = await createSyntheticBenchmarkFixture(root);

  const missingRoot = await verifyBenchmarkBundle({}, fixture.hostContext);
  assert.equal(missingRoot.valid, false);
  assert.ok(missingRoot.errors.some((e) => /evidenceRoot/.test(e)));

  const missingBundle = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "nonexistent.json" }, fixture.hostContext);
  assert.equal(missingBundle.valid, false);
  assert.ok(missingBundle.errors.some((e) => /benchmark bundle:/.test(e)));

  await rm(root, { recursive: true, force: true });
});

test("verifyBenchmarkBundle: fails closed on schemaVersion, identity, and benchmarkId mismatches", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v10-benchmark-mismatch-"));
  t.after(() => rm(root, { recursive: true, force: true }));

  const fixture = await createSyntheticBenchmarkFixture(root);
  const bundlePath = path.join(root, "benchmark.json");
  const originalJson = JSON.parse(await import("node:fs").then((fs) => fs.readFileSync(bundlePath, "utf8")));

  // 1. schemaVersion mismatch
  await writeFile(bundlePath, JSON.stringify({ ...originalJson, schemaVersion: "7.0" }, null, 2));
  let result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /benchmark schemaVersion must be 8.0/.test(e)));

  // 2. identity mismatch
  await writeFile(bundlePath, JSON.stringify({ ...originalJson, identity: { internal: "wrong", visible: "Wrong", version: "1.0.0" } }, null, 2));
  result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /benchmark LUMA identity mismatch/.test(e)));

  // 3. benchmarkId mismatch
  await writeFile(bundlePath, JSON.stringify({ ...originalJson, benchmarkId: "unmatched-id" }, null, 2));
  result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /benchmark ID mismatch/.test(e)));
});

test("verifyBenchmarkBundle: rejects runner self-attesting proof and grader self-attesting proof", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v10-benchmark-self-proof-"));
  t.after(() => rm(root, { recursive: true, force: true }));

  // Same principal for runner and proof
  const sharedPrincipal = "shared-runner-and-proof";
  const fixture = await createSyntheticBenchmarkFixture(root, Date.now(), {
    principalOverrides: {
      "benchmark-runner": sharedPrincipal,
      "benchmark-proof": sharedPrincipal,
    },
  });

  const result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /runner cannot attest benchmark proof/.test(e)));
});

test("verifyBenchmarkBundle: rejects grader grading their own runner run", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v10-benchmark-grader-runner-"));
  t.after(() => rm(root, { recursive: true, force: true }));

  // Same principal for runner and grader
  const sharedPrincipal = "shared-runner-and-grader";
  const fixture = await createSyntheticBenchmarkFixture(root, Date.now(), {
    principalOverrides: {
      "benchmark-runner": sharedPrincipal,
      "benchmark-grader": sharedPrincipal,
    },
  });

  const result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /self-attested by forbidden principal shared-runner-and-grader/.test(e)));
});

test("verifyBenchmarkBundle: rejects identical outputs or copied session across matched pair", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v10-benchmark-copied-"));
  t.after(() => rm(root, { recursive: true, force: true }));

  const fixture = await createSyntheticBenchmarkFixture(root);
  const bundlePath = path.join(root, "benchmark.json");
  const bundle = JSON.parse(await import("node:fs").then((fs) => fs.readFileSync(bundlePath, "utf8")));

  // Copy plugin output to baseline output
  bundle.runs[1].output = { ...bundle.runs[0].output };
  bundle.runs[1].sessionId = bundle.runs[0].sessionId;

  await writeFile(bundlePath, JSON.stringify(bundle, null, 2));

  const result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /reuses an output path|reuses copied output bytes/.test(e)));
});

test("verifyBenchmarkBundle: rejects native runner self-attesting benchmark proof in proof layer", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v10-benchmark-native-proof-"));
  t.after(() => rm(root, { recursive: true, force: true }));

  const sharedPrincipal = "shared-native-and-proof";
  const fixture = await createSyntheticBenchmarkFixture(root, Date.now(), {
    principalOverrides: {
      "native-runner": sharedPrincipal,
      "benchmark-proof": sharedPrincipal,
    },
  });

  const result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /native runner cannot attest benchmark proof/.test(e)));
});

test("verifyBenchmarkBundle: rejects fewer than two runs and duplicate proof kinds", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v10-benchmark-few-runs-"));
  t.after(() => rm(root, { recursive: true, force: true }));

  const fixture = await createSyntheticBenchmarkFixture(root);
  const bundlePath = path.join(root, "benchmark.json");
  const bundle = JSON.parse(await import("node:fs").then((fs) => fs.readFileSync(bundlePath, "utf8")));

  // 1. Only 1 run
  bundle.runs = [bundle.runs[0]];
  bundle.grades = [bundle.grades[0]];
  await writeFile(bundlePath, JSON.stringify(bundle, null, 2));

  let result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /benchmark requires at least one baseline and one plugin run/.test(e)));

  // 2. Duplicate proofLayer kind
  bundle.runs = [bundle.runs[0], { ...bundle.runs[0], id: "run-plugin-1", condition: "plugin", sessionId: "sess-2" }];
  bundle.proofLayers = [bundle.proofLayers[0], { ...bundle.proofLayers[0], id: "proof-duplicate" }];
  await writeFile(bundlePath, JSON.stringify(bundle, null, 2));

  result = await verifyBenchmarkBundle({ evidenceRoot: root, bundlePath: "benchmark.json" }, fixture.hostContext);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((e) => /requires a unique supported proof kind/.test(e)));
});

// Ephemeral test keys and generated fixtures exercise the production verifier
// in a temporary directory. They are never exported as a real benchmark.
async function uiFixture(t) {
  const root = await mkdtemp(path.join(os.tmpdir(), "luma-ui-case-"));
  t.after(() => rm(root, {recursive:true, force:true}));
  const uiPair = [];
  for (const upgraded of [false,true]) {
    const runId = upgraded ? "run-plugin-1" : "run-baseline-1";
    const revisionSha256 = (upgraded ? "5" : "4").repeat(64);
    const artifacts = [];
    for (const type of new Set(UI_CRITERIA.map(c => c.type))) {
      if (type === "capture") continue;
      const body = {type,runId,revisionSha256,observation:"The fixture records a bounded observation for " + type};
      if (["source","runtime","build","tests","motion","performance","accessibility"].includes(type)) {
        body.raw = await writeText(root,runId+"-"+type+".log","test fixture trace for "+runId+" "+type);
      }
      if (type === "concepts") {
        body.selectedId = "candidate-1";
        body.concepts = Array.from({length:6}, (_,i) => ({
          id:"candidate-"+i, round:1+Math.floor(i/2), path:["open","intent"+i,"commit"],
          hypothesis:"A direct action should reduce confirmation errors.",
          mechanism:"Resolve the selected task by " + ["delegating to a caretaker","checking for a conflict","holding the draft",
            "grouping by pet","opening a preview","confirming in place"][i],
          cost:"A separate review step can slow down expert input.",
          falsifier:"Reject this if accidental completions rise during retry.",
        }));
      }
      if (type === "motion") {
        for (const key of ["normal","reversed","cancelled","backgrounded","reduced"]) body[key] = {state:"draft",focus:"editor"};
      }
      if (type === "performance") Object.assign(body,{refreshHz:60,frames:900,p95FrameMs:15.8});
      if (type === "build") Object.assign(body,{exitCode:0,scheme:"Fixture"});
      if (type === "tests") Object.assign(body,{passed:11,failed:0,skipped:0});
      if (type === "accessibility") {
        for (const key of ["screenReader","alternateInput","largeText","rtl","ltr","mixedScript"]) body[key] = "Focus returned to the selected action for " + key;
      }
      artifacts.push({id:type,type,...await writeJson(root,runId+"-"+type+".json",body)});
    }
    for (const direction of ["ltr","rtl"]) {
      const file = runId + "-" + direction + ".png";
      const bytes = encodeSyntheticScreenPng({width:180,height:320,seed:upgraded ? 55 : 21,layoutDirection:direction});
      await writeFile(path.join(root,file),bytes);
      artifacts.push({id:direction,direction,type:"capture",viewport:"180x320",state:"editing",textSize:"AX5",path:file,sha256:sha256Bytes(bytes)});
    }
    const findings = UI_CRITERIA.map(({id,type}) => ({
      id,points:upgraded ? 15 : 10,severity:upgraded ? "minor" : "major",
      observation:"An isolated test observation tied to criterion " + id,
      refs:type === "capture" ? ["ltr","rtl"] : [type],
      ...(type === "capture" ? {region:{id:"rtl",x:0,y:0,width:0.5,height:0.2}} : {}),
    }));
    uiPair.push({schema:UI_SCHEMA,runId,revisionSha256,artifacts,findings,contextSha256:"2".repeat(64),
      engineVersion:upgraded ? "1.0.0" : "1.3.0",engineSha256:(upgraded ? "a" : "b").repeat(64)});
  }
  return {root,uiPair};
}

test("UI benchmark keeps unknowns unscored and requires real evidence types", async t => {
  const {root,uiPair:[record]} = await uiFixture(t);
  assert.equal(new Set(UI_CRITERIA.map(c=>c.id)).size,50);
  const unsigned = await inspectUiRecord(root,record);
  assert.equal(unsigned.complete,true,unsigned.errors.join(", "));
  assert.equal(unsigned.score,null);
  record.findings.pop();
  const partial = await inspectUiRecord(root,record);
  assert.deepEqual(partial.missing,["validation.handoff"]);
  assert.equal(partial.score,null);
  for (const id of ["motion.pacing","engineering.reuse","access.semantics","interaction.flow"]) {
    const row = record.findings.find(x=>x.id===id);
    const original = row.refs;
    row.refs = ["rtl"];
    assert.equal((await inspectUiRecord(root,record)).valid,false);
    row.refs = original;
  }
  record.findings.find(x=>x.id==="access.bidirectionality").refs = ["ltr"];
  assert.equal((await inspectUiRecord(root,record)).valid,false);
});

test("UI rejects repeated mechanisms, incorrect Reduce Motion outcomes and altered source bytes", async t => {
  const {root,uiPair:[record]} = await uiFixture(t);
  for (const type of ["concepts","motion","tests","performance","build","accessibility"]) {
    const artifact = record.artifacts.find(a=>a.id===type);
    const original = await readFile(path.join(root,artifact.path));
    const obj = JSON.parse(original);
    if (type === "motion") obj.reduced.focus = "wrong-control";
    if (type === "concepts") obj.concepts[1].mechanism = obj.concepts[0].mechanism;
    if (type === "tests") obj.skipped = 1;
    if (type === "performance") obj.frames = 0;
    if (type === "build") obj.exitCode = 1;
    if (type === "accessibility") delete obj.rtl;
    const changed = await writeJson(root,artifact.path,obj);
    artifact.sha256 = changed.sha256;
    assert.equal((await inspectUiRecord(root,record)).valid,false,type);
    await writeFile(path.join(root,artifact.path),original);
    artifact.sha256 = sha256Bytes(original);
  }
  await writeFile(path.join(root,record.artifacts[0].path),"replaced");
  assert.match((await inspectUiRecord(root,record)).errors.join(" "),/stale/u);
});

test("signed UI pair computes independent dimension deltas and retains mandatory vetoes", async t => {
  const {root,uiPair} = await uiFixture(t);
  const fixture = await createSyntheticBenchmarkFixture(root,Date.now(),{synthetic:false,uiPair,policyOverrides:{claimScope:"production-evidence"}});
  const result = await compareUiRuns(root,fixture.hostContext);
  assert.equal(result.valid,true,JSON.stringify(result.errors));
  assert.equal(result.status,"OBSERVED_WITH_VETOES");
  assert.equal(result.scoreDelta,250);
  assert.equal(result.dimensionDelta.motion,25);
  assert.equal(result.criterionDelta["interaction.flow"],5);
  assert.equal(result.targetCertified,false);
  assert.equal(result.productionEligible,false);
  uiPair[1].contextSha256 = "c".repeat(64);
  const different = await createSyntheticBenchmarkFixture(root,Date.now(),{synthetic:false,uiPair,policyOverrides:{claimScope:"production-evidence"}});
  assert.equal((await compareUiRuns(root,different.hostContext)).valid,false);
  const synthetic = await createSyntheticBenchmarkFixture(root,Date.now(),{uiPair});
  assert.equal((await compareUiRuns(root,synthetic.hostContext)).valid,false);
  assert.equal((await compareUiRuns(root,null)).valid,false);
});

test("a signed summary cannot stand in for missing original runtime measurements", async t => {
  const {root,uiPair:[record]} = await uiFixture(t);
  const info = record.artifacts.find(a=>a.type==="performance");
  const {raw} = JSON.parse(await readFile(path.join(root,info.path)));
  await writeFile(path.join(root,raw.path),"altered after export");
  assert.match((await inspectUiRecord(root,record)).errors.join(" "),/original evidence/u);
});
