import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import {
  DEPLOYMENT_SENSITIVE_APIS,
  auditAppleUISource,
} from "../src/analyzers/apple-ui-source.mjs";

const PACKAGE_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

function ids(result) {
  return new Set(result.findingIds);
}

async function fixture(name) {
  return readFile(path.join(PACKAGE_ROOT, "fixtures", "source", name), "utf8");
}

test("a realistic modern SwiftUI screen produces no findings", async () => {
  const result = auditAppleUISource(await fixture("modern-safe.swift"), "swiftui");
  assert.deepEqual(result.findings, [],
    `current idiom must not be reported as a defect:\n${result.findings.map((entry) => `${entry.id}@${entry.line}: ${entry.message}`).join("\n")}`);
});

test("modern-era misuse is caught, not just legacy mistakes", async () => {
  const found = ids(auditAppleUISource(await fixture("modern-adversarial.swift"), "swiftui"));
  for (const expected of [
    "observable-paired-with-stateobject",
    "observable-paired-with-observedobject",
    "observableobject-owned-by-state",
    "legacy-navigation-view",
    "scroll-target-behavior-without-layout",
    "deprecated-onchange-signature",
    "nonisolated-unsafe-escape",
    "availability-guard-missing",
  ]) {
    assert.ok(found.has(expected), `expected finding ${expected}, got ${[...found].join(", ")}`);
  }
});

test("Observation ownership is resolved from the declaration, not the type name", () => {
  // @Observable owned by @State is correct and must not be reported.
  const correct = auditAppleUISource(`
    @Observable final class FeedStore { var rows: [Int] = [] }
    struct FeedView: View {
      @State private var store = FeedStore()
      var body: some View { Text(verbatim: "\\(store.rows.count)") }
    }
  `, "swiftui");
  assert.equal(ids(correct).has("state-reference-ownership"), false);
  assert.equal(ids(correct).has("observableobject-owned-by-state"), false);

  // The same shape with an ObservableObject is a real ownership defect.
  const legacy = auditAppleUISource(`
    final class FeedStore: ObservableObject { @Published var rows: [Int] = [] }
    struct FeedView: View {
      @State private var store = FeedStore()
      var body: some View { Text(verbatim: "\\(store.rows.count)") }
    }
  `, "swiftui");
  assert.ok(ids(legacy).has("observableobject-owned-by-state"));

  // An unresolvable type is a medium-severity prompt to confirm, not a verdict.
  const unresolved = auditAppleUISource(`
    struct FeedView: View {
      @State private var store = RemoteFeedService()
      var body: some View { Text(verbatim: "x") }
    }
  `, "swiftui");
  const finding = unresolved.findings.find((entry) => entry.id === "state-reference-ownership");
  assert.ok(finding, "an unresolved reference type should still be surfaced");
  assert.equal(finding.severity, "medium");
  assert.match(finding.message, /not in this source/u);
});

test("a plain value or unsuffixed type owned by @State is never reported", () => {
  const result = auditAppleUISource(`
    struct FeedView: View {
      @State private var query = ""
      @State private var draft = Draft()
      var body: some View { Text(verbatim: query) }
    }
    struct Draft { var title = "" }
  `, "swiftui");
  assert.equal(ids(result).has("state-reference-ownership"), false);
  assert.equal(ids(result).has("observableobject-owned-by-state"), false);
});

test("scroll target alignment is only reported when the layout anchor is absent", () => {
  const missing = auditAppleUISource(`
    @available(iOS 17.0, *)
    struct A: View { var body: some View { ScrollView { Text(verbatim: "x") }.scrollTargetBehavior(.viewAligned) } }
  `, "swiftui");
  assert.ok(ids(missing).has("scroll-target-behavior-without-layout"));

  const paired = auditAppleUISource(`
    @available(iOS 17.0, *)
    struct A: View {
      var body: some View {
        ScrollView { LazyVStack { Text(verbatim: "x") }.scrollTargetLayout() }
          .scrollTargetBehavior(.viewAligned)
      }
    }
  `, "swiftui");
  assert.equal(ids(paired).has("scroll-target-behavior-without-layout"), false);
});

test("onChange reporting distinguishes the deprecated signature from the current ones", () => {
  const deprecated = auditAppleUISource('struct A: View { var body: some View { Text(verbatim: "x").onChange(of: value) { newValue in use(newValue) } } }', "swiftui");
  assert.ok(ids(deprecated).has("deprecated-onchange-signature"));

  const zeroParameter = auditAppleUISource('struct A: View { var body: some View { Text(verbatim: "x").onChange(of: value) { reload() } } }', "swiftui");
  assert.equal(ids(zeroParameter).has("deprecated-onchange-signature"), false);

  const twoParameter = auditAppleUISource('struct A: View { var body: some View { Text(verbatim: "x").onChange(of: value) { oldValue, newValue in use(oldValue, newValue) } } }', "swiftui");
  assert.equal(ids(twoParameter).has("deprecated-onchange-signature"), false);
});

test("NavigationView is reported while NavigationStack and NavigationSplitView are not", () => {
  assert.ok(ids(auditAppleUISource('struct A: View { var body: some View { NavigationView { Text(verbatim: "x") } } }', "swiftui")).has("legacy-navigation-view"));
  assert.equal(ids(auditAppleUISource('struct A: View { var body: some View { NavigationStack { Text(verbatim: "x") } } }', "swiftui")).has("legacy-navigation-view"), false);
  assert.equal(ids(auditAppleUISource('struct A: View { var body: some View { NavigationSplitView { Text(verbatim: "x") } detail: { Text(verbatim: "y") } } }', "swiftui")).has("legacy-navigation-view"), false);
});

test("nonisolated(unsafe) is reported and ordinary nonisolated is not", () => {
  assert.ok(ids(auditAppleUISource("nonisolated(unsafe) var shared = 0", "swiftui")).has("nonisolated-unsafe-escape"));
  assert.equal(ids(auditAppleUISource("nonisolated func describe() -> String { \"x\" }", "swiftui")).has("nonisolated-unsafe-escape"), false);
});

test("the deployment-sensitive surface is gated by availability, not by symbol age", () => {
  assert.ok(DEPLOYMENT_SENSITIVE_APIS.length >= 20);
  for (const symbol of ["ContentUnavailableView", "sensoryFeedback", "containerRelativeFrame", "scrollPosition", "onGeometryChange"]) {
    assert.ok(DEPLOYMENT_SENSITIVE_APIS.includes(symbol), `${symbol} should be tracked as deployment sensitive`);
  }

  const ungated = auditAppleUISource('struct A: View { var body: some View { List { Text(verbatim: "x") }.containerRelativeFrame(.horizontal) } }', "swiftui");
  assert.ok(ids(ungated).has("availability-guard-missing"));

  const gated = auditAppleUISource('@available(iOS 17.0, *) struct A: View { var body: some View { List { Text(verbatim: "x") }.containerRelativeFrame(.horizontal) } }', "swiftui");
  assert.equal(ids(gated).has("availability-guard-missing"), false);

  // Comments and string literals must not trigger availability reporting.
  const mentionsOnly = auditAppleUISource(`
    // ContentUnavailableView and sensoryFeedback are discussed here only.
    let note = "containerRelativeFrame scrollPosition onGeometryChange"
    struct A: View { var body: some View { Text(verbatim: note) } }
  `, "swiftui");
  assert.equal(ids(mentionsOnly).has("availability-guard-missing"), false);
});

test("the legacy fixtures still behave as before the modern rules were added", async () => {
  const adversarial = ids(auditAppleUISource(await fixture("adversarial.swift"), "swiftui"));
  for (const expected of ["mutable-index-identity", "detached-task", "unsafe-force-operation", "physical-direction-layout"]) {
    assert.ok(adversarial.has(expected), `regression: ${expected} is no longer reported`);
  }
  assert.deepEqual(auditAppleUISource(await fixture("safe.swift"), "swiftui").findings, []);
  assert.deepEqual(auditAppleUISource(await fixture("false-positive.swift"), "swiftui").findings, []);
});
