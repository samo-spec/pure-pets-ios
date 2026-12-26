#import "PPPetAdViewerLegacyBridge.h"
#import "PPAccessoryViewerLegacyBridge.h"

#import "AccessViewerVC.h"
#import "AppClasses.h"
#import "ChManager.h"
#import "PPOverlayCoordinator.h"
#import "CitiesManager.h"
#import "EnumValues.h"
#import "GM.h"
#import "Language.h"
#import "MainKindsModel.h"
#import "PPAdSharingHelper.h"
#import "PPAlertHelper.h"
#import "PPAnalytics.h"
#import "PPCommerceFeedbackManager.h"
#import "PPFirebaseSessionBridge.h"
#import "PPImageLoaderManager.h"
#import "PPNavigationController.h"
#import "PPNetworkRetryHelper.h"
#import "PPUserSigningManager.h"
#import "PetAccessory.h"
#import "PetAccessoryManager.h"
#import "PetAd.h"
#import "PetAdManager.h"
#import "SubKindModel.h"
#import "UserManager.h"
#import "UserModel.h"

@import FirebaseAuth;
@import FirebaseFirestore;
@import FirebaseFunctions;

static NSString * const PPPetAdViewerBridgeErrorDomain =
    @"com.purepets.pet-ad-viewer";

static UIViewController *PPPetAdViewerResolvedPresenter(
    UIViewController *source
) {
    UIViewController *presenter = source;
    BOOL didAdvance = YES;
    while (didAdvance) {
        didAdvance = NO;
        if (presenter.presentedViewController &&
            !presenter.presentedViewController.isBeingDismissed) {
            presenter = presenter.presentedViewController;
            didAdvance = YES;
            continue;
        }
        if ([presenter isKindOfClass:UINavigationController.class]) {
            UIViewController *visible =
                ((UINavigationController *)presenter).visibleViewController;
            if (visible && visible != presenter) {
                presenter = visible;
                didAdvance = YES;
                continue;
            }
        }
        if ([presenter isKindOfClass:UITabBarController.class]) {
            UIViewController *selected =
                ((UITabBarController *)presenter).selectedViewController;
            if (selected && selected != presenter) {
                presenter = selected;
                didAdvance = YES;
            }
        }
    }
    return presenter;
}

@protocol PPBottomNavigationClearanceProviding <NSObject>
- (CGFloat)pp_currentBottomNavigationContentClearance;
@end

static CGFloat PPPetAdViewerBottomNavigationClearance(
    UIViewController *source
) {
    NSMutableOrderedSet<UIViewController *> *candidates =
        [NSMutableOrderedSet orderedSet];
    UIViewController *cursor = source;
    while (cursor) {
        [candidates addObject:cursor];
        if (cursor.navigationController) {
            [candidates addObject:cursor.navigationController];
        }
        if (cursor.tabBarController) {
            [candidates addObject:cursor.tabBarController];
        }
        if (cursor.navigationController.tabBarController) {
            [candidates addObject:cursor.navigationController.tabBarController];
        }
        cursor = cursor.parentViewController ?: cursor.presentingViewController;
    }

    SEL selector = @selector(pp_currentBottomNavigationContentClearance);
    for (UIViewController *candidate in candidates) {
        if ([candidate respondsToSelector:selector]) {
            return [(id<PPBottomNavigationClearanceProviding>)candidate
                pp_currentBottomNavigationContentClearance];
        }
    }
    return 0.0;
}

@interface PPPetAdViewerLegacyBridge ()
+ (void)pp_openChatForUser:(UserModel *)user
                       ad:(nullable PetAd *)ad
       fromViewController:(UIViewController *)viewController
               completion:(void (^)(NSError * _Nullable error))completion;
@end

@implementation PPPetAdViewerLegacyBridge

+ (CGFloat)bottomNavigationClearanceFromViewController:(UIViewController *)viewController
{
    return PPPetAdViewerBottomNavigationClearance(viewController);
}

+ (BOOL)isSignedIn
{
    return UserManager.sharedManager.isUserLoggedIn;
}

+ (BOOL)isNetworkAvailable
{
    return [PPNetworkRetryHelper isNetworkAvailable];
}

+ (nullable NSString *)currentUserID
{
    NSString *modelID = UserManager.sharedManager.currentUser.ID;
    if (modelID.length > 0) {
        return modelID;
    }

    NSString *authID = FIRAuth.auth.currentUser.uid;
    return authID.length > 0 ? authID : nil;
}

+ (void)fetchOwnerForID:(NSString *)ownerID
             completion:(void (^)(UserModel * _Nullable,
                                  NSError * _Nullable))completion
{
    if (ownerID.length == 0) {
        NSError *error = [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                             code:1001
                                         userInfo:@{
            NSLocalizedDescriptionKey: @"The advertiser identifier is missing."
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil, error);
        });
        return;
    }

    [UserManager.sharedManager
     getOtherUserModelFromFirestoreWithUID:ownerID
     completion:^(UserModel * _Nullable user, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(user, error);
        });
    }];
}

+ (void)fetchSimilarAdsForAd:(PetAd *)ad
                       limit:(NSInteger)limit
                  completion:(void (^)(NSArray<PetAd *> *,
                                       NSError * _Nullable))completion
{
    PetAd *queryAd = [PetAd new];
    queryAd.adID = ad.adID ?: @"";
    queryAd.category = ad.category;
    queryAd.adTitle = ad.adTitle;
    queryAd.subcategory = 0;

    [PetAdManager.sharedManager
     fetchSimilarAdsForAd:queryAd
     limit:MAX(limit, 1)
     completion:^(NSArray<PetAd *> *ads) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(ads ?: @[], nil);
        });
    }];
}

+ (void)fetchAccessoriesForAd:(PetAd *)ad
                        limit:(NSInteger)limit
                   completion:(void (^)(NSArray<PetAccessory *> *,
                                        NSError * _Nullable))completion
{
    [PetAccessoryManager.sharedManager
     fetchAccessoriesForMainCategoryID:ad.category
     subCategoryID:0
     limit:MAX(limit, 1)
     completion:^(NSArray<PetAccessory *> *accessories) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(accessories ?: @[], nil);
        });
    }];
}

+ (void)loadFavoriteForAdID:(NSString *)adID
                 completion:(void (^)(BOOL, NSError * _Nullable))completion
{
    NSString *userID = [self currentUserID];
    if (![self isSignedIn] || userID.length == 0 || adID.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(NO, nil);
        });
        return;
    }

    [PetAdManager isAdFavorited:adID
                        forUser:userID
                     collection:@"favoritesAds"
                     completion:^(BOOL favorited) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(favorited, nil);
        });
    }];
}

+ (void)setFavorite:(BOOL)isFavorite
            forAdID:(NSString *)adID
          completion:(void (^)(NSError * _Nullable))completion
{
    NSString *userID = [self currentUserID];
    if (![self isSignedIn] || userID.length == 0 || adID.length == 0) {
        NSError *error = [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                             code:1002
                                         userInfo:@{
            NSLocalizedDescriptionKey: [Language get:@"pet_ad_viewer_authentication_required"
                                                alter:nil]
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(error);
        });
        return;
    }

    void (^finished)(NSError * _Nullable) = ^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(error);
        });
    };

    if (isFavorite) {
        [PetAdManager addFavoriteAdWithID:adID
                               collection:@"favoritesAds"
                                forUserID:userID
                               completion:finished];
    } else {
        [PetAdManager removeFavoriteAdWithID:adID
                                  collection:@"favoritesAds"
                                   forUserID:userID
                                  completion:finished];
    }
}

+ (NSInteger)reportDetailsLimit
{
    return 600;
}

+ (nullable NSString *)reportingUserID
{
    NSString *userID = [self currentUserID];
    if (![self isSignedIn] || !userID.length || ![FIRAuth.auth.currentUser.uid isEqualToString:userID]) {
        return nil;
    }
    return userID;
}

+ (void)submitReportForAd:(PetAd *)ad
                   reason:(NSString *)reason
               completion:(void (^)(NSError * _Nullable))completion
{
    [self submitReportForAd:ad
                     reason:reason
                    details:nil
                 completion:^(__unused BOOL alreadyReported, NSError * _Nullable error) {
        if (completion) {
            completion(error);
        }
    }];
}

+ (void)submitReportForAd:(PetAd *)ad
                   reason:(NSString *)reason
                  details:(NSString * _Nullable)details
               completion:(void (^)(BOOL alreadyReported, NSError * _Nullable error))completion
{
    [self submitReportReceiptForAd:ad
                            reason:reason
                           details:details
                        completion:^(BOOL alreadyReported, __unused NSString * _Nullable status,
                                     NSError * _Nullable error) {
        if (completion) {
            completion(alreadyReported, error);
        }
    }];
}

+ (void)submitReportReceiptForAd:(PetAd *)ad
                          reason:(NSString *)reason
                         details:(NSString * _Nullable)details
                      completion:(void (^)(BOOL alreadyReported,
                                           NSString * _Nullable status,
                                           NSError * _Nullable error))completion
{
    NSString *userID = [self reportingUserID];
    if (userID.length == 0) {
        NSError *error = [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                             code:1003
                                         userInfo:@{
            NSLocalizedDescriptionKey: [Language get:@"pet_ad_viewer_authentication_required"
                                                alter:nil]
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(NO, nil, error);
            }
        });
        return;
    }

    if (ad.adID.length == 0 || [ad.ownerID isEqualToString:userID]) {
        NSError *error = [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                             code:1004
                                         userInfo:@{
            NSLocalizedDescriptionKey: [Language get:@"pet_ad_viewer_report_unavailable"
                                                alter:nil]
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(NO, nil, error);
            }
        });
        return;
    }

    NSString *adID = [ad.adID copy];
    [self submitListingReportForID:adID contentType:@"pet_ad" reporterID:userID
                            reason:reason details:details
                        completion:^(BOOL duplicate, NSString *status, NSError *error) {
        if (!completion) return;
        if (![ad.adID isEqualToString:adID]) {
            completion(NO, nil, [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain code:1005 userInfo:nil]);
            return;
        }
        completion(duplicate, status, error);
    }];
}

+ (void)submitListingReportForID:(NSString *)listingID
                     contentType:(NSString *)contentType
                      reporterID:(NSString *)reporterID
                          reason:(NSString *)reason
                         details:(NSString * _Nullable)details
                      completion:(void (^)(BOOL, NSString * _Nullable, NSError * _Nullable))completion
{
    NSString *userID = [reporterID copy];
    NSString *targetID = [listingID copy];
    if (!userID.length || ![userID isEqualToString:[self reportingUserID]] || !targetID.length ||
        ![@[@"pet_ad", @"pet_accessory", @"service_offer"] containsObject:contentType]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(NO, nil, [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain code:1004 userInfo:nil]);
        });
        return;
    }
    // submitContentReport derives the reporter, listing owner, collection,
    // snapshot, timestamps, and status from authoritative records. It also
    // increments pet-ad report counters only when it creates a new case.
    NSString *reasonCode = reason.length > 0 ? reason : @"other";
    NSString *trimmedDetails = [details stringByTrimmingCharactersInSet:
                                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableDictionary *reportData = [@{
        @"contentID": targetID,
        @"contentType": contentType,
        @"reason": reasonCode,
        @"reasonCode": reasonCode,
        @"platform": @"ios"
    } mutableCopy];
    if (trimmedDetails.length > 0) {
        // JS slices UTF-16. Keep legacy callers from splitting a composed character.
        NSUInteger limit = (NSUInteger)[self reportDetailsLimit];
        if (trimmedDetails.length > limit) {
            NSUInteger end = [trimmedDetails rangeOfComposedCharacterSequenceAtIndex:limit].location;
            trimmedDetails = [trimmedDetails substringToIndex:end];
        }
        if (trimmedDetails.length) {
            reportData[@"details"] = trimmedDetails;
        }
    }

    FIRHTTPSCallable *callable =
        [[FIRFunctions functionsForRegion:@"us-central1"]
         HTTPSCallableWithName:@"submitContentReport"];
    callable.timeoutInterval = 30.0;
    [callable callWithObject:reportData
                  completion:^(FIRHTTPSCallableResult * _Nullable result,
                               NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!completion) { return; }
            if (error) {
                completion(NO, nil, error);
                return;
            }
            NSDictionary *payload = [result.data isKindOfClass:NSDictionary.class] ? result.data : nil;
            NSNumber *already = payload[@"alreadyReported"];
            NSNumber *created = payload[@"created"];
            NSNumber *ok = payload[@"ok"];
            NSString *expectedID = [NSString stringWithFormat:@"%@_%@", targetID, userID];
            BOOL validReceipt = [payload[@"reportID"] isEqual:expectedID] &&
                [ok isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)ok) == CFBooleanGetTypeID() && ok.boolValue &&
                [already isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)already) == CFBooleanGetTypeID() &&
                [created isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)created) == CFBooleanGetTypeID() &&
                already.boolValue != created.boolValue;
            if (!validReceipt || ![userID isEqualToString:[self reportingUserID]]) {
                completion(NO, nil, [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                                         code:1005
                                                     userInfo:@{
                    NSLocalizedDescriptionKey: [Language get:@"report_ad_unconfirmed" alter:nil]
                }]);
                return;
            }
            NSString *status = [payload[@"status"] isKindOfClass:NSString.class] ? payload[@"status"] : nil;
            completion(already.boolValue, status, nil);
        });
    }];
}

+ (void)trackInteractionCode:(NSInteger)interactionCode
                       forAd:(PetAd *)ad
{
    if (ad.adID.length == 0) {
        return;
    }

    [PetAdManager trackInteraction:(PPItemInteractionType)interactionCode
                         forItemID:ad.adID
                        collection:kPetAdsCollection
                            userID:[self currentUserID]
                        completion:nil];
}

+ (void)logViewForAd:(PetAd *)ad
{
    [PPAnalytics logViewItemForAd:ad];
}

+ (void)logContactForAd:(PetAd *)ad channelCode:(NSInteger)channelCode
{
    [PPAnalytics logContactIntentForAd:ad
                               channel:(PPContactChannel)channelCode];
}

+ (NSString *)formattedPriceForAd:(PetAd *)ad
{
    NSString *currency = [Language get:@"Rials" alter:@"QAR"];
    NSString *price = [GM formatPrice:ad.price currencyCode:currency];
    return price ?: @"";
}

+ (NSString *)categoryNameForAd:(PetAd *)ad
{
    MainKindsModel *model = [MainKindsModel mainKindModelForID:ad.category];
    return model.KindName ?: @"";
}

+ (NSString *)subcategoryNameForAd:(PetAd *)ad
{
    MainKindsModel *model = [MainKindsModel mainKindModelForID:ad.category];
    return [model subKindForID:ad.subcategory].SubKindName ?: @"";
}

+ (NSString *)locationNameForAd:(PetAd *)ad
{
    NSString *cityName = @"";
    if (ad.adLocation > 0) {
        cityName = [CitiesManager.shared cityNameForID:ad.adLocation] ?: @"";
    }
    cityName =
        [cityName stringByTrimmingCharactersInSet:
         NSCharacterSet.whitespaceAndNewlineCharacterSet];

    if (cityName.length == 0) {
        cityName =
            [ad.locationName stringByTrimmingCharactersInSet:
             NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }

    if (cityName.length == 0) {
        cityName = [Language get:@"AdViewerLocationSelectedFallback"
                           alter:@"Location selected for this ad"];
    }
    return cityName ?: @"";
}

+ (NSString *)ageTextForAd:(PetAd *)ad
{
    if (!ad.petAgeMonths) {
        return @"";
    }

    NSInteger months = MAX(ad.petAgeMonths.integerValue, 0);
    if (Language.isRTL) {
        return [NSString stringWithFormat:@"%ld شهر", (long)months];
    }
    NSString *unit = months == 1 ? @"month" : @"months";
    return [NSString stringWithFormat:@"%ld %@", (long)months, unit];
}

+ (NSString *)formattedPriceForAccessory:(PetAccessory *)accessory
{
    NSNumber *amount = accessory.finalPrice ?: accessory.price;
    return [PetAccessory formatCurrency:amount] ?: @"";
}

+ (NSString *)subtitleForAccessory:(PetAccessory *)accessory
{
    NSString *type = [PetAccessory typeTextForAccessory:accessory] ?: @"";
    NSString *condition =
        [PetAccessory conditionTextForAccessory:accessory] ?: @"";
    if (type.length > 0 && condition.length > 0) {
        return [NSString stringWithFormat:@"%@ · %@", type, condition];
    }
    return type.length > 0 ? type : condition;
}

+ (NSString *)locationNameForAccessory:(PetAccessory *)accessory
{
    NSString *city = [CitiesManager.shared cityNameForID:accessory.cityID];
    return city ?: @"";
}

+ (NSString *)displayNameForUser:(UserModel *)user
{
    NSString *officialName = [PPAccessoryViewerLegacyBridge officialMarketplaceNameForUserID:user.ID];
    if (officialName.length > 0) return officialName;
    NSString *name = [user bestDisplayName];
    return name.length > 0 ? name : [Language get:@"Contact Advertiser"
                                             alter:@"Contact Advertiser"];
}

+ (nullable NSString *)avatarURLForUser:(UserModel *)user
{
    if (!user) return nil;
    
    // 1. Check UserImageUrl property
    if ([user respondsToSelector:@selector(UserImageUrl)]) {
        id imgUrl = user.UserImageUrl;
        if ([imgUrl isKindOfClass:[NSString class]]) {
            NSString *str = (NSString *)imgUrl;
            if (str.length > 0) return str;
        } else if ([imgUrl isKindOfClass:[NSURL class]]) {
            NSString *str = ((NSURL *)imgUrl).absoluteString;
            if (str.length > 0) return str;
        }
    }
    
    // 2. Check userImageUrl method/alias
    if ([user respondsToSelector:@selector(userImageUrl)]) {
        id imgUrlAlt = [user userImageUrl];
        if ([imgUrlAlt isKindOfClass:[NSString class]]) {
            NSString *str = (NSString *)imgUrlAlt;
            if (str.length > 0) return str;
        } else if ([imgUrlAlt isKindOfClass:[NSURL class]]) {
            NSString *str = ((NSURL *)imgUrlAlt).absoluteString;
            if (str.length > 0) return str;
        }
    }
    
    // 3. Fallback to UserImageName
    if ([user respondsToSelector:@selector(UserImageName)]) {
        NSString *name = user.UserImageName;
        if (name.length > 0) {
            if ([name hasPrefix:@"http://"] || [name hasPrefix:@"https://"]) {
                return name;
            }
        }
    }
    
    return nil;
}

+ (nullable NSString *)phoneNumberForUser:(UserModel *)user
{
    NSString *phone =
        [user.MobileNo stringByTrimmingCharactersInSet:
         NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return phone.length > 0 ? phone : nil;
}

+ (BOOL)isUserVerified:(UserModel *)user
{
    return user.isVerified;
}

+ (BOOL)isChatAllowedForUser:(UserModel *)user
{
    return !user.isChatEffectivelyBlocked && user.canUseChatFeature;
}

+ (void)shareAd:(PetAd *)ad
fromViewController:(UIViewController *)viewController
{
    [PPAdSharingHelper sharePetAd:ad fromViewController:viewController];
}

+ (void)presentSignInFromViewController:(UIViewController *)viewController
                              completion:(void (^)(BOOL))completion
{
    if ([self isSignedIn]) {
        completion(YES);
        return;
    }

    [PPUserSigningManager presentSignInFrom:viewController
                                    success:^(__unused UserModel *user) {
        completion(YES);
    }
                                    failure:^(__unused NSError *error) {
        completion(NO);
    }
                                  cancelled:^{
        completion(NO);
    }];
}

+ (void)callUser:(UserModel *)user
fromViewController:(UIViewController *)viewController
{
    NSString *phone = [self phoneNumberForUser:user];
    if (phone.length == 0) {
        [PPAlertHelper showInfoIn:viewController
                           title:[Language get:@"No Number" alter:@"No Number"]
                        subtitle:[Language get:@"This user has no phone number"
                                         alter:@"This user has no phone number"]];
        return;
    }
    [AppClasses callPhoneNumber:phone fromViewController:viewController];
}

+ (void)openWhatsAppForUser:(UserModel *)user
         fromViewController:(UIViewController *)viewController
{
    [self openWhatsAppForUser:user
                            ad:nil
           fromViewController:viewController];
}

+ (void)openWhatsAppForUser:(UserModel *)user
                          ad:(PetAd *)ad
         fromViewController:(UIViewController *)viewController
{
    NSString *rawPhone = [self phoneNumberForUser:user];
    NSMutableString *digitsOnly = [NSMutableString string];
    for (NSUInteger index = 0; index < rawPhone.length; index++) {
        unichar character = [rawPhone characterAtIndex:index];
        if ([NSCharacterSet.decimalDigitCharacterSet
             characterIsMember:character]) {
            [digitsOnly appendFormat:@"%C", character];
        }
    }

    if (digitsOnly.length == 0) {
        [PPAlertHelper showInfoIn:viewController
                           title:[Language get:@"No Number" alter:@"No Number"]
                        subtitle:[Language get:@"This user has no phone number"
                                         alter:@"This user has no phone number"]];
        return;
    }

    NSString *message = ad ? [PetAd shareMessageForPetAd:ad] : nil;
    [AppClasses startWhatsAppWith:digitsOnly
                          message:message
               fromViewController:viewController];
}

+ (void)openChatForUser:(UserModel *)user
     fromViewController:(UIViewController *)viewController
             completion:(void (^)(NSError * _Nullable))completion
{
    [self pp_openChatForUser:user
                          ad:nil
          fromViewController:viewController
                  completion:completion];
}

+ (void)openChatForUser:(UserModel *)user
                    ad:(PetAd *)ad
    fromViewController:(UIViewController *)viewController
            completion:(void (^)(NSError * _Nullable))completion
{
    [self pp_openChatForUser:user
                          ad:ad
          fromViewController:viewController
                  completion:completion];
}

+ (void)pp_openChatForUser:(UserModel *)user
                       ad:(nullable PetAd *)ad
       fromViewController:(UIViewController *)viewController
               completion:(void (^)(NSError * _Nullable))completion
{
    UserModel *resolvedUser = user;
    if (resolvedUser.ID.length == 0 && ad.ownerID.length > 0) {
        resolvedUser = [[UserModel alloc] init];
        resolvedUser.ID = ad.ownerID;
        resolvedUser.UserName = ad.ownerName ?: @"";
    }

    if (ad && ad.adID.length == 0) {
        NSError *contextError = [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                                    code:1007
                                                userInfo:@{
            NSLocalizedDescriptionKey:
                [Language get:@"pet_ad_viewer_chat_failed"
                        alter:@"The chat could not be opened."]
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(contextError);
        });
        return;
    }

    if (ad.adID.length > 0) {
        NSString *adOwnerID = [ad.ownerID stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
        NSString *recipientID = [resolvedUser.ID stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
        if (adOwnerID.length == 0 || recipientID.length == 0 || ![adOwnerID isEqualToString:recipientID]) {
            NSError *contextError = [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                                        code:1007
                                                    userInfo:@{
                NSLocalizedDescriptionKey:
                    [Language get:@"pet_ad_viewer_chat_failed"
                            alter:@"The chat could not be opened."]
            }];
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(contextError);
            });
            return;
        }
    }

    UIViewController *presenter = viewController ?: [AppMgr topViewController];

    void (^presentThreadBlock)(ChatThreadModel *) = ^(ChatThreadModel *thread) {
        UIViewController *targetPresenter = presenter ?: [AppMgr topViewController];
        BOOL didRequestPresentation =
            [PPOverlayCoordinator pp_openChatThread:thread
                                       petAdContext:ad
                                             fromVC:targetPresenter];
        if (!didRequestPresentation) {
            targetPresenter = [AppMgr topViewController];
            didRequestPresentation =
                [PPOverlayCoordinator pp_openChatThread:thread
                                           petAdContext:ad
                                                 fromVC:targetPresenter];
        }
        if (!didRequestPresentation) {
            NSError *presentationError =
                [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                    code:1006
                                userInfo:@{
                NSLocalizedDescriptionKey:
                    [Language get:@"pet_ad_viewer_chat_failed"
                           alter:@"The chat could not be opened."]
            }];
            completion(presentationError);
            return;
        }
        completion(nil);
    };

    [ChManager.sharedManager
     createOrGetChatThreadWithUser:resolvedUser
     contextType:(ad.adID.length > 0 ? @"pet_ad" : nil)
     contextID:(ad.adID.length > 0 ? ad.adID : nil)
     completion:^(ChatThreadModel * _Nullable thread,
                  NSError * _Nullable error) {
        if (thread && !error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                presentThreadBlock(thread);
            });
            return;
        }

        NSError *finalError = error ?: [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                                            code:1008
                                                        userInfo:@{
            NSLocalizedDescriptionKey:
                [Language get:@"pet_ad_viewer_chat_failed"
                        alter:@"The chat could not be opened."]
        }];
        NSString *message = [PPFirebaseSessionBridge publicMessageForError:finalError
                                                               fallbackKey:@"pet_ad_viewer_chat_failed"];
        NSMutableDictionary *errorInfo = [@{
            NSLocalizedDescriptionKey: message
        } mutableCopy];
        errorInfo[NSUnderlyingErrorKey] = finalError;
        NSError *publicError = [NSError errorWithDomain:PPPetAdViewerBridgeErrorDomain
                                                    code:1007
                                                userInfo:errorInfo.copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(publicError);
        });
    }];
}

+ (void)openOfficialSupportChatFromViewController:(UIViewController *)viewController
{
    if (!viewController) return;
    [ChManager.sharedManager openSupportChatFromController:viewController];
}

+ (void)openPetAd:(PetAd *)ad
fromViewController:(UIViewController *)viewController
{
    if (!ad || !viewController) return;
    [PPOverlayCoordinator pp_openDetailForObject:ad
                                         fromVC:viewController
                                     routingNav:nil];
}

+ (void)openAccessory:(PetAccessory *)accessory
   fromViewController:(UIViewController *)viewController
{
    AccessViewerVC *viewer = [AccessViewerVC new];
    viewer.accessAds = accessory;
    viewer.hidesBottomBarWhenPushed = YES;

    UIViewController *presenter =
        PPPetAdViewerResolvedPresenter(viewController);
    UINavigationController *existingNavigation =
        presenter.navigationController ?: viewController.navigationController;
    if (existingNavigation) {
        [existingNavigation pushViewController:viewer animated:YES];
    } else {
        PPNavigationController *navigation =
            [[PPNavigationController alloc]
             initWithRootViewController:viewer];
        navigation.modalPresentationStyle = UIModalPresentationFullScreen;
        [presenter presentViewController:navigation
                                animated:YES
                              completion:nil];
    }
}

+ (void)loadImageAtURL:(nullable NSString *)urlString
             completion:(void (^)(UIImage * _Nullable))completion
{
    [PPImageLoaderManager.shared fetchImageWithURL:urlString
                                        completion:^(UIImage * _Nullable image) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(image);
        });
    }];
}

+ (void)prefetchImageURLs:(NSArray<NSString *> *)urlStrings
{
    if (urlStrings.count > 0) {
        [PPImageLoaderManager.shared prefetchURLs:urlStrings];
    }
}

+ (void)playFavoriteFeedback:(BOOL)isFavorite
{
    PPCommerceFeedbackEvent event = isFavorite
        ? PPCommerceFeedbackEventPaymentSuccess
        : PPCommerceFeedbackEventPaymentAction;
    [PPCommerceFeedbackManager.shared playEvent:event];
}

+ (void)setPremiumTabDockHidden:(BOOL)hidden
                       animated:(BOOL)animated
             fromViewController:(UIViewController *)viewController
{
    UITabBarController *tabBarController = viewController.tabBarController;
    SEL selector = @selector(setPremiumTabDockViewHidden:animation:);
    if ([tabBarController respondsToSelector:selector]) {
        [(id)tabBarController setPremiumTabDockViewHidden:hidden
                                                 animation:animated];
    }
}

@end
