"""Compact companion index spacing without reducing interaction targets."""
import unittest
from pathlib import Path
D = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views"
HOME = (D / "HomeView.swift").read_text()
INDEX = (D / "HomeCompanionIndexPages.swift").read_text()
COMPONENTS = (D / "HomeComponents.swift").read_text()
class CompactIndex(unittest.TestCase):
    def test_top_bar_to_hero_breeze(self):
        self.assertIn("static let heroTopBreezeSpacing = PPSpace.md", COMPONENTS)
        chrome = HOME.split("HomeCommandBar(", 1)[1].split("content(resolvedPlan)", 1)[0]
        self.assertIn(".frame(height: HomeVisualTokens.heroTopBreezeSpacing)", chrome)
        self.assertIn(".id(topAnchor)", chrome)

    def test_scope_and_spread_padding(self):
        card = HOME.split("private var companionIndex: some View",1)[1].split("private var companionHeader",1)[0]
        self.assertIn(".padding(.top, store.state.pets.isEmpty ? PPSpace.lg : PPSpace.sm)",card)
        self.assertIn(".padding(.vertical, PPSpace.sm)",card)
        self.assertIn(".padding(.top, PPSpace.xxs)",INDEX)
        spread = INDEX.split("private func spread(",1)[1].split("private func artworkAccent",1)[0]
        self.assertIn("HStack(alignment: .top, spacing: PPSpace.md)",spread)
        self.assertNotIn(".padding(.top, showsArtwork",spread)
        self.assertIn(".padding(.bottom, PPSpace.xxs)",INDEX)
        compact = COMPONENTS.split("private var compactScope",1)[1].split("private var scopeInk",1)[0]
        self.assertNotIn(".frame(minHeight: HomeVisualTokens.minimumTouchTarget)", compact)
        restore = COMPONENTS.split("private func restore(",1)[1].split("private var compactScope",1)[0]
        self.assertIn("minHeight: reflowsInHero ? heroChipHeight : HomeVisualTokens.minimumTouchTarget", restore)
        self.assertNotIn(".padding(.vertical, PPSpace.md)",INDEX)
    def test_index_and_title_share_column_next_to_artwork(self):
        spread = INDEX.split("private func spread(",1)[1].split("private func artworkAccent",1)[0]
        self.assertIn("HStack(alignment: .top, spacing: PPSpace.md)", spread)
        self.assertIn("VStack(alignment: .leading, spacing: PPSpace.xxs)", spread)
        self.assertLess(spread.index("pageIndex(active: page)"), spread.index("spreadText(page)"))
        self.assertLess(spread.index("spreadText(page)"), spread.index("HomeHeroV2PageArtwork("))
        self.assertIn(".frame(maxWidth: .infinity, alignment: .leading)", spread)
        self.assertIn(".frame(width: artSide, height: artSide)", spread)
        self.assertIn(".padding(.top, page.kind == .marketplace ? -PPSpace.xs : 0)", spread)
        body = INDEX.split("var body: some View",1)[1].split("private func pageIndex",1)[0]
        self.assertNotIn("pageIndex(active: page)", body)
        index = INDEX.split("private func pageIndex",1)[1].split("private func spread(",1)[0]
        self.assertIn("HStack(alignment: .bottom, spacing: PPSpace.sm)", index)
        self.assertIn(".frame(minWidth: 44, minHeight: 44, alignment: .leading)", index)
        self.assertNotIn("minWidth: 44, maxWidth: .infinity", index)
        self.assertIn(".frame(maxWidth: .infinity, alignment: .leading)", index)

    def test_compact_profile_is_scoped_and_accessible(self):
        identity = COMPONENTS.split("struct HomeCompanionIdentity: View",1)[1].split("struct HomePetSwitcher: View",1)[0]
        self.assertIn("private var scaledCompactPortraitSide: CGFloat = 50",identity)
        self.assertIn("compact ? min(scaledCompactPortraitSide, 68) : min(scaledPortraitSide, 84)",identity)
        self.assertIn("minHeight: HomeVisualTokens.minimumTouchTarget",identity)
        self.assertIn("onSelect(candidate)",identity)
        self.assertIn("Button(action: onEdit)",identity)
    def test_preserve_artwork_and_action_targets(self):
        self.assertIn("minHeight: 44",INDEX)
        self.assertIn("minHeight: 48",INDEX)
        self.assertIn("HomeHeroV2PagingGestureModifier",INDEX)
        self.assertIn(".frame(width: artSide, height: artSide)",INDEX)
        self.assertIn("sizeClass == .regular ? 120 : 88",INDEX)

    def test_companion_hero_foreground_fade_and_continuous_hero_corners(self):
        gradient = HOME.split("private var companionIndexSurfaceGradient",1)[1].split("private var companionIndex",1)[0]
        card = HOME.split("private var companionIndex: some View",1)[1].split("private var companionHeader",1)[0]
        self.assertIn('UIColor(named: "AppForegroundColor") ?? .ppForeground',gradient)
        self.assertIn(".init(color: appForegroundColor, location: 0.75)",gradient)
        self.assertIn(".init(color: Color.ppWarmPorcelain.opacity(0.35), location: 1)",gradient)
        self.assertIn("RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner + 4, style: .continuous)",card)
        self.assertIn(".overlay { companionIndexSurfaceGradient }",card)
        self.assertIn(".background(Color.ppWarmPorcelain.opacity(0.45))",card)

if __name__ == "__main__":
    unittest.main()
