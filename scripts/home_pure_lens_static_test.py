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
        for key in ("pure_lens_account_section", "pure_lens_account_title",
                    "home_pure_lens_subtitle", "home_pure_lens_action", "home_pure_lens_a11y"):
            self.assertIn(f'Language.get("{key}"', self.card)
            self.assertIn(f'"{key}"', self.ar)
            self.assertIn(f'"{key}"', self.en)
        imageset = IOS_ROOT / "Assets.xcassets/homeLensFalcon.imageset"
        images = json.loads((imageset / "Contents.json").read_text())["images"]
        self.assertTrue(any(item.get("filename") == "falcon.jpg" for item in images))
        self.assertTrue((imageset / "falcon.jpg").is_file())

    def test_solid_surface_and_home_palette(self):
        for token in ("static let accent = Color.ppPrimary", "static let lightSurface = Color.white",
                      "static let darkSurface = Color.ppSurfaceElevated", "shape.fill(Color.ppSurfaceElevated)",
                      "isDark ? HomeLensPalette.darkSurface : HomeLensPalette.lightSurface",
                      "contrast == .increased", "reduceTransparency", "HomeVisualTokens.cardCorner"):
            self.assertIn(token, self.card)
        for token in ("Gradient", "14606B", "91D5DD", "E8F4F5", "102C35"):
            self.assertNotIn(token, self.card)
        self.assertEqual(self.card.count("strokeBorder("), 1)

    def test_camera_cue_stays_with_copy_in_one_button(self):
        copy = self.card.split("private var copyAndAction: some View", 1)[1].split("private var compactCard", 1)[0]
        self.assertIn("titleBlock", copy)
        self.assertIn("cameraAction", copy)
        self.assertIn('Image(systemName: "camera")', self.card)
        self.assertIn("Text(verbatim: openCamera)", self.card)
        self.assertIn(".underline(showButtonShapes)", self.card)
        self.assertIn(".contentShape(shape)", self.card)
        self.assertNotIn("cameraFooter", self.card)
        self.assertNotIn("chevron.forward", self.card)

    def test_trailing_portrait_does_not_crowd_accessibility_text(self):
        accessible = self.card.split("if typeSize.isAccessibilitySize {", 1)[1].split("} else", 1)[0]
        self.assertIn("copyAndAction", accessible)
        self.assertNotIn("HomeLensPortrait", accessible)
        self.assertIn("HomeLensSplitLayout", self.card)
        self.assertIn("compactCard", self.card)
        self.assertIn("HomeLensPortraitEdge(isRTL: rtl", self.card)
        self.assertIn("direction == .rightToLeft", self.card)
        self.assertIn("HomeLensFocusBrackets()", self.card)
        self.assertNotIn("HomeLensOpticalContour", self.card)
        self.assertNotIn(".lineLimit(1)", self.card)

    def test_motion_is_bounded_and_accessible(self):
        for token in ("isPressed && motionReady && !reduceMotion", "reduceMotion ? nil :",
                      ".allowsHitTesting(false)", "homeVerticalScrollActive",
                      ".onChange(of: scrollActive)", ".onChange(of: reduceMotion)",
                      ".onChange(of: scenePhase)", ".onDisappear(perform: settleFocus)",
                      "transaction.disablesAnimations = true", "motionAlreadyPlayed",
                      "onMotionSettled()", "guard !hasAcquiredFocus", "withAnimation(.easeOut("):
            self.assertIn(token, self.card)
        for clock in ("TimelineView(", "repeatForever(", "Timer.", "CADisplayLink", ".task("):
            self.assertNotIn(clock, self.card)


if __name__ == "__main__":
    unittest.main()
