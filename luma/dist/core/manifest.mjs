import { INTERNAL_IDENTITY, MCP_SERVER_IDENTITY, VERSION, VISIBLE_IDENTITY } from "./identity.mjs";

/**
 * The single declaration of the LUMA package surface.
 */

export const SKILL_IDS = Object.freeze([
  "luma-brand-steward",
  "luma",
  "luma-creative-director",
  "luma-motion-director",
  "luma-native-ux-intelligence",
  "luma-parity",
  "luma-proof",
  "luma-studio",
  "luma-visual-lab",
]);

export const PRIMARY_SKILL_ID = INTERNAL_IDENTITY;

export const MCP_TOOL_NAMES = Object.freeze([
  "luma_orchestration_plan",
  "luma_orchestration_checkpoint",
  "luma_implementation_gate",
  "luma_execution_plan",
  "luma_execution_receipt",
  "luma_specialist_plan",
  "luma_specialist_review",
  "luma_plan",
  "luma_review",
  "plan_supreme_intelligence",
  "assess_supreme_intelligence",
  "analyze_experience_path",
  "analyze_paradigm_genome",
  "analyze_perceptual_saliency",
  "analyze_semantic_topology",
  "audit_android_compose_source",
  "audit_apple_ui_source",
  "calibrate_optical_typography",
  "compare_category_core",
  "evaluate_blind_arena",
  "evaluate_invention_portfolio",
  "evaluate_rendered_invention",
  "harmonize_perceptual_chroma",
  "invalidate_stale_evidence",
  "plan_invention_implementation",
  "plan_invention_strategy",
  "plan_purposeful_delight",
  "plan_visual_validation",
  "prepare_blind_arena",
  "prepare_invention_round",
  "review_living_art_direction",
  "simulate_spring_physics",
  "stress_dynamic_type_reflow",
  "synthesize_invention",
  "validate_behavior_ledger",
  "validate_brand_brief",
  "validate_motion_contract",
  "validate_android_ux_contract",
  "validate_native_ux_contract",
  "validate_studio_material",
  "verify_benchmark_bundle",
  "verify_category_result",
  "verify_creative_direction",
  "verify_creative_direction_bundle",
  "verify_crypto_crucible",
  "verify_evidence_bundle",
  "verify_native_runtime_bundle",
  "verify_luma_identity",
  "verify_source_evidence_bundle",
  "verify_studio_delivery",
  "verify_visual_review_bundle",
]);

/** Concepts each skill document must actually discuss, checked by routing verification. */
export const SKILL_REQUIRED_CONCEPTS = Object.freeze({
  "luma": ["redesign", "mode", "handoff", "execution intelligence", "firecore", "toolchain", "build/test receipt"],
  "luma-creative-director": ["product dna", "concept", "critique"],
  "luma-motion-director": ["motion", "animation", "reduce motion"],
  "luma-native-ux-intelligence": ["navigation", "accessibility", "rtl"],
  "luma-studio": ["implementation", "state", "token"],
  "luma-parity": ["behavior", "ledger", "ownership"],
  "luma-proof": ["evidence", "verify", "blocked"],
  "luma-visual-lab": ["capture", "viewport", "bundle"],
  "luma-brand-steward": ["token", "logo", "locale"],
});

/** Identity strings from superseded generations that must not leak into shipped source. */
export const LEGACY_IDENTITY_PATTERN =
  /\bswiftymax-(?:(?:nextgen-)?(?:category-defining|creative-director|studio|parity|proof|visual-lab|brand-steward|motion-director|native-ux-intelligence)|category-tools)-v(?:[3456789]|10)\b/iu;

export const PACKAGE_MANIFEST = Object.freeze({
  internal: INTERNAL_IDENTITY,
  visible: VISIBLE_IDENTITY,
  version: VERSION,
  mcpServer: MCP_SERVER_IDENTITY,
  skillCount: SKILL_IDS.length,
  toolCount: MCP_TOOL_NAMES.length,
});

if (SKILL_IDS.length !== 9) throw new Error("LUMA must declare exactly nine skills");
if (MCP_TOOL_NAMES.length !== 51) throw new Error("LUMA must declare exactly fifty-one MCP tools");
if (new Set(MCP_TOOL_NAMES).size !== MCP_TOOL_NAMES.length) throw new Error("MCP tool names must be unique");
if (new Set(SKILL_IDS).size !== SKILL_IDS.length) throw new Error("skill identifiers must be unique");
if (!SKILL_IDS.includes(PRIMARY_SKILL_ID)) throw new Error("the primary skill must be one of the declared skills");
for (const skill of SKILL_IDS) {
  if (!Object.hasOwn(SKILL_REQUIRED_CONCEPTS, skill)) {
    throw new Error(`skill ${skill} has no declared routing concepts`);
  }
}
