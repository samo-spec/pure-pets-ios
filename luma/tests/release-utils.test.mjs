import assert from "node:assert/strict";
import test from "node:test";

import { assertSafeRelative } from "../scripts/lib/release-utils.mjs";

test("release paths accept only normalized POSIX-relative names", () => {
  assert.equal(assertSafeRelative("skills/v3/SKILL.md"), "skills/v3/SKILL.md");
  for (const value of [
    "../escape",
    "nested/../escape",
    "./hidden",
    "nested//file",
    "nested/",
    "nested\\file",
    "line\nentry",
    "/absolute",
    "C:/absolute",
  ]) {
    assert.throws(() => assertSafeRelative(value), /must|traversal|relative|POSIX/i, value);
  }
});
