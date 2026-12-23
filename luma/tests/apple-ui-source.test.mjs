import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

import {
  ADVERSARIAL_FINDING_IDS,
  ANALYZER_CLASSIFICATION,
  auditAppleUISource,
} from "../src/analyzers/apple-ui-source.mjs";

const fixture = (name) => readFile(new URL(`../fixtures/source/${name}`, import.meta.url), "utf8");
const hasFinding = (result, id) => result.findingIds.includes(id);

const MOTION_REVIEW_FINDINGS = new Set([
  "decorative-infinite-animation",
  "repeating-motion-lifecycle-missing",
  "reduce-motion-missing",
  "long-ui-animation-duration",
  "ease-in-ui-animation",
  "scale-zero-animation",
  "animated-layout-mutation",
]);

function motionReviewFindings(result) {
  return result.findings.filter((finding) => MOTION_REVIEW_FINDINGS.has(finding.id));
}

test("labels every source result as bounded STATIC_HINT evidence", async () => {
  const result = auditAppleUISource(await fixture("safe.swift"));
  assert.equal(result.classification, ANALYZER_CLASSIFICATION);
  assert.equal(result.classification, "STATIC_HINT");
  assert.match(result.scope, /does not typecheck, link, build, or prove native runtime behavior/i);
  assert.equal(result.requiresStructuredAnalysis, true);
  assert.equal(result.requiresBuildVerification, true);
  assert.equal(result.requiresNativeRuntimeVerification, true);
  assert.ok(result.limitations.every((limitation) => limitation.length > 20));
});

test("detects every V8 adversarial Swift source category", async () => {
  const result = auditAppleUISource(await fixture("adversarial.swift"), "swiftui");
  const ids = new Set(result.findingIds);
  for (const id of ADVERSARIAL_FINDING_IDS) {
    assert.equal(ids.has(id), true, `missing adversarial finding: ${id}\n${JSON.stringify(result.findings, null, 2)}`);
  }
  assert.equal(result.findings.every((finding) => finding.classification === "STATIC_HINT"), true);
  assert.equal(result.findings.every((finding) => Number.isInteger(finding.line) && finding.line > 0), true);
});

test("detects Objective-C selector, direction, gesture, and accessibility risks", async () => {
  const result = auditAppleUISource(await fixture("adversarial.m"));
  assert.equal(result.language, "objective-c");
  for (const id of [
    "objc-bridge-selector-risk",
    "physical-direction-layout",
    "gesture-only-essential-action",
    "accessibility-name-missing",
  ]) assert.ok(result.findingIds.includes(id), `${id} was not detected`);
});

test("accepts a strong localized, semantic, value-scoped SwiftUI fixture", async () => {
  const result = auditAppleUISource(await fixture("safe.swift"));
  assert.equal(result.language, "swiftui");
  assert.deepEqual(result.findings, []);
});

test("does not promote comments, documentation strings, stable model UUIDs, or retained tasks into findings", async () => {
  const result = auditAppleUISource(await fixture("false-positive.swift"));
  assert.deepEqual(result.findings, []);
});

test("handles edge cases without treating localization keys as hardcoded copy", () => {
  const localizedKey = auditAppleUISource('import SwiftUI\nstruct Edge: View { var body: some View { Text("edge.title") } }');
  assert.equal(localizedKey.findingIds.includes("hardcoded-user-facing-string"), false);

  const hardcoded = auditAppleUISource('import SwiftUI\nstruct Edge: View { var body: some View { Text("Visible title") } }');
  assert.equal(hardcoded.findingIds.includes("hardcoded-user-facing-string"), true);

  const commentOnly = auditAppleUISource('// Task.detached { }\n// Text("Hardcoded")\nstruct Value {}');
  assert.deepEqual(commentOnly.findings, []);
});

test("distinguishes retained tasks from unowned tasks and requires cancellation", () => {
  const retained = auditAppleUISource('var work: Task<Void, Never>?\nfunc start() { work?.cancel(); work = Task { guard !Task.isCancelled else { return } } }');
  assert.equal(retained.findingIds.includes("unstructured-task"), false);
  assert.equal(retained.findingIds.includes("cancellation-missing"), false);

  const unowned = auditAppleUISource('func start() { Task { await refresh() } }');
  assert.equal(unowned.findingIds.includes("unstructured-task"), true);
  assert.equal(unowned.findingIds.includes("cancellation-missing"), true);
});

test("requires Reduce Motion review for every meaningful SwiftUI motion API family", () => {
  const cases = [
    ["animation modifier", "Color.clear.animation(.easeOut, value: isVisible)"],
    ["withAnimation", "func update() { withAnimation(.easeOut) { isVisible.toggle() } }"],
    ["Transaction constructor", "var transaction = Transaction(animation: .easeOut)"],
    ["Transaction assignment", "var transaction = Transaction()\ntransaction.animation = .easeOut"],
    ["transaction modifier", "Color.clear.transaction { transaction in transaction.animation = .easeOut }"],
    ["transition", "Color.clear.transition(.opacity)"],
    ["contentTransition", "Text(value).contentTransition(.numericText())"],
    ["navigationTransition", "Color.clear.navigationTransition(.zoom(sourceID: itemID, in: namespace))"],
    ["matchedGeometryEffect", "Color.clear.matchedGeometryEffect(id: itemID, in: namespace)"],
    ["TimelineView animation schedule", "TimelineView(.animation) { _ in Color.clear }"],
    ["symbolEffect", "Image(systemName: icon).symbolEffect(.pulse, value: phase)"],
    ["scrollTransition", "Color.clear.scrollTransition { content, phase in content.opacity(phase.isIdentity ? 1 : 0.5) }"],
    ["phaseAnimator modifier", "Color.clear.phaseAnimator([false, true]) { content, _ in content }"],
    ["keyframeAnimator modifier", "Color.clear.keyframeAnimator(initialValue: 0, trigger: phase) { content, _ in content } keyframes: { _ in }"],
    ["PhaseAnimator view", "PhaseAnimator([false, true]) { _ in Color.clear }"],
    ["KeyframeAnimator view", "KeyframeAnimator(initialValue: 0) { _, _ in Color.clear } keyframes: { _ in }"],
  ];

  for (const [family, source] of cases) {
    const result = auditAppleUISource(source, "swiftui");
    assert.equal(hasFinding(result, "reduce-motion-missing"), true, `${family} did not require Reduce Motion review`);
    assert.equal(result.findings.find((finding) => finding.id === "reduce-motion-missing")?.classification, "STATIC_HINT");
  }
});

test("requires Reduce Motion review for UIKit, Core Animation, display-link, and Objective-C families", () => {
  const cases = [
    ["UIView.animate", "UIView.animate(withDuration: 0.2) { view.alpha = 0 }", "uikit-swift"],
    ["UIView.animateKeyframes", "UIView.animateKeyframes(withDuration: 0.2, delay: 0) { }", "uikit-swift"],
    ["UIView.transition", "UIView.transition(with: view, duration: 0.2, options: []) { }", "uikit-swift"],
    ["UIViewPropertyAnimator", "let animator = UIViewPropertyAnimator(duration: 0.2, curve: .easeOut) { view.alpha = 0 }", "uikit-swift"],
    ["CABasicAnimation", "let animation = CABasicAnimation(keyPath: \"opacity\")", "uikit-swift"],
    ["CAKeyframeAnimation", "let animation = CAKeyframeAnimation(keyPath: \"position\")", "uikit-swift"],
    ["CAAnimationGroup", "let animation = CAAnimationGroup()", "uikit-swift"],
    ["CASpringAnimation", "let animation = CASpringAnimation(keyPath: \"transform.scale\")", "uikit-swift"],
    ["CATransition", "let transition = CATransition()\ntransition.type = .fade", "uikit-swift"],
    ["CADisplayLink", "let link = CADisplayLink(target: self, selector: #selector(step))", "uikit-swift"],
    ["UIViewControllerAnimatedTransitioning", "final class RouteAnimator: NSObject, UIViewControllerAnimatedTransitioning {}", "uikit-swift"],
    ["interactive controller transition", "let interaction = UIPercentDrivenInteractiveTransition()", "uikit-swift"],
    ["Objective-C UIView animation", "[UIView animateWithDuration:0.2 animations:^{ self.view.alpha = 0; }];", "objective-c"],
    ["Objective-C UIView keyframes", "[UIView animateKeyframesWithDuration:0.2 delay:0 options:0 animations:^{} completion:nil];", "objective-c"],
    ["Objective-C UIView transition", "[UIView transitionWithView:self.view duration:0.2 options:0 animations:^{} completion:nil];", "objective-c"],
    ["Objective-C CABasicAnimation", "CABasicAnimation *animation = [CABasicAnimation animation];", "objective-c"],
    ["Objective-C CATransition", "CATransition *transition = [CATransition animation];", "objective-c"],
    ["Objective-C custom controller transition", "@interface RouteAnimator : NSObject <UIViewControllerAnimatedTransitioning> @end", "objective-c"],
    ["Objective-C display link", "CADisplayLink *link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];", "objective-c"],
  ];

  for (const [family, source, language] of cases) {
    const result = auditAppleUISource(source, language);
    assert.equal(hasFinding(result, "reduce-motion-missing"), true, `${family} did not require Reduce Motion review`);
  }
});

test("does not accept false flags or unrelated Reduce Motion code as a motion path", () => {
  const falseFlag = auditAppleUISource(`
    let reduceMotion = false
    UIView.animate(withDuration: 0.2) { view.alpha = 0 }
  `, "uikit-swift");
  assert.equal(hasFinding(falseFlag, "reduce-motion-missing"), true);

  const declaredButUnused = auditAppleUISource(`
    @Environment(\\.accessibilityReduceMotion) var reduceMotion
    var body: some View {
      Color.clear.animation(.easeOut, value: isVisible)
    }
  `, "swiftui");
  assert.equal(hasFinding(declaredButUnused, "reduce-motion-missing"), true);

  const unrelatedFunction = auditAppleUISource(`
    func updateAccessibilityPreference() {
      if UIAccessibility.isReduceMotionEnabled { recordPreference() }
    }
    func reveal() {
      UIView.animate(withDuration: 0.2) { view.alpha = 1 }
    }
  `, "uikit-swift");
  assert.equal(hasFinding(unrelatedFunction, "reduce-motion-missing"), true);
});

test("accepts explicit Reduce Motion paths across SwiftUI, UIKit, and Objective-C", () => {
  const swiftUI = auditAppleUISource(`
    @Environment(\\.accessibilityReduceMotion) var reduceMotion
    func update() { withAnimation(reduceMotion ? nil : .easeOut) { isVisible.toggle() } }
  `, "swiftui");
  assert.equal(hasFinding(swiftUI, "reduce-motion-missing"), false);

  const uiKit = auditAppleUISource(`
    if UIAccessibility.isReduceMotionEnabled { view.alpha = 0 }
    else { UIView.animate(withDuration: 0.2) { view.alpha = 0 } }
  `, "uikit-swift");
  assert.equal(hasFinding(uiKit, "reduce-motion-missing"), false);

  const objectiveC = auditAppleUISource(`
    if (UIAccessibilityIsReduceMotionEnabled()) { self.view.alpha = 0; }
    else { [UIView animateWithDuration:0.2 animations:^{ self.view.alpha = 0; }]; }
  `, "objective-c");
  assert.equal(hasFinding(objectiveC, "reduce-motion-missing"), false);
});

test("flags explicit long UI durations but does not guess variable or boundary durations", () => {
  const cases = [
    "Color.clear.animation(.easeOut(duration: 0.31), value: isVisible)",
    "UIView.animate(withDuration: 0.45) { view.alpha = 0 }",
    "UIView.transition(with: view, duration: .6, options: []) { }",
    "let animator = UIViewPropertyAnimator(duration: 0.75, curve: .easeOut) { }",
    "let animation = CABasicAnimation()\nanimation.duration = 1.0",
    "[UIView animateWithDuration:0.4 animations:^{}];",
  ];
  for (const source of cases) {
    const result = auditAppleUISource(source);
    const finding = result.findings.find((candidate) => candidate.id === "long-ui-animation-duration");
    assert.ok(finding, `long duration was not detected: ${source}`);
    assert.equal(finding.severity, "medium");
    assert.match(finding.message, /source-backed|exception/i);
  }

  const boundary = auditAppleUISource("Color.clear.animation(.easeOut(duration: 0.3), value: isVisible)");
  assert.equal(hasFinding(boundary, "long-ui-animation-duration"), false);
  const variable = auditAppleUISource("UIView.animate(withDuration: configuredDuration) { view.alpha = 0 }");
  assert.equal(hasFinding(variable, "long-ui-animation-duration"), false);
});

test("flags ease-in UI motion without confusing ease-in-out", () => {
  const swiftUI = auditAppleUISource("withAnimation(.easeIn(duration: 0.2)) { isVisible.toggle() }");
  assert.equal(hasFinding(swiftUI, "ease-in-ui-animation"), true);
  assert.equal(swiftUI.findings.find((finding) => finding.id === "ease-in-ui-animation")?.severity, "high");

  const uiKit = auditAppleUISource("UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn]) { view.alpha = 0 }");
  assert.equal(hasFinding(uiKit, "ease-in-ui-animation"), true);

  const objectiveC = auditAppleUISource("animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];", "objective-c");
  assert.equal(hasFinding(objectiveC, "ease-in-ui-animation"), true);

  const safe = auditAppleUISource("withAnimation(.easeInOut(duration: 0.2)) { isVisible.toggle() }");
  assert.equal(hasFinding(safe, "ease-in-ui-animation"), false);
});

test("flags animated zero scale while accepting subtle nonzero scale", () => {
  const swiftUI = auditAppleUISource("Color.clear.scaleEffect(0).animation(.easeOut, value: isVisible)");
  assert.equal(hasFinding(swiftUI, "scale-zero-animation"), true);

  const uiKit = auditAppleUISource(`
    UIView.animate(withDuration: 0.2) {
      view.transform = CGAffineTransform(scaleX: 0, y: 0)
    }
  `, "uikit-swift");
  assert.equal(hasFinding(uiKit, "scale-zero-animation"), true);

  const objectiveC = auditAppleUISource(`
    [UIView animateWithDuration:0.2 animations:^{
      self.view.transform = CGAffineTransformMakeScale(0.0, 0.0);
    }];
  `, "objective-c");
  assert.equal(hasFinding(objectiveC, "scale-zero-animation"), true);

  const subtle = auditAppleUISource("Color.clear.scaleEffect(0.95).animation(.easeOut, value: isVisible)");
  assert.equal(hasFinding(subtle, "scale-zero-animation"), false);
});

test("flags animation-driven frame, constraint, and layout mutations", () => {
  const swiftUI = auditAppleUISource("Color.clear.frame(width: expanded ? 240 : 120).animation(.easeOut, value: expanded)");
  assert.equal(hasFinding(swiftUI, "animated-layout-mutation"), true);

  const uiKit = auditAppleUISource(`
    UIView.animate(withDuration: 0.2) {
      widthConstraint.constant = 240
      view.layoutIfNeeded()
    }
  `, "uikit-swift");
  assert.equal(hasFinding(uiKit, "animated-layout-mutation"), true);

  const objectiveC = auditAppleUISource("[UIView animateWithDuration:0.2 animations:^{ [self.card setFrame:targetFrame]; }];", "objective-c");
  assert.equal(hasFinding(objectiveC, "animated-layout-mutation"), true);

  const staticFrame = auditAppleUISource("Color.clear.frame(width: 240)");
  assert.equal(hasFinding(staticFrame, "animated-layout-mutation"), false);
});

test("flags repeating and display-link motion without a paired lifecycle stop", () => {
  const forever = auditAppleUISource("Color.clear.animation(.linear.repeatForever(autoreverses: true), value: phase)");
  assert.equal(hasFinding(forever, "decorative-infinite-animation"), true);
  assert.equal(hasFinding(forever, "repeating-motion-lifecycle-missing"), true);

  const uiKit = auditAppleUISource("UIView.animate(withDuration: 0.2, delay: 0, options: [.repeat, .autoreverse]) { view.alpha = 0 }");
  assert.equal(hasFinding(uiKit, "repeating-motion-lifecycle-missing"), true);

  const displayLink = auditAppleUISource("let displayLink = CADisplayLink(target: self, selector: #selector(step))");
  assert.equal(hasFinding(displayLink, "repeating-motion-lifecycle-missing"), true);

  const unrelatedTaskCancellation = auditAppleUISource(`
    var task: Task<Void, Never>?
    let displayLink = CADisplayLink(target: self, selector: #selector(step))
    func viewDidDisappear(_ animated: Bool) { task?.cancel() }
  `);
  assert.equal(hasFinding(unrelatedTaskCancellation, "repeating-motion-lifecycle-missing"), true);

  const unrelatedRepeatCancellation = auditAppleUISource(`
    Color.clear.animation(.linear.repeatForever(), value: phase)
      .onDisappear { task?.cancel() }
  `);
  assert.equal(hasFinding(unrelatedRepeatCancellation, "repeating-motion-lifecycle-missing"), true);

  const ownedDisplayLink = auditAppleUISource(`
    var displayLink: CADisplayLink?
    func startMotion() {
      displayLink = CADisplayLink(target: self, selector: #selector(step))
    }
    func viewDidDisappear(_ animated: Bool) {
      displayLink?.invalidate()
    }
  `);
  assert.equal(hasFinding(ownedDisplayLink, "repeating-motion-lifecycle-missing"), false);

  const controlled = auditAppleUISource(`
    @Environment(\\.accessibilityReduceMotion) var reduceMotion
    Color.clear.animation(reduceMotion ? nil : .linear.repeatForever(), value: phase)
      .onDisappear { layer.removeAllAnimations() }
  `);
  assert.equal(hasFinding(controlled, "repeating-motion-lifecycle-missing"), false);

  const finite = auditAppleUISource("let animation = CABasicAnimation()\nanimation.repeatCount = 1");
  assert.equal(hasFinding(finite, "repeating-motion-lifecycle-missing"), false);
});

test("does not infer motion from comments, strings, identity transitions, or explicit no-animation APIs", () => {
  const source = `
    // withAnimation { } UIView.animate(withDuration: 1) { } CABasicAnimation CADisplayLink
    /* .transition(.opacity) .symbolEffect(.pulse) .repeatForever() */
    let documentation = "withAnimation, UIView.animate, CABasicAnimation, CADisplayLink, scaleEffect(0), easeIn"
    UIView.performWithoutAnimation { view.alpha = 0 }
    Color.clear.animation(nil, value: isVisible)
      .transition(.identity)
      .transaction { $0.animation = nil }
    let transaction = Transaction(animation: nil)
    TimelineView(.animation(paused: true)) { _ in Color.clear }
    UIView.animate(withDuration: 0) { view.alpha = 0 }
  `;
  const result = auditAppleUISource(source);
  assert.deepEqual(motionReviewFindings(result), []);
});

test("bounds source size and rejects unsupported language modes", () => {
  assert.throws(() => auditAppleUISource(null), /must be a string/);
  assert.throws(() => auditAppleUISource("x".repeat(1_000_001)), /1 MB/);
  assert.throws(() => auditAppleUISource("Button()", "javascript"), /language must be/);
});
