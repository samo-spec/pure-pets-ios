// SwiftyMax LUMA — Dynamic Type Reflow & Spatial Container Stress Engine
// Applies bounded LUMA stress scale factors across 12 Dynamic Type categories.
// These are geometry approximations, not Apple's per-font UIKit/SwiftUI metrics or rendered-device proof.

import { isRecord } from "../evidence/primitives.mjs";

export const DYNAMIC_TYPE_STRESS_CLASSIFICATION = "ACCESSIBILITY_SPATIAL_REFLOW_STRESS";

const DYNAMIC_TYPE_SCALES = Object.freeze({
  xSmall: 0.82,
  small: 0.88,
  medium: 0.94,
  large: 1.00, // Default
  xLarge: 1.12,
  xxLarge: 1.24,
  xxxLarge: 1.35,
  accessibility1: 1.60, // AX1
  accessibility2: 1.90, // AX2
  accessibility3: 2.35, // AX3
  accessibility4: 2.75, // AX4
  accessibility5: 3.10, // AX5
});

/**
 * Simulates container reflow across Dynamic Type scale factors.
 * @param {{
 *   container?: {
 *     id?: string,
 *     orientation?: "horizontal" | "vertical" | "adaptive",
 *     availableWidthPt?: number,
 *     spacingPt?: number, spacing?: number, horizontalPaddingPt?: number, verticalPaddingPt?: number,
 *     availableHeightPt?: number,
 *     elements?: Array<{
 *       id?: string,
 *       type?: "text" | "button" | "icon" | "input",
 *       baseWidthPt?: number,
 *       baseHeightPt?: number,
 *       hitTargetWidthPt?: number,
 *       hitTargetHeightPt?: number,
 *       numberOfLines?: number,
 *       isInteractive?: boolean
 *     }>
 *   }
 * }} [options]
 */
export function stressDynamicTypeReflow({ container } = {}) {
  const errors = [];
  if (!isRecord(container)) return { valid: false, targetCertified: false, errors: ["container object required"] };

  const { id, orientation = "horizontal", availableWidthPt: viewport = 390, availableHeightPt, elements,
    spacingPt = container.spacing ?? 0, horizontalPaddingPt = 0, verticalPaddingPt = 0 } = container;
  if (![spacingPt,horizontalPaddingPt,verticalPaddingPt].every(n=>Number.isFinite(n) && n>=0 && n<=2000)
      || (container.spacing !== undefined && container.spacing!==spacingPt)
      || typeof viewport !== "number" || viewport <= 2*horizontalPaddingPt) {
    return {valid:false,targetCertified:false,errors:["Invalid stack spacing, padding or width"]};
  }
  const availableWidthPt = viewport - 2*horizontalPaddingPt;
  if (!id || typeof id !== "string") errors.push("container.id is required");
  if (!["horizontal", "vertical", "adaptive"].includes(orientation)) errors.push("invalid container.orientation");
  if (availableHeightPt !== undefined && (typeof availableHeightPt !== "number" ||
    !Number.isFinite(availableHeightPt) || availableHeightPt < 44 || availableHeightPt > 4000)) {
    errors.push("availableHeightPt must be a finite viewport height (44..4000) when provided");
  }
  if (!Array.isArray(elements) || elements.length === 0 || elements.length > 128) errors.push("container.elements must contain 1..128 elements");
  if (!Number.isFinite(viewport) || viewport < 100 || viewport > 2000) {
    errors.push("availableWidthPt must be realistic finite viewport width in points (100..2000)");
  }

  if (Array.isArray(elements)) {
    const elementIds = new Set();
    for (const [idx, el] of elements.entries()) {
      if (!isRecord(el)) {
        errors.push(`element[${idx}] must be an object`);
        continue;
      }
      if (typeof el.id !== "string" || el.id.trim().length < 1 || el.id.length > 128) {
        errors.push(`element[${idx}] id must be a bounded non-empty string`);
      } else if (elementIds.has(el.id)) {
        errors.push(`element[${idx}] id must be unique`);
      } else {
        elementIds.add(el.id);
      }
      if (!["text", "button", "icon", "input"].includes(el.type)) {
        errors.push(`element[${idx}] type must be text, button, icon, or input`);
      }
      if (el.isInteractive !== undefined && typeof el.isInteractive !== "boolean") {
        errors.push(`element[${idx}] isInteractive must be boolean when provided`);
      }
      if (typeof el.baseWidthPt !== "number" || !Number.isFinite(el.baseWidthPt) || el.baseWidthPt <= 0 || el.baseWidthPt > 4000) {
        errors.push(`element[${idx}] baseWidthPt must be a positive finite number no greater than 4000`);
      }
      if (typeof el.baseHeightPt !== "number" || !Number.isFinite(el.baseHeightPt) || el.baseHeightPt <= 0 || el.baseHeightPt > 4000) {
        errors.push(`element[${idx}] baseHeightPt must be a positive finite number no greater than 4000`);
      }
      if (el.hitTargetWidthPt !== undefined && (typeof el.hitTargetWidthPt !== "number" || !Number.isFinite(el.hitTargetWidthPt) || el.hitTargetWidthPt <= 0 || el.hitTargetWidthPt > 4000)) {
        errors.push(`element[${idx}] hitTargetWidthPt must be a positive finite number no greater than 4000 when provided`);
      }
      if (el.hitTargetHeightPt !== undefined && (typeof el.hitTargetHeightPt !== "number" || !Number.isFinite(el.hitTargetHeightPt) || el.hitTargetHeightPt <= 0 || el.hitTargetHeightPt > 4000)) {
        errors.push(`element[${idx}] hitTargetHeightPt must be a positive finite number no greater than 4000 when provided`);
      }
      if (el.numberOfLines !== undefined && (!Number.isInteger(el.numberOfLines) || el.numberOfLines < 1 || el.numberOfLines > 100)) {
        errors.push(`element[${idx}] numberOfLines must be an integer from 1 to 100 when provided`);
      }
    }
  }

  if (errors.length > 0) return { valid: false, targetCertified: false, errors };

  const results = {};
  const hazards = [];

  for (const [sizeName, scale] of Object.entries(DYNAMIC_TYPE_SCALES)) {
    const isAccessibility = sizeName.startsWith("accessibility");
    const gap = spacingPt * Math.max(0, elements.length - 1);
    let totalRowWidth = gap;
    let totalColumnHeight = gap;
    let maxElementHeight = 0;
    const elementStatuses = [];

    for (const el of elements) {
      const isText = el.type === "text" || el.type === "button" || el.type === "input";
      const scaledWidth = isText ? el.baseWidthPt * scale : el.baseWidthPt;
      let scaledHeight = isText ? el.baseHeightPt * scale : el.baseHeightPt;

      // Handle multi-line wrapping if numberOfLines allows
      if (el.numberOfLines && el.numberOfLines > 1 && scaledWidth > availableWidthPt) {
        const linesNeeded = Math.ceil(scaledWidth / availableWidthPt);
        const actualLines = Math.min(linesNeeded, el.numberOfLines);
        scaledHeight = el.baseHeightPt * actualLines * scale;
        if (linesNeeded > el.numberOfLines) {
          hazards.push({
            size: sizeName,
            elementId: el.id,
            kind: "multiline-text-truncation",
            severity: "medium",
            observation: `Text element ${el.id} requires ${linesNeeded} lines but numberOfLines is capped at ${el.numberOfLines} at ${sizeName}. Text will truncate.`,
          });
        }
      }

      const effectiveWidth = el.numberOfLines > 1 ? Math.min(scaledWidth, availableWidthPt) : scaledWidth;
      totalRowWidth += effectiveWidth;
      totalColumnHeight += scaledHeight;
      if (scaledHeight > maxElementHeight) maxElementHeight = scaledHeight;
      if (effectiveWidth > availableWidthPt && orientation !== "horizontal") {
        hazards.push({
          size: sizeName,
          elementId: el.id,
          kind: "single-element-horizontal-clipping",
          severity: "high",
          observation: "Element " + el.id + " exceeds the " + availableWidthPt +
            "pt available width in a " + orientation + " container at " + sizeName + ".",
        });
      }

      // 44x44pt Apple HIG touch target check on both width AND height
      const targetW = el.hitTargetWidthPt ?? effectiveWidth;
      const targetH = el.hitTargetHeightPt ?? scaledHeight;
      const touchTargetOk = !el.isInteractive || (targetW >= 44 && targetH >= 44);

      if (el.isInteractive && !touchTargetOk) {
        hazards.push({
          size: sizeName,
          elementId: el.id,
          kind: "sub-minimum-touch-target",
          severity: "high",
          observation: `Interactive element ${el.id} touch target (${targetW.toFixed(1)}x${targetH.toFixed(1)}pt) is below Apple HIG 44x44pt minimum at ${sizeName}.`,
        });
      }

      elementStatuses.push({
        id: el.id,
        scaledWidth: Math.round(scaledWidth * 10) / 10,
        displayedWidth: Math.round(effectiveWidth * 10) / 10,
        scaledHeight: Math.round(scaledHeight * 10) / 10,
        effectiveTouchTarget: el.isInteractive ? { width: Math.round(targetW * 10) / 10, height: Math.round(targetH * 10) / 10 } : null,
        touchTargetOk,
      });
    }

    const overflow = totalRowWidth > availableWidthPt;
    // Detect reflow need at ALL categories when container is horizontal and row overflows
    const reflowRequired = orientation !== "vertical" && overflow;

    if (reflowRequired) {
      hazards.push({
        size: sizeName,
        kind: "horizontal-stack-text-clipping",
        severity: "high",
        observation: `Horizontal stack width (${totalRowWidth.toFixed(1)}pt) exceeds available width (${availableWidthPt}pt) at ${sizeName}. Container must reflow to vertical stack (ViewThatFits or dynamic type branch).`,
      });
    }

    const requiredHeightPt = 2*verticalPaddingPt + (orientation === "vertical" || (orientation === "adaptive" && reflowRequired)
      ? totalColumnHeight : maxElementHeight);
    if (availableHeightPt !== undefined && requiredHeightPt > availableHeightPt) {
      hazards.push({
        size: sizeName,
        kind: "container-height-overflow",
        severity: "high",
        observation: "Computed layout height exceeds the available height at " + sizeName +
          "; vertical scrolling or a different layout requires actual verification.",
      });
    }

    results[sizeName] = {
      scale,
      isAccessibility,
      totalHorizontalWidthPt: Math.round((totalRowWidth + 2*horizontalPaddingPt) * 10) / 10,
      maxHeightPt: Math.round(maxElementHeight * 10) / 10,
      requiredHeightPt: Math.round(requiredHeightPt * 10) / 10,
      fitsHeight: availableHeightPt === undefined ? null : requiredHeightPt <= availableHeightPt,
      fitsInSingleRow: !overflow,
      reflowToVerticalRequired: reflowRequired,
      elements: elementStatuses,
    };
  }

  const passed = hazards.filter((h) => h.severity === "high").length === 0;

  return {
    valid: true,
    evaluationStatus: passed ? "COMPUTED_WITH_LIMITATIONS" : "REFLOW_REQUIRED",
    evidenceLevel: "DECLARED",
    scaleProfile: "LUMA_APPROXIMATE_STRESS_FACTORS_NOT_NATIVE_UIKIT_METRICS",
    nativeTypographyMetricsVerified: false,
    containerId: id,
    configuredOrientation: orientation,
    viewportWidthPt: viewport,
    contentWidthPt: availableWidthPt, spacingPt, horizontalPaddingPt, verticalPaddingPt,
    viewportHeightPt: availableHeightPt ?? null,
    scaleEvaluations: results,
    hazards,
    reflowStrategyRecommendation:
      hazards.some((h) => h.kind === "horizontal-stack-text-clipping")
        ? `
ViewThatFits(in: .horizontal) {
    HStack(spacing: PPSpaceBase) { /* normal layout */ }
    VStack(alignment: .leading, spacing: PPSpaceBase) { /* reflowed accessibility layout */ }
}
`
        : "Modeled width and targets have no detected hazards; rendered layout and focus remain unverified.",
    accessibilityComplianceVerdict: passed ? "GEOMETRY_CHECKS_PASSED_RENDER_UNVERIFIED" : "REFLOW_ARCHITECTURE_REQUIRED",
    targetCertified: false,
    limitations: [
      "Scale factors are bounded stress approximations, not exact per-font Apple Dynamic Type metrics.",
      "The model does not shape real localized text, calculate glyph advances, or render UIKit/SwiftUI views.",
      "Touch-target declarations are caller supplied; VoiceOver focus and physical hit testing remain unverified.",
    ],
    errors: [],
  };
}
