import assert from "node:assert/strict";
import test from "node:test";
import { ANDROID_UX_DOMAINS, validateAndroidUXContract } from "../src/core/android-ux-contract.mjs";

const base = () => ({
  target: { platform: "android", screen: "Home", module: "consumer", navigation: "activity" },
  authority: {
    typography: "app/src/main/java/com/purepets/purepets/ui/theme/Type.kt",
    fontFamily: "Beiruti",
    tokens: "app/src/main/java/com/purepets/purepets/ui/theme/Color.kt",
    localization: "app/src/main/res/values-ar/strings.xml",
    backend: "live source and Infra authority required",
  },
  domains: Object.fromEntries(ANDROID_UX_DOMAINS.map((id) => [id, {
    decision: `Source-bound ${id} strategy preserving real implementation and verified ownership.`,
    owner: "existing screen state and route owner",
    verification: "unverified",
  }])),
});

test("An Android contract has 11 required independent domains", () => {
  assert.equal(ANDROID_UX_DOMAINS.length, 11);
  const result = validateAndroidUXContract(base());
  assert.equal(result.valid, true);
  assert.equal(result.structurallyComplete, true);
  assert.equal(result.certified, false);
  assert.equal(result.readyForProduction, false);
  assert.equal(result.status, "BLOCKED/UNVERIFIED");
});

test("Rejects missing domains and imaginary production readiness", () => {
  const draft = base();
  delete draft.domains.accessibility;
  const result = validateAndroidUXContract(draft);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((value) => value.includes("accessibility")));
});

test("Rejects unknown owner, empty decisions and unbound font", () => {
  const draft = base();
  draft.authority.fontFamily = "unknown";
  draft.domains.navigation.owner = "";
  const result = validateAndroidUXContract(draft);
  assert.equal(result.valid, false);
  assert.ok(result.errors.length >= 2);
});

test("Rejects filler decisions and unsupported contract fields", () => {
  const filler = base();
  filler.domains.accessibility.decision = "foo";
  assert.equal(validateAndroidUXContract(filler).valid, false);

  const unknown = base();
  unknown.domains.navigation.productionReady = true;
  unknown.target.device = "claimed-device";
  const result = validateAndroidUXContract(unknown);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("unsupported field productionReady")));
  assert.ok(result.errors.some((error) => error.includes("unsupported field device")));
});

test("Caller-declared verification is surfaced but never trusted as target evidence", () => {
  const draft = base();
  for (const domain of Object.values(draft.domains)) domain.verification = "verified";
  const result = validateAndroidUXContract(draft);
  assert.equal(result.callerDeclaredVerifiedDomains.length, 11);
  assert.equal(result.authorityBindingVerified, false);
  assert.equal(result.sourceEvidenceVerified, false);
  assert.equal(result.certified, false);
});

test("Cannot accept Apple platform or self-certified runtime assertions", () => {
  const draft = base();
  draft.target.platform = "ios";
  draft.domains.motion.verification = "certified";
  const result = validateAndroidUXContract(draft);
  assert.equal(result.valid, false);
});

test("Stated verification never certifies target without independent evidence binding", () => {
  const draft = base();
  for (const domain of Object.values(draft.domains)) domain.verification = "verified";
  const result = validateAndroidUXContract(draft);
  assert.equal(result.valid, true);
  assert.equal(result.certified, false);
  assert.equal(result.readyForProduction, false);
  assert.match(result.blockers.join(" "), /independent/i);
});
