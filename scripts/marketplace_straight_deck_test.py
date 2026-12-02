"""Static contract for the marketplace top-deck/results seam."""
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
P = ROOT / "Pure Pets/MainApp/ModrenAppVC/PPDataView"
SOURCE = (P / "PPMarketplaceDataViewComponents.swift").read_text()
GEOMETRY = SOURCE.split("private enum PPMarketplaceLivingApertureGeometry {", 1)[1].split("private struct PPMarketplaceLivingApertureStrokeShape", 1)[0]
class StraightDeck(unittest.TestCase):
    def test_line_and_canopy_share_fixed_baseline(self):
        self.assertIn("static func seamY(in rect: CGRect)", GEOMETRY)
        self.assertEqual(GEOMETRY.count("let y = seamY(in: rect)"), 2)
        self.assertNotIn("addCurve(", GEOMETRY)
        self.assertNotIn("sin(", GEOMETRY)
        self.assertNotIn("addArchCurves", GEOMETRY)
        self.assertIn("path.addLine(to: CGPoint(x: trailingX, y: y))", GEOMETRY)
    def test_active_rendering_and_pinned_dock_preserved(self):
        self.assertIn("PPMarketplaceTopDeckCanopyView(", (P / "PPMarketplaceDataViewScreen.swift").read_text())
        self.assertIn(".clipShape(canopyClip)", SOURCE)
        self.assertIn("PPMarketplaceLivingApertureStrokeShape(", SOURCE)
        self.assertIn("horizonSignalGradient", SOURCE)
if __name__ == "__main__":
    unittest.main()
