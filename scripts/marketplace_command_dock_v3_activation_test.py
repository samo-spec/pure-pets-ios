from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
DATA = ROOT / "MainApp/ModrenAppVC/PPDataView"
SCREEN = (DATA / "PPMarketplaceDataViewScreen.swift").read_text(encoding="utf-8")
DOCK = (DATA / "PPMarketplaceCommandDockV3.swift").read_text(encoding="utf-8")
COMPONENTS = (DATA / "PPMarketplaceDataViewComponents.swift").read_text(encoding="utf-8")
STORE = (DATA / "PPMarketplaceDataViewStore.swift").read_text(encoding="utf-8")


class MarketplaceCommandDockV3ActivationTests(unittest.TestCase):
    def test_live_screen_uses_v3_and_not_legacy_header(self):
        self.assertIn("PPMarketplaceIdentityHeaderV3(", SCREEN)
        self.assertIn("PPMarketplaceCommandDockV3(", SCREEN)
        self.assertIn("seamDriver: seamDriver", SCREEN)
        self.assertNotIn("PPMarketplaceHero(", SCREEN)
        self.assertNotIn("PPMarketplaceCurrentDock(", SCREEN)

    def test_existing_pinned_scroll_and_stability_owners_remain(self):
        for token in (
            "pinnedViews: [.sectionHeaders]",
            "PPMarketplaceScrollStabilityController(",
            "PPMarketplaceDockMinYPreferenceKey.self",
            "PPMarketplaceScrollStackMinYPreferenceKey.self",
            "seamDriver.update(dockMinY: minY)",
            "seamDriver.update(stackMinY: stackMinY)",
            "scrollProxy.scrollTo(\"pp.marketplace.top.anchor\", anchor: .top)",
        ):
            self.assertIn(token, SCREEN, token)
        self.assertNotIn("dockIsPinned", SCREEN)

    def test_v3_observes_the_single_scroll_progress_source(self):
        self.assertIn("@ObservedObject var seamDriver: PPMarketplaceSeamDriver", DOCK)
        self.assertIn("seamDriver.collapseProgress", DOCK)
        self.assertIn("compactNavigationIsVisible", DOCK)
        self.assertIn("PPMarketplaceCommandDockV3Metrics.compactNavigationProgress", DOCK)
        self.assertIn("scenePhase != .active", DOCK)

    def test_search_filter_category_sort_and_sections_are_reachable(self):
        for token in (
            "store.openSearch",
            "store.beginFilterEditing",
            "store.beginCategoryEditing",
            "store.applyMainKindShortcut(choice)",
            "store.applySubKindShortcut(choice)",
            "store.applyQuickFilter(",
            "store.presentProviderFilter",
            "store.selectLayout(layout)",
            "store.selectSection(descriptor)",
            "PPFilterIDSort",
            "pp.marketplace.sort",
            "pp.marketplace.filters",
            "pp.marketplace.search",
            "pp.marketplace.section.",
            "pp.marketplace.result-count",
            "store.resultCountText",
            "store.isRefreshing",
        ):
            self.assertIn(token, DOCK, token)

    def test_sort_launcher_is_icon_only_and_remains_accessible(self):
        sort = DOCK.split("private var sortLauncher: some View {", 1)[1].split("private func taxonomyDivider", 1)[0]
        self.assertIn('Image(systemName: "arrow.up.arrow.down")', sort)
        self.assertIn("width: taxonomyControlHeight", sort)
        self.assertIn("height: taxonomyControlHeight", sort)
        self.assertIn(".accessibilityLabel(group.title)", sort)
        self.assertIn(".accessibilityValue(resolvedFilterTitle(group))", sort)
        self.assertIn('.accessibilityIdentifier("pp.marketplace.sort")', sort)
        self.assertNotIn("Text(resolvedFilterTitle(group))", sort)
        self.assertNotIn('Image(systemName: "chevron.down")', sort)

    def test_existing_medicine_grouping_and_accessibility_ids_survive(self):
        for token in (
            "PPFilterIDMedicineCategory",
            "PPFilterIDMedicineGroup",
            "MedicineCare_Group_Medicines",
            "MedicineCare_Group_Care",
            "pp.marketplace.category.main-kind",
            "pp.marketplace.category.subkind",
            "pp.marketplace.provider",
            "pp.marketplace.back",
            "pp.marketplace.cart",
        ):
            self.assertIn(token, DOCK, token)

    def test_identity_header_keeps_context_count_back_and_cart(self):
        identity = DOCK.split("struct PPMarketplaceIdentityHeaderV3: View {", 1)[1].split("// MARK: - Single-instance marketplace dock", 1)[0]
        for token in (
            "store.navigationContext.title",
            "contextResultCount",
            "store.resultCountText",
            "store.beginFilterEditing()",
            "store.goBack",
            "store.openCart",
            "store.cartItemCount",
        ):
            self.assertIn(token, identity, token)

    def test_back_and_cart_have_exclusive_pinned_ownership(self):
        identity = DOCK.split("struct PPMarketplaceIdentityHeaderV3: View {", 1)[1].split("// MARK: - Single-instance marketplace dock", 1)[0]
        self.assertIn("!seamDriver.isDockPinned", identity)
        for control in ("expandedBackButton", "expandedCartButton"):
            self.assertIn("if isActiveRepresentation {\n            " + control, identity)
        regular = DOCK.split("private var collapsibleCommandStack: some View {", 1)[1].split("private var compactBackControl:", 1)[0]
        accessible = DOCK.split("private var accessibilityCompactCommandStack: some View {", 1)[1].split("private var collapsibleCommandStack:", 1)[0]
        for part in (regular, accessible):
            for control in ("compactBackControl", "compactCartControl"):
                self.assertIn("if seamDriver.isDockPinned {\n                    " + control, part)
        self.assertIn("let nextPinned = travel > 1 && self.rawDockMinY <= 1", COMPONENTS)
        self.assertIn("next.isDockPinned = nextPinned", COMPONENTS)
        self.assertIn("rawDockMinY = .greatestFiniteMagnitude", COMPONENTS.split("func resetScroll()",1)[1].split("func triggerPulse()",1)[0])

    def test_glass_layers_are_not_hidden_in_zero_width_slots(self):
        self.assertNotIn("private var compactBackSlot", DOCK)
        self.assertNotIn("private var compactCartSlot", DOCK)
        self.assertNotIn("private var compactCategorySlot", DOCK)
        self.assertNotIn("GlassEffectContainer(", DOCK)
        regular = DOCK.split("private var collapsibleCommandStack: some View {", 1)[1].split("private var compactBackControl:", 1)[0]
        self.assertIn("if compactNavigationIsVisible {", regular)
        self.assertIn("Color.clear\n                    .frame(height: taxonomyRowHeight)", regular)
        self.assertIn("} else {\n                categoryLauncher", regular)
        taxonomy = DOCK.split("private var categoryLauncher: some View {",1)[1].split("private var sortGroup:",1)[0]
        self.assertIn("usesNativeGlass: false", taxonomy)
        self.assertIn("transaction.disablesAnimations = true", DOCK)

    def test_fully_collapsed_status_area_uses_opaque_deck_background(self):
        canopy = COMPONENTS.split("private struct PPMarketplaceLiveDockBackgroundContent: View {", 1)[1].split("// MARK: - Reusable Top Deck Horizon Separator", 1)[0]
        self.assertIn("let isPinned = collapseProgress >= 0.92", canopy)
        pinned = canopy.split("} else if isPinned {", 1)[1].split("} else if collapseProgress > 0.02", 1)[0]
        self.assertIn("PPMarketplaceTopDeckBackground(", pinned)
        self.assertIn("accent: accent", pinned)
        self.assertIn("isRightToLeft: isRightToLeft", pinned)
        self.assertNotIn(".opacity(", pinned)
        self.assertIn(".fill(.ultraThinMaterial)", canopy)
        self.assertIn(".opacity(min(0.84", canopy)

    def test_store_and_feed_owners_are_unchanged(self):
        self.assertIn("@ObservedObject var store: PPMarketplaceDataViewStore", DOCK)
        self.assertIn("PPMarketplaceDataViewBridge", STORE)
        self.assertIn("store.contentRevision", SCREEN)
        self.assertIn("PPMarketplaceContent(", SCREEN)
        self.assertIn("PPMarketplaceDataViewStore", COMPONENTS)


if __name__ == "__main__":
    unittest.main()
