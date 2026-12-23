import test from "node:test";
import assert from "node:assert/strict";
import { auditAppleUISource } from "../src/analyzers/apple-ui-source.mjs";

test("optional Swift compiler pass parses valid Swift syntax without certifying target", () => {
  const source = [
    "import SwiftUI",
    "struct SyntaxProbe: View {",
    "  var body: some View { Text(\"Hello\") }",
    "}",
  ].join("\n");
  const result = auditAppleUISource(source, "swiftui", { syntaxCheck: true });
  assert.equal(result.targetCertified, false);
  assert.ok(["PARSED_SYNTAX_ONLY", "UNAVAILABLE"].includes(result.syntaxValidation.status));
  if (result.syntaxValidation.status === "PARSED_SYNTAX_ONLY") {
    assert.equal(result.syntaxValidation.compiler, "swiftc");
    assert.equal(result.syntaxValidation.phase, "parse-only");
    assert.deepEqual(result.syntaxValidation.errors, []);
  }
});

test("optional Swift compiler pass rejects malformed syntax when compiler is present", () => {
  const result = auditAppleUISource("struct Broken { var body = }", "uikit-swift", { syntaxCheck: true });
  if (result.syntaxValidation.status !== "UNAVAILABLE") {
    assert.equal(result.syntaxValidation.status, "SYNTAX_ERROR");
    assert.ok(result.syntaxValidation.errors.length > 0);
  }
  assert.equal(result.targetCertified, false);
});

test("Objective-C source never gets falsely sent to the Swift parser", () => {
  const result = auditAppleUISource("@interface Probe : NSObject @end", "objective-c", { syntaxCheck: true });
  assert.equal(result.syntaxValidation, undefined);
  assert.equal(result.targetCertified, false);
});
