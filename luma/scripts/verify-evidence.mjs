#!/usr/bin/env node
import { lstat } from "node:fs/promises";
import path from "node:path";

import { pathExists } from "./lib/release-utils.mjs";
import { HOST_TRUST_CONFIG_ENV } from "../src/mcp/host-trust.mjs";
import { withMcpClient } from "./lib/mcp-client.mjs";

// Target evidence is produced per run and lives outside the package, so there is
// no default path that can exist in a clean checkout. Requiring --bundle makes
// that explicit instead of failing on an unreachable default.
function bundlePathFromArgs(argv) {
  if (argv.length === 0) {
    throw new Error([
      "Target-bound evidence is BLOCKED/UNVERIFIED: no bundle was supplied.",
      "Usage: npm run evidence -- --bundle <absolute-path-to-evidence-bundle.json>",
      `Production verification also requires the host to inject ${HOST_TRUST_CONFIG_ENV}.`,
    ].join(" "));
  }
  const index = argv.indexOf("--bundle");
  if (index !== 0 || !argv[1] || argv.length !== 2) throw new Error("Only --bundle <path> is supported");
  return path.resolve(argv[index + 1]);
}

const bundlePath = bundlePathFromArgs(process.argv.slice(2));
if (!(await pathExists(bundlePath))) {
  throw new Error(`Target-bound evidence is BLOCKED/UNVERIFIED: bundle not found at ${bundlePath}`);
}
const metadata = await lstat(bundlePath);
if (!metadata.isFile() || metadata.isSymbolicLink()) throw new Error("Evidence bundle must be a regular, non-symlink JSON file");
const evidenceRoot = path.dirname(bundlePath);
const relativeBundlePath = path.basename(bundlePath);

const { value, stderr } = await withMcpClient(async ({ request }) => {
  const response = await request("tools/call", {
    name: "verify_evidence_bundle",
    arguments: { evidenceRoot, bundlePath: relativeBundlePath },
  });
  const structured = response.result?.structuredContent || {};
  const valid = response.result?.isError !== true && (structured.valid === true || structured.pass === true || structured.certified === true);
  return { pass: valid, result: structured };
});
const result = {
  ...value,
  scope: "Current target-bound evidence only; package architecture status cannot satisfy this gate",
  bundle: bundlePath,
  stderr,
};
process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
if (!result.pass) process.exitCode = 1;
