//
//  PPBannersManager.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 09/09/2025.
//

#import "PPBannersManager.h"
#import "PPBannerViewModel.h"
#import "MainBannerModel.h"
#import "Language.h"
#import "PPFirebaseSessionBridge.h"
#import <FirebaseAuth/FirebaseAuth.h>
@import FirebaseAuth;

static NSString * const kCachedBannerGroupsKey = @"cachedBannerGroups";
@interface PPBannersManager ()
@property (nonatomic, strong) FIRFirestore *db;
@property (nonatomic, strong) id<FIRListenerRegistration> bannersListener;
@property (nonatomic, copy, readwrite) NSArray<MainBannerModel *> *bannerGroups;
@end

#pragma mark - Home Promo Carousel (V2 HTTP surface)

static NSString * const kPPHomePromoCarouselEndpoint =
    @"https://us-central1-pure-pets-49199.cloudfunctions.net/getMobileContentSurface/marketplace.promoRail";
NSString * const PPHomePromoCarouselErrorDomain = @"PPHomePromoCarousel";
NSNotificationName const PPHomeCampaignProjectionDidChange = @"PPHomeCampaignProjectionDidChange";
NSNotificationName const PPHomeCampaignRevalidationCancelled = @"PPHomeCampaignRevalidationCancelled";
static NSString * const kPPHomePromoCarouselCacheKeyPrefix = @"cachedHomePromoCarouselCards.v3";
static NSString * const kPPHomePromoCarouselSuccessKeyPrefix = @"cachedHomePromoCarouselSuccessAt.v3";
static NSTimeInterval const kPPHomePromoCarouselFreshInterval = 60.0;
static NSUInteger const kPPCampaignEventQueueLimit = 120;
static NSUInteger const kPPCampaignBatchLimit = 30;
static NSTimeInterval const kPPHomePromoCarouselFailureCooldown = 30.0;

@interface PPHomePromoCarouselCard ()
@property (nonatomic, copy) NSString *projectionSession;
@end

static NSString *PPHomePromoAppVersion(void);
static NSString *PPHomePromoPetType = @"";

static NSString *PPHomePromoIdentityKey(void) {
    NSString *uid = [FIRAuth auth].currentUser.uid;
    if (uid.length == 0) return @"";
    return [NSString stringWithFormat:@"%lu.%@.%@.%@.%@", (unsigned long)uid.length, uid,
            Language.isRTL ? @"ar" : @"en", PPHomePromoAppVersion(), PPHomePromoPetType];
}

static NSString * _Nullable PPHomePromoScopedDefaultsKey(NSString *prefix,
                                                          NSString *identityKey) {
    if (prefix.length == 0 || identityKey.length == 0) {
        return nil;
    }
    return [NSString stringWithFormat:@"%@.%@", prefix, identityKey];
}

static NSError *PPHomePromoCooldownError(void) {
    return [NSError errorWithDomain:PPHomePromoCarouselErrorDomain
                               code:PPHomePromoCarouselErrorCooldown
                           userInfo:nil];
}

static NSString *PPHomePromoSafeString(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return (NSString *)value;
    }
    if ([value respondsToSelector:@selector(stringValue)]) {
        return [value stringValue] ?: @"";
    }
    return @"";
}

static BOOL PPHomePromoBoolValue(id value, BOOL defaultValue) {
    if ([value isKindOfClass:NSNull.class] || value == nil) {
        return defaultValue;
    }
    if ([value isKindOfClass:NSNumber.class]) {
        return [value boolValue];
    }
    if ([value isKindOfClass:NSString.class]) {
        NSString *s = [PPHomePromoSafeString(value) lowercaseString];
        if ([s isEqualToString:@"true"] || [s isEqualToString:@"yes"] || [s isEqualToString:@"1"]) return YES;
        if ([s isEqualToString:@"false"] || [s isEqualToString:@"no"] || [s isEqualToString:@"0"]) return NO;
    }
    return defaultValue;
}

static NSInteger PPHomePromoIntegerValue(id value, NSInteger defaultValue) {
    if ([value isKindOfClass:NSNumber.class]) return [value integerValue];
    if ([value isKindOfClass:NSString.class]) return [value integerValue];
    return defaultValue;
}

static PPBannerTextStyle PPHomePromoTextStyleValue(id value, PPBannerTextStyle defaultValue) {
    NSInteger raw = PPHomePromoIntegerValue(value, defaultValue);
    return (raw == PPBannerTextStyleBlack) ? PPBannerTextStyleBlack : PPBannerTextStyleWhite;
}

static NSURL * _Nullable PPHomePromoURLValue(id value) {
    NSString *raw = PPHomePromoSafeString(value);
    if (raw.length == 0) return nil;
    return [NSURL URLWithString:raw];
}

static PPBannerOnTapAction PPHomePromoTapActionValue(id value, PPBannerOnTapAction defaultValue) {
    if ([value isKindOfClass:NSNumber.class]) {
        return (PPBannerOnTapAction)[value integerValue];
    }
    if ([value isKindOfClass:NSString.class]) {
        NSString *s = [PPHomePromoSafeString(value) lowercaseString];
        if ([s isEqualToString:@"ppbannerontapviewaccessory"] || [s isEqualToString:@"viewaccessory"]) {
            return PPBannerOnTapViewAccessory;
        }
        if ([s isEqualToString:@"ppbannerontapviewad"] || [s isEqualToString:@"viewad"]) {
            return PPBannerOnTapViewAd;
        }
        if ([s isEqualToString:@"ppbannerontapopenurl"] || [s isEqualToString:@"openurl"]) {
            return PPBannerOnTapOpenUrl;
        }
        if ([s isEqualToString:@"ppbannerontapcallphonenumber"] || [s isEqualToString:@"callphone"] || [s isEqualToString:@"call"]) {
            return PPBannerOnTapCallPhoneNumber;
        }
        if ([s isEqualToString:@"ppbannerontapwhatsapp"] || [s isEqualToString:@"whatsapp"]) {
            return PPBannerOnTapWhatsApp;
        }
    }
    return defaultValue;
}

static BOOL PPHomePromoApplyResolvedAction(PPHomePromoCarouselCard *card, NSDictionary *action);

static NSString *PPHomePromoLocalizedString(NSString *en, NSString *ar) {
    // Whole-language fallback is resolved once during V2 projection. An empty
    // optional field stays empty instead of borrowing disabled draft copy.
    return Language.isRTL ? ar : en;
}

@implementation PPHomePromoCarouselCard

- (instancetype)init
{
    self = [super init];
    if (self) {
        _projectionIdentity = NSUUID.UUID.UUIDString;
        _cardID = @"";
        _visible = YES;
        _sortOrder = 0;
        _badgeTextEn = @"";
        _badgeTextAr = @"";
        _titleTextEn = @"";
        _titleTextAr = @"";
        _subtitleTextEn = @"";
        _subtitleTextAr = @"";
        _primaryButtonTitleEn = @"";
        _primaryButtonTitleAr = @"";
        _secondaryButtonTitleEn = @"";
        _secondaryButtonTitleAr = @"";
        _hidePrimaryButton = NO;
        _hideSecondaryButton = YES;
        _startColorHex = @"#F6A43A";
        _endColorHex = @"#F08A2A";
        _accentColorHex = @"#FFD08A";
        _textStyle = PPBannerTextStyleWhite;
        _cardTapAction = PPBannerOnTapOpenUrl;
        _cardTapValue = @"";
        _primaryButtonTapAction = PPBannerOnTapOpenUrl;
        _primaryButtonTapValue = @"";
        _secondaryButtonTapAction = PPBannerOnTapOpenUrl;
        _secondaryButtonTapValue = @"";
        _autoScrollInterval = 4.8;
        _loopEnabled = YES;
        _resolvedAction = @{};
        _accessibilityLabelEn = _accessibilityLabelAr = @"";
        _altTextEn = _altTextAr = @"";
    }
    return self;
}

- (instancetype)initWithDictionary:(NSDictionary *)dict documentID:(NSString *)documentID
{
    self = [self init];
    if (!self) return nil;

    if (![dict isKindOfClass:NSDictionary.class]) {
        return self;
    }

    _cardID = [PPHomePromoSafeString(dict[@"id"]) copy];
    if (_cardID.length == 0) {
        _cardID = [PPHomePromoSafeString(dict[@"CardID"]) copy];
    }
    if (_cardID.length == 0) {
        _cardID = [PPHomePromoSafeString(dict[@"ChildsPannerID"] ?: dict[@"ChildBannerID"] ?: dict[@"bannerID"]) copy];
    }
    if (_cardID.length == 0) {
        _cardID = [PPHomePromoSafeString(documentID) copy];
    }

    _visible = PPHomePromoBoolValue(dict[@"visible"], YES);
    if (dict[@"isVisible"] != nil) {
        _visible = PPHomePromoBoolValue(dict[@"isVisible"], _visible);
    }

    _sortOrder = PPHomePromoIntegerValue(dict[@"sortOrder"], 0);
    if (dict[@"SortOrder"] != nil) {
        _sortOrder = PPHomePromoIntegerValue(dict[@"SortOrder"], _sortOrder);
    }

    _badgeTextEn = [PPHomePromoSafeString(dict[@"badgeTextEn"] ?: dict[@"tagTextEn"] ?: dict[@"badgeText"]) copy];
    _badgeTextAr = [PPHomePromoSafeString(dict[@"badgeTextAr"] ?: dict[@"tagTextAr"]) copy];

    _titleTextEn = [PPHomePromoSafeString(dict[@"titleTextEn"] ?: dict[@"titleEn"] ?: dict[@"title"]) copy];
    _titleTextAr = [PPHomePromoSafeString(dict[@"titleTextAr"] ?: dict[@"titleAr"]) copy];

    _subtitleTextEn = [PPHomePromoSafeString(dict[@"subtitleTextEn"] ?: dict[@"descTextEn"] ?: dict[@"subtitle"]) copy];
    _subtitleTextAr = [PPHomePromoSafeString(dict[@"subtitleTextAr"] ?: dict[@"descTextAr"]) copy];

    _primaryButtonTitleEn = [PPHomePromoSafeString(dict[@"primaryButtonTitleEn"] ?: dict[@"buttonTitleEn"] ?: dict[@"primaryButtonTitle"]) copy];
    _primaryButtonTitleAr = [PPHomePromoSafeString(dict[@"primaryButtonTitleAr"] ?: dict[@"buttonTitleAr"]) copy];
    _secondaryButtonTitleEn = [PPHomePromoSafeString(dict[@"secondaryButtonTitleEn"] ?: dict[@"secondaryTitleEn"] ?: dict[@"secondaryButtonTitle"]) copy];
    _secondaryButtonTitleAr = [PPHomePromoSafeString(dict[@"secondaryButtonTitleAr"] ?: dict[@"secondaryTitleAr"]) copy];

    _hidePrimaryButton = PPHomePromoBoolValue(dict[@"hidePrimaryButton"], NO);
    if (dict[@"showPrimaryButton"] != nil) {
        _hidePrimaryButton = !PPHomePromoBoolValue(dict[@"showPrimaryButton"], YES);
    }

    _hideSecondaryButton = PPHomePromoBoolValue(dict[@"hideSecondaryButton"], YES);
    if (dict[@"showSecondaryButton"] != nil) {
        _hideSecondaryButton = !PPHomePromoBoolValue(dict[@"showSecondaryButton"], NO);
    }

    NSURL *imageURL = PPHomePromoURLValue(dict[@"productImageURL"]);
    if (!imageURL) imageURL = PPHomePromoURLValue(dict[@"characterImageURL"]);
    if (!imageURL) imageURL = PPHomePromoURLValue(dict[@"foregroundImageURL"]);
    if (!imageURL) imageURL = PPHomePromoURLValue(dict[@"sampleImageURL"]);
    if (!imageURL) imageURL = PPHomePromoURLValue(dict[@"badgeImageURL"]);
    _characterImageURL = [imageURL copy];
    _backgroundImageURL = [PPHomePromoURLValue(dict[@"backgroundImageURL"]) copy];

    _startColorHex = PPHomePromoSafeString(dict[@"startColorHex"] ?: dict[@"backgroundStartColorHex"] ?: dict[@"gradientStartHex"]);
    if (_startColorHex.length == 0) _startColorHex = @"#F6A43A";
    _endColorHex = PPHomePromoSafeString(dict[@"endColorHex"] ?: dict[@"backgroundEndColorHex"] ?: dict[@"gradientEndHex"]);
    if (_endColorHex.length == 0) _endColorHex = @"#F08A2A";
    _accentColorHex = PPHomePromoSafeString(dict[@"accentColorHex"] ?: dict[@"shapeColorHex"]);
    if (_accentColorHex.length == 0) _accentColorHex = @"#75666B";
    _textStyle = PPHomePromoTextStyleValue(dict[@"pannerTextStyle"] ?: dict[@"textStyle"] ?: dict[@"bannerTextStyle"],
                                           _textStyle);

    _cardTapAction = PPHomePromoTapActionValue(dict[@"cardTapAction"], _cardTapAction);
    if (dict[@"pannerOnTapAction"] != nil) {
        _cardTapAction = PPHomePromoTapActionValue(dict[@"pannerOnTapAction"], _cardTapAction);
    }
    _cardTapValue = [PPHomePromoSafeString(dict[@"cardTapValue"] ?: dict[@"pannerOnTapValue"] ?: dict[@"onTapValue"]) copy];

    _primaryButtonTapAction = PPHomePromoTapActionValue(dict[@"primaryButtonTapAction"], _cardTapAction);
    _primaryButtonTapValue = [PPHomePromoSafeString(dict[@"primaryButtonTapValue"] ?: dict[@"buttonTapValue"]) copy];
    if (_primaryButtonTapValue.length == 0) {
        _primaryButtonTapValue = [_cardTapValue copy];
    }

    _secondaryButtonTapAction = PPHomePromoTapActionValue(dict[@"secondaryButtonTapAction"], _cardTapAction);
    _secondaryButtonTapValue = [PPHomePromoSafeString(dict[@"secondaryButtonTapValue"]) copy];
    if (_secondaryButtonTapValue.length == 0) {
        _secondaryButtonTapValue = [_cardTapValue copy];
    }

    // PPBannerOnTapViewAccessory requires a non-empty value (accessory ID).
    // If the value is empty, fall back to PPBannerOnTapOpenUrl so taps never
    // navigate to a non-existent accessory.
    if (_cardTapAction == PPBannerOnTapViewAccessory && _cardTapValue.length == 0) {
        _cardTapAction = PPBannerOnTapOpenUrl;
    }
    if (_primaryButtonTapAction == PPBannerOnTapViewAccessory && _primaryButtonTapValue.length == 0) {
        _primaryButtonTapAction = PPBannerOnTapOpenUrl;
    }
    if (_secondaryButtonTapAction == PPBannerOnTapViewAccessory && _secondaryButtonTapValue.length == 0) {
        _secondaryButtonTapAction = PPBannerOnTapOpenUrl;
    }

    id interval = dict[@"autoScrollInterval"];
    if ([interval respondsToSelector:@selector(doubleValue)]) {
        _autoScrollInterval = [interval doubleValue] > 0 ? MAX(2.0, [interval doubleValue]) : 0;
    }
    _loopEnabled = PPHomePromoBoolValue(dict[@"loopEnabled"], YES);
    _revision = PPHomePromoIntegerValue(dict[@"revision"], 0);
    _startsAt = [dict[@"startsAt"] isKindOfClass:NSDate.class] ? dict[@"startsAt"] : nil;
    _endsAt = [dict[@"endsAt"] isKindOfClass:NSDate.class] ? dict[@"endsAt"] : nil;
    _altTextEn = [PPHomePromoSafeString(dict[@"altTextEn"]) copy];
    _altTextAr = [PPHomePromoSafeString(dict[@"altTextAr"]) copy];
    _accessibilityLabelEn = [PPHomePromoSafeString(dict[@"accessibilityLabelEn"]) copy];
    _accessibilityLabelAr = [PPHomePromoSafeString(dict[@"accessibilityLabelAr"]) copy];
    if ([dict[@"resolvedAction"] isKindOfClass:NSDictionary.class]) {
        PPHomePromoApplyResolvedAction(self, dict[@"resolvedAction"]);
    }
    return self;
}

- (NSDictionary *)toDictionary
{
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"id"] = PPHomePromoSafeString(self.cardID);
    d[@"visible"] = @(self.visible);
    d[@"sortOrder"] = @(self.sortOrder);
    d[@"badgeTextEn"] = PPHomePromoSafeString(self.badgeTextEn);
    d[@"badgeTextAr"] = PPHomePromoSafeString(self.badgeTextAr);
    d[@"titleTextEn"] = PPHomePromoSafeString(self.titleTextEn);
    d[@"titleTextAr"] = PPHomePromoSafeString(self.titleTextAr);
    d[@"subtitleTextEn"] = PPHomePromoSafeString(self.subtitleTextEn);
    d[@"subtitleTextAr"] = PPHomePromoSafeString(self.subtitleTextAr);
    d[@"primaryButtonTitleEn"] = PPHomePromoSafeString(self.primaryButtonTitleEn);
    d[@"primaryButtonTitleAr"] = PPHomePromoSafeString(self.primaryButtonTitleAr);
    d[@"secondaryButtonTitleEn"] = PPHomePromoSafeString(self.secondaryButtonTitleEn);
    d[@"secondaryButtonTitleAr"] = PPHomePromoSafeString(self.secondaryButtonTitleAr);
    d[@"hidePrimaryButton"] = @(self.hidePrimaryButton);
    d[@"hideSecondaryButton"] = @(self.hideSecondaryButton);
    d[@"productImageURL"] = self.productImageURL.absoluteString ?: @"";
    d[@"characterImageURL"] = self.characterImageURL.absoluteString ?: @"";
    d[@"backgroundImageURL"] = self.backgroundImageURL.absoluteString ?: @"";
    d[@"startColorHex"] = PPHomePromoSafeString(self.startColorHex);
    d[@"endColorHex"] = PPHomePromoSafeString(self.endColorHex);
    d[@"accentColorHex"] = PPHomePromoSafeString(self.accentColorHex);
    d[@"pannerTextStyle"] = @(self.textStyle);
    d[@"cardTapAction"] = @(self.cardTapAction);
    d[@"cardTapValue"] = PPHomePromoSafeString(self.cardTapValue);
    d[@"primaryButtonTapAction"] = @(self.primaryButtonTapAction);
    d[@"primaryButtonTapValue"] = PPHomePromoSafeString(self.primaryButtonTapValue);
    d[@"secondaryButtonTapAction"] = @(self.secondaryButtonTapAction);
    d[@"secondaryButtonTapValue"] = PPHomePromoSafeString(self.secondaryButtonTapValue);
    d[@"autoScrollInterval"] = @(self.autoScrollInterval);
    d[@"loopEnabled"] = @(self.loopEnabled);
    d[@"revision"] = @(self.revision);
    d[@"startsAt"] = self.startsAt;
    d[@"endsAt"] = self.endsAt;
    d[@"resolvedAction"] = self.resolvedAction;
    d[@"altTextEn"] = self.altTextEn;
    d[@"altTextAr"] = self.altTextAr;
    d[@"accessibilityLabelEn"] = self.accessibilityLabelEn;
    d[@"accessibilityLabelAr"] = self.accessibilityLabelAr;
    return d;
}

- (NSURL *)productImageURL
{
    return self.characterImageURL;
}

- (void)setProductImageURL:(NSURL *)productImageURL
{
    self.characterImageURL = productImageURL;
}

- (NSString *)localizedBadgeText { return PPHomePromoLocalizedString(self.badgeTextEn, self.badgeTextAr); }
- (NSString *)localizedTitleText { return PPHomePromoLocalizedString(self.titleTextEn, self.titleTextAr); }
- (NSString *)localizedSubtitleText { return PPHomePromoLocalizedString(self.subtitleTextEn, self.subtitleTextAr); }
- (NSString *)localizedPrimaryButtonTitle { return PPHomePromoLocalizedString(self.primaryButtonTitleEn, self.primaryButtonTitleAr); }
- (NSString *)localizedSecondaryButtonTitle { return PPHomePromoLocalizedString(self.secondaryButtonTitleEn, self.secondaryButtonTitleAr); }

- (NSString *)localizedAccessibilityLabel { return PPHomePromoLocalizedString(self.accessibilityLabelEn, self.accessibilityLabelAr); }
- (NSString *)localizedAltText { return PPHomePromoLocalizedString(self.altTextEn, self.altTextAr); }

- (BOOL)isInWindow
{
    NSDate *now = NSDate.date;
    return (!self.startsAt || [self.startsAt compare:now] != NSOrderedDescending) &&
           (!self.endsAt || [self.endsAt compare:now] == NSOrderedDescending);
}

- (BOOL)showsPrimaryButton
{
    return !self.hidePrimaryButton && [self localizedPrimaryButtonTitle].length > 0;
}

- (BOOL)showsSecondaryButton
{
    return !self.hideSecondaryButton && [self localizedSecondaryButtonTitle].length > 0;
}

@end

static NSDictionary *PPHomePromoDictionaryValue(id value)
{
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

static NSString *PPHomePromoLocalizedContentValue(NSDictionary *content,
                                                  NSString *locale,
                                                  NSString *key)
{
    NSDictionary *localized = PPHomePromoDictionaryValue(content[locale]);
    if (!PPHomePromoSafeString(localized[@"title"]).length) {
        NSString *fallback = [locale isEqualToString:@"ar"] ? @"en" : @"ar";
        localized = PPHomePromoDictionaryValue(content[fallback]);
    }
    return PPHomePromoSafeString(localized[key]);
}

static NSString *PPHomePromoAppVersion(void)
{
    NSString *version = PPHomePromoSafeString(
        [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"]);
    if (version.length == 0) {
        version = PPHomePromoSafeString(
            [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleVersion"]);
    }
    return version.length > 0 ? version : @"0.0.0";
}

static NSURL *PPHomePromoRequestURL(void)
{
    NSURLComponents *components =
        [NSURLComponents componentsWithString:kPPHomePromoCarouselEndpoint];
    if (!components) {
        return nil;
    }

    NSString *locale = Language.isRTL ? @"ar" : @"en";
    NSMutableArray *query = [@[
        [NSURLQueryItem queryItemWithName:@"locale" value:locale],
        [NSURLQueryItem queryItemWithName:@"platform" value:@"ios"],
        [NSURLQueryItem queryItemWithName:@"appVersion" value:PPHomePromoAppVersion()],
        [NSURLQueryItem queryItemWithName:@"collectionItems" value:@"1"],
    ] mutableCopy];
    if (PPHomePromoPetType.length > 0) {
        [query addObject:[NSURLQueryItem queryItemWithName:@"petType" value:PPHomePromoPetType]];
    }
    components.queryItems = query;
    return components.URL;
}

static BOOL PPHomePromoIsHTTPSURL(NSString *value)
{
    if (value.length == 0 || value.length > 4096) return NO;
    NSURL *url = [NSURL URLWithString:value];
    return [url.scheme.lowercaseString isEqualToString:@"https"] &&
        url.host.length > 0 && !url.user && !url.password;
}

static NSDate *PPHomePromoDate(id value)
{
    if (![value isKindOfClass:NSString.class]) return nil;
    static NSISO8601DateFormatter *milliseconds;
    static NSISO8601DateFormatter *seconds;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        milliseconds = [NSISO8601DateFormatter new];
        milliseconds.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        seconds = [NSISO8601DateFormatter new];
    });
    return [milliseconds dateFromString:value] ?: [seconds dateFromString:value];
}

static BOOL PPHomePromoIsTarget(NSString *value)
{
    return value.length >= 3 && value.length <= 128 &&
        [value rangeOfString:@"^[a-zA-Z0-9][a-zA-Z0-9:_-]*$" options:NSRegularExpressionSearch].location == 0;
}

// Only persist fields that are both safe to round-trip through user defaults
// and used by a supported destination. Validate cached actions on read as well.
static BOOL PPHomePromoApplyResolvedAction(PPHomePromoCarouselCard *card,
                                            NSDictionary *action)
{
    NSString *type = PPHomePromoSafeString(action[@"type"]);
    NSString *value = @"";
    PPBannerOnTapAction legacyAction = PPBannerOnTapOpenUrl;
    NSDictionary *route = nil;
    NSArray *details = @[@"ad", @"product", @"accessory", @"service"];

    if ([type isEqualToString:@"web"]) {
        value = PPHomePromoSafeString(action[@"url"]);
        if (PPHomePromoIsHTTPSURL(value)) route = @{@"type":type, @"url":value};
    } else if ([type isEqualToString:@"appLink"]) {
        NSString *link = PPHomePromoSafeString(action[@"universalLink"]);
        NSString *fallback = PPHomePromoSafeString(action[@"fallbackUrl"]);
        if (PPHomePromoIsHTTPSURL(fallback)) {
            value = PPHomePromoIsHTTPSURL(link) ? link : @"";
            route = @{@"type":type, @"universalLink":value, @"fallbackUrl":fallback};
        }
    } else if ([type isEqualToString:@"whatsapp"]) {
        value = PPHomePromoSafeString(action[@"phoneNumber"]);
        NSString *message = PPHomePromoSafeString(action[@"message"]);
        if ([value rangeOfString:@"^[+][1-9][0-9]{7,14}$" options:NSRegularExpressionSearch].location == 0 &&
            message.length > 0 && message.length <= 400) {
            route = @{@"type":type, @"phoneNumber":value, @"message":message};
            legacyAction = PPBannerOnTapWhatsApp;
        }
    } else if ([type isEqualToString:@"screen"]) {
        value = PPHomePromoSafeString(action[@"screenKey"]);
        if ([@[@"pureLens", @"marketplace", @"offers", @"services", @"petProfiles", @"savedItems"] containsObject:value]) {
            route = @{@"type":type, @"screenKey":value};
        }
    } else if ([details containsObject:type] || [type isEqualToString:@"category"]) {
        value = PPHomePromoSafeString(action[@"targetId"]);
        BOOL numericCategory = [type isEqualToString:@"category"] &&
            [value rangeOfString:@"^[0-9]{1,2}$" options:NSRegularExpressionSearch].location == 0;
        if (numericCategory || PPHomePromoIsTarget(value)) {
            route = @{@"type":type, @"targetId":value};
            if ([type isEqualToString:@"ad"]) legacyAction = PPBannerOnTapViewAd;
            else if (![type isEqualToString:@"service"]) legacyAction = PPBannerOnTapViewAccessory;
        }
    } else if ([type isEqualToString:@"collection"]) {
        value = PPHomePromoSafeString(action[@"targetId"]);
        NSMutableArray *items = [NSMutableArray array];
        for (id item in [action[@"items"] isKindOfClass:NSArray.class] ? action[@"items"] : @[]) {
            NSDictionary *raw = PPHomePromoDictionaryValue(item);
            NSString *itemType = PPHomePromoSafeString(raw[@"type"]);
            NSString *itemID = PPHomePromoSafeString(raw[@"targetId"]);
            if (![details containsObject:itemType] || !PPHomePromoIsTarget(itemID)) continue;
            [items addObject:@{@"type":itemType, @"targetId":itemID,
                               @"titleAr":PPHomePromoSafeString(raw[@"titleAr"]),
                               @"titleEn":PPHomePromoSafeString(raw[@"titleEn"])}];
            if (items.count == 20) break;
        }
        if (items.count > 0 && PPHomePromoIsTarget(value)) {
            route = @{@"type":type, @"targetId":value, @"items":items.copy};
        }
    }

    BOOL supported = route != nil;
    card.resolvedAction = route ?: @{};
    card.cardTapAction = supported ? legacyAction : PPBannerOnTapOpenUrl;
    card.cardTapValue = supported ? value : @"";
    card.primaryButtonTapAction = card.cardTapAction;
    card.primaryButtonTapValue = card.cardTapValue;
    card.hidePrimaryButton = !supported ||
        (card.primaryButtonTitleEn.length == 0 && card.primaryButtonTitleAr.length == 0);
    card.secondaryButtonTapAction = PPBannerOnTapOpenUrl;
    card.secondaryButtonTapValue = @"";
    card.hideSecondaryButton = YES;
    return supported;
}

static PPHomePromoCarouselCard *PPHomePromoCardFromRemoteDictionary(NSDictionary *rawCard,
                                                                     NSDictionary *surface)
{
    NSDictionary *content = PPHomePromoDictionaryValue(rawCard[@"content"]);
    NSString *titleEn = PPHomePromoLocalizedContentValue(content, @"en", @"title");
    NSString *titleAr = PPHomePromoLocalizedContentValue(content, @"ar", @"title");
    if (titleEn.length == 0 && titleAr.length == 0) {
        return nil;
    }

    PPHomePromoCarouselCard *card = [PPHomePromoCarouselCard new];
    card.cardID = PPHomePromoSafeString(rawCard[@"id"]);
    if (card.cardID.length == 0) return nil;
    card.revision = PPHomePromoIntegerValue(rawCard[@"revision"], 0);
    card.startsAt = PPHomePromoDate(rawCard[@"startsAt"]);
    card.endsAt = PPHomePromoDate(rawCard[@"endsAt"]);
    if ((rawCard[@"startsAt"] && rawCard[@"startsAt"] != NSNull.null && !card.startsAt) ||
        (rawCard[@"endsAt"] && rawCard[@"endsAt"] != NSNull.null && !card.endsAt)) return nil;
    card.accessibilityLabelEn = PPHomePromoLocalizedContentValue(content, @"en", @"accessibilityLabel");
    card.accessibilityLabelAr = PPHomePromoLocalizedContentValue(content, @"ar", @"accessibilityLabel");
    card.visible = YES;
    card.sortOrder = MAX(0, PPHomePromoIntegerValue(rawCard[@"position"], 0));
    card.badgeTextEn = PPHomePromoLocalizedContentValue(content, @"en", @"eyebrow");
    card.badgeTextAr = PPHomePromoLocalizedContentValue(content, @"ar", @"eyebrow");
    card.titleTextEn = titleEn;
    card.titleTextAr = titleAr;
    card.subtitleTextEn = PPHomePromoLocalizedContentValue(content, @"en", @"subtitle");
    card.subtitleTextAr = PPHomePromoLocalizedContentValue(content, @"ar", @"subtitle");
    card.primaryButtonTitleEn = PPHomePromoLocalizedContentValue(content, @"en", @"cta");
    card.primaryButtonTitleAr = PPHomePromoLocalizedContentValue(content, @"ar", @"cta");

    NSDictionary *media = PPHomePromoDictionaryValue(rawCard[@"media"]);
    NSDictionary *alt = PPHomePromoDictionaryValue(media[@"alt"]);
    BOOL hasEnglish = PPHomePromoSafeString(PPHomePromoDictionaryValue(content[@"en"])[@"title"]).length > 0;
    BOOL hasArabic = PPHomePromoSafeString(PPHomePromoDictionaryValue(content[@"ar"])[@"title"]).length > 0;
    card.altTextEn = PPHomePromoSafeString(alt[hasEnglish ? @"en" : @"ar"]);
    card.altTextAr = PPHomePromoSafeString(alt[hasArabic ? @"ar" : @"en"]);
    NSString *imageURLString = PPHomePromoSafeString(media[@"imageUrl"]);
    if (PPHomePromoIsHTTPSURL(imageURLString)) {
        card.characterImageURL = [NSURL URLWithString:imageURLString];
    }

    id interval = surface[@"autoAdvanceSeconds"];
    NSTimeInterval autoAdvance = [interval respondsToSelector:@selector(doubleValue)] ? [interval doubleValue] : 6.0;
    card.autoScrollInterval = autoAdvance == 0 ? 0 : MAX(2.0, autoAdvance);
    card.loopEnabled = PPHomePromoBoolValue(surface[@"loopEnabled"], YES);
    PPHomePromoApplyResolvedAction(card,
                                   PPHomePromoDictionaryValue(rawCard[@"action"]));
    return card;
}

@interface PPHomePromoCarouselManager ()
@property (nonatomic, strong, nullable) NSURLSessionDataTask *contentTask;
@property (nonatomic, assign) NSUInteger requestGeneration;
@property (nonatomic, assign) BOOL requestInFlight;
@property (nonatomic, assign) BOOL hasLoadedProjection;
@property (nonatomic, assign) NSUInteger deliveryEpoch;
@property (nonatomic, assign) NSTimeInterval retryNotBefore;
@property (nonatomic, assign) NSTimeInterval lastSuccessfulFetchAt;
@property (nonatomic, assign) NSTimeInterval validUntil;
@property (nonatomic, copy) NSString *analyticsSessionID;
@property (nonatomic, strong) NSMutableSet<NSString *> *impressions;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *pendingEvents;
@property (nonatomic, assign) NSTimeInterval nextBatchAt;
@property (nonatomic, assign) BOOL batchScheduled;
@property (nonatomic, assign) BOOL batchSending;
@property (nonatomic, assign) NSUInteger batchCount;
@property (nonatomic, assign) NSUInteger batchRetries;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *eventTask;
@property (nonatomic, copy) NSString *identityKey;
@property (nonatomic, strong) NSMutableArray *pendingCompletions;
@property (nonatomic, copy, nullable) NSString *etag;
@property (nonatomic, copy, readwrite) NSArray<PPHomePromoCarouselCard *> *cards;

- (void)synchronizeIdentityContext;
- (void)flushCampaignEvents;
- (void)recordSuccessfulFetch;
- (void)recordFailedFetch;
- (void)enqueueCompletion:(void (^)(NSArray<PPHomePromoCarouselCard *> * _Nullable cards,
                                    NSError * _Nullable error))completion;
- (void)completePendingWithCards:(NSArray<PPHomePromoCarouselCard *> * _Nullable)cards
                           error:(NSError * _Nullable)error;
- (NSArray<PPHomePromoCarouselCard *> *)cardsFromRemotePayload:(NSDictionary *)payload;
- (void)fetchRemoteCardsWithCompletion:(void (^)(NSArray<PPHomePromoCarouselCard *> * _Nullable cards,
                                                 NSError * _Nullable error))completion;
@end

@implementation PPHomePromoCarouselManager

+ (instancetype)sharedManager
{
    static PPHomePromoCarouselManager *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[PPHomePromoCarouselManager alloc] initPrivate];
    });
    return instance;
}

- (instancetype)initPrivate
{
    self = [super init];
    if (self) {
        _cards = @[];
        _identityKey = @"";
        _pendingCompletions = [NSMutableArray array];
        _requestGeneration = 0;
        _requestInFlight = NO;
        _retryNotBefore = 0.0;
        _lastSuccessfulFetchAt = 0.0;
    }
    return self;
}

- (instancetype)init
{
    @throw [NSException exceptionWithName:@"Singleton"
                                   reason:@"Use +[PPHomePromoCarouselManager sharedManager]."
                                 userInfo:nil];
    return nil;
}

- (void)cancelPendingRequests
{
    // Old projection callbacks must never reach a different user, language or pet.
    // A presenter can still release its loading state without receiving old data.
    [self.pendingCompletions removeAllObjects];
    [NSNotificationCenter.defaultCenter postNotificationName:PPHomeCampaignRevalidationCancelled object:self];
}

- (void)synchronizeIdentityContext
{
    NSString *currentIdentityKey = PPHomePromoIdentityKey();
    if ([self.identityKey isEqualToString:currentIdentityKey]) {
        return;
    }

    self.requestGeneration += 1;
    [self.contentTask cancel];
    self.contentTask = nil;
    self.requestInFlight = NO;
    [self cancelPendingRequests];
    self.retryNotBefore = 0.0;
    self.etag = nil;
    self.deliveryEpoch += 1;
    self.hasLoadedProjection = NO;
    self.cards = @[];
    self.identityKey = currentIdentityKey;
    self.analyticsSessionID = NSUUID.UUID.UUIDString;
    self.impressions = [NSMutableSet set];
    self.pendingEvents = [NSMutableArray array];
    [self.eventTask cancel];
    self.eventTask = nil;
    self.batchSending = NO;
    self.batchScheduled = NO;
    self.batchCount = 0;
    self.batchRetries = 0;
    self.nextBatchAt = 0;

    NSString *successKey = PPHomePromoScopedDefaultsKey(
        kPPHomePromoCarouselSuccessKeyPrefix,
        self.identityKey);
    self.lastSuccessfulFetchAt = successKey.length > 0
        ? [[NSUserDefaults standardUserDefaults] doubleForKey:successKey]
        : 0.0;
    self.validUntil = successKey.length > 0
        ? [[NSUserDefaults standardUserDefaults] doubleForKey:[successKey stringByAppendingString:@".validUntil"]]
        : 0.0;
    // A previous release could have persisted a 15-minute freshness window.
    self.validUntil = MIN(self.validUntil, self.lastSuccessfulFetchAt + kPPHomePromoCarouselFreshInterval);
}

- (BOOL)updatePetType:(NSString *)petType
{
    NSString *previous = self.identityKey;
    PPHomePromoPetType = petType.length <= 80 ? [petType copy] ?: @"" : @"";
    [self synchronizeIdentityContext];
    return ![previous isEqualToString:self.identityKey];
}

- (NSTimeInterval)nextRefreshDelay
{
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSTimeInterval deadline = self.retryNotBefore > now ? self.retryNotBefore : self.validUntil;
    for (PPHomePromoCarouselCard *card in self.cards) {
        NSTimeInterval end = card.endsAt.timeIntervalSince1970;
        if (end > now) deadline = MIN(deadline, end);
    }
    // A fractional final second can arrive with a zero TTL. Always mark the
    // cache stale immediately but avoid repeatedly arming a zero-delay timer.
    return MAX(0.25, deadline - now);
}

- (BOOL)isCurrentCard:(PPHomePromoCarouselCard *)card
{
    if (!card.isInWindow || !card.visible || self.identityKey.length == 0 ||
        ![card.projectionSession isEqualToString:self.analyticsSessionID] ||
        self.validUntil <= NSDate.date.timeIntervalSince1970 ||
        ![self.identityKey isEqualToString:PPHomePromoIdentityKey()]) return NO;
    for (PPHomePromoCarouselCard *item in self.cards) {
        if ([item.cardID isEqualToString:card.cardID] && item.revision == card.revision &&
            [item.resolvedAction isEqual:card.resolvedAction] && item.isInWindow) return YES;
    }
    return NO;
}

// A denied read or event invalidates the entire projection for this identity.
// A previous cache, ETag or delayed request must not revive its actions.
- (void)discardDeniedProjection
{
    self.deliveryEpoch++;
    self.requestGeneration++;
    [self.contentTask cancel];
    self.contentTask = nil;
    self.requestInFlight = NO;
    self.cards = @[];
    self.etag = nil;
    self.hasLoadedProjection = YES;
    self.validUntil = 0;
    self.lastSuccessfulFetchAt = 0;
    [self recordFailedFetch];
    NSString *key = PPHomePromoScopedDefaultsKey(kPPHomePromoCarouselSuccessKeyPrefix, self.identityKey);
    if (key.length) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
        [NSUserDefaults.standardUserDefaults removeObjectForKey:[key stringByAppendingString:@".validUntil"]];
    }
    [self saveCardsToCache];
    [self.eventTask cancel];
    self.eventTask = nil;
    self.analyticsSessionID = NSUUID.UUID.UUIDString;
    [self.pendingEvents removeAllObjects];
    [self.impressions removeAllObjects];
    self.batchSending = NO;
    self.batchScheduled = NO;
    self.batchCount = 0;
    self.batchRetries = 0;
    self.nextBatchAt = 0;
    [NSNotificationCenter.defaultCenter postNotificationName:PPHomeCampaignProjectionDidChange object:self];
}

- (void)revalidateCard:(PPHomePromoCarouselCard *)card completion:(void (^)(BOOL))completion
{
    [self synchronizeIdentityContext];
    if (![self isCurrentCard:card]) { completion(NO); return; }
    // A read started before this tap may predate a pause or domain change.
    // Wait for it, then issue a new conditional GET even within the cache TTL.
    __weak typeof(self) weakSelf = self;
    if (self.requestInFlight) {
        NSUInteger epoch = self.deliveryEpoch;
        [self enqueueCompletion:^(NSArray<PPHomePromoCarouselCard *> *cards, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (weakSelf.deliveryEpoch != epoch || error || ![weakSelf isCurrentCard:card]) {
                    completion(NO);
                    return;
                }
                [weakSelf revalidateCard:card completion:completion];
            });
        }];
        return;
    }
    NSString *session = self.analyticsSessionID;
    NSArray *previous = self.cards;
    [self fetchOnceWithCompletion:^(NSArray<PPHomePromoCarouselCard *> *cards, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (error || !cards || ![session isEqualToString:self.analyticsSessionID]) {
            completion(NO);
            return;
        }
        // A 304 reuses the same cards. Keep the carousel on the tapped item.
        if (![previous isEqualToArray:cards]) {
            [NSNotificationCenter.defaultCenter postNotificationName:PPHomeCampaignProjectionDidChange object:self];
        }
        completion([self isCurrentCard:card]);
    }];
}

- (void)recordSuccessfulFetch
{
    for (PPHomePromoCarouselCard *card in self.cards) card.projectionSession = self.analyticsSessionID;
    self.hasLoadedProjection = YES;
    self.lastSuccessfulFetchAt = NSDate.date.timeIntervalSince1970;
    self.retryNotBefore = 0.0;
    NSString *successKey = PPHomePromoScopedDefaultsKey(
        kPPHomePromoCarouselSuccessKeyPrefix,
        self.identityKey);
    if (successKey.length > 0) {
        [[NSUserDefaults standardUserDefaults] setDouble:self.lastSuccessfulFetchAt
                                                  forKey:successKey];
        [[NSUserDefaults standardUserDefaults] setDouble:self.validUntil
                                                  forKey:[successKey stringByAppendingString:@".validUntil"]];
    }
}

- (void)recordFailedFetch
{
    self.retryNotBefore = NSDate.date.timeIntervalSince1970 +
        kPPHomePromoCarouselFailureCooldown;
}

- (void)enqueueCompletion:(void (^)(NSArray<PPHomePromoCarouselCard *> * _Nullable cards,
                                    NSError * _Nullable error))completion
{
    if (completion) {
        [self.pendingCompletions addObject:[completion copy]];
    }
}

- (void)completePendingWithCards:(NSArray<PPHomePromoCarouselCard *> * _Nullable)cards
                           error:(NSError * _Nullable)error
{
    NSArray *pending = self.pendingCompletions.copy;
    [self.pendingCompletions removeAllObjects];
    BOOL didDeliverOwningError = NO;
    for (id candidate in pending) {
        void (^completion)(NSArray<PPHomePromoCarouselCard *> * _Nullable,
                           NSError * _Nullable) = candidate;
        if (!completion) {
            continue;
        }
        if (error && didDeliverOwningError) {
            completion(nil, PPHomePromoCooldownError());
        } else {
            completion(cards, error);
            didDeliverOwningError = error != nil;
        }
    }
}

- (NSArray<PPHomePromoCarouselCard *> *)loadCardsFromCache
{
    [self synchronizeIdentityContext];
    NSString *cacheKey = PPHomePromoScopedDefaultsKey(
        kPPHomePromoCarouselCacheKeyPrefix,
        self.identityKey);
    if (cacheKey.length == 0) {
        return @[];
    }

    NSArray *raw = [[NSUserDefaults standardUserDefaults] objectForKey:cacheKey];
    if (![raw isKindOfClass:NSArray.class]) return @[];

    NSMutableArray<PPHomePromoCarouselCard *> *out = [NSMutableArray arrayWithCapacity:raw.count];
    for (NSDictionary *dict in raw) {
        if (![dict isKindOfClass:NSDictionary.class]) continue;
        PPHomePromoCarouselCard *card = [[PPHomePromoCarouselCard alloc] initWithDictionary:dict documentID:nil];
        if (card) {
            card.projectionSession = self.analyticsSessionID;
            [out addObject:card];
        }
    }
    return [self sortedVisibleCardsFromArray:out];
}

- (void)saveCardsToCache
{
    NSString *cacheKey = PPHomePromoScopedDefaultsKey(
        kPPHomePromoCarouselCacheKeyPrefix,
        self.identityKey);
    if (cacheKey.length == 0) {
        return;
    }

    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:self.cards.count];
    for (PPHomePromoCarouselCard *card in self.cards) {
        [arr addObject:[card toDictionary]];
    }
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:cacheKey];
}

- (NSArray<PPHomePromoCarouselCard *> *)sortedVisibleCardsFromArray:(NSArray<PPHomePromoCarouselCard *> *)input
{
    NSPredicate *visiblePredicate = [NSPredicate predicateWithBlock:^BOOL(PPHomePromoCarouselCard *card, NSDictionary *bindings) {
        (void)bindings;
        return card.visible && card.isInWindow;
    }];
    // Position ties already arrive in descending priority order. Keep that
    // order for both HTTP projections and their persisted snapshots.
    return [[input filteredArrayUsingPredicate:visiblePredicate]
        sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(PPHomePromoCarouselCard *a, PPHomePromoCarouselCard *b) {
            if (a.sortOrder < b.sortOrder) return NSOrderedAscending;
            if (a.sortOrder > b.sortOrder) return NSOrderedDescending;
            return NSOrderedSame;
        }];
}

- (NSArray<PPHomePromoCarouselCard *> *)cardsFromRemotePayload:(NSDictionary *)payload
{
    NSArray *items = [payload[@"items"] isKindOfClass:NSArray.class]
        ? payload[@"items"]
        : @[];
    NSDictionary *surface = PPHomePromoDictionaryValue(payload[@"surface"]);
    NSMutableArray<PPHomePromoCarouselCard *> *cards =
        [NSMutableArray arrayWithCapacity:items.count];

    for (id rawItem in items) {
        if (![rawItem isKindOfClass:NSDictionary.class]) {
            continue;
        }
        PPHomePromoCarouselCard *card =
            PPHomePromoCardFromRemoteDictionary(rawItem, surface);
        if (card) {
            [cards addObject:card];
        }
    }
    return [self sortedVisibleCardsFromArray:cards];
}

- (void)fetchRemoteCardsWithCompletion:(void (^)(NSArray<PPHomePromoCarouselCard *> * _Nullable cards,
                                                 NSError * _Nullable error))completion
{
    NSURL *url = PPHomePromoRequestURL();
    if (!url) {
        NSError *error = [NSError errorWithDomain:@"PPHomePromoCarousel"
                                             code:-1
                                         userInfo:@{
            NSLocalizedDescriptionKey:
                [PPFirebaseSessionBridge publicMessageForText:nil
                                                  fallbackKey:@"SomethingWentWrong"]
        }];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(nil, error);
            });
        }
        return;
    }

    NSUInteger generation = self.requestGeneration;
    NSMutableURLRequest *request =
        [NSMutableURLRequest requestWithURL:url
                                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                            timeoutInterval:30.0];
    request.HTTPMethod = @"GET";
    if (self.etag.length > 0) {
        [request setValue:self.etag forHTTPHeaderField:@"If-None-Match"];
    }

    __weak typeof(self) weakSelf = self;
    [PPFirebaseSessionBridge authorizeRequest:request
                                      options:PPFirebaseSessionAuthorizationOptionRequireSignedIn |
                                              PPFirebaseSessionAuthorizationOptionIncludeAppCheck
                                    completion:^(NSError * _Nullable authError) {
        __strong typeof(weakSelf) self = weakSelf;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self || generation != self.requestGeneration) {
                return;
            }
            if (![PPHomePromoIdentityKey() isEqualToString:self.identityKey]) {
                [self synchronizeIdentityContext];
                return;
            }
            if (authError) {
                if (completion) {
                    completion(nil, authError);
                }
                return;
            }

            NSURLSessionDataTask *task =
                [NSURLSession.sharedSession
                    dataTaskWithRequest:request
                      completionHandler:^(NSData * _Nullable data,
                                          NSURLResponse * _Nullable response,
                                          NSError * _Nullable error) {
                // NSURLSession already owns a background completion queue. Only
                // project immutable response data here. State stays on main.
                NSHTTPURLResponse *httpResponse = [response isKindOfClass:NSHTTPURLResponse.class]
                    ? (NSHTTPURLResponse *)response : nil;
                NSInteger statusCode = httpResponse.statusCode;
                NSString *responseETag = [httpResponse valueForHTTPHeaderField:@"ETag"];
                NSString *ttlHeader = [httpResponse valueForHTTPHeaderField:@"X-Cache-TTL-Seconds"];
                NSTimeInterval ttl = ttlHeader.length ? ttlHeader.doubleValue : kPPHomePromoCarouselFreshInterval;
                NSDate *boundary = PPHomePromoDate([httpResponse valueForHTTPHeaderField:@"X-Revalidate-At"]);
                NSError *jsonError = nil;
                NSArray<PPHomePromoCarouselCard *> *projectedCards = nil;
                if (!error && statusCode >= 200 && statusCode < 300 && data.length > 0) {
                    id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
                    if ([object isKindOfClass:NSDictionary.class]) {
                        NSDictionary *surface = PPHomePromoDictionaryValue(object[@"surface"]);
                        if ([object[@"items"] isKindOfClass:NSArray.class] &&
                            [surface[@"key"] isEqual:@"marketplace.promoRail"]) {
                            projectedCards = [weakSelf cardsFromRemotePayload:object];
                            boundary = PPHomePromoDate(surface[@"revalidateAt"]) ?: boundary;
                            if ([surface[@"cacheTtlSeconds"] respondsToSelector:@selector(doubleValue)]) {
                                ttl = MIN(ttl, [surface[@"cacheTtlSeconds"] doubleValue]);
                            }
                        }
                    }
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) taskSelf = weakSelf;
                    if (!taskSelf || generation != taskSelf.requestGeneration) {
                        return;
                    }
                    if (![PPHomePromoIdentityKey() isEqualToString:taskSelf.identityKey]) {
                        [taskSelf synchronizeIdentityContext];
                        return;
                    }
                    taskSelf.contentTask = nil;

                    if (error) {
                        if (completion) {
                            completion(nil,
                                       [PPFirebaseSessionBridge
                                           publicErrorForError:error
                                                   fallbackKey:@"SomethingWentWrong"]);
                        }
                        return;
                    }

                    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
                    NSTimeInterval deadline = now + MIN(kPPHomePromoCarouselFreshInterval, MAX(0, ttl));
                    if (boundary) deadline = MIN(deadline, boundary.timeIntervalSince1970);
                    if (statusCode == 304 && taskSelf.etag.length > 0) {
                        taskSelf.validUntil = deadline;
                        if (responseETag.length > 0) taskSelf.etag = responseETag;
                        if (completion) {
                            completion([taskSelf sortedVisibleCardsFromArray:taskSelf.cards], nil);
                        }
                        return;
                    }
                    if (statusCode < 200 || statusCode >= 300) {
                        if (statusCode == 401 || statusCode == 403) [taskSelf discardDeniedProjection];
                        NSString *fallbackKey = statusCode == 401
                            ? @"pp_auth_session_refresh_failed"
                            : statusCode == 403
                                ? @"pp_app_check_unavailable"
                                : @"SomethingWentWrong";
                        NSError *statusError = [NSError
                            errorWithDomain:@"PPHomePromoCarousel"
                                        code:statusCode
                                    userInfo:@{
                            NSLocalizedDescriptionKey:
                                [PPFirebaseSessionBridge
                                    publicMessageForText:nil
                                             fallbackKey:fallbackKey]
                        }];
                        if (completion) {
                            completion(nil, statusError);
                        }
                        return;
                    }

                    if (!projectedCards) {
                        if (completion) {
                            completion(nil,
                                       [PPFirebaseSessionBridge
                                           publicErrorForError:jsonError
                                                   fallbackKey:@"SomethingWentWrong"]);
                        }
                        return;
                    }

                    taskSelf.validUntil = deadline;
                    // Never revalidate a failed response or an older payload.
                    taskSelf.etag = responseETag.length > 0 ? responseETag : nil;
                    if (completion) {
                        completion(projectedCards, nil);
                    }
                });
            }];
            self.contentTask = task;
            [task resume];
        });
    }];
}

- (void)startListeningWithCompletion:(void (^)(NSArray<PPHomePromoCarouselCard *> * _Nullable cards,
                                               NSError * _Nullable error))completion
{
    // This API is a one-shot HTTP refresh, not a Firestore listener. Home can
    // request it from several lifecycle paths, so automatic refreshes share
    // one identity-scoped in-flight/freshness/backoff owner. Manual
    // fetchOnceWithCompletion: remains the explicit retry path.
    [self synchronizeIdentityContext];
    // The manager is the only writer. An empty result is a valid projection.
    if (!self.hasLoadedProjection) {
        self.cards = [self loadCardsFromCache];
        self.hasLoadedProjection = YES;
    }
    self.cards = [self sortedVisibleCardsFromArray:self.cards];

    // A queued cache hit belongs to this account and listening lifetime.
    // Starting the network revalidation must not invalidate that cache hit.
    NSString *identity = self.identityKey;
    NSUInteger epoch = self.deliveryEpoch;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    BOOL hasFreshProjection = self.lastSuccessfulFetchAt > 0.0 &&
        self.lastSuccessfulFetchAt <= now && now < self.validUntil &&
        now - self.lastSuccessfulFetchAt < kPPHomePromoCarouselFreshInterval;
    // Retain the original ETag entity for 304, without replaying an expired
    // projection on Home after a pause, account change or cold launch.
    NSArray<PPHomePromoCarouselCard *> *cachedCards = hasFreshProjection ? self.cards : @[];
    BOOL coolingDown = !hasFreshProjection && self.retryNotBefore > now;
    if (completion && (hasFreshProjection || cachedCards.count > 0 || coolingDown)) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (epoch != self.deliveryEpoch || ![identity isEqualToString:PPHomePromoIdentityKey()]) return;
            if (hasFreshProjection || cachedCards.count > 0) completion(cachedCards ?: @[], nil);
            // A callback can synchronously stop listening or switch accounts.
            if (coolingDown && epoch == self.deliveryEpoch && [identity isEqualToString:PPHomePromoIdentityKey()]) {
                completion(nil, PPHomePromoCooldownError());
            }
        });
    }
    if (hasFreshProjection || coolingDown) return;

    [self enqueueCompletion:completion];
    if (self.requestInFlight) {
        return;
    }

    self.requestInFlight = YES;
    self.requestGeneration += 1;
    __weak typeof(self) weakSelf = self;
    [self fetchRemoteCardsWithCompletion:^(NSArray<PPHomePromoCarouselCard *> * _Nullable cards,
                                           NSError * _Nullable error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        self.requestInFlight = NO;
        if (cards) {
            self.cards = cards;
            [self recordSuccessfulFetch];
            [self saveCardsToCache];
            [self completePendingWithCards:self.cards error:nil];
            return;
        }

        [self recordFailedFetch];
        NSLog(@"[HomePromotions] request failed domain=%@ code=%ld; automatic refreshes paused for 30 seconds.",
              error.domain ?: @"unknown",
              (long)error.code);
        [self completePendingWithCards:nil error:error];
    }];
}

- (void)fetchOnceWithCompletion:(void (^)(NSArray<PPHomePromoCarouselCard *> * _Nullable cards,
                                          NSError * _Nullable error))completion
{
    [self synchronizeIdentityContext];
    [self enqueueCompletion:completion];
    if (self.requestInFlight) return;
    self.requestGeneration += 1;
    self.requestInFlight = YES;
    self.retryNotBefore = 0.0;

    __weak typeof(self) weakSelf = self;
    [self fetchRemoteCardsWithCompletion:^(NSArray<PPHomePromoCarouselCard *> * _Nullable cards,
                                           NSError * _Nullable error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        self.requestInFlight = NO;
        if (cards) {
            self.cards = cards;
            [self recordSuccessfulFetch];
            [self saveCardsToCache];
        } else {
            [self recordFailedFetch];
        }
        [self completePendingWithCards:cards error:error];
    }];
}

#pragma mark - Signed-in surface events

// The main queue owns this bounded, transient outbox. Keep an immutable
// prefix through retries so server deduplication sees the original IDs.
- (void)scheduleCampaignEvents
{
    if (self.batchSending || self.batchScheduled || !self.pendingEvents.count) return;
    self.batchScheduled = YES;
    NSString *session = self.analyticsSessionID;
    NSTimeInterval delay = MAX(0.3, self.nextBatchAt - NSProcessInfo.processInfo.systemUptime);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (![session isEqualToString:self.analyticsSessionID]) return;
        self.batchScheduled = NO;
        [self flushCampaignEvents];
    });
}

- (void)finishCampaignBatch:(NSString *)session status:(NSInteger)status
{
    if (![session isEqualToString:self.analyticsSessionID] || !self.batchSending) return;
    self.eventTask = nil;
    self.batchSending = NO;
    if (![self.identityKey isEqualToString:PPHomePromoIdentityKey()]) {
        [self synchronizeIdentityContext];
        return;
    }
    if (status == 401 || status == 403) {
        [self discardDeniedProjection];
        [self completePendingWithCards:nil error:PPHomePromoCooldownError()];
        return;
    }
    BOOL transient = status == 0 || status == 408 || status == 429 ||
        (status >= 200 && status < 300 && status != 202) || status >= 500;
    if (transient && self.batchRetries < 3) {
        NSTimeInterval delay = status == 429 ? 60.0 : 2.1 * (1U << self.batchRetries);
        self.batchRetries += 1;
        self.nextBatchAt = NSProcessInfo.processInfo.systemUptime + delay;
    } else {
        // The contract acknowledges a whole batch with HTTP 202. A terminal
        // failure or exhausted retry budget must not block subsequent events.
        [self.pendingEvents removeObjectsInRange:NSMakeRange(0, self.batchCount)];
        self.batchRetries = 0;
        self.batchCount = 0;
    }
    [self scheduleCampaignEvents];
}

- (void)flushCampaignEvents
{
    [self synchronizeIdentityContext];
    if (self.batchSending || !self.pendingEvents.count || !self.identityKey.length) return;
    NSString *session = self.analyticsSessionID;
    self.batchSending = YES;
    if (!self.batchCount) self.batchCount = MIN(kPPCampaignBatchLimit, self.pendingEvents.count);
    NSDictionary *body = @{@"locale":Language.isRTL ? @"ar" : @"en", @"platform":@"ios",
                           @"appVersion":PPHomePromoAppVersion(), @"petType":PPHomePromoPetType,
                           @"events":[self.pendingEvents subarrayWithRange:NSMakeRange(0, self.batchCount)]};
    self.nextBatchAt = NSProcessInfo.processInfo.systemUptime + 2.1;
    NSURL *url = [NSURL URLWithString:@"https://us-central1-pure-pets-49199.cloudfunctions.net/ingestMobileContentEvents"];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:15.0];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    if (!request.HTTPBody) {
        [self finishCampaignBatch:session status:400];
        return;
    }
    [PPFirebaseSessionBridge authorizeRequest:request
                                      options:PPFirebaseSessionAuthorizationOptionRequireSignedIn |
                                              PPFirebaseSessionAuthorizationOptionIncludeAppCheck
                                   completion:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![session isEqualToString:self.analyticsSessionID]) return;
            if (error || ![self.identityKey isEqualToString:PPHomePromoIdentityKey()]) {
                [self finishCampaignBatch:session status:0];
                return;
            }
            self.eventTask = [NSURLSession.sharedSession dataTaskWithRequest:request
                completionHandler:^(NSData *data, NSURLResponse *response, NSError *failure) {
                NSInteger status = !failure && [response isKindOfClass:NSHTTPURLResponse.class]
                    ? ((NSHTTPURLResponse *)response).statusCode : 0;
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self finishCampaignBatch:session status:status];
                });
            }];
            [self.eventTask resume];
        });
    }];
}

- (BOOL)enqueueEvent:(NSString *)event card:(PPHomePromoCarouselCard *)card milliseconds:(NSInteger)milliseconds
{
    if (![self isCurrentCard:card] || self.pendingEvents.count >= kPPCampaignEventQueueLimit) return NO;
    NSUInteger position = [self.cards indexOfObjectPassingTest:^BOOL(PPHomePromoCarouselCard *item, NSUInteger idx, BOOL *stop) {
        return [item.cardID isEqualToString:card.cardID];
    }];
    if (position >= 10) return NO;
    NSMutableDictionary *entry = [@{@"type":event, @"sessionId":self.analyticsSessionID, @"eventId":NSUUID.UUID.UUIDString,
                                   @"campaignId":card.cardID, @"position":@(position + 1),
                                   @"actionType":card.resolvedAction[@"type"] ?: @""} mutableCopy];
    if (milliseconds > 0) entry[@"visibleMilliseconds"] = @(MIN(milliseconds, 60000));
    if ([event isEqualToString:@"actionFailed"]) entry[@"failureCode"] = @"destination_unavailable";
    [self.pendingEvents addObject:entry.copy];
    [self scheduleCampaignEvents];
    return YES;
}

- (void)recordExposureForCard:(PPHomePromoCarouselCard *)card visibleMilliseconds:(NSInteger)milliseconds
{
    if (milliseconds < 1000 || ![self isCurrentCard:card] || [self.impressions containsObject:card.cardID]) return;
    if (self.impressions.count == 0) {
        if (self.pendingEvents.count + 2 > kPPCampaignEventQueueLimit) return;
        if (![self enqueueEvent:@"railViewed" card:card milliseconds:0]) return;
    }
    if ([self enqueueEvent:@"cardImpression" card:card milliseconds:milliseconds]) {
        [self.impressions addObject:card.cardID];
    }
}

- (void)recordActionEvent:(NSString *)event card:(PPHomePromoCarouselCard *)card
{
    if ([@[@"cardTapped", @"actionInitiated", @"actionFailed"] containsObject:event]) {
        [self enqueueEvent:event card:card milliseconds:0];
    }
}

- (void)stopListening
{
    self.deliveryEpoch += 1;
    self.requestGeneration += 1;
    [self.contentTask cancel];
    self.contentTask = nil;
    self.requestInFlight = NO;
    [self cancelPendingRequests];
}

@end

@implementation PPBannersManager

- (NSArray<MainBannerModel *> *)loadbannerGroupsFromCache {
    NSArray *raw = [[NSUserDefaults standardUserDefaults] objectForKey:kCachedBannerGroupsKey];
    if (![raw isKindOfClass:NSArray.class]) return @[];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:raw.count];
    for (NSDictionary *mainKind in raw) {
        MainBannerModel *u = [[MainBannerModel alloc] initWithDictionary:mainKind];
        if (u) [out addObject:u];
    }
    NSLog(@"[Cache] 📥 Loaded %lu bannerGroups from cache.", (unsigned long)out.count);
    return out;
}

- (void)savebannerGroupsToCache {
    NSMutableArray *arr = [NSMutableArray array];
    for (MainBannerModel *mainKind in self.bannerGroups) {
        if ([mainKind respondsToSelector:@selector(toDictionary)]) {
            [arr addObject:[mainKind toDictionary]];
        }
    }
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kCachedBannerGroupsKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (instancetype)sharedManager {
    static PPBannersManager *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[PPBannersManager alloc] initPrivate];
    });
    return instance;
}

- (instancetype)initPrivate {
    if (self = [super init]) {
        _db = [FIRFirestore firestore];
        _bannerGroups = @[];
    }
    return self;
}

- (instancetype)init {
    @throw [NSException exceptionWithName:@"Singleton"
                                   reason:@"Use +[PPBannersManager sharedManager] to get the singleton instance."
                                 userInfo:nil];
    return nil;
}

- (void)startListeningForBannersWithCompletion:(void (^)(NSArray<MainBannerModel *> * _Nullable bannerGroups, NSError * _Nullable error))completion {
    self.bannerGroups = [self loadbannerGroupsFromCache].mutableCopy;
    if (!self.bannerGroups) {
        self.bannerGroups = [NSMutableArray array];
    }
    
    BOOL hasCache = (self.bannerGroups.count > 0);
    if (hasCache) {
        if (completion) {
            completion(self.bannerGroups, nil);
        }
    }
    
    [self stopListening];
    
    __weak typeof(self) weakSelf = self;
    self.bannersListener = [[_db collectionWithPath:@"MainBannersViewsCol"] 
        addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (error) {
                NSArray<MainBannerModel *> *cachedGroups = [strongSelf loadbannerGroupsFromCache];
                if (cachedGroups.count > 0) {
                    strongSelf.bannerGroups = cachedGroups;
                    if (completion) {
                        completion(strongSelf.bannerGroups, nil);
                    }
                    return;
                }
                if (completion) {
                    completion(nil, error);
                }
                return;
            }
            NSMutableArray<MainBannerModel *> *fetchedGroups = [NSMutableArray array];
            for (FIRDocumentSnapshot *doc in snapshot.documents) {
                NSDictionary *data = doc.data;
                if (!data) continue;
                MainBannerModel *model = [[MainBannerModel alloc] initWithDictionary:doc.data];
                model.bannerViewID = doc.documentID;
                if (model.bannerViewVisible) {
                    [fetchedGroups addObject:model];
                }
            }
            strongSelf.bannerGroups = [fetchedGroups copy];
            [strongSelf savebannerGroupsToCache];
            if (completion) {
                completion(strongSelf.bannerGroups, nil);
            }
    }];
}

- (void)fetchBannersOnceWithCompletion:(void (^)(NSArray<MainBannerModel *> * _Nullable bannerGroups, NSError * _Nullable error))completion {
    FIRCollectionReference *collection = [self.db collectionWithPath:@"MainBannersViewsCol"];
    
    [collection getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            NSArray<MainBannerModel *> *cachedGroups = [self loadbannerGroupsFromCache];
            if (cachedGroups.count > 0) {
                self.bannerGroups = cachedGroups;
                if (completion) completion(self.bannerGroups, nil);
                return;
            }
            if (completion) completion(nil, error);
            return;
        }
        
        NSMutableArray<MainBannerModel *> *fetchedGroups = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            NSDictionary *data = doc.data;
            if (!data) continue;
            
            MainBannerModel *model = [[MainBannerModel alloc] initWithDictionary:data];
            model.bannerViewID = doc.documentID;
            if (model.bannerViewVisible) {
                [fetchedGroups addObject:model];
            }
        }
        
        self.bannerGroups = [fetchedGroups copy];
        [self savebannerGroupsToCache];
        
        if (completion) completion(self.bannerGroups, nil);
    }];
}

- (void)stopListening {
    if (self.bannersListener) {
        [self.bannersListener remove];
        self.bannersListener = nil;
    }
}

- (void)addBannerGroup:(MainBannerModel *)bannerGroup completion:(void (^)(NSError * _Nullable))completion {
    NSMutableDictionary *data = [NSMutableDictionary dictionary];
    data[@"BannerViewID"] = bannerGroup.bannerViewID;
    data[@"BannerViewVisible"] = @(bannerGroup.bannerViewVisible);
    data[@"BannerViewHolder"] = @(bannerGroup.bannerViewHolder);
    data[@"BannerViewPosition"] = @(bannerGroup.bannerViewPosition);
    data[@"BannerViewTransaction"] = @(bannerGroup.bannerViewTransaction);
    NSMutableArray *childDicts = [NSMutableArray array];
    for (PPBannerViewModel *banner in bannerGroup.childBanners) {
        NSMutableDictionary *childData = [NSMutableDictionary dictionary];
        childData[@"ChildsPannerID"] = banner.bannerID;
        childData[@"titleTextEn"] = banner.titleTextEn ?: @"";
        childData[@"titleTextAr"] = banner.titleTextAr ?: @"";
        childData[@"descTextEn"]  = banner.descTextEn ?: @"";
        childData[@"descTextAr"]  = banner.descTextAr ?: @"";
        childData[@"postDate"]    = banner.postDate ? @([banner.postDate timeIntervalSince1970]) : banner.postDateText;
        childData[@"backgroundImageURL"] = banner.backgroundImageURL.absoluteString ?: @"";
        childData[@"sampleImageURL"]     = banner.sampleImageURL.absoluteString ?: @"";
        childData[@"badgeImageURL"]      = banner.badgeImageURL.absoluteString ?: @"";
        childData[@"pannerOnTapAction"]  = @(banner.onTapAction);
        childData[@"pannerOnTapValue"]   = banner.onTapValue ?: @"";
        childData[@"pannerTapsCount"]    = @(banner.tapCount);
        childData[@"pannerTextStyle"]    = @(banner.textStyle);
        if (banner.expireInDateTime) {
            childData[@"expireInDateTime"] = @([banner.expireInDateTime timeIntervalSince1970]);
        }
        if (banner.pannerValidity) {
            NSMutableString *valStr = [NSMutableString string];
            if (banner.pannerValidity.day)   { [valStr appendFormat:@"%dd", (int)banner.pannerValidity.day]; }
            if (banner.pannerValidity.hour)  { [valStr appendFormat:@"%dh", (int)banner.pannerValidity.hour]; }
            if (banner.pannerValidity.minute){ [valStr appendFormat:@"%dm", (int)banner.pannerValidity.minute]; }
            childData[@"pannerpannerValidity"] = valStr;
        }
        
        [childDicts addObject:childData];
    }
    data[@"ChildsPannersModels"] = childDicts;
   
    FIRCollectionReference *collection = [_db collectionWithPath:@"MainBannersViewsCol"];
    if (bannerGroup.bannerViewID.length > 0) {
        FIRDocumentReference *docRef = [collection documentWithPath:bannerGroup.bannerViewID];
        [docRef setData:data completion:^(NSError * _Nullable error) {
            if (completion) completion(error);
        }];
    } else {
        __block FIRDocumentReference *ref =
        [collection addDocumentWithData:data completion:^(NSError * _Nullable error) {
            if (completion) completion(error);
        }];
    }
}

- (void)updateBannerGroup:(MainBannerModel *)bannerGroup completion:(void (^)(NSError * _Nullable))completion {
    NSMutableDictionary *updateData = [NSMutableDictionary dictionary];
    updateData[@"BannerViewVisible"] = @(bannerGroup.bannerViewVisible);
    updateData[@"BannerViewHolder"] = @(bannerGroup.bannerViewHolder);
    updateData[@"BannerViewPosition"] = @(bannerGroup.bannerViewPosition);
    updateData[@"BannerViewTransaction"] = @(bannerGroup.bannerViewTransaction);
    if (bannerGroup.childBanners && bannerGroup.childBanners.count > 0) {
        NSMutableArray *childDicts = [NSMutableArray array];
        for (PPBannerViewModel *child in bannerGroup.childBanners) {
            if ([child respondsToSelector:@selector(dictionaryRepresentation)]) {
                //[childDicts addObject:[child dictionaryRepresentation]];
            }
        }
        updateData[@"ChildsPannersModels"] = childDicts;
    }
    
    FIRDocumentReference *docRef = [[_db collectionWithPath:@"MainBannersViewsCol"] documentWithPath:bannerGroup.bannerViewID];
    [docRef setData:updateData merge:YES completion:^(NSError * _Nullable error) {
        if (completion) completion(error);
    }];
}

- (void)deleteBannerGroup:(MainBannerModel *)bannerGroup completion:(void (^)(NSError * _Nullable))completion {
    FIRDocumentReference *docRef = [[_db collectionWithPath:@"MainBannersViewsCol"] documentWithPath:bannerGroup.bannerViewID];
    [docRef deleteDocumentWithCompletion:^(NSError * _Nullable error) {
        if (completion) completion(error);
    }];
}

@end
