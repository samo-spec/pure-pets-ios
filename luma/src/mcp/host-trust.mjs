import { open, lstat, realpath } from "node:fs/promises";
import path from "node:path";

import { isRecord, isWithin } from "../evidence/primitives.mjs";
import {
  assertHostTrustContext,
  createHostTrustContext,
} from "../evidence/trust.mjs";

export const HOST_TRUST_CONFIG_ENV = "LUMA_HOST_TRUST_CONFIG";
const MAXIMUM_CONFIG_BYTES = 1024 * 1024;
const ALLOWED_CONFIG_FIELDS = new Set([
  "schemaVersion",
  "expectedPolicySha256",
  "expectedSigners",
  "purpose",
  "expectedTarget",
  "expectedBenchmark",
  "expectedCreativeScope",
]);

async function readOwnedConfig(configPath) {
  if (!path.isAbsolute(configPath)) throw new Error(`${HOST_TRUST_CONFIG_ENV} must be an absolute host-owned path`);
  const absolute = path.resolve(configPath);
  const metadata = await lstat(absolute);
  if (!metadata.isFile() || metadata.isSymbolicLink()) throw new Error("host trust config must be a regular non-symlink file");
  const resolved = await realpath(absolute);
  if (resolved !== absolute) throw new Error("host trust config path must not traverse symbolic-link components");
  if ((metadata.mode & 0o022) !== 0) throw new Error("host trust config must not be group- or world-writable");
  if (typeof process.getuid === "function" && metadata.uid !== process.getuid()) {
    throw new Error("host trust config must be owned by the current process user");
  }
  if (metadata.size > MAXIMUM_CONFIG_BYTES) throw new Error("host trust config exceeds 1 MiB");

  const handle = await open(absolute, "r");
  try {
    const before = await handle.stat();
    if (!before.isFile()) throw new Error("host trust config must be a regular non-symlink file");
    if ((before.mode & 0o022) !== 0) throw new Error("host trust config must not be group- or world-writable");
    if (typeof process.getuid === "function" && before.uid !== process.getuid()) {
      throw new Error("host trust config must be owned by the current process user");
    }
    if (before.size > MAXIMUM_CONFIG_BYTES) throw new Error("host trust config exceeds 1 MiB");
    const buffer = await handle.readFile();
    const after = await handle.stat();
    if (before.dev !== after.dev || before.ino !== after.ino || before.size !== after.size || buffer.length !== after.size) {
      throw new Error("host trust config changed while being read");
    }
    let value;
    try {
      value = JSON.parse(buffer.toString("utf8"));
    } catch (error) {
      throw new Error(`host trust config is invalid JSON: ${error instanceof Error ? error.message : String(error)}`);
    }
    if (!isRecord(value)) throw new Error("host trust config root must be an object");
    const unknown = Object.keys(value).filter((field) => !ALLOWED_CONFIG_FIELDS.has(field));
    if (unknown.length) throw new Error(`host trust config contains unknown fields: ${unknown.join(", ")}`);
    if (value.schemaVersion !== "8.0") throw new Error("host trust config schemaVersion must be 8.0");
    return { absolute, value };
  } finally {
    await handle.close();
  }
}

export async function loadProductionHostTrustContext(evidenceRoot, acceptedPurposes, options = {}) {
  if (!Array.isArray(acceptedPurposes) || acceptedPurposes.length === 0
    || acceptedPurposes.some((purpose) => !["target", "benchmark", "supreme-target"].includes(purpose))) {
    throw new Error("production accepted trust purposes must be target and/or benchmark");
  }
  const environment = options.environment ?? process.env;
  const configPath = environment[HOST_TRUST_CONFIG_ENV];
  if (typeof configPath !== "string" || configPath.length === 0) {
    throw new Error(`BLOCKED/UNVERIFIED: host must inject ${HOST_TRUST_CONFIG_ENV}; bundle and package defaults are forbidden`);
  }
  const rootAbsolute = path.resolve(evidenceRoot);
  const rootMetadata = await lstat(rootAbsolute);
  if (!rootMetadata.isDirectory() || rootMetadata.isSymbolicLink()) throw new Error("evidenceRoot must be a real non-symlink directory");
  const rootRealPath = await realpath(rootAbsolute);
  const config = await readOwnedConfig(configPath);
  if (isWithin(rootRealPath, config.absolute)) {
    throw new Error("BLOCKED/UNVERIFIED: host trust config must be outside the evidence bundle root");
  }
  if (config.value.purpose === "synthetic-test") {
    throw new Error("BLOCKED/UNVERIFIED: synthetic trust is unit-test-only and forbidden in production MCP/CLI verification");
  }
  if (!acceptedPurposes.includes(config.value.purpose)) {
    throw new Error(`BLOCKED/UNVERIFIED: host trust purpose ${config.value.purpose} is invalid for this verifier`);
  }
  const context = createHostTrustContext({
    expectedPolicySha256: config.value.expectedPolicySha256,
    expectedSigners: config.value.expectedSigners,
    purpose: config.value.purpose,
    currentTimeMs: options.currentTimeMs ?? Date.now(),
    expectedTarget: config.value.expectedTarget,
    expectedBenchmark: config.value.expectedBenchmark,
    expectedCreativeScope: config.value.expectedCreativeScope,
  });
  return assertHostTrustContext(context, acceptedPurposes);
}
