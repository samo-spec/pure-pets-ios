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
        self.assertIn("minimumSplitWidth: CGFloat = 320", launcher)
        self.assertIn("shopFraction: CGFloat = 0.40", launcher)
        self.assertIn("viewportWidth - 2 * (HomeVisualTokens.contentHorizontalMargin + panelInset)", launcher)
        self.assertIn(".frame(width: shopWidth)", launcher)
        self.assertIn("HStack(spacing: PPSpace.md)", launcher)
        self.assertIn(".padding(panelInset)", launcher)
        self.assertIn("rowHeight: CGFloat = 48", launcher)
        self.assertIn("minHeight: split ? Metrics.rowHeight : 60", launcher)
        self.assertIn(".frame(height: PPSpace.xs)", launcher)
        self.assertIn("minHeight: 100, maxHeight: .infinity", launcher)
        self.assertIn("if split && action.id != items.first?.id", launcher)
        self.assertIn(".padding(.horizontal, 7)", launcher)
        self.assertIn(".padding(.leading, isPet ? 0 : inset + Metrics.iconSide + gap)", launcher)

    def test_marketplace_seam_has_no_blurred_glow(self):
        dock = block(MARKET, "private struct PPMarketplaceLiveDockBackgroundContent: View", "// MARK: - Reusable Top Deck Horizon Separator")
        self.assertNotIn(".blur(", dock)
        self.assertIn("let skirtHeight: CGFloat = 12", dock)
        self.assertIn("lineWidth: 1.0", dock)
        self.assertIn("horizonSignalGradient", dock)
        self.assertIn("separatorStrokeIncreasedContrastWidth", dock)

    def test_hero_shares_one_text_row_for_two_and_three_destinations(self):
        rail = block(SCREEN, "private func discoveryQuickActionRail(", "private func destinationText(")
        compact = block(rail, "} else {", ".accessibilityElement(")
        self.assertIn("viewportWidth - 2 * (HomeVisualTokens.contentHorizontalMargin + primaryPanelInset)", rail)
        self.assertIn("HStack(spacing: 0)", compact)
        self.assertIn("ForEach(actions)", compact)
        self.assertIn("discoveryRailLink(action, expanded: false)", compact)
        self.assertNotIn("dropFirst()", compact)
        self.assertIn("minWidth: 0, maxWidth: .infinity, minHeight: 48", rail)
        self.assertIn("home.livingCompanion.quickActionRail", rail)

    def test_top_rule_is_shared_across_compact_and_expanded_links(self):
        rule = block(SCREEN, "private var discoveryRule: some View", "private func discoveryQuickActionRail(")
        for token in ("Divider()", "contrast == .increased ? Color.ppTextSecondary : Color.ppSeparator",
                      ".padding(.horizontal, primaryTextInset)",
                      ".allowsHitTesting(false)", ".accessibilityHidden(true)"):
            self.assertIn(token, rule)
        rail = block(SCREEN, "private func discoveryQuickActionRail(", "private func discoveryRailLink(")
        self.assertEqual(rail.count("discoveryRule"), 2)
        self.assertIn("if action != actions.first { discoveryRule }", rail)
        self.assertIn(".frame(height: 20)", rail)
        self.assertLess(rail.index("discoveryRule"), rail.index("if expanded {"))

    def test_hero_handles_primary_stores_and_larger_text(self):
        rail = block(SCREEN, "private func discoveryQuickActionRail(", "private func destinationText(")
        self.assertIn("typeSize >= .xxLarge || width < 250", rail)
        self.assertIn("discoveryRailLink(action, expanded: true)", rail)
        self.assertIn("minHeight: 84", rail)
        self.assertNotIn(".lineLimit(1)", rail)
        self.assertNotIn("UIScreen.main", rail)

    def test_living_hero_rail_aligns_to_panel_and_leaves_bottom_space(self):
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
        self.assertIn("discoveryQuickActionRail(destinations)", actions)
        rail = block(surface, "private func discoveryQuickActionRail(", "private func discoveryRailLink(")
        self.assertIn(".padding(.horizontal, primaryPanelInset)", rail)
        self.assertIn(".padding(PPSpace.xs)", rail)
        self.assertIn("if signedIn && showsSeparateScope", deck)
        self.assertIn(".padding(.horizontal, PPSpace.base)", actions)
if __name__ == "__main__":
    unittest.main()
