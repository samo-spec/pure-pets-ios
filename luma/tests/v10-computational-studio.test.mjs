import test from "node:test";
import assert from "node:assert/strict";
import { createHash, createHmac } from "node:crypto";

import { simulateSpringPhysics } from "../src/core/spring-physics.mjs";
import { analyzePerceptualSaliency } from "../src/analyzers/saliency.mjs";
import { harmonizePerceptualChroma, rgbToOklab } from "../src/core/chroma-harmonizer.mjs";
import { analyzeSemanticTopology } from "../src/core/topology-graph.mjs";
import { verifyCryptoCrucible } from "../src/core/crypto-crucible.mjs";
import { calibrateOpticalTypography } from "../src/analyzers/typography.mjs";
import { stressDynamicTypeReflow } from "../src/core/type-stress.mjs";
import { validateStudioMaterial } from "../src/core/studio-materials.mjs";
import { validateBrandBrief } from "../src/core/brand-brief.mjs";
import { encodeFlatPng, encodeRgbaPng } from "./helpers/png.mjs";

test("V10 Spring Physics solves analytical differential equations and checks budgets", () => {
  // Critically damped spring
  const critical = simulateSpringPhysics({
    spring: { response: 0.35, dampingRatio: 1.0, frequency: "frequent" },
  });
  assert.equal(critical.valid, true);
  assert.equal(critical.analyticalParameters.regime, "critically-damped");
  assert.equal(critical.analyticalParameters.overshootPercent, 0.0);
  assert.equal(critical.tactileAssessment.passedBudget, true);

  // Underdamped bouncy spring exceeding frequent overshoot budget
  const bouncy = simulateSpringPhysics({
    spring: { response: 0.5, dampingRatio: 0.35, frequency: "frequent" },
  });
  assert.equal(bouncy.valid, true);
  assert.equal(bouncy.analyticalParameters.regime, "underdamped");
  assert.ok(bouncy.analyticalParameters.overshootPercent > 20.0);
  assert.equal(bouncy.tactileAssessment.passedBudget, false);
  assert.ok(bouncy.tactileAssessment.hazards.some((h) => h.kind === "bouncy-fatigue-hazard"));

  // Sluggish spring exceeding frequent settling time budget
  const sluggish = simulateSpringPhysics({
    spring: { response: 1.2, dampingRatio: 1.2, frequency: "frequent" },
  });
  assert.equal(sluggish.valid, true);
  assert.equal(sluggish.tactileAssessment.passedBudget, false);
  assert.ok(sluggish.tactileAssessment.hazards.some((h) => h.kind === "sluggish-feedback-hazard"));
});

test("MOT-01 & MOT-02: Spring physics detects forbidden overshoot with initial velocity", () => {
  // MOT-01: High initial velocity on critically damped spring with overshoot disallowed
  const highVelocity = simulateSpringPhysics({
    spring: {
      response: 0.35,
      dampingRatio: 1.0,
      initialVelocity: 100,
      frequency: "rare",
      allowOvershoot: false,
    },
  });
  assert.equal(highVelocity.valid, true);
  assert.ok(highVelocity.trajectorySummary.peak.x > 2.0);
  assert.ok(highVelocity.analyticalParameters.overshootPercent > 100);
  assert.ok(highVelocity.tactileAssessment.hazards.some((h) => h.kind === "forbidden-overshoot"));

  // MOT-02: Invalid non-finite numbers rejected
  const invalid = simulateSpringPhysics({
    spring: { response: NaN, dampingRatio: 1.0 },
  });
  assert.equal(invalid.valid, false);
  assert.ok(invalid.errors.length > 0);
});

test("V10 Chroma Harmonizer converts to Oklab, tests WCAG AAA and hue separation", () => {
  // Pure Pets compliant palette
  const result = harmonizePerceptualChroma({
    palette: {
      ppPrimary: "#CB2654", // Raspberry Pink
      ppDestructive: "#E53935", // Vibrant Red
      ppBackground: "#FFFFFF",
      ppSurface: "#F8F9FA",
      ppTextPrimary: "#1A1A1A",
      ppTextSecondary: "#555555",
    },
    mode: "light",
  });
  assert.equal(result.valid, true);
  assert.ok(result.oklabCoordinates.ppPrimary.L > 0);
  assert.ok(result.oklabCoordinates.ppPrimary.chroma > 0);
  assert.ok(result.contrastEvaluations.some((c) => c.pair.includes("ppTextPrimary") && c.standard === "AAA"));

  // Direct Oklab conversion
  const whiteOklab = rgbToOklab({ r: 1, g: 1, b: 1 });
  assert.ok(whiteOklab.L > 0.99);
  assert.ok(whiteOklab.chroma < 0.01);

  // Confusable primary and destructive hues test
  const confusable = harmonizePerceptualChroma({
    palette: {
      ppPrimary: "#E53935",
      ppDestructive: "#E64A19",
      ppBackground: "#FFFFFF",
      ppTextPrimary: "#1A1A1A",
    },
    mode: "light",
  });
  assert.ok(confusable.hazards.some((h) => h.kind === "confusable-action-hues"));
});

test("COLOR-01 & COLOR-02: Color engine fails closed on missing coverage and retains contrast failures", () => {
  // COLOR-01: Empty or one-token palette fails closed without 100 score
  const empty = harmonizePerceptualChroma({ palette: {} });
  assert.equal(empty.harmonicScore, 0);
  assert.equal(empty.paletteVerdict, "INSUFFICIENT_PALETTE_COVERAGE");
  assert.ok(empty.hazards.some((h) => h.kind === "insufficient-semantic-palette-coverage"));

  const singleToken = harmonizePerceptualChroma({ palette: { ppPrimary: "#CB2654" } });
  assert.equal(singleToken.harmonicScore, 0);
  assert.equal(singleToken.paletteVerdict, "INSUFFICIENT_PALETTE_COVERAGE");

  // COLOR-02: #EEEEEE on #FFFFFF fails WCAG AA minimum
  const lowContrast = harmonizePerceptualChroma({
    palette: {
      ppPrimary: "#CB2654",
      ppBackground: "#FFFFFF",
      ppTextPrimary: "#EEEEEE",
    },
  });
  assert.ok(lowContrast.hazards.some((h) => h.kind === "insufficient-text-contrast"));
});

test("V10 Visual Saliency computes a bounded pixel heuristic and CTA dominance", async () => {
  // Generate non-uniform image with contrast
  const width = 32;
  const height = 32;
  const rawRgba = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const idx = (y * width + x) * 4;
      const isTarget = x >= 8 && x < 24 && y >= 8 && y < 24;
      rawRgba[idx] = isTarget ? 255 : 30;
      rawRgba[idx + 1] = isTarget ? 20 : 30;
      rawRgba[idx + 2] = isTarget ? 40 : 30;
      rawRgba[idx + 3] = 255;
    }
  }

  // Encode the deliberately non-uniform target image; a flat image cannot
  // demonstrate saliency contrast or CTA dominance.
  const pngBuffer = encodeRgbaPng(width, height, Buffer.from(rawRgba));
  const saliency = await analyzePerceptualSaliency({
    imageBuffer: pngBuffer,
    targetRegion: { x: 0.25, y: 0.25, width: 0.5, height: 0.5 },
  });
  assert.equal(saliency.gridResolution.gridX, 16);
  assert.equal(saliency.gridResolution.gridY, 16);
  assert.equal(saliency.valid, true);
  assert.ok(saliency.peakSaliencyLocations.length > 0);
  assert.equal(saliency.targetAssessment.evidenceStatus, "COMPUTED_WITH_LIMITATIONS");
  assert.equal(saliency.targetAssessment.containsTopSaliencyPeak, true);
  assert.ok(saliency.targetAssessment.saliencyContrastRatio > 1.4);
  assert.equal(saliency.method, "THREE_SCALE_CENTER_SURROUND_INTENSITY_EDGE_COLOR_OPPONENCY");
  assert.deepEqual(saliency.spatialScales, [1, 2, 4]);
});

test("VIS-01 & VIS-02: Saliency heuristics fail closed on blank images and invalid ROIs", async () => {
  // VIS-01: Blank white PNG without ROI yields INSUFFICIENT_EVIDENCE
  const whitePng = encodeFlatPng(32, 32, [255, 255, 255]);
  const blankSaliency = await analyzePerceptualSaliency({ imageBuffer: whitePng });
  assert.equal(blankSaliency.perceptualVerdict, "INSUFFICIENT_EVIDENCE");
  assert.equal(blankSaliency.peakSaliencyLocations.length, 0);
  assert.ok(blankSaliency.hazards.some((h) => h.kind === "uninformative-uniform-image"));

  // VIS-02: Invalid ROI or traversal rejected
  const invalidRoi = await analyzePerceptualSaliency({
    imageBuffer: whitePng,
    targetRegion: { x: -1, y: 0, width: 2, height: 2 },
  });
  assert.ok(invalidRoi.hazards.some((h) => h.kind === "invalid-target-region-bounds"));

  // Path traversal rejected safely
  const traversal = await analyzePerceptualSaliency({
    evidenceRoot: "/tmp",
    imagePath: "../outside.png",
  });
  assert.equal(traversal.valid, false);
  assert.ok(traversal.errors.some((e) => e.includes("rejected")));
});

test("V10 Semantic Topology closes the lexical synonym bypass", () => {
  // Two concepts using completely different vocabulary for the same underlying modal drawer paradigm
  const result = analyzeSemanticTopology({
    domain: "Care Triage",
    concepts: [
      {
        id: "concept-a",
        name: "Slide-Up Sheet",
        topology: {
          dominantContainer: "Bottom sheet drawer presentation",
          interactionModel: "Drag down to dismiss",
          navigationFlow: "Modal presentation layer",
          stateDistribution: "Local view model",
        },
        mechanisms: ["User pulls bottom sheet upward", "Modal drawer reveals symptom options"],
      },
      {
        id: "concept-b",
        name: "Popup Cover View",
        topology: {
          dominantContainer: "Slide up modal cover dialog",
          interactionModel: "Swipe down to close",
          navigationFlow: "Sheet presentation stack",
          stateDistribution: "Observed state holder",
        },
        mechanisms: ["User slides popup dialog from screen base", "Modal sheet displays triage options"],
      },
    ],
  });

  assert.equal(result.valid, true);
  assert.equal(result.structuralDiversitySatisfied, false);
  assert.equal(result.comparisons[0].verdict, "SEMANTIC_DUPLICATE_SYNONYM_TRAP");

  // Genuinely divergent concepts
  const divergent = analyzeSemanticTopology({
    domain: "Care Triage",
    concepts: [
      {
        id: "stream-concept",
        name: "Continuous Activity Feed",
        topology: {
          dominantContainer: "Continuous vertical stream feed",
          interactionModel: "Direct manipulation pan and scrub",
          navigationFlow: "Hierarchical push navigation stack",
          stateDistribution: "Actor-based distributed state",
        },
        mechanisms: ["Timeline scroll with pinned milestone cards"],
      },
      {
        id: "canvas-concept",
        name: "Spatial Matrix Grid",
        topology: {
          dominantContainer: "Bento spatial canvas board",
          interactionModel: "Segmented tab bar dock selector",
          navigationFlow: "Conversational assistant thread",
          stateDistribution: "Local shared persistence",
        },
        mechanisms: ["Freeform spatial tile rearrangement"],
      },
    ],
  });

  assert.equal(divergent.valid, true);
  assert.equal(divergent.structuralDiversitySatisfied, true);
  assert.equal(divergent.comparisons[0].verdict, "GENUINE_PARADIGM_DIVERGENCE");
});

test("SEM-01 through SEM-07: Semantic topology multilingual and boundary invariants", () => {
  // SEM-01: Arabic vet list vs Arabic chat assistant -> distinct, not confident duplicate
  const arabicComparison = analyzeSemanticTopology({
    domain: "Care Triage",
    concepts: [
      {
        id: "vet-list",
        name: "قائمة العيادات البيطرية",
        topology: {
          dominantContainer: "قائمة عيادات بيطرية متتالية",
          interactionModel: "شريط تمرير عمودي",
          navigationFlow: "تسلسل الانتقال الهرمي",
        },
        mechanisms: ["عرض قائمة العيادات المتاحة", "تصفية الأطباء"],
      },
      {
        id: "nova-chat",
        name: "المساعد الذكي نوفا",
        topology: {
          dominantContainer: "شات المساعد الذكي نوفا",
          interactionModel: "حوار المحادثة",
          navigationFlow: "محادثة تفاعلية",
        },
        mechanisms: ["إرسال رسائل استشارة فورية", "إجابة المساعد الذكي"],
      },
    ],
  });
  assert.equal(arabicComparison.valid, true);
  assert.notEqual(arabicComparison.comparisons[0].verdict, "SEMANTIC_DUPLICATE_SYNONYM_TRAP");

  // SEM-03: spreadsheet vs sheet -> no false modal equivalence
  const spreadsheetComparison = analyzeSemanticTopology({
    domain: "Accounting",
    concepts: [
      {
        id: "c1",
        topology: { dominantContainer: "Financial spreadsheet matrix data table", interactionModel: "Cell selection" },
        mechanisms: ["User edits numeric table cells"],
      },
      {
        id: "c2",
        topology: { dominantContainer: "Bottom sheet modal drawer", interactionModel: "Swipe dismiss" },
        mechanisms: ["User swipes modal bottom sheet"],
      },
    ],
  });
  assert.equal(spreadsheetComparison.comparisons[0].sharedClusterOverlaps.container, null);

  // SEM-04: Diacritized vs undiacritized Arabic normalizes for similarity
  const diacritics = analyzeSemanticTopology({
    domain: "Triage",
    concepts: [
      {
        id: "d1",
        topology: { dominantContainer: "قائمة" },
        mechanisms: ["الخِدمات البيطرية المتخصصة"],
      },
      {
        id: "d2",
        topology: { dominantContainer: "قائمة" },
        mechanisms: ["الخدمات البيطرية المتخصصة"],
      },
    ],
  });
  assert.equal(diacritics.comparisons[0].mechanismJaccardSimilarity, 1.0);

  // SEM-05: Duplicate concept ID rejected
  const dupId = analyzeSemanticTopology({
    domain: "Triage",
    concepts: [
      { id: "same-id", topology: { dominantContainer: "list" }, mechanisms: ["a"] },
      { id: "same-id", topology: { dominantContainer: "grid" }, mechanisms: ["b"] },
    ],
  });
  assert.equal(dupId.valid, false);
  assert.ok(dupId.errors.some((e) => e.includes("duplicate concept id")));

  // SEM-07: Different state ownership / permission captured as mechanism difference
  const ownershipDiff = analyzeSemanticTopology({
    domain: "Triage",
    concepts: [
      { id: "o1", stateOwner: "staff_admin", permissionBoundary: "veterinarian_auth", topology: { dominantContainer: "list" }, mechanisms: ["a"] },
      { id: "o2", stateOwner: "consumer_guest", permissionBoundary: "public_anon", topology: { dominantContainer: "list" }, mechanisms: ["a"] },
    ],
  });
  assert.ok(ownershipDiff.comparisons[0].topologicalDistance > 0);
});

test("V10 Crypto Crucible verifies cryptographic signatures and blocks spoofing", () => {
  const reviewerKey = "crucible-secret-key-1234567890abcdef";
  const otherKey = "other-key-0987654321fedcba";
  const briefId = "triage-study-001";
  const blindId = "A";
  const preferred = true;
  const rationale = "Superior task clarity and error recovery under stress testing";
  const rationaleHash = createHash("sha256").update(rationale).digest("hex");
  const payload = ["v10-crucible-attestation", "v1", briefId, blindId, String(preferred), "a".repeat(64), rationaleHash].join(":");
  const validSig = createHmac("sha256", reviewerKey).update(payload).digest("hex");

  const reviewers = [
    { reviewerId: "rev-lead-01", role: "Principal UX Architect", authorizedKey: reviewerKey },
    { reviewerId: "rev-native-02", role: "Native iOS Staff", authorizedKey: otherKey },
  ];

  // Valid host-anchored signed evaluation
  const validCrucible = verifyCryptoCrucible({
    crucible: {
      briefId,
      blindAssignments: [
        { blindId: "A", candidateSha256: "a".repeat(64) },
        { blindId: "B", candidateSha256: "b".repeat(64) },
      ],
      reviewers,
      attestations: [
        {
          reviewerId: "rev-lead-01",
          blindId: "A",
          preferred: true,
          rationale,
          signature: validSig,
        },
        {
          reviewerId: "rev-native-02",
          blindId: "B",
          preferred: false,
          rationale: "Fails touch target compliance",
          signature: createHmac("sha256", otherKey)
            .update(["v10-crucible-attestation", "v1", briefId, "B", "false", "b".repeat(64), createHash("sha256").update("Fails touch target compliance").digest("hex")].join(":"))
            .digest("hex"),
        },
      ],
    },
    trustedReviewers: reviewers,
  });

  assert.equal(validCrucible.valid, true);
  assert.equal(validCrucible.verifiedSignaturesCount, 2);
  assert.equal(validCrucible.independentReviewProvenanceVerified, false);
  assert.equal(validCrucible.reviewerIdentityVerified, false);
  assert.equal(validCrucible.evaluationStatus, "INDEPENDENCE_UNVERIFIED");

  // Forged signature
  const forgedCrucible = verifyCryptoCrucible({
    crucible: {
      briefId,
      blindAssignments: [
        { blindId: "A", candidateSha256: "a".repeat(64) },
        { blindId: "B", candidateSha256: "b".repeat(64) },
      ],
      reviewers,
      attestations: [
        {
          reviewerId: "rev-lead-01",
          blindId: "A",
          preferred: true,
          rationale,
          signature: "forged_signature_hex_1234",
        },
      ],
    },
    trustedReviewers: reviewers,
  });

  assert.equal(forgedCrucible.valid, false);
  assert.ok(forgedCrucible.signatureFailures.some((f) => f.reason.includes("MISMATCH")));
});

test("SEC-01 & SEC-02: Crypto Crucible fails closed on self-attested and duplicate signers", () => {
  const reviewerKey = "crucible-secret-key-1234567890abcdef";
  const briefId = "triage-study-001";
  const rationale = "Superior task clarity";
  const rationaleHash = createHash("sha256").update(rationale).digest("hex");
  const sigA = createHmac("sha256", reviewerKey).update(`${briefId}:A:true:${rationaleHash}`).digest("hex");
  const sigB = createHmac("sha256", reviewerKey).update(`${briefId}:B:false:${rationaleHash}`).digest("hex");

  // SEC-01: Two signed reviews by the same reviewer ID
  const duplicateReviewer = verifyCryptoCrucible({
    crucible: {
      briefId,
      blindAssignments: [
        { blindId: "A", candidateSha256: "a".repeat(64) },
        { blindId: "B", candidateSha256: "b".repeat(64) },
      ],
      reviewers: [
        { reviewerId: "rev-01", role: "Architect", authorizedKey: reviewerKey },
        { reviewerId: "rev-02", role: "Engineer", authorizedKey: "other-key" },
      ],
      attestations: [
        { reviewerId: "rev-01", blindId: "A", preferred: true, rationale, signature: sigA },
        { reviewerId: "rev-01", blindId: "B", preferred: false, rationale, signature: sigB },
      ],
    },
  });
  assert.equal(duplicateReviewer.independentReviewProvenanceVerified, false);
  assert.ok(duplicateReviewer.signatureFailures.some((f) => f.reason.includes("DUPLICATE_REVIEWER_ATTESTATION")));

  // SEC-02: Caller self-registers reviewer secret without host trust
  const selfRegistered = verifyCryptoCrucible({
    crucible: {
      briefId,
      blindAssignments: [
        { blindId: "A", candidateSha256: "a".repeat(64) },
        { blindId: "B", candidateSha256: "b".repeat(64) },
      ],
      reviewers: [
        { reviewerId: "rev-01", role: "Architect", authorizedKey: reviewerKey },
        { reviewerId: "rev-02", role: "Engineer", authorizedKey: "other-key" },
      ],
      attestations: [
        { reviewerId: "rev-01", blindId: "A", preferred: true, rationale, signature: sigA },
      ],
    },
  });
  assert.equal(selfRegistered.reviewerIdentityVerified, false);
  assert.equal(selfRegistered.independentReviewProvenanceVerified, false);
  assert.equal(selfRegistered.evaluationStatus, "REJECTED");
});

test("V10 Optical Typography calibates measured font metrics and tashkeel safety", () => {
  const result = calibrateOpticalTypography({
    latinFont: "SF Pro",
    arabicFont: "SF Arabic",
    nominalPointSize: 17,
    arabicPointSize: 18.7,
    lineHeightMultiplier: 1.45,
    hasTashkeel: true,
    mixedStringSample: "Pure Pets بيور بيتس - رعاية بيطرية",
    measuredMetrics: {
      nativeMeasured: true,
      xHeightRatio: 1.10,
    },
  });

  assert.equal(result.valid, true);
  assert.equal(result.fontConfiguration.arabic.calibratedPointSize, 18.7);
  assert.equal(result.hazards.length, 0);

  // Insufficient line height with Tashkeel
  const tight = calibrateOpticalTypography({
    nominalPointSize: 17,
    lineHeightMultiplier: 1.2,
    hasTashkeel: true,
    mixedStringSample: "بيور بيتس",
  });
  assert.ok(tight.hazards.some((h) => h.kind === "potential-tashkeel-clipping-risk"));
});

test("FONT-01 through FONT-05: Typography input validation and false warning elimination", () => {
  // FONT-01: Empty input gives NO_TEXT_SAMPLE with no Arabic collision claim
  const empty = calibrateOpticalTypography({});
  assert.equal(empty.valid, true);
  assert.equal(empty.typographicVerdict, "NO_TEXT_SAMPLE");
  assert.equal(empty.hazards.length, 0);

  // FONT-02: Latin-only text produces no Arabic-specific warning
  const latinOnly = calibrateOpticalTypography({
    mixedStringSample: "Hello world",
    nominalPointSize: 17,
    lineHeightMultiplier: 1.25,
  });
  assert.equal(latinOnly.typographicVerdict, "LATIN_ONLY_SAMPLE");
  assert.equal(latinOnly.hazards.length, 0);

  // FONT-04: Negative line height multiplier rejected
  const negLine = calibrateOpticalTypography({
    mixedStringSample: "مرحبًا",
    nominalPointSize: 17,
    lineHeightMultiplier: -1,
  });
  assert.equal(negLine.valid, false);

  // FONT-05: NaN point size rejected
  const nanSize = calibrateOpticalTypography({
    mixedStringSample: "العربية",
    nominalPointSize: NaN,
    lineHeightMultiplier: 1.4,
  });
  assert.equal(nanSize.valid, false);
});

test("V10 Dynamic Type Stress Engine detects horizontal clipping and touch target gaps", () => {
  const result = stressDynamicTypeReflow({
    container: {
      id: "action-button-row",
      orientation: "horizontal",
      availableWidthPt: 390,
      elements: [
        { id: "cancel-btn", type: "button", baseWidthPt: 160, baseHeightPt: 50, isInteractive: true },
        { id: "confirm-btn", type: "button", baseWidthPt: 200, baseHeightPt: 50, isInteractive: true },
      ],
    },
  });

  assert.equal(result.accessibilityComplianceVerdict, "REFLOW_ARCHITECTURE_REQUIRED");
  assert.ok(result.hazards.some((h) => h.kind === "horizontal-stack-text-clipping"));
  assert.ok(result.reflowStrategyRecommendation.includes("ViewThatFits"));

  // Interactive element with sub-44pt touch target
  const subTouch = stressDynamicTypeReflow({
    container: {
      id: "icon-toolbar",
      orientation: "vertical",
      availableWidthPt: 390,
      elements: [
        { id: "tiny-filter", type: "icon", baseWidthPt: 20, baseHeightPt: 24, isInteractive: true },
      ],
    },
  });
  assert.ok(subTouch.hazards.some((h) => h.kind === "sub-minimum-touch-target"));
});

test("AX-01 through AX-04: Dynamic Type stress geometry and target boundaries", () => {
  // AX-01: 10x80 touch target fails 44x44 minimum on width
  const thinControl = stressDynamicTypeReflow({
    container: {
      id: "thin-row",
      elements: [
        { id: "thin-btn", type: "button", baseWidthPt: 10, baseHeightPt: 80, isInteractive: true },
      ],
    },
  });
  assert.ok(thinControl.hazards.some((h) => h.kind === "sub-minimum-touch-target"));

  // AX-02: Negative width rejected
  const negWidth = stressDynamicTypeReflow({
    container: {
      id: "invalid-row",
      elements: [
        { id: "bad-btn", type: "button", baseWidthPt: -300, baseHeightPt: 50 },
      ],
    },
  });
  assert.equal(negWidth.valid, false);

  // AX-04: 20pt icon with 44x44 hit target passes
  const iconWithHitTarget = stressDynamicTypeReflow({
    container: {
      id: "icon-row",
      elements: [
        { id: "icon", type: "icon", baseWidthPt: 20, baseHeightPt: 20, hitTargetWidthPt: 44, hitTargetHeightPt: 44, isInteractive: true },
      ],
    },
  });
  assert.equal(iconWithHitTarget.hazards.some((h) => h.kind === "sub-minimum-touch-target"), false);
});

test("V10 Studio Materials validates Metal shader bindings and accessibility fallbacks", () => {
  const validMaterial = validateStudioMaterial({
    material: {
      id: "quartz-specular-blur",
      name: "Quartz Specular Optical Blur",
      shaderFile: "QuartzBlur.metal",
      metalFunction: "quartzOpticalSurface",
      parameters: { refraction: 1.4, specularIntensity: 0.8 },
      fallbackStyle: "regularMaterial",
      reduceTransparencyEquivalent: "solidBackground",
      gpuPerformanceBudgetMs: 1.8,
    },
  });

  assert.equal(validMaterial.valid, true);
  assert.equal(validMaterial.materialVerdict, "MATERIAL_SPEC_VALID");
  assert.equal(validMaterial.compilationStatus, "COMPILATION_UNVERIFIED");
  assert.equal(validMaterial.performanceStatus, "PERFORMANCE_UNVERIFIED");
  assert.equal(validMaterial.targetCertified, false);

  // Invalid shader extension
  const invalid = validateStudioMaterial({
    material: {
      id: "broken-shader",
      name: "Broken Shader",
      shaderFile: "QuartzBlur.txt",
      metalFunction: "entry",
      fallbackStyle: "thinMaterial",
      reduceTransparencyEquivalent: "solidBackground",
      gpuPerformanceBudgetMs: 2.0,
    },
  });
  assert.equal(invalid.valid, false);
  assert.ok(invalid.hazards.some((h) => h.kind === "invalid-metal-shader-extension"));
});

test("BRAND-01: Brand brief structural validity separated from independent authority", () => {
  const brief = {
    brandName: "Pure Pets",
    brandSystem: "pure-pets",
    tokenAuthority: "PPDesignTokens",
    logoAuthority: "Approved Pure Pets asset catalog",
    evidence: [{ id: "pp-source", locator: "PPDesignTokens.swift", observation: "Current semantic token authority" }],
    localeOrder: ["ar", "en"],
    colorRoles: [
      { role: "primaryAction", token: "ppPrimary", sourceEvidenceId: "pp-source" },
      { role: "pressedAction", token: "ppPressedAction", sourceEvidenceId: "pp-source" },
      { role: "premiumAccent", token: "ppPremiumAccent", sourceEvidenceId: "pp-source" },
      { role: "background", token: "ppBackground", sourceEvidenceId: "pp-source" },
      { role: "surface", token: "ppSurface", sourceEvidenceId: "pp-source" },
      { role: "primaryText", token: "ppTextPrimary", sourceEvidenceId: "pp-source" },
      { role: "secondaryText", token: "ppTextSecondary", sourceEvidenceId: "pp-source" },
    ],
    logoUse: {
      assetSource: "Approved asset catalog",
      placementPurpose: "Navigation identity",
      clearSpace: "Standard clear space",
      sourceEvidenceId: "pp-source",
      reconstructionForbidden: true,
      prohibited: ["tracing", "redrawing", "lookalike marks"],
    },
  };
  const result = validateBrandBrief(brief);
  assert.equal(result.valid, true);
  assert.equal(result.brandBriefStructureValid, true);
  assert.equal(result.brandAuthorityResolved, false);
  assert.equal(result.tokenValuesVerified, false);
  assert.equal(result.approvedLogoVerified, false);
  assert.equal(result.brandReadyForImplementation, false);
});
