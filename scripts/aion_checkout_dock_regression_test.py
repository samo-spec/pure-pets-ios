#!/usr/bin/env python3
"""Source contract checks for AION checkout dock; UIKit behavior is covered by XCTest."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
DOCK = (ROOT / "DesignFiles/PP/PPNAV/PPContextAwareCheckoutView.swift").read_text()
CART = (ROOT / "MainApp/PAYMENTS/CartAndOrdersFiles/CartViewController.m").read_text()
PAYMENT = (ROOT / "MainApp/PAYMENTS/PPPaymentsFiles/PPSelectPaymentVC.m").read_text()

class CheckoutDockTests(unittest.TestCase):
    def test_single_constraint_chain_not_a_second_manual_height(self):
        self.assertNotIn("override var intrinsicContentSize", DOCK)
        self.assertNotIn("override func systemLayoutSizeFitting", DOCK)
        self.assertNotIn("UIScreen.main.bounds.width", DOCK)
        self.assertIn("contentStack.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor", DOCK)
        self.assertIn("contentStack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor", DOCK)

    def test_cart_initial_visibility_matches_actual_items(self):
        self.assertIn("self.summaryView.alpha = initSummary.uniqueItems > 0 ? 1.0 : 0.0;", CART)
        self.assertIn("self.summaryView.alpha = shouldShowSummary ? 1.0 : 0.0;", CART)
        self.assertNotIn("shouldShowSummary ? self.summaryView.alpha", CART)

    def test_empty_cart_does_not_reserve_summary_height(self):
        self.assertIn("emptyCartHeightConstraint", DOCK)
        self.assertIn("contentBottomConstraint?.isActive = !emptyCart", DOCK)
        self.assertIn("emptyCartHeightConstraint?.isActive = emptyCart", DOCK)

    def test_receipt_and_cta_are_independent_of_payment_disclosure(self):
        self.assertIn("decisionStack.axis = .vertical", DOCK)
        self.assertIn("decisionStack.alignment = .fill", DOCK)
        self.assertIn("contentStack.addArrangedSubview(pricingBreakdownStack)", DOCK)
        self.assertIn("let showItems = showReviewControl && reviewExpanded", DOCK)
        self.assertIn("self.pricingBreakdownStack.isHidden = !hasItems", DOCK)
        self.assertIn("actionButton.heightAnchor.constraint(greaterThanOrEqualToConstant:", DOCK)
        self.assertIn("[weakSelf checkoutTapped]", CART)
        self.assertIn("[weakSelf finishPayments]", PAYMENT)

    def test_motion_is_interruptible_and_reduce_motion_is_respected(self):
        self.assertIn(".beginFromCurrentState", DOCK)
        self.assertIn("usingSpringWithDamping:", DOCK)
        self.assertIn("!UIAccessibility.isReduceMotionEnabled", DOCK)
        self.assertIn("visibilityGeneration", DOCK)
        self.assertIn("expanded ? PPContextCheckoutCopy.collapseHint", DOCK)

if __name__ == "__main__":
    unittest.main(verbosity=2)
