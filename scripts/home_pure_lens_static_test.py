#!/usr/bin/env python3
"""Source contract guard for the Home Pure Lens entry card (not a runtime/UI test)."""
from pathlib import Path
import json
import unittest

IOS_ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
SWIFT_HOME = IOS_ROOT / "MainApp/ModrenAppVC/SwiftUIHome"


class HomePureLensContract(unittest.TestCase):
    def setUp(self):
        components = (SWIFT_HOME / "Views/HomeComponents.swift").read_text()
        self.card = (
            components.split("struct PureLensCardV2: View {", 1)[1]
            .split("// MARK: - Home Pure Lens Section V2", 1)[0]
        )
        self.home = (SWIFT_HOME / "Views/HomeView.swift").read_text()
        self.store = (SWIFT_HOME / "State/HomeStore.swift").read_text()
        self.router = (SWIFT_HOME / "Routing/HomeRouter.swift").read_text()
        self.ar = (IOS_ROOT / "ar.lproj/Localizable.strings").read_text()
        self.en = (IOS_ROOT / "en.lproj/Localizable.strings").read_text()

    def test_single_native_button_and_route(self):
        self.assertEqual(self.card.count("Button {"), 1)
        self.assertNotIn("Button(", self.card)
        self.assertIn('.accessibilityIdentifier("home.pureLens.open")', self.card)
        self.assertIn("HomePureLensSection(", self.home)
        self.assertIn("guard store.state.config.pureLensVisible", self.home)
        self.assertIn("homeStore.openPureLens()", self.home)
        self.assertIn(".accessibilityLabel(Text(verbatim: spokenAction))", self.card)
        self.assertIn(".accessibilityHint(Text(verbatim: purpose))", self.card)
        self.assertNotIn(".onTapGesture", self.card)
        self.assertIn("router.openPureLens(pet: pet)", self.store)
        self.assertIn("pureLensPresenter.present(from: owner)", self.router)

    def test_viewfinder_has_a_bundled_subject_and_reflows(self):
        self.assertIn('Image(decorative: "homeLensFalcon")', self.card)
        self.assertIn("typeSize.isAccessibilitySize", self.card)
        self.assertIn("ViewThatFits(in: .horizontal)", self.card)
        self.assertIn("accessibilityInputLabels", self.card)
        self.assertIn("opening && showsPortrait", self.card)
        self.assertIn("minimumPortraitWidth", self.card)
        for key in ("pure_lens_account_title",
                    "home_pure_lens_subtitle", "home_pure_lens_action", "home_pure_lens_a11y"):
            self.assertIn(f'Language.get("{key}"', self.card)
            self.assertIn(f'"{key}"', self.ar)
            self.assertIn(f'"{key}"', self.en)
        imageset = IOS_ROOT / "Assets.xcassets/homeLensFalcon.imageset"
        images = json.loads((imageset / "Contents.json").read_text())["images"]
        self.assertTrue(any(item.get("filename") == "falcon.jpg" for item in images))
        self.assertTrue((imageset / "falcon.jpg").is_file())

    def test_portrait_preserves_legible_copy_and_home_palette(self):
        for token in ("static let accent = Color.ppPrimary", "shape.fill(surface)",
                      "scheme == .dark ? HomeLensPalette.darkSurface : .white",
                      "contrast == .increased", "highContrast || reduceTransparency",
                      "HomeVisualTokens.cardCorner", "HomeVisualTokens.minimumTouchTarget"):
            self.assertIn(token, self.card)
        self.assertEqual(self.card.count("strokeBorder("), 1)

    def test_camera_cue_stays_with_copy_in_one_button(self):
        copy = self.card.split("private var copyAndAction: some View", 1)[1].split("private var cameraAction", 1)[0]
        self.assertIn("Text(verbatim: title)", copy)
        self.assertIn("Text(verbatim: purpose)", copy)
        self.assertIn("cameraAction", copy)
        self.assertIn('Image(systemName: "camera")', self.card)
        self.assertIn("Text(verbatim: openCamera)", self.card)
        self.assertIn(".underline(showButtonShapes)", self.card)
        self.assertIn(".contentShape(shape)", self.card)
        self.assertNotIn("cameraFooter", self.card)
        self.assertNotIn("chevron.forward", self.card)

    def test_split_focus_uses_one_crop_and_a_logical_shutter(self):
        for cue in ("if showsPortrait", "HomeLensSplitFocus(", "HomeLensFocusBrackets()",
                    "HomeLensSplitHighlight(", r".environment(\.layoutDirection, .leftToRight)",
                    "photo.offset(x: delta)", "photo.offset(x: -delta)", "ticks(unit: unit)",
                    "contactX", "shutterInk"):
            self.assertIn(cue, self.card)
        split_stage = self.card.split("private struct HomeLensSplitFocus: View {", 1)[1].split("private struct HomeLensSplitHighlight:", 1)[0]
        self.assertNotIn("GeometryReader", split_stage)
        self.assertNotIn("View, Animatable", self.card)
        self.assertEqual(self.card.count('Image(decorative: "homeLensFalcon")'), 1)
        self.assertNotIn(".lineLimit(1)", self.card)
        for cue in ("7 * focusPulse", "1 + 0.035 * focusPulse", "1 + 0.16 * focusPulse",
                    "UnitPoint(x: 0.5, y: 122.0 / 428.0)",
                    "height: 21 * unit).offset(y: axis - 18 * unit)",
                    "height: 20 * unit).offset(y: axis + 3 * unit)"):
            self.assertIn(cue, split_stage)
        self.assertIn("min(1, abs(displacement) / 4)", self.card)
        for obsolete in ("HomeLensEyeReticle", "beamOpacity", "lockPulse", "scanRightEye"):
            self.assertNotIn(obsolete, self.card)

    def test_horizontal_scrub_does_not_depend_on_the_scroll_tracking_phase(self):
        gesture = self.card.split(".updating($horizontalDrag)", 1)[1].split(".onChange", 1)[0]
        self.assertNotIn("!scrollActive", gesture)
        self.assertIn("abs(drag.width) > max(12, abs(drag.height) * 1.25)", gesture)
        self.assertIn("4.25 * travel", self.card)
        self.assertIn("width / 2 + 7 * travel * unit", self.card)
        self.assertIn("wasDragging = true", self.card)

    def test_idle_refocus_repeats_without_activating_the_camera(self):
        tap = self.card.split("Button {", 1)[1].split("} label:", 1)[0]
        self.assertIn("action()", tap)
        self.assertEqual(self.card.count("action()"), 1)
        self.assertNotIn("Task.sleep", tap)
        self.assertIn("!wasDragging", tap)
        focus = self.card.split("private func playFocus()", 1)[1].split("private func waitForFocus", 1)[0]
        intro, loop = focus.split("while !Task.isCancelled && liveOpticsActive", 1)
        self.assertIn("guard await waitForFocus(0.14)", intro)
        phases = ("duration: 0.38", "focusPulse = 1", "await waitForFocus(0.38)",
                  "response: 0.56, dampingFraction: 0.84", "focusPulse = 0",
                  "await waitForFocus(0.62)", "await waitForFocus(2.0)")
        offsets = [loop.index(phase) for phase in phases]
        self.assertEqual(offsets, sorted(offsets))
        self.assertEqual(loop.count("await waitForFocus("), 3)
        self.assertNotIn("impactOccurred", focus)
        self.assertIn("settleWithoutAnimation()", self.card)
        self.assertIn("try await Task.sleep", self.card)

    def test_one_visibility_source_per_os_and_no_forced_offscreen_start(self):
        self.assertIn("@State private var isInViewport = false", self.card)
        visibility = self.card.split("private struct HomeMotionVisibility:", 1)[1].split("\n}", 1)[0]
        modern, fallback = visibility.split("} else if #available(iOS 16.0", 1)
        self.assertIn("content.onScrollVisibilityChange", modern)
        self.assertNotIn("onGeometryChange", modern)
        self.assertIn("onGeometryChange", fallback)
        self.assertNotIn("onScrollVisibilityChange", fallback)
        self.assertNotIn("scrollVisible || globalVisible", fallback)
        pause = self.card.split("UIApplication.willResignActiveNotification", 1)[1].split(".onReceive", 1)[0]
        self.assertIn("applicationActive = false", pause)
        self.assertNotIn("== .background", pause)

    def test_focus_returns_to_rest_before_low_power_pause(self):
        focus = self.card.split("private func playFocus()", 1)[1].split("private func waitForFocus", 1)[0]
        self.assertLess(focus.index("focusPulse = 0"), focus.index("await waitForFocus(0.62)"))
        self.assertLess(focus.index("await waitForFocus(0.62)"), focus.index("hasAcquiredFocus = true"))
        self.assertIn("guard !lowPowerMode, await waitForFocus(2.0)", focus)
        shutter = self.card.split("private var cameraAction: some View", 1)[1].split("private var shutterInk", 1)[0]
        self.assertIn(".frame(width: diameter, height: diameter)", shutter)
        self.assertIn(".scaleEffect(", shutter)
        self.assertNotIn(".frame(width: diameter +", shutter)

    def test_motion_is_bounded_and_accessible(self):
        for token in ("!reduceMotion", "!voiceOverEnabled", "!switchControlEnabled",
                      "(!lowPowerMode || !hasAcquiredFocus)",
                      "reduceMotion ? nil :",
                      "motionReady && motionAllowed && isInViewport && !scrollActive",
                      "showsPortrait && !isButtonPressed && !isOpening && horizontalDrag == nil",
                      "abs(drag.width) > max(12, abs(drag.height) * 1.25)",
                      "onGeometryChange", "let globalFrame = proxy.frame(in: .global)",
                      "proxy.bounds(of: .scrollView)", "globalFrame.intersection(screen)",
                      "onScrollVisibilityChange(threshold: 0.25)",
                      ".allowsHitTesting(false)", "homeVerticalScrollActive",
                      "NSProcessInfoPowerStateDidChange",
                      "UIApplication.didBecomeActiveNotification",
                      "UIApplication.willResignActiveNotification",
                      "UIApplication.didEnterBackgroundNotification",
                      ".task(id: liveOpticsActive)", "!Task.isCancelled",
                      "transaction.disablesAnimations = true", "isEnabled && applicationActive",
                      "return !Task.isCancelled && liveOpticsActive"):
            self.assertIn(token, self.card)
        self.assertNotIn("scenePhase", self.card)
        for clock in ("TimelineView(", "repeatForever(", "Timer.", "CADisplayLink"):
            self.assertNotIn(clock, self.card)

    def test_visible_lens_owns_its_cancellable_start(self):
        row = self.home.split("case .pureLensFeature:", 1)[1].split("// MARK: Zone 2", 1)[0]
        self.assertIn("motionReady: isInitialPresentationReady && presentedOrder == nil", row)
        self.assertNotIn("HomePureLensMotionGate", self.home)
        self.assertNotIn("pureLensContentMotionReady", self.home)
        self.assertIn("applicationActive = UIApplication.shared.applicationState == .active", self.card)
        self.assertIn("HomeMotionVisibility(isInViewport: $isInViewport)", self.card)
        task = self.card.split(".task(id: liveOpticsActive)", 1)[1].split(".onDisappear", 1)[0]
        self.assertIn("guard liveOpticsActive else", task)
        self.assertIn("settleWithoutAnimation()", task)
        self.assertIn("await playFocus()", task)
        focus = self.card.split("private func playFocus()", 1)[1].split("private func waitForFocus", 1)[0]
        self.assertLess(focus.index("guard await waitForFocus("), focus.index("focusPulse = 1"))
        self.assertNotIn("onMotionSettled", focus)


if __name__ == "__main__":
    unittest.main()
