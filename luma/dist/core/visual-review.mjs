import {
  hasSubstantiveText,
  hasText,
  isRecord,
  isSha256,
  readRegularFile,
  readRegularJson,
  sameStringSet,
} from "../evidence/primitives.mjs";
import { CREATIVE_REVIEW_DIMENSIONS } from "./creative-direction.mjs";
import { INTERNAL_IDENTITY, VERSION } from "./identity.mjs";
import {
  VISUAL_METRICS_POLICY,
  appearanceContradictions,
  measurePngCapture,
  mirrorContradictions,
  perceptualDistinctnessContradictions,
  redesignChangeContradictions,
} from "./visual-metrics-policy.mjs";

export const VISUAL_REVIEW_SCHEMA_VERSION = "8.0";

const BUNDLE_KEYS = Object.freeze([
  "schemaVersion",
  "identity",
  "evidenceOrigin",
  "mode",
  "localeRequirements",
  "baseline",
  "candidates",
  "inspection",
  "checks",
]);
const CAPTURE_KEYS = Object.freeze([
  "id",
  "file",
  "mediaType",
  "sha256",
  "bytes",
  "viewport",
  "state",
  "locale",
  "layoutDirection",
  "colorScheme",
  "notes",
]);
const VIEWPORT_KEYS = Object.freeze(["width", "height"]);
const INSPECTION_KEYS = Object.freeze([
  "reviewerId",
  "implementationOwnerId",
  "method",
  "dimensions",
]);
const DIMENSION_KEYS = Object.freeze([
  "status",
  "captureIds",
  "regions",
  "observation",
  "changeDecision",
  "adjustment",
]);
const REGION_KEYS = Object.freeze(["captureId", "x", "y", "width", "height"]);
const CHECK_KEYS = Object.freeze(["id", "status", "evidence"]);
const REQUIRED_CHECKS = Object.freeze([
  "responsive-reflow",
  "rtl-ltr-composition",
  "contrast-hierarchy",
  "reduce-motion-equivalence",
]);

function exactKeys(value, expected, errors, label) {
  if (!isRecord(value)) {
    errors.push(`${label} must be an object`);
    return false;
  }
  if (!sameStringSet(Object.keys(value), expected)) {
    errors.push(`${label} fields must be exactly: ${expected.join(", ")}`);
    return false;
  }
  return true;
}

async function verifyCapture(root, capture, label, errors) {
  if (!exactKeys(capture, CAPTURE_KEYS, errors, label)) return null;
  if (!hasText(capture.id, 256) || !hasText(capture.file, 1024) || !isSha256(capture.sha256)
    || !Number.isSafeInteger(capture.bytes) || capture.bytes < 64
    || capture.mediaType !== "image/png"
    || !hasText(capture.state, 256) || !hasText(capture.locale, 64)
    || !["rtl", "ltr"].includes(capture.layoutDirection)
    || !["light", "dark"].includes(capture.colorScheme)
    || !hasText(capture.notes, 4096)) {
    errors.push(`${label} has incomplete capture metadata`);
    return null;
  }
  if (!exactKeys(capture.viewport, VIEWPORT_KEYS, errors, `${label}.viewport`)
    || !Number.isInteger(capture.viewport?.width) || capture.viewport.width < 240
    || !Number.isInteger(capture.viewport?.height) || capture.viewport.height < 320) {
    errors.push(`${label}.viewport must contain credible positive width and height values`);
    return null;
  }
  try {
    const file = await readRegularFile(root, capture.file);
    if (file.sha256 !== capture.sha256) errors.push(`${label} hash mismatch`);
    if (file.bytes !== capture.bytes) errors.push(`${label} byte count mismatch`);
    let measurement;
    try {
      measurement = measurePngCapture(file.buffer);
    } catch (error) {
      errors.push(`${label} is not a measurable PNG: ${error instanceof Error ? error.message : String(error)}`);
      return null;
    }
    // A zero-filled payload is a flat field, which the appearance gates reject
    // alongside inverted appearance claims and sub-AA contrast.
    errors.push(...appearanceContradictions(measurement, capture, label, {
      minimumContrast: VISUAL_METRICS_POLICY.minimumTextContrast,
    }));
    return {
      ...capture,
      dimensions: { width: measurement.width, height: measurement.height },
      measurement,
    };
  } catch (error) {
    errors.push(`${label}: ${error instanceof Error ? error.message : String(error)}`);
    return null;
  }
}

function measuredCaptureSummary(capture) {
  return {
    id: capture.id,
    width: capture.measurement.width,
    height: capture.measurement.height,
    meanLuminance: Number(capture.measurement.statistics.meanLuminance.toFixed(4)),
    localContrast: capture.measurement.localContrast,
    estimatedTextContrast: Number(capture.measurement.statistics.estimatedTextContrast.toFixed(2)),
    perceptualHash: capture.measurement.perceptualHash,
  };
}

function cellKey(capture) {
  return [capture.state, capture.colorScheme, capture.viewport.width, capture.viewport.height].join("|");
}

/**
 * Applies the cross-capture measurements: every capture must be perceptually
 * distinct, a redesign must visibly change its baseline-matched cell, and an RTL
 * capture paired with its LTR twin must measure as a mirrored composition.
 */
function verifyCrossCaptureMetrics(baseline, candidates, mode, errors) {
  const measurements = new Map(
    [...(baseline ? [baseline] : []), ...candidates].map((capture) => [capture.id, capture.measurement]),
  );
  errors.push(...perceptualDistinctnessContradictions(measurements, "captures"));

  if (mode === "redesign" && baseline) {
    const matched = candidates.find((capture) => (
      capture.viewport.width === baseline.viewport.width
        && capture.viewport.height === baseline.viewport.height
        && capture.state === baseline.state
        && capture.locale === baseline.locale
        && capture.layoutDirection === baseline.layoutDirection
        && capture.colorScheme === baseline.colorScheme
    ));
    if (matched) {
      errors.push(...redesignChangeContradictions(
        baseline.measurement,
        matched.measurement,
        `candidate ${matched.id}`,
      ));
    }
  }

  const byCell = new Map();
  for (const capture of candidates) {
    const key = cellKey(capture);
    const group = byCell.get(key) ?? {};
    group[capture.layoutDirection] = capture;
    byCell.set(key, group);
  }
  let comparedDirections = 0;
  for (const [key, group] of byCell) {
    if (!group.ltr || !group.rtl) continue;
    comparedDirections += 1;
    errors.push(...mirrorContradictions(
      group.ltr.measurement,
      group.rtl.measurement,
      `RTL/LTR pair for ${key}`,
    ));
  }
  return { measurements, comparedDirections };
}

function verifyRegion(value, captureIds, label, errors) {
  if (!exactKeys(value, REGION_KEYS, errors, label)) return;
  if (!captureIds.has(value.captureId)) errors.push(`${label}.captureId must reference a verified capture`);
  for (const field of ["x", "y", "width", "height"]) {
    if (typeof value[field] !== "number" || !Number.isFinite(value[field]) || value[field] < 0 || value[field] > 1) {
      errors.push(`${label}.${field} must be normalized from 0 to 1`);
    }
  }
  if (Number.isFinite(value.x) && Number.isFinite(value.width) && value.x + value.width > 1) {
    errors.push(`${label} exceeds horizontal bounds`);
  }
  if (Number.isFinite(value.y) && Number.isFinite(value.height) && value.y + value.height > 1) {
    errors.push(`${label} exceeds vertical bounds`);
  }
  if (!(value.width > 0) || !(value.height > 0)) errors.push(`${label} must cover a visible region`);
}

function verifyInspection(value, verifiedCaptureIds, baselineId, candidateIds, mode, errors) {
  if (!exactKeys(value, INSPECTION_KEYS, errors, "inspection")) return false;
  if (!hasText(value.reviewerId, 256) || !hasText(value.implementationOwnerId, 256)
    || value.reviewerId === value.implementationOwnerId) {
    errors.push("inspection requires a named reviewer independent from the implementation owner");
  }
  if (!hasText(value.method, 4096) || !/side[- ]by[- ]side|comparison/u.test(value.method)) {
    errors.push("inspection.method must describe a side-by-side or comparison-based inspection");
  }
  if (!isRecord(value.dimensions) || !sameStringSet(Object.keys(value.dimensions || {}), CREATIVE_REVIEW_DIMENSIONS)) {
    errors.push("inspection.dimensions must contain the exact creative review dimensions");
    return false;
  }
  const inspectedCaptureIds = new Set();
  for (const dimension of CREATIVE_REVIEW_DIMENSIONS) {
    const entry = value.dimensions[dimension];
    const label = `inspection.dimensions.${dimension}`;
    if (!exactKeys(entry, DIMENSION_KEYS, errors, label)) continue;
    const stillCannotProveMotion = dimension === "motionChoreography";
    if (stillCannotProveMotion) {
      if (entry.status !== "unverified" || entry.changeDecision !== "not-observable") {
        errors.push(`${label} must remain unverified/not-observable because still screenshots cannot prove motion choreography`);
      }
      if (!Array.isArray(entry.captureIds) || entry.captureIds.length !== 0
        || !Array.isArray(entry.regions) || entry.regions.length !== 0) {
        errors.push(`${label} must not cite still-image regions as motion proof`);
      }
    } else {
      if (entry.status !== "pass" || !["retain", "revise"].includes(entry.changeDecision)) {
        errors.push(`${label} requires a pass plus retain/revise decision`);
      }
      if (!Array.isArray(entry.captureIds) || entry.captureIds.length < 2 || entry.captureIds.length > 12
        || new Set(entry.captureIds).size !== entry.captureIds.length
        || entry.captureIds.some((id) => !verifiedCaptureIds.has(id))) {
        errors.push(`${label}.captureIds must cite at least two unique verified captures`);
      }
      if (mode === "redesign" && (
        !entry.captureIds?.includes(baselineId)
        || !entry.captureIds?.some((id) => candidateIds.has(id))
      )) {
        errors.push(`${label}.captureIds must cite the baseline and at least one candidate in redesign mode`);
      }
      if (!Array.isArray(entry.regions) || entry.regions.length < 1 || entry.regions.length > 16) {
        errors.push(`${label}.regions must locate one or more observed pixel regions`);
      }
      for (const [index, region] of (Array.isArray(entry.regions) ? entry.regions : []).entries()) {
        verifyRegion(region, verifiedCaptureIds, `${label}.regions[${index}]`, errors);
        if (isRecord(region) && Array.isArray(entry.captureIds) && !entry.captureIds.includes(region.captureId)) {
          errors.push(`${label}.regions[${index}] must use a capture named by the dimension`);
        }
      }
      const regionCaptureIds = new Set((Array.isArray(entry.regions) ? entry.regions : [])
        .map((region) => region?.captureId));
      for (const captureId of (Array.isArray(entry.captureIds) ? entry.captureIds : [])) {
        inspectedCaptureIds.add(captureId);
        if (!regionCaptureIds.has(captureId)) {
          errors.push(`${label} requires a visible region for every cited capture`);
        }
      }
    }
    if (!hasSubstantiveText(entry.observation) || !hasSubstantiveText(entry.adjustment)) {
      errors.push(`${label} requires a substantive observation and adjustment rationale`);
    }
  }
  for (const captureId of verifiedCaptureIds) {
    if (!inspectedCaptureIds.has(captureId)) {
      errors.push(`inspection dimensions do not cite verified capture ${captureId}`);
    }
  }
  return true;
}

function verifyChecks(value, errors) {
  if (!Array.isArray(value) || value.length < REQUIRED_CHECKS.length) {
    errors.push("checks must include all required rendered-validation checks");
    return;
  }
  const ids = new Set();
  for (const [index, entry] of value.entries()) {
    const label = `checks[${index}]`;
    if (!exactKeys(entry, CHECK_KEYS, errors, label)) continue;
    if (!hasText(entry.id, 256) || ids.has(entry.id) || entry.status !== "pass"
      || !hasText(entry.evidence, 4096) || entry.evidence.length < 24) {
      errors.push(`${label} requires a unique pass result with substantive evidence`);
    }
    ids.add(entry.id);
  }
  for (const id of REQUIRED_CHECKS) if (!ids.has(id)) errors.push(`checks is missing ${id}`);
}

/**
 * Verifies that a first-render review refers to real, inspectable screenshots
 * spanning the claimed responsive, locale, appearance, and state coverage.
 * It intentionally never certifies the product target on its own.
 */
export async function verifyVisualReviewBundle(input) {
  const errors = [];
  if (!isRecord(input) || !hasText(input.evidenceRoot, 8192) || !hasText(input.bundlePath, 1024)) {
    return {
      valid: false,
      structuralVisualReady: false,
      visualReady: false,
      targetProvenanceVerified: false,
      reviewerProvenanceVerified: false,
      certificationEligible: false,
      targetCertified: false,
      errors: ["verifyVisualReviewBundle requires evidenceRoot and bundlePath"],
    };
  }
  let bundle;
  let bundleFile;
  try {
    bundleFile = await readRegularJson(input.evidenceRoot, input.bundlePath);
    bundle = bundleFile.value;
  } catch (error) {
    return {
      valid: false,
      structuralVisualReady: false,
      visualReady: false,
      targetProvenanceVerified: false,
      reviewerProvenanceVerified: false,
      certificationEligible: false,
      targetCertified: false,
      errors: [error instanceof Error ? error.message : String(error)],
    };
  }
  if (!exactKeys(bundle, BUNDLE_KEYS, errors, "visual review bundle")) {
    return {
      valid: false,
      structuralVisualReady: false,
      visualReady: false,
      targetProvenanceVerified: false,
      reviewerProvenanceVerified: false,
      certificationEligible: false,
      targetCertified: false,
      errors,
    };
  }
  if (bundle.schemaVersion !== VISUAL_REVIEW_SCHEMA_VERSION) errors.push(`visual review bundle schemaVersion must be ${VISUAL_REVIEW_SCHEMA_VERSION}`);
  if (!isRecord(bundle.identity) || bundle.identity.internal !== INTERNAL_IDENTITY || bundle.identity.version !== VERSION) {
    errors.push("visual review bundle identity does not match NextGen V8");
  }
  if (!["fixture", "target"].includes(bundle.evidenceOrigin)) errors.push("evidenceOrigin must be fixture or target");
  if (!["implement", "redesign", "refactor", "review", "animate"].includes(bundle.mode)) errors.push("mode must be a visual-work mode");
  if (!isRecord(bundle.localeRequirements) || typeof bundle.localeRequirements.arabicRtl !== "boolean" || typeof bundle.localeRequirements.englishLtr !== "boolean") {
    errors.push("localeRequirements must declare arabicRtl and englishLtr booleans");
  }

  let baseline = null;
  if (bundle.mode === "redesign") baseline = await verifyCapture(input.evidenceRoot, bundle.baseline, "baseline", errors);
  else if (bundle.baseline !== null) baseline = await verifyCapture(input.evidenceRoot, bundle.baseline, "baseline", errors);

  if (!Array.isArray(bundle.candidates) || bundle.candidates.length < 4 || bundle.candidates.length > 12) {
    errors.push("candidates must contain four to twelve rendered candidate screenshots");
  }
  const candidates = [];
  const ids = new Set();
  const files = new Set();
  const hashes = new Set();
  if (baseline) {
    ids.add(baseline.id);
    files.add(baseline.file);
    hashes.add(baseline.sha256);
  }
  for (const [index, capture] of (Array.isArray(bundle.candidates) ? bundle.candidates : []).entries()) {
    if (isRecord(capture) && ids.has(capture.id)) errors.push(`candidates[${index}].id must be unique across baseline and candidates`);
    if (isRecord(capture) && files.has(capture.file)) errors.push(`candidates[${index}].file must be unique`);
    if (isRecord(capture) && hashes.has(capture.sha256)) errors.push(`candidates[${index}].sha256 must represent a distinct rendered capture`);
    if (isRecord(capture)) {
      ids.add(capture.id);
      files.add(capture.file);
      hashes.add(capture.sha256);
    }
    const verified = await verifyCapture(input.evidenceRoot, capture, `candidates[${index}]`, errors);
    if (verified) candidates.push(verified);
  }

  const directions = new Set(candidates.map((capture) => capture.layoutDirection));
  const colors = new Set(candidates.map((capture) => capture.colorScheme));
  const viewports = new Set(candidates.map((capture) => `${capture.viewport.width}x${capture.viewport.height}`));
  const states = new Set(candidates.map((capture) => capture.state));
  if (directions.size < 2) errors.push("candidate screenshots must include both RTL and LTR compositions");
  if (colors.size < 2) errors.push("candidate screenshots must include light and dark appearance");
  if (viewports.size < 2) errors.push("candidate screenshots must include at least two distinct viewports");
  if (states.size < 2) errors.push("candidate screenshots must include at least two named states");
  if (bundle.mode === "redesign" && baseline && !candidates.some((capture) => (
    capture.viewport.width === baseline.viewport.width
      && capture.viewport.height === baseline.viewport.height
      && capture.state === baseline.state
      && capture.locale === baseline.locale
      && capture.layoutDirection === baseline.layoutDirection
      && capture.colorScheme === baseline.colorScheme
  ))) {
    errors.push("redesign candidates must include a cell matched to the baseline viewport, state, locale, direction, and appearance");
  }
  if (bundle.localeRequirements?.arabicRtl === true && !candidates.some((capture) => /^ar(?:-|$)/u.test(capture.locale) && capture.layoutDirection === "rtl")) {
    errors.push("candidate screenshots are missing Arabic RTL coverage");
  }
  if (bundle.localeRequirements?.englishLtr === true && !candidates.some((capture) => /^en(?:-|$)/u.test(capture.locale) && capture.layoutDirection === "ltr")) {
    errors.push("candidate screenshots are missing English LTR coverage");
  }

  const verifiedCaptureIds = new Set(candidates.map((capture) => capture.id));
  if (baseline) verifiedCaptureIds.add(baseline.id);
  verifyInspection(
    bundle.inspection,
    verifiedCaptureIds,
    baseline?.id ?? null,
    new Set(candidates.map((capture) => capture.id)),
    bundle.mode,
    errors,
  );
  const crossCapture = verifyCrossCaptureMetrics(baseline, candidates, bundle.mode, errors);
  if (bundle.localeRequirements?.arabicRtl === true
    && bundle.localeRequirements?.englishLtr === true
    && crossCapture.comparedDirections === 0) {
    errors.push("bilingual review requires at least one state captured in both Arabic RTL and English LTR at the same viewport and appearance so mirroring can be measured");
  }
  verifyChecks(bundle.checks, errors);
  const structuralVisualReady = errors.length === 0;
  const provenanceBlockers = structuralVisualReady
    ? [
      "evidenceOrigin is a bundle declaration, not host-attested target capture provenance",
      "reviewerId is a bundle declaration, not independently authenticated reviewer provenance",
    ]
    : [];
  return {
    valid: structuralVisualReady,
    structuralVisualReady,
    visualReady: false,
    targetProvenanceVerified: false,
    reviewerProvenanceVerified: false,
    certificationEligible: false,
    targetCertified: false,
    proofBoundary: "STRUCTURAL_VISUAL_FILE_INTEGRITY_ONLY_NOT_TARGET_OR_REVIEWER_PROVENANCE",
    bundle: {
      path: bundleFile.relativePath,
      sha256: bundleFile.sha256,
      bytes: bundleFile.bytes,
      mode: bundle.mode,
      evidenceOrigin: bundle.evidenceOrigin,
    },
    captureIds: [...verifiedCaptureIds],
    baseline: baseline ? measuredCaptureSummary(baseline) : null,
    candidateIds: candidates.map((capture) => capture.id),
    candidateCount: candidates.length,
    measuredCaptures: candidates.map(measuredCaptureSummary),
    mirroredCellComparisons: crossCapture.comparedDirections,
    pixelMeasurementPolicy: VISUAL_METRICS_POLICY,
    motionRuntimeVerified: false,
    provenanceBlockers,
    errors,
  };
}
