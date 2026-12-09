#!/usr/bin/env python3
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift"
AR = ROOT / "Pure Pets/ar.lproj/Localizable.strings"
EN = ROOT / "Pure Pets/en.lproj/Localizable.strings"


class HomeCompanionSwitcherApexTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = SOURCE.read_text(encoding="utf-8")
        cls.ar = AR.read_text(encoding="utf-8")
        cls.en = EN.read_text(encoding="utf-8")
        cls.identity = cls.source.split("struct HomeCompanionIdentity: View", 1)[1].split(
            "struct HomeCompanionTag: View", 1
        )[0]

    def test_switcher_uses_expanded_adaptive_sheet_and_scrollable_content(self):
        self.assertIn("screenHeight * 0.88", self.identity)
        self.assertIn("screenHeight * 0.62", self.identity)
        self.assertIn("sheet.detents = [.large()]", self.identity)
        self.assertIn("CompanionExpandedSheetConfiguration", self.identity)
        sheet = self.identity.split("private func companionSwitcherSheet", 1)[1].split(
            "// iOS 15 has no SwiftUI detents", 1
        )[0]
        self.assertIn("ScrollView(.vertical, showsIndicators: false)", sheet)
        self.assertIn("home.hero.switchPet.close", sheet)
        self.assertIn("home.hero.switchPet.manageCompanions", sheet)

    def test_companion_rows_use_real_profile_images_and_selected_state(self):
        rows = self.identity.split("private func companionSwitcherRows", 1)[1].split(
            "private func identity(pet:", 1
        )[0]
        self.assertIn("candidate.imageURL", rows)
        self.assertIn("HomeRemoteImage(", rows)
        self.assertIn("candidate.id == pet.id", rows)
        self.assertIn("home.hero.switchPet.pet.\\(candidate.id)", rows)
        self.assertIn("checkmark", rows)
        self.assertIn("home.hero.switchPet.browseAllCategories", rows)

    def test_selected_row_has_no_decorative_circle_glow_and_uses_aligned_gradients(self):
        rows = self.identity.split("private func switcherRow<", 1)[1].split(
            "private func identity(pet:", 1
        )[0]
        self.assertNotIn("Circle()\n                        .fill(Color.ppPrimary.opacity(0.055))", rows)
        self.assertNotIn("offset(x: -38, y: 28)", rows)
        self.assertIn("startPoint: .leading", rows)
        self.assertIn("endPoint: .trailing", rows)
        self.assertIn("Color.ppPrimary.opacity(0.72)", rows)
        self.assertIn("Color.ppPrimary.opacity(0.18)", rows)
        self.assertIn("Image(systemName: \"checkmark\")", rows)

    def test_no_invented_personality_copy_and_real_manage_action(self):
        self.assertIn("onOpenProfiles()", self.identity)
        self.assertIn("home_companion_manage_pets_hint", self.identity)
        self.assertNotIn("مخلص ونشيط", self.identity)
        self.assertNotIn("مبهج وفضولي", self.identity)
        self.assertNotIn("هادئة وحنونة", self.identity)

    def test_accessibility_dynamic_type_and_rtl_support_are_retained(self):
        self.assertIn("typeSize.isAccessibilitySize", self.identity)
        self.assertIn('.multilineTextAlignment(.leading)', self.identity)
        self.assertIn('.frame(maxWidth: .infinity, alignment: .leading)', self.identity)
        self.assertIn("accessibilityIdentifier", self.identity)

    def test_new_switcher_copy_is_localized_once_in_both_languages(self):
        keys = (
            "home_companion_switch_subtitle",
            "home_companion_active_badge",
            "home_companion_all_scope_active_badge",
            "home_companion_manage_pets_hint",
        )
        for key in keys:
            self.assertEqual(self.ar.count(f'"{key}" ='), 1, key)
            self.assertEqual(self.en.count(f'"{key}" ='), 1, key)


if __name__ == "__main__":
    unittest.main(verbosity=2)
