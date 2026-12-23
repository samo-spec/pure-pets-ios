#!/usr/bin/env node
// LUMA V10 Computational Studio: independent V10-only adversarial and boundary evaluations.
// Deliberately does not import or repeat V8 cases. This suite validates deterministic contracts,
// not model intelligence, native device performance, user preference, or production certification.
import { createHash, createHmac } from "node:crypto";

import { createToolRegistry } from "../src/mcp/tool-registry.mjs";
import { simulateSpringPhysics } from "../src/core/spring-physics.mjs";
import { harmonizePerceptualChroma, rgbToOklab } from "../src/core/chroma-harmonizer.mjs";
import { analyzePerceptualSaliency } from "../src/analyzers/saliency.mjs";
import { analyzeSemanticTopology } from "../src/core/topology-graph.mjs";
import { verifyCryptoCrucible } from "../src/core/crypto-crucible.mjs";
import { calibrateOpticalTypography } from "../src/analyzers/typography.mjs";
import { stressDynamicTypeReflow } from "../src/core/type-stress.mjs";
import { validateStudioMaterial } from "../src/core/studio-materials.mjs";
import { auditAndroidComposeSource } from "../src/analyzers/android-compose-source.mjs";
import { ANDROID_UX_DOMAINS, validateAndroidUXContract } from "../src/core/android-ux-contract.mjs";
import { auditAppleUISource } from "../src/analyzers/apple-ui-source.mjs";
import {
  PERFORMANCE_METRICS_SCHEMA_VERSION,
  verifyPerformanceMetrics,
} from "../src/core/performance-policy.mjs";
import { encodeFlatPng, encodeRgbaPng } from "../tests/helpers/png.mjs";

const results = [];
async function check(id, fn) {
  try {
    const result = await fn();
    results.push({ id, pass: result === true });
  } catch (error) {
    results.push({ id, pass: false, error: error instanceof Error ? error.message : String(error) });
  }
}
const SHA_A = "a".repeat(64);
const SHA_B = "b".repeat(64);
const V10_TOOL_NAMES = [
  "analyze_perceptual_saliency",
  "analyze_semantic_topology",
  "audit_android_compose_source",
  "calibrate_optical_typography",
  "harmonize_perceptual_chroma",
  "simulate_spring_physics",
  "stress_dynamic_type_reflow",
  "validate_android_ux_contract",
  "validate_studio_material",
  "verify_crypto_crucible",
];

function signedCrucible({ includeCandidateB = true, preferredA = true } = {}) {
  const briefId = "luma-v10-blind-study";
  const keyA = "reviewer-secret-key-A-0123456789abcdef";
  const keyB = "reviewer-secret-key-B-0123456789abcdef";
  const candidates = [
    { blindId: "A", candidateSha256: SHA_A },
    { blindId: "B", candidateSha256: SHA_B },
  ];
  const reviewers = [
    { reviewerId: "reviewer-a", role: "Independent UX Reviewer", authorizedKey: keyA },
    { reviewerId: "reviewer-b", role: "Independent Native Reviewer", authorizedKey: keyB },
  ];
  const attest = (reviewerId, blindId, preferred, rationale, key, candidateSha256) => {
    const rationaleHash = createHash("sha256").update(rationale).digest("hex");
    const payload = [
      "v10-crucible-attestation", "v1", briefId, blindId, String(preferred), candidateSha256, rationaleHash,
    ].join(":");
    return {
      reviewerId, blindId, preferred, rationale, candidateSha256,
      signature: createHmac("sha256", key).update(payload).digest("hex"),
    };
  };
  const attestations = [
    attest("reviewer-a", "A", preferredA, "Clear task completion and recovery behavior", keyA, SHA_A),
  ];
  if (includeCandidateB) {
    attestations.push(attest("reviewer-b", "B", false, "Visible errors and weaker recovery behavior", keyB, SHA_B));
  }
  return {
    briefId,
    blindAssignments: candidates,
    reviewers,
    attestations,
  };
}

function androidContract() {
  return {
    target: { platform: "android", screen: "Home", module: "consumer", navigation: "activity" },
    authority: {
      typography: "app/src/main/java/com/purepets/ui/theme/Type.kt",
      fontFamily: "Beiruti",
      tokens: "app/src/main/java/com/purepets/ui/theme/Color.kt",
      localization: "app/src/main/res/values-ar/strings.xml",
      backend: "Live application and infrastructure sources require independent inspection",
    },
    domains: Object.fromEntries(ANDROID_UX_DOMAINS.map((id) => [id, {
      decision: `Source-bound ${id} strategy preserves the existing native implementation and ownership.`,
      owner: "Existing screen state and route owner",
      verification: "unverified",
    }])),
  };
}

const validPalette = {
  ppPrimary: "#CB2654",
  ppDestructive: "#E53935",
  ppBackground: "#FFFFFF",
  ppSurface: "#F8F9FA",
  ppTextPrimary: "#1A1A1A",
  ppTextSecondary: "#555555",
};

const device = {
  id: "physical-iphone-13-pro-max",
  model: "iPhone 13 Pro Max",
  osVersion: "18.0",
};

const performanceDocument = (p99FrameMs = 7.9) => ({
  schemaVersion: PERFORMANCE_METRICS_SCHEMA_VERSION,
  device: { ...device, refreshRateHz: 120 },
  scenarios: [{
    id: "primary-list-scroll",
    description: "Continuous flick scroll through the primary list at full row density on the connected device.",
    sampledFrames: 1800,
    p50FrameMs: 4.1,
    p99FrameMs,
    droppedFrames: 6,
    hitchTimeRatioPerSecond: 0.011,
    launchToFirstFrameMs: 620,
  }],
});

await check("spring-01-critical-damping-computes-within-model-budget", () => {
  const result = simulateSpringPhysics({ spring: { response: 0.35, dampingRatio: 1, frequency: "frequent" } });
  return result.valid && result.analyticalParameters.regime === "critically-damped" &&
    result.evidenceLevel === "COMPUTED" && result.evaluationStatus === "COMPUTED_WITHIN_MODEL_BUDGET";
});
await check("spring-02-unknown-frequency-fails-closed", () => {
  const invalidFrequency = /** @type {any} */ ("instant");
  return simulateSpringPhysics({ spring: { response: 0.35, dampingRatio: 1, frequency: invalidFrequency } }).valid === false;
});
await check("spring-03-invalid-response-mass-is-not-silently-defaulted", () =>
  simulateSpringPhysics({ spring: { response: 0.35, dampingRatio: 1, mass: -1 } }).valid === false);
await check("spring-04-explicit-null-overshoot-policy-is-rejected", () =>
  simulateSpringPhysics({ spring: { response: 0.35, dampingRatio: 1, allowOvershoot: null } }).valid === false);
await check("spring-05-fast-spring-uses-adaptive-sampling-and-bounded-inputs", () => {
  const result = simulateSpringPhysics({ spring: { response: 0.02, dampingRatio: 0.65, frequency: "rare" } });
  return result.valid && result.trajectorySummary.samples > 300 &&
    result.trajectorySummary.samples <= 60_001 && result.targetCertified === false;
});
await check("spring-06-extreme-initial-velocity-is-rejected", () =>
  simulateSpringPhysics({ spring: { response: 0.35, dampingRatio: 1, initialVelocity: 1001 } }).valid === false);

await check("chroma-01-valid-semantic-palette-computes-contrast", () => {
  const result = harmonizePerceptualChroma({ palette: validPalette, mode: "light" });
  return result.valid && result.contrastEvaluations.length > 0 && result.targetCertified === false;
});
await check("chroma-02-partially-parseable-hex-is-rejected", () => {
  const result = harmonizePerceptualChroma({ palette: { ...validPalette, ppPrimary: "#1g0000" } });
  return result.valid === false;
});
await check("chroma-03-rgb-conversion-rejects-out-of-range-channels", () => {
  try { rgbToOklab({ r: 2, g: 0, b: 0 }); return false; } catch { return true; }
});
await check("chroma-04-near-achromatic-actions-do-not-claim-hue-separation", () => {
  const result = harmonizePerceptualChroma({
    palette: { ...validPalette, ppPrimary: "#808080", ppDestructive: "#777777" },
    mode: "light",
  });
  return result.hazards.some((hazard) => hazard.kind === "insufficient-action-hue-chroma");
});

await check("saliency-01-flat-image-has-no-fabricated-attention-peaks", async () => {
  const result = await analyzePerceptualSaliency({
    imageBuffer: encodeFlatPng(32, 32, [200, 50, 50]),
    targetRegion: { x: 0.25, y: 0.25, width: 0.5, height: 0.5 },
  });
  return !result.valid && result.perceptualVerdict === "INSUFFICIENT_EVIDENCE" &&
    result.peakSaliencyLocations.length === 0 &&
    result.targetAssessment?.evidenceStatus === "INSUFFICIENT_EVIDENCE";
});
await check("saliency-02-contrasting-target-region-produces-computable-relative-signal", async () => {
  const width = 32;
  const height = 32;
  const rgba = Buffer.alloc(width * height * 4);
  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) {
      const offset = (y * width + x) * 4;
      const target = x >= 8 && x < 24 && y >= 8 && y < 24;
      rgba[offset] = target ? 255 : 30;
      rgba[offset + 1] = target ? 20 : 30;
      rgba[offset + 2] = target ? 40 : 30;
      rgba[offset + 3] = 255;
    }
  }
  const result = await analyzePerceptualSaliency({
    imageBuffer: encodeRgbaPng(width, height, rgba),
    targetRegion: { x: 0.25, y: 0.25, width: 0.5, height: 0.5 },
  });
  return result.valid && result.peakSaliencyLocations.length > 0 &&
    result.targetAssessment?.containsTopSaliencyPeak === true &&
    result.method === "THREE_SCALE_CENTER_SURROUND_INTENSITY_EDGE_COLOR_OPPONENCY" &&
    result.spatialScales.length === 3 &&
    result.notFullIttiKoch === true;
});
await check("saliency-03-small-source-does-not-create-empty-grid-cells", async () => {
  const result = await analyzePerceptualSaliency({ imageBuffer: encodeFlatPng(8, 8, [255, 255, 255]) });
  return result.gridResolution.gridX === 8 && result.gridResolution.gridY === 8 &&
    result.peakSaliencyLocations.length === 0;
});

await check("topology-01-known-structural-synonyms-are-not-counted-as-novel", () => {
  const result = analyzeSemanticTopology({
    domain: "Pet care checkout",
    concepts: [
      {
        id: "sheet-a",
        topology: { dominantContainer: "bottom sheet modal drawer", navigationFlow: "modal presentation stack", interactionModel: "swipe to dismiss" },
        mechanisms: ["User opens bottom sheet and dismisses the modal", "Drawer reveals the same options"],
      },
      {
        id: "sheet-b",
        topology: { dominantContainer: "slide up modal cover", navigationFlow: "sheet presentation layer", interactionModel: "drag down to close" },
        mechanisms: ["User opens bottom sheet and dismisses the modal", "Drawer reveals the same options"],
      },
    ],
  });
  return result.valid && result.structuralDiversitySatisfied === false &&
    result.comparisons[0].verdict === "SEMANTIC_DUPLICATE_SYNONYM_TRAP";
});
await check("topology-02-recognized-different-mechanisms-can-be-compared", () => {
  const result = analyzeSemanticTopology({
    domain: "Pet care discovery",
    concepts: [
      {
        id: "feed",
        topology: { dominantContainer: "continuous stream feed", interactionModel: "direct manipulation swipe", navigationFlow: "hierarchical navigation stack", stateDistribution: "local view model" },
        mechanisms: ["Scroll timeline cards", "Filter clinic list by distance"],
      },
      {
        id: "canvas",
        topology: { dominantContainer: "spatial canvas grid", interactionModel: "segmented control tabs", navigationFlow: "conversational assistant thread", stateDistribution: "actor distributed state" },
        mechanisms: ["Rearrange spatial cards", "Assistant message thread"],
      },
    ],
  });
  return result.valid && result.structuralDiversitySatisfied === true &&
    result.comparisons[0].verdict === "GENUINE_PARADIGM_DIVERGENCE";
});
await check("topology-03-empty-custom-structures-do-not-score-as-divergence", () => {
  const result = analyzeSemanticTopology({
    domain: "Pet care",
    concepts: [
      { id: "empty-a", topology: {}, mechanisms: [] },
      { id: "empty-b", topology: {}, mechanisms: [] },
    ],
  });
  return result.valid && result.structuralDiversitySatisfied === false &&
    result.comparisons[0].verdict === "INSUFFICIENT_EVIDENCE";
});
await check("topology-04-one-character-mechanisms-do-not-count-as-evidence", () => {
  const result = analyzeSemanticTopology({
    domain: "Pet care",
    concepts: [
      { id: "a", topology: {}, mechanisms: ["a"] },
      { id: "b", topology: {}, mechanisms: ["b"] },
    ],
  });
  return result.valid && result.comparisons[0].verdict === "INSUFFICIENT_EVIDENCE";
});

await check("crypto-01-valid-attestations-cover-every-blind-candidate", () => {
  const result = verifyCryptoCrucible({ crucible: signedCrucible() });
  return result.valid && result.signatureIntegrityVerified &&
    result.candidateCoverage.missing.length === 0 &&
    result.independentReviewProvenanceVerified === false;
});
await check("crypto-02-a-candidate-without-a-valid-attestation-blocks-the-review", () => {
  const result = verifyCryptoCrucible({ crucible: signedCrucible({ includeCandidateB: false }) });
  return !result.valid && result.candidateCoverage.missing.includes("B") &&
    result.errors.some((error) => error.includes("every candidate must receive"));
});
await check("crypto-03-string-boolean-is-not-coerced-into-review-preference", () => {
  const crucible = signedCrucible();
  crucible.attestations[0].preferred = "true";
  const result = verifyCryptoCrucible({ crucible });
  return !result.valid && result.errors.some((error) => error.includes("preferred must be a boolean"));
});

await check("typography-01-mixed-arabic-latin-sample-remains-declared-not-native-proof", () => {
  const result = calibrateOpticalTypography({
    latinFont: "SF Pro",
    arabicFont: "SF Arabic",
    mixedStringSample: "Pure Pets رعاية الحيوانات الأليفة",
    hasTashkeel: true,
    lineHeightMultiplier: 1.45,
  });
  return result.valid && result.lineHeightCalibration.nativeLineBoundsVerified === false &&
    result.evaluationStatus === "INSUFFICIENT_EVIDENCE" && result.targetCertified === false;
});
await check("typography-02-string-false-is-not-accepted-as-tashkeel-boolean", () => {
  const invalidBoolean = /** @type {any} */ ("false");
  return calibrateOpticalTypography({ mixedStringSample: "مرحبا", hasTashkeel: invalidBoolean }).valid === false;
});
await check("typography-03-unbounded-sample-is-rejected", () =>
  calibrateOpticalTypography({ mixedStringSample: "x".repeat(4097) }).valid === false);

await check("dynamic-type-01-reflow-output-identifies-approximate-scale-profile", () => {
  const result = stressDynamicTypeReflow({
    container: {
      id: "actions",
      orientation: "horizontal",
      availableWidthPt: 390,
      elements: [
        { id: "cancel", type: "button", baseWidthPt: 160, baseHeightPt: 48, isInteractive: true },
        { id: "confirm", type: "button", baseWidthPt: 220, baseHeightPt: 48, isInteractive: true },
      ],
    },
  });
  return result.valid && result.scaleProfile === "LUMA_APPROXIMATE_STRESS_FACTORS_NOT_NATIVE_UIKIT_METRICS" &&
    result.nativeTypographyMetricsVerified === false && result.targetCertified === false;
});
await check("dynamic-type-02-duplicate-reuse-identities-are-rejected", () => {
  const result = stressDynamicTypeReflow({
    container: {
      id: "actions",
      elements: [
        { id: "same", type: "button", baseWidthPt: 120, baseHeightPt: 48 },
        { id: "same", type: "button", baseWidthPt: 120, baseHeightPt: 48 },
      ],
    },
  });
  return result.valid === false && result.errors.some((error) => error.includes("id must be unique"));
});
await check("dynamic-type-03-unknown-element-types-are-rejected", () => {
  const invalidType = /** @type {any} */ ("unknown");
  const result = stressDynamicTypeReflow({
    container: { id: "actions", elements: [{ id: "a", type: invalidType, baseWidthPt: 120, baseHeightPt: 48 }] },
  });
  return result.valid === false && result.errors.some((error) => error.includes("type must be"));
});

await check("materials-01-declared-parameters-flow-into-advisory-binding-sketch", () => {
  const result = validateStudioMaterial({
    material: {
      id: "blur", name: "Optical Blur", shaderFile: "Shaders/Blur.metal", metalFunction: "blurSurface",
      parameters: { refraction: 0.4, roughness: 0.2 }, fallbackStyle: "regularMaterial",
      reduceTransparencyEquivalent: "Solid opaque background", gpuPerformanceBudgetMs: 1.8,
    },
  });
  return result.valid && result.swiftUIImplementationSnippet.includes(".float(0.4)") &&
    result.swiftUIImplementationSnippet.includes(".float(0.2)") &&
    result.shaderBinding.parameterOrderVerified === false &&
    result.performanceBudgetInterpretation === "CALLER_DECLARED_BUDGET_NOT_MEASURED_DEVICE_TIME";
});
await check("materials-02-partial-shader-binding-is-rejected", () => {
  const result = validateStudioMaterial({
    material: {
      id: "partial", name: "Partial Shader", shaderFile: "../private/Blur.metal",
      fallbackStyle: "regularMaterial", reduceTransparencyEquivalent: "Solid opaque background",
      gpuPerformanceBudgetMs: 1.8,
    },
  });
  return result.valid === false && result.errors.some((error) => error.includes("supplied together"));
});
await check("materials-03-traversal-shader-path-is-rejected", () => {
  const result = validateStudioMaterial({
    material: {
      id: "unsafe", name: "Unsafe Shader", shaderFile: "../private/Blur.metal", metalFunction: "blurSurface",
      fallbackStyle: "regularMaterial", reduceTransparencyEquivalent: "Solid opaque background",
      gpuPerformanceBudgetMs: 1.8,
    },
  });
  return result.valid === false && result.hazards.some((hazard) => hazard.kind === "unsafe-metal-file-path");
});
await check("materials-04-25-percent-120hz-budget-boundary-is-calculated-correctly", () => {
  const result = validateStudioMaterial({
    material: {
      id: "budget", name: "Budgeted Shader", fallbackStyle: "regularMaterial",
      reduceTransparencyEquivalent: "Solid opaque background", gpuPerformanceBudgetMs: 2.4,
    },
  });
  return result.valid && result.hazards.some((hazard) => hazard.kind === "excessive-shader-rendering-budget") &&
    result.gpuBudgetFrameShareAt120Hz > 0.25;
});

await check("android-01-compose-static-audit-catches-list-identity-rtl-and-accessibility-risks", () => {
  const result = auditAndroidComposeSource(`
    LazyColumn {
      items(pets) { pet ->
        IconButton(onClick = { openProfile() }) {
          Icon(imageVector = Icons.Default.Person, contentDescription = null)
        }
      }
    }
    Modifier.padding(left = 8.dp)
    Modifier.pointerInput(Unit) { detectTapGestures { openProfile() } }
  `);
  return result.classification === "STATIC_HINT" && !result.certified &&
    result.findingIds.includes("unstable-lazy-list-identity") &&
    result.findingIds.includes("icon-button-accessibility-label-review") &&
    result.findingIds.includes("physical-direction-layout") &&
    result.findingIds.includes("gesture-only-action-review");
});
await check("android-05-null-icon-description-is-not-an-accessible-name", () => {
  const result = auditAndroidComposeSource('IconButton(onClick = { open() }) { Icon(Icons.Default.Person, contentDescription = null) }');
  return result.findingIds.includes("icon-button-accessibility-label-review");
});
await check("android-06-named-icon-button-does-not-trigger-missing-label-hint", () => {
  const result = auditAndroidComposeSource('IconButton(onClick = { open() }) { Icon(Icons.Default.Person, contentDescription = "Open profile") }');
  return !result.findingIds.includes("icon-button-accessibility-label-review");
});
await check("android-02-stable-lazy-list-key-removes-identity-review-hint", () => {
  const result = auditAndroidComposeSource(`
    LazyColumn {
      items(pets, key = { pet -> pet.id }) { pet -> Text(text = stringResource(pet.name)) }
    }
  `);
  return !result.findingIds.includes("unstable-lazy-list-identity") && result.certified === false;
});
await check("android-03-eleven-domain-contract-remains-unverified-with-all-claims-set", () => {
  const contract = androidContract();
  for (const domain of Object.values(contract.domains)) domain.verification = "verified";
  const result = validateAndroidUXContract(contract);
  return result.valid && result.domainCount === 11 && result.callerDeclaredVerifiedDomains.length === 11 &&
    result.certified === false && result.sourceEvidenceVerified === false;
});
await check("android-04-filler-domain-decisions-are-rejected", () => {
  const contract = androidContract();
  contract.domains.accessibility.decision = "foo";
  return validateAndroidUXContract(contract).valid === false;
});

await check("ios-01-static-source-audit-flags-index-identity-and-physical-rtl", () => {
  const result = auditAppleUISource(`
    ForEach(items.indices, id: \\.self) { index in
      Text(verbatim: "Item")
        .padding(.left, 8)
        .onTapGesture { open(items[index]) }
    }
  `, "swiftui");
  return result.classification === "STATIC_HINT" &&
    result.findingIds.includes("mutable-index-identity") &&
    result.findingIds.includes("gesture-only-essential-action") &&
    result.findingIds.includes("physical-direction-layout") &&
    result.targetCertified === false;
});

await check("performance-01-host-anchored-120hz-measurement-is-checked-against-8.33ms", () => {
  const result = verifyPerformanceMetrics(performanceDocument(), device);
  return result.valid && result.refreshRateHz === 120 && Math.abs(result.frameBudgetMs - (1000 / 120)) < 1e-9;
});
await check("performance-02-60hz-friendly-frame-time-fails-on-120hz-device", () => {
  const result = verifyPerformanceMetrics(performanceDocument(12), device);
  return result.valid === false && result.errors.some((error) => error.includes("8.33ms budget for a 120Hz device"));
});

await check("registry-01-exact-51-tool-surface-includes-all-ten-v10-and-execution-tools", () => {
  const registry = createToolRegistry();
  const names = registry.definitions.map((definition) => definition.name);
  return names.length === 51 && V10_TOOL_NAMES.every((name) => names.includes(name));
});

await check("ios-02-swift-compiler-parse-only-catches-malformed-syntax-without-certifying-target", () => {
  const valid = auditAppleUISource('import SwiftUI\nstruct Probe: View { var body: some View { Text("OK") } }', "swiftui", { syntaxCheck: true });
  const invalid = auditAppleUISource("struct Broken { var body = }", "uikit-swift", { syntaxCheck: true });
  return valid.targetCertified === false &&
    ["PARSED_SYNTAX_ONLY", "UNAVAILABLE"].includes(valid.syntaxValidation.status) &&
    invalid.targetCertified === false &&
    (invalid.syntaxValidation.status === "UNAVAILABLE" || invalid.syntaxValidation.status === "SYNTAX_ERROR");
});
await check("crypto-04-public-mcp-rejects-caller-injected-reviewer-authority", async () => {
  const registry = createToolRegistry();
  try {
    await registry.call("verify_crypto_crucible", { crucible: { briefId: "x" }, trustedReviewers: [] });
    return false;
  } catch (error) {
    return /unknown fields/u.test(String(error));
  }
});
await check("typography-04-caller-claimed-native-measurements-remain-unverified", () => {
  const result = calibrateOpticalTypography({ mixedStringSample: "العربية Hello", measuredMetrics: { nativeMeasured: true, source: "caller-declared" } });
  return result.valid && result.evaluationStatus !== "VERIFIED" && result.typographicVerdict !== "OPTICALLY_BALANCED" && !result.targetCertified;
});
await check("typography-05-nonphysical-font-metrics-are-rejected", () => {
  const result = calibrateOpticalTypography({ mixedStringSample: "العربية", measuredMetrics: { nativeMeasured: true, xHeightRatio: -9 } });
  return !result.valid && result.evaluationStatus === "REJECTED";
});
await check("typography-06-generated-guidance-rejects-injected-style-identifiers", () => {
  const safe = calibrateOpticalTypography({ mixedStringSample: "بيور بيتس", textStyle: "body" });
  const unsafe = calibrateOpticalTypography({ mixedStringSample: "Arabic", textStyle: 'body); fatalError("injected")' });
  return safe.valid && safe.swiftUIImplementationGuidance.includes(".font(.body)") && !safe.swiftUIImplementationGuidance.includes(".preferredFont(") && !unsafe.valid;
});
await check("dynamic-type-04-adaptive-layout-reports-per-element-clipping-and-height-bounds", () => {
  const result = stressDynamicTypeReflow({ container: { id: "adaptive", orientation: "adaptive", availableWidthPt: 320, availableHeightPt: 70,
    elements: [{ id: "text", type: "text", baseWidthPt: 700, baseHeightPt: 60, numberOfLines: 1 }] } });
  return result.hazards.some((hazard) => hazard.kind.includes("clipping") || hazard.kind.includes("overflow")) && result.targetCertified === false;
});
await check("topology-05-unknown-arabic-synonyms-do-not-claim-paradigm-divergence", () => {
  const result = analyzeSemanticTopology({ domain: "اختيار خدمة", concepts: [
    { id: "A", topology: { dominantContainer: "طبقة اختيار عائمة تظهر فوق التفاصيل", interactionModel: "فتح منطقة للاختيار", navigationFlow: "تعليق فوق المحتوى" }, mechanisms: ["يفتح الخيارات ثم يغلقها"] },
    { id: "B", topology: { dominantContainer: "مساحة تطفو أمام الصفحة", interactionModel: "إبراز البدائل للتحديد", navigationFlow: "ظهور واجهة مؤقتة" }, mechanisms: ["إظهار البدائل والرجوع بعد الاختيار"] },
  ] });
  return result.valid && result.comparisons[0].verdict !== "GENUINE_PARADIGM_DIVERGENCE" && result.structuralDiversitySatisfied === false;
});
await check("materials-05-metal-entry-point-injection-is-rejected", () => {
  const result = validateStudioMaterial({ material: { id: "unsafe", name: "Unsafe", shaderFile: "Demo.metal", metalFunction: 'shade); fatalError("injected")',
    fallbackStyle: "regularMaterial", reduceTransparencyEquivalent: "solidBackground", gpuPerformanceBudgetMs: 1 } });
  return !result.valid;
});
await check("chroma-05-incomplete-semantic-palette-cannot-claim-perfect-harmony", () => {
  const result = harmonizePerceptualChroma({ palette: { ppBackground: "#ffffff", ppTextPrimary: "#000000" }, mode: "light" });
  return result.evaluationStatus === "INSUFFICIENT_EVIDENCE" && result.coverage.missing.includes("ppPrimary") && result.harmonicScore < 100;
});
await check("materials-06-valid-specification-still-does-not-claim-hardware-compilation", () => {
  const result = validateStudioMaterial({ material: { id: "surface", name: "Surface", shaderFile: "Shaders/Surface.metal", metalFunction: "surfaceMain",
    parameters: { intensity: 0.4 }, fallbackStyle: "regularMaterial", reduceTransparencyEquivalent: "solidBackground", gpuPerformanceBudgetMs: 1.5 } });
  return result.valid && result.compilationStatus === "COMPILATION_UNVERIFIED" && result.performanceStatus === "PERFORMANCE_UNVERIFIED";
});

const failed = results.filter((result) => !result.pass);
const MINIMUM_CASES = 50;
const uniqueCaseIds = new Set(results.map((result) => result.id)).size === results.length;
const coverageGatePassed = results.length >= MINIMUM_CASES && uniqueCaseIds;
const output = {
  suiteId: "LUMA_V10_COMPUTATIONAL_STUDIO_1_2",
  pass: failed.length === 0 && coverageGatePassed,
  cases: results.length,
  passed: results.length - failed.length,
  failed: failed.length,
  minimumCases: MINIMUM_CASES,
  uniqueCaseIds,
  coverageGatePassed,
  toolCount: 51,
  toolCoverage: V10_TOOL_NAMES,
  methodology: "Deterministic source, numerical, pixel, schema, and evidence-boundary checks. No model-generated design is scored and no physical target is certified.",
  scope: "V10 computational studio, Android/Apple static review boundaries, accessibility/RTL source hints, native performance evidence policy, and registry integrity.",
  limitations: [
    "Spring and Dynamic Type outputs are mathematical/geometry models, not measured UIKit animation or text layout.",
    "Saliency is a three-scale center-surround pixel heuristic, not full Itti-Koch or eye tracking.",
    "Android Compose analysis remains static hints; optional Apple Swift compiler parsing checks syntax only, not typechecking, linking, native runtime, or accessibility trees.",
    "Performance passes require real host-anchored metrics; synthetic fixtures only test the verifier.",
    "Cryptographic HMAC integrity does not prove reviewer identity or independence.",
  ],
  results,
};
console.log(JSON.stringify(output, null, 2));
if (!output.pass) process.exitCode = 1;
