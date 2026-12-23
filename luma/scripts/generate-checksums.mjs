#!/usr/bin/env node
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  PACKAGE_ROOT,
  atomicWrite,
  inventory,
  loadAllowlist,
  walkFiles,
} from "./lib/release-utils.mjs";

function parseArgs(argv) {
  let rootPath = PACKAGE_ROOT;
  for (let index = 0; index < argv.length; index += 1) {
    if (argv[index] !== "--root" || !argv[index + 1]) throw new Error("Usage: generate-checksums.mjs [--root <package-root>]");
    rootPath = path.resolve(argv[++index]);
  }
  return rootPath;
}

export async function generateChecksums(rootPath) {
  const config = await loadAllowlist(rootPath);
  const files = (await walkFiles(rootPath, { ignoredTopLevel: config.localOnlyDirectories })).filter((relative) => relative !== "HASHES.json");
  const manifest = {
    schemaVersion: 1,
    subject: config.identity.internal,
    version: config.identity.version,
    algorithm: "sha256",
    selfExcluded: "HASHES.json",
    files: await inventory(rootPath, files),
  };
  await atomicWrite(path.join(rootPath, "HASHES.json"), `${JSON.stringify(manifest, null, 2)}\n`);
  return manifest;
}

if (path.resolve(process.argv[1] || "") === fileURLToPath(import.meta.url)) {
  const manifest = await generateChecksums(parseArgs(process.argv.slice(2)));
  process.stdout.write(`${JSON.stringify({ pass: true, files: manifest.files.length }, null, 2)}\n`);
}
