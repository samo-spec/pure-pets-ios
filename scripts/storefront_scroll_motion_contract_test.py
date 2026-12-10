from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Pure Pets" / "MainApp" / "Accessories" / "AccessFiles" / "PPSellerProfileSwiftUI.swift"
TEXT = SOURCE.read_text(encoding="utf-8")


class StorefrontScrollMotionContract(unittest.TestCase):
    def test_cart_updates_do_not_replace_the_product_grid_identity(self):
        self.assertNotIn(".id(store.cartRevision)", TEXT)
        self.assertIn(".id(store.legacyCartIdentity)", TEXT)
        self.assertIn("if #unavailable(iOS 16.0) { cartRevision += 1 }", TEXT)
        self.assertIn("PPSellerCartState", TEXT)
        self.assertIn("func cartDidChange()", TEXT)

    def test_cart_count_is_isolated_from_storefront_content_observation(self):
        self.assertIn("@ObservedObject var cartState: PPSellerCartState", TEXT)
        self.assertIn("PPSellerProfileCartButton(cartState: store.cartState)", TEXT)
        self.assertNotIn("@Published private(set) var cartCount", TEXT)

    def test_grid_product_images_receive_stable_target_decode_dimensions(self):
        self.assertIn("marketplaceThumbnailSize(for: width)", TEXT)
        self.assertIn(".environment(\\.marketplaceThumbnailSize, thumbnailSize)", TEXT)
        self.assertIn("private func marketplaceThumbnailSize(for width: CGFloat)", TEXT)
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


if __name__ == "__main__":
    unittest.main(verbosity=2)
