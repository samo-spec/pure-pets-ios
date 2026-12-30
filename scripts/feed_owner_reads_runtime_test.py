"""Exercise the actual Objective-C owner read coordinator on macOS Foundation.
Use a local Auth double and controlled completions. No iOS target or Firestore.
"""
from pathlib import Path
import subprocess
import tempfile

here = Path(__file__).resolve().parent
root = here if (here / "Pure Pets").is_dir() else here.parent
helper = root / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.m"
source = helper.read_text()
start = source.index("typedef void (^PPUniversalOwnerReply)")
coordinator = source[start:source.index("@implementation PPUniversalCellSwiftUIBridge", start)]
owner = source.split("+ (void)fetchOwnerProfileForUID:", 1)[1].split("\n@end", 1)[0]
assert owner.index("officialMarketplaceNameForUserID:uid") < owner.index("PPUniversalJoinOwnerRead(")
assert owner.count("PPUniversalJoinOwnerRead(") == owner.count("if (!deliver) return;") == 2
assert 'PPUniversalJoinOwnerRead(uid, providerType, completion)' in owner
assert 'PPUniversalJoinOwnerRead(uid, @"publicAd", completion)' in owner
assert 'deliver(error ? nil : name, error ? nil : avatarURL, 0.0);' in owner
assert 'deliver(name, avatarURL, PPUniversalSwiftUIOwnerRating(user, modelObject));' in owner

fixture = r"""
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>

@interface TestUser : NSObject
@property (nonatomic, copy) NSString *uid;
@end
@implementation TestUser
@end

@interface FIRAuth : NSObject
@property (nonatomic, strong) TestUser *currentUser;
+ (instancetype)auth;
@end
@implementation FIRAuth
+ (instancetype)auth {
    static FIRAuth *auth;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ auth = [FIRAuth new]; });
    return auth;
}
@end
static void signIn(NSString *viewer) {
    TestUser *user = viewer ? [TestUser new] : nil;
    user.uid = viewer;
    FIRAuth.auth.currentUser = user;
}
#define CHECK(test) do { if (!(test)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #test); exit(1); } } while (0)
""" + coordinator + r"""
int main(void) {
    @autoreleasepool {
        CHECK([NSThread isMainThread]);
        signIn(@"viewer-a");
        NSMutableArray *order = [NSMutableArray array];
        PPUniversalOwnerReply leader = nil;
        for (int index = 0; index < 32; index++) {
            PPUniversalOwnerReply result = PPUniversalJoinOwnerRead(@"one", @"marketplace",
                ^(NSString *name, NSString *avatar, double rating) {
                    CHECK([name isEqualToString:@"A"] && [avatar isEqualToString:@"avatar"] && rating == 4.25);
                    [order addObject:@(index)];
                });
            CHECK((index == 0) == (result != nil));
            if (result) leader = result;
        }
        __block int otherCalls = 0;
        PPUniversalOwnerReply other = ^(NSString *name, NSString *avatar, double rating) {
            CHECK([name isEqualToString:@"other"]);
            otherCalls++;
        };
        PPUniversalOwnerReply provider = PPUniversalJoinOwnerRead(@"one", @"pharmacy", other);
        PPUniversalOwnerReply publicAd = PPUniversalJoinOwnerRead(@"one", @"publicAd", other);
        PPUniversalOwnerReply different = PPUniversalJoinOwnerRead(@"two", @"marketplace", other);
        CHECK(provider && publicAd && different && leader);
        leader(@"A", @"avatar", 4.25);
        CHECK(order.count == 32 && otherCalls == 0);
        for (int i = 0; i < 32; i++) CHECK([order[i] intValue] == i);
        different(@"other", nil, 0);
        publicAd(@"other", nil, 0);
        provider(@"other", nil, 0);
        CHECK(otherCalls == 3);

        __block int misses = 0;
        __block PPUniversalOwnerReply retry = nil;
        PPUniversalOwnerReply failure = PPUniversalJoinOwnerRead(@"one", @"marketplace",
            ^(NSString *name, NSString *avatar, double rating) {
                CHECK(!name && !avatar && rating == 0);
                misses++;
                retry = PPUniversalJoinOwnerRead(@"one", @"marketplace", other);
            });
        CHECK(failure);
        CHECK(!PPUniversalJoinOwnerRead(@"one", @"marketplace", ^(NSString *name, NSString *avatar, double rating) {
            CHECK(!name && !avatar && rating == 0);
            misses++;
        }));
        failure(nil, nil, 0);
        CHECK(retry && misses == 2);
        // Old duplicate deliveries cannot consume a new attempt's callbacks.
        leader(@"old", nil, 0);
        failure(nil, nil, 0);
        CHECK(misses == 2 && order.count == 32 && otherCalls == 3);
        retry(@"other", nil, 0);
        CHECK(otherCalls == 4);

        __block int rejected = 0;
        PPUniversalOwnerReply stale = ^(NSString *name, NSString *avatar, double rating) {
            CHECK(!name && !avatar && rating == 0);
            rejected++;
        };
        PPUniversalOwnerReply accountA = PPUniversalJoinOwnerRead(@"owner", @"publicAd", stale);
        signIn(nil);
        PPUniversalOwnerReply guest = PPUniversalJoinOwnerRead(@"owner", @"publicAd", stale);
        signIn(@"viewer-b");
        PPUniversalOwnerReply accountB = PPUniversalJoinOwnerRead(@"owner", @"publicAd", other);
        CHECK(accountA && guest && accountB);
        accountA(@"A", @"avatar", 4.25);
        guest(@"guest", @"avatar", 3.0);
        CHECK(rejected == 2 && otherCalls == 4);
        accountB(@"other", nil, 0);
        CHECK(otherCalls == 5);

        PPUniversalOwnerReply handoff = PPUniversalJoinOwnerRead(@"owner", @"marketplace",
            ^(NSString *name, NSString *avatar, double rating) { signIn(nil); });
        CHECK(handoff && !PPUniversalJoinOwnerRead(@"owner", @"marketplace", stale));
        handoff(@"B", @"avatar", 4.25);
        CHECK(rejected == 3);
        puts("PASS 32 subscribers, ordering, owner/type/viewer isolation, failure, reentrant retry, stale completion, logout during delivery");
    }
    return 0;
}
"""
with tempfile.TemporaryDirectory(prefix="feed-owner-") as tempdir:
    binary = Path(tempdir) / "owner-read-check"
    subprocess.run(["clang", "-fobjc-arc", "-fblocks", "-framework", "Foundation",
                    "-x", "objective-c", "-", "-o", str(binary)], input=fixture, text=True, check=True)
    subprocess.run([str(binary)], check=True, timeout=15)

