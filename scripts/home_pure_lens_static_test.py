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
        self.assertIn("router.openPureLens(pet: pet)", self.store)
        self.assertIn("pureLensPresenter.present(from: owner)", self.router)

    def test_viewfinder_has_a_bundled_subject_and_reflows(self):
        self.assertIn('Image(decorative: "homeLensFalcon")', self.card)
        self.assertIn("typeSize.isAccessibilitySize", self.card)
        self.assertIn("ViewThatFits(in: .horizontal)", self.card)
        self.assertIn("accessibilityInputLabels", self.card)
        for key in ("pure_lens_account_title", "home_pure_lens_subtitle", "home_pure_lens_action", "home_pure_lens_a11y"):
            self.assertIn(f'"{key}"', self.ar)
            self.assertIn(f'"{key}"', self.en)
        imageset = IOS_ROOT / "Assets.xcassets/homeLensFalcon.imageset"
        images = json.loads((imageset / "Contents.json").read_text())["images"]
        self.assertTrue(any(item.get("filename") == "falcon.jpg" for item in images))
        self.assertTrue((imageset / "falcon.jpg").is_file())

    def test_optical_aura_does_not_expand_card_background(self):
        background = self.card.split("private func cardBackground(shape: RoundedRectangle)", 1)[1].split("private func cardBorderOverlay", 1)[0]
        # Overlay inherits the card fill's bounds, unlike a ZStack with a 240pt child.
        self.assertNotIn("ZStack {", background)
        self.assertIn(".overlay(alignment: .trailing) {", background)
        self.assertIn(".clipShape(shape)", background)
        self.assertIn(".frame(width: 240, height: 240)", background)

    def test_home_only_optical_palette(self):
        self.assertIn("private enum HomeLensPalette", self.card)
        for token in ("static let accent = Color.ppPrimary", "static let pressed = Color.ppPrimary", "Color(red: 0.974, green: 0.967, blue: 0.971)", "Color(red: 0.10, green: 0.10, blue: 0.12)"):
            self.assertIn(token, self.card)
        for token in ("14606B", "91D5DD", "E8F4F5", "102C35"):
            self.assertNotIn(token, self.card)
        self.assertIn("HomeVisualTokens.cardCorner + 4", self.card)
        self.assertIn("PPCorner.medium + 4", self.card)
        self.assertIn("HomeLensPalette.accent.opacity(0.045)", self.card)
        self.assertIn("pillShape.fill(HomeLensPalette.pressed)", self.card)
        self.assertIn("shape.fill(Color.ppSurfaceElevated)", self.card)

    def test_press_is_the_only_source_of_viewfinder_motion(self):
        self.assertIn("isPressed && motionReady && !reduceMotion", self.card)
        self.assertIn("reduceMotion ? nil :", self.card)
        self.assertIn(".allowsHitTesting(false)", self.card)
        for clock in ("TimelineView(", "repeatForever(", "Timer.", "CADisplayLink"):
            self.assertNotIn(clock, self.card)


if __name__ == "__main__":
    unittest.main()
