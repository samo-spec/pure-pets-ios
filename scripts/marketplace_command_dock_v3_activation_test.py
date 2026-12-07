"""Regression contract for the restored marketplace deck composition."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
DATA = ROOT / "MainApp/ModrenAppVC/PPDataView"
SCREEN = (DATA / "PPMarketplaceDataViewScreen.swift").read_text(encoding="utf-8")
COMPONENTS = (DATA / "PPMarketplaceDataViewComponents.swift").read_text(encoding="utf-8")
STORE = (DATA / "PPMarketplaceDataViewStore.swift").read_text(encoding="utf-8")


def region(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]


class MarketplaceDeckRestorationTests(unittest.TestCase):
    def test_live_screen_uses_the_reference_composition(self):
        self.assertIn("PPMarketplaceHero(", SCREEN)
        self.assertIn("PPMarketplaceCurrentDock(", SCREEN)
        self.assertNotIn("PPMarketplaceIdentityHeaderV3(", SCREEN)
        self.assertNotIn("PPMarketplaceCommandDockV3(", SCREEN)

    def test_hero_keeps_context_taxonomy_and_compact_search(self):
        hero = region(COMPONENTS, "struct PPMarketplaceHero: View {", "struct PPMarketplaceBackControl: View")
        pill = region(COMPONENTS, "private struct PPMarketplaceSmartContextPill: View {", "struct PPMarketplaceCurrentDock: View")
        for token in ("topContextRail", "browseCommands", "categoryCommand", "mainKindMenu", "subKindMenu", "searchCommand"):
            self.assertIn(token, hero)
        self.assertIn("Button(action: store.openSearch)", hero)
        self.assertIn("store.navigationContext", pill)
        self.assertIn("context.title", pill)
        self.assertIn("context.subtitle", pill)

    def test_section_and_refinement_rails_keep_existing_actions(self):
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel: View")
        for token in (
            "sectionRail", "actionRail", "store.selectSection(descriptor)",
            "store.currentFilterState.groups", "store.applyQuickFilter(",
            "store.beginFilterEditing", "store.presentProviderFilter",
            "store.selectLayout(layout)", "store.resultCountText", "store.isRefreshing"
        ):
            self.assertIn(token, dock)

    def test_selected_section_uses_one_underline_and_reveals_selection(self):
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel: View")
        self.assertIn("sectionSelectionIndicator", dock)
        self.assertIn("matchedGeometryEffect", dock)
        self.assertIn("sectionSelectionMark", dock)
        self.assertIn("revealSelectedSection", dock)
        self.assertIn("revealActiveRefinement", dock)
        self.assertNotIn("background(selected", dock)

    def test_top_deck_canopy_unifies_status_area_and_dock_background(self):
        for token in (
            "PPMarketplaceTopDeckBoundsPreferenceKey.self",
            "anchorPreference(",
            "backgroundPreferenceValue(",
            "PPMarketplaceTopDeckCanopyView(",
            "proxy.safeAreaInsets.top",
            ".offset(y: -safeAreaTop)"
        ):
            self.assertIn(token, SCREEN)
        self.assertNotIn("PPMarketplaceUnifiedDeckSurface", SCREEN)

    def test_back_control_has_one_expanded_and_one_pinned_owner(self):
        self.assertIn("@State private var dockIsPinned = false", SCREEN)
        self.assertIn("showsBackControl: !dockIsPinned", SCREEN)
        self.assertIn("showsPinnedBackControl: dockIsPinned", SCREEN)
        self.assertIn("let pinThreshold: CGFloat = dockIsPinned ? 4 : 1", SCREEN)
        self.assertIn("dockIsPinned = false", SCREEN)

    def test_scroll_stability_and_content_owners_are_preserved(self):
        for token in (
            "pinnedViews: [.sectionHeaders]",
            "PPMarketplaceScrollStabilityController(",
            "PPMarketplaceDockMinYPreferenceKey.self",
            "PPMarketplaceScrollStackMinYPreferenceKey.self",
            "PPMarketplaceScrollContentHeightPreferenceKey.self",
            "seamDriver.update(dockMinY: minY)",
            "seamDriver.update(stackMinY: stackMinY)",
            "scrollProxy.scrollTo(\"pp.marketplace.top.anchor\", anchor: .top)",
            "PPMarketplaceContent(",
            "store.contentRevision"
        ):
            self.assertIn(token, SCREEN)

    def test_polish_stays_token_based_and_legible(self):
        hero = region(COMPONENTS, "struct PPMarketplaceHero: View {", "struct PPMarketplaceBackControl: View")
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel: View")
        self.assertIn("spacing: PPSpace.md", hero)
        self.assertIn("spacing: PPSpace.md", dock)
        self.assertIn("HomeFont.bold(15)", COMPONENTS)
        self.assertIn("HomeFont.medium(13)", COMPONENTS)
        self.assertIn("HomeFont.medium(12)", dock)

    def test_motion_and_accessibility_have_static_fallbacks(self):
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel: View")
        for token in (
            "reduceMotion", "switchControlEnabled", "voiceOverEnabled",
            "scenePhase != .active", "interactionMotionIsDisabled",
            ".accessibilityLabel(", ".frame(minHeight: 44)"
        ):
            self.assertIn(token, dock)
        self.assertIn("PPMarketplacePressStyle", COMPONENTS)


if __name__ == "__main__":
    unittest.main()
