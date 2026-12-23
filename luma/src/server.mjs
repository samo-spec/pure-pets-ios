#!/usr/bin/env node
import { pathToFileURL } from "node:url";

import { serveJsonRpc } from "./mcp/json-rpc.mjs";
import { createToolRegistry } from "./mcp/tool-registry.mjs";

export { TOOL_DEFINITIONS, createToolRegistry } from "./mcp/tool-registry.mjs";

export async function main(options = {}) {
  const registry = options.registry ?? createToolRegistry();
  await serveJsonRpc({
    input: options.input ?? process.stdin,
    output: options.output ?? process.stdout,
    errorOutput: options.errorOutput ?? process.stderr,
    registry,
  });
}

const invokedDirectly = process.argv[1]
  && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invokedDirectly) {
  main().catch((error) => {
    process.stderr.write(`${error instanceof Error ? error.stack : String(error)}\n`);
    process.exitCode = 1;
  });
}
