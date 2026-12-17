"""Source-contract checks for the success-only entry screen, not native runtime proof."""
import unittest
from pathlib import Path
BASE=Path(__file__).resolve().parents[1]/'Pure Pets'
P=BASE/'MainApp/PAYMENTS'
D=P/'CartAndOrdersFiles'
R=(D/'PPOrderDetailsRouter.m').read_text()
L=(D/'OrderDetailsViewController.m').read_text()
M=(D/'PPOrderDetailsMissionControlViewController.swift').read_text()
C=(P/'PPPaymentsFiles/PPSelectPaymentVC.m').read_text()
class OrderSuccess(unittest.TestCase):
    def test_success_only_routes_to_shared_fullscreen(self):
        self.assertIn('presentCheckoutSuccessFrom:',L)
        self.assertIn('PPOrderDetailsRouter.presentCheckoutSuccess',M)
        self.assertIn('state == 1',M)
        self.assertIn('UIModalPresentationFullScreen',R)
        self.assertIn('PPCheckoutResultPendingVerification',C)
    def test_payment_truth_and_reference(self):
        for token in ['displayOrderReference','isCashOnDelivery','hasCapturedPayment','order_success_next_steps']:
            self.assertIn(token,R)
    def test_navigation_and_motion_contract(self):
        for token in ['UIAccessibilityIsReduceMotionEnabled','strokeEnd','UIAccessibilityScreenChangedNotification','continue_shopping','view_order_status','order_success_home','pp_finishWithAction:']:
            self.assertIn(token,R)
    def test_localized_keys(self):
        for lang in ['en','ar']:
            s=(BASE/(lang+'.lproj')/'Localizable.strings').read_text()
            for key in [
                'order_success_title','order_success_next_steps','order_success_received',
                'order_success_preparation','order_success_delivery','order_success_home',
                'order_success_reference','order_success_payment_unknown','order_success_payment_label',
                'order_success_home_short','order_success_copy_short','order_success_copied_short',
                'order_success_confirmed_total','order_success_items_single','order_success_items_count',
                'order_success_payment_badge_cod','order_success_payment_badge_paid','order_success_payment_badge_pending',
            ]:
                self.assertIn('"'+key+'"',s)
    def test_axiom_omega_layout_motion_and_accessibility_invariants(self):
        # Fixed 36pt rail and continuous vertical connectors (prevents RTL rail drift)
        self.assertIn('[rail.widthAnchor constraintEqualToConstant:36.0]', R)
        self.assertIn('[iconPlate.centerXAnchor constraintEqualToAnchor:rail.centerXAnchor]', R)
        # Logical margins only (no physical UIEdgeInsetsMake)
        self.assertNotIn('UIEdgeInsetsMake', R)
        self.assertIn('directionalLayoutMargins', R)
        # Minimal C5 top emblem on color-system background (AppBackgroundClr, no gradient wash, no repeating aura)
        self.assertNotIn('_crownGradientLayer', R)
        self.assertIn('[AppSuccessClr colorWithAlphaComponent:', R)
        self.assertIn('_scrollView.backgroundColor = AppBackgroundClr', R)
        self.assertNotIn('repeatCount', R)
        self.assertNotIn('autoreverses', R)
        # Lifecycle interruption + cancellable copy token + adaptive AX dock + dynamic layer colors
        self.assertIn('UIApplicationWillResignActiveNotification', R)
        self.assertIn('_copyResetToken', R)
        self.assertIn('UIContentSizeCategoryIsAccessibilityCategory', R)
        self.assertIn('pp_resolveLayerColorsRecursively', R)
        self.assertIn('ppAccentText', R)
if __name__=='__main__':unittest.main(verbosity=2)
