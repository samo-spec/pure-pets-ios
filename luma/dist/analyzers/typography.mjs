// SwiftyMax LUMA — Optical Arabic-Latin Typographic Grid & Baseline Calibrator
// Resolves mixed bidirectional optical x-height disparity, diacritic mark collisions, and baseline alignment.
// Replaces unmeasured universal magic constants with measured metrics and honest unverified states.

export const TYPOGRAPHY_CALIBRATOR_CLASSIFICATION = "OPTICAL_TYPOGRAPHIC_GRID_ANALYZER";

const ARABIC_UNICODE_RANGE = /[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]/u;
const TASHKEEL_RANGE = /[\u064B-\u065F\u0670]/u;

/**
 * Calibrates optical typographic parity between Arabic and Latin scripts.
 * @param {{
 *   latinFont?: string,
 *   arabicFont?: string,
 *   nominalPointSize?: number,
 *   arabicPointSize?: number | null,
 *   lineHeightMultiplier?: number,
 *   hasTashkeel?: boolean,
 *   mixedStringSample?: string,
 *   measuredMetrics?: {
 *     xHeightRatio?: number,
 *     arabicAscentDescent?: number,
 *     measuredLineHeightPt?: number,
 *     baselineOffsetPt?: number,
 *     nativeMeasured?: boolean,
 *     source?: string
 *   } | null,
 *   textStyle?: string,
 *   contentSizeCategory?: string
 * }} [options]
 */
export function calibrateOpticalTypography({
  latinFont = "SF Pro",
  arabicFont = "SF Arabic",
  nominalPointSize = 17,
  arabicPointSize = null,
  lineHeightMultiplier = 1.25,
  hasTashkeel = false,
  mixedStringSample = "",
  measuredMetrics = null,
  textStyle = "body",
  contentSizeCategory = "large",
} = {}) {
  const errors = [];
  const SWIFTUI_STYLES = new Set(["largeTitle", "title", "title2", "title3", "headline",
    "subheadline", "body", "callout", "footnote", "caption", "caption2"]);
  if (!SWIFTUI_STYLES.has(textStyle)) errors.push("textStyle must be a supported SwiftUI Font text style");
  if (typeof latinFont !== "string" || latinFont.trim().length < 1 || latinFont.length > 128) {
    errors.push("latinFont must be a bounded non-empty font name");
  }
  if (typeof arabicFont !== "string" || arabicFont.trim().length < 1 || arabicFont.length > 128) {
    errors.push("arabicFont must be a bounded non-empty font name");
  }
  if (typeof contentSizeCategory !== "string" || contentSizeCategory.trim().length < 1 || contentSizeCategory.length > 64) {
    errors.push("contentSizeCategory must be a bounded non-empty category name");
  }
  if (typeof hasTashkeel !== "boolean") errors.push("hasTashkeel must be an explicit boolean");
  if (mixedStringSample !== undefined && (typeof mixedStringSample !== "string" || mixedStringSample.length > 4096)) {
    errors.push("mixedStringSample must be a string of at most 4096 characters");
  }
  if (measuredMetrics !== null && measuredMetrics !== undefined) {
    if (typeof measuredMetrics !== "object" || Array.isArray(measuredMetrics)) {
      errors.push("measuredMetrics must be a structured object");
    } else {
      const ratio = measuredMetrics.xHeightRatio;
      if (ratio !== undefined && (typeof ratio !== "number" || !Number.isFinite(ratio) ||
        ratio < 0.5 || ratio > 2)) {
        errors.push("measuredMetrics.xHeightRatio must be a finite plausible positive ratio (0.5..2)");
      }
      for (const key of ["arabicAscentDescent", "measuredLineHeightPt"]) {
        const v = measuredMetrics[key];
        if (v !== undefined && (typeof v !== "number" || !Number.isFinite(v) || v <= 0 || v > 500)) {
          errors.push("measuredMetrics." + key + " must be a positive finite point measurement");
        }
      }
      if (measuredMetrics.baselineOffsetPt !== undefined && (!Number.isFinite(measuredMetrics.baselineOffsetPt) ||
        Math.abs(measuredMetrics.baselineOffsetPt) > 50)) {
        errors.push("measuredMetrics.baselineOffsetPt must be finite and within plausible bounds");
      }
      if (ratio !== undefined && Number.isFinite(nominalPointSize) &&
        (nominalPointSize * ratio < 6 || nominalPointSize * ratio > 120)) {
        errors.push("measuredMetrics.xHeightRatio produces an invalid calibrated point size");
      }
    }
  }

  if (
    typeof nominalPointSize !== "number" ||
    !Number.isFinite(nominalPointSize) ||
    nominalPointSize < 6 ||
    nominalPointSize > 120
  ) {
    errors.push("nominalPointSize must be a realistic finite font size in points (6..120)");
  }

  if (
    typeof lineHeightMultiplier !== "number" ||
    !Number.isFinite(lineHeightMultiplier) ||
    lineHeightMultiplier <= 0.5 ||
    lineHeightMultiplier > 5.0
  ) {
    errors.push("lineHeightMultiplier must be a realistic positive finite number (0.5..5.0)");
  }

  if (
    arabicPointSize !== null &&
    arabicPointSize !== undefined &&
    (typeof arabicPointSize !== "number" ||
      !Number.isFinite(arabicPointSize) ||
      arabicPointSize < 6 ||
      arabicPointSize > 120)
  ) {
    errors.push("arabicPointSize must be a realistic finite font size in points (6..120) when provided");
  }

  if (errors.length > 0) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      targetCertified: false,
      hazards: [],
      errors,
    };
  }

  const sampleText = typeof mixedStringSample === "string" ? mixedStringSample.trim() : "";
  const hasArabic = ARABIC_UNICODE_RANGE.test(sampleText);
  const sampleHasTashkeel = hasTashkeel || TASHKEEL_RANGE.test(sampleText);

  // If no text sample is provided at all and no explicit tashkeel flag, return insufficient evidence without false warnings
  if (sampleText.length === 0 && !hasTashkeel) {
    return {
      valid: true,
      evaluationStatus: "INSUFFICIENT_EVIDENCE",
      evidenceLevel: "DECLARED",
      reason: "NO_TEXT_SAMPLE",
      fontConfiguration: {
        latin: { name: latinFont, pointSize: nominalPointSize },
        arabic: { name: arabicFont, pointSize: nominalPointSize, measurementStatus: "MEASUREMENT_REQUIRED" },
      },
      lineHeightCalibration: {
        currentMultiplier: lineHeightMultiplier,
        currentLineHeightPt: Math.round(nominalPointSize * lineHeightMultiplier * 10) / 10,
        tashkeelPresent: false,
      },
      hazards: [],
      typographicVerdict: "NO_TEXT_SAMPLE",
      targetCertified: false,
      errors: [],
    };
  }

  // Latin-only sample: do not emit Arabic-specific collision or disparity warnings
  if (!hasArabic && !hasTashkeel) {
    return {
      valid: true,
      evaluationStatus: "COMPUTED_WITH_LIMITATIONS",
      evidenceLevel: "DECLARED",
      script: "latin-only",
      fontConfiguration: {
        latin: { name: latinFont, pointSize: nominalPointSize },
        arabic: null,
      },
      lineHeightCalibration: {
        currentMultiplier: lineHeightMultiplier,
        currentLineHeightPt: Math.round(nominalPointSize * lineHeightMultiplier * 10) / 10,
        tashkeelPresent: false,
      },
      hazards: [],
      typographicVerdict: "LATIN_ONLY_SAMPLE",
      targetCertified: false,
      errors: [],
    };
  }

  // Arabic or mixed Arabic-Latin text is present
  // Caller-supplied metrics remain UNVERIFIED even when nativeMeasured is true.
  // Renderer/device provenance must be established by an independent evidence verifier.
  const measuredRatio = measuredMetrics && Number.isFinite(measuredMetrics.xHeightRatio)
    ? measuredMetrics.xHeightRatio
    : null;

  // Caller-declared metrics can inform a provisional size only; no native measurement is trusted here.
  const recommendedArabicPointSize = measuredRatio
    ? Math.round(nominalPointSize * measuredRatio * 10) / 10
    : (arabicPointSize ?? nominalPointSize);

  // Minimum safe line height multiplier when Tashkeel marks are present
  const minimumSafeMultiplier = sampleHasTashkeel ? 1.35 : 1.25;
  const currentLineHeightPt = Math.round(nominalPointSize * lineHeightMultiplier * 10) / 10;
  const recommendedLineHeightPt = Math.round(recommendedArabicPointSize * minimumSafeMultiplier * 10) / 10;

  const hazards = [];

  // Tashkeel clipping risk (only if tashkeel is present)
  if (sampleHasTashkeel && lineHeightMultiplier < minimumSafeMultiplier) {
    hazards.push({
      kind: "potential-tashkeel-clipping-risk",
      severity: "medium",
      observation: `Line height multiplier (${lineHeightMultiplier}) is below recommended bound (${minimumSafeMultiplier}) for text with diacritical marks (tashkeel). Requires Core Text measured line metrics.`,
    });
  }

  const evaluationStatus = measuredRatio === null ? "INSUFFICIENT_EVIDENCE" : "COMPUTED_WITH_LIMITATIONS";
  const evidenceLevel = "DECLARED";
  const typographicVerdict = hazards.length === 0 ? "MEASUREMENT_RECOMMENDED" : "OPTICAL_ADJUSTMENT_REQUIRED";

  return {
    valid: true,
    evaluationStatus,
    evidenceLevel,
    fontConfiguration: {
      latin: { name: latinFont, pointSize: nominalPointSize, textStyle, contentSizeCategory },
      arabic: {
        name: arabicFont,
        nominalPointSize,
        calibratedPointSize: recommendedArabicPointSize,
        opticalScaleFactor: null,
        baselineOffsetPt: null,
        measurementStatus: "MEASUREMENT_REQUIRED",
      },
    },
    lineHeightCalibration: {
      currentMultiplier: lineHeightMultiplier,
      currentLineHeightPt,
      minimumSafeMultiplier,
      recommendedLineHeightPt,
      tashkeelPresent: sampleHasTashkeel,
      nativeLineBoundsVerified: false,
    },
    swiftUIImplementationGuidance: `
// LUMA bounded, advisory SwiftUI typography guidance (NOT optical certification)
// Use localized content and scoped Unicode isolates for mixed identifiers/currency.
Text(mixedCopy)
    .font(.${textStyle})
    .lineSpacing(${Math.max(0, Math.round((recommendedLineHeightPt - recommendedArabicPointSize) * 10) / 10)})
`,
    hazards,
    typographicVerdict,
    targetCertified: false,
    errors: [],
  };
}
