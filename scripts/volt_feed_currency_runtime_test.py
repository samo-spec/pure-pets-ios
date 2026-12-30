"""Compare the feed price path with an independent uncached Foundation formatter.

Run from the repo on macOS. Pass --candidate and --baseline to compare source
snapshots. --benchmark prints descriptive timings only, never a pass threshold.
"""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
parser.add_argument("--candidate", type=Path)
parser.add_argument("--baseline", type=Path)
parser.add_argument("--benchmark", action="store_true")
args = parser.parse_args()
app = args.root / "Pure Pets"
current = (args.candidate or app / "GM.m").read_text()
original = args.baseline.read_text() if args.baseline else None
chat = (app / "MainApp/NewChats/helpers/PPChatsFunc.m").read_text()


def method(source, signature):
    start = source.index(signature)
    return source[start:source.index("\n}", start) + 2]


def price_methods(source):
    start = source.index("+ (NSString *)formatPrice:(id)price {")
    end = source.index("+ (NSNumber * _Nullable)moneyNumberFromInput:", start)
    return method(source, "+ (NSNumber *)pp_coerceNumber:") + "\n" + source[start:end]


# Retain the pre-cache price contract for routine runs without a baseline.
reference = r'''
+ (NSString *)formatPrice:(id)price currencyCode:(NSString *)code freeLabel:(NSString *)label {
    NSNumber *n = [self pp_coerceNumber:price];
    if (!n) return @"";
    if (fabs(n.doubleValue) < DBL_EPSILON) return label ?: kLang(@"Free");
    NSNumberFormatter *formatter = [NSNumberFormatter new];
    formatter.numberStyle = NSNumberFormatterCurrencyStyle;
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_QA"];
    if (code.length) formatter.currencyCode = code;
    formatter.minimumFractionDigits = fmod(fabs(n.doubleValue), 1.0) > 0.0001 ? 2 : 0;
    formatter.maximumFractionDigits = 2;
    return [PPChatsFunc pp_forceLatinDigits:[formatter stringFromNumber:n] ?: @""];
}
'''

fixture = r'''
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <float.h>
#import <math.h>
#import <time.h>

static NSString *freeText;
#define kLang(key) freeText
@interface PPChatsFunc : NSObject @end
@implementation PPChatsFunc
''' + method(chat, "+ (NSString *)pp_forceLatinDigits:") + r'''
@end
@interface Baseline : NSObject @end
@implementation Baseline
''' + (price_methods(original) if original else method(current, "+ (NSNumber *)pp_coerceNumber:") + reference) + r'''
@end
@interface GM : NSObject @end
@implementation GM
''' + price_methods(current) + r'''
@end
static void check(BOOL ok, NSString *message) {
    if (!ok) { fprintf(stderr, "FAIL %s\n", message.UTF8String); exit(1); }
}
static void compare(id value, NSString *currency, NSString *label) {
    NSString *expected = [Baseline formatPrice:value currencyCode:currency freeLabel:label];
    NSString *actual = [GM formatPrice:value currencyCode:currency freeLabel:label];
    if (![actual isEqualToString:expected]) {
        check(NO, [NSString stringWithFormat:@"%@ %@ expected <%@> got <%@>", value,currency,expected,actual]);
    }
}
static void parity(void) {
    NSArray *prices = @[@0, @(-0.0), @(DBL_EPSILON/2), @1, @(-17), @(1.00009), @(1.00011),
        @0.005, @(-0.015), @18.999, @(-9.99), @1250000.34,
        [NSDecimalNumber decimalNumberWithString:@"9999999.995"], @"9", @"-19,75", @" 135.30 QAR ",
        @"", @" ", @"invalid", @"١٢", NSNull.null, @[]];
    NSArray *codes = @[NSNull.null, @"", @"QAR", @"USD", @"EUR", @"JPY", @"KWD", @"qar", @"Rials", @"ر.ق", @"ريال"];
    NSArray *labels = @[NSNull.null, @"", @"Free", @"مجاني"];
    for (id label in labels) for (id code in codes) for (id price in prices) @autoreleasepool {
        compare(price, code == NSNull.null ? nil : code, label == NSNull.null ? nil : label);
    }
    compare(nil, nil, nil);
    check([[GM formatPrice:nil] isEqual:@""], @"nil");
    check([[GM formatPrice:@0] isEqual:freeText], @"localized fallback");
    check([[GM formatPrice:@0 currencyCode:@"USD"] isEqual:freeText], @"currency fallback");
    check([[GM formatPrice:@0 currencyCode:nil freeLabel:@""] isEqual:@""], @"blank override");
    check([[PPChatsFunc pp_forceLatinDigits:@"٠١۲۳"] isEqual:@"0123"], @"Latin digits");
    NSMutableString *code = [@"QAR" mutableCopy];
    compare(@5, code, nil);
    [code setString:@"EUR"];
    compare(@5, code, nil);
    compare(@5, @"QAR", nil);
}
static double elapsed(BOOL old) {
    NSArray *prices = @[@5, @(-5.25), @25, @27.5, @3.99, @(-5000)];
    NSArray *codes = @[@"QAR", @"QAR", @"USD", @"EUR"];
    NSUInteger sum = 0;
    uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    for (int i=0; i<600; i++) @autoreleasepool {
        NSNumber *n = prices[i%prices.count];
        NSString *code = codes[i%codes.count];
        NSString *price = old ? [Baseline formatPrice:n currencyCode:code freeLabel:nil]
                              : [GM formatPrice:n currencyCode:code freeLabel:nil];
        sum += price.length;
    }
    check(sum > 600, @"empty prices");
    return (clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start) / 1e6;
}
static NSNumberFormatter *threadCheck(void) {
    NSString *key = @"com.purepets.GM.currencyFormatters";
    NSMutableDictionary *thread = NSThread.currentThread.threadDictionary;
    check(thread[key] == nil, @"new thread already has formatters");
    compare(@5, @"QAR", nil);
    NSDictionary *cache = thread[key];
    NSNumberFormatter *whole = cache[@[@"QAR", @NO]];
    check(whole != nil && cache.count == 1, @"whole amount formatter missing");
    compare(@6, @"QAR", nil);
    check(cache[@[@"QAR", @NO]] == whole, @"whole formatter was recreated");
    compare(@6.25, @"QAR", nil);
    check(cache.count == 2 && cache[@[@"QAR", @YES]] != whole, @"fraction isolation");
    compare(@5, nil, nil);
    compare(@6, @"", nil);
    check(cache.count == 3, @"nil and empty currency should share defaults");
    for (int i=0; i<2; i++) for (NSString *code in @[@"USD",@"EUR",@"CAD",@"JPY",@"KWD",@"EGP",@"GBP",@"AED",@"JOD"]) {
        compare(@(i ? 3.75 : -7), code, nil);
        check([thread[key] count] <= 8, @"per-thread cache exceeded limit");
    }
    compare(@5, @"QAR", nil);
    return whole;
}
int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *locale = NSLocale.currentLocale.localeIdentifier;
        freeText = [locale hasPrefix:@"ar"] ? @"مجاني" : @"Free";
        NSMutableArray *held = [NSMutableArray new];
        dispatch_group_t group = dispatch_group_create();
        for (int i=0;i<4;i++) {
            dispatch_group_enter(group);
            [NSThread detachNewThreadWithBlock:^{
                @autoreleasepool {
                    NSNumberFormatter *f = threadCheck();
                    @synchronized(held) {
                        for (NSNumberFormatter *existing in held) check(existing != f, @"formatter shared across threads");
                        [held addObject:f];
                    }
                    dispatch_group_leave(group);
                }
            }];
        }
        NSNumberFormatter *mainFormatter = threadCheck();
        parity();
        check(dispatch_group_wait(group, dispatch_time(DISPATCH_TIME_NOW, 15*NSEC_PER_SEC)) == 0, @"thread timeout");
        check(held.count == 4, @"missing worker");
        for (NSNumberFormatter *existing in held) check(existing != mainFormatter, @"worker used main formatter");
        printf("PASS %s parity, fallbacks, mutable currency, thread isolation and bounded reuse\n",locale.UTF8String);
        if (getenv("RUN_BENCHMARK")) {
            NSMutableArray *old = [NSMutableArray new], *fresh = [NSMutableArray new];
            for (int i=0;i<5;i++) {
                if (i%2) [fresh addObject:@(elapsed(NO))];
                [old addObject:@(elapsed(YES))];
                if (!(i%2)) [fresh addObject:@(elapsed(NO))];
            }
            [old sortUsingSelector:@selector(compare:)];
            [fresh sortUsingSelector:@selector(compare:)];
            printf("Host median, 5 x 600 mixed prices, baseline %.3f ms candidate %.3f ms\n",
                [old[2] doubleValue], [fresh[2] doubleValue]);
        }
    }
}
'''

with tempfile.TemporaryDirectory(prefix="feed-currency-") as output:
    binary = Path(output) / "test"
    subprocess.run(["xcrun", "--sdk", "macosx", "clang", "-O2", "-fobjc-arc", "-fblocks",
                    "-framework", "Foundation", "-x", "objective-c", "-", "-o", str(binary)],
                   input=fixture, text=True, check=True, timeout=60)
    for locale in ("en_QA", "ar_QA"):
        env = os.environ.copy()
        if args.benchmark:
            env["RUN_BENCHMARK"] = "1"
        subprocess.run([str(binary), "-AppleLocale", locale, "-AppleLanguages", f"({locale[:2]})"],
                       check=True, timeout=60, env=env)

