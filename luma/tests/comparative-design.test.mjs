import assert from "node:assert/strict";
import test from "node:test";
import { prepareInventionRound } from "../src/core/invention-strategy.mjs";
import { inventionRequest } from "./helpers/invention-fixture.mjs";
import { createToolRegistry } from "../src/mcp/tool-registry.mjs";

const request = inventionRequest({ platform: "ios", profile: "OMEGA", budgetMinutes: 90 });
test("three rounds have distinct decisions and respond to previous observations", async () => {
  const registry = createToolRegistry();
  const ids = new Set();
  for (const [i, fact] of ["VoiceOver could not reach the hidden confirmation action.",
    "Scroll caused a delayed image to reappear on the wrong item.", "تضيع المسودة عند إغلاق لوحة المفاتيح أثناء الكتابة."].entries()) {
    const packet = await registry.call("prepare_invention_round", { request, round: i + 1, priorDiscoveries: [fact] });
    const result = packet.execution.comparison;
    ids.add(result.objective);
    assert.equal(result.probes[0].id, ["direct-access","reuse","entry"][i]);
    assert.equal(result.probes[0].observedConstraint, fact);
    assert.equal(result.rendering, "RENDER_REVIEW_PENDING");
    assert.equal(packet.targetCertified, false);
  }
  assert.equal(ids.size, 3);
});
test("Arabic, reduced motion, and missing prior observations remain visible", () => {
  const missing = prepareInventionRound({request,round:2}).execution.comparison;
  assert.ok(missing.evidenceNeeded);
  assert.ok(missing.probes.some(x => x.id === "reading-order"));
  const motion = prepareInventionRound({request,round:2,priorDiscoveries:["Reversing the animation loses the current decision."]}).execution.comparison;
  assert.equal(motion.probes[0].id, "continuity");
  assert.match(motion.motionExperiment.test, /Reduce Motion/u);
  assert.notEqual(motion.contextDigest,missing.contextDigest);
});

test("compound Arabic and accessibility findings retain motion and replay risks", () => {
  const fact = "An interrupted animation loses VoiceOver focus in Arabic during offline retry while another image is loading.";
  const result = prepareInventionRound({request,round:3,priorDiscoveries:[fact]}).execution.comparison;
  const ids = new Set(result.experiments.map(x => x.id));
  for (const id of ["recovery","reading-order","direct-access","continuity","reuse"]) assert.ok(ids.has(id));
  assert.ok(result.additionalRisks.length);
  assert.equal(ids.has("entry"),false);
  assert.equal(result.probes[0].id,"continuity");
  assert.ok(result.experiments.every(x => x.rejectWhen && x.evidence === fact));
});
