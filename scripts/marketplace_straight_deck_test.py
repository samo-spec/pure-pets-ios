"""Static contract for the marketplace deck canopy and results seam."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
DATA = ROOT / "MainApp/ModrenAppVC/PPDataView"
SCREEN = (DATA / "PPMarketplaceDataViewScreen.swift").read_text(encoding="utf-8")
SOURCE = (DATA / "PPMarketplaceDataViewComponents.swift").read_text(encoding="utf-8")
GEOMETRY = SOURCE.split("private enum PPMarketplaceLivingApertureGeometry {", 1)[1].split(
    "private struct PPMarketplaceLivingApertureStrokeShape", 1
)[0]


class StraightDeck(unittest.TestCase):
    def test_canopy_and_stroke_share_a_fixed_baseline(self):
        self.assertIn("static func seamY(in rect: CGRect)", GEOMETRY)
        self.assertEqual(GEOMETRY.count("let y = seamY(in: rect)"), 2)
        self.assertNotIn("addCurve(", GEOMETRY)
        self.assertNotIn("sin(", GEOMETRY)
        self.assertNotIn("addArchCurves", GEOMETRY)
        self.assertIn("path.addLine(to: CGPoint(x: trailingX, y: y))", GEOMETRY)

    def test_restored_hero_dock_and_canopy_are_active(self):
        self.assertIn("PPMarketplaceHero(", SCREEN)
        self.assertIn("PPMarketplaceCurrentDock(", SCREEN)
        self.assertIn("PPMarketplaceTopDeckCanopyView(", SCREEN)
        self.assertIn("PPMarketplaceTopDeckBoundsPreferenceKey", SCREEN)
        self.assertIn("backgroundPreferenceValue(", SCREEN)
        self.assertIn("pinnedViews: [.sectionHeaders]", SCREEN)
        self.assertNotIn("PPMarketplaceUnifiedDeckSurface", SCREEN)
        self.assertNotIn("PPMarketplaceCommandDockV3(", SCREEN)

    def test_canopy_uses_existing_native_background_and_seam_driver(self):
        canopy = SOURCE.split("struct PPMarketplaceTopDeckCanopyView: View {", 1)[1].split(
            "struct PPMarketplaceCurrentDockBackground: View", 1
        )[0]
        self.assertIn("PPMarketplaceBagStyle.paper", canopy)
        self.assertIn("PPMarketplaceHeroPaper()", SCREEN)
        self.assertIn("PPMarketplaceLivingApertureCanopyShape(", canopy)
        self.assertIn("seamDriver.underflowProgress", SOURCE)
        self.assertIn("seamDriver.overscrollStretch", SOURCE)
        self.assertIn("PPMarketplaceCurrentDockBackground(", SOURCE)


if __name__ == "__main__":
    unittest.main()
