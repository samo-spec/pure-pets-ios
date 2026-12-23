import { createHash } from "node:crypto";
import { mkdtemp, mkdir, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { CREATIVE_REVIEW_DIMENSIONS } from "../../src/core/creative-direction.mjs";
import { INTERNAL_IDENTITY, VERSION } from "../../src/core/identity.mjs";
import { verifyVisualReviewBundle } from "../../src/core/visual-review.mjs";
import { encodeSyntheticScreenPng } from "./png.mjs";

const COMPACT = Object.freeze({ width: 393, height: 852 });
const REGULAR = Object.freeze({ width: 768, height: 1024 });

// Deterministic per-capture seed so each screenshot is a structurally distinct,
// measurable composition rather than a flat colour field.
function seedFor(id) {
  return createHash("sha256").update(id).digest().readUInt32BE(0) % 100_000;
}

async function writeCapture(root, id, viewport, locale, layoutDirection, colorScheme, state) {
  const relative = `screenshots/${id}.png`;
  const bytes = encodeSyntheticScreenPng({
    width: viewport.width,
    height: viewport.height,
    colorScheme,
    layoutDirection,
    seed: seedFor(id),
  });
  const absolute = path.join(root, ...relative.split("/"));
  await mkdir(path.dirname(absolute), { recursive: true });
  await writeFile(absolute, bytes);
  return {
    id,
    file: relative,
    mediaType: "image/png",
    sha256: createHash("sha256").update(bytes).digest("hex"),
    bytes: bytes.length,
    viewport,
    state,
    locale,
    layoutDirection,
    colorScheme,
    notes: `Real PNG fixture for ${locale} ${layoutDirection} ${colorScheme} ${state} visual inspection.`,
  };
}

function reviewBundle(baseline, candidates) {
  const reviewedCaptures = [baseline, ...candidates];
  const dimensions = Object.fromEntries(CREATIVE_REVIEW_DIMENSIONS.map((dimension) => [dimension,
    dimension === "motionChoreography"
      ? {
        status: "unverified",
        captureIds: [],
        regions: [],
        observation: "Still screenshots cannot demonstrate timing, interruption, reversal, or rendered motion choreography.",
        changeDecision: "not-observable",
        adjustment: "Verify motion separately with target-bound native runtime evidence and the explicit motion contract.",
      }
      : {
        status: "pass",
        captureIds: reviewedCaptures.map((capture) => capture.id),
        regions: reviewedCaptures.map((capture) => ({ captureId: capture.id, x: 0, y: 0, width: 1, height: 1 })),
        observation: `Side-by-side rendered inspection found an intentional ${dimension} decision in the candidate composition.`,
        changeDecision: "retain",
        adjustment: "Retain this bounded composition decision because the cited pixels preserve task hierarchy across the review cell.",
      },
  ]));
  return {
    schemaVersion: "8.0",
    identity: { internal: INTERNAL_IDENTITY, version: VERSION },
    evidenceOrigin: "fixture",
    mode: "redesign",
    localeRequirements: { arabicRtl: true, englishLtr: true },
    baseline,
    candidates,
    inspection: {
      reviewerId: "independent-fixture-reviewer",
      implementationOwnerId: "fixture-implementation-owner",
      method: "Side-by-side comparison at native scale across baseline and candidate state captures.",
      dimensions,
    },
    checks: [
      { id: "responsive-reflow", status: "pass", evidence: "Compact and regular viewports maintain the intended content order." },
      { id: "rtl-ltr-composition", status: "pass", evidence: "Arabic RTL and English LTR have authored directional composition." },
      { id: "contrast-hierarchy", status: "pass", evidence: "Light and dark screenshots preserve the semantic hierarchy." },
      { id: "reduce-motion-equivalence", status: "pass", evidence: "Named static states represent the same causal outcome with motion reduced." },
    ],
  };
}

/**
 * Builds a valid review set, applies a mutation, and verifies the result. The
 * mutation may also write files, so it receives the root.
 */
export async function visualFixture(t, mutate = null) {
  const root = await mkdtemp(path.join(os.tmpdir(), "swiftymax-nextgen-v8-visual-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const baseline = await writeCapture(root, "baseline-ar", COMPACT, "ar", "rtl", "light", "ready");
  const candidates = [
    // A mirrored pair: same state, viewport, and appearance in both directions,
    // so RTL mirroring is measurable rather than merely declared.
    await writeCapture(root, "candidate-ar-compact", COMPACT, "ar", "rtl", "light", "ready"),
    await writeCapture(root, "candidate-en-compact", COMPACT, "en", "ltr", "light", "ready"),
    await writeCapture(root, "candidate-ar-regular", REGULAR, "ar", "rtl", "dark", "expanded"),
    await writeCapture(root, "candidate-en-regular", REGULAR, "en", "ltr", "dark", "expanded"),
  ];
  const bundle = reviewBundle(baseline, candidates);
  if (mutate) await mutate(bundle, { root, baseline, candidates });
  await writeFile(path.join(root, "visual-review.json"), `${JSON.stringify(bundle, null, 2)}\n`);
  const result = await verifyVisualReviewBundle({ evidenceRoot: root, bundlePath: "visual-review.json" });
  return { result, root, baseline, candidates, bundle };
}

