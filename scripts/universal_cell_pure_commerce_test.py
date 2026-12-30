"""Source contracts for Pure Commerce and the preserved Atlas service path."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
SHARED = (ROOT / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
HOME = (ROOT / "MainApp/ModrenAppVC/SwiftUIHome/Views/HomeUniversalCard.swift").read_text()
COMPAT = (ROOT / "MainApp/ModrenAppVC/PPDataView/PPMarketplaceCompatibilityCard.swift").read_text()
ACTION = (ROOT / "DesignFiles/PP/PPComponent/AnimatedAddToCartButton.swift").read_text()

def region(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]

class PureCommerceTests(unittest.TestCase):
    def test_image_precedes_information_in_shared_and_fallback_cards(self):
        native = region(SHARED, "private var intrinsicDiscoveryCard:", "// Fixed Home")
        self.assertLess(native.index("discoveryMedia"), native.index("discoveryInformation"))
        fallback = region(COMPAT, "private var layoutContent:", "private var media:")
        self.assertLess(fallback.index("media.frame(maxWidth: .infinity).frame(height:"), fallback.rindex("information"))
        home = region(HOME, "private struct HomeUniversalCompatibilityCard:", "private var availability:")
        self.assertLess(home.index("Color.ppSecondarySurface"), home.index("Text(viewModel.title)"))

    def test_rejected_atlas_commerce_has_no_active_renderer(self):
        for source in (SHARED, HOME, COMPAT):
            self.assertNotIn("PPUniversalAtlasLayout", source)
            self.assertNotIn("PPUniversalAtlasDecisionSurface", source)
            self.assertNotIn("atlasCompatibilityIdentity", source)

    def test_service_atlas_composition_remains_title_first(self):
        service = region(SHARED, "private struct PPUniversalServiceCard:", "private enum PPUniversalServiceArtworkPlaceholder")
        open_surface = region(service, "private func openSurface(", "private func category(")
        self.assertLess(open_surface.index("title(note,"), open_surface.index("artwork(note,"))
        self.assertIn("terms(note)", open_surface)
        self.assertIn("reviewSummary(note)", open_surface)
        self.assertIn("store.tapCard()", open_surface)
        self.assertIn("if store.context == .services", SHARED)

    def test_home_commerce_aligns_complete_facts_not_independent_regions(self):
        body = region(SHARED, "private func foodInformation(showsAction:", "private var foodPrimaryAction:")
        self.assertEqual(body.count("homeProductInformationRegion("), 1)
        self.assertIn(".commerceBody", body)
        self.assertLess(body.index("commerceIdentity"), body.index("foodPurchaseInformation"))
        self.assertLess(body.index("foodPurchaseInformation"), body.index("foodPrimaryAction"))
        self.assertNotIn(".background(", body)

    def test_price_and_availability_can_reflow_and_optional_facts_remain(self):
        body = region(SHARED, "private var foodPurchaseInformation:", "private var petAdvertisementInformation:")
        facts = region(SHARED, "private var commerceFactsRegion:", "/// Availability is a factual state")
        items = region(SHARED, "private var commerceFactItems:", "private var commerceFactsRegion:")
        for token in ("ViewThatFits(in: .horizontal)", "dynamicTypeSize.isAccessibilitySize",
                      "commerceAvailabilityLine", "variantInfoText", "commerceMetadataLine",
                      "commerceAvailabilitySymbol"):
            self.assertIn(token, body + facts + items)
        self.assertLess(body.index("commerceFactsRegion"), body.index("discoveryPrice"))

    def test_measurement_is_in_media_not_a_duplicate_cta_row(self):
        overlay = region(SHARED, "private var mediaOverlay:", "private var mediaNoticeRow:")
        self.assertIn("VStack(alignment: .trailing", overlay)
        self.assertLess(overlay.index("mediaNoticeRow"), overlay.index("PPUniversalMediaMeasurementBadge"))
        self.assertIn(".frame(maxWidth: .infinity, alignment: .trailing)", overlay)
        self.assertIn(".allowsHitTesting(false)", overlay)
        fallback = region(SHARED, "private var commerceMetadataLine:", "private var petAdvertisementInformation:")
        self.assertIn("if !showsMediaMeasurement", fallback)
        legacy = region(SHARED, "private var bottomBadgesRow:", "let activeBadgeCount")
        self.assertIn("!showsMediaMeasurement", legacy)

    def test_cart_cta_uses_slightly_rounder_shared_action_geometry(self):
        self.assertIn("static let actionCornerRadius: CGFloat = 14", SHARED)
        self.assertNotIn("static let actionCornerRadius: CGFloat = 12", SHARED)
        self.assertIn("cornerRadius: usesProductCardActionStyle ? PPUniversalCardMetrics.actionCornerRadius : 16", SHARED)
        self.assertIn("RoundedRectangle(cornerRadius: PPUniversalCardMetrics.actionCornerRadius", (ROOT / "DesignFiles/PP/PPComponent/AnimatedAddToCartButton.swift").read_text())

    def test_measurement_policy_preserves_services_and_large_text(self):
        policy = region(SHARED, "enum PPUniversalMediaMeasurement {", "struct PPUniversalMediaMeasurementBadge:")
        for token in ('"ruler.fill"', '"scalemass.fill"', "dynamicTypeSize <= .xxLarge",
                      "!hasVideo", "!hasCompetingNotices"):
            self.assertIn(token, policy)
        scope = region(SHARED, "private var showsMediaMeasurement:", "private var discoveryMinimumMediaHeight:")
        self.assertIn("!store.context.isServiceLike", scope)
        self.assertIn("!isAdsMode", scope)
        badge = region(SHARED, "struct PPUniversalMediaMeasurementBadge:", "// MARK: - Public SwiftUI API")
        self.assertIn("Color.ppSurfaceRaised", badge)
        self.assertIn(".accessibilityLabel(text)", badge)
        self.assertIn(".allowsHitTesting(false)", badge)

    def test_compatibility_measurements_share_policy_and_keep_fallbacks(self):
        for source in (HOME, COMPAT):
            self.assertIn("PPUniversalMediaMeasurement.canOverlay", source)
            self.assertIn(".overlay(alignment: .bottomTrailing)", source)
            self.assertIn("PPUniversalMediaMeasurementBadge(text: text, symbol: symbol)", source)
            self.assertIn("if !showsMediaMeasurement, let", source)
        self.assertIn('showsMediaMeasurement ? (measurementText ?? "") : ""', HOME)

    def test_action_label_and_quantity_use_full_width(self):
        label = region(ACTION, "struct PPProductCardActionLabel:", "struct PPProductCardButtonStyle:")
        self.assertIn(".frame(maxWidth: .infinity)", label)
        self.assertNotIn("isHomeFeedShelf ? nil", label)
        self.assertIn("prominent", label)
        self.assertIn("Color.ppPrimary", label)
        cart = region(SHARED, "private var animatedCartAction:", "private var standardPrimaryAction:")
        self.assertIn("maxWidth: .infinity", cart)
        self.assertIn("store.changeQuantity(by: 1)", cart)
        self.assertIn("store.changeQuantity(by: -1)", cart)
        self.assertIn("store.addFirstQuantityFromAnimatedControl()", cart)

    def test_cart_receipt_requires_matching_operation_account_and_readback(self):
        body = region(SHARED, "private func commitQuantity(", "private func announceCartResult(")
        self.assertNotIn("Task.yield", body)
        self.assertNotIn("CartManager.shared", body)
        finish = region(body, "let finish:", "// Home and marketplace")
        for guard in ("self.model.id == itemID", "self.cartPhase == pending", "!cancelled",
                      "favoriteUserID() == account", "self.refreshCartQuantity()",
                      "accepted && self.quantity == target", "previous == 0"):
            self.assertLess(finish.index(guard), finish.index(".confirmed(UUID())"))
        self.assertIn("self.cartPhase = .failed", finish)
        self.assertIn("else if let delegate", body)
        self.assertIn("cartPhase = .idle", region(SHARED, "private func resetTransientState", "private static func resolvedLayout"))

    def test_cart_state_and_accessible_stepper(self):
        control = region(SHARED, "private struct PPUniversalCartControl:", "private struct PPUniversalScaleButtonStyle:")
        for token in ("return previous", "phase.pending", "count == 1", "canIncrease",
                      "accessibilityAdjustableAction", "a11y_btn_remove_cart_item",
                      "accessibilityReduceMotion", "minimumTouchTarget", "clearConfirmation(id)"):
            self.assertIn(token, control)
        self.assertNotIn("GeometryReader", control)
        self.assertIn("guard let stock = model.stock else { return false }", SHARED)
        primary = region(SHARED, "private var primaryAction: some View", "private var animatedCartAction:")
        for token in ("!store.requiresVariantSelection", "store.context != .savedForLater", "!store.isOutOfStock"):
            self.assertIn(token, primary)
        self.assertNotIn("PPUniversalCartControl", ACTION + HOME + COMPAT)
        for locale in ("ar", "en"):
            strings = (ROOT / f"{locale}.lproj/Localizable.strings").read_text()
            self.assertEqual(strings.count('"universal_cart_alert_saved" ='), 1)

    def test_host_completion_paths(self):
        app = ROOT / "MainApp"
        for path in ("ModrenAppVC/PPHomeViewController.m", "ModrenAppVC/PPDataView/PPMarketplaceDataViewBridge.m",
                     "ModrenAppVC/Search/PPSearchViewController.m",
                     "GEMENI/PPNovaProductMessageCell.m", "PetsAdsFiles/AdsBrowser/PPAdsBrowser.m"):
            self.assertIn("PPUniversalCell_commitQuantity:", (app / path).read_text(), path)
        library = (app / "UserFiles/MyItemsViewController.swift").read_text()
        saved = region(library, "func commit(_ target:", "func notify(")
        for token in ("let token = begin(item)", "PPAccessoryViewerLegacyBridge.commitCartQuantity(",
                      "self.finish(id, token)", "guard !cancelled", "accepted && quantity == target"):
            self.assertIn(token, saved)
        bridge = (app / "Accessories/AccessFiles/PPAccessoryViewerLegacyBridge.m").read_text()
        commit = region(bridge, "+ (void)commitCartQuantity:", "+ (void)updateCartQuantity:")
        for token in ("showsSuccessToast:NO", "PPAccessoryCartResultCodeCancelled", "addedQuantity > 0",
                      "removeItem:item completion:", "requiresVariantSelectionForViewModel"):
            self.assertIn(token, commit)

    def test_card_navigation_does_not_wrap_interactive_cart_controls(self):
        card = region(SHARED, "private func decoratedCard<Content: View>(", "private var media: some View")
        self.assertIn("Button(action: store.tapCard)", card)
        self.assertIn("cardShape.fill(Color.clear)", card)
        self.assertNotIn(".onTapGesture", card)
        self.assertIn(".accessibilityAction {", card)

        control = region(SHARED, "private struct PPUniversalCartControl:", "private struct PPUniversalScaleButtonStyle:")
        self.assertIn("Button(action: increment ? increase : decrease)", control)
        self.assertIn(".contentShape(Rectangle())", control)
        self.assertIn("step(increment: true)", control)
        self.assertIn("step(increment: false)", control)

    def test_catalog_skeleton_has_full_width_action_after_facts(self):
        skeleton = region(SHARED, "private var verticalSkeletonBody:", "private var horizontalSkeletonBody:")
        self.assertLess(skeleton.index("HStack"), skeleton.index("PPUniversalCardMetrics.actionCornerRadius"))
        self.assertIn("PPUniversalCardMetrics.minimumTouchTarget", skeleton)

if __name__ == "__main__":
    unittest.main()
