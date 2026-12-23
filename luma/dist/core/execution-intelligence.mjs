import { reservesXcode } from "./execution-policy.mjs";
import { lstat, readdir, readFile, realpath } from "node:fs/promises";
import path from "node:path";

import {
  assertSafeRelativePath,
  hasText,
  isRecord,
  isSha256,
  isStrictIsoTimestamp,
  readRegularFile,
  sha256Bytes,
  sha256Canonical,
} from "../evidence/primitives.mjs";

const BACKEND_SKILL = "pure-pets-firebase-mission-control-v4-sovereign";
const EXPECTED_PURE_PETS_FIREBASE_PROJECT = "pure-pets-49199";
const MAX_MANIFEST_BYTES = 1024 * 1024;
const MAX_SOURCE_BYTES = 16 * 1024 * 1024;
const MAX_LOG_BYTES = 8 * 1024 * 1024;
const MAX_PATHS = 256;
const BACKEND_TEXT = /\b(firebase|firestore|cloud functions?|backend|server[- ]side|storage rules|security rules|app check|pubsub|cloud tasks|notifications v2|chats v2|outbox|webhook|firestore rules)\b/iu;
const NATIVE_TEXT = /\b(ios|ipados|swiftui|uikit|objective-c|xcode|android|kotlin|jetpack compose|gradle)\b/iu;
const BACKEND_PATH = /(?:^|\/)(?:pure pets infra\/)?(?:functions\/|firestore\.rules$|storage\.rules$|firebase\.json$|\.firebaserc$|firestore\.indexes\.json$)|(?:cloud-functions?|backend|firebase|firestore)/iu;
const NATIVE_PATH = /\.(?:swift|m|mm|h|kt|kts)$/iu;
const SKIP_DIRECTORY_NAMES = new Set([".git", "node_modules", "Pods", "build", ".gradle", "DerivedData"]);

function blocked(errors, extra = {}) {
  return {
    valid: false,
    status: "BLOCKED/UNVERIFIED",
    readyToExecute: false,
    implementationAuthorized: false,
    targetCertified: false,
    productionEligible: false,
    readOnly: true,
    errors,
    ...extra,
  };
}

function textOf(value) {
  return typeof value === "string" ? value : "";
}

function unique(values) {
  return [...new Set(values)];
}

function compareVersions(left, right) {
  for (let index = 0; index < 3; index += 1) {
    if (left[index] !== right[index]) return left[index] < right[index] ? -1 : 1;
  }
  return 0;
}

function parseVersion(value) {
  if (typeof value !== "string") return null;
  const match = /^v?(\d+)\.(\d+)\.(\d+)(?:[-+][0-9A-Za-z.-]+)?$/u.exec(value.trim());
  return match ? match.slice(1).map(Number) : null;
}

/** A deliberately small, fail-closed evaluator for common Node/npm engine ranges. */
export function satisfiesVersionRange(version, range) {
  const actual = parseVersion(version);
  if (!actual || typeof range !== "string" || !range.trim()) {
    return { compatible: null, reason: "Version or engine range is absent or unsupported." };
  }
  const expression = range.trim();
  if (expression.includes("||") || expression.includes("*") || expression.includes("x")) {
    return { compatible: null, reason: "Complex engine range requires the package manager's own engine check." };
  }
  const tokens = expression.split(/\s+/u);
  for (const token of tokens) {
    const match = /^(>=|<=|>|<|=|\^|~)?(v?\d+(?:\.\d+){0,2})$/u.exec(token);
    if (!match) return { compatible: null, reason: "Unsupported engine token: " + token };
    const operator = match[1] ?? "";
    const parts = match[2].replace(/^v/u, "").split(".").map(Number);
    const expected = [parts[0] ?? 0, parts[1] ?? 0, parts[2] ?? 0];
    const comparison = compareVersions(actual, expected);
    let passes = true;
    if (operator === ">=") passes = comparison >= 0;
    else if (operator === "<=") passes = comparison <= 0;
    else if (operator === ">") passes = comparison > 0;
    else if (operator === "<") passes = comparison < 0;
    else if (operator === "=") passes = comparison === 0;
    else if (operator === "^") passes = comparison >= 0 && actual[0] === expected[0];
    else if (operator === "~") passes = comparison >= 0 && actual[0] === expected[0] && actual[1] === expected[1];
    else if (parts.length === 1) passes = actual[0] === expected[0];
    else if (parts.length === 2) passes = actual[0] === expected[0] && actual[1] === expected[1];
    else passes = comparison === 0;
    if (!passes) return { compatible: false, reason: version + " does not satisfy " + range };
  }
  return { compatible: true, reason: version + " satisfies " + range };
}

function requestPaths(input) {
  if (input.paths === undefined) return [];
  if (!Array.isArray(input.paths) || input.paths.length > MAX_PATHS
    || input.paths.some((value) => !hasText(value, 1024))) return null;
  return input.paths.map((value) => value.replaceAll("\\", "/"));
}

export function classifyExecutionOwnership(input) {
  if (!isRecord(input)) return blocked(["Execution request must be an object."]);
  const paths = requestPaths(input);
  if (paths === null) return blocked(["paths must contain at most " + MAX_PATHS + " bounded path strings."]);
  const platform = textOf(input.platform).toLowerCase();
  const domain = textOf(input.domain).toLowerCase();
  const summary = [
    input.target,
    input.summary,
    input.taskSummary,
    input.changeSummary,
    input.kind,
    input.mode,
  ].map(textOf).join(" ");
  const explicitBackend = ["backend", "firebase", "server"].includes(platform) || ["backend", "firebase", "server"].includes(domain);
  const explicitNative = ["ios", "ipados", "android"].includes(platform) || ["ios", "ipados", "android"].includes(domain);
  const backend = explicitBackend || BACKEND_TEXT.test(summary) || paths.some((value) => BACKEND_PATH.test(value));
  const native = explicitNative || NATIVE_TEXT.test(summary) || paths.some((value) => NATIVE_PATH.test(value)
    || /(?:\.xcworkspace|\.xcodeproj|gradlew|settings\.gradle|build\.gradle)/iu.test(value));
  const domains = [];
  if (native) domains.push("native");
  if (backend) domains.push("backend");
  let owner = "UNRESOLVED";
  if (native && backend) owner = "COORDINATED_LUMA_FIRECORE";
  else if (backend) owner = "FIRECORE_BACKEND";
  else if (native) owner = "LUMA_NATIVE";
  const mode = textOf(input.mode).toLowerCase();
  const kind = textOf(input.kind).toLowerCase();
  const readOnly = ["audit", "review", "spec", "trace", "evaluate"].includes(mode);
  const material = !backend && native && !readOnly && ["redesign", "invent"].includes(kind);
  let executionMode = "STANDARD_ENGINEERING";
  if (readOnly) executionMode = "READ_ONLY_AUDIT";
  else if (owner === "FIRECORE_BACKEND") executionMode = "FIRECORE_CONTROLLED_CHANGE";
  else if (owner === "COORDINATED_LUMA_FIRECORE") executionMode = "COORDINATED_CONTRACT_FIRST";
  else if (["repair", "fix", "bugfix", "hotfix"].includes(kind)) executionMode = "FOCUSED_REPAIR";
  else if (material) executionMode = "FULL_OMEGA_INVENTION";
  const specialists = ["luma"];
  if (native) specialists.push("luma-native-ux-intelligence", "luma-studio", "luma-parity", "luma-proof");
  if (material) specialists.push("luma-creative-director", "luma-motion-director", "luma-brand-steward", "luma-visual-lab");
  if (backend) specialists.push(BACKEND_SKILL);
  return {
    valid: owner !== "UNRESOLVED",
    owner,
    domains,
    nativeRequired: native,
    backendRequired: backend,
    materialInventionRequired: material,
    readOnly,
    executionMode,
    specialistSkills: unique(specialists),
    backendHandoff: backend ? {
      required: true,
      owner: "FIRECORE",
      skill: BACKEND_SKILL,
      authority: "Pure Pets Infra/",
      rule: "Backend contracts, Cloud Functions, Firebase rules, data models, security and deployment remain FIRECORE-owned.",
    } : { required: false },
    rationale: owner === "COORDINATED_LUMA_FIRECORE"
      ? "The task crosses native client and backend ownership; freeze the server contract with FIRECORE before changing consumers."
      : owner === "FIRECORE_BACKEND"
        ? "Backend signals are present; route implementation and backend verification through FIRECORE."
        : owner === "LUMA_NATIVE"
          ? "Native platform work is owned by LUMA; preserve backend contracts and route any discovered server change to FIRECORE."
          : "No native or backend owner could be established from the supplied target, platform and paths.",
  };
}

async function inspectPath(root, relativePath) {
  const safe = assertSafeRelativePath(relativePath, "project manifest path");
  let cursor = root;
  const segments = safe.split("/");
  for (const [index, segment] of segments.entries()) {
    cursor = path.join(cursor, segment);
    let metadata;
    try {
      metadata = await lstat(cursor);
    } catch (error) {
      if (error?.code === "ENOENT") return null;
      throw error;
    }
    if (metadata.isSymbolicLink()) throw new Error("Symbolic link is forbidden in project manifest path: " + safe);
    const last = index === segments.length - 1;
    if (!last && !metadata.isDirectory()) return null;
    if (last) return { path: cursor, metadata };
  }
  return null;
}

async function readProjectJson(root, relativePath) {
  const found = await inspectPath(root, relativePath);
  if (!found) return null;
  if (!found.metadata.isFile() || found.metadata.size > MAX_MANIFEST_BYTES) {
    throw new Error("Project manifest must be a regular file no larger than " + MAX_MANIFEST_BYTES + " bytes: " + relativePath);
  }
  const absolute = await realpath(found.path);
  const buffer = await readFile(absolute);
  let value;
  try {
    value = JSON.parse(buffer.toString("utf8"));
  } catch {
    throw new Error("Invalid JSON project manifest: " + relativePath);
  }
  if (!isRecord(value)) throw new Error("Project manifest root must be an object: " + relativePath);
  return { path: relativePath, value, sha256: sha256Bytes(buffer), bytes: buffer.length };
}

async function snapshotProjectFile(root, relativePath) {
  const found = await inspectPath(root, relativePath);
  if (!found) return null;
  if (!found.metadata.isFile() || found.metadata.size > MAX_SOURCE_BYTES) {
    throw new Error("Project source manifest must be a regular file no larger than " + MAX_SOURCE_BYTES + " bytes: " + relativePath);
  }
  const bytes = await readFile(found.path);
  return { path: relativePath, sha256: sha256Bytes(bytes), bytes: bytes.length };
}

async function listProjectDirectory(root, relativePath = "") {
  const absolute = relativePath ? path.join(root, ...relativePath.split("/")) : root;
  const metadata = await lstat(absolute);
  if (!metadata.isDirectory() || metadata.isSymbolicLink()) throw new Error("Project inspection root must be a real directory.");
  return readdir(absolute, { withFileTypes: true });
}

async function findNativeProjects(root) {
  const roots = [""];
  const top = await listProjectDirectory(root);
  for (const entry of top) {
    if (entry.isDirectory() && !entry.isSymbolicLink() && !SKIP_DIRECTORY_NAMES.has(entry.name)) roots.push(entry.name);
  }
  const workspaces = [];
  const projects = [];
  for (const relativeRoot of roots.slice(0, 65)) {
    let entries;
    try {
      entries = await listProjectDirectory(root, relativeRoot);
    } catch {
      continue;
    }
    for (const entry of entries) {
      if (!entry.isDirectory() || entry.isSymbolicLink()) continue;
      const relative = [relativeRoot, entry.name].filter(Boolean).join("/");
      if (entry.name.endsWith(".xcworkspace")) workspaces.push(relative);
      if (entry.name.endsWith(".xcodeproj")) projects.push(relative);
    }
  }
  return { workspaces: unique(workspaces).sort(), projects: unique(projects).sort() };
}

async function findAndroidProject(root) {
  const roots = [""];
  const top = await listProjectDirectory(root);
  for (const entry of top) {
    if (entry.isDirectory() && !entry.isSymbolicLink() && !SKIP_DIRECTORY_NAMES.has(entry.name)) roots.push(entry.name);
  }
  for (const relativeRoot of roots.slice(0, 65)) {
    const wrapper = [relativeRoot, "gradlew"].filter(Boolean).join("/");
    const settingsKts = [relativeRoot, "settings.gradle.kts"].filter(Boolean).join("/");
    const settingsGroovy = [relativeRoot, "settings.gradle"].filter(Boolean).join("/");
    const wrapperInfo = await inspectPath(root, wrapper);
    const settings = (await inspectPath(root, settingsKts)) ?? (await inspectPath(root, settingsGroovy));
    if (wrapperInfo?.metadata.isFile() && settings?.metadata.isFile()) return relativeRoot;
  }
  return null;
}

async function choosePackageManifest(root, backend) {
  const candidates = backend
    ? ["functions/package.json", "Pure Pets Infra/functions/package.json", "Infra/functions/package.json", "package.json", "Pure Pets Infra/package.json", "Infra/package.json"]
    : ["package.json"];
  for (const relative of candidates) {
    const manifest = await readProjectJson(root, relative);
    if (manifest) return manifest;
  }
  return null;
}

async function lockfileFor(root, packageDirectory) {
  const candidates = [
    ["package-lock.json", "npm"],
    ["pnpm-lock.yaml", "pnpm"],
    ["yarn.lock", "yarn"],
    ["bun.lock", "bun"],
    ["bun.lockb", "bun"],
  ];
  const found = [];
  for (const [filename, manager] of candidates) {
    const relative = [packageDirectory, filename].filter(Boolean).join("/");
    const entry = await inspectPath(root, relative);
    if (entry?.metadata.isFile()) found.push({ path: relative, manager, bytes: entry.metadata.size });
  }
  if (found.length > 1) return { conflict: found };
  return { lockfile: found[0] ?? null };
}

function packageManagerFor(manifest, lockfile) {
  const declared = textOf(manifest.packageManager).split("@")[0];
  if (declared && !["npm", "pnpm", "yarn", "bun"].includes(declared)) {
    return { manager: null, error: "Unsupported packageManager declaration: " + declared };
  }
  if (lockfile && declared && lockfile.manager !== declared) {
    return { manager: null, error: "packageManager declaration conflicts with the discovered lockfile." };
  }
  return { manager: declared || lockfile?.manager || "npm", error: null };
}

function addCommand(commands, id, executable, args, cwd, role, purpose, required = true, prerequisites = []) {
  commands.push({
    id,
    argv: [executable, ...args],
    cwd,
    role,
    purpose,
    required,
    requiresSuccessful: prerequisites,
    shell: false,
    mutates: false,
    network: false,
    deployment: false,
  });
}

function relevantTestScripts(scripts, request) {
  const summaryText = request.summary.toLowerCase();
  const pathText = request.paths.join(" ").toLowerCase();
  const stopWords = new Set(["test", "tests", "emulator", "emulators", "pure", "pets", "node", "firebase", "only"]);
  const candidates = [];
  for (const [name, command] of Object.entries(scripts)) {
    if (!name.startsWith("test:") || typeof command !== "string") continue;
    const tokens = name.slice(5).split(/[-_:]+/u).filter((token) => token.length > 2 && !stopWords.has(token));
    const matched = [];
    let score = 0;
    for (const token of tokens) {
      const singular = token.endsWith("s") ? token.slice(0, -1) : token;
      const plural = token.endsWith("s") ? token : token + "s";
      const inSummary = [token, singular, plural].some((value) => summaryText.includes(value));
      const inPaths = [token, singular, plural].some((value) => pathText.includes(value));
      if (inSummary || inPaths) matched.push(token);
      if (inSummary) score += 1;
      if (inPaths) score += 2;
    }
    candidates.push({ name, score, matched: unique(matched) });
  }
  return candidates.sort((left, right) => right.score - left.score || left.name.localeCompare(right.name));
}

function packageRelativeSourcePath(root, packageDirectory, value) {
  let relative = value;
  if (path.isAbsolute(value)) {
    relative = path.relative(root, path.resolve(value)).split(path.sep).join("/");
    if (!relative || relative === ".." || relative.startsWith("../") || path.isAbsolute(relative)) return null;
  }
  try {
    assertSafeRelativePath(relative, "changed source path");
  } catch {
    return null;
  }
  if (packageDirectory) {
    const prefix = packageDirectory + "/";
    if (!relative.startsWith(prefix)) return null;
    relative = relative.slice(prefix.length);
  }
  return relative;
}

function phasePlan(ownership) {
  const phases = [{ id: "inspect", owner: "LUMA", purpose: "Snapshot the exact target, current revision, source owners and preserved behavior." }];
  if (ownership.backendRequired) {
    phases.push(
      { id: "firecore-preflight", owner: "FIRECORE", purpose: "Run the Pure Pets Firebase read-only identity and authority preflight." },
      { id: "backend-contract", owner: "FIRECORE", purpose: "Freeze command, schema, authorization, transaction, event and compatibility contracts before implementation." },
    );
  }
  if (ownership.materialInventionRequired) {
    phases.push(
      { id: "creative-invention", owner: "LUMA", purpose: "Run bounded OMEGA exploration, divergent concepts, visual comparison and synthesis." },
      { id: "native-architecture", owner: "LUMA", purpose: "Resolve native state, navigation, accessibility, RTL, motion and integration ownership." },
    );
  } else if (ownership.nativeRequired) {
    phases.push({ id: "native-architecture", owner: "LUMA", purpose: "Use a focused repair or engineering path; do not force concept rounds or prototypes." });
  }
  if (!ownership.readOnly) {
    if (ownership.backendRequired) phases.push({ id: "backend-implementation", owner: "FIRECORE", purpose: "Change only the canonical Infra owner and preserve V2-only, security and data invariants." });
    if (ownership.nativeRequired) phases.push({ id: "native-implementation", owner: "LUMA", purpose: "Implement the approved native scope against the frozen backend contract." });
    phases.push({ id: "build-test", owner: "EXECUTION", purpose: "Run the exact target toolchain, build, focused tests and relevant regression suite." });
    if (ownership.backendRequired) phases.push({ id: "backend-verification", owner: "FIRECORE", purpose: "Verify rules, emulator, contract, retry, replay and integration behavior; never infer production readiness from package tests." });
    if (ownership.nativeRequired) phases.push({ id: "native-verification", owner: "LUMA", purpose: "Verify compile, runtime, accessibility, RTL, motion, performance and preserved journeys." });
  }
  phases.push({ id: "independent-review", owner: "LUMA-PROOF", purpose: "Review actual changed source and execution evidence; keep unavailable evidence unverified." });
  phases.push({ id: "handoff", owner: "LUMA", purpose: "Report changed files, exact commands, logs, test results, remaining blockers and rollback." });
  return phases;
}

function planDigestPayload(plan) {
  return {
    schemaVersion: plan.schemaVersion,
    request: plan.request,
    ownership: plan.ownership,
    projectRoot: plan.projectRoot,
    projectType: plan.projectType,
    sourceRevision: plan.sourceRevision,
    sourceSnapshot: plan.sourceSnapshot,
    sourceSnapshotSha256: plan.sourceSnapshotSha256,
    toolchains: plan.toolchains,
    commands: plan.commands,
    phases: plan.phases,
    requiredRoles: plan.requiredRoles,
    warnings: plan.warnings,
    blockers: plan.blockers,
    handoff: plan.handoff,
  };
}

export async function planProjectExecution(input) {
  if (!isRecord(input)) return blocked(["Execution request must be an object."]);
  if (!hasText(input.projectRoot, 8192) || !path.isAbsolute(input.projectRoot)) {
    return blocked(["projectRoot must be an absolute path to the exact target repository."]);
  }
  const ownership = classifyExecutionOwnership(input);
  if (!ownership.valid || !("backendRequired" in ownership)) {
    return blocked("errors" in ownership ? ownership.errors : [ownership.rationale]);
  }
  let root;
  try {
    const rootInfo = await lstat(path.resolve(input.projectRoot));
    if (!rootInfo.isDirectory() || rootInfo.isSymbolicLink()) return blocked(["projectRoot must be a real directory, not a symlink."]);
    root = await realpath(input.projectRoot);
  } catch {
    return blocked(["projectRoot does not exist or is not readable."]);
  }
  const blockers = [];
  const warnings = [];
  const commands = [];
  const sourceSnapshot = [];
  const request = {
    platform: textOf(input.platform).toLowerCase() || "auto",
    domain: textOf(input.domain).toLowerCase() || "auto",
    mode: textOf(input.mode).toLowerCase() || "implement",
    kind: textOf(input.kind).toLowerCase() || "repair",
    summary: textOf(input.summary || input.taskSummary || input.changeSummary).slice(0, 2048),
    paths: requestPaths(input) ?? [],
  };
  const sourceRevision = input.sourceRevision === undefined ? null : input.sourceRevision;
  if (sourceRevision !== null && (typeof sourceRevision !== "string" || !/^[a-f0-9]{7,40}$/iu.test(sourceRevision))) {
    blockers.push("sourceRevision must be a Git commit hash when supplied.");
  }
  if (!sourceRevision && !ownership.readOnly) {
    warnings.push("No Git source revision was supplied; execution receipts cannot bind the full source tree to a commit.");
  }
  const projectType = [];
  const toolchains = {};
  const requiredRoles = [];
  let firebaseConfig = null;
  let firebaseRc = null;
  let packageManifest = null;
  let packageDirectory = "";

  if (ownership.backendRequired) {
    projectType.push("firebase-backend");
    for (const candidate of ["firebase.json", "Pure Pets Infra/firebase.json", "Infra/firebase.json"]) {
      firebaseConfig = await readProjectJson(root, candidate);
      if (firebaseConfig) break;
    }
    for (const candidate of [".firebaserc", "Pure Pets Infra/.firebaserc", "Infra/.firebaserc"]) {
      firebaseRc = await readProjectJson(root, candidate);
      if (firebaseRc) break;
    }
    packageManifest = await choosePackageManifest(root, true);
    if (!packageManifest) blockers.push("FIRECORE target has no discoverable package.json; identify the exact Functions package root.");
    if (!firebaseConfig) warnings.push("firebase.json was not found in the inspected target root; FIRECORE must confirm the canonical Infra root.");
    const expectedProject = textOf(input.expectedFirebaseProject)
      || (root.includes("Pure Pets Infra") || firebaseConfig?.path.startsWith("Pure Pets Infra/") ? EXPECTED_PURE_PETS_FIREBASE_PROJECT : "");
    const configuredProject = textOf(firebaseRc?.value?.projects?.default);
    toolchains.firebase = {
      configPath: firebaseConfig?.path ?? null,
      projectConfigPath: firebaseRc?.path ?? null,
      expectedProject: expectedProject || null,
      configuredProject: configuredProject || null,
      emulatorOnlyByDefault: true,
      deploymentAllowed: false,
    };
    if (expectedProject && configuredProject && expectedProject !== configuredProject) {
      blockers.push("Firebase project mismatch: expected " + expectedProject + " but .firebaserc selects " + configuredProject + ".");
    } else if (expectedProject && !configuredProject) {
      blockers.push("Firebase project identity is not established in .firebaserc; FIRECORE must verify the exact project before backend execution.");
    }
    if (firebaseConfig) sourceSnapshot.push(firebaseConfig);
    if (firebaseRc) sourceSnapshot.push(firebaseRc);
  }

  if (packageManifest) {
    const packageRelative = packageManifest.path;
    packageDirectory = path.posix.dirname(packageRelative);
    if (packageDirectory === ".") packageDirectory = "";
    sourceSnapshot.push(packageManifest);
    const lock = await lockfileFor(root, packageDirectory);
    if (lock.conflict) blockers.push("Conflicting package manager lockfiles: " + lock.conflict.map((item) => item.path).join(", "));
    const packageManager = packageManagerFor(packageManifest.value, lock.lockfile);
    if (packageManager.error) blockers.push(packageManager.error);
    if (lock.lockfile) {
      const lockEntry = await inspectPath(root, lock.lockfile.path);
      if (lockEntry?.metadata.isFile()) {
        const lockBytes = await readFile(lockEntry.path);
        sourceSnapshot.push({ path: lock.lockfile.path, sha256: sha256Bytes(lockBytes), bytes: lockBytes.length });
      }
    } else warnings.push("No package-manager lockfile was found; dependency installation cannot be reproduced safely.");
    const manager = packageManager.manager ?? "npm";
    const nodeEngine = textOf(packageManifest.value.engines?.node) || null;
    const npmEngine = textOf(packageManifest.value.engines?.npm) || null;
    const observedNode = textOf(input.runtime?.nodeVersion);
    const nodeCheck = observedNode && nodeEngine ? satisfiesVersionRange(observedNode, nodeEngine) : { compatible: null, reason: "Target shell Node version must be captured by the node-version preflight." };
    if (nodeCheck.compatible === false) blockers.push("Node toolchain mismatch: " + nodeCheck.reason + ". Select the package's required runtime before building.");
    else if (nodeCheck.compatible === null) warnings.push(nodeCheck.reason);
    const cwd = path.join(root, ...packageDirectory.split("/").filter(Boolean));
    toolchains.node = {
      packagePath: packageRelative,
      packageDirectory: cwd,
      packageManager: manager,
      lockfile: lock.lockfile?.path ?? null,
      nodeEngine,
      npmEngine,
      observedNodeVersion: observedNode || null,
      nodeCompatibility: nodeCheck.compatible,
      runtimeMustBeCapturedFromTargetShell: true,
    };
    addCommand(commands, "node-version", "node", ["--version"], cwd, "preflight", "Capture the Node version used by the actual build shell.");
    addCommand(commands, "package-manager-version", manager, ["--version"], cwd, "preflight", "Capture the selected package manager version.");
    const scripts = isRecord(packageManifest.value.scripts) ? packageManifest.value.scripts : {};
    const testCandidates = relevantTestScripts(scripts, request);
    const selectedTestScripts = testCandidates.filter((candidate) => candidate.score >= 2).slice(0, 3);
    toolchains.node.availableTestScripts = Object.keys(scripts).filter((name) => name.startsWith("test:")).sort().slice(0, 80);
    toolchains.node.selectedTestScripts = selectedTestScripts.map((candidate) => ({ name: candidate.name, matched: candidate.matched }));
    toolchains.node.buildScriptCandidates = Object.keys(scripts).filter((name) => /^(?:build|compile|typecheck|check)(?::|-|$)/u.test(name)).sort().slice(0, 30);
    const buildScript = ["build", "compile", "typecheck", "check"].find((name) => typeof scripts[name] === "string" && scripts[name].trim());
    toolchains.node.selectedBuildScript = buildScript || null;
    if (!ownership.readOnly && buildScript) {
      addCommand(commands, "node-build", manager, ["run", buildScript], cwd, "build", "Run the canonical package build/typecheck script: " + buildScript + ".", true, ["node-version", "package-manager-version"]);
      requiredRoles.push("build");
    } else if (!ownership.readOnly) {
      const syntaxFiles = [];
      for (const sourcePath of request.paths) {
        if (!/\.(?:js|mjs|cjs)$/iu.test(sourcePath)) continue;
        const packageRelative = packageRelativeSourcePath(root, packageDirectory, sourcePath);
        if (!packageRelative) continue;
        const sourceEntry = await inspectPath(root, [packageDirectory, packageRelative].filter(Boolean).join("/"));
        if (sourceEntry?.metadata.isFile()) syntaxFiles.push(packageRelative);
      }
      for (const [index, sourcePath] of unique(syntaxFiles).entries()) {
        addCommand(commands, "node-syntax-" + (index + 1), "node", ["--check", sourcePath], cwd, "syntax", "Check JavaScript syntax only; this is not a full build, typecheck or runtime test.", true, ["node-version", "package-manager-version"]);
        requiredRoles.push("syntax");
      }
      if (!syntaxFiles.length) blockers.push("No build/compile/typecheck script exists and no changed JavaScript paths were supplied. FIRECORE must identify the canonical verification command before implementation.");
      else warnings.push("Only Node parser syntax checks were generated; FIRECORE must confirm whether the package needs additional build/typecheck validation.");
    }
    if (!ownership.readOnly && selectedTestScripts.length) {
      for (const candidate of selectedTestScripts) {
        const args = ["run", candidate.name];
        const commandId = "node-" + candidate.name.replace(/[^a-z0-9]+/giu, "-").replace(/-$/u, "");
        addCommand(commands, commandId, manager, args, cwd, "test", "Run task-relevant package test script " + candidate.name + ".", true, ["node-version", "package-manager-version"]);
        requiredRoles.push("test");
      }
    }
    if (!ownership.readOnly && typeof scripts.test === "string" && scripts.test.trim()) {
      addCommand(commands, "node-test", manager, ["run", "test"], cwd, "test", "Run the package's aggregate regression suite after targeted tests.", true, ["node-version", "package-manager-version"]);
      requiredRoles.push("test");
    } else if (!ownership.readOnly && !selectedTestScripts.length) {
      warnings.push("No aggregate or task-relevant test script was selected. Available test scripts are listed in toolchains.node.availableTestScripts; FIRECORE must select the exact contract/emulator suite.");
    }
    if (npmEngine) {
      toolchains.node.observedPackageManagerVersion = textOf(input.runtime?.packageManagerVersion) || null;
      const managerCheck = toolchains.node.observedPackageManagerVersion
        ? satisfiesVersionRange(toolchains.node.observedPackageManagerVersion, npmEngine)
        : { compatible: null, reason: "Package-manager version must be captured by the version preflight." };
      toolchains.node.packageManagerCompatibility = managerCheck.compatible;
      if (managerCheck.compatible === false) blockers.push("Package-manager toolchain mismatch: " + managerCheck.reason);
      else if (managerCheck.compatible === null) warnings.push(managerCheck.reason);
    }
  }

  if (ownership.nativeRequired && ["ios", "ipados"].includes(request.platform)) {
    projectType.push("apple-native");
    const native = await findNativeProjects(root);
    let selectedWorkspace = textOf(input.workspace);
    let selectedProject = textOf(input.xcodeProject);
    if (selectedWorkspace && !native.workspaces.includes(selectedWorkspace)) blockers.push("Requested Xcode workspace is not present in the inspected target.");
    if (selectedProject && !native.projects.includes(selectedProject)) blockers.push("Requested Xcode project is not present in the inspected target.");
    if (!selectedWorkspace && !selectedProject) {
      if (native.workspaces.length === 1) selectedWorkspace = native.workspaces[0];
      else if (native.workspaces.length > 1) blockers.push("Multiple Xcode workspaces found; pass the exact workspace path.");
      else if (native.projects.length === 1) selectedProject = native.projects[0];
      else if (native.projects.length > 1) blockers.push("Multiple Xcode projects found; pass the exact project path.");
      else blockers.push("No Xcode workspace or project was found in the target root or its direct child folders.");
    }
    const scheme = textOf(input.scheme);
    if (scheme && (!hasText(scheme, 256) || /[\x00-\x1f]/u.test(scheme))) {
      blockers.push("Xcode scheme must be a bounded name without control characters.");
    }
    const physicalDeviceId = textOf(input.physicalDeviceId);
    if (physicalDeviceId && !/^[A-Fa-f0-9-]{8,64}$/u.test(physicalDeviceId)) {
      blockers.push("physicalDeviceId must be a valid bounded device identifier.");
    }
    if (input.physicalDeviceConfirmed === true && !physicalDeviceId) {
      blockers.push("Physical-device test confirmation requires an explicit device identifier.");
    }
    const xcodeTarget = selectedWorkspace || selectedProject;
    const targetFlag = selectedWorkspace ? "-workspace" : "-project";
    const targetDescriptor = selectedWorkspace
      ? selectedWorkspace + "/contents.xcworkspacedata"
      : selectedProject ? selectedProject + "/project.pbxproj" : null;
    if (targetDescriptor) {
      const descriptorSnapshot = await snapshotProjectFile(root, targetDescriptor);
      if (descriptorSnapshot) sourceSnapshot.push(descriptorSnapshot);
      else warnings.push("The Xcode workspace/project descriptor could not be source-snapshotted.");
    }
    if (selectedWorkspace && scheme) {
      const schemePath = selectedWorkspace + "/xcshareddata/xcschemes/" + scheme + ".xcscheme";
      const schemeSnapshot = await snapshotProjectFile(root, schemePath);
      if (schemeSnapshot) sourceSnapshot.push(schemeSnapshot);
    }
    toolchains.xcode = {
      target: xcodeTarget || null,
      targetFlag,
      scheme: scheme || null,
      derivedData: "Xcode default DerivedData only",
      simulatorAllowed: false,
      physicalDeviceId: physicalDeviceId || null,
    };
    const userOwned = reservesXcode(root, input.xcodePolicy);
    if (userOwned) {
      Object.assign(toolchains.xcode, {
        mode: "USER_OWNED_GUI", sourceReviewAllowed: true, nativeExecution: "NOT_RUN",
        destination: "Connected physical device only", cliAllowed: false,
      });
      warnings.push("Xcode is user-owned. Preserve unverified build and device status. No CLI, simulator, parallel session or cleanup.");
      if (!ownership.readOnly) blockers.push("Native execution requires the user-owned Xcode GUI. Source review can proceed.");
    } else {
      addCommand(commands, "xcode-version", "xcodebuild", ["-version"], root, "preflight", "Capture the installed Xcode version before compiling.");
      if (xcodeTarget) {
        addCommand(commands, "xcode-discover-schemes", "xcodebuild", ["-list", "-json", targetFlag, xcodeTarget], root, "preflight", "Discover and validate the actual Xcode scheme list; do not guess a scheme.", true, ["xcode-version"]);
      }
      if (xcodeTarget && !scheme) {
        if (!ownership.readOnly) blockers.push("An explicit Xcode scheme is required before LUMA can generate a build command.");
      } else if (xcodeTarget && !ownership.readOnly) {
        const args = ["build-for-testing", targetFlag, xcodeTarget, "-scheme", scheme, "-destination", "generic/platform=iOS", "CODE_SIGNING_ALLOWED=NO"];
        addCommand(commands, "xcode-build-for-testing", "xcodebuild", args, root, "build", "Compile the selected native target and its test bundles using Xcode's default DerivedData.", true, ["xcode-version", "xcode-discover-schemes"]);
        requiredRoles.push("build");
        if (input.physicalDeviceId && input.physicalDeviceConfirmed === true) {
          const testArgs = ["test-without-building", targetFlag, xcodeTarget, "-scheme", scheme, "-destination", "id=" + input.physicalDeviceId, "CODE_SIGNING_ALLOWED=NO"];
          addCommand(commands, "xcode-physical-tests", "xcodebuild", testArgs, root, "test", "Run built tests on the explicitly confirmed physical device.", true, ["xcode-version", "xcode-discover-schemes", "xcode-build-for-testing"]);
          requiredRoles.push("test");
        } else warnings.push("Native runtime tests require an explicitly confirmed physical device; simulator substitution is disabled.");
      }
    }
  }

  if (ownership.nativeRequired && request.platform === "android") {
    projectType.push("android-native");
    const gradleRoot = await findAndroidProject(root);
    if (gradleRoot === null) blockers.push("Android target requires a real Gradle wrapper and settings.gradle file.");
    else {
      const cwd = gradleRoot ? path.join(root, ...gradleRoot.split("/")) : root;
      toolchains.gradle = { root: gradleRoot || ".", wrapper: "bash ./gradlew", daemonReuse: false };
      for (const relative of [
        [gradleRoot, "gradlew"].filter(Boolean).join("/"),
        [gradleRoot, "settings.gradle.kts"].filter(Boolean).join("/"),
        [gradleRoot, "settings.gradle"].filter(Boolean).join("/"),
        [gradleRoot, "gradle/wrapper/gradle-wrapper.properties"].filter(Boolean).join("/"),
      ]) {
        const snapshot = await snapshotProjectFile(root, relative);
        if (snapshot) sourceSnapshot.push(snapshot);
      }
      addCommand(commands, "gradle-version", "bash", ["./gradlew", "--version"], cwd, "preflight", "Capture the wrapper-pinned Gradle and JVM versions.");
      if (!ownership.readOnly) {
        addCommand(commands, "gradle-tests", "bash", ["./gradlew", "test"], cwd, "test", "Run Android unit and module tests.", true, ["gradle-version"]);
        addCommand(commands, "gradle-assemble", "bash", ["./gradlew", "assembleDebug"], cwd, "build", "Compile the Android debug application.", true, ["gradle-version"]);
        requiredRoles.push("test", "build");
        addCommand(commands, "gradle-lint", "bash", ["./gradlew", "lint"], cwd, "lint", "Run Android lint checks.", false, ["gradle-version"]);
      }
    }
  }

  if (ownership.backendRequired && !packageManifest) {
    blockers.push("Backend execution cannot proceed without the canonical package manifest.");
  }
  if (!ownership.readOnly && request.paths.length === 0) {
    warnings.push("No exact changed source paths were supplied; the snapshot binds manifests/configuration only, not the implementation files.");
  }
  for (const requestedPath of request.paths) {
    let relative = requestedPath;
    if (path.isAbsolute(relative)) {
      relative = path.relative(root, path.resolve(relative)).split(path.sep).join("/");
      if (!relative || relative === ".." || relative.startsWith("../") || path.isAbsolute(relative)) {
        blockers.push("Source path is outside projectRoot: " + requestedPath);
        continue;
      }
    }
    try {
      const entry = await inspectPath(root, relative);
      if (!entry) {
        warnings.push("Requested source path was not found and cannot be snapshotted: " + requestedPath);
        continue;
      }
      if (!entry.metadata.isFile()) {
        warnings.push("Requested source path is not a regular file and was not snapshotted: " + requestedPath);
        continue;
      }
      const sourceSnapshotEntry = await snapshotProjectFile(root, relative);
      if (sourceSnapshotEntry) sourceSnapshot.push(sourceSnapshotEntry);
    } catch (error) {
      blockers.push("Cannot safely snapshot requested source path " + requestedPath + ": " + (error instanceof Error ? error.message : String(error)));
    }
  }
  if (toolchains.xcode?.mode !== "USER_OWNED_GUI" && !commands.some((command) => command.role === "build") && !commands.some((command) => command.role === "syntax") && !ownership.readOnly) blockers.push("No build command was generated; implementation must remain blocked until the canonical build/compile check is identified.");
  if (toolchains.xcode?.mode !== "USER_OWNED_GUI" && !commands.some((command) => command.role === "test") && !ownership.readOnly) warnings.push("No task-relevant test command was generated; a successful syntax/build check alone is not a verified repair.");

  const snapshot = unique(sourceSnapshot.map((item) => item.path)).map((relative) => sourceSnapshot.find((item) => item.path === relative));
  const body = {
    schemaVersion: 1,
    request,
    ownership,
    projectRoot: root,
    projectType: unique(projectType),
    sourceRevision,
    sourceSnapshot: snapshot,
    sourceSnapshotSha256: sha256Canonical(snapshot),
    toolchains,
    commands,
    phases: phasePlan(ownership),
    requiredRoles: unique(requiredRoles),
    warnings: unique(warnings),
    blockers: unique(blockers),
    handoff: ownership.backendRequired ? {
      required: true,
      skill: BACKEND_SKILL,
      canonicalRepository: "Pure Pets Infra/",
      exactProjectRequired: true,
      deploymentAllowed: false,
      legacyFallbackAllowed: false,
      instruction: "Invoke FIRECORE before backend implementation. Never deploy, alter production data, weaken rules, disable App Check or restore legacy chat/notification paths under this plan.",
    } : { required: false },
  };
  const planDigest = sha256Canonical(body);
  return {
    ...body,
    planDigest,
    valid: blockers.length === 0,
    readyToExecute: blockers.length === 0 && toolchains.xcode?.mode !== "USER_OWNED_GUI",
    status: blockers.length ? "BLOCKED/UNVERIFIED" : toolchains.xcode?.mode === "USER_OWNED_GUI" ? "SOURCE_ONLY" : warnings.length ? "READY_WITH_GAPS" : "READY_TO_EXECUTE",
    implementationAuthorized: false,
    targetCertified: false,
    productionEligible: false,
    readOnly: true,
    executionPolicy: {
      commandsAreArgv: true,
      preflightMustPassBeforeBuild: true,
      shellInterpolation: false,
      automaticExecution: false,
      dependencyInstallation: false,
      deploymentCommands: false,
      defaultDerivedDataOnly: true,
      productionMutation: false,
    },
    proofBoundary: "This is a source/configuration-aware execution plan, not a command execution receipt, build pass, target certification or production authorization.",
    errors: [],
  };
}

function containsPotentialSecret(value) {
  return /(?:AIza[0-9A-Za-z_-]{30,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|(?:sk_live_|rk_live_|ghp_|github_pat_|xox[baprs]-)[A-Za-z0-9_-]{12,}|Bearer\s+[A-Za-z0-9._~-]{20,}|password\s*[:=]\s*["']?[^ \r\n"']{8,})/iu.test(value);
}

function parseVersionFromLog(value) {
  const match = /(?:^|\n)\s*(v?\d+\.\d+\.\d+)\s*(?:\n|$)/u.exec(value);
  return match?.[1] ?? null;
}

export async function verifyExecutionReceipt(input) {
  if (!isRecord(input) || !isRecord(input.plan) || !Array.isArray(input.records)) {
    return blocked(["receipt must contain plan and records."]);
  }
  const plan = input.plan;
  if (!hasText(input.evidenceRoot, 8192) || !path.isAbsolute(input.evidenceRoot)) {
    return blocked(["evidenceRoot must be an absolute directory containing immutable command logs."]);
  }
  if (!path.isAbsolute(textOf(plan.projectRoot))) {
    return blocked(["Execution plan projectRoot must be absolute."]);
  }
  if (!Array.isArray(plan.sourceSnapshot) || !isSha256(plan.sourceSnapshotSha256)
    || sha256Canonical(plan.sourceSnapshot) !== plan.sourceSnapshotSha256) {
    return blocked(["Execution plan source snapshot digest is invalid."]);
  }
  if (!isSha256(plan.planDigest) || sha256Canonical(planDigestPayload(plan)) !== plan.planDigest) {
    return blocked(["Execution plan digest is stale or does not match its canonical fields."]);
  }
  if (plan.valid !== true || plan.readyToExecute !== true || !Array.isArray(plan.blockers)
    || plan.blockers.length !== 0 || plan.ownership?.readOnly === true) {
    return blocked(["A blocked or read-only plan cannot be verified as a successful execution."]);
  }
  if (!Array.isArray(plan.commands) || !plan.commands.length) {
    return blocked(["Execution plan has no executable verification commands."]);
  }
  const commandIds = new Set();
  for (const command of plan.commands) {
    if (!isRecord(command) || !hasText(command.id, 128) || commandIds.has(command.id)
      || !Array.isArray(command.argv) || !command.argv.length
      || command.argv.some((argument) => typeof argument !== "string" || argument.length > 8192)
      || !path.isAbsolute(textOf(command.cwd))
      || command.shell !== false || command.mutates !== false || command.deployment !== false
      || !Array.isArray(command.requiresSuccessful)
      || command.deployment || /(?:^|[: ])deploy(?:$|[ :])/iu.test(command.argv.join(" "))) {
      return blocked(["Execution plan contains a malformed, mutating, deployment or shell-based command."]);
    }
    commandIds.add(command.id);
  }
  if (plan.ownership?.backendRequired && (plan.handoff?.required !== true || plan.handoff?.deploymentAllowed !== false)) {
    return blocked(["Backend execution plan is missing the mandatory FIRECORE handoff or deployment prohibition."]);
  }
  const errors = [];
  const warnings = [];
  const seen = new Set();
  const verified = [];
  const logTextByCommand = new Map();
  for (const record of input.records) {
    if (!isRecord(record) || !hasText(record.commandId, 128) || seen.has(record.commandId)) {
      errors.push("Malformed or duplicate command receipt.");
      continue;
    }
    seen.add(record.commandId);
    const command = plan.commands.find((item) => item.id === record.commandId);
    if (!command) {
      errors.push("Receipt contains a command that was not present in the plan: " + record.commandId);
      continue;
    }
    if (JSON.stringify(record.argv) !== JSON.stringify(command.argv) || record.cwd !== command.cwd) {
      errors.push(record.commandId + ": executed argv or working directory differs from the plan.");
      continue;
    }
    if (!Number.isInteger(record.exitCode) || record.exitCode !== 0) {
      errors.push(record.commandId + ": command did not exit successfully.");
      continue;
    }
    if (!isStrictIsoTimestamp(record.startedAt) || !isStrictIsoTimestamp(record.completedAt)
      || Date.parse(record.completedAt) < Date.parse(record.startedAt)) {
      errors.push(record.commandId + ": invalid execution timestamps.");
      continue;
    }
    if (plan.sourceRevision && record.sourceRevision !== plan.sourceRevision) {
      errors.push(record.commandId + ": source revision differs from the planned revision.");
      continue;
    }
    if (!hasText(record.logPath, 1024) || !isSha256(record.logSha256)) {
      errors.push(record.commandId + ": a bounded log path and SHA-256 are required.");
      continue;
    }
    try {
      const log = await readRegularFile(input.evidenceRoot, record.logPath, { maximumBytes: MAX_LOG_BYTES });
      if (log.sha256 !== record.logSha256 || !log.bytes) throw new Error("Log bytes do not match the declared hash.");
      const logText = log.buffer.toString("utf8");
      if (containsPotentialSecret(logText)) throw new Error("Log contains content matching a secret/token pattern; redact it and capture a new log.");
      logTextByCommand.set(record.commandId, logText);
      if (record.commandId === "xcode-discover-schemes" && plan.toolchains?.xcode?.scheme) {
        let schemeDocument;
        try {
          schemeDocument = JSON.parse(logText);
        } catch {
          throw new Error("Xcode scheme discovery log is not valid JSON.");
        }
        const schemes = [
          ...(Array.isArray(schemeDocument.workspace?.schemes) ? schemeDocument.workspace.schemes : []),
          ...(Array.isArray(schemeDocument.project?.schemes) ? schemeDocument.project.schemes : []),
        ];
        if (!schemes.includes(plan.toolchains.xcode.scheme)) {
          throw new Error("The requested Xcode scheme was not present in the discovered workspace/project schemes.");
        }
      }
      if (command.role === "test") {
        const summary = record.testSummary;
        if (!isRecord(summary) || !["tests", "passed", "failed", "skipped"].every((key) => Number.isInteger(summary[key]) && summary[key] >= 0)
          || summary.tests < 1 || summary.passed + summary.failed + summary.skipped !== summary.tests || summary.failed !== 0) {
          throw new Error("Test receipt needs a non-empty, internally consistent zero-failure testSummary.");
        }
        if (summary.skipped > 0) warnings.push(record.commandId + ": " + summary.skipped + " tests were skipped; they are not counted as passing.");
      }
      verified.push({ commandId: record.commandId, role: command.role, exitCode: 0, startedAt: record.startedAt, completedAt: record.completedAt, logPath: record.logPath, logSha256: log.sha256 });
    } catch (error) {
      errors.push(record.commandId + ": " + (error instanceof Error ? error.message : String(error)));
    }
  }

  for (const record of input.records) {
    const command = plan.commands.find((item) => item.id === record?.commandId);
    if (!command || !Array.isArray(command.requiresSuccessful)) continue;
    for (const prerequisiteId of command.requiresSuccessful) {
      const prerequisite = verified.find((item) => item.commandId === prerequisiteId);
      if (!prerequisite) errors.push(command.id + ": prerequisite did not produce a verified receipt: " + prerequisiteId);
      else if (Date.parse(prerequisite.completedAt) > Date.parse(record.startedAt)) {
        errors.push(command.id + ": prerequisite completed after this command started: " + prerequisiteId);
      }
    }
  }

  const missing = plan.commands.filter((command) => command.required && !seen.has(command.id));
  for (const command of missing) errors.push("Missing required command receipt: " + command.id);

  for (const snapshot of plan.sourceSnapshot ?? []) {
    try {
      const current = await readRegularFile(plan.projectRoot, snapshot.path, { maximumBytes: MAX_SOURCE_BYTES });
      if (current.sha256 !== snapshot.sha256) errors.push("Project manifest changed after planning: " + snapshot.path);
    } catch {
      errors.push("Project manifest is no longer readable: " + snapshot.path);
    }
  }

  const nodeVersionLog = logTextByCommand.get("node-version");
  if (nodeVersionLog && plan.toolchains?.node?.nodeEngine) {
    const nodeVersion = parseVersionFromLog(nodeVersionLog);
    if (!nodeVersion) errors.push("node-version receipt did not contain a parseable Node version.");
    else {
      const compatibility = satisfiesVersionRange(nodeVersion, plan.toolchains.node.nodeEngine);
      if (compatibility.compatible !== true) errors.push("Executed Node version is incompatible: " + compatibility.reason);
    }
  }
  const packageManagerLog = logTextByCommand.get("package-manager-version");
  if (packageManagerLog && plan.toolchains?.node?.npmEngine) {
    const managerVersion = parseVersionFromLog(packageManagerLog);
    if (!managerVersion) errors.push("package-manager-version receipt did not contain a parseable package-manager version.");
    else {
      const compatibility = satisfiesVersionRange(managerVersion, plan.toolchains.node.npmEngine);
      if (compatibility.compatible !== true) errors.push("Executed package-manager version is incompatible: " + compatibility.reason);
    }
  }

  const testReceipts = verified.filter((item) => item.role === "test");
  if (!testReceipts.length) warnings.push("No test execution receipt exists; a build alone cannot verify a repair.");
  if (errors.length) {
    return {
      valid: false,
      status: "RECEIPT_FAILED/BLOCKED",
      verifiedCommands: verified,
      errors: unique(errors),
      warnings: unique(warnings),
      executionVerified: false,
      hostExecutionAttested: false,
      receiptValidated: false,
      targetCertified: false,
      productionEligible: false,
      readOnly: true,
      proofBoundary: "A failed, missing, stale or untrusted command receipt cannot certify the target.",
    };
  }
  const requiredCount = plan.commands.filter((command) => command.required).length;
  const complete = verified.length >= requiredCount && testReceipts.length > 0 && warnings.length === 0;
  return {
    valid: complete,
    status: complete ? "RECEIPT_VALIDATED" : "RECEIPT_VALIDATED_WITH_GAPS",
    planDigest: plan.planDigest,
    verifiedCommands: verified,
    verifiedCount: verified.length,
    requiredCount,
    warnings: unique(warnings),
    errors: [],
    implementationAuthorized: false,
    executionVerified: false,
    hostExecutionAttested: false,
    receiptValidated: true,
    targetCertified: false,
    productionEligible: false,
    readOnly: true,
    proofBoundary: "The receipt structure, declared command argv/cwd, exit status, timestamps, hashed redacted logs and unchanged manifests were validated. The host execution itself is not independently attested; native runtime, Firebase emulator/security, physical-device, production and independent-review evidence remain separate gates.",
  };
}
