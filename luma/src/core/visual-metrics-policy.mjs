import {measureTintedLabels} from "../analyzers/local-contrast.mjs";
import {
  columnEnergyProfile,
  decodePng,
  hammingDistanceHex,
  imageStatistics,
  mirrorAdvantage,
  perceptualHash,
  profileAsymmetry,
} from "../analyzers/image-metrics.mjs";

/**
 * Turns computed pixel measurements into fail-closed design verdicts.
 *
 * Every threshold here is a measurement floor, not a style opinion: a claim of
 * "dark appearance" that measures brighter than a light one, or a contrast
 * claim below the WCAG AA text floor, is a factual contradiction rather than a
 * matter of taste. These gates replace claims that V5 accepted on assertion.
 */

export const VISUAL_METRICS_POLICY = Object.freeze({
  // WCAG 2.2 AA normal-text floor. Large-text surfaces may declare an exception
  // through `minimumContrast`, but never below the AA large-text floor of 3.0.
  minimumTextContrast: 4.5,
  minimumLargeTextContrast: 3,
  // Appearance envelopes are deliberately wide so that legitimate art direction
  // passes while an inverted or mislabeled capture fails.
  maximumDarkMeanLuminance: 0.42,
  minimumLightMeanLuminance: 0.5,
  // Two captures asserting different content must differ perceptually, not just
  // by one pixel that changes the SHA-256.
  minimumDistinctPerceptualHamming: 8,
  // A redesign candidate must visibly differ from its matched baseline cell.
  minimumRedesignPerceptualHamming: 12,
  // A genuinely mirrored RTL composition favours the mirrored profile.
  minimumMirrorAdvantage: 0,
  // Below this, the LTR composition is too symmetric for its mirror to be
  // distinguishable, so the pair cannot evidence layout direction at all.
  minimumDirectionalAsymmetry: 0.05,
  // A capture must carry more than one populated luminance population.
  minimumLuminanceBuckets: 3,
  minimumOpaqueFraction: 0.5,
});

export const APPEARANCE_SENSITIVE_EVIDENCE_KINDS = Object.freeze([
  "runtime-state",
  "accessibility",
  "rtl-localization",
  "recovery-interruption",
]);

/**
 * Decodes a PNG and derives every measurement the verifiers consume. JPEG is
 * intentionally excluded: lossy chroma subsampling makes contrast and mirror
 * measurement unreliable, so appearance-bearing evidence must be PNG.
 */
export function measurePngCapture(buffer) {
  const image = decodePng(buffer);
  const statistics = imageStatistics(image);
  return {
    width: image.width,
    height: image.height,
    statistics,
    localContrast: measureTintedLabels(image),
    perceptualHash: perceptualHash(image),
    columnEnergyProfile: columnEnergyProfile(image, 24, { background: statistics.dominantLuminance }),
  };
}

function contrastFloor(declaredMinimum) {
  if (declaredMinimum === undefined || declaredMinimum === null) return VISUAL_METRICS_POLICY.minimumTextContrast;
  if (typeof declaredMinimum !== "number" || !Number.isFinite(declaredMinimum)) {
    return VISUAL_METRICS_POLICY.minimumTextContrast;
  }
  return Math.max(VISUAL_METRICS_POLICY.minimumLargeTextContrast, declaredMinimum);
}

/**
 * Cross-checks declared capture metadata against measured pixels. Returns the
 * list of contradictions; an empty list means the declaration is consistent
 * with what the image actually contains.
 */
export function appearanceContradictions(measurement, capture, label, options = {}) {
  const errors = [];
  const { statistics } = measurement;

  if (statistics.opaqueFraction === 0) {
    errors.push(`${label} has a zero-filled pixel payload and cannot serve as rendered visual evidence`);
  } else if (statistics.uniform) {
    errors.push(`${label} is a single flat colour field and cannot evidence composition, hierarchy, or state`);
  }
  if (statistics.populatedLuminanceBuckets < VISUAL_METRICS_POLICY.minimumLuminanceBuckets) {
    errors.push(`${label} contains only ${statistics.populatedLuminanceBuckets} significant luminance populations; rendered interface evidence requires at least ${VISUAL_METRICS_POLICY.minimumLuminanceBuckets}`);
  }
  if (statistics.opaqueFraction < VISUAL_METRICS_POLICY.minimumOpaqueFraction) {
    errors.push(`${label} is mostly transparent and cannot represent a rendered screen`);
  }

  if (capture.colorScheme === "dark" && statistics.meanLuminance > VISUAL_METRICS_POLICY.maximumDarkMeanLuminance) {
    errors.push(`${label} declares dark appearance but measures mean relative luminance ${statistics.meanLuminance.toFixed(3)}, above the ${VISUAL_METRICS_POLICY.maximumDarkMeanLuminance} dark ceiling`);
  }
  if (capture.colorScheme === "light" && statistics.meanLuminance < VISUAL_METRICS_POLICY.minimumLightMeanLuminance) {
    errors.push(`${label} declares light appearance but measures mean relative luminance ${statistics.meanLuminance.toFixed(3)}, below the ${VISUAL_METRICS_POLICY.minimumLightMeanLuminance} light floor`);
  }

  const floor = contrastFloor(options.minimumContrast);
  for (const band of measurement.localContrast?.bands ?? []) {
    if (band.requiresReview) errors.push(label+" has a possible low-contrast label at ("+band.x+","+band.y+") "+
      band.foreground+" over "+band.background+" ≈ "+band.ratio+":1. Verify the text and rendered surface locally.");
  }
  if (measurement.localContrast?.scanComplete === false) errors.push(label+" needs manual contrast review because the local scan reached its limit");
  if (statistics.estimatedTextContrast < floor) {
    errors.push(`${label} measures an estimated foreground contrast ratio of ${statistics.estimatedTextContrast.toFixed(2)}:1, below the required ${floor}:1`);
  }

  if (Number.isInteger(capture.viewport?.width) && measurement.width < capture.viewport.width) {
    errors.push(`${label} is ${measurement.width}px wide but declares a ${capture.viewport.width}px viewport`);
  }
  if (Number.isInteger(capture.viewport?.height) && measurement.height < capture.viewport.height) {
    errors.push(`${label} is ${measurement.height}px tall but declares a ${capture.viewport.height}px viewport`);
  }
  return errors;
}

/**
 * Every pair of captures that claims distinct content must be perceptually
 * distinguishable. This defeats the V5 hole where one image could be recopied
 * with a trivial byte change to satisfy a hash-distinctness rule.
 */
export function perceptualDistinctnessContradictions(measurements, label = "captures") {
  const errors = [];
  const entries = [...measurements.entries()];
  for (let left = 0; left < entries.length; left += 1) {
    for (let right = left + 1; right < entries.length; right += 1) {
      const [leftId, leftMeasurement] = entries[left];
      const [rightId, rightMeasurement] = entries[right];
      const distance = hammingDistanceHex(leftMeasurement.perceptualHash, rightMeasurement.perceptualHash);
      if (distance < VISUAL_METRICS_POLICY.minimumDistinctPerceptualHamming) {
        errors.push(`${label} ${leftId} and ${rightId} are perceptually identical (Hamming ${distance}); distinct captures must show distinct rendered content`);
      }
    }
  }
  return errors;
}

/** A redesign must change the pixels of the baseline-matched cell. */
export function redesignChangeContradictions(baselineMeasurement, candidateMeasurement, label) {
  const distance = hammingDistanceHex(baselineMeasurement.perceptualHash, candidateMeasurement.perceptualHash);
  if (distance < VISUAL_METRICS_POLICY.minimumRedesignPerceptualHamming) {
    return [`${label} is perceptually unchanged from the baseline (Hamming ${distance}); a redesign must materially change the rendered composition`];
  }
  return [];
}

/**
 * An RTL capture paired with its LTR twin must favour the mirrored profile.
 *
 * A horizontally symmetric composition is reported separately: its mirror is
 * mathematically indistinguishable from itself, so it cannot evidence direction
 * either way. That is a real gap in the evidence, not a passing result, so the
 * reviewer is told to cite a directional state instead.
 */
export function mirrorContradictions(ltrMeasurement, rtlMeasurement, label) {
  const asymmetry = profileAsymmetry(ltrMeasurement.columnEnergyProfile);
  if (asymmetry < VISUAL_METRICS_POLICY.minimumDirectionalAsymmetry) {
    return [`${label} uses a horizontally symmetric composition (asymmetry ${asymmetry.toFixed(4)}); it cannot evidence layout direction, so cite a state whose leading-edge composition actually differs`];
  }
  const advantage = mirrorAdvantage(ltrMeasurement.columnEnergyProfile, rtlMeasurement.columnEnergyProfile);
  if (advantage <= VISUAL_METRICS_POLICY.minimumMirrorAdvantage) {
    return [`${label} does not measure as a mirrored composition (mirror advantage ${advantage.toFixed(4)}); an RTL layout must reflow rather than reuse the LTR arrangement`];
  }
  return [];
}
