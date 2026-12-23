// SwiftyMax LUMA — Perceptual Vector-Space Chroma & Oklab Harmonizer
// Implements Björn Ottosson's Oklab color space conversion and WCAG AAA perceptual contrast.
// Evaluates palette harmony, hue angle separation, and dark/light mode balance.
// Requires token coverage before evaluating harmony.

import { isRecord } from "../evidence/primitives.mjs";

export const CHROMA_HARMONIZER_CLASSIFICATION = "PERCEPTUAL_COLOR_SPACE_ANALYZER";

const ESSENTIAL_TOKENS = Object.freeze(["ppBackground", "ppTextPrimary"]);
const REQUIRED_SEMANTIC_TOKENS = Object.freeze(["ppBackground", "ppTextPrimary", "ppPrimary", "ppSurface", "ppTextSecondary", "ppDestructive"]);

function srgbToLinear(c) {
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

function parseHex(hex) {
  if (typeof hex !== "string") return null;
  const match = /^#?([0-9a-f]{6})$/iu.exec(hex.trim());
  if (!match) return null;
  const clean = match[1];
  return {
    r: Number.parseInt(clean.slice(0, 2), 16) / 255,
    g: Number.parseInt(clean.slice(2, 4), 16) / 255,
    b: Number.parseInt(clean.slice(4, 6), 16) / 255,
  };
}

function assertRgb(rgb, label = "RGB color") {
  if (!isRecord(rgb) || ["r", "g", "b"].some((channel) =>
    typeof rgb[channel] !== "number" || !Number.isFinite(rgb[channel]) || rgb[channel] < 0 || rgb[channel] > 1)) {
    throw new TypeError(`${label} must contain finite sRGB channels in the 0..1 range`);
  }
}

/**
 * Converts sRGB [0, 1] to Oklab coordinates (L, a, b).
 */
export function rgbToOklab(rgb) {
  assertRgb(rgb);
  const { r, g, b } = rgb;
  const rLin = srgbToLinear(r);
  const gLin = srgbToLinear(g);
  const bLin = srgbToLinear(b);

  const l = 0.4122214708 * rLin + 0.5363325363 * gLin + 0.0514459929 * bLin;
  const m = 0.2119034982 * rLin + 0.6806995451 * gLin + 0.1073969566 * bLin;
  const s = 0.0883024619 * rLin + 0.2817188376 * gLin + 0.6299787005 * bLin;

  const lRoot = Math.cbrt(l);
  const mRoot = Math.cbrt(m);
  const sRoot = Math.cbrt(s);

  const L = 0.2104542553 * lRoot + 0.793617785 * mRoot - 0.0040720468 * sRoot;
  const a = 1.9779984951 * lRoot - 2.428592205 * mRoot + 0.4505937099 * sRoot;
  const b_coord = 0.0259040371 * lRoot + 0.7827717662 * mRoot - 0.808675766 * sRoot;

  const chroma = Math.sqrt(a * a + b_coord * b_coord);
  let hue = (Math.atan2(b_coord, a) * 180) / Math.PI;
  if (hue < 0) hue += 360;

  return {
    L: Math.round(L * 1000) / 1000,
    a: Math.round(a * 1000) / 1000,
    b: Math.round(b_coord * 1000) / 1000,
    chroma: Math.round(chroma * 1000) / 1000,
    hue: Math.round(hue * 10) / 10,
  };
}

export function relativeLuminance(rgb) {
  assertRgb(rgb);
  const { r, g, b } = rgb;
  return 0.2126 * srgbToLinear(r) + 0.7152 * srgbToLinear(g) + 0.0722 * srgbToLinear(b);
}

export function contrastRatio(rgb1, rgb2) {
  assertRgb(rgb1, "first RGB color");
  assertRgb(rgb2, "second RGB color");
  const l1 = relativeLuminance(rgb1);
  const l2 = relativeLuminance(rgb2);
  const lighter = Math.max(l1, l2);
  const darker = Math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

/**
 * Harmonizes and verifies a semantic color palette.
 * @param {{
 *   palette?: Record<string, string>,
 *   roleBindings?: Record<string, {token:string,source:string}>,
 *   mode?: "light" | "dark" | "adaptive"
 * }} [options]
 */
export function harmonizePerceptualChroma({ palette, mode = "adaptive", roleBindings = {} } = {}) {
  const errors = [];
  if (!["light", "dark", "adaptive"].includes(mode)) errors.push("mode must be light, dark, or adaptive");
  if (!isRecord(palette)) return { valid: false, targetCertified: false, errors: ["palette record is required"] };

  // Error and destructive actions have different meanings. Share a color only on explicit evidence.
  if (!isRecord(roleBindings)) return {valid:false, targetCertified:false, errors:["Invalid role bindings"]};
  const resolvedRoles = [];
  palette = {...palette};
  for (const [role, binding] of Object.entries(roleBindings)) {
    if (!REQUIRED_SEMANTIC_TOKENS.includes(role) || !isRecord(binding) ||
        typeof binding.token !== "string" || !Object.hasOwn(palette, binding.token) ||
        typeof binding.source !== "string" || !binding.source.trim() || binding.source.length > 512 ||
        (Object.hasOwn(palette, role) && palette[role] !== palette[binding.token])) {
      errors.push("Missing or conflicting token source for " + role);
      continue;
    }
    palette[role] = palette[binding.token];
    resolvedRoles.push({role, token:binding.token, source:binding.source, authorityVerified:false});
  }
  const parsed = Object.create(null);
  const oklab = Object.create(null);

  for (const [key, hex] of Object.entries(palette)) {
    const rgb = parseHex(hex);
    if (!rgb) {
      errors.push(`invalid hex code for token ${key}: ${hex}`);
      continue;
    }
    parsed[key] = rgb;
    oklab[key] = rgbToOklab(rgb);
  }

  if (errors.length > 0) return { valid: false, targetCertified: false, errors };

  const verifiedTokens = Object.keys(parsed);
  const missingEssential = ESSENTIAL_TOKENS.filter((tok) => !parsed[tok]);
  const missingSemantic = REQUIRED_SEMANTIC_TOKENS.filter((tok) => !parsed[tok]);

  // Fail closed if palette is empty or missing essential contrast pairs
  if (verifiedTokens.length === 0 || missingEssential.length > 0) {
    const hazards = [
      {
        kind: "insufficient-semantic-palette-coverage",
        severity: "high",
        observation: `Palette lacks essential semantic tokens for contrast evaluation (${missingEssential.join(", ")}). Zero contrast checks performed.`,
      },
    ];
    return {
      valid: true,
      evaluationStatus: "INSUFFICIENT_EVIDENCE",
      evidenceLevel: "DECLARED",
      resolvedRoles,
      coverage: {
        required: [...REQUIRED_SEMANTIC_TOKENS],
        verified: verifiedTokens,
        missing: missingSemantic,
      },
      tokensAnalyzed: verifiedTokens.length,
      oklabCoordinates: oklab,
      contrastEvaluations: [],
      hazards,
      harmonicScore: 0,
      paletteVerdict: "INSUFFICIENT_PALETTE_COVERAGE",
      targetCertified: false,
      errors: [],
    };
  }

  const hazards = [];
  const checks = [];

  // Contrast: TextPrimary on Background
  if (parsed.ppBackground && parsed.ppTextPrimary) {
    const ratio = contrastRatio(parsed.ppBackground, parsed.ppTextPrimary);
    const passAAA = ratio >= 7.0;
    const passAA = ratio >= 4.5;
    checks.push({
      pair: "ppTextPrimary on ppBackground",
      contrastRatio: Math.round(ratio * 100) / 100,
      standard: passAAA ? "AAA" : passAA ? "AA" : "FAIL",
    });
    if (!passAA) {
      hazards.push({
        kind: "insufficient-text-contrast",
        severity: "high",
        observation: `ppTextPrimary contrast (${ratio.toFixed(2)}:1) fails WCAG AA minimum 4.5:1.`,
      });
    }
  }

  // Contrast: TextSecondary on Background
  if (parsed.ppBackground && parsed.ppTextSecondary) {
    const ratio = contrastRatio(parsed.ppBackground, parsed.ppTextSecondary);
    const pass = ratio >= 4.5;
    checks.push({
      pair: "ppTextSecondary on ppBackground",
      contrastRatio: Math.round(ratio * 100) / 100,
      standard: pass ? "AA" : "FAIL",
    });
    if (!pass) {
      hazards.push({
        kind: "insufficient-secondary-text-contrast",
        severity: "medium",
        observation: `ppTextSecondary contrast (${ratio.toFixed(2)}:1) is below 4.5:1.`,
      });
    }
  }

  // Hue is unstable for near-achromatic colors; do not infer action distinction from grey.
  if (oklab.ppPrimary && oklab.ppDestructive) {
    const minimumActionChroma = 0.02;
    if (oklab.ppPrimary.chroma < minimumActionChroma || oklab.ppDestructive.chroma < minimumActionChroma) {
      checks.push({
        pair: "ppPrimary vs ppDestructive hue separation",
        status: "INSUFFICIENT_CHROMA_FOR_HUE_COMPARISON",
      });
      hazards.push({
        kind: "insufficient-action-hue-chroma",
        severity: "medium",
        observation: "At least one action token is near-achromatic; hue separation is not a reliable distinction signal.",
      });
    } else {
      let diff = Math.abs(oklab.ppPrimary.hue - oklab.ppDestructive.hue);
      if (diff > 180) diff = 360 - diff;
      checks.push({
        pair: "ppPrimary vs ppDestructive hue separation",
        hueDifferenceDegrees: Math.round(diff * 10) / 10,
        status: diff >= 30 ? "HARMONIOUS_AND_DISTINCT" : "CONFUSABLE_HUE",
      });
      if (diff < 30) {
        hazards.push({
          kind: "confusable-action-hues",
          severity: "high",
          observation: `ppPrimary and ppDestructive hue difference (${diff.toFixed(1)}°) is below 30°. Consequential actions may be mistaken for destructive actions.`,
        });
      }
    }
  }

  // Mode appropriateness
  if (oklab.ppBackground) {
    const bgL = oklab.ppBackground.L;
    if (mode === "dark" && bgL > 0.3) {
      hazards.push({
        kind: "dark-mode-luminance-too-high",
        severity: "medium",
        observation: `Dark mode background lightness (${bgL.toFixed(2)}) should be <= 0.25 in Oklab.`,
      });
    } else if (mode === "light" && bgL < 0.85) {
      hazards.push({
        kind: "light-mode-luminance-too-low",
        severity: "medium",
        observation: `Light mode background lightness (${bgL.toFixed(2)}) should be >= 0.85 in Oklab.`,
      });
    }
  }

  if (missingSemantic.length > 0) {
    hazards.push({
      kind: "insufficient-semantic-palette-coverage",
      severity: "high",
      observation: "Missing required semantic roles: " + missingSemantic.join(", ") +
        ". Action distinctions and complete state contrast cannot be verified.",
    });
  }
  // Harmony, state contrast, and color-blind recognition cannot be inferred from hue distances.
  const harmonicScore = missingSemantic.length > 0 ? 0 : null;
  const paletteVerdict = missingSemantic.length > 0
    ? "INSUFFICIENT_PALETTE_COVERAGE"
    : hazards.length > 0
    ? "CHROMATIC_REVISION_REQUIRED"
    : "BASIC_CONTRAST_CHECKS_PASSED_HARMONY_UNVERIFIED";

  return {
    valid: true,
    resolvedRoles,
    evaluationStatus: missingSemantic.length > 0 ? "INSUFFICIENT_EVIDENCE" : "COMPUTED_WITH_LIMITATIONS",
    evidenceLevel: "MEASURED",
    coverage: {
      required: [...REQUIRED_SEMANTIC_TOKENS],
      verified: verifiedTokens,
      missing: missingSemantic,
      missingStates: ["disabled", "selected", "error", "high-contrast", "alternate-appearance"],
    },
    tokensAnalyzed: verifiedTokens.length,
    oklabCoordinates: oklab,
    contrastEvaluations: checks,
    hazards,
    harmonicScore,
    paletteVerdict,
    targetCertified: false,
    errors: [],
  };
}
