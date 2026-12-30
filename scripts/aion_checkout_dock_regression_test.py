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

    def test_receipt_carries_the_callers_checkout_not_the_global_basket(self):
        sheet = DOCK.split("private final class PPOrderReviewSheet", 1)[1].split("// MARK: - Action button", 1)[0]
        self.assertNotIn("CartManager", sheet)
        self.assertIn("self.explicitCheckoutItems ?: CartManager.sharedManager.cartItems", PAYMENT)
        self.assertIn("updatePreviewItems:checkoutItems", PAYMENT)
        self.assertIn("receipt?.update(items: checkoutItems, subtotal: itemsTotal, delivery: shippingFee, currency: currency)", DOCK)
        self.assertIn("value: itemsTotal + shippingFee", sheet)
        self.assertIn("abs(lineSum - Double(itemsTotal))", sheet)
        self.assertNotIn("onTapCheckOut", sheet)

    def test_display_uses_the_request_code_and_the_returned_order_wins(self):
        manager = (ROOT / "MainApp/PAYMENTS/Manager/Order/PPOrderManager.m").read_text()
        self.assertIn('@"currency": PPOrderResolvedCurrencyCode()', manager)
        self.assertIn("currency = PPOrderResolvedCurrencyCode()", DOCK)
        self.assertIn("formattedCheckoutAmount:order.totalAmount currencyCode:order.currency", PAYMENT)
        self.assertIn("cachedCode == code", DOCK)
        self.assertIn('code == "QAR" ? NSLocalizedString("Rials", comment: "") : code', DOCK)
        self.assertIn('case "KWD", "BHD", "OMR": return 3', DOCK)
        self.assertIn('case "QAR", "USD", "EUR", "GBP", "SAR", "AED": return 2', DOCK)
        self.assertIn("minimumFractionDigits = digits", DOCK)
        self.assertIn("maximumFractionDigits = digits", DOCK)
        self.assertIn("discount < halfMinorUnit", DOCK)
        self.assertIn("format(CGFloat(item.lineSubtotal), code: currency)", DOCK)
        self.assertIn("format(CGFloat(discount), code: currency)", DOCK)
        self.assertIn(r'"\u{2066}\(text)\u{2069}"', DOCK)

    def test_only_online_payment_ready_to_submit_shows_a_charge(self):
        helper = (ROOT / "MainApp/PAYMENTS/PPPaymentsFiles/PPSelectPaymentVC+Helper.m").read_text()
        self.assertIn("!isCash && paymentMethodID.length > 0 && !requiredAction.length", helper)
        self.assertIn("if payment && includesPaymentAmount", DOCK)
        self.assertIn("receiptControl.isEnabled = !loading", DOCK)
        self.assertIn("!checkoutLoading, !checkoutTapGate, receipt == nil", DOCK)
        self.assertIn("if (self.isAwaitingCheckoutCancellation) return", PAYMENT)
        self.assertIn("if (self.awaitingFeeVerification) return", PAYMENT)

    def test_fee_changes_require_new_review_without_auto_resubmission(self):
        refresh = PAYMENT.split("- (void)pp_refreshChangedDeliveryFee\n{", 1)[1].split("\n}", 1)[0]
        self.assertIn("generation != self.checkoutPreflightGeneration", refresh)
        self.assertIn("pp_feeComparisonFrom:self.confirmedQuote to:updated", refresh)
        self.assertIn("pp_reviewOrder", refresh)
        self.assertNotIn("startCheckoutWithAddress:", refresh)
        self.assertNotIn("pp_startCheckoutWithPaymentMethodId:", refresh)
        self.assertNotIn("finishPayments", refresh)

    def test_bank_verification_goes_to_the_existing_order_without_a_retry(self):
        branch = PAYMENT.split("result == PPCheckoutResultPendingVerification)", 1)[1].split(
            "result == PPCheckoutResultCancellationPending)", 1)[0]
        self.assertIn("pp_pendingOrderSummary:order", branch)
        self.assertIn("pp_openOrderDetailsForOrder:order", branch)
        self.assertIn("PPOrderDetailsEntryPresentationStateVerificationPending", branch)
        for action in ("pp_startCheckoutWithPaymentMethodId:", "retry_payment", "finishPayments"):
            self.assertNotIn(action, branch)

    def test_retry_validates_the_original_selection_and_repeats_preflight(self):
        failure = PAYMENT.split("isRetryable && !needsCartReview", 1)[1].split("else if (needsCartReview)", 1)[0]
        self.assertIn("confirmedSelection isEqualToDictionary:", failure)
        self.assertIn("confirmedQuote.finalTotal", failure)
        self.assertIn("[retryStrong finishPayments]", failure)
        self.assertNotIn("pp_startCheckoutWithPaymentMethodId:", failure)
        self.assertIn("pp_showMethodList", failure)
        actions = PAYMENT.split("- (NSString *)pp_checkoutRequiredActionTitle\n{", 1)[1].split("\n}", 1)[0]
        self.assertIn("![self pp_checkoutItems].count", actions)

    def test_stock_review_prices_only_remaining_lines_and_rechecks_before_writes(self):
        sheet = CART.split("- (void)pp_presentUnavailableItemsAlertForItems:(NSArray<CartItem *> *)items\n{", 1)[1].split("\n}", 1)[0]
        self.assertIn("if (available == 0) continue;", sheet)
        self.assertIn("pp_checkoutShippingFeeForItems:remaining", sheet)
        self.assertIn("summaryForItems:remaining shippingFee:fee", sheet)
        self.assertIn("remainingNeedsReview ? estimate.subtotal : estimate.finalTotal", sheet)
        self.assertEqual(sheet.count("pp_reviewIsCurrent:signature"), 2)
        signature = CART.split("- (NSArray *)pp_stockReviewSignature\n{", 1)[1].split("\n}", 1)[0]
        for token in ("deliveryFee", "currentBranchId", "variantCombinationKey", "quantity", "availableQuantityForItem"):
            self.assertIn(token, signature)

if __name__ == "__main__":
    unittest.main(verbosity=2)
