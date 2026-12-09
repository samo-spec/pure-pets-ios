"""Exercise the real extracted Objective-C metadata decoder against synthetic errors."""
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
M = (ROOT / "Pure Pets/MainApp/PAYMENTS/Manager/Order/PPOrderManager.m").read_text()
V = (ROOT / "Pure Pets/MainApp/PAYMENTS/PPPaymentsFiles/PPSelectPaymentVC.m").read_text()

class CheckoutMetadata(unittest.TestCase):
    def test_actual_decoder(self):
        start = M.index("static NSString *PPOrderFunctionsMessageCandidate(")
        end = M.index("static NSString *PPOrderLocalizedKnownBackendMessage", start)
        prefix = """#import <Foundation/Foundation.h>
#define kLang(x) (x)
static NSString *PPOrderTrimmedString(id x) {
    return [x isKindOfClass:NSString.class] ? [x stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
}
"""
        main = """
int main(void) { @autoreleasepool {
    NSString *idValue = @"catalog_b250d629eddf3ecf181b01eef480394d90e2c4df";
    NSDictionary *info = @{@"details": @{@"itemId":idValue, @"domainCode":@"BRANCH_STOCK_INSUFFICIENT"}, NSLocalizedDescriptionKey:@"The selected store does not have enough stock for this item."};
    NSCAssert([PPOrderFunctionsMessageCandidate(info,0) isEqualToString:info[NSLocalizedDescriptionKey]], @"message must outrank metadata");
    NSCAssert([PPOrderCheckoutDomainCode(info) isEqualToString:@"BRANCH_STOCK_INSUFFICIENT"], @"domain code");
    NSCAssert([PPOrderCheckoutMessageForDomainCode(PPOrderCheckoutDomainCode(info)) isEqualToString:@"checkout_items_unavailable_review_cart"], @"cart recovery");
    NSCAssert(PPOrderFunctionsMessageCandidate(@{@"details": @{@"itemId":idValue}},0).length == 0, @"ID cannot become display text");
    NSCAssert(PPOrderFunctionsMessageCandidate(@{@"details": @{@"availableQuantity":@0}},0).length == 0, @"quantity cannot become display text");
    NSCAssert([PPOrderFunctionsMessageCandidate(@{@"error":@{@"message":@"Shipping address not found."}},0) isEqualToString:@"Shipping address not found."], @"nested explicit message");
    NSCAssert([PPOrderCheckoutMessageForDomainCode(@"PRICE_CHANGED") isEqualToString:@"checkout_delivery_fee_changed"], @"price guard");
    NSCAssert([PPOrderCheckoutMessageForDomainCode(@"CONSUMER_STOCK_SYNC_IN_PROGRESS") isEqualToString:@"checkout_store_stock_refresh_required"], @"sync guard");
    NSCAssert(PPOrderCheckoutMessageForDomainCode(@"UNRECOGNIZED").length == 0, @"unknown code");
    NSLog(@"9 decoder assertions passed");
} return 0; }
"""
        with tempfile.TemporaryDirectory() as d:
            source = Path(d)/"decoder.m"
            binary = Path(d)/"decoder"
            source.write_text(prefix + M[start:end] + main)
            subprocess.run(["xcrun", "--sdk", "macosx", "clang", "-fobjc-arc", "-framework", "Foundation", str(source), "-o", str(binary)], check=True)
            subprocess.run([str(binary)], check=True)

    def test_cart_review_takes_precedence_over_payment_retry(self):
        self.assertIn("isRetryable && !needsCartReview", V)
        self.assertIn('@"catalog_"', V)
        self.assertIn('userInfo[@"domainCode"] = domainCode', M)
        self.assertIn("getDocumentWithSource:FIRFirestoreSourceServer completion:", M.split("- (void)validateInventoryForItems:",1)[1].split("+ (BOOL)canUserCancelOrder:",1)[0])

if __name__ == "__main__":
    unittest.main(verbosity=2)
