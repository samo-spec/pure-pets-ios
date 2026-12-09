from pathlib import Path
import re
app = Path(__file__).resolve().parents[1] / "Pure Pets"
base = app / "MainApp/PAYMENTS/CartAndOrdersFiles"
card = (base / "PPCartBranchBannerView.m").read_text()
controller = (base / "CartViewController.m").read_text()
scope = controller[controller.index("- (void)pp_showBranchNoticeWithBranchName:"):controller.index("#pragma mark - Saved For Later Inline Rows")]
assert "PPTouchTargetMin" in card and "UIContentSizeCategoryIsAccessibilityCategory" in card
assert "GM boldFontWithSize:" in card and "UIFontMetrics" in card
assert "ppSurfaceBorder" in card and "semanticAttributeForCurrentLanguage" in card
assert "@[_saveUnavailableButton, _removeUnavailableButton]" in card
assert "_actionStackView.hidden = !blocked" in card and "_adjustmentLabel.hidden = !blocked" in card
assert "numberOfLines = 0" in card and "constraintEqualToConstant:32" not in card
assert "prepareForAvailableWidth:tableWidth" in scope and "MAX(140.0" not in scope
assert "UIAlertController" not in scope and "PPAlertHelper showActionSheetIn:" in scope
assert "pp_confirmBranchUnavailableRemoval" in scope
assert "availableQuantityForItem:item] == 0" in scope
assert "isSyncPendingForItem:item" in scope and "isLocked" in scope
assert "saveItemForLater:item" in scope and "isItemSaved:item.itemID" in scope
assert "remaining.count == 0" in scope
assert "setCheckoutLoading:NO" in controller and "pp_presentUnavailableItemsAlertForItems:outOfStock" in controller
for locale in ("ar","en"):
    strings = (app / f"{locale}.lproj/Localizable.strings").read_text()
    for key in set(re.findall(r'@"(cart_branch_orion_[a-z_]+)"',card+scope)):
        assert strings.count(f'"{key}" =') == 1,(locale,key)
print("PASS: cart stock recovery card, adaptive sizing, PPAlertHelper, stock gates, saved-item routing and bilingual copy")
