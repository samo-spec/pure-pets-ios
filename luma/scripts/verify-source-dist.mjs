#!/usr/bin/env node
import path from "node:path";

import {
  PACKAGE_ROOT,
  inventory,
  inventoryDigest,
  pathExists,
  readJson,
  walkFiles,
} from "./lib/release-utils.mjs";

export async function verifySourceDist(rootPath = PACKAGE_ROOT) {
  const sourceRoot = path.join(rootPath, "src");
  const distributionRoot = path.join(rootPath, "dist");
  const failures = [];
  if (!(await pathExists(sourceRoot))) failures.push("src/ is missing");
  if (!(await pathExists(distributionRoot))) failures.push("dist/ is missing");
  if (failures.length) return { pass: false, failures };

  const sourceFiles = await walkFiles(sourceRoot);
  const distributionFiles = (await walkFiles(distributionRoot)).filter((entry) => entry !== "BUILD-METADATA.json");
  if (JSON.stringify(sourceFiles) !== JSON.stringify(distributionFiles)) {
    failures.push("src/ and dist/ file inventories differ");
  }

  const sourceInventory = await inventory(sourceRoot, sourceFiles);
  const distributionInventory = await inventory(distributionRoot, distributionFiles);
  const distributionByPath = new Map(distributionInventory.map((entry) => [entry.path, entry]));
  for (const source of sourceInventory) {
    const output = distributionByPath.get(source.path);
    if (!output || output.sha256 !== source.sha256 || output.bytes !== source.bytes) {
      failures.push(`derived output differs from source: ${source.path}`);
    }
  }

  const packageManifest = await readJson(path.join(rootPath, "package.json"));
  const metadataPath = path.join(distributionRoot, "BUILD-METADATA.json");
  if (!(await pathExists(metadataPath))) {
    failures.push("dist/BUILD-METADATA.json is missing");
  } else {
    const metadata = await readJson(metadataPath);
    if (metadata.generated !== true || metadata.generator !== "scripts/build.mjs") failures.push("generated output label is invalid");
    if (metadata.identity !== "luma" || metadata.version !== packageManifest.version) failures.push("build metadata identity is invalid");
    if (metadata.sourceFileCount !== sourceInventory.length) failures.push("build metadata source count is stale");
    if (metadata.sourceTreeSha256 !== inventoryDigest(sourceInventory)) failures.push("build metadata source hash is stale");
  }

  return {
    pass: failures.length === 0,
    scope: "Byte-for-byte source/dist parity plus deterministic generated metadata",
    sourceFiles: sourceFiles.length,
    sourceTreeSha256: inventoryDigest(sourceInventory),
    failures,
  };
}

const result = await verifySourceDist();
process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
if (!result.pass) process.exitCode = 1;
