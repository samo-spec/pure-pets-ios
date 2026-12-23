import assert from "node:assert/strict";
import test from "node:test";

import { planVisualValidation } from "../src/core/validation-plan.mjs";
import { createToolRegistry } from "../src/mcp/tool-registry.mjs";
import { ANDROID_UX_DOMAINS } from "../src/core/android-ux-contract.mjs";

test("Android is a real native visual validation platform, not an unspecified other", () => {
  const result = planVisualValidation({
    target: { platform: "android", requiresArabicEnglish: true },
    mode: "review",
    capabilities: { imageInspection: true },
  });
  assert.equal(result.validInput, true);
  assert.equal(result.platform, "android");
  assert.ok(result.recommendedTools.some((line) => /Android Studio/i.test(line)));
  assert.ok(result.blockers.some((line) => /Android|device/i.test(line)));
  assert.match(result.nativeProofBoundary, /device/i);
});

test("The V10 MCP registry exposes both distinct read-only Android tools", async () => {
  const registry = createToolRegistry();
  assert.equal(registry.definitions.length, 51);
  for (const name of ["audit_android_compose_source", "validate_android_ux_contract"]) {
    const definition = registry.definitions.find((value) => value.name === name);
    assert.equal(definition.annotations.readOnlyHint, true);
  }
  const audit = await registry.call("audit_android_compose_source", {
    source: 'Text("Buy now")', expectedFont: "Beiruti",
  });
  assert.equal(audit.readOnly, true);
  assert.ok(audit.findingIds.includes("hardcoded-user-facing-string"));
  const contract = await registry.call("validate_android_ux_contract", {
    contract: {
      target: { platform: "android", screen: "Home", module: "consumer", navigation: "activity" },
      authority: {
        typography: "src/theme/Type.kt", fontFamily: "Beiruti",
        tokens: "src/theme/Color.kt", localization: "res/values-ar/strings.xml",
        backend: "current Infra contract",
      },
      domains: Object.fromEntries(ANDROID_UX_DOMAINS.map((name) => [name, {
        decision: "Preserve target architecture and verify source-bound behavior.",
        owner: "Current named screen owner",
        verification: "unverified",
      }])),
    },
  });
  assert.equal(contract.valid, true);
  assert.equal(contract.certified, false);
  assert.equal(contract.readOnly, true);
});
