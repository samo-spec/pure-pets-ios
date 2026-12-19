"""Regression contracts for Universal Cell Ads full-media fill and AXIOM OMEGA single-row Price + Stock Badge."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp"
SHARED = (ROOT / "PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
HOME = (ROOT / "ModrenAppVC/SwiftUIHome/Views/HomeUniversalCard.swift").read_text()
MARKET = (ROOT / "ModrenAppVC/PPDataView/PPMarketplaceCompatibilityCard.swift").read_text()
ACCESSORY_COMPONENTS = (ROOT / "Accessories/AccessFiles/PPAccessoryViewerComponents.swift").read_text()
ACCESSORY_MEDIA = (ROOT / "Accessories/AccessFiles/PPAccessoryViewerMedia.swift").read_text()


def region(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]


class UniversalCellAdsFillAndPriceStockRowTests(unittest.TestCase):
    def test_ads_mode_image_fills_media_container_without_inset(self):
        inset = region(SHARED, "private var mediaContentInset: CGFloat {", "private var shouldFillMediaImage:")
        self.assertIn("if isProductImagePresentation || isAdsMode", inset)
        self.assertIn("return 0", inset)

        fill = region(SHARED, "private var shouldFillMediaImage: Bool {", "private var hasPrice:")
        self.assertIn("isAdsMode", fill)

        media = region(SHARED, "private var mediaContent: some View {", "private var mediaFocusesPetFace:")
        self.assertIn("usesAspectFitContainment:\n                        isAdsMode ? false :", media)
        self.assertIn("adaptiveProductMedia: isProductImagePresentation && !isAdsMode", media)
        self.assertIn(".padding((isProductImagePresentation || isAdsMode) ? 0 : mediaContentInset)", media)

        # iOS 15 Home compatibility card parity for Ads mode media fill.
        self.assertIn("contentMode: (fullWidthServiceMedia || isAdvertisement) ? .scaleAspectFill : .scaleAspectFit", HOME)
        self.assertIn(".padding(usesProductMedia || fullWidthServiceMedia || isAdvertisement ? 0 : 6)", HOME)

    def test_stock_availability_badge_primitive_has_semantic_symbols_and_contrast_guard(self):
        badge = region(SHARED, "struct PPUniversalStockAvailabilityBadge: View {", "// MARK: - Public SwiftUI API")
        for token in (
            "RoundedRectangle(cornerRadius: 7, style: .continuous)",
            '"checkmark.circle.fill"',
            '"clock.fill"',
            '"minus.circle.fill"',
            '"tag.fill"',
            "contrast == .increased",
            "return .ppTextPrimary",
            ".accessibilityElement(children: .combine)",
            ".allowsHitTesting(false)",
        ):
            self.assertIn(token, badge)

    def test_commerce_price_and_stock_badge_share_one_adaptive_row(self):
        purchase = region(SHARED, "private var foodPurchaseInformation:", "/// Availability is a factual state")
        self.assertIn("commerceFactsRegion", purchase)
        self.assertIn("commercePriceAndAvailabilityRow", purchase)
        self.assertIn("ViewThatFits(in: .horizontal)", purchase)
        self.assertIn("discoveryPrimaryPriceCluster", purchase)
        self.assertIn("commerceAvailabilityBadge(singleLine: true)", purchase)
        self.assertIn("Spacer(minLength: 4)", purchase)
        self.assertIn("dynamicTypeSize.isAccessibilitySize", purchase)
        self.assertIn("Color.ppSeparator", purchase)
        self.assertIn("discoverySupportingPriceDetails", purchase)

        # Secondary facts region no longer duplicates stock availability.
        facts = region(SHARED, "private var hasCommerceFacts: Bool {", "private var commerceFactsRegion:")
        self.assertNotIn("commerceAvailabilityLine", facts)
        self.assertIn("variantInfoText", facts)
        self.assertIn("commerceMetadataLine", facts)

    def test_ads_information_keeps_pet_identity_separate_from_commerce_stock_badge(self):
        ads = region(SHARED, "private var adsPetAdvertisementInformation:", "private var hasAdsPetAdvertisementFacts:")
        self.assertNotIn("PPUniversalStockAvailabilityBadge", ads)
        self.assertNotIn("commercePriceAndAvailabilityRow", ads)

    def test_ios15_compatibility_cards_share_unified_price_stock_row(self):
        self.assertIn("PPUniversalStockAvailabilityBadge(", HOME)
        self.assertIn("showsInlineStockBadge = !isAdvertisement && !viewModel.availabilityText.isEmpty", HOME)
        self.assertIn("PPUniversalStockAvailabilityBadge(", MARKET)
        self.assertIn("showsInlineStockBadge = !viewModel.availabilityText.isEmpty", MARKET)

    def test_accessory_viewer_top_media_uses_universal_adaptive_product_canvas(self):
        media_page = region(ACCESSORY_COMPONENTS, "private func mediaPage(", "private var availabilitySeal:")
        self.assertIn("usesAdaptiveProductMedia: true", media_page)
        self.assertIn("PPUniversalAdaptiveProductImageView()", ACCESSORY_MEDIA)
        self.assertIn("view.adaptiveProductMedia = true", ACCESSORY_MEDIA)
        self.assertIn("view.contentMode = .scaleAspectFit", ACCESSORY_MEDIA)
        self.assertIn("loadedAdaptiveURL == urlString", ACCESSORY_MEDIA)
        self.assertIn(".onChange(of: urlString)", ACCESSORY_MEDIA)

    def test_product_provider_header_uses_atelier_signature_and_alignment(self):
        header = region(SHARED, "private var productProviderEntryRow:", "private func openProductProviderProfile()")
        for token in (
            "PPUniversalProviderRowButtonStyle()",
            "productProviderIsOfficialStore",
            "productProviderRoleSubtitle",
            'Beiruti-Bold", size: 13',
            "productProviderHeaderHorizontalInset",
            "productProviderDisclosureAffordance",
            "productProviderOriginSeal",
            '"arrow.up.left"',
            '"arrow.up.right"',
            "RoundedRectangle(cornerRadius: 8, style: .continuous)",
            "PPUniversalFadedHairline(",
            "minHeight: 44",
            'pp.product.provider.open.\\(store.model.id)',
            'pp.product.provider.profile.\\(store.model.id)',
        ):
            self.assertIn(token, header)

    def test_faded_hairline_and_conditional_price_to_cta_separator(self):
        faded = region(SHARED, "struct PPUniversalFadedHairline: View {", "// MARK: - Public SwiftUI API")
        self.assertIn("LinearGradient(", faded)
        self.assertIn("coreColor.opacity(0)", faded)
        self.assertIn("location: 0.50", faded)

        gating = region(SHARED, "private var isShowProductProvidersEnabled: Bool {", "private var showsProductProviderEntry: Bool {")
        self.assertIn("showProductProviders && userShowProductProviders", gating)
        self.assertIn("private var showsPriceToCTASeparator: Bool", gating)
        self.assertIn("!isShowProductProvidersEnabled", gating)

        price_row = region(SHARED, "private var commercePriceAndAvailabilityRow: some View {", "/// Availability is a factual state")
        self.assertIn("PPUniversalFadedHairline(tint: Color.ppSeparator)", price_row)

        food = region(SHARED, "private func foodInformation(showsAction:", "private var foodPrimaryAction:")
        self.assertIn("if showsPriceToCTASeparator", food)
        self.assertIn("PPUniversalFadedHairline(tint: Color.ppSeparator)", food)

        pinned = region(SHARED, "private var homePinnedFoodInformation:", "private var discoveryInformationViewport:")
        self.assertIn("if showsPriceToCTASeparator", pinned)
        self.assertIn("PPUniversalFadedHairline(tint: Color.ppSeparator)", pinned)

        saved = region(SHARED, "private var discoveryInformationViewport:", "private var standardDiscoveryInformationViewport:")
        self.assertIn("if showsPriceToCTASeparator", saved)
        self.assertIn("PPUniversalFadedHairline(tint: Color.ppSeparator)", saved)

        self.assertIn("if !isAdvertisement && !(showProductProviders && userShowProductProviders)", HOME)
        self.assertIn("PPUniversalFadedHairline(tint: Color.ppSeparator)", HOME)
        self.assertIn("let showsPriceToCTASeparator = !(showProductProviders && userShowProductProviders)", MARKET)
        self.assertIn("PPUniversalFadedHairline(tint: Color.ppSeparator)", MARKET)

    def test_subtitle_allows_two_lines(self):
        secondary = region(SHARED, "private func discoverySecondaryText(", "private func discoveryFact(")
        self.assertIn(".lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)", secondary)
        self.assertIn(".fixedSize(horizontal: false, vertical: true)", secondary)

    def test_provider_verified_badge_ads_official_logo_and_semibold_advertiser_name(self):
        seal = region(SHARED, "private func productProviderOriginSeal(isOfficial: Bool)", "private var providerAvatarPlaceholder:")
        self.assertIn('UIImage(named: "verify_icon_colored")', seal)
        self.assertIn('"checkmark.seal.fill"', seal)
        self.assertNotIn('Image(systemName: isOfficial ? "checkmark"', seal)

        ads_header = region(SHARED, "private var petAdAdvertiserEntryContent:", "private var petAdAdvertiserAvatarPlaceholder:")
        self.assertIn("HomeFont.semiBold(13)", ads_header)
        self.assertIn("petAdAdvertiserIsOfficialStore", ads_header)
        self.assertIn('avatarString.hasPrefix("purepets://support-logo")', ads_header)
        self.assertIn("ChatThreadModel.purePetsOfficialSupportUserID()", ads_header)
        self.assertIn('UIImage(named: "newlogo")', ads_header)
        self.assertIn("productProviderOriginSeal(isOfficial: true)", ads_header)

    def test_ads_mode_uses_market_faded_bottom_separators(self):
        facts = region(SHARED, "private var adsPetAdvertisementFactsRegion:", "private var petAdvertisementFacts:")
        self.assertIn("PPUniversalFadedHairline(tint: Color.ppSeparator)", facts)
        self.assertIn(".padding(.top, 7)", facts)
        self.assertNotIn("Rectangle().fill(Color.ppSeparator)", facts)
        self.assertNotIn(".overlay(alignment: .bottom)", facts)

        ads = region(SHARED, "private var adsPetAdvertisementInformation:", "private var hasAdsPetAdvertisementFacts:")
        self.assertIn("PPUniversalFadedHairline(tint: Color.ppSeparator)", ads)
        self.assertLess(ads.index("adsPetAdvertisementFactsRegion"), ads.index("PPUniversalFadedHairline"))

        header = region(SHARED, "private var petAdAdvertiserEntryContent:", "private var petAdAdvertiserIsOfficialStore:")
        self.assertIn("PPUniversalFadedHairline(", header)
        self.assertIn("productProviderHeaderHorizontalInset", header)
        self.assertNotIn(".fill(Color.ppSeparator)", header)

    def test_verified_badge_forces_original_rendering_and_asset_intent(self):
        seal = region(SHARED, "private func productProviderOriginSeal(isOfficial: Bool)", "private var providerAvatarPlaceholder:")
        self.assertIn('UIImage(named: "verify_icon_colored")', seal)
        self.assertIn(".withRenderingMode(.alwaysOriginal)", seal)
        self.assertIn(".renderingMode(.original)", seal)

        asset_json = (ROOT / "AppAssets.xcassets/AICONS/verify_icon_colored.imageset/Contents.json").read_text()
        self.assertIn('"template-rendering-intent" : "original"', asset_json)
        self.assertNotIn('"template-rendering-intent" : "template"', asset_json)

        helper = (Path(__file__).resolve().parents[1] / "Pure Pets/DesignFiles/Helpers/PPVerifiedBadgeHelper.m").read_text()
        self.assertIn("UIImageRenderingModeAlwaysOriginal", helper)

    def test_favorite_button_anchors_to_corner_while_keeping_44pt_hit_target(self):
        metrics = region(SHARED, "enum PPUniversalCardMetrics {", "\n}")
        self.assertIn("static let utilityCornerInset: CGFloat = 5", metrics)

        overlay = region(SHARED, "private var mediaOverlay: some View", "private var mediaNoticeRow:")
        self.assertIn(".padding(.top, PPUniversalCardMetrics.utilityCornerInset)", overlay)
        self.assertIn(".padding(.horizontal, PPUniversalCardMetrics.utilityCornerInset)", overlay)

        fav = region(SHARED, "private var favoriteControl: some View", "private var saveForLaterControl:")
        self.assertIn("alignment: .topLeading", fav)
        self.assertIn("PPUniversalCardMetrics.minimumTouchTarget", fav)
        self.assertIn("PPUniversalCardMetrics.utilityVisualSize", fav)

    def test_pura_universal_cells_display_two_line_description(self):
        nova_cell = (ROOT / "GEMENI/PPNovaProductMessageCell.m").read_text()
        self.assertIn("cell.showsSubtitle = YES;", nova_cell)
        self.assertIn("return 392.0;", nova_cell)
        self.assertIn("return 512.0;", nova_cell)

        helper_h = (ROOT / "PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.h").read_text()
        helper_m = (ROOT / "PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.m").read_text()
        self.assertIn("descriptionTextForViewModel:", helper_h)
        self.assertIn("NS_SWIFT_NAME(descriptionText(for:))", helper_h)
        self.assertIn("+ (nullable NSString *)descriptionTextForViewModel:", helper_m)

        nova_desc = region(SHARED, "private func novaCardDescriptionText(", "private func discoverySecondaryText(")
        self.assertIn(".lineLimit(2)", nova_desc)
        self.assertIn(".truncationMode(.tail)", nova_desc)

        commerce = region(SHARED, "private var commerceIdentity:", "private var careMedicineInformation:")
        self.assertIn("store.isNovaPresentation", commerce)
        self.assertIn("novaCardDescriptionText(description)", commerce)

        ads = region(SHARED, "private var adsPetAdvertisementInformation:", "private var hasAdsPetAdvertisementFacts:")
        self.assertIn("store.isNovaPresentation", ads)
        self.assertIn("novaCardDescriptionText(description)", ads)

        service = region(SHARED, "private struct PPUniversalServiceCard:", "private enum PPUniversalServiceArtworkPlaceholder")
        self.assertIn("store.isNovaPresentation", service)


if __name__ == "__main__":
    unittest.main()
