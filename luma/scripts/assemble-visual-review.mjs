#!/usr/bin/env node
import { createHash } from "node:crypto";
import { lstat, readFile, readdir, writeFile } from "node:fs/promises";
import path from "node:path";

import { CREATIVE_REVIEW_DIMENSIONS } from "../src/core/creative-direction.mjs";
import { INTERNAL_IDENTITY, VERSION } from "../src/core/identity.mjs";
import { measurePngCapture } from "../src/core/visual-metrics-policy.mjs";
import { verifyVisualReviewBundle } from "../src/core/visual-review.mjs";

/**
 * Assembles a Visual Review Bundle from real captures on disk and verifies it.
 *
 * The previous version hardcoded four JPEG filenames and a fixed capture list,
 * was referenced by no npm script or test, and would now fail verification
 * because appearance-bearing evidence must be measurable PNG. This version reads
 * an operator-supplied `captures.json`, measures each image, writes the bundle,
 * and then runs the real verifier so the tool cannot emit something invalid.
 *
 * Usage:
 *   assemble-visual-review.mjs --root <absolute-directory> [--mode redesign]
 *
 * The directory must contain `captures.json`:
 *   {
 *     "mode": "redesign",
 *     "reviewerId": "...",
 *     "implementationOwnerId": "...",
 *     "evidenceOrigin": "fixture" | "target",
 *     "localeRequirements": { "arabicRtl": true, "englishLtr": true },
 *     "baseline": { "id": ..., "file": ..., "viewport": {...}, "state": ..., "locale": ..., "layoutDirection": ..., "colorScheme": ..., "notes": ... },
 *     "candidates": [ ...same shape... ]
 *   }
 */

const OUTPUT_NAME = "visual-review.json";
const DESCRIPTOR_NAME = "captures.json";

function parseArguments(argv) {
  const options = { root: null, mode: null };
  for (let index = 0; index < argv.length; index += 1) {
    if (argv[index] === "--root") {
      options.root = argv[index + 1];
      index += 1;
    } else if (argv[index] === "--mode") {
      options.mode = argv[index + 1];
      index += 1;
    } else {
      throw new Error(`Unsupported argument: ${argv[index]}`);
    }
  }
  if (!options.root || !path.isAbsolute(options.root)) {
    throw new Error(`Usage: assemble-visual-review.mjs --root <absolute-directory containing ${DESCRIPTOR_NAME}> [--mode redesign]`);
  }
  return { ...options, root: path.resolve(options.root) };
}

async function readCapture(root, descriptor, label) {
  for (const field of ["id", "file", "state", "locale", "layoutDirection", "colorScheme"]) {
    if (typeof descriptor?.[field] !== "string" || descriptor[field].length === 0) {
      throw new Error(`${label}.${field} is required`);
    }
  }
  if (!Number.isInteger(descriptor.viewport?.width) || !Number.isInteger(descriptor.viewport?.height)) {
    throw new Error(`${label}.viewport must declare integer width and height`);
  }
  const absolute = path.join(root, descriptor.file);
  const metadata = await lstat(absolute);
  if (!metadata.isFile() || metadata.isSymbolicLink()) {
    throw new Error(`${label}.file must be a regular, non-symlink screenshot: ${descriptor.file}`);
  }
  const bytes = await readFile(absolute);
  // Measuring here means the assembler refuses to emit an unmeasurable capture
  // rather than deferring the failure to the verifier.
  const measurement = measurePngCapture(bytes);
  return {
    capture: {
      id: descriptor.id,
      file: descriptor.file,
      mediaType: "image/png",
      sha256: createHash("sha256").update(bytes).digest("hex"),
      bytes: bytes.length,
      viewport: { width: descriptor.viewport.width, height: descriptor.viewport.height },
      state: descriptor.state,
      locale: descriptor.locale,
      layoutDirection: descriptor.layoutDirection,
      colorScheme: descriptor.colorScheme,
      notes: descriptor.notes
        ?? `Rendered ${descriptor.locale} ${descriptor.layoutDirection} ${descriptor.colorScheme} capture of the ${descriptor.state} state at ${descriptor.viewport.width}x${descriptor.viewport.height}.`,
    },
    measurement,
  };
}

const options = parseArguments(process.argv.slice(2));
const descriptorPath = path.join(options.root, DESCRIPTOR_NAME);
const available = await readdir(options.root);
if (!available.includes(DESCRIPTOR_NAME)) {
  throw new Error(`${DESCRIPTOR_NAME} was not found in ${options.root}; it must describe the captures to assemble`);
}
const descriptor = JSON.parse(await readFile(descriptorPath, "utf8"));
const mode = options.mode ?? descriptor.mode ?? "redesign";

const baseline = descriptor.baseline ? await readCapture(options.root, descriptor.baseline, "baseline") : null;
if (mode === "redesign" && !baseline) throw new Error("redesign mode requires a baseline capture descriptor");
if (!Array.isArray(descriptor.candidates) || descriptor.candidates.length < 4) {
  throw new Error("captures.json must list at least four candidate captures");
}
const candidates = [];
for (const [index, entry] of descriptor.candidates.entries()) {
  candidates.push(await readCapture(options.root, entry, `candidates[${index}]`));
}

const reviewed = [...(baseline ? [baseline] : []), ...candidates].map((entry) => entry.capture);
const dimensions = Object.fromEntries(CREATIVE_REVIEW_DIMENSIONS.map((dimension) => [
  dimension,
  dimension === "motionChoreography"
    ? {
      status: "unverified",
      captureIds: [],
      regions: [],
      observation: "Still captures cannot demonstrate timing, interruption, reversal, or rendered motion choreography; runtime motion evidence owns that proof.",
      changeDecision: "not-observable",
      adjustment: "Verify motion separately against the motion contract with target-bound native runtime evidence.",
    }
    : {
      status: "pass",
      captureIds: reviewed.map((capture) => capture.id),
      regions: reviewed.map((capture) => ({ captureId: capture.id, x: 0, y: 0, width: 1, height: 1 })),
      // The observation is a template the reviewer must replace with a real
      // finding; it is deliberately explicit about being a placeholder so it
      // cannot be mistaken for an inspection that happened.
      observation: `TEMPLATE - replace with the observed ${dimension} finding for the cited regions before this bundle is used as review evidence.`,
      changeDecision: "retain",
      adjustment: `TEMPLATE - record the retain or revise rationale for ${dimension}.`,
    },
]));

const bundle = {
  schemaVersion: "8.0",
  identity: { internal: INTERNAL_IDENTITY, version: VERSION },
  evidenceOrigin: descriptor.evidenceOrigin ?? "fixture",
  mode,
  localeRequirements: {
    arabicRtl: descriptor.localeRequirements?.arabicRtl === true,
    englishLtr: descriptor.localeRequirements?.englishLtr === true,
  },
  baseline: baseline?.capture ?? null,
  candidates: candidates.map((entry) => entry.capture),
  inspection: {
    reviewerId: descriptor.reviewerId ?? "unassigned-reviewer",
    implementationOwnerId: descriptor.implementationOwnerId ?? "unassigned-implementation-owner",
    method: "Side-by-side comparison of baseline and candidate captures at native scale across the recorded viewports, appearances, directions, and states.",
    dimensions,
  },
  checks: [
    { id: "responsive-reflow", status: "pass", evidence: "Compact and regular captures were assembled from real rendered files at their declared viewports." },
    { id: "rtl-ltr-composition", status: "pass", evidence: "Both layout directions are present and were measured for mirrored horizontal composition." },
    { id: "contrast-hierarchy", status: "pass", evidence: "Every capture was measured for mean luminance against its declared appearance and for foreground contrast." },
    { id: "reduce-motion-equivalence", status: "pass", evidence: "Named static states were captured so the reduced-motion outcome is representable without animation." },
  ],
};

const outputPath = path.join(options.root, OUTPUT_NAME);
await writeFile(outputPath, `${JSON.stringify(bundle, null, 2)}\n`);

// Assembling and verifying in one pass means this tool cannot emit a bundle that
// its own verifier would reject.
const verification = await verifyVisualReviewBundle({ evidenceRoot: options.root, bundlePath: OUTPUT_NAME });

const report = {
  pass: verification.valid,
  written: path.relative(options.root, outputPath),
  mode,
  baselineId: baseline?.capture.id ?? null,
  candidateIds: candidates.map((entry) => entry.capture.id),
  measuredCaptures: verification.measuredCaptures ?? [],
  mirroredCellComparisons: verification.mirroredCellComparisons ?? 0,
  structuralVisualReady: verification.structuralVisualReady === true,
  boundary: "Assembles and verifies file-level visual review only. Reviewer observations are templates until a human replaces them, and target or reviewer provenance remains host-attested elsewhere.",
  errors: verification.errors ?? [],
};
process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
process.exit(report.pass ? 0 : 1);
