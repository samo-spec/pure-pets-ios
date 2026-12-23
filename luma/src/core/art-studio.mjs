// LUMA V8 Living Studio: bounded design-to-code trace coverage with path hygiene.
import { assertSafeRelativePath, isRecord } from "../evidence/primitives.mjs";

const txt = (value) => typeof value === "string" && value.trim().length >= 1 && value.length <= 1024;
const hex = (value) => typeof value === "string" && /^[a-f0-9]{64}$/iu.test(value);
const nonemptyUnique = (values) =>
  Array.isArray(values) && values.length > 0 && values.length <= 32 &&
  values.every(txt) && new Set(values).size === values.length;

/** @param {{ trace?: any }} options */
export function reviewLivingArtDirection({ trace } = {}) {
  const errors = [];
  if (!isRecord(trace)) return { valid: false, targetCertified: false, errors: ["trace is required"] };
  if (!txt(trace.screenId)) errors.push("screenId is required");
  for (const key of ["requiredStates", "requiredLocales", "requiredThemes"]) {
    if (!nonemptyUnique(trace[key])) errors.push(`${key} must contain unique required coverage`);
  }
  if (Array.isArray(trace.requiredStates) && Array.isArray(trace.requiredLocales) && Array.isArray(trace.requiredThemes) &&
      trace.requiredStates.length * trace.requiredLocales.length * trace.requiredThemes.length > 128) {
    errors.push("required state-locale-theme coverage exceeds the 128-capture bound");
  }
  if (!Array.isArray(trace.captures) || trace.captures.length < 1 || trace.captures.length > 128) {
    errors.push("1..128 captures required");
  }
  if (!Array.isArray(trace.mappings) || trace.mappings.length < 1 || trace.mappings.length > 512) {
    errors.push("1..512 design-to-code mappings required");
  }

  const captures = Array.isArray(trace.captures) ? trace.captures : [];
  const mappings = Array.isArray(trace.mappings) ? trace.mappings : [];
  const ids = captures.map((capture) => capture?.id);
  if (new Set(ids).size !== ids.length) errors.push("capture ids must be unique");

  const coverageCells = new Set();
  const hashesByCoverage = new Map();
  const warnings = [];
  for (const [index, capture] of captures.entries()) {
    if (!isRecord(capture) || !txt(capture.id) || !txt(capture.state) ||
        !txt(capture.locale) || !txt(capture.theme) || !hex(capture.sha256)) {
      errors.push(`capture ${index} requires id, coverage and SHA256`);
      continue;
    }
    const coverageKey = JSON.stringify([capture.state, capture.locale, capture.theme]);
    if (coverageCells.has(coverageKey)) errors.push(`capture ${index} duplicates a state-locale-theme coverage cell`);
    coverageCells.add(coverageKey);
    const prior = hashesByCoverage.get(capture.sha256);
    if (prior && prior !== coverageKey) {
      warnings.push({
        kind: "reused-capture-hash",
        captureId: capture.id,
        observation: "The same declared capture hash is reused across different state/locale/theme cells; independently verify that the underlying render is genuinely appropriate for each cell.",
      });
    } else {
      hashesByCoverage.set(capture.sha256, coverageKey);
    }
  }

  const sourceHashes = new Map();
  const mappingKeys = new Set();
  for (const [index, mapping] of mappings.entries()) {
    if (!isRecord(mapping) || !txt(mapping.elementId) || !txt(mapping.ownerFile) ||
        !txt(mapping.tokenSource) || !ids.includes(mapping.captureId) || !hex(mapping.sourceSha256) ||
        !Array.isArray(mapping.region) || mapping.region.length !== 4 ||
        mapping.region.some((value) => !Number.isFinite(value) || value < 0 || value > 1) ||
        mapping.region[0] + mapping.region[2] > 1 || mapping.region[1] + mapping.region[3] > 1 ||
        mapping.region[2] === 0 || mapping.region[3] === 0) {
      errors.push(`mapping ${index}: invalid reference, path, hash or normalized region`);
      continue;
    }
    try {
      assertSafeRelativePath(mapping.ownerFile, `mapping ${index}.ownerFile`);
      assertSafeRelativePath(mapping.tokenSource, `mapping ${index}.tokenSource`);
    } catch (error) {
      errors.push(error instanceof Error ? error.message : String(error));
    }
    const priorHash = sourceHashes.get(mapping.ownerFile);
    if (priorHash && priorHash !== mapping.sourceSha256) {
      errors.push(`mapping ${index}: ownerFile has conflicting source hashes within one trace`);
    } else {
      sourceHashes.set(mapping.ownerFile, mapping.sourceSha256);
    }
    const key = `${mapping.captureId}|${mapping.elementId}`;
    if (mappingKeys.has(key)) errors.push(`mapping ${index}: duplicate element mapping for the same capture`);
    mappingKeys.add(key);
  }

  if (errors.length) return { valid: false, status: "BLOCKED/UNVERIFIED", targetCertified: false, errors };

  const gaps = [];
  for (const state of trace.requiredStates) {
    if (!captures.some((capture) => capture.state === state)) gaps.push({ kind: "missing-state", value: state });
  }
  for (const locale of trace.requiredLocales) {
    if (!captures.some((capture) => capture.locale === locale)) gaps.push({ kind: "missing-locale", value: locale });
  }
  for (const theme of trace.requiredThemes) {
    if (!captures.some((capture) => capture.theme === theme)) gaps.push({ kind: "missing-theme", value: theme });
  }
  for (const state of trace.requiredStates) {
    for (const locale of trace.requiredLocales) {
      for (const theme of trace.requiredThemes) {
        if (!captures.some((capture) => capture.state === state && capture.locale === locale && capture.theme === theme)) {
          gaps.push({ kind: "missing-coverage-cell", value: `${state}/${locale}/${theme}` });
        }
      }
    }
  }
  for (const capture of captures) {
    if (!mappings.some((mapping) => mapping.captureId === capture.id)) {
      gaps.push({ kind: "unreviewed-capture", value: capture.id });
    }
  }

  return {
    valid: true,
    status: gaps.length ? "TRACE_INCOMPLETE" : "TRACE_STRUCTURALLY_COMPLETE",
    mappedElements: new Set(mappings.map((mapping) => mapping.elementId)).size,
    mappedSourceFiles: sourceHashes.size,
    gaps,
    warnings,
    pixelInspectionVerified: false,
    sourceHashesVerified: false,
    reviewerProvenanceVerified: false,
    targetCertified: false,
    limitations: [
      "Capture and source hashes are declared by the caller; this tool does not open image bytes or source files.",
      "Render quality, actual source fidelity and artistic taste require a separate image-capable reviewer and independently anchored evidence.",
      "A complete state-locale-theme matrix is structural coverage only; it does not prove physical-device rendering or accessibility behavior.",
    ],
    errors: [],
  };
}
