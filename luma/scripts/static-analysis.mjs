#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { readFile } from "node:fs/promises";
import { mkdtemp, rm } from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { PACKAGE_ROOT } from "./lib/release-utils.mjs";
import { validatePinnedToolchain } from "../src/core/build-toolchain.mjs";

const selected = process.argv.slice(2);
if (selected.length > 1 || (selected.length && !["--typecheck-only", "--eslint-only"].includes(selected[0]))) {
  throw new Error("Usage: static-analysis.mjs [--typecheck-only|--eslint-only]");
}
const cacheRoot = process.env.LUMA_STATIC_TOOLS_ROOT;
if (cacheRoot && !path.isAbsolute(cacheRoot)) throw new Error('LUMA_STATIC_TOOLS_ROOT must be an absolute path');
const toolchainRoot = cacheRoot || await mkdtemp(path.join(os.tmpdir(), "swiftymax-v8-static-"));
const installedLocally = Boolean(cacheRoot);
function run(command, args) {
  const result = spawnSync(command, args, { cwd: PACKAGE_ROOT, encoding: "utf8", maxBuffer: 16 * 1024 * 1024 });
  if (result.status !== 0 || result.error) {
    throw new Error(`${command} failed: ${result.error?.message ?? `${result.stdout}\n${result.stderr}`}`);
  }
  return result.stdout;
}

try {
  // Tooling is pinned and isolated. Neither manifests/lockfiles nor the plugin's
  // dependency-free runtime are modified by static analysis.
  if (!installedLocally) {
    run("npm", ["install", "--prefix", toolchainRoot, "--no-save", "--no-package-lock", "--ignore-scripts", "--no-audit", "--no-fund",
      "typescript@5.9.2", "@types/node@22.18.0", "eslint@9.34.0"]);
  }
  const mods = path.join(toolchainRoot, "node_modules");
  const versions = {
    typescript: JSON.parse(await readFile(path.join(mods, 'typescript', 'package.json'), 'utf8')).version,
    eslint: JSON.parse(await readFile(path.join(mods, 'eslint', 'package.json'), 'utf8')).version,
    nodeTypes: JSON.parse(await readFile(path.join(mods, '@types', 'node', 'package.json'), 'utf8')).version,
  };
  const pinned = validatePinnedToolchain(versions);
  if (!pinned.valid) throw new Error(`Unexpected static toolchain: ${pinned.errors.join('; ')}`);
  const stages = [];
  if (!selected.includes("--typecheck-only")) {
    run(process.execPath, [path.join(mods, "eslint", "bin", "eslint.js"), "--no-config-lookup", "--config", "eslint.config.mjs", "."]);
    stages.push("ESLint 9.34.0");
  }
  if (!selected.includes("--eslint-only")) {
    run(process.execPath, [path.join(mods, "typescript", "bin", "tsc"), "--noEmit", "-p", "tsconfig.json", "--typeRoots", path.join(mods, "@types")]);
    stages.push("TypeScript 5.9.2 checkJs + Node 22.18.0 declarations");
  }
  process.stdout.write(`${JSON.stringify({ pass: true, stages, dependencyIsolation: !installedLocally, pinnedLocalToolCache: installedLocally, scope: "Actual parser and production source type graph; no runtime certification" }, null, 2)}\n`);
} finally {
  if (!installedLocally) await rm(toolchainRoot, { recursive: true, force: true });
}
