import { spawn } from "node:child_process";
import path from "node:path";
import readline from "node:readline";

import { PACKAGE_ROOT } from "./release-utils.mjs";

export async function withMcpClient(run, rootPath = PACKAGE_ROOT) {
  const child = spawn(process.execPath, [path.join(rootPath, "dist", "server.mjs")], {
    cwd: rootPath,
    stdio: ["pipe", "pipe", "pipe"],
  });
  const pending = new Map();
  let stderr = "";
  let protocolError = null;
  function failAll(error) {
    protocolError ??= error;
    for (const [id, waiter] of pending) {
      pending.delete(id);
      waiter.reject(error);
    }
  }
  child.stderr.on("data", (chunk) => { stderr += chunk.toString(); });
  child.once("error", (error) => { failAll(error); });
  child.once("exit", (code, signal) => {
    if (pending.size > 0) failAll(new Error(`MCP server exited (code=${code}, signal=${signal}): ${stderr}`));
  });
  const lines = readline.createInterface({ input: child.stdout, crlfDelay: Infinity });
  lines.on("line", (line) => {
    let response;
    try {
      response = JSON.parse(line);
    } catch (error) {
      failAll(new Error(`MCP emitted non-JSON stdout: ${line}`, { cause: error }));
      return;
    }
    const waiter = pending.get(response.id);
    if (waiter) {
      pending.delete(response.id);
      waiter.resolve(response);
    }
  });

  let sequence = 0;
  function request(method, params = {}) {
    sequence += 1;
    const id = sequence;
    return new Promise((resolve, reject) => {
      const timeout = setTimeout(() => {
        pending.delete(id);
        reject(new Error(`MCP request timed out: ${method}`));
      }, 5000);
      pending.set(id, {
        resolve: (value) => {
          clearTimeout(timeout);
          if (value.error) reject(new Error(`MCP ${method} failed: ${JSON.stringify(value.error)}`));
          else resolve(value);
        },
        reject: (error) => {
          clearTimeout(timeout);
          reject(error);
        },
      });
      child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", id, method, params })}\n`);
    });
  }

  try {
    const initialize = await request("initialize", {
      protocolVersion: "2025-06-18",
      capabilities: {},
      clientInfo: { name: "swiftymax-nextgen-v10-release-check", version: "1.0.0" },
    });
    child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized", params: {} })}\n`);
    const value = await run({ request, initialize });
    if (protocolError) throw protocolError;
    return { value, stderr };
  } finally {
    child.stdin.end();
    await new Promise((resolve) => {
      const timeout = setTimeout(() => {
        child.kill("SIGTERM");
        resolve();
      }, 1000);
      child.once("close", () => {
        clearTimeout(timeout);
        resolve();
      });
    });
  }
}
