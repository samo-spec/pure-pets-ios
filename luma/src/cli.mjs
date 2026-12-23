#!/usr/bin/env node
import { lstat, readFile } from "node:fs/promises";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { createToolRegistry, TOOL_DEFINITIONS } from "./mcp/tool-registry.mjs";

const COMMANDS = Object.freeze({
  "specialist-plan": {tool:"luma_specialist_plan",kind:"json",key:"request"},
  "execution-plan": {tool:"luma_execution_plan",kind:"json",key:"request"},
  "execution-verify": {tool:"luma_execution_receipt",kind:"json",key:"receipt"},
  "specialist-review": {tool:"luma_specialist_review",kind:"json-spread"},
  plan: {tool:"luma_plan",kind:"json",key:"request"},
  review: {tool:"luma_review",kind:"json-spread"},
  "supreme-plan": {tool:"plan_supreme_intelligence",kind:"json",key:"request"},
  "supreme-assess": {tool:"assess_supreme_intelligence",kind:"json",key:"packet"},
  "supreme-verify": {tool:"assess_supreme_intelligence",kind:"json-spread"},
  "experience-lab": { tool: "analyze_experience_path", kind: "json", key: "journey" },
  "paradigm-genome": { tool: "analyze_paradigm_genome", kind: "json", key: "genome" },
  "arena-prepare": { tool: "prepare_blind_arena", kind: "json", key: "brief" },
  "arena-evaluate": { tool: "evaluate_blind_arena", kind: "json", key: "arena" },
  "studio-trace": { tool: "review_living_art_direction", kind: "json", key: "trace" },
  "delight-plan": { tool: "plan_purposeful_delight", kind: "json", key: "interaction" },
  "invention-strategy": { tool: "plan_invention_strategy", kind: "json", key: "request" },
  "invention-round": { tool: "prepare_invention_round", kind: "json-spread" },
  "invention-evaluate": { tool: "evaluate_invention_portfolio", kind: "json", key: "portfolio" },
  "invention-synthesize": { tool: "synthesize_invention", kind: "json-spread" },
  "invention-implement": { tool: "plan_invention_implementation", kind: "json-spread" },
  "invention-render": { tool: "evaluate_rendered_invention", kind: "json-spread" },
  "spring-physics": { tool: "simulate_spring_physics", kind: "json", key: "spring" },
  "saliency-lab": { tool: "analyze_perceptual_saliency", kind: "json-spread" },
  "chroma-harmonizer": { tool: "harmonize_perceptual_chroma", kind: "json-spread" },
  "semantic-topology": { tool: "analyze_semantic_topology", kind: "json-spread" },
  "crypto-crucible": { tool: "verify_crypto_crucible", kind: "json", key: "crucible" },
  "optical-typography": { tool: "calibrate_optical_typography", kind: "json-spread" },
  "type-stress": { tool: "stress_dynamic_type_reflow", kind: "json", key: "container" },
  "studio-material": { tool: "validate_studio_material", kind: "json", key: "material" },
  identity: { tool: "verify_luma_identity", kind: "none" },
  tools: { kind: "tools" },
  "compare-category": { tool: "compare_category_core", kind: "optional-json", key: "candidate" },
  "verify-creative": { tool: "verify_creative_direction", kind: "json", key: "delivery" },
  "verify-creative-bundle": { tool: "verify_creative_direction_bundle", kind: "creative-bundle" },
  "validate-motion": { tool: "validate_motion_contract", kind: "json-spread" },
  "validate-native-ux": { tool: "validate_native_ux_contract", kind: "json", key: "contract" },
  "validate-android-ux": { tool: "validate_android_ux_contract", kind: "json", key: "contract" },
  "validate-ledger": { tool: "validate_behavior_ledger", kind: "json", key: "ledger" },
  "verify-studio": { tool: "verify_studio_delivery", kind: "json", key: "delivery" },
  "audit-source": { tool: "audit_apple_ui_source", kind: "source" },
  "audit-android-compose": { tool: "audit_android_compose_source", kind: "android-source" },
  "verify-evidence": { tool: "verify_evidence_bundle", kind: "evidence" },
  "verify-result": { tool: "verify_category_result", kind: "result" },
  "verify-benchmark": { tool: "verify_benchmark_bundle", kind: "evidence" },
  "verify-runtime": { tool: "verify_native_runtime_bundle", kind: "evidence" },
  invalidate: { tool: "invalidate_stale_evidence", kind: "json-spread" },
  "plan-visual": { tool: "plan_visual_validation", kind: "json", key: "request" },
  "verify-visual": { tool: "verify_visual_review_bundle", kind: "evidence" },
  "verify-source": { tool: "verify_source_evidence_bundle", kind: "evidence" },
  "validate-brand": { tool: "validate_brand_brief", kind: "json", key: "brandBrief" },
});

async function readBoundedFile(filePath, maximumBytes) {
  const absolute = path.resolve(filePath);
  const metadata = await lstat(absolute);
  if (!metadata.isFile() || metadata.isSymbolicLink() || metadata.size > maximumBytes) {
    throw new Error(`Input must be a regular non-symlink file of at most ${maximumBytes} bytes`);
  }
  return readFile(absolute, "utf8");
}

async function jsonFile(filePath) {
  const value = JSON.parse(await readBoundedFile(filePath, 2 * 1024 * 1024));
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("JSON input must contain an object");
  return value;
}

function usage() {
  return [
    "luma <command>",
    "commands:",
    "  identity | tools",
    "  execution-plan <request.json> | execution-verify <receipt.json>",
    "  plan <request.json> | review <portfolio-and-evidence-root.json>",
    "  supreme-plan <request.json> | supreme-assess <packet.json> | supreme-verify <packet-and-paths.json>",
    "  spring-physics <spring.json> | saliency-lab <input.json>",
    "  chroma-harmonizer <palette.json> | semantic-topology <input.json>",
    "  crypto-crucible <crucible.json> | optical-typography <input.json>",
    "  type-stress <container.json> | studio-material <material.json>",
    "  experience-lab <journey.json> | paradigm-genome <genome.json>",
    "  arena-prepare <brief.json> | arena-evaluate <arena.json>",
    "  studio-trace <trace.json> | delight-plan <interaction.json>",
    "  invention-strategy <request.json> | invention-round <round-input.json>",
    "  invention-evaluate <portfolio.json>",
    "  invention-synthesize|invention-implement <portfolio-and-synthesis.json>",
    "  invention-render <render-paths.json>",
    "  compare-category [candidate.json]",
    "  verify-creative <delivery.json>",
    "  verify-creative-bundle <evidence-root> <relative-direction-path>",
    "  validate-motion <contract-and-options.json> | validate-native-ux <contract.json>",
    "  validate-android-ux <contract.json>",
    "  validate-ledger <ledger.json>",
    "  verify-studio <delivery.json>",
    "  audit-source <source-file> [auto|swiftui|uikit-swift|objective-c]",
    "  audit-android-compose <source-file> [expected-font]",
    "  verify-evidence|verify-benchmark|verify-runtime <evidence-root> <relative-bundle-path>",
    "  verify-result <evidence-root> [relative-result-path]",
    "  invalidate <graph.json>",
    "  plan-visual <request.json> | verify-visual|verify-source <evidence-root> <relative-bundle-path>",
    "  validate-brand <brand-brief.json>",
    "Production evidence commands require LUMA_HOST_TRUST_CONFIG.",
  ].join("\n");
}

export async function runCli(argv = process.argv.slice(2), options = {}) {
  const [commandName, ...args] = argv;
  const command = COMMANDS[commandName];
  if (!command || commandName === "help" || commandName === "--help") {
    return { exitCode: commandName && commandName !== "help" && commandName !== "--help" ? 2 : 0, output: usage() };
  }
  if (command.kind === "tools") {
    return { exitCode: 0, output: JSON.stringify(TOOL_DEFINITIONS, null, 2) };
  }
  let toolArguments = {};
  if (command.kind === "none") {
    if (args.length) throw new Error(`${commandName} accepts no arguments`);
  } else if (command.kind === "optional-json") {
    if (args.length > 1) throw new Error(`${commandName} accepts at most one JSON file`);
    if (args[0]) toolArguments[command.key] = await jsonFile(args[0]);
  } else if (command.kind === "json") {
    if (args.length !== 1) throw new Error(`${commandName} requires one JSON file`);
    toolArguments[command.key] = await jsonFile(args[0]);
  } else if (command.kind === "json-spread") {
    if (args.length !== 1) throw new Error(`${commandName} requires one JSON file`);
    toolArguments = await jsonFile(args[0]);
  } else if (command.kind === "source") {
    if (args.length < 1 || args.length > 2) throw new Error("audit-source requires a source file and optional language");
    toolArguments = { source: await readBoundedFile(args[0], 1_000_000), ...(args[1] ? { language: args[1] } : {}) };
  } else if (command.kind === "android-source") {
    if (args.length < 1 || args.length > 2) {
      throw new Error("audit-android-compose requires a source file and optional expectedFont");
    }
    toolArguments = {
      source: await readBoundedFile(args[0], 1_000_000),
      ...(args[1] ? { expectedFont: args[1] } : {}),
    };
  } else if (command.kind === "evidence") {
    if (args.length !== 2 || !path.isAbsolute(args[0])) throw new Error(`${commandName} requires an absolute evidence root and relative JSON path`);
    toolArguments = { evidenceRoot: args[0], bundlePath: args[1] };
  } else if (command.kind === "creative-bundle") {
    if (args.length !== 2 || !path.isAbsolute(args[0])) throw new Error(`${commandName} requires an absolute evidence root and relative direction path`);
    toolArguments = { evidenceRoot: args[0], directionPath: args[1] };
  } else if (command.kind === "result") {
    if (args.length < 1 || args.length > 2 || !path.isAbsolute(args[0])) {
      throw new Error("verify-result requires an absolute evidence root and an optional relative result path");
    }
    toolArguments = { evidenceRoot: args[0], ...(args[1] ? { resultPath: args[1] } : {}) };
  }
  const registry = options.registry ?? createToolRegistry();
  const result = await registry.call(command.tool, toolArguments);
  const passed = result.valid === true || result.pass === true || result.certified === true
    || (result.classification === "STATIC_HINT" && (!result.findings || result.findings.length === 0));
  return { exitCode: passed ? 0 : 1, output: JSON.stringify(result, null, 2) };
}

export async function main() {
  try {
    const result = await runCli();
    process.stdout.write(`${result.output}\n`);
    process.exitCode = result.exitCode;
  } catch (error) {
    process.stderr.write(`${error instanceof Error ? error.message : String(error)}\n${usage()}\n`);
    process.exitCode = 2;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
