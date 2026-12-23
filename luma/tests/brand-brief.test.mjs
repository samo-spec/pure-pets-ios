import assert from "node:assert/strict";
import test from "node:test";

import { validateBrandBrief } from "../src/core/brand-brief.mjs";

import {purePetsBrief} from "./helpers/brand-fixture.mjs";

test("accepts a source-bound Arabic-first Pure Pets brand brief", () => {
  const result = validateBrandBrief(purePetsBrief());
  assert.equal(result.valid, true, result.errors.join("\n"));
  assert.equal(result.brandBriefStructureValid, true);
  assert.equal(result.purePetsReady, false); // Declared evidence alone cannot grant approval.
  assert.equal(result.semanticRoles.length, 7);
});

test("rejects raw color invention, an English-first brief, and logo reconstruction", () => {
  const brief = purePetsBrief();
  brief.localeOrder = ["en", "ar"];
  brief.colorRoles[0].token = "#CB2654";
  brief.logoUse.reconstructionForbidden = false;
  const result = validateBrandBrief(brief);
  assert.equal(result.valid, false);
  assert.ok(result.errors.some((error) => error.includes("Arabic-first")));
  assert.ok(result.errors.some((error) => error.includes("ppPrimary")));
  assert.ok(result.errors.some((error) => error.includes("reconstructionForbidden")));
});
