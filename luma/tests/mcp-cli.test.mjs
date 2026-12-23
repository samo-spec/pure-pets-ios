import assert from "node:assert/strict";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { PassThrough } from "node:stream";
import test from "node:test";

import { runCli } from "../src/cli.mjs";
import { ANDROID_UX_DOMAINS } from "../src/core/android-ux-contract.mjs";
import { serveJsonRpc } from "../src/mcp/json-rpc.mjs";
import { TOOL_DEFINITIONS, createToolRegistry } from "../src/mcp/tool-registry.mjs";

const purePetsBrandBrief = {
  brandName: "Pure Pets",
  brandSystem: "pure-pets",
  tokenAuthority: "PurePets-DesignSystem.swift / PPDesignTokens / PPPaletteHex",
  logoAuthority: "Approved Pure Pets asset catalog",
  evidence: [{ id: "tokens", locator: "PPDesignTokens.swift", observation: "Semantic token authority" }],
  localeOrder: ["ar", "en"],
  colorRoles: [
    { role: "primaryAction", token: "ppPrimary", sourceEvidenceId: "tokens" },
    { role: "pressedAction", token: "ppPressedAction", sourceEvidenceId: "tokens" },
    { role: "premiumAccent", token: "ppPremiumAccent", sourceEvidenceId: "tokens" },
    { role: "background", token: "ppBackground", sourceEvidenceId: "tokens" },
    { role: "surface", token: "ppSurface", sourceEvidenceId: "tokens" },
    { role: "primaryText", token: "ppTextPrimary", sourceEvidenceId: "tokens" },
    { role: "secondaryText", token: "ppTextSecondary", sourceEvidenceId: "tokens" },
  ],
  logoUse: {
    assetSource: "Approved asset catalog",
    placementPurpose: "Existing navigation identity",
    clearSpace: "Use approved clear-space rule",
    sourceEvidenceId: "tokens",
    reconstructionForbidden: true,
    prohibited: ["tracing", "redrawing", "lookalikes"],
  },
};

test("registers exactly fifty-one standalone read-only LUMA tools", async () => {
  assert.equal(TOOL_DEFINITIONS.length, 51);
  assert.equal(new Set(TOOL_DEFINITIONS.map((entry) => entry.name)).size, 51);
  assert.ok(TOOL_DEFINITIONS.every((entry) => entry.annotations.readOnlyHint === true));
  const registry = createToolRegistry();
  const identity = await registry.call("verify_luma_identity", {});
  assert.equal(identity.valid, true);
  const category = await registry.call("compare_category_core", {});
  assert.equal(category.valid, true);
  assert.equal(category.targetCertified, false);
  const creative = await registry.call("verify_creative_direction", { delivery: {} });
  assert.equal(creative.valid, false);
  const visualPlan = await registry.call("plan_visual_validation", {
    request: {
      target: { platform: "web", hasBaseline: true, requiresArabicEnglish: true },
      capabilities: { browserCapture: true, browserDomInspection: true, responsiveViewportControl: true, localRenderer: true, imageInspection: true },
    },
  });
  assert.equal(visualPlan.status, "READY_FOR_RENDERED_VALIDATION");
  assert.equal(visualPlan.mode, "redesign");
  const brand = await registry.call("validate_brand_brief", { brandBrief: purePetsBrandBrief });
  assert.equal(brand.valid, true, brand.errors.join("\n"));
  const motion = await registry.call("validate_motion_contract", { contract: {} });
  assert.equal(motion.valid, false);
  const optionalMotion = await registry.call("validate_motion_contract", { contract: null, mode: "review" });
  assert.equal(optionalMotion.valid, true);
  assert.equal(optionalMotion.status, "NOT_REQUIRED");
  const requiredMotion = await registry.call("validate_motion_contract", { contract: null, mode: "animate" });
  assert.equal(requiredMotion.valid, false);
  assert.ok(requiredMotion.findingIds.includes("motion-contract-required"));
  const nativeUX = await registry.call("validate_native_ux_contract", { contract: {} });
  assert.equal(nativeUX.valid, false);
  const blocked = await registry.call("verify_evidence_bundle", { evidenceRoot: "/tmp", bundlePath: "bundle.json" });
  assert.equal(blocked.blocked, true);
  assert.equal(blocked.status, "BLOCKED/UNVERIFIED");
});

test("publishes a nullable motion contract schema for required and not-required mode queries", () => {
  const definition = TOOL_DEFINITIONS.find((entry) => entry.name === "validate_motion_contract");
  const contractSchema = definition.inputSchema.properties.contract;
  assert.ok(Array.isArray(contractSchema.anyOf));
  assert.ok(contractSchema.anyOf.some((entry) => entry.type === "object"));
  assert.ok(contractSchema.anyOf.some((entry) => entry.type === "null"));
  assert.ok(Object.hasOwn(definition.inputSchema.properties, "canonicalSourceEvidence"));
  assert.deepEqual(definition.inputSchema.required, ["contract"]);
});

test("category-result tool publishes and forwards resultPath instead of the bundle schema", async () => {
  const definition = TOOL_DEFINITIONS.find((entry) => entry.name === "verify_category_result");
  assert.deepEqual(definition.inputSchema.required, ["evidenceRoot"]);
  assert.ok(Object.hasOwn(definition.inputSchema.properties, "resultPath"));
  assert.equal(Object.hasOwn(definition.inputSchema.properties, "bundlePath"), false);

  let received;
  const registry = createToolRegistry({
    loadHostTrust: async () => ({ host: true }),
    loadEvidenceApi: async () => ({
      verifyCategoryResult: async (input) => {
        received = input;
        return { valid: true, certified: false };
      },
    }),
  });
  const result = await registry.call("verify_category_result", {
    evidenceRoot: "/tmp/swiftymax-nextgen-v8-result-test",
    resultPath: "custom-result.json",
  });
  assert.equal(result.valid, true);
  assert.deepEqual(received, {
    evidenceRoot: "/tmp/swiftymax-nextgen-v8-result-test",
    resultPath: "custom-result.json",
  });
});

test("JSON-RPC accepts optional tools/list and tools/call _meta metadata", async () => {
  const input = new PassThrough();
  const output = new PassThrough();
  let text = "";
  output.on("data", (chunk) => { text += chunk.toString(); });
  const serving = serveJsonRpc({ input, output, registry: createToolRegistry() });
  input.write(`${JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-06-18" } })}\n`);
  input.write(`${JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized", params: {} })}\n`);
  input.write(`${JSON.stringify({ jsonrpc: "2.0", id: 2, method: "tools/list", params: { cursor: null, _meta: { progressToken: "startup" } } })}\n`);
  input.write(`${JSON.stringify({ jsonrpc: "2.0", id: 3, method: "tools/list", params: { cursor: "codex-retry" } })}\n`);
  input.write(`${JSON.stringify({ jsonrpc: "2.0", id: 4, method: "tools/list", params: { cursor: 1 } })}\n`);
  input.write(`${JSON.stringify({ jsonrpc: "2.0", id: 5, method: "tools/call", params: { name: "verify_luma_identity", arguments: {}, _meta: { progressToken: "host-wrapper" } } })}\n`);
  input.end();
  await serving;
  const messages = text.trim().split("\n").map((line) => JSON.parse(line));
  assert.equal(messages.length, 5);
  assert.equal(messages[0].result.serverInfo.name, "luma-tools");
  assert.equal(messages[1].result.tools.length, 51);
  assert.equal(messages[2].result.tools.length, 51);
  assert.equal(messages[3].error.code, -32602);
  assert.equal(messages[4].result.structuredContent.valid, true);
});

test("CLI exposes NextGen identity, visual commands, and help without legacy dependencies", async () => {
  const identity = await runCli(["identity"]);
  assert.equal(identity.exitCode, 0);
  assert.match(identity.output, /luma/);
  const tools = await runCli(["tools"]);
  assert.equal(tools.exitCode, 0);
  assert.match(tools.output, /verify_visual_review_bundle/);
  assert.match(tools.output, /verify_creative_direction_bundle/);
  assert.match(tools.output, /validate_native_ux_contract/);
  assert.match(tools.output, /validate_motion_contract/);
  assert.match(tools.output, /verify_source_evidence_bundle/);
  const help = await runCli(["--help"]);
  assert.equal(help.exitCode, 0);
  assert.match(help.output, /LUMA_HOST_TRUST_CONFIG/);
  assert.match(help.output, /verify-creative-bundle/);
  assert.match(help.output, /validate-native-ux/);
  assert.match(help.output, /audit-android-compose/);
  assert.match(help.output, /validate-android-ux/);
});

test("CLI executes audit-android-compose and validate-android-ux commands", async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), "v10-cli-"));
  t.after(() => rm(root, { recursive: true, force: true }));

  const ktFile = path.join(root, "SafeScreen.kt");
  await writeFile(
    ktFile,
    'Text(text = stringResource(R.string.title), style = MaterialTheme.typography.titleLarge)\n',
  );
  const audit = await runCli(["audit-android-compose", ktFile, "Beiruti"]);
  assert.equal(audit.exitCode, 0);
  const auditJson = JSON.parse(audit.output);
  assert.equal(auditJson.platform, "android");
  assert.equal(auditJson.expectedFont, "Beiruti");
  assert.deepEqual(auditJson.findings, []);

  const contractFile = path.join(root, "contract.json");
  const contractData = {
    target: { platform: "android", screen: "Home", module: "consumer", navigation: "activity" },
    authority: {
      typography: "Type.kt",
      fontFamily: "Beiruti",
      tokens: "Color.kt",
      localization: "strings.xml",
      backend: "Infra",
    },
    domains: Object.fromEntries(
      ANDROID_UX_DOMAINS.map((id) => [
        id,
        {
          decision: `Source-bound ${id} strategy.`,
          owner: "Screen owner",
          verification: "unverified",
        },
      ]),
    ),
  };
  await writeFile(contractFile, JSON.stringify(contractData, null, 2));
  const validation = await runCli(["validate-android-ux", contractFile]);
  assert.equal(validation.exitCode, 0);
  const validationJson = JSON.parse(validation.output);
  assert.equal(validationJson.platform, "android");
  assert.equal(validationJson.valid, true);
  assert.equal(validationJson.structurallyComplete, true);
});

test("benchmark verification never claims universal consistency without a valid external contract", async () => {
  const registry = createToolRegistry();
  const result = await registry.call("verify_benchmark_bundle", { evidenceRoot: "/tmp", bundlePath: "benchmark.json" });
  assert.equal(result.valid, false);
  assert.equal(result.certified, false);
});

test("retains MCP negotiation fallback without accepting malformed protocol versions", async () => {
  for (const version of ["2029-01-01", "not-a-protocol"]) {
    const input = new PassThrough();
    const output = new PassThrough();
    let text = "";
    output.on("data", (chunk) => { text += chunk.toString(); });
    const serving = serveJsonRpc({ input, output, registry: createToolRegistry() });
    input.end(`${JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: version } })}\n`);
    await serving;
    const result = JSON.parse(text.trim());
    if (version === "2029-01-01") assert.equal(result.result.protocolVersion, "2025-06-18");
    else assert.equal(result.error.code, -32602);
  }
});
