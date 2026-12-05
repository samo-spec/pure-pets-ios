"""Source-level guards for the accessory viewer dock, not a rendered UI test."""
import unittest
from pathlib import Path
S=(Path(__file__).resolve().parents[1]/"Pure Pets/MainApp/Accessories/AccessFiles/PPAccessoryViewerComponents.swift").read_text().split("private struct PPAccessoryCommerceDock: View {",1)[1]
class DockContract(unittest.TestCase):
    def test_responsive_rail(self):
        self.assertIn("ViewThatFits(in: .horizontal)",S)
        self.assertIn("private var stackedRail",S)
        self.assertIn("dynamicTypeSize.isAccessibilitySize",S)
        self.assertIn(".frame(width: 44, height: dockControlHeight)",S)
    def test_state_stable_primary_control(self):
        self.assertIn(".frame(height: dockControlHeight)",S)
        self.assertIn("private let dockControlHeight: CGFloat = 56",S)
        self.assertIn("commitPhase != .working",S)
        self.assertIn("case .working:",S)
        self.assertIn(".frame(height: dynamicTypeSize.isAccessibilitySize ? nil : dockControlHeight)",S)
        self.assertIn("store.checkoutCartSubtotalText",S)
        self.assertIn("store.totalPriceText",S)
    def test_causal_motion(self):
        self.assertIn("value: quantity",S)
        self.assertIn("private func confirmMutation()",S)
        self.assertIn("guard !reduceMotion else { return }",S)
        self.assertIn("if Task.isCancelled { return }",S)
    def test_existing_authorities(self):
        for call in ["store.addToCartAsync()", "store.updateCartQuantity(target)", "store.openCart()", "Button(action: store.payNow)", "store.hasResolvedVariantOptions", "store.checkoutPreviewCanCommit", "store.isPurchaseDataCurrent"]:
            self.assertIn(call,S)
if __name__=="__main__": unittest.main(verbosity=2)
