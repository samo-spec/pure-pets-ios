#!/usr/bin/env python3
"""Presentation source contracts and executable geometry model; not a device UI test."""
from pathlib import Path
import re
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
ALERT = "Pure Pets/DesignFiles/PP/PPStyles/PPAlertHelper.m"
HEADER = ALERT[:-1] + "h"
RAIL = "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderLivingHandoffRail.swift"
alert = (ROOT / ALERT).read_text()
rail = (ROOT / RAIL).read_text()
canonical = rail.split("private func canonicalRail(currentIndex:", 1)[1].split("private func milestone", 1)[0]
baseline = subprocess.check_output(["git", "show", f"b98985cc:{ALERT}"], cwd=ROOT, text=True)

class SurfaceContractTests(unittest.TestCase):
    def test_public_facade_unchanged(self):
        marker = "@implementation PPAlertHelper"
        self.assertEqual(alert.split(marker, 1)[1], baseline.split(marker, 1)[1])
        self.assertEqual((ROOT / HEADER).read_text(), subprocess.check_output(
            ["git", "show", f"b98985cc:{HEADER}"], cwd=ROOT, text=True))
    def test_action_callbacks_original_index_and_text(self):
        self.assertIn("button.tag = idx;", alert)
        self.assertIn("[self handleActionIndex:sender.tag]", alert)
        self.assertIn("PPAlertTrimmedText(self.textField.text)", alert)
        self.assertIn("item.completion(inputText, (item.style != PPAlertActionStyleCancel))", alert)
        self.assertIn("if (completion) completion(idx);", alert)
    def test_dismiss_guard_and_modal_shield(self):
        body = alert.split("- (void)dismissWithCompletion:", 1)[1].split("- (void)backgroundTapped", 1)[0]
        self.assertLess(body.index("self.isDismissingAlert = YES"), body.index("[self endEditing:YES]"))
        self.assertNotIn("self.userInteractionEnabled = NO", body)
        self.assertIn("self.accessibilityViewIsModal = YES", alert)
        self.assertIn("if (self.isDismissingAlert || idx < 0", alert)
        self.assertIn("if (self.isDismissingAlert || !self.shouldDismissOnBackgroundTap) return;", alert)
    def test_keyboard_and_scroll_recovery(self):
        for fragment in ["self.keyboardLayoutGuide.topAnchor", "contentLayoutGuide",
                         "naturalHeight.priority = 998", "scrollRectToVisible:",
                         "UIContentSizeCategoryIsAccessibilityCategory",
                         "constraintGreaterThanOrEqualToConstant:52.0", "UIFontMetrics"]:
            self.assertIn(fragment, alert)
    def test_reduced_motion_and_focus(self):
        self.assertIn("UIAccessibilityIsReduceMotionEnabled()", alert)
        self.assertIn("self.cardContainerView.transform = CGAffineTransformIdentity;", alert)
        self.assertIn("UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, self.titleLabel)", alert)
        self.assertIn("- (BOOL)accessibilityPerformEscape", alert)
        self.assertNotIn("repeatForever", alert)
    def test_canonical_status_keys_not_reinvented(self):
        self.assertEqual(re.findall(r'key: "([^"]+)"', rail), [
            "pending", "preparing_for_shipment", "ready_for_delivery", "delivery_partner_assigned",
            "on_the_way", "delivered", "completed"])
        self.assertIn("Self.journeySteps.firstIndex", rail)
        self.assertIn("else {\n                exceptionRail", rail)
    def test_motion_gates_and_static_exceptions(self):
        for fragment in ["canonicalVisible && !reduceMotion",
                         "!voiceOverEnabled && !switchControlEnabled && canonicalApplicationActive",
                         "let alive = canonicalMotionAllowed && !terminal",
                         'normalizedStatusKey == "delivered" || normalizedStatusKey == "completed"',
                         "minimumInterval: 1.0 / 18.0"]:
            self.assertIn(fragment, rail)
        self.assertEqual(canonical.count("TimelineView("), 1)
        self.assertNotIn("TimelineView(", rail.split("private var exceptionRail:", 1)[1])
        self.assertNotIn("travelPulse", rail)
    def test_list_does_not_run_ambient_motion(self):
        source = (ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderHistorySurfaceView.swift").read_text()
        self.assertIn("animatesContinuously: false", source)
    def test_geometry_model_mirror_bounds_and_no_node_overlap(self):
        # These equations are checked against their source expressions, then
        # exercised over realistic available widths. This is not pixel proof.
        for expression in ["width / CGFloat(count) * 0.88",
                           "diameter / 2 + 2", "width - 2 * inset",
                           "start + direction * stride * CGFloat(index)"]:
            self.assertIn(expression, canonical)
        for width in (160, 200, 240, 280, 320, 366, 440, 600):
            for maximum in (36, 44):
                diameter = min(maximum, width / 7 * .88)
                inset = min(width / 2, diameter / 2 + 2)
                stride = (width - 2 * inset) / 6
                for index in range(7):
                    ltr = inset + stride * index
                    rtl = width - inset - stride * index
                    self.assertAlmostEqual(ltr + rtl, width)
                    self.assertGreaterEqual(ltr - diameter / 2, 0)
                    self.assertLessEqual(ltr + diameter / 2, width)
                self.assertGreaterEqual(stride, diameter * .74)

if __name__ == "__main__":
    unittest.main(verbosity=2)
