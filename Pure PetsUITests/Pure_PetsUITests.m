//
//  Pure_PetsUITests.m
//  Pure PetsUITests
//
//  Created by Mohammed Ahmed on 20/07/2024.
//

#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>

@interface Pure_PetsUITests : XCTestCase

@end

@implementation Pure_PetsUITests

- (void)setUp {
    [super setUp];
    self.continueAfterFailure = NO;
}

- (XCUIApplication *)launchHomeWithArguments:(NSArray<NSString *> *)arguments {
    XCUIApplication *app = [[XCUIApplication alloc] init];
    app.launchArguments = arguments;
    [app launch];
    XCUIElement *home = app.buttons[@"pp.commandDeck.home"];
    XCTAssertTrue([home waitForExistenceWithTimeout:30], @"The consumer root must present the Home tab");
    [home tap];
    XCTAssertTrue([app.buttons[@"home.search.open"] waitForExistenceWithTimeout:20]);
    return app;
}

- (void)attachScreen:(XCUIApplication *)app name:(NSString *)name {
    XCTAttachment *attachment = [XCTAttachment attachmentWithScreenshot:app.screenshot];
    attachment.name = name;
    attachment.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:attachment];
}

- (void)testHomeCommandsAndSearchDestination {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    for (NSString *identifier in @[@"home.search.destinations", @"pp.commandDeck.myAds",
                                    @"pp.commandDeck.create", @"pp.commandDeck.chats", @"pp.commandDeck.menu"]) {
        XCTAssertTrue(app.buttons[identifier].hittable, @"The command should be reachable: %@", identifier);
    }
    [self attachScreen:app name:@"Home and command deck"];
    [app.buttons[@"home.search.open"] tap];
    NSPredicate *fieldType = [NSPredicate predicateWithFormat:@"elementType IN %@",
                              @[@(XCUIElementTypeTextField), @(XCUIElementTypeSearchField)]];
    XCUIElement *input = [[app descendantsMatchingType:XCUIElementTypeAny] matchingPredicate:fieldType].firstMatch;
    XCTAssertTrue([input waitForExistenceWithTimeout:10], @"Home search should open its native input");
    XCTAssertTrue(input.hittable);
    [self attachScreen:app name:@"Search opened from Home"];
}

- (void)testSearchScopeRailAndImageSearchRemainReachable {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    [app.buttons[@"home.search.open"] tap];

    XCUIElement *query = app.textFields[@"pp.search.query"];
    XCUIElement *photo = app.buttons[@"pp.search.photo"];
    XCUIElement *allScope = app.buttons[@"pp.search.scope.3"];
    XCUIElement *accessoriesScope = app.buttons[@"pp.search.scope.2"];

    XCTAssertTrue([query waitForExistenceWithTimeout:15],
                  @"The search field must remain available.");
    XCTAssertTrue(photo.exists && photo.isHittable,
                  @"Image search must remain a direct, reachable action.");
    XCTAssertTrue(allScope.exists && allScope.isHittable,
                  @"The all-categories scope must remain reachable.");
    XCTAssertTrue(accessoriesScope.exists && accessoriesScope.isHittable,
                  @"The accessories scope must remain reachable.");
    XCTAssertTrue(allScope.isSelected,
                  @"The initial search scope must remain All.");

    [accessoriesScope tap];
    XCTAssertTrue(accessoriesScope.isSelected,
                  @"Selecting a category must update its selected accessibility state.");
    [self attachScreen:app name:@"APEX search scope capsule rail — Accessories selected"];
}

- (void)testHomeHeroQuickActionsUseTextLinksOrAccessibleRows {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElement *rail = [[app descendantsMatchingType:XCUIElementTypeAny]
        matchingIdentifier:@"home.livingCompanion.quickActionRail"].firstMatch;
    XCTAssertTrue([rail waitForExistenceWithTimeout:20], @"Quick actions must remain a single group.");

    XCUIElementQuery *elements = [app descendantsMatchingType:XCUIElementTypeAny];
    if ([elements matchingIdentifier:@"home.hero.unifiedDualContext"].firstMatch.exists) {
        for (NSString *identifier in @[@"home.hero.page.pet", @"home.hero.page.shop", @"home.hero.pageAction"]) {
            XCTAssertFalse([elements matchingIdentifier:identifier].firstMatch.exists,
                           @"Doha Walk must not render a second page selector or profile action (%@).", identifier);
        }
    }
    NSString *storesID = @"home.livingCompanion.explore.stores";
    NSString *careID = @"home.livingCompanion.explore.careDirectory";
    NSMutableArray<NSString *> *identifiers = [NSMutableArray arrayWithArray:@[
        @"home.livingCompanion.explore.services", careID
    ]];
    if ([elements matchingIdentifier:storesID].firstMatch.exists) {
        [identifiers insertObject:storesID atIndex:0];
    } else {
        // Stores can move into the primary action when a companion is selected.
        XCTAssertTrue([elements matchingIdentifier:@"home.hero.primaryAction"].firstMatch.isHittable);
    }
    XCTAssertFalse([elements matchingIdentifier:@"home.livingCompanion.explore.supplies"].firstMatch.exists);
    NSMutableArray<XCUIElement *> *buttons = [NSMutableArray array];
    for (NSString *identifier in identifiers) {
        // SwiftUI's explicit accessibilityElement(children: .ignore) exposes
        // these actions as accessible elements rather than guaranteed Button
        // query types across iOS releases.
        XCUIElement *button = [[app descendantsMatchingType:XCUIElementTypeAny]
            matchingIdentifier:identifier].firstMatch;
        XCTAssertTrue([button waitForExistenceWithTimeout:10],
                      @"Missing quick action: %@", identifier);
        XCTAssertTrue(button.isHittable, @"Every quick action must remain directly tappable.");
        [buttons addObject:button];
    }

    for (XCUIElement *button in buttons) {
        XCTAssertGreaterThanOrEqual(CGRectGetHeight(button.frame), 44.0);
        XCTAssertGreaterThanOrEqual(CGRectGetWidth(button.frame), 44.0);
        XCTAssertTrue(button.label.length > 0);
    }
    CGFloat width = CGRectGetWidth(rail.frame);
    CGRect services = buttons[buttons.count - 2].frame;
    CGRect care = buttons.lastObject.frame;
    XCTAssertFalse(CGRectIntersectsRect(services, care));
    XCTAssertEqualWithAccuracy(CGRectGetWidth(services), CGRectGetWidth(care), 1.0);

    if (CGRectGetWidth(services) >= width * 0.9) {
        // Larger type and very narrow windows use full-width rows in reading order.
        CGFloat previousBottom = CGRectGetMinY(rail.frame);
        for (XCUIElement *button in buttons) {
            XCTAssertEqualWithAccuracy(CGRectGetWidth(button.frame), width, 1.0);
            XCTAssertGreaterThanOrEqual(CGRectGetHeight(button.frame), 84.0);
            XCTAssertGreaterThanOrEqual(CGRectGetMinY(button.frame), previousBottom - 1.0);
            previousBottom = CGRectGetMaxY(button.frame);
        }
    } else {
        CGRect previous = CGRectNull;
        for (XCUIElement *button in buttons) {
            const CGRect frame = button.frame;
            XCTAssertEqualWithAccuracy(CGRectGetWidth(frame), width / buttons.count, 1.0);
            XCTAssertEqualWithAccuracy(CGRectGetMinY(frame), CGRectGetMinY(services), 1.0);
            XCTAssertGreaterThanOrEqual(CGRectGetHeight(frame), 48.0);
            if (!CGRectIsNull(previous)) {
                XCTAssertEqualWithAccuracy(fabs(CGRectGetMidX(frame) - CGRectGetMidX(previous)),
                                           CGRectGetWidth(frame), 1.0);
            }
            previous = frame;
        }
    }
    [self attachScreen:app name:@"Home quick actions"];
    [[elements matchingIdentifier:careID].firstMatch tap];
    XCTAssertTrue([[elements matchingIdentifier:@"petCare.sectionRail"].firstMatch waitForExistenceWithTimeout:15],
                  @"Care must open the directory, even when no pet profile exists.");
}

- (void)testExploreKeepsShopFoodVeterinaryAndPharmacy {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElementQuery *elements = [app descendantsMatchingType:XCUIElementTypeAny];
    XCUIElement *shop = [elements matchingIdentifier:@"home_launcher_provisions"].firstMatch;
    XCUIElement *food = [elements matchingIdentifier:@"home_launcher_food"].firstMatch;
    XCUIElement *vet = [elements matchingIdentifier:@"home_launcher_vet"].firstMatch;
    XCUIElement *pharmacy = [elements matchingIdentifier:@"home_launcher_pharmacy"].firstMatch;
    XCUIElement *scroll = app.scrollViews[@"home.verticalScroll"];
    XCTAssertTrue([scroll waitForExistenceWithTimeout:20]);
    for (NSInteger step = 0; step < 8 && !pharmacy.isHittable; step++) {
        [scroll swipeUpWithVelocity:XCUIGestureVelocitySlow];
    }
    for (XCUIElement *button in @[shop, food, vet, pharmacy]) {
        XCTAssertTrue([button waitForExistenceWithTimeout:5]);
        XCTAssertGreaterThan(button.label.length, 0U);
        XCTAssertGreaterThanOrEqual(CGRectGetHeight(button.frame), 44.0);
        XCTAssertGreaterThanOrEqual(CGRectGetWidth(button.frame), 44.0);
    }
    XCTAssertTrue([shop.label isEqualToString:@"Shop"] || [shop.label isEqualToString:@"تسوق"]);
    XCTAssertTrue(pharmacy.isHittable);
    XCTAssertLessThanOrEqual(CGRectGetMaxY(food.frame), CGRectGetMinY(vet.frame));
    XCTAssertLessThanOrEqual(CGRectGetMaxY(vet.frame), CGRectGetMinY(pharmacy.frame));
    if (CGRectGetMaxY(shop.frame) <= CGRectGetMinY(food.frame)) {
        // Full-width accessibility and narrow-window fallback.
        XCTAssertEqualWithAccuracy(CGRectGetWidth(shop.frame), CGRectGetWidth(food.frame), 1.0);
    } else {
        // Works with Shop at either logical leading edge, including RTL.
        XCTAssertEqualWithAccuracy(CGRectGetMinY(shop.frame), CGRectGetMinY(food.frame), 1.0);
        XCTAssertGreaterThanOrEqual(CGRectGetMaxY(shop.frame) + 1.0, CGRectGetMaxY(pharmacy.frame));
        for (XCUIElement *row in @[food, vet, pharmacy]) {
            XCTAssertFalse(CGRectIntersectsRect(shop.frame, row.frame));
            XCTAssertEqualWithAccuracy(CGRectGetMinX(row.frame), CGRectGetMinX(food.frame), 1.0);
            XCTAssertGreaterThanOrEqual(CGRectGetHeight(row.frame), 48.0);
        }
        CGFloat available = CGRectGetWidth(shop.frame) + CGRectGetWidth(food.frame) + 12.0;
        XCTAssertEqualWithAccuracy(CGRectGetWidth(shop.frame), available * 0.40, 1.0);
    }
    [self attachScreen:app name:@"Explore Pure Pets — Shop and care actions"];
}

- (void)testCompanionSwitcherUsesHalfHeightAndCompactRows {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElement *switchButton = app.buttons[@"home.hero.switchPet"];
    XCTAssertTrue([switchButton waitForExistenceWithTimeout:20],
                  @"The Home hero must expose the companion switcher.");
    [switchButton tap];

    XCUIElement *closeButton = app.buttons[@"home.hero.switchPet.close"];
    XCUIElement *manageButton = app.buttons[@"home.hero.switchPet.manageCompanions"];
    XCTAssertTrue([closeButton waitForExistenceWithTimeout:10],
                  @"The compact companion sheet must open.");
    XCTAssertTrue(manageButton.exists,
                  @"The manage-companions action must remain anchored in the sheet.");

    NSPredicate *petIdentifier = [NSPredicate predicateWithFormat:
        @"identifier BEGINSWITH %@", @"home.hero.switchPet.pet."];
    XCUIElement *firstPet = [app.buttons matchingPredicate:petIdentifier].firstMatch;
    XCTAssertTrue([firstPet waitForExistenceWithTimeout:15],
                  @"At least one companion row must be visible.");
    XCTAssertLessThanOrEqual(firstPet.frame.size.height, 84.0,
                             @"Companion rows must use the compact visual treatment.");

    [self attachScreen:app name:@"Compact half-height companion switcher"];
}

- (void)testNotificationsInboxBaseline {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElement *bell = app.buttons[@"home.notifications.open"];
    XCTAssertTrue([bell waitForExistenceWithTimeout:20], @"Home notification entry must be reachable");
    [bell tap];

    XCUIElement *notificationsTab = app.buttons[@"notificationsHub.tab.2"];
    XCTAssertTrue([notificationsTab waitForExistenceWithTimeout:20], @"Notifications tab must be reachable in the existing hub");
    [notificationsTab tap];

    XCUIElement *inbox = [[app descendantsMatchingType:XCUIElementTypeAny]
        matchingIdentifier:@"notificationsHub.inbox"].firstMatch;
    XCTAssertTrue([inbox waitForExistenceWithTimeout:20], @"The durable notification inbox must render");
    [self attachScreen:app name:@"Notifications inbox baseline — Arabic device locale"];
}

- (void)testForegroundNotificationBannerPresentationAndDismissal {
    XCUIApplication *app = [self launchHomeWithArguments:@[@"-pp-notification-banner-ui-test"]];
    XCUIElement *banner = app.buttons[@"pp.notification.foregroundBanner"];
    XCTAssertTrue([banner waitForExistenceWithTimeout:15], @"Foreground pushes must render the custom in-app banner.");
    XCTAssertTrue(banner.hittable, @"The notification banner must remain interactive above the current screen.");
    [self attachScreen:app name:@"Foreground custom notification banner"];

    XCUIElement *dismissButton = app.buttons[@"pp.notification.foregroundBanner.dismiss"];
    XCTAssertTrue([dismissButton waitForExistenceWithTimeout:3], @"The custom banner must expose a direct, accessible dismiss action.");
    [dismissButton tap];
    NSPredicate *dismissed = [NSPredicate predicateWithFormat:@"exists == false"];
    XCTNSPredicateExpectation *expectation = [[XCTNSPredicateExpectation alloc] initWithPredicate:dismissed object:banner];
    XCTAssertEqual([XCTWaiter waitForExpectations:@[expectation] timeout:4.0], XCTWaiterResultCompleted,
                   @"The explicit close control must dismiss the custom banner without dismissing the current screen.");
    XCUIElement *homeTab = app.buttons[@"pp.commandDeck.home"];
    XCTAssertTrue([homeTab waitForExistenceWithTimeout:5] && homeTab.hittable,
                  @"The underlying app navigation must remain interactive after dismissal.");
    [homeTab tap];
    XCTAssertTrue([app.buttons[@"home.search.open"] waitForExistenceWithTimeout:10],
                  @"The Home screen must remain reachable after dismissing the banner.");
}

- (void)testForegroundNotificationBannerTapRoutesToInbox {
    XCUIApplication *app = [self launchHomeWithArguments:@[@"-pp-notification-banner-ui-test"]];
    XCUIElement *openButton = app.buttons[@"pp.notification.foregroundBanner"];
    XCTAssertTrue([openButton waitForExistenceWithTimeout:15], @"The foreground notification must expose an accessible open action.");
    [openButton tap];

    XCUIElement *inbox = [[app descendantsMatchingType:XCUIElementTypeAny]
        matchingIdentifier:@"notificationsHub.inbox"].firstMatch;
    XCTAssertTrue([inbox waitForExistenceWithTimeout:20], @"Tapping the custom banner must use the existing notification inbox route.");
    [self attachScreen:app name:@"Custom notification tap routed to inbox"];
}

- (void)testForegroundNotificationBannerAnimationPerformance {
    XCUIApplication *app = [[XCUIApplication alloc] init];
    app.launchArguments = @[@"-pp-notification-banner-ui-test"];
    XCTMeasureOptions *options = [[XCTMeasureOptions alloc] init];
    options.iterationCount = 2;
    id<XCTMetric> entranceMetric = [[XCTOSSignpostMetric alloc]
        initWithSubsystem:@"com.purepets.notifications"
                 category:@"InAppBanner"
                     name:@"NotificationBannerEntrance"];
    id<XCTMetric> dismissalMetric = [[XCTOSSignpostMetric alloc]
        initWithSubsystem:@"com.purepets.notifications"
                 category:@"InAppBanner"
                     name:@"NotificationBannerDismissal"];
    [self measureWithMetrics:@[entranceMetric, dismissalMetric]
                     options:options block:^{
        if (app.state == XCUIApplicationStateRunningForeground) [app terminate];
        [app launch];
        XCUIElement *home = app.buttons[@"pp.commandDeck.home"];
        XCTAssertTrue([home waitForExistenceWithTimeout:30]);
        [home tap];
        XCTAssertTrue([app.buttons[@"home.search.open"] waitForExistenceWithTimeout:20]);
        XCUIElement *banner = app.buttons[@"pp.notification.foregroundBanner"];
        XCTAssertTrue([banner waitForExistenceWithTimeout:15]);
        [app.buttons[@"pp.notification.foregroundBanner.dismiss"] tap];
        [app terminate];
    }];
}

- (void)testAccessibilitySizeKeepsSearchAndNavigationReachable {
    XCUIApplication *app = [self launchHomeWithArguments:@[@"-UIPreferredContentSizeCategoryName",
                                                           UIContentSizeCategoryAccessibilityExtraExtraExtraLarge]];
    XCUIElement *search = app.buttons[@"home.search.open"];
    XCUIElement *home = app.buttons[@"pp.commandDeck.home"];
    XCTAssertTrue(search.hittable && home.hittable);
    XCTAssertGreaterThanOrEqual(CGRectGetMinY(home.frame), CGRectGetMaxY(search.frame));
    [self attachScreen:app name:@"Home at accessibility type size"];
}

// Physical-device Home frame-pacing benchmark. Record comparable warm-cache
// runs using the same account, data, device, orientation and build configuration.
- (void)testHomeVerticalScrollPerformance {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElement *scroll = app.scrollViews[@"home.verticalScroll"];
    CGFloat largestHeight = 0;
    if (!scroll.exists) { scroll = nil;
    for (XCUIElement *candidate in app.scrollViews.allElementsBoundByIndex) {
        CGRect frame = candidate.frame;
        if (candidate.exists && CGRectGetHeight(frame) > largestHeight &&
            CGRectGetHeight(frame) >= CGRectGetHeight(app.frame) * 0.35) {
            scroll = candidate;
            largestHeight = CGRectGetHeight(frame);
        }
    }
    }
    XCTAssertNotNil(scroll, @"The vertical Home feed must be accessible");
    if (!scroll) { return; }

    // Warm the feed once before measuring steady-state scrolling.
    [scroll swipeUp];
    [scroll swipeDown];
    XCTMeasureOptions *options = [[XCTMeasureOptions alloc] init];
    options.iterationCount = 3;
    [self measureWithMetrics:@[XCTOSSignpostMetric.scrollingAndDecelerationMetric]
                     options:options block:^{
        for (NSInteger pass = 0; pass < 3; pass++) {
            [scroll swipeUp];
        }
        for (NSInteger pass = 0; pass < 3; pass++) {
            [scroll swipeDown];
        }
    }];
    XCTAssertTrue([app.buttons[@"home.search.open"] exists], @"Home chrome must remain reachable");
    [self attachScreen:app name:@"Home after repeated vertical scrolling"];
}

- (void)testHomeFastVerticalScrollPerformance {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElement *scroll = app.scrollViews[@"home.verticalScroll"];
    XCTAssertTrue([scroll waitForExistenceWithTimeout:20], @"Measure the actual vertical Home feed, not a horizontal shelf.");
    if (!scroll.exists) return;

    // Warm once before the measured flings. Fast swipes exercise deceleration,
    // reverse direction and lazy row creation on the same real device.
    [scroll swipeUpWithVelocity:XCUIGestureVelocityFast];
    [scroll swipeDownWithVelocity:XCUIGestureVelocityFast];
    XCTMeasureOptions *options = [[XCTMeasureOptions alloc] init];
    options.iterationCount = 3;
    [self measureWithMetrics:@[XCTOSSignpostMetric.scrollingAndDecelerationMetric]
                     options:options block:^{
        for (NSInteger pass = 0; pass < 4; pass++) {
            [scroll swipeUpWithVelocity:XCUIGestureVelocityFast];
        }
        for (NSInteger pass = 0; pass < 4; pass++) {
            [scroll swipeDownWithVelocity:XCUIGestureVelocityFast];
        }
    }];
    XCTAssertTrue(app.buttons[@"home.search.open"].exists);
    [self attachScreen:app name:@"Home after fast vertical flings"];
}

// Only interact with the actual shopping destination and a populated list.
// Empty responses, missing Home actions and horizontal rails cannot count as
// successful scroll samples.
- (void)testHomeMarketplaceScrollAndReturnPerformance {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElementQuery *all = [app descendantsMatchingType:XCUIElementTypeAny];
    XCUIElement *home = app.scrollViews[@"home.verticalScroll"];
    XCTAssertTrue([home waitForExistenceWithTimeout:20]);
    XCUIElement *shop = [all matchingIdentifier:@"home_launcher_provisions"].firstMatch;
    for (NSInteger n = 0; n < 10 && !shop.isHittable; ++n) {
        [home swipeUpWithVelocity:XCUIGestureVelocitySlow];
    }
    XCTAssertTrue(shop.isHittable, @"The shop destination must be visible");
    CGFloat entryY = CGRectGetMidY(shop.frame);
    [shop tap];
    NSPredicate *item = [NSPredicate predicateWithFormat:@"identifier BEGINSWITH %@", @"pp.marketplace.item."];
    XCUIElement *list = [app.scrollViews containingPredicate:item].firstMatch;
    XCTAssertTrue([list waitForExistenceWithTimeout:25], @"The Marketplace must contain real items");
    XCTAssertGreaterThan(CGRectGetHeight(list.frame), CGRectGetHeight(app.frame) * 0.35);
    XCUIElement *anchor = [[list descendantsMatchingType:XCUIElementTypeAny] matchingPredicate:item].firstMatch;
    XCTAssertTrue(anchor.exists);
    NSString *identifier = anchor.identifier;
    CGFloat initialY = CGRectGetMidY(anchor.frame);
    [list swipeUp];
    XCUIElement *previous = [all matchingIdentifier:identifier].firstMatch;
    XCTAssertTrue(!previous.exists || CGRectGetMidY(previous.frame) < initialY - 1.0,
                  @"The warm-up must move the list");
    [list swipeDown];

    XCTMeasureOptions *options = [[XCTMeasureOptions alloc] init];
    options.iterationCount = 3;
    [self measureWithMetrics:@[XCTOSSignpostMetric.scrollingAndDecelerationMetric]
                     options:options block:^{
        [list swipeUpWithVelocity:XCUIGestureVelocityFast];
        [list swipeUpWithVelocity:XCUIGestureVelocityFast];
        [list swipeDownWithVelocity:XCUIGestureVelocityFast];
        [list swipeDownWithVelocity:XCUIGestureVelocityFast];
    }];
    XCTAssertTrue([previous waitForExistenceWithTimeout:10], @"First item should return after reversal");
    XCUIElement *back = [all matchingIdentifier:@"pp.marketplace.back"].firstMatch;
    if (!back.isHittable) back = [all matchingIdentifier:@"pp.marketplace.back.compact"].firstMatch;
    XCTAssertTrue(back.isHittable);
    [back tap];
    XCTAssertTrue([home waitForExistenceWithTimeout:15]);
    XCTAssertTrue(shop.isHittable);
    XCTAssertEqualWithAccuracy(CGRectGetMidY(shop.frame), entryY, 2.0, @"Returning should preserve the Home position");
}

- (void)testLaunchPerformance {
    if (@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *)) {
        // This measures how long it takes to launch your application.
        [self measureWithMetrics:@[[[XCTApplicationLaunchMetric alloc] init]] block:^{
            [[[XCUIApplication alloc] init] launch];
        }];
    }
}


- (void)testPetCareNavigationAndCategoryTabsStayPinnedWhileResultsScroll {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElementQuery *elements = [app descendantsMatchingType:XCUIElementTypeAny];
    XCUIElement *careCard = [elements matchingIdentifier:@"home.livingCompanion.explore.careDirectory"].firstMatch;
    if (![careCard waitForExistenceWithTimeout:5]) careCard = app.buttons[@"home.petCare"];
    for (NSUInteger attempt = 0; attempt < 6 && (!careCard.exists || !careCard.isHittable); attempt++) {
        [app swipeUp];
    }
    XCTAssertTrue([careCard waitForExistenceWithTimeout:15], @"The Home Pet Care entry must remain reachable.");
    XCTAssertTrue(careCard.hittable, @"The Pet Care entry must be reachable before opening the directory.");
    [careCard tap];

    XCUIElement *pinnedHeader = [elements matchingIdentifier:@"petCare.pinnedHeader"].firstMatch;
    XCUIElement *navigationRow = [elements matchingIdentifier:@"petCare.navigationRow"].firstMatch;
    XCUIElement *sectionRail = [elements matchingIdentifier:@"petCare.sectionRail"].firstMatch;
    XCUIElement *results = app.collectionViews[@"petCare.results"];
    XCTAssertTrue([pinnedHeader waitForExistenceWithTimeout:20], @"The safe-area-backed header must be a persistent sibling of the scrolling results.");
    XCTAssertTrue(navigationRow.exists, @"The cart/title/back navigation row must remain in the pinned header.");
    XCTAssertTrue(sectionRail.exists, @"Medicines, Doctors and Medical Centers must remain in the pinned header.");
    XCTAssertTrue([results waitForExistenceWithTimeout:20], @"The results collection must remain independently scrollable.");

    XCUIElement *firstResult = results.cells.firstMatch;
    XCTAssertTrue([firstResult waitForExistenceWithTimeout:20], @"Pet Care results must render below the pinned header.");
    NSArray<NSString *> *controls = @[@"petCare.search", @"petCare.petKind", @"petCare.filters"];
    NSMutableDictionary<NSString *, NSValue *> *positions = [NSMutableDictionary dictionary];
    for (NSString *identifier in controls) {
        XCUIElement *control = [elements matchingIdentifier:identifier].firstMatch;
        XCTAssertTrue(control.hittable, @"%@ must be accessible before the swipe.", identifier);
        positions[identifier] = [NSValue valueWithCGRect:control.frame];
    }
    CGRect navigationBefore = navigationRow.frame;
    CGRect sectionBefore = sectionRail.frame;
    CGRect headerBefore = pinnedHeader.frame;
    XCTAssertEqualWithAccuracy(CGRectGetMinY(headerBefore), 0.0, 1.0,
                               @"The deck surface must extend behind the status-bar safe area.");
    XCTAssertGreaterThanOrEqual(CGRectGetMinY(navigationBefore), CGRectGetMaxY(app.statusBars.firstMatch.frame) - 1.0,
                                @"Navigation content must begin below the status bar safe area.");
    XCTAssertGreaterThanOrEqual(CGRectGetMinY(results.frame), CGRectGetMaxY(headerBefore) - 1.0,
                                @"Scrollable content must begin below the pinned navigation and category tabs.");

    CGFloat firstResultY = CGRectGetMinY(firstResult.frame);
    [results swipeUpWithVelocity:XCUIGestureVelocitySlow];
    XCTAssertLessThan(CGRectGetMinY(firstResult.frame), firstResultY - 20.0,
                      @"Cards must move independently of the search and filter rows.");
    XCTAssertEqualWithAccuracy(CGRectGetMinY(navigationRow.frame), CGRectGetMinY(navigationBefore), 1.0,
                               @"The navigation row must not move with the collection view.");
    XCTAssertEqualWithAccuracy(CGRectGetMinY(sectionRail.frame), CGRectGetMinY(sectionBefore), 1.0,
                               @"All three care categories must remain fixed while results scroll.");
    for (NSString *identifier in controls) {
        XCUIElement *control = [elements matchingIdentifier:identifier].firstMatch;
        XCTAssertTrue(control.hittable, @"%@ must remain interactive after scrolling.", identifier);
        XCTAssertEqualWithAccuracy(CGRectGetMinY(control.frame), CGRectGetMinY(positions[identifier].CGRectValue),
                                   1.0, @"%@ must stay pinned while cards move.", identifier);
    }
    [self attachScreen:app name:@"Pet Care — fixed navigation, tabs, search and filters"];
}

- (void)testSavedForLaterHeaderExpandsAndDisplaysSavedProducts {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElement *cartButton = app.buttons[@"pp.root.floatingCart"];
    if (![cartButton waitForExistenceWithTimeout:8]) {
        NSPredicate *cartLabel = [NSPredicate predicateWithFormat:@"label CONTAINS[c] %@ OR label CONTAINS[c] %@", @"Cart", @"السلة"];
        cartButton = [app.tabBars.buttons matchingPredicate:cartLabel].firstMatch;
    }
    XCTAssertTrue([cartButton waitForExistenceWithTimeout:15], @"The Cart entry must be reachable from Home.");
    [cartButton tap];

    XCUIElementQuery *savedHeaderQuery = [[app descendantsMatchingType:XCUIElementTypeAny]
                                           matchingIdentifier:@"cart.savedForLater.header"];
    XCUIElement *savedHeader = savedHeaderQuery.firstMatch;
    for (NSUInteger attempt = 0; attempt < 5 && (!savedHeader.exists || !savedHeader.isHittable); attempt++) {
        [app swipeUp];
    }
    if (![savedHeader waitForExistenceWithTimeout:15]) {
        XCTSkip(@"The active test account has no Saved for Later products to expand.");
    }
    XCTAssertTrue(savedHeader.hittable, @"The Saved for Later section header must be tappable.");
    [savedHeader tap];

    XCUIElement *savedGrid = app.collectionViews[@"cart.savedForLater.grid"];
    XCTAssertTrue([savedGrid waitForExistenceWithTimeout:20],
                  @"Tapping Saved for Later must reveal its products grid without crashing.");
    for (NSUInteger attempt = 0; attempt < 5 && !savedGrid.isHittable; attempt++) {
        [app swipeUp];
    }
    XCTAssertTrue(savedGrid.hittable, @"The expanded Saved for Later products grid must be visible.");
    XCTAssertGreaterThan(savedGrid.cells.count, 0,
                         @"The expanded grid must contain the account's saved products.");
    [self attachScreen:app name:@"Cart — Saved for Later expanded products grid"];
}

- (void)testAddNewPetAdEditorOpensWithoutCrashing {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElement *createAction = app.buttons[@"pp.commandDeck.create"];
    XCTAssertTrue([createAction waitForExistenceWithTimeout:15], @"The Create action must be available on the command deck.");
    XCTAssertTrue(createAction.hittable, @"The Create action must be tappable.");
    [createAction tap];

    XCUIElement *addMenu = app.tables.firstMatch;
    XCTAssertTrue([addMenu waitForExistenceWithTimeout:15], @"The add menu must appear after tapping Create.");
    XCUIElement *newAdOption = addMenu.cells.firstMatch;
    XCTAssertTrue([newAdOption waitForExistenceWithTimeout:15], @"The first add-menu action (new pet ad) must appear.");
    XCTAssertTrue(newAdOption.hittable, @"The new pet-ad action must be tappable.");
    [newAdOption tap];

    XCUIElement *publishButton = app.buttons[@"addNewAd.publishButton"];
    XCTAssertTrue([publishButton waitForExistenceWithTimeout:20], @"The Add New Pet Ad editor must open and expose its publish action without crashing.");
    XCTAssertTrue(publishButton.hittable, @"The publish action must be reachable after the editor opens.");
    [self attachScreen:app name:@"Add New Pet Ad editor — launch regression"];
}


- (void)testAddNewPetAdEditorKeepsProgressPinnedAndUsesSingleCategoryPicker {
    XCUIApplication *app = [self launchHomeWithArguments:@[]];
    XCUIElement *createAction = app.buttons[@"pp.commandDeck.create"];
    XCTAssertTrue([createAction waitForExistenceWithTimeout:15]);
    [createAction tap];

    XCUIElement *addMenu = app.tables.firstMatch;
    XCTAssertTrue([addMenu waitForExistenceWithTimeout:15]);
    XCUIElement *newAdOption = addMenu.cells.firstMatch;
    XCTAssertTrue([newAdOption waitForExistenceWithTimeout:15]);
    [newAdOption tap];

    XCUIElementQuery *elements = [app descendantsMatchingType:XCUIElementTypeAny];
    XCUIElement *progress = [elements matchingIdentifier:@"addNewAd.completenessProgress"].firstMatch;
    XCUIElement *scroll = app.scrollViews[@"addNewAd.formScroll"];
    XCTAssertTrue([progress waitForExistenceWithTimeout:20],
                  @"The completeness progress must be visible in the fixed header.");
    XCTAssertTrue([scroll waitForExistenceWithTimeout:20],
                  @"The ad form must expose its independently scrollable content.");

    XCUIElement *breedTitle = app.staticTexts[@"السلالة"];
    if (!breedTitle.exists) breedTitle = app.staticTexts[@"Breed"];
    XCTAssertTrue(breedTitle.exists,
                  @"The breed selector must remain visible after removing the duplicate category row.");
    XCTAssertFalse(app.staticTexts[@"الفئة"].exists,
                   @"The redundant main-category form row must not be displayed.");
    XCTAssertFalse(app.staticTexts[@"Species"].exists,
                   @"The redundant main-category form row must not be displayed in English either.");

    NSPredicate *speciesChipPredicate = [NSPredicate predicateWithFormat:
        @"identifier BEGINSWITH %@", @"addNewAd.speciesChip."];
    XCUIElement *firstSpeciesChip = [app.buttons matchingPredicate:speciesChipPredicate].firstMatch;
    XCTAssertTrue([firstSpeciesChip waitForExistenceWithTimeout:20],
                  @"The horizontal species chips must remain the single visible main-category picker.");

    CGRect progressBefore = progress.frame;
    for (NSUInteger attempt = 0; attempt < 4 && !firstSpeciesChip.hittable; attempt++) {
        [scroll swipeUp];
        XCTAssertEqualWithAccuracy(CGRectGetMinY(progress.frame), CGRectGetMinY(progressBefore), 1.0,
                                   @"The completeness progress must remain pinned while revealing the category section.");
    }
    XCTAssertTrue(firstSpeciesChip.hittable,
                  @"The category chips must remain reachable inside the scrolling form.");

    CGRect chipBefore = firstSpeciesChip.frame;
    [scroll swipeUp];
    XCTAssertLessThan(CGRectGetMinY(firstSpeciesChip.frame), CGRectGetMinY(chipBefore) - 10.0,
                      @"The form content must move when the user scrolls.");
    XCTAssertEqualWithAccuracy(CGRectGetMinY(progress.frame), CGRectGetMinY(progressBefore), 1.0,
                               @"The completeness progress must remain pinned while the form scrolls.");
    [scroll swipeDown];
    XCTAssertEqualWithAccuracy(CGRectGetMinY(progress.frame), CGRectGetMinY(progressBefore), 1.0,
                               @"The progress indicator must remain fixed when returning to the top.");
    [self attachScreen:app name:@"Add New Pet Ad — single species picker and pinned completeness header"];
}

@end
