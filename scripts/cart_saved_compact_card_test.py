"""Source contracts for the content-sized Saved for Later product cards."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp'
CART = (ROOT / 'PAYMENTS/CartAndOrdersFiles/CartViewController.m').read_text()
CELL = (ROOT / 'PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift').read_text()


class CompactSavedProductCardTests(unittest.TestCase):
    def test_measurable_cards_are_compact_without_regressing_ios15(self):
        sizing = CART.split('static CGSize PPSavedGridCardSize(', 1)[1].split('static CGSize PPSavedGridCardSizeForItem(', 1)[0]
        self.assertIn('MAX(296.0, cardWidth + 128.0)', sizing)
        self.assertIn('MAX(356.0, cardWidth + 163.0)', sizing)
        self.assertIn('supportsMeasuredHeight ? compactHeight : legacyHeight', sizing)

    def test_measured_content_overrides_fallback_height(self):
        sizing = CART.split('static CGSize PPSavedGridCardSizeForItem(', 1)[1].split('@interface PPSavedForLaterFlowLayout', 1)[0]
        self.assertIn('discoveryFittingHeightForViewModel:', sizing)
        self.assertNotIn('MAX(fallback.height, ceil(measured))', sizing)
        self.assertRegex(sizing, r'fallback\.height\s*=\s*MAX\(accessibility\s*\?')

    def test_saved_cell_has_denser_type_aware_information(self):
        info = CELL.split('private func foodInformation(showsAction: Bool)', 1)[1].split('private var foodPrimaryAction:', 1)[0]
        self.assertIn('store.context == .savedForLater', info)
        self.assertIn('foodPrimaryAction', info)
        self.assertIn('foodPurchaseInformation', info)

    def test_saved_actions_and_grid_callbacks_remain_intact(self):
        for snippet in ('PPUniversalMoveToCartHandling', 'pp_removeButtonTapped:', 'onMoveToCart', 'onRemove', 'PPCellForSavedForLater'):
            self.assertIn(snippet, CART)
        self.assertIn('store.context == .savedForLater', CELL)
        self.assertIn('delegate?.ppUniversalCell_tapMove?(toCart: viewModel)', CELL)


if __name__ == '__main__':
    unittest.main()
