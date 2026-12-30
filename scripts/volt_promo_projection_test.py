"""Exercise the actual promotion projection with Foundation, isolated from iOS/Firebase."""
import pathlib
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/Banners"
src = (root / "PPBannersManager.m").read_text()
header = (root / "PPBannersManager.h").read_text()
handler = src.split("completionHandler:^(NSData", 1)[1].split("[task resume]", 1)[0]
commit = handler.index("dispatch_async(dispatch_get_main_queue()")
assert handler.index("JSONObjectWithData:") < commit, "JSON is decoded on the UI queue"
assert handler.index("cardsFromRemotePayload:") < commit, "projection is still on main"
assert commit < handler.index("generation != taskSelf.requestGeneration") < handler.index("taskSelf.etag =")
assert handler.index("PPHomePromoIdentityKey()") < handler.index("taskSelf.etag =")
assert handler.index("if (!projectedCards)") < handler.rindex("taskSelf.etag =")
assert "localizedPrimaryButtonTitle" not in src.split("static BOOL PPHomePromoApplyResolvedAction", 1)[1].split("return supported;", 1)[0]
assert "self.hasLoadedProjection = NO;" in src
assert "if (!self.hasLoadedProjection)" in src
assert src.count("self.deliveryEpoch += 1;") == 2
cache = src.split("- (void)startListeningWithCompletion:", 1)[1].split("[self enqueueCompletion:", 1)[0]
assert cache.index("epoch != self.deliveryEpoch") < cache.index("completion(cachedCards")
assert cache.count("isEqualToString:PPHomePromoIdentityKey()") == 2

def between(a, b):
    return src[src.index(a):src.index(b, src.index(a))]

unit = r"""
#import <Foundation/Foundation.h>
#include <assert.h>
typedef enum {PPBannerTextStyleBlack, PPBannerTextStyleWhite} PPBannerTextStyle;
typedef enum {PPBannerOnTapOpenUrl, PPBannerOnTapViewAccessory, PPBannerOnTapWhatsApp,
              PPBannerOnTapViewAd, PPBannerOnTapCallPhoneNumber} PPBannerOnTapAction;
"""
unit += header[header.index("@interface PPHomePromoCarouselCard"):header.index("@interface PPHomePromoCarouselManager")]
unit += between("static NSString *PPHomePromoSafeString", "static NSString *PPHomePromoLocalizedString")
unit += 'static NSString *PPHomePromoLocalizedString(NSString *en, NSString *ar) { abort(); }\n'
unit += between("@implementation PPHomePromoCarouselCard", "static NSString *PPHomePromoAppVersion")
unit += between("static BOOL PPHomePromoIsHTTPSURL", "@interface PPHomePromoCarouselManager")
unit += "@interface PPHomePromoCarouselManager:NSObject\n@end\n@implementation PPHomePromoCarouselManager\n"
unit += between("- (NSArray<PPHomePromoCarouselCard *> *)sortedVisibleCardsFromArray:", "- (void)fetchRemoteCardsWithCompletion:")
unit += r"""
@end
int main(void) {
    @autoreleasepool {
        PPHomePromoCarouselManager *mgr = [PPHomePromoCarouselManager new];
        dispatch_group_t group = dispatch_group_create();
        dispatch_group_async(group, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
            @autoreleasepool {
                assert(!NSThread.isMainThread);
                NSDictionary *a = @{@"id":@"a", @"position":NSNull.null, @"content":@{@"ar":@{@"title":@"حيوانات", @"cta":@"افتح"}},
                    @"action":@{@"type":@"category", @"targetId":@"8"}};
                NSDictionary *b = @{@"id":@"b", @"position":@2, @"content":@{@"en":@{@"title":@"Care"}},
                    @"action":@{@"type":@"web",@"url":@"http://invalid.example"}};
                NSArray *rows = [mgr cardsFromRemotePayload:@{@"surface":@{@"autoAdvanceSeconds": NSNull.null},
                    @"items":@[b, NSNull.null, @{}, a]}];
                assert(rows.count==2);
                PPHomePromoCarouselCard *first = rows.firstObject, *last = rows.lastObject;
                assert([first.cardID isEqual:@"a"] && first.sortOrder==0);
                assert([first.titleTextEn isEqual:@"حيوانات"] && !first.hidePrimaryButton);
                assert(first.autoScrollInterval==6 && [first.cardTapValue isEqual:@"8"]);
                assert([last.titleTextAr isEqual:@"Care"] && last.hidePrimaryButton);
                assert([mgr cardsFromRemotePayload:@{}].count==0);
                assert(([mgr cardsFromRemotePayload:@{@"items":@[a],@"surface":@{@"autoAdvanceSeconds":@"3.5"}}].firstObject.autoScrollInterval == 3.5));
            }
        });
        assert(dispatch_group_wait(group, dispatch_time(DISPATCH_TIME_NOW, 5*NSEC_PER_SEC)) == 0);
    }
    return 0;
}
"""
with tempfile.TemporaryDirectory() as tmp:
    exe = str(pathlib.Path(tmp) / "promos")
    subprocess.run(["xcrun", "--sdk", "macosx", "clang", "-x", "objective-c", "-fobjc-arc",
                    "-fblocks", "-framework", "Foundation", "-o", exe, "-"], input=unit, text=True, check=True)
    subprocess.run([exe], check=True)
print("PASS off-main promotion projection, ordering, Arabic and English fallback, nulls, actions, interval and commit guards")

