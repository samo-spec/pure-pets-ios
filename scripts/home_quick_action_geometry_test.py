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

    def test_living_hero_rail_side_insets_match_its_bottom_inset_only(self):
        surface = block(
            SCREEN,
            "private struct HomeLivingCompanionSurface",
            "// MARK: - Sovereign V12 contextual shortcut deck",
        )
        body = surface.split("var body: some View", 1)[1].split("private var primaryFill:", 1)[0]
        self.assertIn(".padding(.bottom, PPSpace.sm)", body)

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
        self.assertIn(".padding(.horizontal, PPSpace.sm)", rail_call)
        self.assertIn(".padding(.horizontal, PPSpace.base)", actions)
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
