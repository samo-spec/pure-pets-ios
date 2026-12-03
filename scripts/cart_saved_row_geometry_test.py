from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles"
C = (ROOT / "CartViewController.m").read_text()
S = (ROOT / "PPCartTableCell.m").read_text()

class CartRowGeometry(unittest.TestCase):
    def test_cross_mode_transfer_replaces_row_instead_of_reusing_height(self):
        self.assertNotIn('moveRowAtIndexPath:sourceIndexPath toIndexPath:targetIndexPath', C)
        self.assertEqual(C.count('pp_replaceSavedRowAtIndexPath:sourceIndexPath withCartRowAtIndexPath:targetIndexPath'), 2)

    def test_arrival_remeasures_after_configuration(self):
        start = C.index('- (void)pp_finishSavedForLaterArrivalAtRow:')
        end = C.index('- (void)pp_presentGridSavedMoveForItem:', start)
        body = C[start:end]
        self.assertIn('pp_remeasureCartRows', body)
        self.assertLess(body.index('pp_remeasureCartRows'), body.index('playSavedForLaterArrivalAnimationWithCompletion:'))

    def test_cart_cell_content_stays_inside_row(self):
        self.assertIn('self.contentView.clipsToBounds = YES;', S)
        self.assertIn('self.cardBottomConstraint.priority = UILayoutPriorityRequired;', S)
        self.assertNotIn('purchaseSurfaceView.bottomAnchor constraintEqualToAnchor:self.bottomRow.bottomAnchor', S)

    def test_fitting_uses_content_stack_and_actual_width(self):
        self.assertIn('self.contentStack systemLayoutSizeFittingSize:', S)
        self.assertIn('self.cardTopConstraint.constant + self.cardBottomConstraint.constant', S)
        self.assertNotIn('width <= 0.0 || width <= 320.0', S)

if __name__ == '__main__':
    unittest.main()
