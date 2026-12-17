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
            (SCREEN, "private struct HomeSmartShortcutDeck: View", "private func copy("),
        ):
            section = block(source, start, end)
            self.assertIn("cornerRadius: HomeVisualTokens.quickActionCorner", section)
            self.assertIn("cornerRadius: HomeVisualTokens.quickActionIconCorner", section)

        launcher = block(
            ZONES,
            "struct PPHomeEcosystemLauncher: View",
            "private struct HomeDestinationLine: View",
        )
        self.assertIn("RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)", launcher)
        self.assertEqual(launcher.count(".clipShape(shape)"), 1)
        self.assertIn("shape.strokeBorder(rule, lineWidth: ruleWidth)", launcher)
        self.assertIn("minimumSplitWidth: CGFloat = 355", launcher)
        self.assertIn("shopFraction: CGFloat = 0.37", launcher)
        self.assertIn("viewportWidth - 2 * HomeVisualTokens.contentHorizontalMargin", launcher)
        self.assertIn(".frame(width: shopWidth)", launcher)
        self.assertIn("rowHeight: CGFloat = 60", launcher)
        self.assertIn("minHeight: Metrics.rowHeight", launcher)
        self.assertIn(".overlay(alignment: .trailing)", launcher)
        self.assertIn(".padding(.leading, isPet ? 0 : inset + Metrics.iconSide + gap)", launcher)

    def test_marketplace_seam_has_no_blurred_glow(self):
        dock = block(MARKET, "private struct PPMarketplaceLiveDockBackgroundContent: View", "// MARK: - Reusable Top Deck Horizon Separator")
        self.assertNotIn(".blur(", dock)
        self.assertIn("let skirtHeight: CGFloat = 12", dock)
        self.assertIn("lineWidth: 1.0", dock)
        self.assertIn("horizonSignalGradient", dock)
        self.assertIn("separatorStrokeIncreasedContrastWidth", dock)

    def test_home_hero_companion_rail_uses_uniform_continuous_corners_and_porcelain_tray(self):
        rail = block(
            SCREEN,
            "private func discoveryQuickActionRail(_ actions: [HomeLivingCompanionAction]) -> some View {",
            "private func discoveryRailLink(_ action: HomeLivingCompanionAction) -> some View {",
        )
        self.assertIn("RoundedRectangle(", rail)
        self.assertIn("cornerRadius: HomeVisualTokens.quickActionCorner", rail)
        self.assertIn("style: .continuous", rail)
        self.assertNotIn("HomeQuickActionRailShape", SCREEN)
        self.assertIn(".background { discoveryRailBackground(shape: railShape) }", rail)
        self.assertIn("Color.ppSurfaceOverlay, Color.ppWarmPorcelain", rail)
        self.assertIn("Color.ppSoftRose.opacity(0.45), .clear", rail)
        self.assertIn(".clipShape(railShape)", rail)
        self.assertIn("discoveryRailBorderColor", rail)
        self.assertIn("discoveryRailDivider", rail)
        self.assertIn("home.livingCompanion.quickActionRail", rail)
        self.assertIn("discoveryRailLink(action)", rail)

    def test_living_hero_rail_has_equal_leading_trailing_and_bottom_insets(self):
        surface = block(
            SCREEN,
            "private struct HomeLivingCompanionSurface",
            "// MARK: - Sovereign V12 contextual shortcut deck",
        )
        deck = block(
            surface,
            "private var discoveryDeck: some View {",
            "private var visibleDiscovery:",
        )
        self.assertIn("scopeLine()", deck)
        self.assertIn(".padding(.horizontal, PPSpace.base)", deck)

        actions = block(
            surface,
            "@ViewBuilder private var discoveryActions:",
            "private func discoveryQuickActionRail(",
        )
        rail_call = actions.split("discoveryQuickActionRail(marketplace)", 1)[1].split("} else if", 1)[0]
        self.assertIn(".padding(.horizontal, primaryPanelInset)", rail_call)
        self.assertIn(".padding(.bottom, primaryPanelInset)", rail_call)
        self.assertIn(".padding(.horizontal, PPSpace.base)", actions)
if __name__ == "__main__":
    unittest.main()
