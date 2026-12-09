#!/usr/bin/env python3
"""Regression contract for the Purchased Items SwiftUI/UIKit empty-state crash."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
VC = ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PurchasedItemsViewController.m"
HELPER = ROOT / "Pure Pets/MainApp/Helpers/PPEmptyStateHelper.m"


class PurchasedItemsCrashRegression(unittest.TestCase):
    def test_swiftui_surface_does_not_enter_legacy_empty_state_path(self):
        source = VC.read_text(encoding="utf-8")
        method = source.split("- (void)pp_updateEmptyState", 1)[1].split("#pragma mark - Order Item Parsing", 1)[0]
        guard = "if (!self.tableView || !self.emptyStateConfig) return;"
        self.assertIn(guard, method)
        self.assertLess(method.index(guard), method.index("PPEmptyStateHelper removeEmptyStateFromListView:"))
        self.assertLess(method.index(guard), method.index("PPEmptyStateHelper updateEmptyStateForListView:"))

    def test_shared_empty_state_removal_is_nil_safe(self):
        source = HELPER.read_text(encoding="utf-8")
        method = source.split("+ (void)removeEmptyStateFromListView:(UIView *)listView", 1)[1].split("\n}\n", 1)[0]
        guard = "if (!listView) return;"
        self.assertIn(guard, method)
        self.assertLess(method.index(guard), method.index("objc_getAssociatedObject(listView"))

    def test_swiftui_snapshot_still_publishes_after_legacy_guard(self):
        source = VC.read_text(encoding="utf-8")
        finish = source.split("- (void)pp_finishLoadingRefreshing:(BOOL)refreshing", 1)[1].split("- (double)pp_calculateCurrentCartTotal", 1)[0]
        self.assertIn("[self pp_updateEmptyState];", finish)
        self.assertIn("[self pp_publishNextGenSnapshotWithProducts:self.items", finish)


if __name__ == "__main__":
    unittest.main(verbosity=2)
