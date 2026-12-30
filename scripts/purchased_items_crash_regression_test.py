#!/usr/bin/env python3
"""Purchases empty-state, user isolation and cart completion contracts."""
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
FOLDER = ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles"
CONTROLLER = (FOLDER / "PPPurchasedItemsSurfaceController.swift").read_text()
VIEW = (FOLDER / "PPPurchasedItemsSurfaceView.swift").read_text()
MODELS = (FOLDER / "PPPurchasedItemsSurfaceModels.swift").read_text()
HELPER = ROOT / "Pure Pets/MainApp/Helpers/PPEmptyStateHelper.m"


class PurchasedItemsCrashRegression(unittest.TestCase):
    def test_swiftui_surface_does_not_enter_legacy_empty_state_path(self):
        project = (ROOT / "Pure Pets.xcodeproj/project.pbxproj").read_text()
        for name in ("PurchasedItemsViewController.m", "PurchasedItemsViewController.h"):
            self.assertFalse((FOLDER / name).exists())
            self.assertNotIn(name, project)
        for token in ("PPEmptyStateHelper", "UITableView", "emptyStateConfig"):
            self.assertNotIn(token, CONTROLLER + VIEW)
        self.assertIn("@objc(PurchasedItemsViewController)", CONTROLLER)
        self.assertIn("UIHostingController(rootView: PPPurchasedItemsScreen", CONTROLLER)

    def test_shared_empty_state_removal_is_nil_safe(self):
        source = HELPER.read_text(encoding="utf-8")
        method = source.split("+ (void)removeEmptyStateFromListView:(UIView *)listView", 1)[1].split("\n}\n", 1)[0]
        guard = "if (!listView) return;"
        self.assertIn(guard, method)
        self.assertLess(method.index(guard), method.index("objc_getAssociatedObject(listView"))

    def test_empty_result_still_publishes_without_loading_catalog(self):
        resolve = CONTROLLER.split("private func resolve(", 1)[1].split("private func apply(", 1)[0]
        empty = resolve.split("guard !ids.isEmpty else {", 1)[1].split("}", 1)[0]
        self.assertIn("catalog: [], token: token", empty)
        self.assertIn("return", empty)
        apply = CONTROLLER.split("private func apply(", 1)[1].split("private func filterItems(", 1)[0]
        self.assertLess(apply.index("filterItems()"), apply.index("phase = .ready"))
        for token in ("case .ready:", "store.productCount == 0", "purchased_items_empty_title",
                      "case .failed:", "case .signedOut:", "purchases_search_empty"):
            self.assertIn(token, VIEW)

    def test_history_is_account_scoped_and_rejects_stale_callbacks(self):
        for token in ('whereField("userId", isEqualTo: uid)', '.order(by: "createdAt", descending: true)',
                      ".limit(to: 120)", "snapshot.metadata.isFromCache", "loadToken == token",
                      "checkSession()", "visibleItems = []", "quantities.removeAll()"):
            self.assertIn(token, CONTROLLER)
        self.assertIn("variantId", MODELS)

    def test_production_order_projection(self):
        # Run the actual Foundation-only model. No SDK, app process or Firebase calls.
        projection = MODELS.split("// MARK: - Order projection", 1)[1].split("// MARK: - Current catalogue data", 1)[0]
        program = "import Foundation\n" + projection + r"""
let early = Date(timeIntervalSince1970: 1)
let late = Date(timeIntervalSince1970: 2)
let one = ["id": "p", "variantId": "a", "quantity": "2"]
let two = ["id": "p", "variantId": "b", "quantity": "1"]
for lines in [[one, two], [two, one]] {
    var model = PPPurchaseHistory()
    model.append(status: "payment-failed", items: ["ignored"], date: late)
    model.append(status: "cancelled", items: [one], date: early)
    model.append(status: "completed", items: lines, date: early)
    let mixed = model.latestFirst[0]
    precondition(model.orderCount == 1 && mixed.count == 1 && mixed.units == 3)
    precondition(mixed.mixedOptions && mixed.options.isEmpty)
    model.append(status: "delivered", items: [one, one], date: late)
    let next = model.latestFirst[0]
    precondition(next.count == 2 && next.units == 7 && !next.mixedOptions && next.variantID == "a")
}
let nested = PPPurchaseRecord(raw: ["snapshot": ["productId": "treats"]], date: nil)
precondition(nested?.id == "treats")
precondition(PPPurchaseRecord(raw: "invalid/id", date: nil) == nil)
precondition(PPPurchaseHistory.searchKey("آلْـطَّعام ٥٠٠ ABC") == "الطعام 500 abc")
"""
        subprocess.run(["swift", "-"], input=program, text=True, check=True, timeout=60)

    def test_cart_requires_current_stock_and_successful_add(self):
        add = CONTROLLER.split("func add(_ product:", 1)[1]
        for token in ("checkSession()", "canChangeSelection", "current(product)", "product.availability == nil",
                      "quantity <= limit(for: product)", "currentQuantity == inCart(product)",
                      "self.addingID == product.id", "case .success where added > 0:"):
            self.assertIn(token, add)
        self.assertLess(add.index("case .success where added > 0:"), add.index("self.addedID = product.id"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
