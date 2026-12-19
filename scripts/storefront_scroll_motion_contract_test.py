from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Pure Pets" / "MainApp" / "Accessories" / "AccessFiles" / "PPSellerProfileSwiftUI.swift"
TEXT = SOURCE.read_text(encoding="utf-8")


class StorefrontScrollMotionContract(unittest.TestCase):
    def test_cart_updates_do_not_replace_the_product_grid_identity(self):
        self.assertNotIn(".id(store.cartRevision)", TEXT)
        self.assertIn(".id(legacyCartIdentity)", TEXT)
        self.assertIn("legacyCartIdentity: store.legacyCartIdentity", TEXT)
        compatibility = TEXT.split("@ViewBuilder private func card", 1)[1].split("private func height", 1)[0]
        self.assertIn(".id(legacyCartIdentity)", compatibility.split("} else {", 1)[1])
        self.assertNotIn(".id(", compatibility.split("} else {", 1)[0])
        self.assertIn("if #unavailable(iOS 16.0) { cartRevision += 1 }", TEXT)
        self.assertIn("PPSellerCartState", TEXT)
        self.assertIn("func cartDidChange()", TEXT)

    def test_cart_count_is_isolated_from_storefront_content_observation(self):
        self.assertIn("@ObservedObject var cartState: PPSellerCartState", TEXT)
        self.assertIn("PPSellerProfileCartButton(cartState: store.cartState)", TEXT)
        self.assertNotIn("@Published private(set) var cartCount", TEXT)

    def test_grid_product_images_receive_stable_target_decode_dimensions(self):
        self.assertIn("marketplaceThumbnailSize(forCardWidth: columnWidth)", TEXT)
        self.assertIn(".environment(\\.marketplaceThumbnailSize, thumbnailSize)", TEXT)
        self.assertIn("private func marketplaceThumbnailSize(forCardWidth cardWidth: CGFloat)", TEXT)
        self.assertIn("[CGFloat(256), 384, 512, 768, 1024]", TEXT)
        self.assertIn("cardWidth * 1.2", TEXT)

    def test_hero_and_compact_title_share_stable_provider_identity(self):
        self.assertIn("@Namespace private var identityTransition", TEXT)
        self.assertIn("storefront-provider-avatar-", TEXT)
        self.assertIn("storefront-provider-name-", TEXT)
        self.assertIn("matchedGeometryEffect", TEXT)
        self.assertIn("geometry.frame(in: .global).midY <= navigationFrame.maxY", TEXT)
        self.assertIn("Measure the untransformed scroll-layout frame", TEXT)
        self.assertIn("store.sellerAvatarURL", TEXT)
        self.assertIn("store.sellerDisplayName", TEXT)

    def test_compact_title_keeps_verified_identity_and_navigation_actions(self):
        self.assertIn("storefront.smartTitle", TEXT)
        self.assertIn("storefront.smartTitle.message", TEXT)
        self.assertIn("onMessage: {", TEXT)
        self.assertIn("store.sellerIsVerified", TEXT)
        self.assertIn("storefront.back", TEXT)
        self.assertIn("storefront.cart", TEXT)
        self.assertIn("onCart()", TEXT)
        self.assertIn("onBack()", TEXT)

    def test_scroll_threshold_is_anchored_to_pinned_navigation_not_hero_exit(self):
        self.assertIn("PPSellerNavigationFrameKey", TEXT)
        self.assertIn("navigationFrame.maxY", TEXT)
        self.assertIn("withAnimation", TEXT)
        self.assertNotIn("geometry.frame(in: .named(\"providerStorefrontScroll\")).maxY < 20", TEXT)

    def test_motion_remains_reduced_for_accessibility(self):
        self.assertIn("accessibilityReduceMotion", TEXT)
        self.assertIn("reduceMotion ? nil", TEXT)
        self.assertIn("accessibilityIdentifier(\"storefront.smartTitle\")", TEXT)


    def test_snapshot_uses_cached_record_models_and_constant_time_prefetch(self):
        prefetch = TEXT.split("func prefetchStorefrontImages(", 1)[1].split("func cancelStorefrontPrefetch", 1)[0]
        self.assertNotIn("firstIndex(", prefetch)
        self.assertNotIn("PPUniversalCellViewModel(", prefetch)
        self.assertIn("displayedRecords[ordinal].id == recordID", prefetch)
        self.assertIn("candidate.viewModel.imageURL", prefetch)
        self.assertIn("catalog.revision == catalogRevision", prefetch)
        self.assertIn("prefetchTokens.count < 4", prefetch)
        self.assertIn("self.prefetchFailures.count > 64", prefetch)
        self.assertIn("self.prefetchOrder.count > 256", prefetch)
        self.assertIn("1...6", prefetch)
        self.assertIn("viewModel: record.viewModel", TEXT)
        self.assertIn("struct PPSellerProfileProductGrid: View, Equatable", TEXT)
        self.assertIn(".equatable()", TEXT)

    def test_layout_updates_and_card_delegate_do_not_retain_or_invalidate_screen(self):
        self.assertIn("guard bottomClearance != value else { return }", TEXT)
        self.assertIn("store.updateBottomClearance(floatingCartClearance())", TEXT)
        self.assertIn("weak var owner: PPSellerProfileViewController?", TEXT)
        self.assertIn("delegate: cardDelegate", TEXT)
        self.assertIn("owner.ppCommitQuantity(model, quantity: quantity, completion: completion)", TEXT)

    def test_shared_data_view_motion_and_request_lifecycle(self):
        self.assertIn(".ppMarketplaceCellEntrance(", TEXT)
        self.assertIn("ledger: revealLedger", TEXT)
        self.assertIn("catalogRequest?.cancel()", TEXT)
        self.assertIn("self.itemsToken == token", TEXT)
        self.assertIn("catalogRefreshFailed", TEXT)
        self.assertIn("PPMarketplaceScrollActivityProbe(onChange: store.setStorefrontScrollActive)", TEXT)
        self.assertIn("self.pendingCatalogModels = models", TEXT)
        self.assertIn("finishCatalogRefresh(pending)", TEXT)
        self.assertIn("pendingCatalogModels = nil", TEXT)
        self.assertIn("self.catalog.records.isEmpty ? .failed : .loaded", TEXT)
        self.assertIn("guard !isRefreshingItems else { return }", TEXT)

    def test_owner_catalog_uses_bounded_cursor_reader_and_background_record_builder(self):
        bridge = (SOURCE.parent / "PPProviderStorefrontDataBridge.m").read_text(encoding="utf-8")
        manager = (SOURCE.parent / "PetAccessoryManager.m").read_text(encoding="utf-8")
        self.assertIn("fetchProviderStorefrontSnapshotForOwnerID:ownerID", bridge)
        self.assertIn("return !request.isCancelled", bridge)
        self.assertIn("dispatch_async(PPStorefrontRecordBuildQueue()", bridge)
        self.assertIn("if (request.isCancelled) return @[]", bridge)
        self.assertIn("PPStorefrontBuildModels(ordered, request)", bridge)
        self.assertIn("![item.ownerID isEqualToString:ownerID]", bridge)
        self.assertIn('queryWhereField:@"ownerID" isEqualTo:ownerID', manager)
        self.assertIn("PPMarketplaceReadQueryPages(query, nil, YES, shouldContinue, consumeDocuments, finish)", manager)
        self.assertIn("queryLimitedTo:PPMarketplaceCatalogReadBatchSize", manager)
        self.assertIn("queryStartingAfterDocument:cursor", manager)
        self.assertIn("requireCompleteServerSnapshot && snapshot.metadata.isFromCache", manager)
        self.assertIn("[query queryLimitedTo:60]", manager)
        self.assertIn("pp_itemPassesVisibilityAndExpiry:item", manager)

if __name__ == "__main__":
    unittest.main(verbosity=2)
