#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { constants } from "node:fs";
import {
  chmod,
  copyFile,
  lstat,
  mkdir,
  mkdtemp,
  rm,
  utimes,
  writeFile,
} from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { generateChecksums } from "./generate-checksums.mjs";
import {
  PACKAGE_ROOT,
  atomicWrite,
  copyFileTree,
  inventory,
  inventoryDigest,
  isWithin,
  loadAllowlist,
  pathExists,
  readJson,
  sha256File,
  walkFiles,
} from "./lib/release-utils.mjs";

const IDENTITY = "luma";
const VERSION = (await readJson(path.join(PACKAGE_ROOT, "package.json"))).version;
const MINIMUM_NODE_VERSION = [22, 16, 0];
const MINIMUM_NPM_MAJOR = 10;
const MAXIMUM_NPM_MAJOR = 12;
const MAXIMUM_NODE_MAJOR = 27;
const NORMALIZED_TIME = new Date("1980-01-01T00:00:00.000Z");

function parseOutputDirectory(argv) {
  if (argv.length === 0) return path.join(PACKAGE_ROOT, "release");
  if (argv.length === 2 && argv[0] === "--output-dir" && argv[1]) return path.resolve(argv[1]);
  throw new Error("Usage: release.mjs [--output-dir <directory>]");
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd,
    env: options.env || process.env,
    input: options.input,
    encoding: "utf8",
    maxBuffer: 32 * 1024 * 1024,
  });
  if (result.stdout && options.quiet !== true) process.stdout.write(result.stdout);
  if (result.stderr && options.quiet !== true) process.stderr.write(result.stderr);
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error(`${command} ${args.join(" ")} failed with status ${result.status}`);
  return result;
}

function parseVersion(value) {
  const match = /^(\d+)\.(\d+)\.(\d+)(?:[-+].*)?$/u.exec(value);
  return match ? match.slice(1, 4).map(Number) : null;
}

function supportsNode(value) {
  const parts = parseVersion(value);
  if (!parts || parts[0] < MINIMUM_NODE_VERSION[0] || parts[0] >= MAXIMUM_NODE_MAJOR) return false;
  if (parts[0] > MINIMUM_NODE_VERSION[0]) return true;
  if (parts[1] !== MINIMUM_NODE_VERSION[1]) return parts[1] > MINIMUM_NODE_VERSION[1];
  return parts[2] >= MINIMUM_NODE_VERSION[2];
}

function supportsNpm(value) {
  const parts = parseVersion(value);
  return Boolean(parts && parts[0] >= MINIMUM_NPM_MAJOR && parts[0] < MAXIMUM_NPM_MAJOR);
}

function observeSupportedToolchain() {
  const npmResult = run("npm", ["--version"], { quiet: true });
  const npmVersion = npmResult.stdout.trim();
  if (!supportsNode(process.versions.node) || !supportsNpm(npmVersion)) {
    throw new Error(`Supported toolchain required: Node >=22.16.0 <27 and npm >=10 <12; observed Node ${process.versions.node}, npm ${npmVersion}`);
  }
  return { node: process.versions.node, npm: npmVersion };
}

async function normalizeArchiveInputs(packageRoot) {
  const files = await walkFiles(packageRoot);
  for (const relative of files) {
    const absolute = path.join(packageRoot, ...relative.split("/"));
    await chmod(absolute, relative === "dist/cli.mjs" ? 0o755 : 0o644);
    await utimes(absolute, NORMALIZED_TIME, NORMALIZED_TIME);
  }
  return files;
}

function createZip(workingDirectory, packageName, files, archivePath) {
  const zipEntries = files.map((relative) => `${packageName}/${relative}`).join("\n") + "\n";
  run("zip", ["-X", "-q", archivePath, "-@"], { cwd: workingDirectory, input: zipEntries, quiet: true });
}

const outputDirectory = parseOutputDirectory(process.argv.slice(2));
const observedToolchain = observeSupportedToolchain();
await mkdir(outputDirectory, { recursive: true });
const outputMetadata = await lstat(outputDirectory);
if (!outputMetadata.isDirectory() || outputMetadata.isSymbolicLink()) throw new Error("Release output must be a real directory, not a symlink");

const archiveName = `${IDENTITY}-${VERSION}.zip`;
const finalArchive = path.join(outputDirectory, archiveName);
const finalChecksum = `${finalArchive}.sha256`;
if (await pathExists(finalArchive) || await pathExists(finalChecksum)) {
  throw new Error(`Refusing to overwrite an existing release artifact: ${finalArchive}`);
}

const temporaryRoot = await mkdtemp(path.join(os.tmpdir(), `${IDENTITY}-release-`));
if (!isWithin(os.tmpdir(), temporaryRoot) || !path.basename(temporaryRoot).startsWith(`${IDENTITY}-release-`)) {
  throw new Error("Unsafe temporary release directory");
}

try {
  const cleanRoot = path.join(temporaryRoot, "clean", IDENTITY);
  const stagedRoot = path.join(temporaryRoot, "stage", IDENTITY);
  await mkdir(cleanRoot, { recursive: true });
  await mkdir(stagedRoot, { recursive: true });

  const rootConfig = await loadAllowlist(PACKAGE_ROOT);
  const sourceFiles = (await walkFiles(PACKAGE_ROOT, { ignoredTopLevel: rootConfig.releaseExcludedTopLevel }))
    .filter((relative) => !rootConfig.generatedReleaseFiles.includes(relative));
  await copyFileTree(PACKAGE_ROOT, cleanRoot, sourceFiles);

  run("npm", ["ci", "--ignore-scripts", "--no-audit", "--no-fund"], {
    cwd: cleanRoot,
    env: { ...process.env, npm_config_audit: "false", npm_config_fund: "false" },
  });
  for (const { script, args } of [
    { script: "build.mjs", args: [] },
  { script: "static-analysis.mjs", args: [] },
    { script: "run-tests.mjs", args: ["--coverage"] },
    { script: "lint.mjs", args: [] },
    { script: "verify-package.mjs", args: [] },
    { script: "verify-source-dist.mjs", args: [] },
    { script: "verify-routing.mjs", args: [] },
    { script: "run-evals.mjs", args: [] },
    { script: "run-evals.mjs", args: ["--transfer"] },
    { script: "run-evals.mjs", args: ["--bilingual"] },
    { script: "capability-audit.mjs", args: [] },
  { script: "run-invention-evals.mjs", args: [] },
    { script: "run-v8-evals.mjs", args: [] },
    { script: "run-v10-evals.mjs", args: [] },
    { script: "mcp-smoke.mjs", args: [] },
  ]) {
    run(process.execPath, [path.join(cleanRoot, "scripts", script), ...args], { cwd: cleanRoot });
  }

  const cleanConfig = await loadAllowlist(cleanRoot);
  const cleanLockfile = await readJson(path.join(cleanRoot, "package-lock.json"));
  const dependencyCount = Object.keys(cleanLockfile.packages || {}).filter((entry) => entry !== "").length;
  if (dependencyCount !== 0) throw new Error(`Dependency-free release contract violated: lockfile contains ${dependencyCount} dependency packages`);
  const distributableFiles = (await walkFiles(cleanRoot, { ignoredTopLevel: cleanConfig.releaseExcludedTopLevel }))
    .filter((relative) => !cleanConfig.generatedReleaseFiles.includes(relative));
  await copyFileTree(cleanRoot, stagedRoot, distributableFiles);

  const sourcePaths = await walkFiles(path.join(stagedRoot, "src"));
  const sourceInventory = await inventory(path.join(stagedRoot, "src"), sourcePaths);
  const buildMetadata = await readJson(path.join(stagedRoot, "dist", "BUILD-METADATA.json"));
  const provenance = {
    schemaVersion: 1,
    subject: IDENTITY,
    version: VERSION,
    license: "MIT",
    build: {
      command: "npm ci --ignore-scripts && build && static-analysis && coverage && package/parity/routing/invention/V8/V10/MCP verification",
      validation: ["isolated-pinned-eslint", "typescript-checkJs", "repository-lint", "regression-with-coverage", "identity-and-package-hygiene",
        "source-distribution-parity", "skill-routing", "routing-evaluations", "invention-adversarial-evaluations", "v8-creative-lab-evaluations", "v10-computational-studio-evaluations", "real-mcp-stdio-smoke"],
      node: observedToolchain.node,
      npm: observedToolchain.npm,
      dependencyCount,
      normalizedArchiveEpoch: NORMALIZED_TIME.toISOString(),
      sourceFileCount: sourceInventory.length,
      sourceTreeSha256: inventoryDigest(sourceInventory),
      derivedTreeSha256: buildMetadata.sourceTreeSha256,
    },
    proofBoundaries: {
      packageArchitecture: "verified-in-clean-room",
      oneTarget: "BLOCKED/UNVERIFIED until executed against that target",
      benchmark: "BLOCKED/UNVERIFIED until observed and hashed",
      universalConsistency: "BLOCKED/UNVERIFIED until repeated independent native evidence exists",
      appleRecognition: "not claimed",
    },
  };
  await atomicWrite(path.join(stagedRoot, "RELEASE-PROVENANCE.json"), `${JSON.stringify(provenance, null, 2)}\n`);
  await generateChecksums(stagedRoot);
  run(process.execPath, [path.join(stagedRoot, "scripts", "verify-package.mjs"), "--root", stagedRoot, "--require-hashes"], { cwd: stagedRoot });
  run(process.execPath, [path.join(stagedRoot, "scripts", "verify-source-dist.mjs")], { cwd: stagedRoot });

  const archiveFiles = await normalizeArchiveInputs(stagedRoot);
  const firstArchive = path.join(temporaryRoot, archiveName);
  const secondArchive = path.join(temporaryRoot, `repro-${archiveName}`);
  createZip(path.dirname(stagedRoot), IDENTITY, archiveFiles, firstArchive);
  createZip(path.dirname(stagedRoot), IDENTITY, archiveFiles, secondArchive);
  const firstSha = await sha256File(firstArchive);
  const secondSha = await sha256File(secondArchive);
  if (firstSha !== secondSha) throw new Error("Reproducibility failure: identical normalized package inputs produced different ZIP checksums");

  const extractRoot = path.join(temporaryRoot, "extract");
  await mkdir(extractRoot, { recursive: true });
  run("unzip", ["-q", firstArchive, "-d", extractRoot], { quiet: true });
  const extractedPackage = path.join(extractRoot, IDENTITY);
  run(process.execPath, [path.join(extractedPackage, "scripts", "verify-package.mjs"), "--root", extractedPackage, "--require-hashes"], { cwd: extractedPackage });
  run(process.execPath, [path.join(extractedPackage, "scripts", "verify-source-dist.mjs")], { cwd: extractedPackage });
  run(process.execPath, [path.join(extractedPackage, "scripts", "run-tests.mjs"), "--coverage"], { cwd: extractedPackage });
  run(process.execPath, [path.join(extractedPackage, "scripts", "verify-routing.mjs")], { cwd: extractedPackage });
  run(process.execPath, [path.join(extractedPackage, "scripts", "run-invention-evals.mjs")], { cwd: extractedPackage });
  run(process.execPath, [path.join(extractedPackage, "scripts", "run-v8-evals.mjs")], { cwd: extractedPackage });
  run(process.execPath, [path.join(extractedPackage, "scripts", "run-v10-evals.mjs")], { cwd: extractedPackage });
  run(process.execPath, [path.join(extractedPackage, "scripts", "mcp-smoke.mjs")], { cwd: extractedPackage });

  await copyFile(firstArchive, finalArchive, constants.COPYFILE_EXCL);
  await writeFile(finalChecksum, `${firstSha}  ${archiveName}\n`, { flag: "wx", mode: 0o644 });
  process.stdout.write(`${JSON.stringify({
    pass: true,
    archive: finalArchive,
    sha256: firstSha,
    reproducibleZip: true,
    cleanRoomExtraction: true,
    targetEvidence: "SEPARATE; BLOCKED/UNVERIFIED until executed",
  }, null, 2)}\n`);
} finally {
  await rm(temporaryRoot, { recursive: true, force: true });
}
