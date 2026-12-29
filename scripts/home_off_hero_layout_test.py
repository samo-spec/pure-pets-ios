"""Source-contract checks for the Living-Companion-OFF Home hero layout."""

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
VIEWS = ROOT / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views"
STORE = (VIEWS.parent / "State/HomeStore.swift").read_text(encoding="utf-8")
HOME = (VIEWS / "HomeView.swift").read_text(encoding="utf-8")
COMPONENTS = (VIEWS / "HomeComponents.swift").read_text(encoding="utf-8")


class OffHeroLayoutContractTests(unittest.TestCase):
    def test_off_hero_uses_one_story_without_the_second_page_selector(self):
        switcher = HOME.split("if store.state.config.useLivingCompanion {", 1)[1].split(
            ".padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)", 1
        )[0]
        self.assertIn("livingCompanionIndex(style: .shopWindow", switcher)
        self.assertIn("livingCompanionIndex(style: .dohaWalk", switcher)
        surface = HOME.split("private struct HomeLivingCompanionSurface", 1)[1].split(
            "private struct HomeCompanionDestinationPressStyle", 1
        )[0]
        for old_control in ("HomeSelectedCarousel(", "HomeCompanionIndexPages(", "dohaPages", "home_reference_view_pet"):
            self.assertNotIn(old_control, surface)
        body = surface.split("var body: some View", 1)[1].split("private var primaryAccentInk", 1)[0]
        self.assertLess(body.index("dohaScene"), body.index("primaryAction"))
        self.assertLess(body.index("primaryAction"), body.index("discoveryDeck"))
        self.assertEqual(body.count("discoveryDeck"), 1)
        story = surface.split("private var dohaStory:", 1)[1].split("private var dohaHeading:", 1)[0]
        self.assertIn("let action = plan.primary", story)
        self.assertIn("onSelect(action)", story)
        self.assertIn("primaryRouteLabel(cta(action), action: action)", story)
        self.assertIn("accessibilityAction(named: supplies)", story)

    def test_pet_identity_and_category_navigation_stay_independent_of_rotation(self):
        hero = HOME.split("private func livingCompanionIndex(", 1)[1].split(
            "private var companionIndexSurfaceGradient", 1
        )[0]
        self.assertIn("onSelect: store.selectPet", hero)
        self.assertIn("onEdit: store.editSelectedPet", hero)
        self.assertIn("onDohaCategory: store.browseDohaCategory", hero)
        self.assertIn("onAdvanceCategory: store.advanceDohaCategory", hero)
        art = HOME.split("private func dohaCategoryArtwork(", 1)[1].split("private var dohaHorizon:", 1)[0]
        self.assertIn("onAdvance: onAdvanceCategory", art)
        self.assertIn("direction == .rightToLeft", art)
        rotation = STORE.split("private func restartHeroRotation()", 1)[1].split(
            "private func restartPromotionRotation()", 1
        )[0]
        self.assertLess(rotation.index("heroRotationTask?.cancel()"), rotation.index("guard !PPHomeHeroFlags.UseHeroV2 else"))
        self.assertIn("store.promotionSelection", HOME)

    def test_browsing_scope_aligns_with_the_primary_panel_and_can_reflow(self):
        deck = HOME.split("private var discoveryDeck:", 1)[1].split("private var visibleDiscovery:", 1)[0]
        self.assertLess(deck.index("scopeLine()"), deck.index("discoveryActions"))
        self.assertIn(".frame(maxWidth: .infinity, alignment: .leading)", deck)
        self.assertIn("style == .dohaWalk ? primaryTextInset - PPSpace.sm : PPSpace.base", deck)
        self.assertIn("style == .dohaWalk && showsPriorityTask ? 0 : PPSpace.sm", deck)
        scope = COMPONENTS.split("struct HomeCompanionScopeLine:", 1)[1].split(
            "struct HomeCompanionIdentity:", 1
        )[0]
        self.assertIn(".padding(.horizontal, PPSpace.sm)", scope)
        self.assertIn("multilineScope(restoreTitle)", scope)
        self.assertIn("home.hero.restorePetScope", scope)

    def test_off_hero_companion_footer_is_scoped_only_to_off_hero_compact(self):
        identity = COMPONENTS.split("struct HomeCompanionIdentity: View", 1)[1].split(
            "struct HomeCompanionTag: View", 1
        )[0]
        self.assertIn("private var isOffHeroCompact: Bool {", identity)
        self.assertIn("offHeroLayout && compact", identity)
        self.assertIn("if isOffHeroCompact {", identity)
        self.assertIn("isOffHeroCompact ? HomeFont.bold(15) : HomeFont.medium(15)", identity)

        living_call = HOME.split("private func livingCompanionIndex(", 1)[1].split(
            "private var companionIndexSurfaceGradient", 1
        )[0]
        self.assertNotIn("offHeroLayout", living_call)
        self.assertNotIn("compact: true", living_call)


if __name__ == "__main__":
    unittest.main(verbosity=2)
