from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles"
CELL = (BASE / "PPCartTableCell.m").read_text()
CONTROLLER = (BASE / "CartViewController.m").read_text()
UNIVERSAL = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()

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


    def test_saved_grid_renders_the_move_to_cart_action(self):
        self.assertIn('else if store.context == .savedForLater', UNIVERSAL)
        self.assertIn('private var savedForLaterInformation', UNIVERSAL)
        self.assertIn('if showsBottomCTA && !store.isContextFocused', UNIVERSAL)
        self.assertIn('return "cart.badge.plus"', UNIVERSAL)
        self.assertIn('PPUniversalCell_tapMoveToCart', CONTROLLER)

    def test_saved_grid_uses_unsave_not_delete(self):
        start = CONTROLLER.index('- (void)pp_addUnsaveButtonToCell:')
        end = CONTROLLER.index('\\n- (__kindof UICollectionViewCell *)', start)
        button = CONTROLLER[start:end]
        self.assertIn('systemImageNamed:@"bookmark.slash"', button)
        self.assertIn('saved_for_later_unsave_action', button)
        self.assertNotIn('systemImageNamed:@"trash"', button)
        self.assertIn('button.topAnchor constraintEqualToAnchor:cell.topAnchor constant:10.0', button)
        self.assertIn('button.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-10.0', button)

    def test_saved_grid_has_room_for_its_purchase_action(self):
        self.assertEqual(CONTROLLER.count('MAX(356.0, cardWidth + 163.0)'), 2)
        self.assertEqual(CONTROLLER.count('MAX(420.0, cardWidth + 232.0)'), 2)

if __name__ == '__main__':
    unittest.main()
