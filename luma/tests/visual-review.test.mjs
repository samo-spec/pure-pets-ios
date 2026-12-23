import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdtemp, mkdir, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import { CREATIVE_REVIEW_DIMENSIONS } from "../src/core/creative-direction.mjs";
import { INTERNAL_IDENTITY, VERSION } from "../src/core/identity.mjs";
import { verifyVisualReviewBundle } from "../src/core/visual-review.mjs";
import { encodeFlatPng, encodeSyntheticScreenPng, encodeZeroFilledPng } from "./helpers/png.mjs";

// Each scenario is its own test. Node's runner stops a test at the first failed
// assertion, so the previous single-test arrangement meant one regression hid
// every later scenario in this file.

const COMPACT = Object.freeze({ width: 393, height: 852 });
const REGULAR = Object.freeze({ width: 1440, height: 960 });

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
async function scenario(t, mutate = null) {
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

test("verifies a real PNG-backed responsive visual review but never certifies a fixture target", async (t) => {
  const { result, baseline, candidates } = await scenario(t);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.structuralVisualReady, true);
  assert.equal(result.visualReady, false);
  assert.equal(result.targetProvenanceVerified, false);
  assert.equal(result.reviewerProvenanceVerified, false);
  assert.equal(result.certificationEligible, false);
  assert.equal(result.targetCertified, false);
  assert.equal(result.candidateCount, 4);
  assert.equal(result.bundle.evidenceOrigin, "fixture");
  assert.deepEqual(new Set(result.captureIds), new Set([baseline.id, ...candidates.map((entry) => entry.id)]));
  assert.equal(result.motionRuntimeVerified, false);
});

test("reports the measured appearance, contrast, and mirroring it actually computed", async (t) => {
  const { result } = await scenario(t);
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.measuredCaptures.length, 4);
  assert.ok(result.mirroredCellComparisons >= 1, "a bilingual review must compare at least one mirrored cell");
  assert.equal(result.baseline.perceptualHash.length, 32);
  for (const capture of result.measuredCaptures) {
    assert.ok(capture.estimatedTextContrast >= result.pixelMeasurementPolicy.minimumTextContrast);
    assert.equal(capture.perceptualHash.length, 32);
    assert.ok(capture.width >= COMPACT.width);
  }
  // Light and dark captures must not measure the same brightness.
  const luminances = result.measuredCaptures.map((capture) => capture.meanLuminance);
  assert.ok(Math.max(...luminances) - Math.min(...luminances) > 0.2);
});

test("self-declared target origin and reviewer identity never unlock visual workflow", async (t) => {
  const { result } = await scenario(t, (bundle) => {
    bundle.evidenceOrigin = "target";
    bundle.inspection.reviewerId = "self-declared-independent-reviewer";
  });
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.structuralVisualReady, true);
  assert.equal(result.visualReady, false);
  assert.equal(result.targetProvenanceVerified, false);
  assert.equal(result.reviewerProvenanceVerified, false);
  assert.equal(result.certificationEligible, false);
  assert.ok(result.provenanceBlockers.some((entry) => /self-declared|declaration/u.test(entry)));
});

test("a dimension citing one capture cannot stand in for a side-by-side comparison", async (t) => {
  const { result } = await scenario(t, (bundle, { candidates }) => {
    bundle.inspection.dimensions.productSpecificity.captureIds = [candidates[0].id];
    bundle.inspection.dimensions.productSpecificity.regions = [
      { captureId: candidates[0].id, x: 0, y: 0, width: 1, height: 1 },
    ];
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => /at least two unique verified captures/u.test(entry)));
  assert.ok(result.errors.some((entry) => /baseline and at least one candidate/u.test(entry)));
});

test("a verified capture that no dimension inspects is a coverage gap", async (t) => {
  let uncitedId;
  const { result } = await scenario(t, (bundle, { candidates }) => {
    uncitedId = candidates[3].id;
    for (const dimension of CREATIVE_REVIEW_DIMENSIONS) {
      if (dimension === "motionChoreography") continue;
      const entry = bundle.inspection.dimensions[dimension];
      entry.captureIds = entry.captureIds.filter((id) => id !== uncitedId);
      entry.regions = entry.regions.filter((region) => region.captureId !== uncitedId);
    }
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => entry.includes(`do not cite verified capture ${uncitedId}`)));
});

test("a zero-filled pixel payload cannot serve as rendered evidence", async (t) => {
  const { result } = await scenario(t, async (bundle, { root }) => {
    const relative = "screenshots/zero-filled.png";
    const bytes = encodeZeroFilledPng(COMPACT.width, COMPACT.height);
    await writeFile(path.join(root, ...relative.split("/")), bytes);
    bundle.candidates[0] = {
      ...bundle.candidates[0],
      file: relative,
      sha256: createHash("sha256").update(bytes).digest("hex"),
      bytes: bytes.length,
    };
  });
  assert.equal(result.valid, false);
  assert.equal(result.structuralVisualReady, false);
  assert.equal(result.certificationEligible, false);
  assert.ok(result.errors.some((entry) => /zero-filled pixel payload/u.test(entry)));
});

test("a flat colour field cannot serve as rendered evidence", async (t) => {
  const { result } = await scenario(t, async (bundle, { root }) => {
    const relative = "screenshots/flat.png";
    const bytes = encodeFlatPng(COMPACT.width, COMPACT.height, [247, 247, 249]);
    await writeFile(path.join(root, ...relative.split("/")), bytes);
    bundle.candidates[0] = {
      ...bundle.candidates[0],
      file: relative,
      sha256: createHash("sha256").update(bytes).digest("hex"),
      bytes: bytes.length,
    };
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => /single flat colour field/u.test(entry)));
  assert.ok(result.errors.some((entry) => /below the required 4.5:1/u.test(entry)));
});

test("an inverted appearance claim is caught by measured luminance", async (t) => {
  const { result } = await scenario(t, (bundle) => {
    // The bytes are a real light-mode capture; only the declaration changes.
    bundle.candidates[0] = { ...bundle.candidates[0], colorScheme: "dark" };
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => /declares dark appearance but measures mean relative luminance/u.test(entry)));
});

test("an RTL capture reusing the LTR arrangement fails the mirroring measurement", async (t) => {
  const { result } = await scenario(t, async (bundle, { root }) => {
    // Overwrite the Arabic compact capture with the English LTR composition.
    const relative = "screenshots/candidate-ar-compact.png";
    const bytes = encodeSyntheticScreenPng({
      width: COMPACT.width,
      height: COMPACT.height,
      colorScheme: "light",
      layoutDirection: "ltr",
      seed: seedFor("candidate-en-compact"),
    });
    await writeFile(path.join(root, ...relative.split("/")), bytes);
    bundle.candidates[0] = {
      ...bundle.candidates[0],
      sha256: createHash("sha256").update(bytes).digest("hex"),
      bytes: bytes.length,
    };
  });
  assert.equal(result.valid, false);
  assert.ok(
    result.errors.some((entry) => /perceptually identical|does not measure as a mirrored composition/u.test(entry)),
    result.errors.join("\n"),
  );
});

test("a bilingual review with no comparable direction pair cannot claim RTL parity", async (t) => {
  const { result } = await scenario(t, (bundle) => {
    // Push the two compact directions into different appearances so no cell pairs.
    bundle.candidates[1] = { ...bundle.candidates[1], state: "unpaired-state" };
    bundle.candidates[3] = { ...bundle.candidates[3], state: "another-unpaired-state" };
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => /so mirroring can be measured/u.test(entry)));
});

test("a tampered capture hash fails closed", async (t) => {
  const { result } = await scenario(t, (bundle) => {
    bundle.candidates[0].sha256 = "0".repeat(64);
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => entry.includes("hash mismatch")));
});

test("two captures declaring the same hash are not distinct rendered captures", async (t) => {
  const { result } = await scenario(t, (bundle) => {
    bundle.candidates[1] = { ...bundle.candidates[1], sha256: bundle.candidates[0].sha256 };
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => entry.includes("distinct rendered capture")));
});

test("M10 a still image cannot be presented as motion proof", async (t) => {
  const { result } = await scenario(t, (bundle, { candidates }) => {
    bundle.inspection.dimensions.motionChoreography = {
      status: "pass",
      captureIds: [candidates[0].id],
      regions: [{ captureId: candidates[0].id, x: 0, y: 0, width: 1, height: 1 }],
      observation: "The static image is incorrectly presented as evidence that motion timing and interruption are correct.",
      changeDecision: "retain",
      adjustment: "No runtime motion was captured even though this statement attempts to claim that proof.",
    };
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => entry.includes("still screenshots cannot prove motion")));
});

test("a lossy JPEG cannot carry appearance-bearing visual evidence", async (t) => {
  const { result } = await scenario(t, (bundle) => {
    bundle.candidates[0] = { ...bundle.candidates[0], mediaType: "image/jpeg" };
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => /incomplete capture metadata/u.test(entry)));
});
