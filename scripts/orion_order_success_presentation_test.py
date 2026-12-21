"""Source-contract checks for the success-only entry screen, not native runtime proof."""
import json
import re
import unittest
import xml.etree.ElementTree as ET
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
        for token in ['UIAccessibilityIsReduceMotionEnabled','strokeEnd','UIAccessibilityScreenChangedNotification','order_success_continue_shopping','order_success_view_order','order_success_home','pp_finishWithAction:']:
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
    def test_receipt_keys_are_unique_and_bilingual(self):
        keys = set(re.findall(r'kLang\(@"([^"]+)"\)', R))
        self.assertTrue({'order_success_next_detail', 'order_success_view_order',
                         'order_success_continue_shopping', 'order_success_payment_unknown'} <= keys)
        for language in ('ar', 'en'):
            text = (BASE / (language + '.lproj') / 'Localizable.strings').read_text()
            for key in keys:
                values = re.findall(r'^"' + re.escape(key) + r'"\s*=\s*"(.+)";', text, re.M)
                self.assertEqual(len(values), 1, (language, key))
                if key == 'order_success_items_count':
                    self.assertEqual(values[0].count('%ld'), 1)

    def test_collar_artwork_and_motion(self):
        asset = BASE / 'Assets.xcassets' / 'OrderSuccessCollar.imageset'
        manifest = json.loads((asset / 'Contents.json').read_text())
        self.assertTrue(manifest['properties']['preserves-vector-representation'])
        variants = manifest['images']
        self.assertEqual(len(variants), 2)
        self.assertEqual({v.get('appearances', [{}])[0].get('value') for v in variants}, {None, 'dark'})
        for variant in variants:
            art = ET.parse(asset / variant['filename']).getroot()
            self.assertEqual(art.get('viewBox'), '0 0 130 144')
            self.assertFalse(any(node.get('class') == 'tick' for node in art.iter()))
        for token in ['imageNamed:@"OrderSuccessCollar"', 'pp_updateEmblemPaths',
                      'UIAccessibilityReduceMotionStatusDidChangeNotification',
                      'UIApplicationWillResignActiveNotification', '[_checkLayer removeAllAnimations]']:
            self.assertIn(token, R)
        for obsolete in ['repeatCount', 'autoreverses', '_crownGradientLayer', 'pp_journeyRow:']:
            self.assertNotIn(obsolete, R)

    def test_check_is_centered_when_the_collar_resizes(self):
        collar = R.split('@implementation PPOrderSuccessCollarView', 1)[1].split('@end', 1)[0]
        layout = collar.split('- (void)layoutSubviews', 1)[1].split('\n}', 1)[0]
        self.assertIn('[self pp_updateEmblemPaths]', layout)
        self.assertIn('CGRect bounds = self.bounds;', collar)
        self.assertIn('_checkLayer.frame = bounds;', collar)
        self.assertIn('UISemanticContentAttributeForceLeftToRight', collar)
        self.assertIn('CGAffineTransformMake(scale, 0, 0, scale, ringCenter.x, ringCenter.y)', collar)
        points = re.findall(r'\[tick \w+ToPoint:CGPointMake\(([-.\d]+), ([-.\d]+)\)', collar)
        self.assertEqual(len(points), 3)
        for axis in zip(*points):
            values = list(map(float, axis))
            self.assertAlmostEqual(min(values) + max(values), 0.0)

        # Recheck the pivot and the ring if either catalog drawing is replaced.
        assets = BASE / 'Assets.xcassets' / 'OrderSuccessCollar.imageset'
        for name in ('collar.svg', 'collar-dark.svg'):
            svg = ET.parse(assets / name).getroot()
            group = svg.find('{*}g')
            self.assertEqual(group.get('transform'), 'rotate(-11 65 80)')
            ring = max(group.findall('{*}circle'), key=lambda node: float(node.get('r')))
            self.assertEqual((float(ring.get('cx')), float(ring.get('cy'))), (65, 86.3))
        self.assertIn('width * 0.5 - 6.3 * sin(angle) * scale', collar)
        self.assertIn('height * 0.5 + (8.0 + 6.3 * cos(angle)) * scale', collar)

    def test_amount_and_payment_states(self):
        init = R.split('@implementation PPOrderSuccessViewController', 1)[1].split('return self;', 1)[0]
        self.assertRegex(init, r'if \(_hasCapturedPayment\) \{\s*_paymentCopy = kLang\(@"order_success_payment_badge_paid"\)')
        self.assertRegex(init, r'else if \(_isCashOnDelivery\) \{\s*_paymentCopy = kLang\(@"order_success_payment_badge_cod"\)')
        self.assertRegex(init, r'else \{\s*_paymentCopy = kLang\(@"order_success_payment_unknown"\)')
        for token in ['if (_formattedTotal.length > 0)', 'if (!_hasCapturedPayment && !_isCashOnDelivery)',
                      'NSWritingDirectionLeftToRight', 'PPOrderSuccessItemCount(order)', 'pp_updateAmount']:
            self.assertIn(token, R)

    def test_reference_and_adaptive_actions(self):
        for token in ['directionalLayoutMargins', 'UIContentSizeCategoryIsAccessibilityCategory',
                      'UIButtonConfigurationCornerStyleCapsule', 'UIStackViewDistributionEqualSpacing',
                      'insertArrangedSubview:_actions', 'safe.bottomAnchor', 'PPTouchTargetMin',
                      'ppAccentText', 'UIAccessibilityTraitButton', 'UIAccessibilityAnnouncementNotification',
                      'UIPasteboard.generalPasteboard.string = _reference', 'strongSelf->_copyResetToken != token',
                      'if (_finishing) return;', 'pp_continueShopping', 'pp_viewOrder', 'pp_home']:
            self.assertIn(token, R)
        self.assertNotIn('UIEdgeInsetsMake', R)
        self.assertNotIn('leftAnchor', R)
        self.assertNotIn('rightAnchor', R)
        self.assertNotIn('PP-261219', R)

if __name__=='__main__':unittest.main(verbosity=2)
