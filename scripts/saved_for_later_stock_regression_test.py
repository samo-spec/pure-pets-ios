#!/usr/bin/env python3
"""Exercise the actual stock decision helper and guard saved-only UI/action wiring."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
cart = (root / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/CartViewController.m").read_text()
universal = (root / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
helper = (root / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.m").read_text()
start = cart.index("static NSInteger PPSavedEffectiveStock(")
end = cart.index("\n}", start) + 2
function = cart[start:end]
program = "#import <Foundation/Foundation.h>\n#import <assert.h>\n" + function + """
int main(void) {
    assert(PPSavedEffectiveStock(5, NO, NO, NO, NO, 0) == 5);
    assert(PPSavedEffectiveStock(0, NO, NO, NO, NO, 0) == 0);
    assert(PPSavedEffectiveStock(5, YES, NO, NO, NO, 0) == 0);
    assert(PPSavedEffectiveStock(5, NO, YES, NO, YES, 5) == 0);
    assert(PPSavedEffectiveStock(5, NO, YES, YES, NO, 5) == NSNotFound);
    assert(PPSavedEffectiveStock(5, NO, YES, YES, YES, 0) == NSNotFound);
    assert(PPSavedEffectiveStock(0, NO, YES, YES, YES, 5) == NSNotFound);
    assert(PPSavedEffectiveStock(5, NO, YES, YES, YES, 5) == 5);
    assert(PPSavedEffectiveStock(0, NO, YES, YES, YES, 0) == 0);
    assert(PPSavedEffectiveStock(5, YES, YES, YES, YES, 0) == 0);
    return 0;
}
"""
with tempfile.TemporaryDirectory() as folder:
    src = Path(folder) / "stock.m"
    exe = Path(folder) / "stock"
    src.write_text(program)
    subprocess.run(["xcrun", "clang", "-framework", "Foundation", str(src), "-o", str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
print("PASS: 10 effective-stock scenarios against the actual Objective-C helper.")

assert "viewModel.itemQuantitiy = item.stockQuantity;" in cart
assert "getDocumentWithSource:FIRFirestoreSourceServer" in cart
assert "doc.metadata.isFromCache || doc.metadata.hasPendingWrites" in cart
assert "stock == NSNotFound) return PPUniversalAvailabilityToneNeutral" in helper
assert "store.model.usesQuantityControl || store.context == .savedForLater" in universal
assert "store.context == .savedForLater ? savedActionTint" in universal
assert "saved_stock_check_action" in universal
move_start = cart.index("- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{")
move_end = cart.index("- (void)pp_moveCartItemToSavedForLater:", move_start)
assert "pp_registerStockNotificationForSavedItem:" not in cart[move_start:move_end]
assert 'status isEqualToString:@"already_available"' in cart
assert 'status isEqualToString:@"registered"' in cart
assert 'status isEqualToString:@"already_registered"' in cart
print("PASS: saved-only universal rendering, unknown stock, fresh read, explicit notification intent, and response routing guards.")
