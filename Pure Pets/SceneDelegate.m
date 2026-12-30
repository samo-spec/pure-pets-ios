#import "SceneDelegate.h"
#import "AppDelegate.h"
#import "PPUserSigningController.h"
#import "SplashViewController.h"
#import "PPRootTabBarController.h"
#import "PPCheckoutCoordinator.h"
#import "DeepLinkRouter.h"
#import "PPOverlayCoordinator.h"
@import FirebaseAuth;
@import FirebaseFunctions;
@import GoogleSignIn;
#import "ChNotificationRouter.h"
#import "PPOrder.h"
#import "PPOrderDetailsRouter.h"
#import "PPInAppChatNotificationPresenter.h"
#import <Pure_Pets-Swift.h>


@interface SceneDelegate ()
@property (nonatomic, strong) ChManager *cm;
@property (nonatomic, assign) BOOL didShowMainVC;
@property (nonatomic, strong) id authListenerHandle;
@property (nonatomic, strong) NSDictionary *pendingChatNotification;
@property (nonatomic, strong) NSMutableOrderedSet<NSString *> *handledNotificationIDs;
@property (nonatomic, assign) NSUInteger orderTapGeneration;
@property (nonatomic, copy) NSString *activeUserScopedListenersUID;
@property (nonatomic, copy) NSString *pendingUserScopedListenersUID;
@property (nonatomic, assign) BOOL didPresentNotificationBannerUITest;
@property (nonatomic, assign) BOOL didPresentPublicProfileConceptPreview;

@end

static NSString *PPSceneTrimmedString(id value)
{
    if (![value isKindOfClass:NSString.class]) return @"";
    return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *PPSceneScalarString(id value)
{
    NSString *stringValue = PPSceneTrimmedString(value);
    if (stringValue.length > 0) return stringValue;

    if ([value isKindOfClass:NSNumber.class]) {
        NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        formatter.minimumFractionDigits = 0;
        formatter.maximumFractionDigits = 2;
        return [formatter stringFromNumber:(NSNumber *)value] ?: [(NSNumber *)value stringValue];
    }

    return @"";
}

static NSDictionary *PPSceneSafeDictionary(id value)
{
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

static NSString *PPSceneFirstScalarForKeys(NSDictionary *source, NSArray<NSString *> *keys)
{
    NSDictionary *safeSource = PPSceneSafeDictionary(source);
    for (NSString *key in keys) {
        NSString *value = PPSceneScalarString(safeSource[key]);
        if (value.length > 0) return value;
    }
    return @"";
}

static NSString *PPSceneOrderIDFromPayload(NSDictionary *payload)
{
    NSDictionary *safePayload = PPSceneSafeDictionary(payload);
    NSDictionary *meta = PPSceneSafeDictionary(safePayload[@"meta"]);
    NSArray<NSString *> *keys = @[@"orderId", @"orderID", @"parentOrderId", @"parentOrderID"];
    NSString *orderID = PPSceneFirstScalarForKeys(safePayload, keys);
    if (orderID.length == 0) {
        orderID = PPSceneFirstScalarForKeys(meta, keys);
    }
    if (!orderID.length) orderID = PPSceneFirstScalarForKeys(PPSceneSafeDictionary(safePayload[@"data"]), keys);
    return orderID;
}

static NSString *PPSceneNotificationIDFromPayload(NSDictionary *payload)
{
    NSDictionary *safePayload = PPSceneSafeDictionary(payload);
    NSDictionary *meta = PPSceneSafeDictionary(safePayload[@"meta"]);
    NSArray *keys = @[@"notificationId", @"notificationID"];
    NSString *notificationID = PPSceneFirstScalarForKeys(safePayload, keys);
    if (!notificationID.length) notificationID = PPSceneFirstScalarForKeys(meta, keys);
    if (!notificationID.length) notificationID = PPSceneFirstScalarForKeys(PPSceneSafeDictionary(safePayload[@"data"]), keys);
    return notificationID;
}

@implementation SceneDelegate

- (BOOL)pp_consumeNotificationIdentityForPayload:(NSDictionary *)payload
{
    NSString *notificationID = PPSceneNotificationIDFromPayload(payload);
    if (notificationID.length == 0) return YES;
    if (!self.handledNotificationIDs) {
        self.handledNotificationIDs = [NSMutableOrderedSet orderedSet];
    }
    if ([self.handledNotificationIDs containsObject:notificationID]) {
        return NO;
    }
    [self.handledNotificationIDs addObject:notificationID];
    while (self.handledNotificationIDs.count > 128) {
        [self.handledNotificationIDs removeObjectAtIndex:0];
    }
    return YES;
}

- (void)pp_applyCurrentLanguageSemanticToWindow:(nullable UIWindow *)window
{
    UISemanticContentAttribute semantic = [Language semanticAttributeForCurrentLanguage];
    [UIView appearance].semanticContentAttribute = semantic;
    [UINavigationBar appearance].semanticContentAttribute = semantic;
    [UITabBar appearance].semanticContentAttribute = semantic;
    [UITableView appearance].semanticContentAttribute = semantic;
    [UICollectionView appearance].semanticContentAttribute = semantic;

    if (!window) {
        return;
    }

    window.semanticContentAttribute = semantic;
    window.rootViewController.view.semanticContentAttribute = semantic;
    [window setNeedsLayout];
    [window layoutIfNeeded];
}

- (NSInteger)pp_preservedSelectedTabIndexFromRootViewController:(nullable UIViewController *)rootViewController
{
    UIViewController *candidate = rootViewController;
    if ([candidate isKindOfClass:UINavigationController.class]) {
        candidate = ((UINavigationController *)candidate).viewControllers.firstObject;
    }

    if ([candidate isKindOfClass:PPRootTabBarController.class]) {
        return ((PPRootTabBarController *)candidate).selectedIndex;
    }

    return NSNotFound;
}

- (UIViewController *)pp_buildRootViewControllerForLanguageReloadFrom:(nullable UIViewController *)currentRootViewController
{
    UISemanticContentAttribute semantic = [Language semanticAttributeForCurrentLanguage];
    PPRootTabBarController *rootViewController = [[PPRootTabBarController alloc] init];
    rootViewController.view.semanticContentAttribute = semantic;
    rootViewController.tabBar.semanticContentAttribute = semantic;
    [rootViewController view];
    NSInteger selectedIndex = [self pp_preservedSelectedTabIndexFromRootViewController:currentRootViewController];
    if (selectedIndex != NSNotFound &&
        selectedIndex >= 0 &&
        selectedIndex < (NSInteger)rootViewController.viewControllers.count) {
        rootViewController.selectedIndex = selectedIndex;
    }

    rootViewController.view.semanticContentAttribute = semantic;
    rootViewController.tabBar.semanticContentAttribute = semantic;
    [rootViewController pp_refreshBottomTabBarForLanguageChange];
    return rootViewController;
}

- (void)pp_startUserScopedListenersIfPossible
{
    FIRUser *authUser = [FIRAuth auth].currentUser;
    NSString *uid = authUser.uid ?: @"";
    if (uid.length == 0) {
        NSLog(@"[SceneDelegate] No auth user; stopping user-scoped listeners.");
        [[AppDataListenerManager shared] stopAllListeners];
        [[ChManager sharedManager] stopListening];
        [[ChManager sharedManager] stopAllThreadMessageListeners];
        self.activeUserScopedListenersUID = nil;
        self.pendingUserScopedListenersUID = nil;
        return;
    }

    if ([self.activeUserScopedListenersUID isEqualToString:uid]) {
        return;
    }
    if ([self.pendingUserScopedListenersUID isEqualToString:uid]) {
        NSLog(@"[SceneDelegate] User-scoped listeners already pending for user: %@", uid);
        return;
    }
    self.pendingUserScopedListenersUID = uid;

    __weak typeof(self) weakSelf = self;
    [UserManager.sharedManager validateCurrentAuthSessionWithCompletion:^(NSError * _Nullable validationError) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        NSString *latestUID = [FIRAuth auth].currentUser.uid ?: @"";
        if (![latestUID isEqualToString:uid]) {
            if ([self.pendingUserScopedListenersUID isEqualToString:uid]) {
                self.pendingUserScopedListenersUID = nil;
            }
            return;
        }

        if (validationError) {
            NSLog(@"[SceneDelegate] Auth session invalid. Stopping listeners: %@",
                  validationError.localizedDescription ?: @"unknown");
            [[AppDataListenerManager shared] stopAllListeners];
            [[ChManager sharedManager] stopListening];
            [[ChManager sharedManager] stopAllThreadMessageListeners];
            self.activeUserScopedListenersUID = nil;
            self.pendingUserScopedListenersUID = nil;
            return;
        }

        NSString *cachedUID = UserManager.sharedManager.currentUser.ID ?: @"";
        if (cachedUID.length > 0 && ![cachedUID isEqualToString:uid]) {
            NSLog(@"[SceneDelegate] UID mismatch during launch (auth=%@ cached=%@). Restoring session.", uid, cachedUID);
            [UserManager.sharedManager restoreSessionOnLaunchWithCompletion:^(NSError * _Nullable error) {
                if (error) {
                    NSLog(@"[SceneDelegate] Session restore error: %@", error.localizedDescription);
                    if ([self.pendingUserScopedListenersUID isEqualToString:uid]) {
                        self.pendingUserScopedListenersUID = nil;
                    }
                    return;
                }
                if ([self.pendingUserScopedListenersUID isEqualToString:uid]) {
                    self.pendingUserScopedListenersUID = nil;
                }
                [self pp_startUserScopedListenersIfPossible];
            }];
            return;
        }

        [[AppDataListenerManager shared] stopAllListeners];
        [[ChManager sharedManager] stopListening];
        [[ChManager sharedManager] stopAllThreadMessageListeners];

        [self startChatRealtimeListenersIfPossible];
        NSLog(@"👤 Starting app data listeners for user: %@", uid);
        [[AppDataListenerManager shared] startListenersForUser:uid];
        self.activeUserScopedListenersUID = uid;
        self.pendingUserScopedListenersUID = nil;
    }];
}

- (void)startChatRealtimeListenersIfPossible
{
    FIRUser *authUser = [FIRAuth auth].currentUser;
    NSString *resolvedUID = authUser.uid ?: @"";
    if (!resolvedUID.length) return;

    [[ChManager sharedManager] startGlobalUnreadListenerForUser:resolvedUID];
    [[ChManager sharedManager] startGlobalIncomingMessageListenerForUser:resolvedUID];
    [[ChManager sharedManager] syncPendingDeliveriesForUser:nil completion:^{
        
    }];
}


- (void)applySavedInterfaceStyleToWindow:(UIWindow *)window {
    [[PPThemeManager sharedManager] applySavedInterfaceStyleToWindow:window];

    NSLog(@"[AppDelegate] [Language languageVal] %ld",[Language languageVal]);
    if([Language languageVal] != 0 && [Language languageVal] != 1)
        [Language setLanguage:LanguageCode[1]];

    [self pp_applyCurrentLanguageSemanticToWindow:window];

}

- (void)scene:(UIScene *)scene
willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)connectionOptions
{
    UNNotificationResponse *response =
            connectionOptions.notificationResponse;

        if (response) {
            NSDictionary *payload = response.notification.request.content.userInfo;
            if ([AppDelegate pp_isNotificationPayloadRoutable:payload] &&
                [self pp_consumeNotificationIdentityForPayload:payload]) {
                self.pendingChatNotification = payload;
            }
        }

    [self setNavigationBarAppearance];
   

    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *windowScene = (UIWindowScene *)scene;
    self.window = [[PPNovaMotionWindow alloc] initWithWindowScene:windowScene];
    UIColor *launchBackgroundColor = [UIColor colorNamed:@"AppForegroundColor"] ?:
        AppForgroundColr ?: UIColor.systemBackgroundColor;
    self.window.backgroundColor = launchBackgroundColor;
    [self applySavedInterfaceStyleToWindow:self.window];
    SplashViewController *splash = [SplashViewController new];
    splash.view.backgroundColor = launchBackgroundColor;
    splash.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.window.rootViewController = splash;
    [self pp_applyCurrentLanguageSemanticToWindow:self.window];
    [self.window makeKeyAndVisible];
    
    __weak typeof(self) weakSelf = self;
    self.authListenerHandle = [[FIRAuth auth] addAuthStateDidChangeListener:^(FIRAuth * _Nonnull auth, FIRUser * _Nullable user) {
        [weakSelf pp_startUserScopedListenersIfPossible];
    }];
    /*
     // ✅ Start chat if logged in
     FIRUser *authUser = [FIRAuth auth].currentUser;
     if (authUser) {
         self.cm = ChManager.sharedManager;
         [self.cm observeChatThreadsForUserID:authUser.uid completion:^(NSArray<ChatThreadModel *> *threads, NSError *error) {
             if (!error) [self.cm startListeningForThreadMessages:threads];
             
             NSString *uid = UserManager.sharedManager.currentUser.ID;

             [[AppDataListenerManager shared] startListenersForUser:uid];
         }];
     }
     
    
     
     */
    
}

- (void)tryHandlePendingChatNotification {

    if (!self.pendingChatNotification) return;
    if (!self.window.rootViewController ||
        [self.window.rootViewController isKindOfClass:SplashViewController.class]) return;

    NSDictionary *pendingNotification = self.pendingChatNotification;
    self.pendingChatNotification = nil;
    [self pp_handleNotificationTap:pendingNotification];
}

- (void)handleRemoteNotificationUserInfo:(NSDictionary *)userInfo {
    NSDictionary *safeUserInfo = PPSceneSafeDictionary(userInfo);
    if (![AppDelegate pp_isNotificationPayloadRoutable:safeUserInfo]) return;
    if (![self pp_consumeNotificationIdentityForPayload:safeUserInfo]) return;
    if (!self.window.rootViewController ||
        [self.window.rootViewController isKindOfClass:SplashViewController.class] ||
        self.window.windowScene.activationState == UISceneActivationStateUnattached) {
        self.pendingChatNotification = safeUserInfo;
        NSLog(@"PPLAB Scene notification tap deferred | rootReady=%@ splashActive=%@",
              self.window.rootViewController ? @"yes" : @"no",
              [self.window.rootViewController isKindOfClass:SplashViewController.class] ? @"yes" : @"no");
        return;
    }
    [self pp_handleNotificationTap:safeUserInfo];
}

- (void)notificationRoutingRootDidBecomeReady {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self notificationRoutingRootDidBecomeReady];
        });
        return;
    }
    NSLog(@"PPLAB Scene notification routing root ready | hasPending=%@",
          self.pendingChatNotification ? @"yes" : @"no");
    [self tryHandlePendingChatNotification];
}
 


- (void)pp_acknowledgeNotificationID:(NSString *)notificationID {
    if (notificationID.length > 0 && [FIRAuth auth].currentUser.uid.length > 0) {
        FIRFunctions *functions = [FIRFunctions functionsForRegion:@"us-central1"];
        FIRHTTPSCallable *readAck = [functions HTTPSCallableWithName:@"userNotificationInboxReadAck"];
        [readAck callWithObject:@{@"notificationId": notificationID}
                     completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
            if (error) {
                NSLog(@"[NotificationsInbox] Tap read acknowledgement failed: %@", error.localizedDescription);
            }
        }];
    }
}

- (void)pp_handleNotificationTap:(NSDictionary *)userInfo {

    NSDictionary *safeUserInfo = PPSceneSafeDictionary(userInfo);
    if (![AppDelegate pp_isNotificationPayloadRoutable:safeUserInfo]) return;

    NSDictionary *meta = [safeUserInfo[@"meta"] isKindOfClass:NSDictionary.class] ? safeUserInfo[@"meta"] : @{};
    NSDictionary *data = [safeUserInfo[@"data"] isKindOfClass:NSDictionary.class] ? safeUserInfo[@"data"] : @{};
    NSString *notificationID = PPSceneNotificationIDFromPayload(safeUserInfo);

    NSString *type = [[PPSceneFirstScalarForKeys(safeUserInfo, @[@"notificationType", @"eventType", @"type"]) lowercaseString] copy];
    if (type.length == 0) {
        type = [[PPSceneFirstScalarForKeys(meta, @[@"notificationType", @"eventType", @"type"]) lowercaseString] copy];
    }

    NSString *threadID = PPSceneFirstScalarForKeys(safeUserInfo, @[@"threadID", @"threadId", @"conversationId", @"chatId", @"chatID"]);
    if (threadID.length == 0) {
        threadID = PPSceneFirstScalarForKeys(meta, @[@"threadID", @"threadId", @"conversationId", @"chatId", @"chatID"]);
    }

    NSString *orderId = PPSceneOrderIDFromPayload(safeUserInfo);
    NSString *route = [[PPSceneFirstScalarForKeys(safeUserInfo, @[@"route"]) lowercaseString] copy];
    if (route.length == 0) {
        route = [[PPSceneFirstScalarForKeys(meta, @[@"route"]) lowercaseString] copy];
    }
    if (!route.length && [[PPSceneFirstScalarForKeys(data, @[@"route"]) lowercaseString] isEqual:@"community/adoption/application"]) {
        route = @"community/adoption/application";
    }
    NSString *applicationID = PPSceneFirstScalarForKeys(safeUserInfo, @[@"applicationId", @"applicationID"]);
    if (applicationID.length == 0) {
        applicationID = PPSceneFirstScalarForKeys(meta, @[@"applicationId", @"applicationID"]);
    }

    // V2 customer.chat also carries a conversationId. Never pass an adoption case to the peer router.
    BOOL caseChat = NO;
    NSString *contextType = @"";
    NSString *contextID = @"";
    for (NSDictionary *layer in @[safeUserInfo, meta, data]) {
        if ([PPSceneFirstScalarForKeys(layer, @[@"caseChat"]) isEqual:@"1"] ||
            ([PPSceneFirstScalarForKeys(layer, @[@"organizationProtocol"]) isEqual:@"1"] &&
             [PPSceneFirstScalarForKeys(layer, @[@"scope"]) isEqual:@"customer.chat"])) caseChat = YES;
        if (!contextType.length) contextType = PPSceneFirstScalarForKeys(layer, @[@"contextType"]);
        if (!contextID.length) contextID = PPSceneFirstScalarForKeys(layer, @[@"contextId"]);
    }
    if ([route isEqual:@"report_status"] || [type isEqual:@"customer.report.updated"]) {
        FIRUser *user = [FIRAuth auth].currentUser;
        NSString *uid = PPSceneFirstScalarForKeys(safeUserInfo, @[@"targetUid"]);
        if (!user || user.isAnonymous || ![user.uid isEqual:uid] ||
            ![route isEqual:@"report_status"] || ![safeUserInfo[@"eventType"] isEqual:@"customer.report.updated"] ||
            ![safeUserInfo[@"targetApp"] isEqual:@"user_ios"] || ![safeUserInfo[@"scope"] isEqual:@"customer.account"] ||
            ![safeUserInfo[@"targetActorKey"] isEqual:[@"user:" stringByAppendingString:uid]] ||
            ![safeUserInfo[@"environment"] isEqual:@"production"] ||
            ![PPSceneFirstScalarForKeys(safeUserInfo, @[@"schemaVersion"]) isEqual:@"2"] ||
            !([contextType isEqual:@"content_report"] || [contextType isEqual:@"chat_report"]) ||
            contextID.length != 64 || ![notificationID isEqual:[@"report_result_" stringByAppendingString:contextID]]) return;
        PPRootTabBarController *root = (PPRootTabBarController *)self.window.rootViewController;
        if (![root isKindOfClass:PPRootTabBarController.class] || ![root pp_openNotificationsInboxAnimated:YES]) return;
        UINavigationController *nav = (UINavigationController *)root.selectedViewController;
        if (![nav isKindOfClass:UINavigationController.class]) return;
        PPNotificationsHubViewController *hub = (PPNotificationsHubViewController *)nav.viewControllers.firstObject;
        if ([hub isKindOfClass:PPNotificationsHubViewController.class]) {
            [hub pp_openReportReceipt:notificationID ownerUID:uid];
        }
        return;
    }
    if (caseChat && (![route isEqual:@"community/adoption/application"] ||
                     (contextType.length && ![contextType isEqual:@"adoption_application"]))) {
        [PPHUD showError:kLang(@"community_application_unavailable")];
        return;
    }
    if (!route.length && [[PPSceneFirstScalarForKeys(data, @[@"route"]) lowercaseString] isEqual:@"community/activity"]) {
        route = @"community/activity";
    }
    if ([route isEqual:@"community/activity"]) {
        NSString *kind = @"", *action = @"", *listingID = @"", *recipient = @"";
        for (NSDictionary *layer in @[safeUserInfo, meta, data]) {
            if (!kind.length) kind = PPSceneFirstScalarForKeys(layer, @[@"targetType"]);
            if (!action.length) action = PPSceneFirstScalarForKeys(layer, @[@"action"]);
            if (!listingID.length) listingID = PPSceneFirstScalarForKeys(layer, @[@"targetId"]);
            if (!recipient.length) recipient = PPSceneFirstScalarForKeys(layer, @[@"targetUid", @"targetUserID"]);
        }
        if ([kind isEqual:@"adoption_listing"] && [action isEqual:@"request_changes"]) {
            FIRUser *viewer = [FIRAuth auth].currentUser;
            if (!viewer || viewer.isAnonymous || (recipient.length && ![viewer.uid isEqual:recipient]) ||
                !listingID.length || listingID.length > 220 || [listingID containsString:@"/"]) return;
            PPCommunityViewController *controller = [PPCommunityViewController new];
            controller.initialRoute = route;
            controller.initialRecipientUID = viewer.uid;
            controller.initialCorrectionID = listingID;
            NSString *owner = viewer.uid;
            __weak typeof(self) weakSelf = self;
            controller.onAdoptionCasePresented = ^{
                if (notificationID.length && [[FIRAuth auth].currentUser.uid isEqual:owner]) {
                    [weakSelf pp_acknowledgeNotificationID:notificationID];
                }
            };
            [self pp_presentCommunityController:controller];
            return;
        }
    }
    if ([route isEqual:@"community/adoption/application"]) {
        if (!applicationID.length) applicationID = PPSceneFirstScalarForKeys(data, @[@"applicationId", @"applicationID"]);
        if (!applicationID.length && [contextType isEqual:@"adoption_application"]) applicationID = contextID;
        NSString *target = PPSceneFirstScalarForKeys(safeUserInfo, @[@"targetUid", @"targetUserID"]);
        if (!target.length) target = PPSceneFirstScalarForKeys(meta, @[@"targetUid", @"targetUserID"]);
        if (!target.length) target = PPSceneFirstScalarForKeys(data, @[@"targetUid", @"targetUserID"]);
        FIRUser *user = [FIRAuth auth].currentUser;
        if (!applicationID.length || (caseChat && !target.length) ||
            ([contextType isEqual:@"adoption_application"] && contextID.length && ![contextID isEqual:applicationID]) ||
            (target.length && user && !user.isAnonymous && ![user.uid isEqualToString:target])) {
            [PPHUD showError:kLang(@"community_application_unavailable")];
            return;
        }
        // The ID may contain the applicant's UID. Keep it out of the generic notification trace.
        PPCommunityViewController *controller = [PPCommunityViewController new];
        controller.initialRoute = route;
        controller.initialApplicationID = applicationID;
        controller.initialRecipientUID = target;
        if (caseChat && ![controller prepareAdoptionCaseMessage:safeUserInfo]) {
            [PPHUD showError:kLang(@"community_application_unavailable")];
            return;
        }
        if (target.length && notificationID.length) {
            __weak typeof(self) weakSelf = self;
            controller.onAdoptionCasePresented = ^{
                FIRUser *viewer = [FIRAuth auth].currentUser;
                if (viewer && !viewer.isAnonymous && [target isEqualToString:viewer.uid]) {
                    [weakSelf pp_acknowledgeNotificationID:notificationID];
                }
            };
        }
        [self pp_presentCommunityController:controller];
        return;
    }

    NSString *petAdId = PPSceneFirstScalarForKeys(safeUserInfo, @[@"petAdId", @"petAdID", @"adId", @"adID", @"pet_ad_id"]);
    if (petAdId.length == 0) {
        petAdId = PPSceneFirstScalarForKeys(meta, @[@"petAdId", @"petAdID", @"adId", @"adID", @"pet_ad_id"]);
    }

    NSString *accessoryId = PPSceneFirstScalarForKeys(safeUserInfo, @[@"accessoryId", @"accessoryID", @"accessory_id"]);
    if (accessoryId.length == 0) {
        accessoryId = PPSceneFirstScalarForKeys(meta, @[@"accessoryId", @"accessoryID", @"accessory_id"]);
    }

    NSLog(@"PPLAB Scene notification tap start | type=%@ route=%@ orderId=%@ threadID=%@ petAdId=%@ accessoryId=%@",
          type ?: @"",
          route ?: @"",
          orderId ?: @"",
          threadID ?: @"",
          petAdId ?: @"",
          accessoryId ?: @"");

    if ([route isEqualToString:@"service_request"]) {
        NSString *uid = PPSceneFirstScalarForKeys(safeUserInfo, @[@"targetUid", @"targetUserID"]);
        NSString *requestID = PPSceneFirstScalarForKeys(safeUserInfo, @[@"requestId", @"contextId"]);
        if (!requestID.length) requestID = PPSceneFirstScalarForKeys(meta, @[@"requestId", @"contextId"]);
        NSString *app = PPSceneFirstScalarForKeys(safeUserInfo, @[@"targetApp"]);
        BOOL push = [app isEqualToString:@"user_ios"] && [safeUserInfo[@"scope"] isEqual:@"customer.account"] &&
            [safeUserInfo[@"environment"] isEqual:@"production"];
        BOOL inbox = !app.length && [safeUserInfo[@"targetUserID"] isEqual:uid] &&
            [meta[@"eventType"] isEqual:@"customer.service.request"] && [meta[@"environment"] isEqual:@"production"] &&
            [meta[@"targetApps"] isKindOfClass:NSArray.class] && [meta[@"targetApps"] containsObject:@"user_ios"];
        FIRUser *user = [FIRAuth auth].currentUser;
        if (!user || user.isAnonymous || ![uid isEqualToString:user.uid] || (!push && !inbox) ||
            ![PPSceneFirstScalarForKeys(safeUserInfo, @[@"schemaVersion"]) isEqualToString:@"2"] ||
            !requestID.length || [requestID containsString:@"/"]) return;
        if (@available(iOS 15.0, *)) {
            UIViewController *presenter = [AppMgr topViewController] ?: self.window.rootViewController;
            if (presenter) {
                [PPServiceRequestHistoryRouter presentFrom:presenter requestID:requestID actorUID:uid];
                [self pp_acknowledgeNotificationID:notificationID];
            }
        }
        return;
    }
    BOOL communityTap = [route isEqualToString:@"community"] || [route hasPrefix:@"community/"];
    BOOL chatTap = threadID.length > 0 || [type containsString:@"chat"] || [route isEqualToString:@"chat"];
    BOOL orderTap = !communityTap && !chatTap &&
        (orderId.length > 0 || [type containsString:@"order"] || [type containsString:@"payment"] ||
         [route isEqualToString:@"orders"] || [route isEqualToString:@"order"] ||
         [route isEqualToString:@"order_details"] || [route isEqualToString:@"payments_order"]);
    if (!orderTap) [self pp_acknowledgeNotificationID:notificationID];

    if (communityTap) {
        [self pp_navigateToCommunityRoute:route applicationID:applicationID];
        return;
    }

    if (chatTap) {
        [ChManager sharedManager].isHandlingNotificationHandoff = YES;
        NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";
        if (uid.length > 0) {
            [[ChManager sharedManager] syncPendingDeliveriesForUser:nil completion:nil];
        }
        UIViewController *root = self.window.rootViewController ?: UIApplication.sharedApplication.keyWindow.rootViewController;
        UIViewController *topVC = [AppMgr topViewController] ?: root;
        [[ChNotificationRouter shared] handleChatNotification:userInfo fromViewController:topVC];
        return;
    }

    if (orderTap) {
        NSArray *childKeys = @[@"fulfillmentId", @"fulfillmentID", @"fulfillmentOrderId", @"fulfillmentOrderID"];
        NSString *child = PPSceneFirstScalarForKeys(safeUserInfo, childKeys);
        if (!child.length) child = PPSceneFirstScalarForKeys(meta, childKeys);
        if (!child.length) child = PPSceneFirstScalarForKeys(data, childKeys);
        NSString *recipient = [PPOrderDetailsRouter notificationRecipientForPayload:safeUserInfo inboxOwner:nil];
        [self pp_navigateToOrderWithId:orderId fulfillmentID:child recipient:recipient notificationID:notificationID];
        return;
    }

    if (petAdId.length > 0 || [route isEqualToString:@"petad"] || [route isEqualToString:@"pet_ad"]) {
        if (petAdId.length > 0) {
            [[DeepLinkRouter shared] navigateToPetAdWithID:petAdId];
            return;
        }
    }

    if (accessoryId.length > 0 || [route isEqualToString:@"accessory"]) {
        if (accessoryId.length > 0) {
            [[DeepLinkRouter shared] navigateToAccessoryWithID:accessoryId];
            return;
        }
    }

    // Default: switch to Chats & Notifications tab
    UIViewController *root = self.window.rootViewController ?: UIApplication.sharedApplication.keyWindow.rootViewController;
    if ([root isKindOfClass:PPRootTabBarController.class]) {
        PPRootTabBarController *tabBar = (PPRootTabBarController *)root;
        if (![tabBar pp_openNotificationsInboxAnimated:YES]) {
            NSLog(@"PPLAB Scene notification route failed | route=%@", route ?: @"");
        }
    }
}

- (void)pp_navigateToCommunityRoute:(NSString *)route applicationID:(NSString *)applicationID {
    PPCommunityViewController *controller = [PPCommunityViewController new];
    controller.initialRoute = PPSceneTrimmedString(route);
    controller.initialApplicationID = PPSceneTrimmedString(applicationID);
    [self pp_presentCommunityController:controller];
}

- (void)pp_presentCommunityController:(PPCommunityViewController *)controller {
    UIWindow *window = self.window ?: UIApplication.sharedApplication.keyWindow;
    UIViewController *root = window.rootViewController;
    if (!root) return;
    UIViewController *presenter = [PPOverlayCoordinator pp_resolvedPresenterFrom:root] ?: root;
    if ([presenter isKindOfClass:UINavigationController.class]) {
        [(UINavigationController *)presenter pushViewController:controller animated:YES];
    } else if (presenter.navigationController) {
        [presenter.navigationController pushViewController:controller animated:YES];
    } else {
        PPNavigationController *wrapper = [[PPNavigationController alloc] initWithRootViewController:controller];
        wrapper.modalPresentationStyle = UIModalPresentationFullScreen;
        [presenter presentViewController:wrapper animated:YES completion:nil];
    }
}

- (void)pp_navigateToOrderWithId:(NSString *)orderId
                   fulfillmentID:(NSString *)fulfillmentID
                       recipient:(NSString *)recipient
                  notificationID:(NSString *)notificationID {
    FIRUser *tappingUser = [FIRAuth auth].currentUser;
    NSUInteger generation = ++self.orderTapGeneration;
    if (!orderId.length || [orderId containsString:@"/"] || tappingUser.isAnonymous ||
        !recipient.length || ![tappingUser.uid isEqualToString:recipient]) {
        [self.handledNotificationIDs removeObject:notificationID];
        [PPHUD showError:kLang(@"order_support_unavailable_no_order")];
        return;
    }
    [ChManager sharedManager].isHandlingNotificationHandoff = NO;

    FIRDocumentReference *orderRef = [[[FIRFirestore firestore] collectionWithPath:@"Orders"] documentWithPath:orderId];
    __weak typeof(self) weakSelf = self;
    [orderRef getDocumentWithSource:FIRFirestoreSourceServer completion:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (generation != strongSelf.orderTapGeneration) {
                [strongSelf.handledNotificationIDs removeObject:notificationID];
                return;
            }

            FIRUser *user = [FIRAuth auth].currentUser;
            NSDictionary *data = PPSceneSafeDictionary(snapshot.data);
            NSString *owner = PPSceneTrimmedString(data[@"userId"] ?: data[@"uid"]);
            BOOL verified = !error && snapshot.exists && [snapshot.documentID isEqualToString:orderId] &&
                !snapshot.metadata.isFromCache && !snapshot.metadata.hasPendingWrites &&
                user == tappingUser && [user.uid isEqualToString:recipient] && [owner isEqualToString:recipient];
            PPOrder *order = verified ? [PPOrder orderFromSnapshot:snapshot] : nil;
            if (!order) {
                [strongSelf.handledNotificationIDs removeObject:notificationID];
                [PPHUD showError:kLang(@"order_support_unavailable_no_order")];
                return;
            }

            UIViewController *detailsVC = [PPOrderDetailsRouter controllerWithOrder:order];
            [PPOrderDetailsRouter configureFulfillmentFocus:fulfillmentID onController:detailsVC];
            if ([strongSelf pp_pushOrderDetails:detailsVC]) {
                [strongSelf pp_acknowledgeNotificationID:notificationID];
            } else {
                [strongSelf.handledNotificationIDs removeObject:notificationID];
            }
        });
    }];
}

- (BOOL)pp_pushOrderDetails:(UIViewController *)vc {
    if (!vc) return NO;
    UIWindow *window = self.window ?: UIApplication.sharedApplication.keyWindow;
    UIViewController *root = window.rootViewController;
    if (!root || [root isKindOfClass:SplashViewController.class]) return NO;

    UIViewController *presenter = [PPOverlayCoordinator pp_resolvedPresenterFrom:root] ?: root;

    if ([presenter isKindOfClass:UINavigationController.class]) {
        [(UINavigationController *)presenter pushViewController:vc animated:YES];
    } else if (presenter.navigationController) {
        [presenter.navigationController pushViewController:vc animated:YES];
    } else {
        PPNavigationController *wrapper = [[PPNavigationController alloc] initWithRootViewController:vc];
        wrapper.modalPresentationStyle = UIModalPresentationFullScreen;
        [presenter presentViewController:wrapper animated:YES completion:nil];
    }
    return YES;
}

- (void)setNavigationBarAppearance {
    UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
    [appearance configureWithTransparentBackground]; // 👈 makes nav bar fully transparent
    appearance.backgroundEffect = nil; // remove blur if you want totally clear
    appearance.backgroundColor = UIColor.clearColor;
    
    // Title style
    appearance.titleTextAttributes = @{
        NSForegroundColorAttributeName: GM.PrimaryTextColor,
        NSFontAttributeName: [GM boldFontWithSize:18]
    };
    [[UINavigationBar appearance] setBarTintColor:UIColor.clearColor]; // back button arrow color
    
    // Apply globally
    [[UINavigationBar appearance] setStandardAppearance:appearance];
    [[UINavigationBar appearance] setScrollEdgeAppearance:appearance];
    [[UINavigationBar appearance] setCompactAppearance:appearance];
    [[UINavigationBar appearance] setTintColor:GM.SecondaryTextColor];
    
    
    NSLog(@"mykey found");
 
    appearance = [[UINavigationBarAppearance alloc] init];
    [appearance configureWithTransparentBackground]; // 👈 makes nav bar fully transparent
    appearance.backgroundEffect = nil; // remove blur if you want totally clear
    appearance.backgroundColor = UIColor.clearColor;
 
    // Title style
    appearance.titleTextAttributes = @{
        NSForegroundColorAttributeName: GM.PrimaryTextColor,
        NSFontAttributeName: [GM boldFontWithSize:18]
    };

    // Apply globally
    [[UINavigationBar appearance] setStandardAppearance:appearance];
    [[UINavigationBar appearance] setScrollEdgeAppearance:appearance];
    [[UINavigationBar appearance] setCompactAppearance:appearance];
    [[UINavigationBar appearance] setTintColor:GM.SecondaryTextColor]; // back button arrow color

    // 🔹 Hide back button title
    if (@available(iOS 14.0, *)) {
        UIBarButtonItemAppearance *backButtonAppearance = [[UIBarButtonItemAppearance alloc] init];
        backButtonAppearance.normal.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.clearColor};
        appearance.backButtonAppearance = backButtonAppearance;
    } else {
        [[UIBarButtonItem appearance] setBackButtonTitlePositionAdjustment:UIOffsetMake(-1000, 0)
                                                             forBarMetrics:UIBarMetricsDefault];
        
    }
    
    
 
}
- (void)loadMainAppAfterLogin {
    if (self.didShowMainVC) return;
    self.didShowMainVC = YES;
    /*
     
     NSLog(@"🎉 Loading Main App UI…");
     
     UIStoryboard *storyboard = [UIStoryboard storyboardWithName:@"Main" bundle:nil];
     UINavigationController *rootNav =
 
     rootNav.navigationBar.prefersLargeTitles = NO;
     
     dispatch_async(dispatch_get_main_queue(), ^{
     self.window.rootViewController = rootNav;
     [self.window makeKeyAndVisible];
     });
     
     */
    
}



#pragma mark - Language

- (void)reloadRootViewControllerForLanguageChange {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = self.window ?: UIApplication.sharedApplication.windows.firstObject;
        if (!window) {
            return;
        }

        UIViewController *currentRootViewController = window.rootViewController;
        if (currentRootViewController.presentedViewController) {
            [currentRootViewController dismissViewControllerAnimated:NO completion:nil];
        }
        UIViewController *candidate = currentRootViewController;
        if ([candidate isKindOfClass:[UINavigationController class]]) {
            candidate = [(UINavigationController *)candidate topViewController];
        }
        if ([candidate isKindOfClass:[PPRootTabBarController class]]) {
            PPRootTabBarController *rootTab = (PPRootTabBarController *)candidate;
            if (rootTab.swiftCoordinator) {
                [rootTab.swiftCoordinator stop];
                rootTab.swiftCoordinator = nil;
            }
        }
        UIViewController *newRootViewController = [self pp_buildRootViewControllerForLanguageReloadFrom:currentRootViewController];
        [self pp_applyCurrentLanguageSemanticToWindow:window];

        void (^applyNewRoot)(void) = ^{
            BOOL wereAnimationsEnabled = [UIView areAnimationsEnabled];
            [UIView setAnimationsEnabled:NO];
            window.rootViewController = newRootViewController;
            [self pp_applyCurrentLanguageSemanticToWindow:window];
            [window makeKeyAndVisible];
            [UIView setAnimationsEnabled:wereAnimationsEnabled];
        };
        void (^finishLanguageReload)(void) = ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:@"LanguageDidChangeNotification" object:nil];
            [[NSNotificationCenter defaultCenter] postNotificationName:PPLanguageDidChangeNotification object:nil];
        };

        if (UIAccessibilityIsReduceMotionEnabled()) {
            applyNewRoot();
            finishLanguageReload();
        } else {
            [UIView transitionWithView:window
                              duration:0.28
                               options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowAnimatedContent
                            animations:applyNewRoot
                            completion:^(__unused BOOL finished) {
                finishLanguageReload();
            }];
        }
    });

 }

 

#pragma mark - Lifecycle
- (void)sceneDidBecomeActive:(UIScene *)scene
{
    [self updateUserOnlineStatus:YES];
    UIApplication.sharedApplication.applicationIconBadgeNumber = 0;
    [self tryHandlePendingChatNotification];
    [self pp_startUserScopedListenersIfPossible];

    id<UIApplicationDelegate> appDelegate = UIApplication.sharedApplication.delegate;
    if ([appDelegate isKindOfClass:AppDelegate.class]) {
        [(AppDelegate *)appDelegate pp_refreshNotificationRegistrationIfNeeded];
    }

#if DEBUG
    // Scene lifecycle is the authoritative foreground signal in this app.
    // Keep the banner fixture deterministic and independent of notification
    // permission so the physical-device UI test exercises the real overlay.
    if (!self.didPresentNotificationBannerUITest &&
        [NSProcessInfo.processInfo.arguments containsObject:@"-pp-notification-banner-ui-test"]) {
        self.didPresentNotificationBannerUITest = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (self.window.windowScene.activationState != UISceneActivationStateForegroundActive) return;
            NSDictionary *payload = @{
                @"type": @"general",
                @"title": kLang(@"notifications_in_app_fallback_title"),
                @"body": kLang(@"notifications_in_app_fallback_body")
            };
            [[PPInAppChatNotificationPresenter sharedPresenter]
                presentSystemNotificationWithTitle:kLang(@"notifications_in_app_fallback_title")
                                               body:kLang(@"notifications_in_app_fallback_body")
                                   requestIdentifier:@"pp-ui-test-notification"
                                            userInfo:payload
                                          completion:^(BOOL didPresent) {
                NSLog(@"[NotificationUITest] Scene foreground banner fixture | presented=%@",
                      didPresent ? @"yes" : @"no");
            }];
        });
    }

    // Temporary APEX OMEGA concept renderer. Debug-only and removed after the
    // six same-device prototype captures are complete.
    NSArray<NSString *> *profilePreviewArguments = NSProcessInfo.processInfo.arguments;
    NSString *profileConceptArgument = nil;
    for (NSString *argument in profilePreviewArguments) {
        if ([argument hasPrefix:@"-pp-public-profile-concept-"]) {
            profileConceptArgument = argument;
            break;
        }
    }
    NSInteger profileConceptIndex = [[profileConceptArgument componentsSeparatedByString:@"-"].lastObject integerValue];
    if (!self.didPresentPublicProfileConceptPreview &&
        profileConceptIndex >= 1 && profileConceptIndex <= 6) {
        self.didPresentPublicProfileConceptPreview = YES;
        BOOL previewRTL = ![profilePreviewArguments containsObject:@"-pp-profile-preview-ltr"];
        BOOL previewDark = [profilePreviewArguments containsObject:@"-pp-profile-preview-dark"];
        BOOL previewLargeText = [profilePreviewArguments containsObject:@"-pp-profile-preview-large"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (!self.window ||
                self.window.windowScene.activationState != UISceneActivationStateForegroundActive) return;
            UIViewController *presenter = self.window.rootViewController;
            while (presenter.presentedViewController) presenter = presenter.presentedViewController;
            if (!presenter) return;
            PPPublicProfileOmegaPreviewHostingController *preview =
                [[PPPublicProfileOmegaPreviewHostingController alloc] initWithNibName:nil bundle:nil];
            preview.conceptIndex = profileConceptIndex;
            preview.previewRTL = previewRTL;
            preview.previewDark = previewDark;
            preview.previewLargeText = previewLargeText;
            UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:preview];
            navigation.modalPresentationStyle = UIModalPresentationFullScreen;
            [presenter presentViewController:navigation animated:NO completion:nil];
        });
    }
#endif

    // H-08: Notify in-flight payment flows to re-check order status after app resume.
    [[NSNotificationCenter defaultCenter] postNotificationName:PPAppDidBecomeActiveNotification object:nil];
}
- (void)sceneWillResignActive:(UIScene *)scene { [self updateUserOnlineStatus:NO]; }
- (void)sceneDidEnterBackground:(UIScene *)scene { [self updateUserOnlineStatus:NO]; }
- (void)sceneDidDisconnect:(UIScene *)scene {
    if (self.authListenerHandle) {
        [[FIRAuth auth] removeAuthStateDidChangeListener:self.authListenerHandle];
        self.authListenerHandle = nil;
    }
    [[AppDataListenerManager shared] stopAllListeners];
    [[ChManager sharedManager] stopListening];
    [[ChManager sharedManager] stopAllThreadMessageListeners];
    self.activeUserScopedListenersUID = nil;
    self.pendingUserScopedListenersUID = nil;
}

#pragma mark - Deep links
- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)URLContexts {
    for (UIOpenURLContext *urlContext in URLContexts) {
        NSURL *url = urlContext.URL;
        if ([[FIRAuth auth] canHandleURL:url]) {
            continue;
        }
        if ([[url scheme] isEqualToString:@"purepets"]) {
            [[DeepLinkRouter shared] handleURL:url];
        }
        AppDelegate *appDelegate = (AppDelegate *)UIApplication.sharedApplication.delegate;
        if ([appDelegate.currentAuthorizationFlow resumeExternalUserAgentFlowWithURL:url]) {
            appDelegate.currentAuthorizationFlow = nil;
        } else {
            [GIDSignIn.sharedInstance handleURL:url];
        }
    }
}

#pragma mark - Firestore User Status
- (void)updateUserOnlineStatus:(BOOL)isOnline {
    FIRUser *authUser = [FIRAuth auth].currentUser;
    if (!authUser) return;
    if (!authUser.uid.length) {
        NSLog(@"[SceneDelegate] Skipping: missing UID for documentWithPath:");
        return;
    }
    
    FIRDocumentReference *userRef = [[[FIRFirestore firestore] collectionWithPath:@"UserPresence"]
                                     documentWithPath:authUser.uid];
    NSMutableDictionary *data = [@{
        @"uid": authUser.uid,
        @"online": @(isOnline),
        @"updatedAt": [FIRFieldValue fieldValueForServerTimestamp]
    } mutableCopy];
    if (!isOnline) data[@"lastSeen"] = [FIRFieldValue fieldValueForServerTimestamp];
    
    [userRef setData:data merge:YES completion:^(NSError * _Nullable error) {
        if (error) NSLog(@"[SceneDelegate] User status update failed: %@", error.localizedDescription);
    }];
}

@end
