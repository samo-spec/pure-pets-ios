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
assert "localizedPrimaryButtonTitle" not in src.rsplit("static BOOL PPHomePromoApplyResolvedAction", 1)[1].split("return supported;", 1)[0]
assert "self.hasLoadedProjection = NO;" in src
assert "if (!self.hasLoadedProjection)" in src
assert src.count("self.deliveryEpoch += 1;") == 2
cache = src.split("- (void)startListeningWithCompletion:", 1)[1].split("[self enqueueCompletion:", 1)[0]
assert cache.index("epoch != self.deliveryEpoch") < cache.index("completion(cachedCards")
assert cache.count("isEqualToString:PPHomePromoIdentityKey()") == 2

# The delivery contract spans the manager, Home's independent lifecycle and
# the destination controller, even when only source checks can run.
controller = (root.parent / "ModrenAppVC" / "PPHomeViewController.m").read_text()
bridge = (root.parent / "ModrenAppVC/SwiftUIHome/Bridge/PPHomeDataBridge.m").read_text()
assert 'queryItemWithName:@"collectionItems" value:@"1"' in src
assert 'queryItemWithName:@"petType"' in src
assert 'X-Cache-TTL-Seconds' in handler and 'X-Revalidate-At' in handler
assert handler.index("if (statusCode == 304") < handler.index("taskSelf.validUntil = deadline")
assert "now < self.validUntil" in cache
assert "self.validUntil <= NSDate.date.timeIntervalSince1970" in src
assert "card.projectionSession isEqualToString:self.analyticsSessionID" in src
assert src.count("card.projectionSession = self.analyticsSessionID;") == 2
assert '"projectionIdentity" : card.projectionIdentity' in bridge
assert 'promotionExpiryTimer' in bridge and 'publishPromotionProjection:projection' in bridge
assert "item.revision == card.revision" in src and "item.resolvedAction isEqual:card.resolvedAction" in src
assert "milliseconds < 1000" in src and "self.impressions containsObject:card.cardID" in src
events = src.split("#pragma mark - Signed-in surface events", 1)[1].split("- (void)stopListening", 1)[0]
assert "PPFirebaseSessionAuthorizationOptionRequireSignedIn" in events
assert "PPFirebaseSessionAuthorizationOptionIncludeAppCheck" in events
assert "pendingEvents.count >= 30" in events
assert 'session isEqualToString:self.analyticsSessionID' in events
assert 'identity isEqualToString:PPHomePromoIdentityKey()' in events
assert 'projectionGeneration != mainSelf.promotionGeneration' in bridge
assert 'UIApplicationStateActive' in bridge and 'schedulePromotionRefresh' in bridge
routes = controller.split("#pragma mark - Promotion routes", 1)[1].split("#pragma mark - Location routes", 1)[0]
assert 'getDocumentWithSource:FIRFirestoreSourceServer' in routes
assert 'PPHomeCampaignPublicRecord(snapshot.data, type)' in routes
assert 'is_visible_in_user_app' in controller and 'verificationStatus' in controller
assert 'generation != self.campaignGeneration' in routes
assert 'UIApplicationOpenURLOptionUniversalLinksOnly' in routes
assert 'action[@"fallbackUrl"]' in routes and 'action[@"message"]' in routes
assert 'isCurrentCard:card' in routes
assert 'PPHomeCampaignListController' in routes and 'pp_campaignSourceVisible:presenter' in routes
assert 'list.onDisappear' in routes
assert routes.count('postNotificationName:@"PPHomeCampaignLookupActive"') == 2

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
                assert(last.resolvedAction.count == 0);
                NSDictionary *item = @{@"type":@"service", @"targetId":@"svc_42", @"titleEn":@"Care"};
                NSDictionary *collection = @{@"type":@"collection", @"targetId":@"col_42", @"items":@[item,NSNull.null]};
                NSDictionary *live = @{@"id":@"campaign_1", @"position":@1, @"revision":@5,
                    @"content":@{@"en":@{@"title":@"Care", @"accessibilityLabel":@"Care at home"},
                                 @"ar":@{@"subtitle":@"incomplete"}},
                    @"media":@{@"imageUrl":@"https://example.com/a.png", @"alt":@{@"en":@"Kitten"}},
                    @"startsAt":@"2020-01-01T00:00:00.000Z", @"endsAt":@"2099-01-01T00:00:00Z",
                    @"action":collection};
                NSDictionary *surface = @{@"autoAdvanceSeconds":@0, @"loopEnabled":@NO};
                PPHomePromoCarouselCard *campaign = PPHomePromoCardFromRemoteDictionary(live, surface);
                assert(campaign.isInWindow && campaign.revision == 5 && !campaign.loopEnabled);
                assert(campaign.autoScrollInterval == 0 && campaign.subtitleTextEn.length == 0);
                assert(campaign.subtitleTextAr.length == 0 && [campaign.titleTextAr isEqual:@"Care"]);
                assert([campaign.accessibilityLabelAr isEqual:@"Care at home"] && [campaign.altTextAr isEqual:@"Kitten"]);
                assert([campaign.resolvedAction[@"items"] count] == 1);
                NSDictionary *cacheRow = [campaign toDictionary];
                assert([NSPropertyListSerialization propertyList:cacheRow isValidForFormat:NSPropertyListBinaryFormat_v1_0]);
                PPHomePromoCarouselCard *cached = [[PPHomePromoCarouselCard alloc] initWithDictionary:cacheRow documentID:nil];
                assert([cached.resolvedAction isEqual:campaign.resolvedAction] && [cached.endsAt isEqual:campaign.endsAt]);
                assert([cached.altTextEn isEqual:@"Kitten"] && cached.revision == 5 && !cached.loopEnabled && cached.autoScrollInterval == 0);
                NSMutableDictionary *changed = live.mutableCopy;
                changed[@"endsAt"] = @"2020-01-02T00:00:00.000Z";
                assert(([mgr cardsFromRemotePayload:@{@"items":@[changed]}].count == 0));
                changed[@"endsAt"] = @"not a date";
                assert(PPHomePromoCardFromRemoteDictionary(changed, surface) == nil);
                changed[@"endsAt"] = NSNull.null;
                changed[@"startsAt"] = @"2099-01-02T00:00:00Z";
                assert(([mgr cardsFromRemotePayload:@{@"items":@[changed]}].count == 0));
                changed[@"startsAt"] = NSNull.null;
                changed[@"id"] = @"aaa";
                assert(([[mgr cardsFromRemotePayload:@{@"items":@[live,changed]}].firstObject.cardID isEqual:@"campaign_1"]));
                NSArray *valid = @[@{@"type":@"web", @"url":@"https://example.com"},
                    @{@"type":@"appLink", @"universalLink":@"https://example.com/open", @"fallbackUrl":@"https://example.com/site"},
                    @{@"type":@"whatsapp", @"phoneNumber":@"+201234567890", @"message":@"مرحبا + hello"},
                    @{@"type":@"product", @"targetId":@"prd-1"}, @{@"type":@"accessory", @"targetId":@"acc-2"},
                    @{@"type":@"ad", @"targetId":@"ad:42"}, @{@"type":@"category", @"targetId":@"cat_22"},
                    @{@"type":@"screen", @"screenKey":@"savedItems"}, item, collection];
                for (NSDictionary *action in valid) {
                    assert(PPHomePromoApplyResolvedAction(campaign, action));
                    assert([campaign.resolvedAction[@"type"] isEqual:action[@"type"]]);
                }
                NSArray *invalid = @[@{@"type":@"web", @"url":@"https://user@example.com"},
                    @{@"type":@"appLink", @"universalLink":@"myapp://open", @"fallbackUrl":@"javascript:alert()"},
                    @{@"type":@"whatsapp", @"phoneNumber":@"+201234567890", @"message":@""},
                    @{@"type":@"ad", @"targetId":@"../bad"}, @{@"type":@"product", @"targetId":@"8"},
                    @{@"type":@"screen", @"screenKey":@"admin"}, @{@"type":@"collection", @"targetId":@"empty"}];
                for (NSDictionary *action in invalid) {
                    assert(!PPHomePromoApplyResolvedAction(campaign, action));
                    assert(!campaign.resolvedAction.count && campaign.hidePrimaryButton && !campaign.cardTapValue.length);
                }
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
print("PASS off-main promotion projection, stable ordering, locale fallback, schedule, cache, ten routes and rejection guards")

