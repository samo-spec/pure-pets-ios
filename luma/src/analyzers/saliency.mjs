// SwiftyMax LUMA — Visual Saliency & Perceptual Attention Analyzer
// Uses a deterministic three-scale center-surround intensity/edge/color-opponency heuristic on decoded pixels.
// It is not a full Itti-Koch model and does not measure human gaze, saccades, or eye tracking.
// Enforces path containment, bounds checks, and fail-closed handling for blank/uninformative images.

import { decodePng } from "./image-metrics.mjs";
import { isRecord, readRegularFile } from "../evidence/primitives.mjs";

export const SALIENCY_ANALYSIS_CLASSIFICATION = "DETERMINISTIC_PERCEPTUAL_SALIENCY";
const MAX_SALIENCY_IMAGE_BYTES = 16 * 1024 * 1024; // 16 MiB
const MAX_DIMENSION = 8192;
const MAX_PIXELS = 16_777_216;

/**
 * Computes perceptual saliency distribution and checks primary CTA visual dominance.
 * @param {{
 *   evidenceRoot?: string,
 *   imagePath?: string,
 *   imageBuffer?: Buffer,
 *   targetRegion?: { x: number, y: number, width: number, height: number }
 * }} options
 */
export async function analyzePerceptualSaliency({ evidenceRoot, imagePath, imageBuffer, targetRegion } = {}) {
  let buffer = imageBuffer;

  if (!buffer) {
    if (!evidenceRoot || !imagePath) {
      return {
        valid: false,
        evaluationStatus: "REJECTED",
        evidenceLevel: "DECLARED",
        targetCertified: false,
        hazards: [],
        errors: ["either imageBuffer or evidenceRoot and imagePath required"],
      };
    }
    try {
      const file = await readRegularFile(evidenceRoot, imagePath, { maximumBytes: MAX_SALIENCY_IMAGE_BYTES });
      buffer = file.buffer;
    } catch (err) {
      return {
        valid: false,
        evaluationStatus: "REJECTED",
        evidenceLevel: "SOURCE_RESOLVED",
        targetCertified: false,
        hazards: [],
        errors: [`image path access rejected: ${err.message}`],
      };
    }
  }

  if (!Buffer.isBuffer(buffer)) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      targetCertified: false,
      hazards: [],
      errors: ["image buffer must be a valid Buffer"],
    };
  }

  if (buffer.length > MAX_SALIENCY_IMAGE_BYTES) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      targetCertified: false,
      hazards: [],
      errors: [`image buffer exceeds maximum byte limit (${MAX_SALIENCY_IMAGE_BYTES} bytes)`],
    };
  }

  // PNG magic header check
  if (
    buffer.length < 8 ||
    buffer[0] !== 0x89 ||
    buffer[1] !== 0x50 ||
    buffer[2] !== 0x4e ||
    buffer[3] !== 0x47 ||
    buffer[4] !== 0x0d ||
    buffer[5] !== 0x0a ||
    buffer[6] !== 0x1a ||
    buffer[7] !== 0x0a
  ) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      targetCertified: false,
      hazards: [],
      errors: ["invalid PNG: missing standard PNG magic header"],
    };
  }

  let decoded;
  try {
    decoded = decodePng(buffer);
  } catch (err) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      targetCertified: false,
      hazards: [],
      errors: [`PNG decode failed: ${err.message}`],
    };
  }

  const { width, height, pixels } = decoded;
  const rgba = pixels || decoded.rgba;
  if (width < 8 || height < 8) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      targetCertified: false,
      hazards: [],
      errors: ["image dimensions too small for saliency grid (minimum 8x8)"],
    };
  }

  if (width > MAX_DIMENSION || height > MAX_DIMENSION || width * height > MAX_PIXELS) {
    return {
      valid: false,
      evaluationStatus: "REJECTED",
      evidenceLevel: "DECLARED",
      targetCertified: false,
      hazards: [],
      errors: [`image dimensions (${width}x${height}) exceed maximum allowed budget`],
    };
  }

  // Downsample to an analytical grid (32x32 to 64x64)
  // Never create more cells than source pixels; tiny valid images otherwise
  // produced empty cells and fabricated uniform peak lists.
  const gridX = Math.min(64, width, Math.max(16, Math.floor(width / 8)));
  const gridY = Math.min(64, height, Math.max(16, Math.floor(height / 8)));
  const cellW = width / gridX;
  const cellH = height / gridY;

  const intensityGrid = new Float32Array(gridX * gridY);
  const colorOpponencyGrid = new Float32Array(gridX * gridY);
  const edgeGrid = new Float32Array(gridX * gridY);

  let sumIntensity = 0;
  let sumIntensitySq = 0;

  // Compute cell-level features
  for (let gy = 0; gy < gridY; gy++) {
    for (let gx = 0; gx < gridX; gx++) {
      const startX = Math.floor(gx * cellW);
      const endX = Math.min(width, Math.floor((gx + 1) * cellW));
      const startY = Math.floor(gy * cellH);
      const endY = Math.min(height, Math.floor((gy + 1) * cellH));

      let totalI = 0;
      let totalRG = 0;
      let totalBY = 0;
      let pixelCount = 0;

      for (let y = startY; y < endY; y++) {
        for (let x = startX; x < endX; x++) {
          const idx = (y * width + x) * 4;
          const r = rgba[idx] / 255;
          const g = rgba[idx + 1] / 255;
          const b = rgba[idx + 2] / 255;

          const lum = 0.299 * r + 0.587 * g + 0.114 * b;
          const rg = Math.max(0, r - g);
          const by = Math.max(0, b - (r + g) / 2);

          totalI += lum;
          totalRG += rg;
          totalBY += by;
          pixelCount++;
        }
      }

      const cellIdx = gy * gridX + gx;
      const cellI = pixelCount > 0 ? totalI / pixelCount : 0;
      intensityGrid[cellIdx] = cellI;
      colorOpponencyGrid[cellIdx] = pixelCount > 0 ? (totalRG + totalBY) / (2 * pixelCount) : 0;

      sumIntensity += cellI;
      sumIntensitySq += cellI * cellI;
    }
  }

  // Check for blank / uniform image
  const totalCells = gridX * gridY;
  const meanLum = sumIntensity / totalCells;
  const variance = Math.max(0, sumIntensitySq / totalCells - meanLum * meanLum);
  const stdDev = Math.sqrt(variance);

  const hazards = [];
  const isUniformImage = stdDev < 0.005;

  if (isUniformImage) {
    hazards.push({
      kind: "uninformative-uniform-image",
      severity: "high",
      observation: `Image has near-zero perceptual variance (stdDev: ${stdDev.toFixed(4)}). Saliency map is uninformative.`,
    });
  }

  // Edge detection via Sobel-like finite differences on intensity grid
  for (let gy = 1; gy < gridY - 1; gy++) {
    for (let gx = 1; gx < gridX - 1; gx++) {
      const idx = gy * gridX + gx;
      const dx = intensityGrid[idx + 1] - intensityGrid[idx - 1];
      const dy = intensityGrid[(gy + 1) * gridX + gx] - intensityGrid[(gy - 1) * gridX + gx];
      edgeGrid[idx] = Math.sqrt(dx * dx + dy * dy);
    }
  }

  // Center-surround contrast at three spatial radii captures both compact and
  // broad visual structures. This is a bounded multi-scale heuristic, not Itti-Koch.
  const scaleRadii = [1, 2, 4];
  const multiScaleContrastGrid = new Float32Array(gridX * gridY);
  for (let gy = 0; gy < gridY; gy++) {
    for (let gx = 0; gx < gridX; gx++) {
      const center = gy * gridX + gx;
      let scaleTotal = 0;
      for (const radius of scaleRadii) {
        let surround = 0;
        let samples = 0;
        for (let oy = -radius; oy <= radius; oy += radius) {
          for (let ox = -radius; ox <= radius; ox += radius) {
            if (ox === 0 && oy === 0) continue;
            const sx = gx + ox;
            const sy = gy + oy;
            if (sx < 0 || sx >= gridX || sy < 0 || sy >= gridY) continue;
            const neighbor = sy * gridX + sx;
            surround += 0.7 * intensityGrid[neighbor] + 0.3 * colorOpponencyGrid[neighbor];
            samples += 1;
          }
        }
        if (samples) {
          const centerFeature = 0.7 * intensityGrid[center] + 0.3 * colorOpponencyGrid[center];
          scaleTotal += Math.abs(centerFeature - surround / samples);
        }
      }
      multiScaleContrastGrid[center] = scaleTotal / scaleRadii.length;
    }
  }

  // Combine normalized center-surround, luminance, edge and color channels.
  const maxMultiScale = Math.max(0.0001, ...multiScaleContrastGrid);
  const saliencyMap = new Float32Array(gridX * gridY);
  let maxSaliency = 0.0001;
  for (let i = 0; i < gridX * gridY; i++) {
    const multiScale = multiScaleContrastGrid[i] / maxMultiScale;
    const s = 0.30 * intensityGrid[i] + 0.25 * edgeGrid[i]
      + 0.15 * colorOpponencyGrid[i] + 0.30 * multiScale;
    saliencyMap[i] = s;
    if (s > maxSaliency) maxSaliency = s;
  }

  // Normalize to [0, 1]. A uniform image has no relative attention signal:
  // keep its map empty rather than treating every zero/equal cell as a peak.
  const normalizedSaliency = [];
  for (let i = 0; i < gridX * gridY; i++) {
    const val = isUniformImage ? 0 : saliencyMap[i] / maxSaliency;
    saliencyMap[i] = val;
    normalizedSaliency.push(val);
  }

  // Find top 5% saliency threshold only when the source contains usable variation.
  const sorted = [...normalizedSaliency].sort((a, b) => b - a);
  const top5Threshold = isUniformImage ? 0 : sorted[Math.floor(sorted.length * 0.05)];

  const peaks = [];
  if (!isUniformImage) {
    for (let gy = 0; gy < gridY; gy++) {
      for (let gx = 0; gx < gridX; gx++) {
        const val = saliencyMap[gy * gridX + gx];
        if (val >= top5Threshold) {
          peaks.push({
            x: Math.round(((gx + 0.5) / gridX) * 1000) / 1000,
            y: Math.round(((gy + 0.5) / gridY) * 1000) / 1000,
            intensity: Math.round(val * 100) / 100,
          });
        }
      }
    }
  }

  // Target region validation (if CTA bounding box is supplied)
  let targetAssessment = null;

  if (targetRegion !== undefined && targetRegion !== null) {
    if (!isRecord(targetRegion)) {
      hazards.push({
        kind: "invalid-target-region-type",
        severity: "high",
        observation: "targetRegion must be an object with normalized coordinates { x, y, width, height }.",
      });
    } else {
      const { x, y, width: rw, height: rh } = targetRegion;
      const validCoordinates =
        typeof x === "number" &&
        typeof y === "number" &&
        typeof rw === "number" &&
        typeof rh === "number" &&
        Number.isFinite(x) &&
        Number.isFinite(y) &&
        Number.isFinite(rw) &&
        Number.isFinite(rh) &&
        x >= 0 &&
        y >= 0 &&
        rw > 0 &&
        rh > 0 &&
        x + rw <= 1.001 &&
        y + rh <= 1.001;

      if (!validCoordinates) {
        hazards.push({
          kind: "invalid-target-region-bounds",
          severity: "high",
          observation: "targetRegion coordinates must be positive finite normalized numbers within [0, 1] range.",
        });
      } else {
        let targetSum = 0;
        let targetCount = 0;
        let bgSum = 0;
        let bgCount = 0;
        let hasTopPeak = false;

        for (let gy = 0; gy < gridY; gy++) {
          const normY = (gy + 0.5) / gridY;
          for (let gx = 0; gx < gridX; gx++) {
            const normX = (gx + 0.5) / gridX;
            const val = saliencyMap[gy * gridX + gx];
            const isInside = normX >= x && normX <= x + rw && normY >= y && normY <= y + rh;

            if (isInside) {
              targetSum += val;
              targetCount++;
              if (!isUniformImage && val >= top5Threshold) hasTopPeak = true;
            } else {
              bgSum += val;
              bgCount++;
            }
          }
        }

        const avgTargetSaliency = targetCount > 0 ? targetSum / targetCount : 0;
        const avgBgSaliency = bgCount > 0 ? bgSum / bgCount : 0.001;
        const contrastRatio = avgTargetSaliency / avgBgSaliency;

        if (!isUniformImage && !hasTopPeak) {
          hazards.push({
            kind: "primary-action-saliency-gap",
            severity: "high",
            observation: "Primary target action does not intersect any top-5% visual saliency peak. Heuristic saliency map highlights competing regions; gaze behavior was not measured.",
          });
        }

        if (!isUniformImage && contrastRatio < 1.4) {
          hazards.push({
            kind: "low-cta-visual-dominance",
            severity: "medium",
            observation: `Primary target visual dominance ratio (${contrastRatio.toFixed(2)}) is below 1.4x background. It blends into surrounding composition.`,
          });
        }

        targetAssessment = {
          evidenceStatus: isUniformImage ? "INSUFFICIENT_EVIDENCE" : "COMPUTED_WITH_LIMITATIONS",
          region: targetRegion,
          averageTargetSaliency: Math.round(avgTargetSaliency * 100) / 100,
          averageBackgroundSaliency: Math.round(avgBgSaliency * 100) / 100,
          saliencyContrastRatio: Math.round(contrastRatio * 100) / 100,
          containsTopSaliencyPeak: hasTopPeak,
        };
      }
    }
  }

  // Determine perceptual verdict
  let perceptualVerdict;
  let evaluationStatus;

  if (isUniformImage) {
    perceptualVerdict = "INSUFFICIENT_EVIDENCE";
    evaluationStatus = "INSUFFICIENT_EVIDENCE";
  } else if (!targetAssessment) {
    perceptualVerdict = "SALIENCY_MAP_COMPUTED_NO_TARGET_REGION";
    evaluationStatus = "COMPUTED_WITH_LIMITATIONS";
  } else if (hazards.length === 0) {
    perceptualVerdict = "CTA_SALIENCY_HEURISTIC_PASSED_VISUAL_HIERARCHY_UNVERIFIED";
    evaluationStatus = "COMPUTED_WITH_LIMITATIONS";
  } else {
    perceptualVerdict = "HIERARCHY_REVISION_RECOMMENDED";
    evaluationStatus = "COMPUTED_WITH_LIMITATIONS";
  }

  return {
    valid: hazards.filter((h) => h.severity === "high").length === 0,
    evaluationStatus,
    evidenceLevel: "PIXEL_COMPUTED",
    method: "THREE_SCALE_CENTER_SURROUND_INTENSITY_EDGE_COLOR_OPPONENCY",
    spatialScales: scaleRadii,
    notFullIttiKoch: true,
    gridResolution: { gridX, gridY },
    totalSampledPixels: width * height,
    topSaliencyThreshold: Math.round(top5Threshold * 100) / 100,
    peakSaliencyLocations: peaks.slice(0, 8),
    targetAssessment,
    hazards,
    perceptualVerdict,
    targetCertified: false,
    limitations: [
      "This is a three-scale center-surround pixel heuristic, not a full Itti-Koch implementation or calibrated visual-attention model.",
      "It does not measure gaze, eye tracking, human attention, or actual user preference.",
      "The target region is caller-declared; pixel dominance is not proof of task success or visual hierarchy quality.",
    ],
    errors: [],
  };
}
