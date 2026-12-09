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

- (void)testLaunchPerformance {
    if (@available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *)) {
        // This measures how long it takes to launch your application.
        [self measureWithMetrics:@[[[XCTApplicationLaunchMetric alloc] init]] block:^{
            [[[XCUIApplication alloc] init] launch];
        }];
    }
}

@end
