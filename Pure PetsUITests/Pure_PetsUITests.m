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

- (void)testAccessibilitySizeKeepsSearchAndNavigationReachable {
    XCUIApplication *app = [self launchHomeWithArguments:@[@"-UIPreferredContentSizeCategoryName",
                                                           UIContentSizeCategoryAccessibilityExtraExtraExtraLarge]];
    XCUIElement *search = app.buttons[@"home.search.open"];
    XCUIElement *home = app.buttons[@"pp.commandDeck.home"];
    XCTAssertTrue(search.hittable && home.hittable);
    XCTAssertGreaterThanOrEqual(CGRectGetMinY(home.frame), CGRectGetMaxY(search.frame));
    [self attachScreen:app name:@"Home at accessibility type size"];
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
