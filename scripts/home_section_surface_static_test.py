"""Home surface source contracts; visual runtime verification is separate."""
from pathlib import Path
import unittest

VIEWS = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views"

class HomeSectionSurfaceContract(unittest.TestCase):
    def test_canvas_preserved_and_edges_distinct(self):
        home = (VIEWS / "HomeView.swift").read_text()
        tokens = (VIEWS / "HomeComponents.swift").read_text()
        self.assertIn("Color.homeCanvas.ignoresSafeArea()", home)
        self.assertIn("return Color.ppSurfaceBorder.opacity(colorScheme == .dark ? 0.65 : 0.45)", tokens)
        self.assertIn("contrast == .increased ? 1.5 : 0.5", tokens)
    def test_shelf_restores_original_shared_width(self):
        source = (VIEWS / "HomeComponents.swift").read_text()
        shelf = source.split("private var shelfWidth: CGFloat {", 1)[1].split("    var body:", 1)[0]
        self.assertIn("HomeCarouselMetrics.cardWidth(", shelf)
        self.assertIn("accessibility: dynamicTypeSize.isAccessibilitySize", shelf)
        self.assertNotIn("isServiceSection ?", shelf)
        self.assertIn("min(176, max(148, width))", source)
        self.assertIn("cardWidth: shelfWidth", source)
        self.assertIn("railCards(cards, width: shelfWidth)", source)
    def test_home_shelf_uses_opaque_elevated_surface(self):
        zones = (VIEWS / "PPHomeZoneComponents.swift").read_text()
        universal = (VIEWS.parents[2] / "PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
        self.assertIn("if isHomeFeedShelf { return .ppSurfaceElevated }", universal)
        self.assertIn(".background(Color.ppSurfaceElevated, in: shape)", zones)
    def test_adoption_and_priority_card_keep_original_border_treatment(self):
        home = (VIEWS / "HomeView.swift").read_text()
        adoption = home.split("private struct HomeAdoptionSection: View", 1)[1].split("private struct HomeOrderContextSheet", 1)[0]
        zones = (VIEWS / "PPHomeZoneComponents.swift").read_text()
        priority = zones.split("private struct HomeDestinationLine: View", 1)[1].split("// MARK: - Live priority", 1)[0]
        for section in (adoption, priority):
            self.assertNotIn("HomeVisualTokens.cardBorder(", section)
if __name__ == "__main__":
    unittest.main()
