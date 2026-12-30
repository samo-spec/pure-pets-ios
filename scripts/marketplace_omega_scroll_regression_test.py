"""Source contract guards and deterministic policy examples. Not runtime FPS proof."""
from pathlib import Path
import unittest

R = Path(__file__).resolve().parents[1] / "Pure Pets"
D = R / "MainApp/ModrenAppVC/PPDataView"
CARD = (R / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
STORE = (D / "PPMarketplaceDataViewStore.swift").read_text()
SCREEN = (D / "PPMarketplaceDataViewScreen.swift").read_text()
SEAM = (D / "PPMarketplaceDataViewComponents.swift").read_text()
VM = (D / "PPDataViewVM.m").read_text()
ACCESSORY = (R / "MainApp/Accessories/AccessFiles/PetAccessoryManager.m").read_text()
PIPELINE = (R / "Shared/Components/AppRemoteImage.swift").read_text()

def region(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]

class MarketplaceOmegaScroll(unittest.TestCase):
    def test_card_state_creation_is_lazy(self):
        card = region(CARD, "public struct PPUniversalCardView:", "private struct PPUniversalLegacyCardSnapshot")
        lazy = region(card, "_store = StateObject(wrappedValue: {", "}())")
        self.assertIn("PPUniversalLegacyCardSnapshot(", lazy)
        self.assertIn("return initialStore", lazy)
        self.assertIn("legacyDataViewPresentation ?", card)
        self.assertIn("CartUpdated", card)
        self.assertIn("PPSaveForLaterUpdatedNotification", card)

    def test_media_configuration_and_masks_are_guarded(self):
        self.assertIn("guard lastMaskGeometry != geometry else { return }", CARD)
        self.assertIn("guard requestChanged || appearanceChanged || resumeDeferredLoad else { return }", CARD)
        self.assertIn("guard requestChanged || resumeDeferredLoad else { return }", CARD)
        self.assertIn("coordinator.appearance = nil", CARD)
        self.assertIn("marketplaceThumbnailSize != nil", CARD)
        self.assertIn("if animated && !UIAccessibility.isReduceMotionEnabled", CARD)

    def test_single_scroll_progress_publication(self):
        driver = region(SEAM, "final class PPMarketplaceSeamDriver:", "private enum PPMarketplaceLivingApertureGeometry")
        self.assertIn("@Published private var progress", driver)
        self.assertIn("if next != self.progress { self.progress = next }", driver)
        self.assertNotIn("@Published private(set) var collapseProgress", driver)
        self.assertIn("store.setMarketplaceScrollActive(isActive)", SCREEN)
        self.assertIn("providerIdentityRefreshPending = true", STORE)
        self.assertIn("if self.scrollInteractionActive", STORE)
        self.assertIn("homeImageTransitionsDisabled, true", SCREEN)

    def test_prefetch_tokens_bounded_and_retryable(self):
        part = region(STORE, "func prefetchMarketplaceImages(", "func selectSection(")
        self.assertIn("prefetchTokens.count < 4", part)
        self.assertIn("self.prefetchTokens[key] == token", part)
        self.assertIn("self.prefetchGeneration == generation", part)
        self.assertIn("self.prefetchFailures[key] = Date()", part)
        self.assertIn("now.timeIntervalSince($0.value) < 15", part)
        self.assertIn("self.prefetchOrder.count > 256", part)
        self.assertIn("record.ordinal + offset * prefetchDirection", part)
        self.assertIn("PPMarketplaceCompatibilityCard.imageSize(for: layout)", part)
        self.assertIn("prefetchScope != scope", part)
        self.assertIn("previousDirection != prefetchDirection || jump", part)
        self.assertIn("didReceiveMemoryWarningNotification", STORE)

    def test_cursor_reads_and_stale_scope(self):
        reader = region(ACCESSORY, "static void PPMarketplaceReadQueryPages(", "- (void)pp_fetchAccessoriesForMainCategoryID:")
        self.assertIn("queryLimitedTo:PPMarketplaceCatalogReadBatchSize", reader)
        self.assertIn("queryStartingAfterDocument:cursor", reader)
        self.assertIn("documents.count < PPMarketplaceCatalogReadBatchSize", reader)
        self.assertIn("PPMarketplaceReadQueryPages(baseQuery, next", reader)
        self.assertGreaterEqual(reader.count("!shouldContinue()"), 3)
        self.assertIn("PPMarketplaceCatalogReadBatchSize = 64", ACCESSORY)
        self.assertIn("marketplaceReadGate && (!marketplaceReadGate() || lastError)", ACCESSORY)
        self.assertIn("marketplaceReadGate:readGate", ACCESSORY)
        self.assertIn("shouldContinue:^BOOL", VM)
        self.assertIn("pp_isCurrentRequest:requestToken", VM)
        for required in ["petMainCategoryID", "petMainCategoryIDs", "isAllCategories", "showInAppMarket", "matchesSubCategoryID", "uniqueMap[doc.documentID]"]:
            self.assertIn(required, ACCESSORY)

    def test_image_cancel_race_guard(self):
        self.assertIn("if cancelled || finished", PIPELINE)
        self.assertIn("guard !cancelled, !finished else", PIPELINE)
        self.assertIn("guard request.finish() else", PIPELINE)
        self.assertIn("request.install(download)", PIPELINE)
        self.assertIn("owner.acceptsDownload && PPImageIdentity.scope == scope", PIPELINE)
        self.assertIn("owner.install(download)", PIPELINE)
        self.assertIn("options.append(.asyncCacheTypeCheck)", PIPELINE)
        self.assertIn("PPImageIdentity.scope == scope", PIPELINE)

    def test_complete_merge_policy_example(self):
        # Illustrate why truncating each category branch would be wrong.
        branches = [[(i, 200-i) for i in range(80)],
                    [(i, 200-i) for i in range(30, 110)],
                    [(i, 200-i) for i in range(100, 140)]]
        merged = {}
        for branch in branches:
            for start in range(0, len(branch), 64):
                for item_id, created in branch[start:start+64]:
                    merged.setdefault(item_id, created)
        self.assertEqual(len(merged), 140)
        self.assertEqual(sorted(merged, key=merged.get, reverse=True), list(range(140)))
        self.assertEqual(min(merged, key=merged.get), 139)

    def test_section_switch_retains_committed_cards_until_payload_arrives(self):
        section = region(STORE, "private func switchSection(", "func scrollToTop(")
        self.assertIn("prepareBridgeContentTransition(.sectionChange(direction: direction))", section)
        self.assertIn("Keep the last committed cards mounted", section)
        self.assertNotIn("records = []", section)
        self.assertNotIn("loadState = .loading", section)

        consumer = region(STORE, "private func consumeBridgeState()", "private func switchFromEmptyAdsIfNeeded()")
        self.assertIn("isRefreshing = true", consumer)
        self.assertIn("loadState = .content", consumer)

    def test_product_cells_transition_directionally_without_remounting_the_grid(self):
        self.assertNotIn(
            '.id("content-\\(store.currentSection.rawValue)-\\(store.contentRevision)")',
            SCREEN
        )
        self.assertIn("case .sectionChange(let direction), .navigation(let direction):", SCREEN)
        self.assertIn("let physicalDirection = store.isRightToLeft ? -logicalDirection : logicalDirection", SCREEN)
        self.assertIn("let partitionSectionRawValue = store.records.first?.section.rawValue", SCREEN)
        self.assertIn("ForEach(store.records)", SCREEN)
        self.assertIn("String(currentSection.rawValue)", STORE)
        self.assertIn("modelID", STORE)

if __name__ == "__main__":
    unittest.main()
