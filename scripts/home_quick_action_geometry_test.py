"""Regression checks for the scoped Home action geometry and clean market seam."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC"
VIEWS = ROOT / "SwiftUIHome/Views"
HOME = (VIEWS / "HomeComponents.swift").read_text()
ZONES = (VIEWS / "PPHomeZoneComponents.swift").read_text()
SCREEN = (VIEWS / "HomeView.swift").read_text()
MARKET = (ROOT / "PPDataView/PPMarketplaceDataViewComponents.swift").read_text()
def block(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]

class GeometryContract(unittest.TestCase):
    def test_home_quick_actions_share_radius(self):
        self.assertIn("quickActionCorner: CGFloat = PPCorner.medium", HOME)
        self.assertIn("quickActionIconCorner: CGFloat = PPCorner.small", HOME)
        self.assertIn("compactCorner: CGFloat = HomeVisualTokens.quickActionCorner", ZONES)
        for source, start, end in (
            (HOME, "struct HomeFeaturedPetCard: View", "struct HomeCardPressStyle:"),
            (ZONES, "private struct PPExploreDestinationTile: View", "/// Lightweight, asset-free shop illustration."),
            (SCREEN, "private struct HomeSmartShortcutDeck: View", "private func copy("),
        ):
            section = block(source, start, end)
            self.assertIn("cornerRadius: HomeVisualTokens.quickActionCorner", section)
            self.assertIn("cornerRadius: HomeVisualTokens.quickActionIconCorner", section)
    def test_marketplace_seam_has_no_blurred_glow(self):
        dock = block(MARKET, "private struct PPMarketplaceLiveDockBackgroundContent: View", "// MARK: - Reusable Top Deck Horizon Separator")
        self.assertNotIn(".blur(", dock)
        self.assertIn("let skirtHeight: CGFloat = 12", dock)
        self.assertIn("lineWidth: 1.0", dock)
        self.assertIn("horizonSignalGradient", dock)
        self.assertIn("separatorStrokeIncreasedContrastWidth", dock)

    def test_home_hero_companion_rail_is_borderless_with_asymmetric_hero_corners(self):
        rail = block(
            SCREEN,
            "private func discoveryQuickActionRail(_ actions: [HomeLivingCompanionAction]) -> some View {",
            "private func discoveryRailLink(_ action: HomeLivingCompanionAction) -> some View {",
        )
        self.assertIn("HomeQuickActionRailShape(", rail)
        self.assertIn("topRadius: 8", rail)
        self.assertIn("bottomRadius: HomeVisualTokens.cardCorner", rail)
        self.assertIn(".background {", rail)
        self.assertIn("railShape.fill(Color.ppSecondarySurface", rail)
        self.assertIn(".clipShape(railShape)", rail)
        self.assertNotIn(".stroke(", rail)
        self.assertNotIn(".strokeBorder(", rail)
        self.assertNotIn(".overlay {", rail)
        self.assertIn("home.livingCompanion.quickActionRail", rail)
        self.assertIn("discoveryRailLink(action)", rail)
        self.assertIn("Rectangle()", rail)
        self.assertIn(".frame(width: 1, height: 38)", rail)
        shape = block(
            SCREEN,
            "private struct HomeQuickActionRailShape: Shape {",
            "/// The existing Home hero's configured position and identity remain unchanged.",
        )
        self.assertIn("let topRadius: CGFloat", shape)
        self.assertIn("let bottomRadius: CGFloat", shape)
        self.assertIn("func path(in rect: CGRect) -> Path", shape)
if __name__ == "__main__":
    unittest.main()
