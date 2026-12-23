import assert from "node:assert/strict";
import { writeFile } from "node:fs/promises";
import path from "node:path";
import test from "node:test";

import { evaluateRenderedInvention, RENDERED_INVENTION_DIMENSIONS } from "../src/core/rendered-invention.mjs";
import { inventionPortfolio } from "./helpers/invention-fixture.mjs";
import { visualFixture } from "./helpers/visual-fixture.mjs";

test("render-aware invention binds actual image bytes and keeps qualitative reviews advisory", async (t) => {
  const { root, result: visual, candidates, baseline } = await visualFixture(t);
  assert.equal(visual.valid, true, visual.errors.join("\n"));
  const portfolio = inventionPortfolio();
  await writeFile(path.join(root, "portfolio.json"), `${JSON.stringify(portfolio)}\n`);
  const input = { evidenceRoot: root, bundlePath: "visual-review.json", portfolioPath: "portfolio.json" };
  const packet = await evaluateRenderedInvention(input);
  assert.equal(packet.valid, true, packet.errors.join("\n"));
  assert.equal(packet.status, "AWAITING_PIXEL_JUDGMENT");
  assert.equal(packet.advisoryReady, false);
  assert.equal(packet.subjectiveJudgment, "UNVERIFIED");
  const review = {
    visualBundleSha256: packet.reviewPacket.visualBundleSha256,
    portfolioSha256: packet.reviewPacket.portfolioSha256,
    selectedConceptId: "horizon", reviewerId: "synthetic-independent-pixel-reviewer",
    method: "host-model-image-inspection",
    dimensions: Object.fromEntries(RENDERED_INVENTION_DIMENSIONS.map((dimension) => [dimension, {
      status: "pass",
      observation: `Synthetic fixture judgment for ${dimension}: visible task emphasis and responsibility remain legible across the captured states.`,
      correction: "Retain this synthetic fixture treatment for the contract test; no real product visual acceptance is claimed.",
      regions: candidates.map((capture) => ({ captureId: capture.id, x: 0.1, y: 0.1, width: 0.8, height: 0.8 })),
    }])),
  };
  async function checkReview(mutate) {
    const candidate = structuredClone(review);
    if (mutate) mutate(candidate);
    await writeFile(path.join(root, "review.json"), `${JSON.stringify(candidate)}\n`);
    return evaluateRenderedInvention({ ...input, reviewPath: "review.json" });
  }
  await t.test("valid qualitative findings preserve target and motion proof boundaries", async () => {
    const result = await checkReview();
    assert.equal(result.valid, true, result.errors.join("\n"));
    assert.equal(result.advisoryReady, true);
    assert.equal(result.targetCertified, false);
    assert.equal(result.judgmentProvenanceVerified, false);
    assert.ok(result.nonObservableFromStills.includes("motion-quality"));
    assert.equal(result.measured.length, 4);
  });
  await t.test("failed and unverified judgments demand correction without inventing numeric scores", async () => {
    for (const status of ["fail", "unverified"]) {
      const result = await checkReview((value) => { value.dimensions.originality.status = status; });
      assert.equal(result.valid, true);
      assert.equal(result.advisoryReady, false);
      assert.equal(result.status, "CORRECT_OR_VERIFY_FINDINGS");
    }
  });
  await t.test("stale review binding, self-review, and perfect-score fields are rejected", async () => {
    for (const mutate of [
      (value) => { value.visualBundleSha256 = "0".repeat(64); },
      (value) => { value.selectedConceptId = "responsibility"; },
      (value) => { value.reviewerId = portfolio.selection.creativeAuthorId.toUpperCase(); },
      (value) => { value.method = "source-code-only"; },
      (value) => { value.dimensions.originality.score = 100; },
      (value) => { delete value.dimensions.originality; },
    ]) {
      const result = await checkReview(mutate);
      assert.equal(result.valid, false);
      assert.equal(result.targetCertified, false);
    }
  });
  await t.test("baseline-only and out-of-bounds regions cannot stand for candidate inspection", async () => {
    const baselineOnly = await checkReview((value) => {
      for (const finding of Object.values(value.dimensions)) finding.regions = [{ captureId: baseline.id, x: 0, y: 0, width: 1, height: 1 }];
    });
    assert.equal(baselineOnly.valid, false);
    const bounds = await checkReview((value) => { value.dimensions.typography.regions[0].x = 0.9; });
    assert.equal(bounds.valid, false);
  });
  await t.test("changed portfolio bytes invalidate the previous review", async () => {
    portfolio.request.constraints.push("A new source-bound adaptation constraint changes this target portfolio.");
    await writeFile(path.join(root, "portfolio.json"), `${JSON.stringify(portfolio)}\n`);
    const result = await checkReview();
    assert.equal(result.valid, false);
    assert.ok(result.errors.some((error) => error.includes("stale")));
  });
});

test("rendered evaluation fails closed on missing, malformed, or traversing inputs", async () => {
  assert.equal((await evaluateRenderedInvention(null)).valid, false);
  const missing = await evaluateRenderedInvention({ evidenceRoot: "/missing-v8-evidence", bundlePath: "visual.json", portfolioPath: "portfolio.json" });
  assert.equal(missing.status, "BLOCKED/UNVERIFIED");
  const traversal = await evaluateRenderedInvention({ evidenceRoot: "/tmp", bundlePath: "../escape.json", portfolioPath: "portfolio.json" });
  assert.equal(traversal.valid, false);
});
