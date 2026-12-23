import assert from "node:assert/strict";
import { mkdtemp, rm } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import {
  MINIMUM_CHECK_OBSERVATION_LENGTH,
  verifyEvidenceBundle,
} from "../src/evidence/bundle.mjs";
import { createSyntheticEvidenceFixture } from "./helpers/evidence-fixture.mjs";
import { encodeFlatPng, encodeRgbPng, encodeSyntheticScreenPng } from "./helpers/png.mjs";

/**
 * These tests attack the certification path itself.
 *
 * Every case below produces a bundle that is schema-valid, correctly hashed,
 * correctly time-ordered, and correctly Ed25519-signed — exactly the shape V5
 * accepted as 1000/1000 — and then contradicts one measurable design fact. The
 * verifier must reject each one on measurement, not on paperwork.
 */
async function verifyWithOverrides(t, overrides) {
  const root = await mkdtemp(path.join(os.tmpdir(), "v6-measured-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const fixture = await createSyntheticEvidenceFixture(root, Date.now(), { overrides });
  const result = await verifyEvidenceBundle({ evidenceRoot: root, bundlePath: "bundle.json" }, fixture.hostContext);
  return { result, fixture, root };
}

test("a fully signed, correctly hashed bundle with honest measurements passes", async (t) => {
  const { result } = await verifyWithOverrides(t, {});
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.measuredDesignClaimsConsistent, true);
  assert.deepEqual(result.measurementErrors, []);
  // Structural validity still never certifies a synthetic claim scope.
  assert.equal(result.certificationEligible, false);
  assert.equal(result.synthetic, true);
});

test("a flat colour field cannot pass as a runtime state capture", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    artifactBytes: (relative) => (
      relative === "artifacts/runtime-state-loaded.png"
        ? encodeFlatPng(390, 844, [247, 247, 249])
        : undefined
    ),
  });
  assert.equal(result.valid, false);
  assert.equal(result.measuredDesignClaimsConsistent, false);
  assert.ok(result.measurementErrors.some((entry) => /single flat colour field/u.test(entry)));
  assert.ok(result.measurementErrors.some((entry) => /below the required 4.5:1/u.test(entry)));
  // The paperwork was intact: this is purely a measurement failure.
  assert.equal(result.targetHashesCurrent, true);
  assert.equal(result.independentAttestationsValid, true);
});

test("an illegible low-contrast capture is rejected even with perfect paperwork", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    artifactBytes: (relative) => {
      if (relative !== "artifacts/runtime-state-loaded.png") return undefined;
      // Near-white text on white: a real composition that no one can read.
      const rgb = Buffer.alloc(390 * 844 * 3, 250);
      for (let row = 40; row < 500; row += 18) {
        for (let column = 24; column < 330; column += 1) {
          const offset = ((row * 390) + column) * 3;
          rgb[offset] = 233;
          rgb[offset + 1] = 233;
          rgb[offset + 2] = 236;
        }
      }
      return encodeRgbPng(390, 844, rgb);
    },
  });
  assert.equal(result.valid, false);
  assert.ok(result.measurementErrors.some((entry) => /below the required 4.5:1/u.test(entry)));
});

test("an inverted appearance claim is caught by measured luminance", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    // The bytes are a genuine light-mode screen; the metadata claims dark.
    captureFor: (relative, capture) => (
      relative === "artifacts/runtime-state-empty.png"
        ? { ...capture, colorScheme: "dark" }
        : capture
    ),
    artifactBytes: (relative) => (
      relative === "artifacts/runtime-state-empty.png"
        ? encodeSyntheticScreenPng({ width: 390, height: 844, colorScheme: "light", seed: 4_242 })
        : undefined
    ),
  });
  assert.equal(result.valid, false);
  assert.ok(result.measurementErrors.some((entry) => /declares dark appearance but measures mean relative luminance/u.test(entry)));
});

test("two state captures that are the same rendered screen are rejected as duplicates", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    artifactBytes: (relative) => (
      relative.startsWith("artifacts/runtime-state-")
        // Identical pixels for both declared states; the SHA-256 values still
        // differ from each other only because the declared states differ.
        ? encodeSyntheticScreenPng({ width: 390, height: 844, colorScheme: "light", seed: 555 })
        : undefined
    ),
    captureFor: (relative, capture) => (
      relative === "artifacts/runtime-state-empty.png" ? { ...capture, colorScheme: "light" } : capture
    ),
  });
  assert.equal(result.valid, false);
  assert.ok(result.measurementErrors.some((entry) => /perceptually identical/u.test(entry)));
});

test("an RTL capture that reuses the LTR arrangement fails the mirroring measurement", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    artifactBytes: (relative) => (
      // Both directions get the identical LTR composition. Declaring one of them
      // RTL does not make the layout reflow.
      relative.startsWith("artifacts/rtl-localization-runtime-")
        ? encodeSyntheticScreenPng({ width: 390, height: 844, layoutDirection: "ltr", seed: 61 })
        : undefined
    ),
  });
  assert.equal(result.valid, false);
  assert.ok(
    result.measurementErrors.some((entry) => /perceptually identical|does not measure as a mirrored composition/u.test(entry)),
    result.measurementErrors.join("\n"),
  );
});

test("a bilingual manifest with no comparable direction pair cannot claim RTL parity", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    // Break the pairing by putting the two directions in different appearances.
    captureFor: (relative, capture) => (
      relative === "artifacts/rtl-localization-runtime-ar.png"
        ? { ...capture, colorScheme: "dark" }
        : capture
    ),
    artifactBytes: (relative) => (
      relative === "artifacts/rtl-localization-runtime-ar.png"
        ? encodeSyntheticScreenPng({ width: 390, height: 844, colorScheme: "dark", layoutDirection: "rtl", seed: 61 })
        : undefined
    ),
  });
  assert.equal(result.valid, false);
  assert.ok(result.measurementErrors.some((entry) => /requires one state captured in both directions/u.test(entry)));
});

test("a frame-pacing regression cannot be narrated away", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    performanceMetrics: (document) => ({
      ...document,
      scenarios: document.scenarios.map((entry, index) => (
        index === 0 ? { ...entry, p99FrameMs: 26.4, droppedFrames: 310 } : entry
      )),
    }),
  });
  assert.equal(result.valid, false);
  assert.equal(result.measuredDesignClaimsConsistent, false);
  assert.ok(result.measurementErrors.some((entry) => /exceeds the 8.33ms budget for a 120Hz device/u.test(entry)));
  assert.ok(result.measurementErrors.some((entry) => /dropped .* of frames, above the 1.00% budget/u.test(entry)));
});

test("performance metrics claiming a different device than the run are rejected", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    performanceMetrics: (document) => ({
      ...document,
      device: { ...document.device, model: "iPhone 17 Pro Max" },
    }),
  });
  assert.equal(result.valid, false);
  assert.ok(result.measurementErrors.some((entry) => /device.model does not match the host-anchored capture device/u.test(entry)));
});

test("a criterion cannot pass on a sentence fragment", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    observationFor: (kind, id) => (
      kind === "runtime-state" && id === "native-screen-capture"
        // 30 characters: enough for V5's 24-character floor, rejected by V8.
        ? "Looks good and hierarchy fine."
        : undefined
    ),
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => new RegExp(`at least ${MINIMUM_CHECK_OBSERVATION_LENGTH} characters`, "u").test(entry)));
});

test("a long observation made of repeated filler is rejected", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    observationFor: (kind, id) => (
      kind === "runtime-state" && id === "state-coverage"
        // Well past the length floor, but only three distinct terms.
        ? "quality quality quality quality quality quality quality quality quality quality quality quality quality good good good good good good"
        : undefined
    ),
  });
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((entry) => /distinct terms/u.test(entry)));
});

test("an opaque Instruments blob is no longer accepted as a performance measurement", async (t) => {
  const { result } = await verifyWithOverrides(t, {
    performanceMetrics: () => ({ note: "trace attached separately" }),
  });
  assert.equal(result.valid, false);
  assert.ok(result.measurementErrors.some((entry) => /performance metrics is missing/u.test(entry)));
});
