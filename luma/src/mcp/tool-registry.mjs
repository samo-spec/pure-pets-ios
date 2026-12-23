import { planOrchestration, verifyOrchestrationCheckpoint } from "../core/luma-orchestration.mjs";
import { planProjectExecution, verifyExecutionReceipt } from "../core/execution-intelligence.mjs";
import { sha256Canonical } from "../evidence/primitives.mjs";
import {planSpecialists,reviewSpecialists} from "../core/omega-specialists.mjs";
import {planLumaMission,verifyLumaPortfolio} from '../core/luma.mjs';
import { verifySupremeCycle } from "../core/supreme-cycle.mjs";
import path from "node:path";
import { planSupreme, assessSupreme, verifySupremeArtifacts } from "../core/supreme-intelligence.mjs";

import { auditAppleUISource } from "../analyzers/apple-ui-source.mjs";
import { auditAndroidComposeSource } from "../analyzers/android-compose-source.mjs";
import { analyzePerceptualSaliency } from "../analyzers/saliency.mjs";
import { calibrateOpticalTypography } from "../analyzers/typography.mjs";
import { reviewLivingArtDirection } from "../core/art-studio.mjs";
import { validateBehaviorLedger } from "../core/behavior-ledger.mjs";
import { validateAndroidUXContract } from "../core/android-ux-contract.mjs";
import { prepareBlindArena, evaluateBlindArena } from "../core/blind-arena.mjs";
import { validateBrandBrief } from "../core/brand-brief.mjs";
import { compareCategoryCore } from "../core/category-architecture.mjs";
import { harmonizePerceptualChroma } from "../core/chroma-harmonizer.mjs";
import { verifyCreativeDirectionBundle } from "../core/creative-bundle.mjs";
import { verifyCreativeDirection } from "../core/creative-direction.mjs";
import { verifyCryptoCrucible } from "../core/crypto-crucible.mjs";
import { planPurposefulDelight } from "../core/delight-intelligence.mjs";
import { analyzeExperiencePath } from "../core/experience-lab.mjs";
import { IDENTITY, validateLumaIdentity } from "../core/identity.mjs";
import { evaluateInventionPortfolio, synthesizeInvention, planInventionImplementation } from "../core/invention-engine.mjs";
import { planInventionStrategy, prepareInventionRound } from "../core/invention-strategy.mjs";
import { validateMotionContract } from "../core/motion-contract.mjs";
import { validateNativeUXContract } from "../core/native-ux-contract.mjs";
import { analyzeParadigmGenome } from "../core/paradigm-genome.mjs";
import { evaluateRenderedInvention } from "../core/rendered-invention.mjs";
import { verifySourceEvidenceBundle } from "../core/source-evidence.mjs";
import { simulateSpringPhysics } from "../core/spring-physics.mjs";
import { verifyStudioDelivery } from "../core/studio-delivery.mjs";
import { validateStudioMaterial } from "../core/studio-materials.mjs";
import { analyzeSemanticTopology } from "../core/topology-graph.mjs";
import { stressDynamicTypeReflow } from "../core/type-stress.mjs";
import { planVisualValidation } from "../core/validation-plan.mjs";
import { verifyVisualReviewBundle } from "../core/visual-review.mjs";
import {
  assertSafeRelativePath,
  errorMessage,
  isRecord,
} from "../evidence/primitives.mjs";
import { loadProductionHostTrustContext } from "./host-trust.mjs";

const ROOT_PATH_SCHEMA = { type: "string", minLength: 1, maxLength: 8192 };
const RELATIVE_PATH_SCHEMA = { type: "string", minLength: 1, maxLength: 1024 };
const GENERIC_OBJECT_SCHEMA = { type: "object" };
const NULLABLE_GENERIC_OBJECT_SCHEMA = { anyOf: [GENERIC_OBJECT_SCHEMA, { type: "null" }] };

function objectSchema(properties, required = []) {
  return { type: "object", additionalProperties: false, properties, required };
}

function evidenceSchema(extraProperties = {}, extraRequired = []) {
  return objectSchema({ evidenceRoot: ROOT_PATH_SCHEMA, bundlePath: RELATIVE_PATH_SCHEMA, ...extraProperties }, ["evidenceRoot", "bundlePath", ...extraRequired]);
}

function resultSchema() {
  return objectSchema({ evidenceRoot: ROOT_PATH_SCHEMA, resultPath: RELATIVE_PATH_SCHEMA }, ["evidenceRoot"]);
}

export const TOOL_DEFINITIONS = Object.freeze([
  {name:"luma_orchestration_plan",description:"Plan task-adaptive model phases, real candidate prototypes and independent agent lanes without claiming execution.",inputSchema:objectSchema({request:GENERIC_OBJECT_SCHEMA,host:GENERIC_OBJECT_SCHEMA},["request","host"])},
  {name:"luma_orchestration_checkpoint",description:"Verify ordered, byte-bound handoff records; indicate a required manual model switch. Never certify model identity or target.",inputSchema:objectSchema({checkpoint:GENERIC_OBJECT_SCHEMA},["checkpoint"])},
  {name:"luma_implementation_gate",description:"Require the LUMA phase checkpoint and inherited native invention gate for the same material mission. Advisory, never editing authorization.",inputSchema:objectSchema({checkpoint:GENERIC_OBJECT_SCHEMA,portfolio:GENERIC_OBJECT_SCHEMA,synthesis:GENERIC_OBJECT_SCHEMA},["checkpoint","portfolio","synthesis"])},
  {name:"luma_execution_plan",description:"Inspect a target repository, route LUMA/FIRECORE ownership, resolve its real toolchain and return exact non-shell build/test argv. Read-only; never executes, installs or deploys.",inputSchema:objectSchema({request:GENERIC_OBJECT_SCHEMA},["request"])},
  {name:"luma_execution_receipt",description:"Verify command receipts against the execution plan, exact argv/cwd, exit codes, timestamps, redacted hashed logs and unchanged manifests. Never certifies production.",inputSchema:objectSchema({receipt:GENERIC_OBJECT_SCHEMA},["receipt"])},
  {name:"luma_specialist_plan",description:"Plan nine individually testable Omega specialist contracts.",inputSchema:objectSchema({request:GENERIC_OBJECT_SCHEMA},["request"])},
  {name:"luma_specialist_review",description:"Verify nine distinct specialist evidence records; advisory only.",inputSchema:objectSchema({request:GENERIC_OBJECT_SCHEMA,records:{type:"array"},evidenceRoot:ROOT_PATH_SCHEMA},["request","records","evidenceRoot"])},
  {name:"luma_plan",description:"Required LUMA mission entrypoint: explicit platform and adaptive profile.",inputSchema:objectSchema({request:GENERIC_OBJECT_SCHEMA},["request"])},
  {name:"luma_review",description:"Required LUMA structured mechanism and evidence gate; advisory only.",inputSchema:objectSchema({portfolio:GENERIC_OBJECT_SCHEMA,evidenceRoot:ROOT_PATH_SCHEMA},["portfolio","evidenceRoot"])},
  {name:"plan_supreme_intelligence",description:"Plan bounded MAX exploration without claiming independent model execution.",inputSchema:objectSchema({request:GENERIC_OBJECT_SCHEMA},["request"])},
  {name:"assess_supreme_intelligence",description:"Reject incomplete MAX portfolios; advisory only, never certification.",inputSchema:objectSchema({packet:GENERIC_OBJECT_SCHEMA,evidenceRoot:ROOT_PATH_SCHEMA,cyclePath:RELATIVE_PATH_SCHEMA},["packet"])},
  {
    name: "analyze_experience_path",
    description: "V10 Experience Physics Lab: inspect user-task step graph, action discoverability, recovery and accessibility; summarize supplied trials without treating declarations as independently verified UX evidence.",
    inputSchema: objectSchema({ journey: GENERIC_OBJECT_SCHEMA }, ["journey"]),
  },
  {
    name: "analyze_paradigm_genome",
    description: "V10 Paradigm Genome: compare the eight structural design signatures and causal mechanisms of proposed concepts, detect style-only duplicates and report unverified market originality.",
    inputSchema: objectSchema({ genome: GENERIC_OBJECT_SCHEMA }, ["genome"]),
  },
  {
    name: "analyze_perceptual_saliency",
    description: "V10 Perceptual Saliency Lab: three-scale center-surround intensity/edge/color-opponency pixel heuristic for relative region contrast. Not a full Itti-Koch model, eye tracking, gaze, or human-attention proof.",
    inputSchema: objectSchema({
      evidenceRoot: ROOT_PATH_SCHEMA,
      imagePath: RELATIVE_PATH_SCHEMA,
      targetRegion: GENERIC_OBJECT_SCHEMA,
    }),
  },
  {
    name: "analyze_semantic_topology",
    description: "V10 Semantic Topology: evaluates cluster/Jaccard heuristics with Arabic normalization; unfamiliar descriptions return uncertain rather than verified novelty.",
    inputSchema: objectSchema({
      domain: { type: "string", minLength: 1, maxLength: 512 },
      concepts: { type: "array", minItems: 2, maxItems: 12 },
    }, ["domain", "concepts"]),
  },
  {
    name: "audit_android_compose_source",
    description: "V10 Android Kotlin/Compose static source hints: localization, font-family mapping, RTL, legacy navigation ownership, font units, and motion. Never runtime certification.",
    inputSchema: objectSchema({
      source: { type: "string", maxLength: 1_000_000 },
      expectedFont: { type: "string", minLength: 1, maxLength: 100 },
    }, ["source"]),
  },
  {
    name: "audit_apple_ui_source",
    description: "Read-only Apple source audit with bounded lexical hints and optional host Swift compiler parse-only syntax validation. Parsing is not typechecking, linking, build, or runtime proof.",
    inputSchema: objectSchema({
      source: { type: "string", maxLength: 1_000_000 },
      language: { type: "string", enum: ["auto", "swiftui", "uikit-swift", "objective-c"] },
      syntaxCheck: { type: "boolean" },
    }, ["source"]),
  },
  {
    name: "calibrate_optical_typography",
    description: "V10 Optical Typography: checks declared Arabic-Latin font metrics and tashkeel heuristics; no universal scale or device-verified optical calibration.",
    inputSchema: objectSchema({
      latinFont: { type: "string" },
      arabicFont: { type: "string" },
      nominalPointSize: { type: "number", minimum: 6, maximum: 120 },
      lineHeightMultiplier: { type: "number" },
      hasTashkeel: { type: "boolean" },
      mixedStringSample: { type: "string" },
    }, ["nominalPointSize"]),
  },
  {
    name: "compare_category_core",
    description: "Read-only comparison against the fixed LUMA ten-dimension, fifty-criterion architecture contract. Architecture alignment never certifies a target.",
    inputSchema: objectSchema({ candidate: GENERIC_OBJECT_SCHEMA }),
  },
  {
    name: "evaluate_blind_arena",
    description: "V8/V10 Blind Arena: aggregate bounded between-subjects or counterbalanced paired-crossover task trials and blinded reviewer claims; refuse unbalanced samples and fabricated creative certification.",
    inputSchema: objectSchema({ arena: GENERIC_OBJECT_SCHEMA }, ["arena"]),
  },
  {
    name: "evaluate_invention_portfolio",
    description: "Read-only adaptive concept assessment: structural divergence, conventional-pattern hints, independent qualitative product judgment, feasibility, and diminishing-value convergence.",
    inputSchema: objectSchema({ portfolio: GENERIC_OBJECT_SCHEMA }, ["portfolio"]),
  },
  {
    name: "evaluate_rendered_invention",
    description: "Read-only join of actual verified PNG bundles and file-bound invention portfolios to model/human visual critique. Returns an inspection packet or checks a review.",
    inputSchema: objectSchema({
      evidenceRoot: ROOT_PATH_SCHEMA,
      bundlePath: RELATIVE_PATH_SCHEMA,
      portfolioPath: RELATIVE_PATH_SCHEMA,
      reviewPath: RELATIVE_PATH_SCHEMA,
    }, ["evidenceRoot", "bundlePath", "portfolioPath"]),
  },
  {
    name: "harmonize_perceptual_chroma",
    description: "V10 Perceptual Chroma: converts palette tokens to Oklab coordinates, evaluates WCAG AAA contrast, and reports heuristic primary/destructive hue separation; not real perceptual harmony certification.",
    inputSchema: objectSchema({
      palette: GENERIC_OBJECT_SCHEMA,
      roleBindings: GENERIC_OBJECT_SCHEMA,
      mode: { type: "string", enum: ["light", "dark", "adaptive"] },
    }, ["palette"]),
  },
  {
    name: "invalidate_stale_evidence",
    description: "Read-only computation of evidence invalidation caused by changed artifacts. It reports stale dependencies and never deletes or rewrites evidence or product source.",
    inputSchema: objectSchema({
      nodes: {
        type: "array",
        minItems: 1,
        maxItems: 4096,
        items: objectSchema({
          id: { type: "string", minLength: 1, maxLength: 256 },
          kind: { type: "string", minLength: 1, maxLength: 256 },
          sha256: { type: "string", pattern: "^[a-f0-9]{64}$" },
          dependencies: { type: "array", maxItems: 4096, items: GENERIC_OBJECT_SCHEMA },
        }, ["id", "kind", "sha256", "dependencies"]),
      },
      currentHashes: { type: "object" },
      changedKinds: {
        type: "array",
        maxItems: 5,
        uniqueItems: true,
        items: { type: "string", enum: ["source", "configuration", "motion", "localization", "identity"] },
      },
    }, ["nodes", "currentHashes"]),
  },
  {
    name: "plan_invention_implementation",
    description: "Read-only LUMA-gated design-to-code plan from a converged portfolio and coherent synthesis, with real native integration seams, fallbacks, UX/motion obligations, and validation limits.",
    inputSchema: objectSchema({ portfolio: GENERIC_OBJECT_SCHEMA, synthesis: GENERIC_OBJECT_SCHEMA, evidenceRoot: ROOT_PATH_SCHEMA }, ["portfolio", "synthesis"]),
  },
  {
    name: "plan_invention_strategy",
    description: "Read-only V10 task-aware invention strategy with bounded adaptive exploration, counterfactual/cross-domain operators, and explicit host capability gaps.",
    inputSchema: objectSchema({ request: GENERIC_OBJECT_SCHEMA }, ["request"]),
  },
  {
    name: "plan_purposeful_delight",
    description: "V10 Purposeful Delight: test the causal value, accessible equivalents, interruption and repeat-use cost of a proposed motion interaction. Advisory only.",
    inputSchema: objectSchema({ interaction: GENERIC_OBJECT_SCHEMA }, ["interaction"]),
  },
  {
    name: "plan_visual_validation",
    description: "Read-only capability-aware visual-validation planner. It chooses a truthful render path and reports missing prerequisites without assuming they exist.",
    inputSchema: objectSchema({ request: GENERIC_OBJECT_SCHEMA }, ["request"]),
  },
  {
    name: "prepare_blind_arena",
    description: "V10 Blind Arena: deterministic anonymous experiment packet and separately marked owner-only assignment mapping; cannot prove real reviewer blinding.",
    inputSchema: objectSchema({ brief: GENERIC_OBJECT_SCHEMA }, ["brief"]),
  },
  {
    name: "prepare_invention_round",
    description: "Read-only preparation of a product-specific reasoning packet for the current host model. Returns invention questions and structured response contracts.",
    inputSchema: objectSchema({
      request: GENERIC_OBJECT_SCHEMA,
      round: { type: "integer", minimum: 1, maximum: 5 },
      priorDiscoveries: { type: "array", maxItems: 64, items: { type: "string", maxLength: 4096 } },
    }, ["request"]),
  },
  {
    name: "review_living_art_direction",
    description: "V10 Living Studio: audit design-to-code mapping and declared state, locale, theme and capture coverage without claiming image or source bytes were opened.",
    inputSchema: objectSchema({ trace: GENERIC_OBJECT_SCHEMA }, ["trace"]),
  },
  {
    name: "simulate_spring_physics",
    description: "V10 Analytical Spring Physics: solves exact 2nd-order differential equations for Apple SwiftUI/UIKit springs; computes natural frequency, damping ratio, settling time, and overshoot.",
    inputSchema: objectSchema({ spring: GENERIC_OBJECT_SCHEMA }, ["spring"]),
  },
  {
    name: "stress_dynamic_type_reflow",
    description: "V10 Dynamic Type Stress: simulates container reflow across all 12 Dynamic Type scales (Large through AX5), reporting modeled reflow and 44x44pt touch targets without claiming rendered accessibility compliance.",
    inputSchema: objectSchema({ container: GENERIC_OBJECT_SCHEMA }, ["container"]),
  },
  {
    name: "synthesize_invention",
    description: "Read-only synthesis of selected, independently eligible design mechanisms. Rejects incompatible mechanisms, duplicate contributions, and competing state/navigation owners.",
    inputSchema: objectSchema({ portfolio: GENERIC_OBJECT_SCHEMA, synthesis: GENERIC_OBJECT_SCHEMA }, ["portfolio", "synthesis"]),
  },
  {
    name: "validate_behavior_ledger",
    description: "Read-only structural validation of a source-bound LUMA behavior ledger. It never edits product or evidence files and never substitutes for native proof.",
    inputSchema: objectSchema({ ledger: GENERIC_OBJECT_SCHEMA }, ["ledger"]),
  },
  {
    name: "validate_brand_brief",
    description: "Read-only validation of source-bound semantic color roles and approved logo use. The Pure Pets profile requires Arabic-first localization and verified PP design tokens.",
    inputSchema: objectSchema({ brandBrief: GENERIC_OBJECT_SCHEMA }, ["brandBrief"]),
  },
  {
    name: "validate_motion_contract",
    description: "Read-only mode-aware validation of the V10 motion/delete/reduce decision, causal phases, ownership, interruption, lifecycle, Reduce Motion, and native mechanics.",
    inputSchema: objectSchema({
      contract: NULLABLE_GENERIC_OBJECT_SCHEMA,
      mode: { type: "string", enum: ["implement", "redesign", "refactor", "review", "animate", "audit", "spec"] },
      required: { type: "boolean" },
      canonicalSourceEvidence: { type: "array", minItems: 1, maxItems: 256, items: GENERIC_OBJECT_SCHEMA },
      motionLanguage: NULLABLE_GENERIC_OBJECT_SCHEMA,
    }, ["contract"]),
  },
  {
    name: "validate_android_ux_contract",
    description: "V10 separate eleven-domain structural Android/Compose task UX contract. Fail-closed source, font, lifecycle and accessibility planning; not runtime certification.",
    inputSchema: objectSchema({ contract: GENERIC_OBJECT_SCHEMA }, ["contract"]),
  },
  {
    name: "validate_native_ux_contract",
    description: "Read-only structural validation of the evidence-bound native MAX UI contract across task, navigation, ownership, focus, input, adaptation, accessibility, and RTL.",
    inputSchema: objectSchema({ contract: GENERIC_OBJECT_SCHEMA }, ["contract"]),
  },
  {
    name: "validate_studio_material",
    description: "V10 Native Studio Material: validates GPU-accelerated tactile materials, Metal shader bindings, and graceful UIKit/SwiftUI fallbacks.",
    inputSchema: objectSchema({ material: GENERIC_OBJECT_SCHEMA }, ["material"]),
  },
  {
    name: "verify_benchmark_bundle",
    description: "Read-only benchmark verification using a host-owned benchmark binding and policy anchor outside the bundle; it cannot certify universal consistency.",
    inputSchema: evidenceSchema(),
  },
  {
    name: "verify_category_result",
    description: "Read-only fail-closed verification of a target category result using current bundle files and host-anchored target trust.",
    inputSchema: resultSchema(),
  },
  {
    name: "verify_creative_direction",
    description: "Read-only mode-aware structural validation of a V10 creative direction. It validates evidence references but never resolves files or certifies a target.",
    inputSchema: objectSchema({ delivery: GENERIC_OBJECT_SCHEMA }, ["delivery"]),
  },
  {
    name: "verify_creative_direction_bundle",
    description: "Read-only resolution of a V10 creative direction against current source bytes, host-anchored target identity, and required target visual-review evidence.",
    inputSchema: objectSchema({ evidenceRoot: ROOT_PATH_SCHEMA, directionPath: RELATIVE_PATH_SCHEMA }, ["evidenceRoot", "directionPath"]),
  },
  {
    name: "verify_crypto_crucible",
    description: "V10 Crypto Crucible: verifies cryptographic signatures over blinded multi-agent review statements using registered reviewer keys, preventing subjective reviewer spoofing.",
    inputSchema: objectSchema({ crucible: GENERIC_OBJECT_SCHEMA }, ["crucible"]),
  },
  {
    name: "verify_evidence_bundle",
    description: "Read-only verification of a filesystem evidence bundle using host-anchored target trust injected outside the bundle. Missing trust returns BLOCKED/UNVERIFIED.",
    inputSchema: evidenceSchema(),
  },
  {
    name: "verify_native_runtime_bundle",
    description: "Read-only verification of target-bound native build, runtime-state, recovery, accessibility, RTL, motion, animation, and performance evidence.",
    inputSchema: evidenceSchema(),
  },
  {
    name: "verify_luma_identity",
    description: "Read-only exact comparison of visible, package, CLI, runtime, evidence, skill, and MCP LUMA identities.",
    inputSchema: objectSchema({ candidate: GENERIC_OBJECT_SCHEMA }),
  },
  {
    name: "verify_source_evidence_bundle",
    description: "Read-only verification of V10 source-evidence file bytes, hashes, bounded excerpts, identity, and declared target binding.",
    inputSchema: evidenceSchema(),
  },
  {
    name: "verify_studio_delivery",
    description: "Read-only mode-aware structural verification of Creative, native UX, source-backed reachability/state matrix, ownership, and Studio handoff completeness.",
    inputSchema: objectSchema({ delivery: GENERIC_OBJECT_SCHEMA }, ["delivery"]),
  },
  {
    name: "verify_visual_review_bundle",
    description: "Read-only verification that a first-render review binds to real screenshots across baseline, responsive viewports, light and dark appearance, and RTL/LTR.",
    inputSchema: evidenceSchema(),
  },
].map((definition) => Object.freeze({
  ...definition,
  annotations: Object.freeze({
    readOnlyHint: true,
    destructiveHint: false,
    idempotentHint: true,
    openWorldHint: false,
  }),
})));

const TOOL_NAMES = new Set(TOOL_DEFINITIONS.map((tool) => tool.name));
if (TOOL_NAMES.size !== 51) throw new Error("LUMA MCP surface must contain exactly fifty-one uniquely named tools");

function exactObject(value, allowed, required, label) {
  if (!isRecord(value)) throw new Error(`${label} must be an object`);
  const unknown = Object.keys(value).filter((field) => !allowed.includes(field));
  if (unknown.length) throw new Error(`${label} contains unknown fields: ${unknown.join(", ")}`);
  const missing = required.filter((field) => !Object.hasOwn(value, field));
  if (missing.length) throw new Error(`${label} is missing required fields: ${missing.join(", ")}`);
  return value;
}

function evidenceArguments(value, options = {}) {
  const required = ["evidenceRoot", "bundlePath", ...(options.changedPaths ? ["changedPaths"] : [])];
  const allowed = [...required];
  const args = exactObject(value, allowed, required, "tool arguments");
  if (typeof args.evidenceRoot !== "string" || !path.isAbsolute(args.evidenceRoot) || args.evidenceRoot.length > 8192) {
    throw new Error("evidenceRoot must be an absolute bounded filesystem path");
  }
  assertSafeRelativePath(args.bundlePath, "bundlePath");
  if (options.changedPaths) {
    if (!Array.isArray(args.changedPaths) || args.changedPaths.length < 1 || args.changedPaths.length > 1024) {
      throw new Error("changedPaths must contain 1..1024 relative paths");
    }
    args.changedPaths.forEach((relative, index) => assertSafeRelativePath(relative, `changedPaths[${index}]`));
  }
  return args;
}

function creativeBundleArguments(value) {
  const args = exactObject(value, ["evidenceRoot", "directionPath"], ["evidenceRoot", "directionPath"], "tool arguments");
  if (typeof args.evidenceRoot !== "string" || !path.isAbsolute(args.evidenceRoot) || args.evidenceRoot.length > 8192) {
    throw new Error("evidenceRoot must be an absolute bounded filesystem path");
  }
  assertSafeRelativePath(args.directionPath, "directionPath");
  return args;
}

function blockedResult(error) {
  return {
    valid: false,
    certified: false,
    blocked: true,
    status: "BLOCKED/UNVERIFIED",
    readOnly: true,
    errors: [errorMessage(error)],
  };
}

async function defaultEvidenceApi() {
  const api = await import("../evidence/index.mjs");
  for (const name of [
    "verifyEvidenceBundle",
    "verifyCategoryResult",
    "verifyBenchmarkBundle",
    "verifyNativeRuntimeBundle",
    "invalidateStaleEvidence",
  ]) {
    if (typeof api[name] !== "function") throw new Error(`LUMA evidence integration export is missing: ${name}`);
  }
  return api;
}

export function createToolRegistry(options = {}) {
  const loadEvidenceApi = options.loadEvidenceApi ?? defaultEvidenceApi;
  const loadHostTrust = options.loadHostTrust ?? loadProductionHostTrustContext;

  async function trustedEvidenceCall(rawArguments, apiName, acceptedPurposes, callOptions = {}) {
    let args;
    try {
      args = evidenceArguments(rawArguments, callOptions);
      const hostContext = await loadHostTrust(args.evidenceRoot, acceptedPurposes);
      const api = await loadEvidenceApi();
      const input = {
        evidenceRoot: args.evidenceRoot,
        bundlePath: args.bundlePath,
        ...(callOptions.changedPaths ? { changedPaths: [...args.changedPaths] } : {}),
      };
      const result = await api[apiName](input, hostContext);
      if (!isRecord(result)) throw new Error(`${apiName} returned a non-object result`);
      return { ...result, readOnly: true };
    } catch (error) {
      return blockedResult(error);
    }
  }

  async function trustedResultCall(rawArguments) {
    try {
      const args = exactObject(rawArguments, ["evidenceRoot", "resultPath"], ["evidenceRoot"], "tool arguments");
      if (typeof args.evidenceRoot !== "string" || !path.isAbsolute(args.evidenceRoot) || args.evidenceRoot.length > 8192) {
        throw new Error("evidenceRoot must be an absolute bounded filesystem path");
      }
      if (args.resultPath !== undefined) assertSafeRelativePath(args.resultPath, "resultPath");
      const hostContext = await loadHostTrust(args.evidenceRoot, ["target"]);
      const api = await loadEvidenceApi();
      const result = await api.verifyCategoryResult({
        evidenceRoot: args.evidenceRoot,
        ...(args.resultPath ? { resultPath: args.resultPath } : {}),
      }, hostContext);
      if (!isRecord(result)) throw new Error("verifyCategoryResult returned a non-object result");
      return { ...result, readOnly: true };
    } catch (error) {
      return blockedResult(error);
    }
  }

  const handlers = new Map([
    ["luma_orchestration_plan",async raw=>{
      const a=exactObject(raw,["request","host"],["request","host"],"tool arguments");
      return planOrchestration(a.request,a.host);
    }],
    ["luma_orchestration_checkpoint",async raw=>{
      const a=exactObject(raw,["checkpoint"],["checkpoint"],"tool arguments");
      return verifyOrchestrationCheckpoint(a.checkpoint);
    }],
    ["luma_implementation_gate",async raw=>{
      const a=exactObject(raw,["checkpoint","portfolio","synthesis"],["checkpoint","portfolio","synthesis"],"tool arguments");
      const checkpoint=await verifyOrchestrationCheckpoint(a.checkpoint);
      const fail=(message)=>({...blockedResult(message),targetCertified:false,implementationAuthorized:false,checkpoint});
      if(!checkpoint.valid || !("readyForImplementationReview" in checkpoint) || !checkpoint.readyForImplementationReview || !("requestDigest" in checkpoint) || !("material" in checkpoint) || !("candidateIds" in checkpoint) || !("conceptDigests" in checkpoint)) return fail("LUMA pre-implementation phase prefix or confirmed model is incomplete");
      if(!isRecord(a.portfolio)||!isRecord(a.portfolio.request)||sha256Canonical(a.portfolio.request)!==checkpoint.requestDigest) return fail("Portfolio request does not match the verified LUMA mission");
      if(checkpoint.material && (!Array.isArray(a.portfolio.concepts)||JSON.stringify(a.portfolio.concepts.map(c=>c?.id).sort())!==JSON.stringify(checkpoint.candidateIds))) return fail("Portfolio candidates must match the prototype competition");
      if(checkpoint.material && a.portfolio.concepts.some(c=>!isRecord(c)||sha256Canonical(c)!==checkpoint.conceptDigests[c.id])) return fail("Portfolio concept bytes must match the verified concept artifacts");
      const inherited=await handlers.get("plan_invention_implementation")({portfolio:a.portfolio,synthesis:a.synthesis,evidenceRoot:a.checkpoint.evidenceRoot});
      const ready=inherited.valid===true && inherited.executionPolicy?.directImplementation===true;
      return {...inherited,valid:ready,...(ready?{}:{status:"BLOCKED/UNVERIFIED"}),readyForImplementationReview:ready,implementationAuthorized:false,targetCertified:false,checkpoint,readOnly:true};
    }],
    ["luma_execution_plan", async raw => {
      try {
        const args = exactObject(raw, ["request"], ["request"], "tool arguments");
        return { ...await planProjectExecution(args.request), readOnly: true };
      } catch (error) {
        return blockedResult(error);
      }
    }],
    ["luma_execution_receipt", async raw => {
      try {
        const args = exactObject(raw, ["receipt"], ["receipt"], "tool arguments");
        return { ...await verifyExecutionReceipt(args.receipt), readOnly: true };
      } catch (error) {
        return blockedResult(error);
      }
    }],
    ["luma_specialist_plan",async raw=>{const a=exactObject(raw,["request"],["request"],"tool arguments");return {...planSpecialists(a.request),readOnly:true};}],
    ["luma_specialist_review",async raw=>{const a=exactObject(raw,["request","records","evidenceRoot"],["request","records"],"tool arguments");return {...await reviewSpecialists(a.request,a.records,a.evidenceRoot),readOnly:true};}],
    ["luma_plan", async raw=>{const a=exactObject(raw,["request"],["request"],"tool arguments");return {...planLumaMission(a.request),readOnly:true};}],
    ["luma_review", async raw=>{const a=exactObject(raw,["portfolio","evidenceRoot"],["portfolio","evidenceRoot"],"tool arguments");if(typeof a.evidenceRoot!=="string"||!path.isAbsolute(a.evidenceRoot))return blockedResult("Evidence root must be absolute");return {...await verifyLumaPortfolio(a.portfolio,a.evidenceRoot),readOnly:true};}],
    ["plan_supreme_intelligence", async (raw) => {const a=exactObject(raw,["request"],["request"],"tool arguments");return {...planSupreme(a.request),readOnly:true};}],
    ["assess_supreme_intelligence", async (raw) => {const a=exactObject(raw,["packet","evidenceRoot","cyclePath"],["packet"],"tool arguments");
      if(a.evidenceRoot!==undefined && (typeof a.evidenceRoot!=="string"||!path.isAbsolute(a.evidenceRoot)||a.evidenceRoot.length>8192)) return blockedResult("Evidence root must be absolute");
      if(a.cyclePath!==undefined){
        try {assertSafeRelativePath(a.cyclePath);if(!a.evidenceRoot)throw new Error("Cycle needs an evidence root");const context=await loadHostTrust(a.evidenceRoot,["supreme-target"]);return {...await verifySupremeCycle({packet:a.packet,evidenceRoot:a.evidenceRoot,cyclePath:a.cyclePath},context),readOnly:true};}catch(error){return blockedResult(error);}
      }
      return {...(a.evidenceRoot===undefined?assessSupreme(a.packet):await verifySupremeArtifacts(a.packet,a.evidenceRoot)),readOnly:true};}],
    ["analyze_experience_path", async (raw) => {
      const args = exactObject(raw, ["journey"], ["journey"], "tool arguments");
      return { ...analyzeExperiencePath(args), readOnly: true };
    }],
    ["analyze_paradigm_genome", async (raw) => {
      const args = exactObject(raw, ["genome"], ["genome"], "tool arguments");
      return { ...analyzeParadigmGenome(args), readOnly: true };
    }],
    ["analyze_perceptual_saliency", async (raw) => {
      const args = exactObject(raw, ["evidenceRoot", "imagePath", "targetRegion"], [], "tool arguments");
      return { ...(await analyzePerceptualSaliency(args)), readOnly: true };
    }],
    ["analyze_semantic_topology", async (raw) => {
      const args = exactObject(raw, ["domain", "concepts"], ["domain", "concepts"], "tool arguments");
      return { ...analyzeSemanticTopology(args), readOnly: true };
    }],
    ["audit_android_compose_source", async (raw) => {
      const args = exactObject(raw, ["source", "expectedFont"], ["source"], "tool arguments");
      return { ...auditAndroidComposeSource(args.source, { expectedFont: args.expectedFont }), readOnly: true };
    }],
    ["audit_apple_ui_source", async (raw) => {
      const args = exactObject(raw, ["source", "language", "syntaxCheck"], ["source"], "tool arguments");
      return { ...auditAppleUISource(args.source, args.language ?? "auto", { syntaxCheck: args.syntaxCheck ?? false }), readOnly: true };
    }],
    ["calibrate_optical_typography", async (raw) => {
      const args = exactObject(raw, ["latinFont", "arabicFont", "nominalPointSize", "lineHeightMultiplier", "hasTashkeel", "mixedStringSample"], ["nominalPointSize"], "tool arguments");
      return { ...calibrateOpticalTypography(args), readOnly: true };
    }],
    ["compare_category_core", async (raw) => {
      const args = exactObject(raw, ["candidate"], [], "tool arguments");
      return { ...compareCategoryCore(args.candidate), readOnly: true };
    }],
    ["evaluate_blind_arena", async (raw) => {
      const args = exactObject(raw, ["arena"], ["arena"], "tool arguments");
      return { ...evaluateBlindArena(args), readOnly: true };
    }],
    ["evaluate_invention_portfolio", async (raw) => {
      const args = exactObject(raw, ["portfolio"], ["portfolio"], "tool arguments");
      return { ...evaluateInventionPortfolio(args.portfolio), readOnly: true };
    }],
    ["evaluate_rendered_invention", async (raw) => {
      const args = exactObject(raw, ["evidenceRoot", "bundlePath", "portfolioPath", "reviewPath"], ["evidenceRoot", "bundlePath", "portfolioPath"], "tool arguments");
      return { ...(await evaluateRenderedInvention(args)), readOnly: true };
    }],
    ["harmonize_perceptual_chroma", async (raw) => {
      const args = exactObject(raw, ["palette", "mode", "roleBindings"], ["palette"], "tool arguments");
      return { ...harmonizePerceptualChroma(args), readOnly: true };
    }],
    ["invalidate_stale_evidence", async (raw) => {
      try {
        const args = exactObject(raw, ["nodes", "currentHashes", "changedKinds"], ["nodes", "currentHashes"], "tool arguments");
        const api = await loadEvidenceApi();
        const result = await api.invalidateStaleEvidence(args);
        if (!isRecord(result)) throw new Error("invalidateStaleEvidence returned a non-object result");
        return { ...result, readOnly: true };
      } catch (error) {
        return blockedResult(error);
      }
    }],
    ["plan_invention_implementation", async (raw) => {
      const args = exactObject(raw, ["portfolio", "synthesis","evidenceRoot"], ["portfolio", "synthesis"], "tool arguments");
      const result=planInventionImplementation(args);
      if(result.valid && "executionPolicy" in result && ["redesign","invent"].includes(args.portfolio.request?.kind)){
        const fail=errors=>({...result,valid:false,status:"BLOCKED/UNVERIFIED",executionPolicy:{...result.executionPolicy,directImplementation:false},nextAction:"COMPLETE_LUMA_EVIDENCE_GATE",errors,readOnly:true});
        if(typeof args.evidenceRoot!=="string"||!path.isAbsolute(args.evidenceRoot)||args.evidenceRoot.length>8192)return fail(["LUMA requires an absolute evidence root for material implementation planning"]);
        const review=await verifyLumaPortfolio(args.portfolio,args.evidenceRoot);
        const direct=review.valid&&review.readyForImplementation===true&&result.creativeQuality?.readyForPrototype===true;
        if(!direct)return {...fail(review.errors),lumaReview:review};
        return {...result,executionPolicy:{...result.executionPolicy,directImplementation:true},lumaReview:review,nextAction:"IMPLEMENT_SELECTED_DIRECTION",readOnly:true};
      }
      return { ...result, readOnly: true };
    }],
    ["plan_invention_strategy", async (raw) => {
      const args = exactObject(raw, ["request"], ["request"], "tool arguments");
      return { ...planInventionStrategy(args.request), readOnly: true };
    }],
    ["plan_purposeful_delight", async (raw) => {
      const args = exactObject(raw, ["interaction"], ["interaction"], "tool arguments");
      return { ...planPurposefulDelight(args), readOnly: true };
    }],
    ["plan_visual_validation", async (raw) => {
      const args = exactObject(raw, ["request"], ["request"], "tool arguments");
      return { ...planVisualValidation(args), readOnly: true };
    }],
    ["prepare_blind_arena", async (raw) => {
      const args = exactObject(raw, ["brief"], ["brief"], "tool arguments");
      return { ...prepareBlindArena(args), readOnly: true };
    }],
    ["prepare_invention_round", async (raw) => {
      const args = exactObject(raw, ["request", "round", "priorDiscoveries"], ["request"], "tool arguments");
      return { ...prepareInventionRound(args), readOnly: true };
    }],
    ["review_living_art_direction", async (raw) => {
      const args = exactObject(raw, ["trace"], ["trace"], "tool arguments");
      return { ...reviewLivingArtDirection(args), readOnly: true };
    }],
    ["simulate_spring_physics", async (raw) => {
      const args = exactObject(raw, ["spring"], ["spring"], "tool arguments");
      return { ...simulateSpringPhysics(args), readOnly: true };
    }],
    ["stress_dynamic_type_reflow", async (raw) => {
      const args = exactObject(raw, ["container"], ["container"], "tool arguments");
      return { ...stressDynamicTypeReflow(args), readOnly: true };
    }],
    ["synthesize_invention", async (raw) => {
      const args = exactObject(raw, ["portfolio", "synthesis"], ["portfolio", "synthesis"], "tool arguments");
      return { ...synthesizeInvention(args), readOnly: true };
    }],
    ["validate_behavior_ledger", async (raw) => {
      const args = exactObject(raw, ["ledger"], ["ledger"], "tool arguments");
      return { ...validateBehaviorLedger(args.ledger), readOnly: true };
    }],
    ["validate_brand_brief", async (raw) => {
      const args = exactObject(raw, ["brandBrief"], ["brandBrief"], "tool arguments");
      return { ...validateBrandBrief(args.brandBrief), readOnly: true };
    }],
    ["validate_motion_contract", async (raw) => {
      const args = exactObject(raw, ["contract", "mode", "required", "canonicalSourceEvidence", "motionLanguage"], ["contract"], "tool arguments");
      return {
        ...validateMotionContract(args.contract, {
          ...(args.mode === undefined ? {} : { mode: args.mode }),
          ...(args.required === undefined ? {} : { required: args.required }),
          ...(args.canonicalSourceEvidence === undefined ? {} : { canonicalSourceEvidence: args.canonicalSourceEvidence }),
          ...(args.motionLanguage === undefined || args.motionLanguage === null ? {} : { motionLanguage: args.motionLanguage }),
        }),
        readOnly: true,
      };
    }],
    ["validate_android_ux_contract", async (raw) => {
      const args = exactObject(raw, ["contract"], ["contract"], "tool arguments");
      return { ...validateAndroidUXContract(args.contract), readOnly: true };
    }],
    ["validate_native_ux_contract", async (raw) => {
      const args = exactObject(raw, ["contract"], ["contract"], "tool arguments");
      return { ...validateNativeUXContract(args.contract), readOnly: true };
    }],
    ["validate_studio_material", async (raw) => {
      const args = exactObject(raw, ["material"], ["material"], "tool arguments");
      return { ...validateStudioMaterial(args), readOnly: true };
    }],
    ["verify_benchmark_bundle", async (raw) => trustedEvidenceCall(raw, "verifyBenchmarkBundle", ["benchmark"])],
    ["verify_category_result", async (raw) => trustedResultCall(raw)],
    ["verify_creative_direction", async (raw) => {
      const args = exactObject(raw, ["delivery"], ["delivery"], "tool arguments");
      return { ...verifyCreativeDirection(args.delivery), readOnly: true };
    }],
    ["verify_creative_direction_bundle", async (raw) => {
      try {
        const args = creativeBundleArguments(raw);
        const hostTrust = await loadHostTrust(args.evidenceRoot, ["target"]);
        return { ...(await verifyCreativeDirectionBundle({ ...args, hostTrust })), readOnly: true };
      } catch (error) {
        return blockedResult(error);
      }
    }],
    ["verify_crypto_crucible", async (raw) => {
      const args = exactObject(raw, ["crucible"], ["crucible"], "tool arguments");
      return { ...verifyCryptoCrucible(args), readOnly: true };
    }],
    ["verify_evidence_bundle", async (raw) => trustedEvidenceCall(raw, "verifyEvidenceBundle", ["target"])],
    ["verify_native_runtime_bundle", async (raw) => trustedEvidenceCall(raw, "verifyNativeRuntimeBundle", ["target"])],
    ["verify_luma_identity", async (raw) => {
      const args = exactObject(raw, ["candidate"], [], "tool arguments");
      return { ...validateLumaIdentity(args.candidate ?? { ...IDENTITY }), readOnly: true };
    }],
    ["verify_source_evidence_bundle", async (raw) => {
      try {
        const args = evidenceArguments(raw);
        return { ...(await verifySourceEvidenceBundle(args)), readOnly: true };
      } catch (error) {
        return blockedResult(error);
      }
    }],
    ["verify_studio_delivery", async (raw) => {
      const args = exactObject(raw, ["delivery"], ["delivery"], "tool arguments");
      return { ...verifyStudioDelivery(args.delivery), readOnly: true };
    }],
    ["verify_visual_review_bundle", async (raw) => {
      try {
        const args = evidenceArguments(raw);
        return { ...(await verifyVisualReviewBundle(args)), readOnly: true };
      } catch (error) {
        return blockedResult(error);
      }
    }],
  ]);

  return Object.freeze({
    definitions: TOOL_DEFINITIONS,
    async call(name, args = {}) {
      if (!TOOL_NAMES.has(name)) throw new Error(`Unknown LUMA MCP tool: ${name}`);
      return handlers.get(name)(args);
    },
  });
}
