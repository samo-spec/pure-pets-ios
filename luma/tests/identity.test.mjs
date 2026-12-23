import assert from "node:assert/strict";
import test from "node:test";

import {
  IDENTITY,
  IDENTITY_FIELDS,
  INTERNAL_IDENTITY,
  MCP_SERVER_IDENTITY,
  VERSION,
  VISIBLE_IDENTITY,
  assertLumaIdentity,
  validateLumaIdentity,
  assertNextGenV8Identity,
  validateNextGenV8Identity,
} from "../src/core/identity.mjs";

test("pins every active identity surface to LUMA", () => {
  assert.equal(INTERNAL_IDENTITY, "luma");
  assert.equal(VISIBLE_IDENTITY, "LUMA");
  assert.equal(VERSION, "1.0.0");
  assert.equal(MCP_SERVER_IDENTITY, "luma-tools");
  assert.equal(Object.isFrozen(IDENTITY), true);
  assert.deepEqual(Object.keys(IDENTITY), IDENTITY_FIELDS);
  assert.equal(validateLumaIdentity({ ...IDENTITY }).valid, true);
  assert.equal(validateNextGenV8Identity({ ...IDENTITY }).valid, true);
});

test("rejects a legacy, partial, or display-only identity", () => {
  const legacy = validateLumaIdentity({ ...IDENTITY, internal: "swiftymax-category-defining-v3" });
  assert.equal(legacy.valid, false);
  assert.match(legacy.errors.join("\n"), /internal must be exactly luma/);

  const partial = validateLumaIdentity({ internal: INTERNAL_IDENTITY, visible: VISIBLE_IDENTITY });
  assert.equal(partial.valid, false);
  assert.ok(partial.errors.some((error) => error.startsWith("version must be exactly")));
  assert.equal(validateLumaIdentity(VISIBLE_IDENTITY).valid, false);
});

test("assertion returns a defensive copy and fails closed", () => {
  const copy = assertLumaIdentity({ ...IDENTITY });
  assert.notEqual(copy, IDENTITY);
  assert.deepEqual(copy, IDENTITY);
  assert.throws(() => assertLumaIdentity({ ...IDENTITY, mcpServer: "old-tools" }), /LUMA identity mismatch/);
  assert.throws(() => assertNextGenV8Identity({ ...IDENTITY, mcpServer: "old-tools" }), /LUMA identity mismatch/);
});
