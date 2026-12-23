import { decodePng, isUniformImage } from "../analyzers/image-metrics.mjs";
import { verifyBenchmarkBundle } from "./benchmark.mjs";
import { hasSubstantiveText, hasText, isSha256, readRegularFile, readRegularJson, sha256Canonical, sha256Bytes } from "./primitives.mjs";

export const UI_SCHEMA = "luma.ui-intelligence/1";
const groups = [
  ["product", "task context data constraints outcome", "brief source source brief brief"],
  ["invention", "divergence mechanism specificity feasibility falsification", "concepts concepts concepts source concepts"],
  ["visual", "hierarchy composition typography material adaptation", "capture capture capture capture capture"],
  ["interaction", "discoverability flow ownership states recovery", "runtime runtime source runtime runtime"],
  ["native", "api conventions formFactors identity lifecycle", "source capture runtime source runtime"],
  ["motion", "purpose mechanics interruption reducedMotion pacing", "concepts source motion motion performance"],
  ["access", "semantics input textSize bidirectionality contrast", "accessibility accessibility capture capture capture"],
  ["engineering", "architecture concurrency reuse performance regression", "source runtime runtime performance tests"],
  ["implementation", "diff build pixels fidelity reachability", "source build capture capture tests"],
  ["validation", "tests review provenance repeatability handoff", "tests review manifest tests review"],
];
export const UI_CRITERIA = Object.freeze(groups.flatMap(([group, names, types]) =>
  names.split(" ").map((name, i) => Object.freeze({ id: group + "." + name, group, type: types.split(" ")[i] }))));
const base = { schema: UI_SCHEMA, targetCertified: false, productionEligible: false, maximum: 1000 };
const ensure = (ok, message) => { if (!ok) throw new Error(message); };
const strong = value => hasSubstantiveText(value, { minimumLength: 24, minimumUniqueTokens: 5 });

function checkConcepts(body) {
  const records = body.concepts;
  ensure(Array.isArray(records) && records.length >= 6 && records.length <= 12, "Require 6..12 actual design alternatives");
  const ids = new Set(), variants = new Set(), rounds = new Set(), mechanisms = new Set();
  for (const row of records) {
    ensure(hasText(row?.id, 128) && !ids.has(row.id) && Number.isInteger(row.round) && row.round >= 1 && row.round <= 5, "Invalid concept identity or round");
    ensure([row.hypothesis, row.mechanism, row.cost, row.falsifier].every(strong), "Weak concept decision record");
    ensure(Array.isArray(row.path) && row.path.length >= 2 && row.path.length <= 32 && row.path.every(step => hasText(step, 128)), "Missing action sequence");
    const path = row.path.map(step => step.normalize("NFKC").toLowerCase().replace(/[^\p{L}\p{N}]/gu, "")).join("/");
    ensure(path.split("/").every(Boolean), "Empty action step");
    ensure(!variants.has(path), "Repeated action sequence needs a different mechanism");
    const mechanism = row.mechanism.normalize("NFKC").toLowerCase().replace(/[^\p{L}\p{N}]/gu, "");
    const meaning = mechanism.replace(/\p{N}+/gu, "");
    ensure(meaning && !mechanisms.has(meaning), "Repeated mechanism");
    mechanisms.add(meaning);
    ids.add(row.id);
    variants.add(path);
    rounds.add(row.round);
  }
  ensure(ids.has(body.selectedId) && rounds.size >= 3 && Math.max(...rounds) === rounds.size, "Incomplete invention rounds or selection");
}

function checkTrace(type, body) {
  if (type === "concepts") checkConcepts(body);
  if (type === "motion") {
    for (const state of ["normal","reversed","cancelled","backgrounded","reduced"]) {
      ensure(hasText(body[state]?.state, 256) && hasText(body[state]?.focus, 256), "Missing motion state or focus for " + state);
    }
    ensure(body.normal.state === body.reduced.state && body.normal.focus === body.reduced.focus, "Reduce Motion changes the result or focus");
  }
  if (type === "performance") {
    ensure([60, 90, 120, 144].includes(body.refreshHz) && Number.isFinite(body.p95FrameMs) && body.p95FrameMs > 0
      && Number.isSafeInteger(body.frames) && body.frames > 0, "Frame measurements required");
  }
  if (type === "tests") ensure(Number.isSafeInteger(body.passed) && body.passed > 0 && body.failed === 0 && body.skipped === 0, "Incomplete native tests");
  if (type === "build") ensure(body.exitCode === 0 && hasText(body.scheme, 256), "Missing successful target build");
  if (type === "accessibility") ensure(["screenReader","alternateInput","largeText","rtl","ltr","mixedScript"].every(k => strong(body[k])), "Incomplete accessibility observations");
}

export async function inspectUiRecord(root, record) {
  const errors = [], artifacts = new Map(), paths = new Set(), hashes = new Set(), claimed = new Map(), seen = new Set();
  let bytes = 0;
  try {
    ensure(record?.schema === UI_SCHEMA && isSha256(record.contextSha256) && isSha256(record.engineSha256)
      && isSha256(record.revisionSha256) && hasText(record.runId, 128), "Missing UI benchmark identity or binding");
    ensure(Array.isArray(record.artifacts) && record.artifacts.length <= 100 && Array.isArray(record.findings) && record.findings.length <= 50, "Unbounded evidence");
    for (const a of record.artifacts) {
      ensure(hasText(a?.id,128) && !artifacts.has(a.id) && !paths.has(a.path) && !hashes.has(a.sha256), "Reused evidence identity, bytes or path");
      ensure(UI_CRITERIA.some(c => c.type === a.type), "Unknown evidence kind");
      const f = await readRegularFile(root, a.path, {maximumBytes: 8 * 1024 * 1024});
      bytes += f.bytes;
      ensure(bytes <= 64 * 1024 * 1024 && f.bytes > 0 && a.sha256 === f.sha256, "Empty, oversized or stale artifact " + a.id);
      if (a.type === "capture") {
        ensure(f.bytes > 24 && f.buffer.readUInt32BE(16) * f.buffer.readUInt32BE(20) <= 10000000, "Invalid capture dimensions");
        const image = decodePng(f.buffer);
        ensure(image.width >= 100 && image.height >= 100 && !isUniformImage(image), "Unusable screenshot");
        ensure(a.viewport === image.width + "x" + image.height, "Capture viewport does not match pixels");
        const pixels = sha256Bytes(image.pixels);
        ensure(!hashes.has(pixels), "Duplicate decoded capture");
        hashes.add(pixels);
        ensure(["rtl","ltr"].includes(a.direction) && hasText(a.state,128) && hasText(a.textSize,64), "Missing screenshot conditions");
      } else {
        const body = JSON.parse(f.buffer.toString("utf8"));
        ensure(body.runId === record.runId && body.revisionSha256 === record.revisionSha256 && body.type === a.type, "Foreign evidence " + a.id);
        ensure(strong(body.observation), "Missing artifact observation");
        checkTrace(a.type, body);
        if (["source","runtime","build","tests","motion","performance","accessibility"].includes(a.type)) {
          ensure(body.raw && isSha256(body.raw.sha256), "Missing original evidence for " + a.type);
          const raw = await readRegularFile(root,body.raw.path,{maximumBytes: 16 * 1024 * 1024});
          bytes += raw.bytes;
          ensure(raw.bytes > 0 && raw.sha256 === body.raw.sha256 && !hashes.has(raw.sha256)
            && bytes <= 64 * 1024 * 1024, "Stale, reused or oversized original evidence");
          ensure(!raw.buffer.subarray(0,8).equals(Buffer.from("89504e470d0a1a0a","hex")), "A screenshot cannot establish a runtime or code claim");
          hashes.add(raw.sha256);
        }
      }
      artifacts.set(a.id,a);
      paths.add(a.path);
      hashes.add(a.sha256);
    }
    for (const row of record.findings) {
      const criterion = UI_CRITERIA.find(c => c.id === row?.id);
      ensure(criterion && !claimed.has(row.id), "Unknown or repeated criterion");
      ensure(strong(row.observation) && !seen.has(row.observation.trim().toLowerCase()), "Missing or reused finding " + row.id);
      ensure(["none","minor","major","critical"].includes(row.severity) && [0,5,10,15,20].includes(row.points), "Invalid scoring anchor");
      ensure((row.severity === "none") === (row.points === 20) && (row.severity !== "critical" || row.points === 0)
        && (row.severity !== "major" || row.points <= 10), "Defect and points disagree");
      ensure(Array.isArray(row.refs) && row.refs.length > 0 && row.refs.length <= 24 && row.refs.every(id => artifacts.has(id)), "Unknown evidence reference");
      const refs = row.refs.map(id => artifacts.get(id)).filter(a => a.type === criterion.type);
      ensure(refs.length, "Wrong evidence kind for " + row.id);
      if (criterion.type === "capture") {
        const r = row.region;
        ensure(r && refs.some(a => a.id === r.id) && [r.x,r.y,r.width,r.height].every(Number.isFinite)
          && r.x >= 0 && r.y >= 0 && r.width > 0 && r.height > 0 && r.x + r.width <= 1 && r.y + r.height <= 1, "Missing visible region");
      }
      if (row.id === "access.bidirectionality") ensure(new Set(refs.map(a => a.direction)).size === 2, "Both reading directions required");
      if (row.id === "access.textSize") ensure(refs.some(a => ["AX5","200%"].includes(a.textSize)), "Missing enlarged type capture");
      seen.add(row.observation.trim().toLowerCase());
      claimed.set(row.id,row);
    }
  } catch (error) { errors.push(error.message); }
  const missing = UI_CRITERIA.filter(c => !claimed.has(c.id)).map(c => c.id);
  const defects = [...claimed.values()].filter(r => r.severity !== "none");
  const vetoes = defects.filter(r => ["critical","major"].includes(r.severity));
  return { ...base, valid: !errors.length, complete: !errors.length && !missing.length, errors, missing, defects, vetoes,
    status: errors.length ? "INVALID" : missing.length ? "UNVERIFIED" : "REQUIRES_INDEPENDENT_REVIEW", score: null };
}

// This profile uses the existing host-pinned runner, proof and grader roles.
// A signed grade binds the entire UI record through its rationale digest.
// The legacy grade number never enters the calculation.
export async function compareUiRuns(root, context) {
  const failure = message => ({ ...base, valid: false, status: "BLOCKED/UNVERIFIED", score: null, errors: [message] });
  try {
    const proof = await verifyBenchmarkBundle({evidenceRoot: root},context);
    if (!proof.valid) return failure(proof.errors.join(", "));
    ensure(proof.releaseEligible && !proof.synthetic && proof.matchedPairs === 1 && proof.observedRuns === 2, "One independently verified benchmark pair required");
    const file = await readRegularJson(root, "benchmark.json");
    ensure("bundleSha256" in proof && file.sha256 === proof.bundleSha256, "Bundle changed during review");
    const bundle = file.value, runs = [], subjects = new Set(), common = new Set(), captures = new Set();
    ensure(proof.proofLayers === 2 && bundle.grades.length === 2, "Native runtime and motion proof plus two independent grades required");
    for (const layer of bundle.proofLayers) {
      const signed = await readRegularJson(root, layer.artifact.path);
      ensure(signed.sha256 === layer.artifact.sha256 && signed.value.kind === layer.kind
        && bundle.runs.every(run => signed.value.outputs?.[run.id] === run.output.sha256), "Native proof must reference both current runs");
    }
    for (const key of ["baseline","plugin"]) {
      const run = bundle.runs.find(r => r.condition === key);
      ensure(run.device.kind === "physical" && run.device.connection === "connected", "Physical device required");
      const grade = bundle.grades.find(g => g.runId === run.id);
      const output = await readRegularJson(root, run.output.path);
      const signed = await readRegularJson(root, grade.artifact.path);
      ensure(output.sha256 === run.output.sha256 && signed.sha256 === grade.artifact.sha256 && signed.value.rationale === UI_SCHEMA + "/" + output.sha256, "Unbound grader review");
      const r = output.value;
      ensure(r.runId === run.id && r.contextSha256 === run.subjectSha256 && r.engineVersion === (key === "baseline" ? "1.3.0" : "1.0.0"), "Foreign run conditions");
      const check = await inspectUiRecord(root,r);
      ensure(check.complete, "Incomplete UI evidence for " + key + " " + check.errors.join(", ") + check.missing.join(", "));
      subjects.add(r.engineSha256);
      for (const capture of r.artifacts.filter(x => x.type === "capture")) {
        ensure(!captures.has(capture.sha256), "Reused native capture between runs");
        captures.add(capture.sha256);
      }
      common.add(sha256Canonical(r.artifacts.filter(x=>x.type==="capture").map(x=>[x.state,x.direction,x.textSize,x.viewport]).sort()));
      const scores = Object.fromEntries(r.findings.map(row => [row.id,row.points]));
      const dimensions = Object.fromEntries(groups.map(([name]) => [name,UI_CRITERIA.filter(c=>c.group===name).reduce((sum,c)=>sum+scores[c.id],0)]));
      const score = Object.values(dimensions).reduce((total, n) => total + Number(n), 0);
      runs.push({ key, score, scores, dimensions, defects:check.defects, vetoes:check.vetoes, findings:r.findings });
    }
    ensure(common.size === 1 && subjects.size === 2, "Viewport, scenarios or LUMA version bindings differ from the required comparison");
    const delta = key => Object.fromEntries(Object.keys(runs[0][key]).map(id=>[id,runs[1][key][id]-runs[0][key][id]]));
    return { ...base, valid: true, status: runs.some(r => r.vetoes.length) ? "OBSERVED_WITH_VETOES" : "OBSERVED_SAMPLE_ONLY", runs,
      scoreDelta:runs[1].score-runs[0].score, dimensionDelta:delta("dimensions"), criterionDelta:delta("scores") };
  } catch (error) { return failure(error.message); }
}
