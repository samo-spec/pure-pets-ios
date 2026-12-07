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

    def test_card_background_is_a_solid_white_surface_with_optical_contours(self):
        background = self.card.split("private func cardBackground(shape: RoundedRectangle)", 1)[1].split("private func cardBorderOverlay", 1)[0]
        for token in ("LinearGradient", "RadialGradient", "AngularGradient", ".overlay(", "ZStack", ".opacity(activePressFeedback"):
            self.assertNotIn(token, background)
        self.assertIn("isDark ? HomeLensPalette.darkSurface : HomeLensPalette.lightSurface", background)
        self.assertIn("shape.fill(Color.ppSurfaceElevated)", background)
        self.assertNotIn("HomeLensOpticalBackground(", background)
        self.assertIn("HomeLensOpticalBackground(", self.card)
        border = self.card.split("private func cardBorderOverlay", 1)[1].split("private struct HomeLensRangefinder", 1)[0]
        self.assertNotIn("Gradient", border)
        self.assertEqual(border.count("strokeBorder("), 1)

    def test_home_only_optical_palette(self):
        self.assertIn("private enum HomeLensPalette", self.card)
        for token in ("static let accent = Color.ppPrimary", "static let pressed = Color.ppPrimary", "static let lightSurface = Color.white", "static let darkSurface = Color.ppSurfaceElevated"):
            self.assertIn(token, self.card)
        for token in ("14606B", "91D5DD", "E8F4F5", "102C35"):
            self.assertNotIn(token, self.card)
        self.assertIn("HomeVisualTokens.cardCorner + 4", self.card)
        self.assertIn("let aperture = Circle()", self.card)
        self.assertIn("HomeLensPalette.accent.opacity(0.045)", self.card)
        self.assertIn("HomeLensPalette.pressed", self.card)
        self.assertIn("shape.fill(Color.ppSurfaceElevated)", self.card)

    def test_camera_entry_has_distinct_footer_and_optical_aperture(self):
        label = self.card.split("private struct HomeLensCardLabel: View", 1)[1].split("private struct HomeLensOpticalBackground: View", 1)[0]
        self.assertIn("private var cameraFooter", label)
        self.assertIn("private var titleBlock", label)
        self.assertIn("cameraFooter", label.split("private var titleBlock", 1)[0])
        self.assertIn("Color.ppPrimary", self.card)
        self.assertNotIn("pillShape", label)
        self.assertNotIn("Gradient", self.card)
        self.assertIn("HomeLensOpticalBackground(motionReady: motionReady)", self.card)
        self.assertIn("let aperture = Circle()", self.card)

    def test_motion_is_bounded_and_accessible(self):
        self.assertIn("isPressed && motionReady && !reduceMotion", self.card)
        self.assertIn("reduceMotion ? nil :", self.card)
        self.assertIn(".allowsHitTesting(false)", self.card)
        for token in ("private struct HomeLensOpticalBackground", "private struct HomeLensOpticalContour: Shape", "HomeLensOpticalContour(phase: 0, index: index)", "homeVerticalScrollActive", ".onChange(of: scrollActive)", ".onDisappear(perform: settleFocus)", "transaction.disablesAnimations = true", "withAnimation(.easeOut(duration: 0.28))"):
            self.assertIn(token, self.card)
        optical = self.card.split("private struct HomeLensOpticalBackground: View", 1)[1].split("private struct HomeLensOpticalContour:", 1)[0]
        self.assertNotIn(".task(", optical)
        self.assertNotIn("withAnimation", optical)
        for clock in ("TimelineView(", "repeatForever(", "Timer.", "CADisplayLink"):
            self.assertNotIn(clock, self.card)


if __name__ == "__main__":
    unittest.main()
