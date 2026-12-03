from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles"
CELL = (BASE / "PPCartTableCell.m").read_text()
CONTROLLER = (BASE / "CartViewController.m").read_text()

class SavedCollectionContract(unittest.TestCase):
    def test_header_uses_existing_brand_art(self):
        self.assertIn('imageNamed:@"peeking_pets"', CONTROLLER)
        self.assertIn('savedCollectionArt.accessibilityElementsHidden = YES', CONTROLLER)

    def test_saved_cells_adapt_action_placement(self):
        self.assertIn('pp_placeSavedActionsInIdentity:', CELL)
        self.assertIn('self.savedForLaterMode && !verticalIdentity', CELL)
        self.assertIn('self.savedActionsRow.superview', CELL)

    def test_stock_status_does_not_claim_unknown_stock(self):
        self.assertIn('self.availabilityLabel.hidden = !stockIsKnown;', CELL)
        self.assertIn('isOutOfStock ? @"notifySavedWhenAvailable" : @"moveSavedToCart"', CELL)

    def test_saved_actions_preserve_existing_handlers(self):
        for action in ('moveSavedToCart', 'removeSavedForLater', 'notifySavedWhenAvailable'):
            self.assertIn(action, CONTROLLER)
            self.assertIn(action, CELL)
        self.assertIn('pp_confirmRemoveSavedForLaterItem:actionItem', CONTROLLER)

    def test_saved_image_state_is_separate_from_active_cart(self):
        self.assertIn('self.savedBookmarkMark.hidden = !self.savedForLaterMode', CELL)
        self.assertIn('self.savedForLaterMode ? UIViewContentModeScaleAspectFit : UIViewContentModeScaleAspectFill', CELL)

if __name__ == '__main__':
    unittest.main()
