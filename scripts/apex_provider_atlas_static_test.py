"""Source-level checks only; not visual or device proof."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Pure Pets"
DIR = APP / "MainApp/Accessories/AccessFiles"
DIRECTORY = (DIR / "PPProviderCompaniesSwiftUI.swift").read_text()
SELLER = (DIR / "PPSellerProfileSwiftUI.swift").read_text()

class ProviderAtlasContract(unittest.TestCase):
    def test_provider_preview_is_source_owned(self):
        for text in ("Array(record.items.prefix(3))", "item.imageURLsArray.first",
                     "store.toggleFavorite(for: record.ownerID)", "onOpenStorefront(record)",
                     "PPProviderStorefrontDataBridge.fetchProviderRecords"):
            self.assertIn(text, DIRECTORY)

    def test_discovery_and_recovery(self):
        for text in ("DiscoveryMode.allCases", "$store.searchQuery", "store.visibleRecords",
                     "store.discoveryMode = .recommended", "action: store.retry",
                     "store.prefersCompactLayout", "dynamicTypeSize.isAccessibilitySize"):
            self.assertIn(text, DIRECTORY)
        self.assertIn("sizeClass == .regular", DIRECTORY)

    def test_routing_and_commerce_contracts(self):
        self.assertIn("categoryIdentifier: store.categoryIdentifier", DIRECTORY)
        self.assertIn("items: record.items as NSArray", DIRECTORY)
        for text in ("PPUniversalCardView(", "store.legacyCartIdentity", "onCart()", "onMessage()",
                     "store.rateActionDisabled", "store.shouldShowRateAction",
                     'httpsCallable("submitProviderReview")', "store.submitRating()"):
            self.assertIn(text, SELLER)

    def test_modern_grid_preserves_identity_on_cart_updates(self):
        self.assertNotIn('.id(store.cartRevision)', SELLER)
        self.assertIn('if cartCount != nextCount', SELLER)
        self.assertIn('ForEach(items, id: \.accessoryID)', SELLER)
        self.assertIn('store.refreshCartQuantity()', (APP / 'MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift').read_text())

    def test_rating_form_and_accessibility(self):
        sheet = SELLER.split("private struct PPSellerProfileRatingSheet: View", 1)[1].split("@objc(SellerProfileVC)", 1)[0]
        for text in ("ScrollView", "safeAreaInset(edge: .bottom", "ForEach(1...5",
                     "store.selectedRating == value ? .isSelected", "reduceMotion ? nil",
                     ".disabled(store.isSubmittingProviderReview)", "$store.reviewComment",
                     "store.selectedRating == 0 || store.isSubmittingProviderReview"):
            self.assertIn(text, sheet)

    def test_shared_chrome_and_localization(self):
        self.assertIn("struct PPStorefrontControlSurface", DIRECTORY)
        self.assertIn("cornerRadius: 13", DIRECTORY)
        self.assertIn("Color.ppSurfaceElevated", DIRECTORY)
        self.assertIn("Color.ppSurfaceBorder", DIRECTORY)
        self.assertIn("PPStorefrontControlSurface()", SELLER)
        keys = set(re.findall(r'"(provider_atlas_[a-z_]+)"', DIRECTORY + SELLER))
        for lang in ("ar", "en"):
            localized = (APP / (lang + ".lproj") / "Localizable.strings").read_text()
            for key in keys:
                self.assertEqual(localized.count('"' + key + '" ='), 1, (lang, key))

if __name__ == "__main__":
    unittest.main()
