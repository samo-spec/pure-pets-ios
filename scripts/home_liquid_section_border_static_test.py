"""Scope and appearance contract for Home section perimeter only."""
from pathlib import Path
import unittest
VIEWS = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views"
class LiquidBorderContract(unittest.TestCase):
    def test_only_loaded_home_sections_inject_selected_accent(self):
        source = (VIEWS / "HomeView.swift").read_text()
        self.assertEqual(source.count(".environment(\\.homeSectionBorderAccent, selectedMainKindAccent)"), 1)
        self.assertIn("HomeLiquidSectionBorder", source)
    def test_static_optical_border_is_accessible(self):
        source = (VIEWS / "HomeComponents.swift").read_text()
        part = source.split("struct HomeLiquidSectionBorder", 1)[1].split("enum HomeCarouselMetrics", 1)[0]
        for token in ("LinearGradient", "strokeBorder", "accessibilityReduceTransparency", "allowsHitTesting(false)", "accessibilityHidden(true)", "0.75"):
            self.assertIn(token, part)
        self.assertNotIn("TimelineView", part)
    def test_section_gateways_use_border_not_internal_controls(self):
        zones = (VIEWS / "PPHomeZoneComponents.swift").read_text()
        care = zones.split("struct PPHomePetCareCard: View",1)[1].split("private struct PPHomeCareOrbit",1)[0]
        self.assertIn("HomeLiquidSectionBorder", care)
        quick = zones.split("struct PPHomeQuickActionSurface",1)[1].split("enum PPMarketplaceQuickActionTone",1)[0]
        self.assertNotIn("HomeLiquidSectionBorder", quick)
if __name__ == "__main__":
    unittest.main()
