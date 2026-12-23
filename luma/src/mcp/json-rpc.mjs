import { MCP_SERVER_IDENTITY, VERSION } from "../core/identity.mjs";
import { errorMessage, isRecord } from "../evidence/primitives.mjs";

const MAXIMUM_LINE_BYTES = 2 * 1024 * 1024;
const SUPPORTED_PROTOCOL_VERSIONS = new Set(["2025-06-18", "2024-11-05"]);
// Fallback used when a newer client negotiates a protocolVersion this build
// predates. We accept it and echo the highest version we do support so the
// client can degrade gracefully instead of failing closed.
const FALLBACK_PROTOCOL_VERSION = "2025-06-18";

function rpcError(code, message, data) {
  return { code, message, ...(data === undefined ? {} : { data }) };
}

function response(id, result) {
  return { jsonrpc: "2.0", id, result };
}

function errorResponse(id, error) {
  return { jsonrpc: "2.0", id, error };
}

function validId(value) {
  return typeof value === "string" || (typeof value === "number" && Number.isFinite(value)) || value === null;
}

function toolResult(value, isError = false) {
  return {
    content: [{ type: "text", text: JSON.stringify(value, null, 2) }],
    structuredContent: value,
    isError,
  };
}

async function* readBoundedLines(input) {
  let buffer = Buffer.alloc(0);
  for await (const rawChunk of input) {
    const chunk = Buffer.isBuffer(rawChunk) ? rawChunk : Buffer.from(rawChunk);
    buffer = Buffer.concat([buffer, chunk]);
    if (buffer.length > MAXIMUM_LINE_BYTES && buffer.indexOf(0x0a) < 0) {
      throw new Error(`JSON-RPC line exceeds ${MAXIMUM_LINE_BYTES} bytes`);
    }
    let newline;
    while ((newline = buffer.indexOf(0x0a)) >= 0) {
      const lineBuffer = buffer.subarray(0, newline);
      buffer = buffer.subarray(newline + 1);
      if (lineBuffer.length > MAXIMUM_LINE_BYTES) throw new Error(`JSON-RPC line exceeds ${MAXIMUM_LINE_BYTES} bytes`);
      const withoutCr = lineBuffer.at(-1) === 0x0d ? lineBuffer.subarray(0, -1) : lineBuffer;
      yield withoutCr.toString("utf8");
    }
  }
  if (buffer.length > 0) {
    if (buffer.length > MAXIMUM_LINE_BYTES) throw new Error(`JSON-RPC line exceeds ${MAXIMUM_LINE_BYTES} bytes`);
    yield buffer.toString("utf8");
  }
}

export async function serveJsonRpc({ input, output, errorOutput, registry }) {
  if (!input || !output || !registry) throw new Error("input, output, and registry are required");
  let initialized = false;
  let protocolVersion = null;

  const write = (value) => output.write(`${JSON.stringify(value)}\n`);

  async function dispatch(message) {
    const hasId = isRecord(message) && Object.hasOwn(message, "id");
    if (!isRecord(message) || message.jsonrpc !== "2.0" || typeof message.method !== "string" || (hasId && !validId(message.id))) {
      return errorResponse(message?.id ?? null, rpcError(-32600, "Invalid Request"));
    }
    const notification = !hasId;
    const params = message.params ?? {};
    if (!isRecord(params)) {
      return notification ? null : errorResponse(message.id, rpcError(-32602, "Invalid params"));
    }

    if (message.method === "initialize") {
      if (notification || initialized) return notification ? null : errorResponse(message.id, rpcError(-32600, "Initialize must be one request and may run only once"));
      const requestedVersion = typeof params.protocolVersion === "string" ? params.protocolVersion : "";
      if (!SUPPORTED_PROTOCOL_VERSIONS.has(requestedVersion)) {
        // Newer client dialect we haven't been taught about — accept it and
        // negotiate down to the latest version we support.
        if (!requestedVersion || !/^\d{4}-\d{2}-\d{2}$/.test(requestedVersion)) {
          return errorResponse(message.id, rpcError(-32602, "Invalid MCP protocolVersion"));
        }
      }
      initialized = true;
      protocolVersion = SUPPORTED_PROTOCOL_VERSIONS.has(requestedVersion)
        ? requestedVersion
        : FALLBACK_PROTOCOL_VERSION;
      return response(message.id, {
        protocolVersion,
        capabilities: { tools: { listChanged: false } },
        serverInfo: { name: MCP_SERVER_IDENTITY, version: VERSION },
        instructions: "Bounded read-only NextGen V8 verification tools. Product source and evidence files are never modified.",
      });
    }

    if (!initialized) return notification ? null : errorResponse(message.id, rpcError(-32002, "Server is not initialized"));
    if (message.method === "notifications/initialized") return null;
    if (message.method === "ping") return notification ? null : response(message.id, {});
    if (message.method === "tools/list") {
      const fields = Object.keys(params);
      const cursor = params.cursor;
      const metadata = params._meta;
      if (!fields.every((field) => field === "cursor" || field === "_meta")
        || (cursor !== undefined && cursor !== null && typeof cursor !== "string")
        || (metadata !== undefined && metadata !== null && !isRecord(metadata))) {
        return notification ? null : errorResponse(message.id, rpcError(-32602, "tools/list accepts an optional string cursor and object _meta"));
      }
      // This server has one immutable page. Accept optional pagination and
      // protocol metadata so they cannot prevent tool discovery.
      return notification ? null : response(message.id, { tools: registry.definitions });
    }
    if (message.method === "tools/call") {
      if (notification) return null;
      const fields = Object.keys(params);
      const metadata = params._meta;
      if (!fields.every((field) => ["name", "arguments", "_meta"].includes(field))
        || typeof params.name !== "string"
        || (params.arguments !== undefined && !isRecord(params.arguments))
        || (metadata !== undefined && metadata !== null && !isRecord(metadata))) {
        return response(message.id, toolResult({ valid: false, errors: ["tools/call requires a name and object arguments"] }, true));
      }
      try {
        const value = await registry.call(params.name, params.arguments ?? {});
        return response(message.id, toolResult(value, false));
      } catch (error) {
        return response(message.id, toolResult({ valid: false, errors: [errorMessage(error)] }, true));
      }
    }
    return notification ? null : errorResponse(message.id, rpcError(-32601, "Method not found"));
  }

  try {
    for await (const line of readBoundedLines(input)) {
      let message;
      try {
        message = JSON.parse(line);
      } catch {
        write(errorResponse(null, rpcError(-32700, "Parse error")));
        continue;
      }
      if (Array.isArray(message)) {
        write(errorResponse(null, rpcError(-32600, "Batch requests are not supported")));
        continue;
      }
      try {
        const outgoing = await dispatch(message);
        if (outgoing) write(outgoing);
      } catch (error) {
        if (errorOutput) errorOutput.write(`MCP dispatch error: ${errorMessage(error)}\n`);
        if (isRecord(message) && Object.hasOwn(message, "id")) {
          write(errorResponse(validId(message.id) ? message.id : null, rpcError(-32603, "Internal error")));
        }
      }
    }
  } catch (error) {
    if (errorOutput) errorOutput.write(`MCP transport error: ${errorMessage(error)}\n`);
    write(errorResponse(null, rpcError(-32600, "Invalid Request")));
  }
}
