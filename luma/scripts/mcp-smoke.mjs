#!/usr/bin/env node
import { withMcpClient } from "./lib/mcp-client.mjs";

import path from "node:path";
import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

import { PACKAGE_ROOT } from "./lib/release-utils.mjs";

// The live server surface is compared against the shared manifest, not a copy.
const { MCP_TOOL_NAMES } = await import(
  pathToFileURL(path.join(PACKAGE_ROOT, "src", "core", "manifest.mjs")).href
);
const expectedTools = [...MCP_TOOL_NAMES].sort();

const inventionInput = JSON.parse(await readFile(path.join(PACKAGE_ROOT, "fixtures/invention/implementation-input.json"), "utf8"));

const { value, stderr } = await withMcpClient(async ({ request, initialize }) => {
  const listed = await request("tools/list");
  const identity = await request("tools/call", {
    name: "verify_luma_identity",
    arguments: {},
    _meta: { progressToken: "nextgen-v10-smoke" },
  });
  const tools = (listed.result?.tools || []).map((tool) => tool.name).sort();
  const identityResult = identity.result?.structuredContent || {};
  const identityValid = identity.result?.isError !== true && (identityResult.valid === true || identityResult.pass === true);
  const inventionChecks = [];
  /** @type {Array<[string, any, string]>} */
  const inventionCases = [
    ["luma_orchestration_plan", {request:{...inventionInput.portfolio.request,platform:"ios",budgetMinutes:90},host:{independentAgents:false}}, "valid"],
    ["luma_orchestration_checkpoint", {checkpoint:{}}, "blocked"],
    ["luma_implementation_gate", {checkpoint:{},portfolio:{},synthesis:{}}, "blocked"],
    ["plan_supreme_intelligence", {request:{target:"Pet care schedule",mode:"redesign",risk:"high",budgetMinutes:90}}, "valid"],
    ["assess_supreme_intelligence", {packet:{}}, "blocked"],
    ["plan_invention_strategy", { request: inventionInput.portfolio.request }, "valid"],
    ["prepare_invention_round", { request: inventionInput.portfolio.request }, "valid"],
    ["evaluate_invention_portfolio", { portfolio: inventionInput.portfolio }, "readyForImplementation"],
    ["synthesize_invention", inventionInput, "valid"],
    ["luma_plan", {request:{...inventionInput.portfolio.request,platform:"ios",budgetMinutes:90}}, "valid"],
    ["plan_invention_implementation", inventionInput, "blocked"],
    ["evaluate_rendered_invention", { evidenceRoot: PACKAGE_ROOT, bundlePath: "fixtures/invention/missing-render.json",
      portfolioPath: "fixtures/invention/portfolio.json" }, "blocked"],
  ];
  for (const [name, argumentsValue, expected] of inventionCases) {
    const response = await request("tools/call", { name, arguments: argumentsValue });
    const body = response.result?.structuredContent;
    inventionChecks.push({ name, pass: expected === "blocked"
      ? body?.valid === false && body?.targetCertified === false && body?.status === "BLOCKED/UNVERIFIED"
      : body?.[expected] === true && body?.targetCertified === false });
  }
  const pass = initialize.result?.serverInfo?.name === "luma-tools"
    && JSON.stringify(tools) === JSON.stringify(expectedTools)
    && identityValid && inventionChecks.every((check) => check.pass);
  return {
    pass,
    server: initialize.result?.serverInfo || null,
    tools,
    identityValid,
    inventionChecks,
  };
});

const result = {
  ...value,
  scope: "Real stdio MCP initialize, exact LUMA tool discovery, identity with host-injected _meta, five working invention calls, and a fail-closed missing-render call",
  stderr,
};
process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
if (!result.pass) process.exitCode = 1;
