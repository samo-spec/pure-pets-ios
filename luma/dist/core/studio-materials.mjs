// SwiftyMax LUMA — Native Material & Metal Shader Studio Engine
// Validates GPU-accelerated tactile materials, Metal shader bindings, and graceful UIKit/SwiftUI fallbacks.
// Separates static specification validation from unverified hardware compilation and device frame-time proof.

import { isRecord, hasText } from "../evidence/primitives.mjs";

export const STUDIO_MATERIALS_CLASSIFICATION = "GPU_SHADER_MATERIAL_ENGINE";

export const APPROVED_NATIVE_MATERIALS = Object.freeze([
  "quartz-optical-refraction",
  "haptic-tactile-ripple",
  "specular-light-field",
  "frosted-translucent-blur",
  "solid-elevated-surface",
]);

/**
 * Validates a proposed native material or Metal shader implementation specification.
 * @param {{
 *   material?: {
 *     id?: string,
 *     name?: string,
 *     shaderFile?: string,
 *     metalFunction?: string,
 *     parameters?: Record<string, number>,
 *     fallbackStyle?: "ultraThinMaterial" | "thinMaterial" | "regularMaterial" | "solidBackground",
 *     reduceTransparencyEquivalent?: string,
 *     gpuPerformanceBudgetMs?: number
 *   },
 *   evidenceRoot?: string
 * }} [options]
 */
export function validateStudioMaterial({ material } = {}) {
  const errors = [];
  if (!isRecord(material)) return { valid: false, targetCertified: false, errors: ["material record required"] };

  const { id, name, shaderFile, metalFunction, fallbackStyle, reduceTransparencyEquivalent, gpuPerformanceBudgetMs } = material;
  const hasShaderFile = typeof shaderFile === "string" && shaderFile.length > 0;
  const hasMetalFunction = typeof metalFunction === "string" && metalFunction.length > 0;
  if (hasShaderFile !== hasMetalFunction) {
    errors.push("shaderFile and metalFunction must be supplied together");
  }

  if (!hasText(id, 256)) errors.push("material.id is required");
  if (!hasText(name, 256)) errors.push("material.name is required");
  if (!fallbackStyle || !["ultraThinMaterial", "thinMaterial", "regularMaterial", "solidBackground"].includes(fallbackStyle)) {
    errors.push("material.fallbackStyle must be a standard Apple material fallback");
  }
  if (!hasText(reduceTransparencyEquivalent, 256)) {
    errors.push("material.reduceTransparencyEquivalent is required for accessibility");
  }
  if (
    typeof gpuPerformanceBudgetMs !== "number" ||
    !Number.isFinite(gpuPerformanceBudgetMs) ||
    gpuPerformanceBudgetMs <= 0 ||
    gpuPerformanceBudgetMs > 8.0
  ) {
    errors.push("gpuPerformanceBudgetMs must be a realistic positive finite per-frame render time (0..8.0 ms)");
  }

  if (material.parameters !== undefined &&
    (!isRecord(material.parameters) || Object.keys(material.parameters).length > 32 ||
      Object.entries(material.parameters).some(([key, value]) =>
        !/^[A-Za-z_][A-Za-z0-9_]{0,63}$/u.test(key) || typeof value !== "number" || !Number.isFinite(value)))) {
    errors.push("material.parameters must contain at most 32 safely named finite numeric values");
  }
  if (errors.length > 0) return { valid: false, targetCertified: false, errors };

  const hasMetal = hasShaderFile && hasMetalFunction;
  const hazards = [];

  if (hasMetal && !/^[A-Za-z_][A-Za-z0-9_]*$/.test(metalFunction)) {
    hazards.push({
      kind: "invalid-metal-entry-point",
      severity: "high",
      observation: "metalFunction must be a valid Swift/Metal identifier, not executable code.",
    });
  }

  if (hasMetal && (shaderFile.startsWith("/") || shaderFile.split(/[\\/]/).some((segment) =>
    segment === "." || segment === "..") || !/^[A-Za-z0-9_./-]+$/.test(shaderFile))) {
    hazards.push({
      kind: "unsafe-metal-file-path",
      severity: "high",
      observation: "shaderFile must be a safe relative .metal resource path.",
    });
  }

  if (hasMetal && !shaderFile.endsWith(".metal")) {
    hazards.push({
      kind: "invalid-metal-shader-extension",
      severity: "high",
      observation: `shaderFile (${shaderFile}) must have .metal extension.`,
    });
  }

  const frameWindow120HzMs = 1000 / 120;
  const gpuBudgetFrameShareAt120Hz = gpuPerformanceBudgetMs / frameWindow120HzMs;
  if (gpuBudgetFrameShareAt120Hz > 0.25) {
    hazards.push({
      kind: "excessive-shader-rendering-budget",
      severity: "medium",
      observation: `Declared shader budget (${gpuPerformanceBudgetMs}ms) consumes ${(gpuBudgetFrameShareAt120Hz * 100).toFixed(1)}% of the 120Hz frame window; keep it at or below 2.08ms to stay within 25%.`,
    });
  }

  const specValid = hazards.filter((h) => h.severity === "high").length === 0;
  // Honest spec-only verdict: static spec validation never certifies compiler link or device frame-time
  const materialVerdict = specValid ? "MATERIAL_SPEC_VALID" : "REVISE_SHADER_PARAMETERS";
  const declaredParameterValues = Object.entries(material.parameters ?? {})
    .sort(([left], [right]) => left.localeCompare(right, "en"))
    .map(([, value]) => `.float(${value})`);
  const advisoryShaderArguments = [
    ".float2(size.width, size.height)",
    ...declaredParameterValues,
    ".float2(touchX, touchY)",
  ].join(", ");

  return {
    valid: specValid,
    evaluationStatus: specValid ? "COMPUTED_WITH_LIMITATIONS" : "REJECTED",
    evidenceLevel: "DECLARED",
    specValid,
    compilationStatus: "COMPILATION_UNVERIFIED",
    performanceStatus: "PERFORMANCE_UNVERIFIED",
    materialId: id,
    materialName: name,
    shaderBinding: hasMetal ? {
      file: shaderFile,
      entryPoint: metalFunction,
      sourceResolved: false,
      signatureVerified: false,
      parameterOrderVerified: false,
    } : null,
    accessibilityFallback: {
      standardFallback: fallbackStyle,
      reduceTransparency: reduceTransparencyEquivalent,
    },
    gpuBudgetMs: gpuPerformanceBudgetMs,
    gpuBudgetFrameShareAt120Hz: Math.round(gpuBudgetFrameShareAt120Hz * 1000) / 1000,
    performanceBudgetInterpretation: "CALLER_DECLARED_BUDGET_NOT_MEASURED_DEVICE_TIME",
    swiftUIImplementationSnippet: hasMetal
      ? `
// ADVISORY BINDING SKETCH ONLY: verify the Metal function signature and parameter order
// in ${shaderFile}; this validator does not compile or resolve shader source.
if #available(iOS 17.0, *), !UIAccessibility.isReduceTransparencyEnabled {
    content
        .colorEffect(ShaderLibrary.bundle(.main).${metalFunction}(
            ${advisoryShaderArguments}
        ))
} else {
    content
        .background(.${fallbackStyle})
}
`
      : `content.background(.${fallbackStyle})`,
    hazards,
    materialVerdict,
    targetCertified: false,
    errors,
  };
}
