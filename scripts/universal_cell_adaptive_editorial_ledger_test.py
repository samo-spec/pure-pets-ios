"""Regression contracts for the AXIOM OMEGA Adaptive Editorial Ledger."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
SHARED = (ROOT / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
ACTION = (ROOT / "DesignFiles/PP/PPComponent/AnimatedAddToCartButton.swift").read_text()

def region(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]

class AdaptiveEditorialLedgerTests(unittest.TestCase):
    def test_legacy_facts_are_semantic_rows_not_decorative_pills(self):
        facts = region(SHARED, "private var bottomBadgesRow:", "private func metadataPillBackground(")
        self.assertIn("ledgerFact(", facts)
        self.assertIn("ViewThatFits(in: .horizontal)", facts)
        self.assertIn("dynamicTypeSize.isAccessibilitySize", facts)
        self.assertNotIn("PPUniversalPill(", facts)
        self.assertIn("Gender", facts)
        self.assertIn("commerceAvailabilitySymbol", facts)

    def test_ads_pet_information_uses_identity_facts_value_order(self):
        route = region(SHARED, "private var petAdvertisementInformation:", "private var adsPetAdvertisementInformation:")
        self.assertIn("if isAdsMode", route)
        self.assertIn("scopedCardNavigationTarget(adsPetAdvertisementInformation)", route)
        self.assertIn("petAdvertisementFacts", route)  # Original non-Ads path is retained.
        ads = region(SHARED, "private var adsPetAdvertisementInformation:", "private var hasAdsPetAdvertisementFacts:")
        self.assertLess(ads.index("discoveryTitle"), ads.index("discoverySecondaryText(identity)"))
        self.assertLess(ads.index("discoverySecondaryText(identity)"), ads.index("adsPetAdvertisementFactsRegion"))
        self.assertLess(ads.index("adsPetAdvertisementFactsRegion"), ads.index("discoveryPrice"))
        self.assertNotIn("Button(", ads)
        facts = region(SHARED, "private var adsPetAdvertisementFactItems:", "private var adsPetAdvertisementFactsRegion:")
        for token in ("store.model.subtitle", "store.model.gender", "petAdvertisementIsSold",
                      "store.model.availability?.metaText", "accessibilityLabel"):
            self.assertIn(token, facts)
        region_view = region(SHARED, "private var adsPetAdvertisementFactsRegion:", "private var petAdvertisementFacts:")
        self.assertIn("ViewThatFits(in: .horizontal)", region_view)
        self.assertIn("dynamicTypeSize.isAccessibilitySize", region_view)
        self.assertIn("Color.ppSeparator", region_view)

    def test_ads_information_does_not_own_media_or_cart_actions(self):
        ads = region(SHARED, "private var adsPetAdvertisementInformation:", "private var hasAdsPetAdvertisementFacts:")
        self.assertNotIn("discoveryMedia", ads)
        self.assertNotIn("mediaOverlay", ads)
        self.assertNotIn("foodPrimaryAction", ads)
        self.assertNotIn("primaryAction", ads)
        self.assertNotIn("Button(", ads)

    def test_home_uses_same_contextual_fact_ledger(self):
        home = region(SHARED, "private var homeMetadata:", "private var homeCompactAction:")
        self.assertIn("bottomBadgesRow", home)
        self.assertNotIn("homeProductInformationRegion", home)

    def test_price_is_value_hierarchy_not_brand_badge(self):
        colors = region(SHARED, "private var priceForeground:", "private var priceFontSize:")
        self.assertIn("store.palette.ink", colors)
        self.assertIn("store.palette.secondaryInk", colors)
        self.assertNotIn("ppBrandPrimary", colors)

    def test_titles_preserve_readability_without_minimum_scale_shrink(self):
        title = region(SHARED, "private var titleContent:", "private var subtitleContent:")
        self.assertIn("store.layout == .focus ? 3 : 2", title)
        self.assertIn("minimumScaleFactor(1.0)", title)
        self.assertIn(".isHeader", title)

    def test_home_commerce_facts_precede_price_in_selected_f_hierarchy(self):
        purchase = region(SHARED, "private var foodPurchaseInformation:", "/// Availability is a factual state")
        self.assertIn("commerceFactsRegion", purchase)
        self.assertLess(purchase.index("commerceFactsRegion"), purchase.index("discoveryPrice"))
        facts = region(SHARED, "private var commerceFactsRegion:", "/// Availability is a factual state")
        self.assertIn("ViewThatFits(in: .horizontal)", facts)
        self.assertIn("dynamicTypeSize.isAccessibilitySize", facts)
        self.assertIn("Color.ppSeparator", facts)

    def test_home_purchase_action_remains_a_separate_protected_sibling(self):
        home = region(SHARED, "private var homePinnedFoodInformation:", "private var discoveryInformationViewport:")
        self.assertIn("foodInformation(showsAction: false)", home)
        self.assertIn("foodPrimaryAction", home)
        self.assertIn(".frame(height: homeCartActionHeight)", home)

    def test_service_evidence_precedes_price_and_artwork_stays_before_information(self):
        service = region(SHARED, "private struct PPUniversalServiceCard:", "private enum PPUniversalServiceArtworkPlaceholder")
        surface = region(service, "private func openSurface(", "private func category(")
        self.assertLess(surface.index("artwork(note"), surface.index("reviewSummary(note)"))
        self.assertLess(surface.index("reviewSummary(note)"), surface.index("terms(note)"))
        self.assertIn("actionControls(note)", surface)

    def test_reusable_layout_keeps_rtl_and_dynamic_type_contracts(self):
        renderer = region(SHARED, "private struct PPUniversalCardRenderer:", "private enum PPUniversalServiceArtworkPlaceholder")
        self.assertIn("store.isRightToLeft ? .rightToLeft : .leftToRight", renderer)
        self.assertIn("dynamicTypeSize.isAccessibilitySize", renderer)
        self.assertIn("homeProductInformationMeasurement", renderer)

    def test_cart_action_source_is_not_replaced_by_information_ledger(self):
        self.assertIn("struct PPProductCardActionLabel", ACTION)
        self.assertIn("struct PPProductCardButtonStyle", ACTION)
        self.assertIn("accessibilityAdjustableAction", SHARED)
        self.assertIn("store.changeQuantity(by: 1)", SHARED)
        self.assertIn("store.changeQuantity(by: -1)", SHARED)

    def test_all_context_specific_information_paths_remain(self):
        renderer = region(SHARED, "private struct PPUniversalCardRenderer:", "private enum PPUniversalServiceArtworkPlaceholder")
        for token in ("foodInformation", "petAdvertisementInformation", "homeVerticalInformation",
                      "bottomAnchoredInformation", "focusInformation", "cardIdentityEntryRow"):
            self.assertIn(token, renderer)

if __name__ == "__main__":
    unittest.main()
