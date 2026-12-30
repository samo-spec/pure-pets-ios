#import "PPAccessoryViewerLegacyBridge.h"

#import "AccessViewerVC.h"
#import "AppClasses.h"
#import "CartItem.h"
#import "CartManager.h"
#import "CartViewController.h"
#import "ChManager.h"
#import "CitiesManager.h"
#import "GM.h"
#import "Language.h"
#import "MainKindsModel.h"
#import "PPAlertHelper.h"
#import "PPAnalytics.h"
#import "PPCommerceFeedbackManager.h"
#import "PPDataViewInput.h"
#import "PPHUD.h"
#import "PPImageLoaderManager.h"
#import "PPNavigationController.h"
#import "PPNetworkRetryHelper.h"
#import "PPSelectPaymentVC.h"
#import "PPUniversalCellHelper.h"
#import "PPUserSigningManager.h"
#import "PetAccessory.h"
#import "PetAccessoryManager.h"
#import "PetAdManager.h"
#import "UserManager.h"
#import "UserModel.h"
#import <Pure_Pets-Swift.h>

@import FirebaseAuth;
@import FirebaseFirestore;

#import <float.h>
#import <math.h>

static NSString * const PPAccessoryViewerBridgeErrorDomain =
    @"com.purepets.accessory-viewer";
static NSString * const PPAccessoryOfficialSupportUserID =
    @"PUIDPOFFICILAL20262214";
static NSString * const PPAccessorySupportAvatarToken =
    @"purepets://support-logo";

static NSString *PPAccessoryBridgeTrimmedString(id value)
{
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }
    return [value stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSNumberFormatter *PPAccessoryBridgeCurrencyFormatter(BOOL isRTL)
{
    static NSNumberFormatter *arabicFormatter;
    static NSNumberFormatter *englishFormatter;
    static dispatch_once_t arabicOnceToken;
    static dispatch_once_t englishOnceToken;

    if (isRTL) {
        dispatch_once(&arabicOnceToken, ^{
            arabicFormatter = [[NSNumberFormatter alloc] init];
            arabicFormatter.numberStyle = NSNumberFormatterCurrencyStyle;
            arabicFormatter.locale =
                [NSLocale localeWithLocaleIdentifier:@"ar_QA"];
            arabicFormatter.currencyCode = @"QAR";
            arabicFormatter.minimumFractionDigits = 0;
            arabicFormatter.maximumFractionDigits = 2;
        });
        return arabicFormatter;
    }
    dispatch_once(&englishOnceToken, ^{
        englishFormatter = [[NSNumberFormatter alloc] init];
        englishFormatter.numberStyle = NSNumberFormatterCurrencyStyle;
        englishFormatter.locale =
            [NSLocale localeWithLocaleIdentifier:@"en_QA"];
        englishFormatter.currencyCode = @"QAR";
        englishFormatter.minimumFractionDigits = 0;
        englishFormatter.maximumFractionDigits = 2;
    });
    return englishFormatter;
}

static NSNumberFormatter *PPAccessoryBridgeIntegerFormatter(BOOL isRTL)
{
    static NSNumberFormatter *arabicFormatter;
    static NSNumberFormatter *englishFormatter;
    static dispatch_once_t arabicOnceToken;
    static dispatch_once_t englishOnceToken;

    if (isRTL) {
        dispatch_once(&arabicOnceToken, ^{
            arabicFormatter = [[NSNumberFormatter alloc] init];
            arabicFormatter.numberStyle = NSNumberFormatterDecimalStyle;
            arabicFormatter.maximumFractionDigits = 0;
            arabicFormatter.locale =
                [NSLocale localeWithLocaleIdentifier:@"ar_QA"];
        });
        return arabicFormatter;
    }
    dispatch_once(&englishOnceToken, ^{
        englishFormatter = [[NSNumberFormatter alloc] init];
        englishFormatter.numberStyle = NSNumberFormatterDecimalStyle;
        englishFormatter.maximumFractionDigits = 0;
        englishFormatter.locale =
            [NSLocale localeWithLocaleIdentifier:@"en_QA"];
    });
    return englishFormatter;
}

static NSString *PPAccessoryBridgeFormattedCurrency(NSNumber *amount)
{
    if (![amount isKindOfClass:NSNumber.class]) {
        return @"";
    }
    if (fabs(amount.doubleValue) < DBL_EPSILON) {
        NSString *freeText = [Language get:@"Free" alter:@"Free"];
        return freeText.length > 0 ? freeText : @"Free";
    }

    NSNumberFormatter *formatter =
        PPAccessoryBridgeCurrencyFormatter(Language.isRTL);
    return [formatter stringFromNumber:amount] ?: @"";
}

static NSString *PPAccessoryBridgeFormattedInteger(NSInteger value)
{
    NSNumberFormatter *formatter =
        PPAccessoryBridgeIntegerFormatter(Language.isRTL);
    return [formatter stringFromNumber:@(MAX(value, 0))]
        ?: [NSString stringWithFormat:@"%ld", (long)MAX(value, 0)];
}

static NSString *PPAccessoryBridgeProviderDisplayName(
    NSString *providerID,
    NSString *fallback
) {
    NSString *cleanProviderID =
        PPAccessoryBridgeTrimmedString(providerID);
    NSString *officialName = [PPAccessoryViewerLegacyBridge officialMarketplaceNameForUserID:cleanProviderID];
    if (officialName.length > 0) return officialName;
    UserModel *user =
        cleanProviderID.length > 0
            ? [UserManager userModelForID:cleanProviderID]
            : nil;
    NSString *displayName =
        PPAccessoryBridgeTrimmedString([user bestDisplayName]);
    return displayName.length > 0 ? displayName : fallback;
}

static NSString *PPAccessoryBridgeProviderProfileImageURL(NSDictionary *data)
{
    if (![data isKindOfClass:NSDictionary.class]) {
        NSLog(@"[PPAccessoryViewer][SellerImage] Provider profile payload is not a dictionary.");
        return @"";
    }

    NSDictionary *form =
        [data[@"form"] isKindOfClass:NSDictionary.class] ? data[@"form"] : @{};
    NSDictionary *userSummary =
        [data[@"userSummary"] isKindOfClass:NSDictionary.class]
            ? data[@"userSummary"]
            : @{};
    NSArray *candidates = @[
        userSummary[@"photoURL"] ?: @"",
        data[@"avatarURL"] ?: @"",
        data[@"photoURL"] ?: @"",
        data[@"photoUrl"] ?: @"",
        data[@"UserImageUrl"] ?: @"",
        userSummary[@"avatarURL"] ?: @"",
        form[@"photoURL"] ?: @"",
        form[@"logoURL"] ?: @"",
        form[@"logoUrl"] ?: @"",
        data[@"logoURL"] ?: @"",
        data[@"logoUrl"] ?: @"",
        data[@"profileImageURL"] ?: @"",
        data[@"profileImageUrl"] ?: @"",
        data[@"imageURL"] ?: @"",
        data[@"imageUrl"] ?: @""
    ];

    for (id value in candidates) {
        NSString *cleanURL = PPAccessoryBridgeTrimmedString(value);
        if (cleanURL.length > 0) {
            NSLog(@"[PPAccessoryViewer][SellerImage] Resolved provider profile image candidate: %@", cleanURL);
            return cleanURL;
        }
    }
    NSLog(@"[PPAccessoryViewer][SellerImage] No provider profile image candidate was found in profile payload.");
    return @"";
}

static UIViewController *PPAccessoryResolvedPresenter(
    UIViewController *source
) {
    UIViewController *presenter = source;
    BOOL advanced = YES;
    while (advanced) {
        advanced = NO;
        if (presenter.presentedViewController &&
            !presenter.presentedViewController.isBeingDismissed) {
            presenter = presenter.presentedViewController;
            advanced = YES;
            continue;
        }
        if ([presenter isKindOfClass:UINavigationController.class]) {
            UIViewController *visible =
                ((UINavigationController *)presenter).visibleViewController;
            if (visible && visible != presenter) {
                presenter = visible;
                advanced = YES;
                continue;
            }
        }
        if ([presenter isKindOfClass:UITabBarController.class]) {
            UIViewController *selected =
                ((UITabBarController *)presenter).selectedViewController;
            if (selected && selected != presenter) {
                presenter = selected;
                advanced = YES;
            }
        }
    }
    return presenter;
}

@interface PPAccessoryViewerLegacyBridge ()

+ (void)pp_addAccessory:(PetAccessory *)accessory
                quantity:(NSInteger)quantity
      fromViewController:(UIViewController *)viewController
       showsSuccessToast:(BOOL)showsSuccessToast
   waitsForConfirmedSync:(BOOL)waitsForConfirmedSync
               completion:(void (^)(PPAccessoryCartResultCode result,
                                    NSInteger addedQuantity,
                                    NSInteger cartQuantity,
                                    NSInteger remainingStock))completion;

@end

@interface PPAccessoryCheckoutPreview ()

@property (nonatomic, copy, readwrite) NSString *selectionTotalText;
@property (nonatomic, copy, readwrite) NSString *cartSubtotalText;
@property (nonatomic, assign, readwrite) NSInteger unitsCount;
@property (nonatomic, assign, readwrite) BOOL requiresProviderSwitch;
@property (nonatomic, assign, readwrite) BOOL canCommit;

- (instancetype)initWithSelectionTotalText:(NSString *)selectionTotalText
                           cartSubtotalText:(NSString *)cartSubtotalText
                                 unitsCount:(NSInteger)unitsCount
                     requiresProviderSwitch:(BOOL)requiresProviderSwitch
                                  canCommit:(BOOL)canCommit;

@end

@implementation PPAccessoryCheckoutPreview

- (instancetype)initWithSelectionTotalText:(NSString *)selectionTotalText
                           cartSubtotalText:(NSString *)cartSubtotalText
                                 unitsCount:(NSInteger)unitsCount
                     requiresProviderSwitch:(BOOL)requiresProviderSwitch
                                  canCommit:(BOOL)canCommit
{
    self = [super init];
    if (self) {
        _selectionTotalText = [selectionTotalText copy] ?: @"";
        _cartSubtotalText = [cartSubtotalText copy] ?: @"";
        _unitsCount = MAX(unitsCount, 0);
        _requiresProviderSwitch = requiresProviderSwitch;
        _canCommit = canCommit;
    }
    return self;
}

@end

@implementation PPAccessoryViewerLegacyBridge

+ (BOOL)isSignedIn
{
    return UserManager.sharedManager.isUserLoggedIn;
}

+ (BOOL)isNetworkAvailable
{
    return [PPNetworkRetryHelper isNetworkAvailable];
}

+ (BOOL)isRTL
{
    return Language.isRTL;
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

+ (BOOL)usesCategoryAccentColors
{
    return [NSUserDefaults.standardUserDefaults
        boolForKey:PPMarketplaceUsesMainKindAccentColorsPreferenceKey];
}

+ (nullable UIColor *)categoryAccentColorForAccessory:(nullable PetAccessory *)accessory
{
    if (!accessory || accessory.isAllCategories) {
        return nil;
    }

    NSMutableOrderedSet<NSNumber *> *uniqueCategoryIDs = [NSMutableOrderedSet orderedSet];
    for (NSNumber *catNum in accessory.petMainCategoryIDs) {
        NSInteger value = catNum.integerValue;
        if (value > 0) {
            [uniqueCategoryIDs addObject:@(value)];
        }
    }

    NSInteger targetCategoryID = 0;
    if (uniqueCategoryIDs.count > 1) {
        return nil;
    } else if (uniqueCategoryIDs.count == 1) {
        targetCategoryID = uniqueCategoryIDs.firstObject.integerValue;
    } else if (accessory.petMainCategoryID > 0) {
        targetCategoryID = accessory.petMainCategoryID;
    }

    if (targetCategoryID <= 0) {
        return nil;
    }

    MainKindsModel *model = [MainKindsModel mainKindModelForID:targetCategoryID];
    UIColor *candidate = [model kindColor];
    if (!candidate) {
        return nil;
    }

    CGFloat alpha = 0.0;
    if (![candidate getRed:NULL green:NULL blue:NULL alpha:&alpha]) {
        if (![candidate getWhite:NULL alpha:&alpha]) {
            alpha = CGColorGetAlpha(candidate.CGColor);
        }
    }
    if (alpha < 0.12) {
        return nil;
    }

    return candidate;
}

+ (UIColor *)resolvedAccentColorForAccessory:(nullable PetAccessory *)accessory
{
    if ([self usesCategoryAccentColors]) {
        UIColor *categoryAccent = [self categoryAccentColorForAccessory:accessory];
        if (categoryAccent) {
            return categoryAccent;
        }
    }
    return [GM appPrimaryColor] ?: UIColor.ppPrimary;
}

+ (NSString *)localizedTextForKey:(NSString *)key
                         fallback:(NSString *)fallback
{
    NSString *localized = [Language get:key alter:fallback];
    return localized.length > 0 ? localized : fallback;
}

+ (NSString *)formattedPriceForAccessory:(PetAccessory *)accessory
{
    return PPAccessoryBridgeFormattedCurrency(
        accessory.finalPrice ?: accessory.price
    );
}

+ (NSString *)formattedPriceForAccessory:(PetAccessory *)accessory quantity:(NSInteger)quantity
{
    if (!accessory) {
        return @"";
    }
    NSNumber *unitPriceNum = accessory.finalPrice ?: accessory.price;
    double unitPrice = unitPriceNum.doubleValue;
    double total = unitPrice * MAX(1, quantity);
    return PPAccessoryBridgeFormattedCurrency(@(total));
}

+ (NSString *)formattedOriginalPriceForAccessory:(PetAccessory *)accessory
{
    return PPAccessoryBridgeFormattedCurrency(accessory.price);
}

+ (nullable MainKindsModel *)petCheckKindForAccessory:(PetAccessory *)accessory
{
    if (accessory.isAllCategories || accessory.petMainCategoryIDs.count > 1) return nil;
    NSInteger kindID = accessory.petMainCategoryIDs.firstObject
        ? accessory.petMainCategoryIDs.firstObject.integerValue
        : accessory.petMainCategoryID;
    if (kindID <= 0) return nil;
    MainKindsModel *kind = [MainKindsModel mainKindModelForID:kindID];
    if (kind.ID != kindID || !PPAccessoryBridgeTrimmedString(kind.KindName).length) return nil;
    return kind;
}

+ (NSString *)categoryNameForAccessory:(PetAccessory *)accessory
{
    if (accessory.isAllCategories) {
        return kLang(@"AllCategories");
    }
    if (accessory.petMainCategoryIDs.count > 1) {
        NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:accessory.petMainCategoryIDs.count];
        for (NSNumber *catNum in accessory.petMainCategoryIDs) {
            MainKindsModel *model = [MainKindsModel mainKindModelForID:catNum.integerValue];
            NSString *kindName = PPAccessoryBridgeTrimmedString(model.KindName);
            if (kindName.length > 0 && ![names containsObject:kindName]) {
                [names addObject:kindName];
            }
        }
        if (names.count > 0) {
            return [names componentsJoinedByString:@" · "];
        }
    }
    MainKindsModel *model =
        [MainKindsModel mainKindModelForID:accessory.petMainCategoryID];
    NSString *name = PPAccessoryBridgeTrimmedString(model.KindName);
    return name.length > 0
        ? name
        : ([PetAccessory typeTextForAccessory:accessory] ?: @"");
}

+ (NSString *)subcategoryNameForAccessory:(PetAccessory *)accessory
{
    if (accessory.isAllSubCategories) {
        return kLang(@"data_nav_all_breed");
    }
    if (accessory.petSubCategoryIDs.count > 1) {
        NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:accessory.petSubCategoryIDs.count];
        for (NSNumber *subNum in accessory.petSubCategoryIDs) {
            NSInteger subID = subNum.integerValue;
            SubKindModel *subModel = nil;
            MainKindsModel *primaryModel = [MainKindsModel mainKindModelForID:accessory.petMainCategoryID];
            subModel = [primaryModel subKindForID:subID];
            if (!subModel) {
                for (NSNumber *mainNum in accessory.petMainCategoryIDs) {
                    MainKindsModel *m = [MainKindsModel mainKindModelForID:mainNum.integerValue];
                    subModel = [m subKindForID:subID];
                    if (subModel) break;
                }
            }
            NSString *subName = PPAccessoryBridgeTrimmedString(subModel.SubKindName);
            if (subName.length > 0 && ![names containsObject:subName]) {
                [names addObject:subName];
            }
        }
        if (names.count > 0) {
            return [names componentsJoinedByString:@" · "];
        }
    }
    MainKindsModel *model =
        [MainKindsModel mainKindModelForID:accessory.petMainCategoryID];
    SubKindModel *subcategory =
        [model subKindForID:accessory.petSubCategoryID];
    return PPAccessoryBridgeTrimmedString(subcategory.SubKindName);
}

static BOOL PPAccessoryBridgeContainsArabicScript(NSString *text)
{
    if (![text isKindOfClass:NSString.class] || text.length == 0) return NO;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar ch = [text characterAtIndex:i];
        if ((ch >= 0x0600 && ch <= 0x06FF) ||
            (ch >= 0x0750 && ch <= 0x077F) ||
            (ch >= 0x08A0 && ch <= 0x08FF) ||
            (ch >= 0xFB50 && ch <= 0xFDFF) ||
            (ch >= 0xFE70 && ch <= 0xFEFF)) {
            return YES;
        }
    }
    return NO;
}

static BOOL PPAccessoryBridgeContainsLatinLetters(NSString *text)
{
    if (![text isKindOfClass:NSString.class] || text.length == 0) return NO;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar ch = [text characterAtIndex:i];
        if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')) {
            return YES;
        }
    }
    return NO;
}

+ (NSString *)accessoryCategoryNameForAccessory:(PetAccessory *)accessory
{
    NSString *categoryID =
        PPAccessoryBridgeTrimmedString(accessory.AccessoryCategoryID);
    if (categoryID.length == 0) {
        return @"";
    }
    MainKindsModel *model =
        [MainKindsModel mainKindModelForID:accessory.petMainCategoryID];
    PPAccessoryCategoryModel *category =
        [model accessoryCategoryForID:categoryID];
    if (!category) {
        for (NSNumber *kindNum in accessory.petMainCategoryIDs ?: @[]) {
            MainKindsModel *candidate = [MainKindsModel mainKindModelForID:kindNum.integerValue];
            category = [candidate accessoryCategoryForID:categoryID];
            if (category) break;
        }
    }
    if (!category) {
        for (MainKindsModel *candidate in MainKindsArrayManager.shared.MainKindsArray ?: @[]) {
            category = [candidate accessoryCategoryForID:categoryID];
            if (category) break;
        }
    }
    NSString *displayName = PPAccessoryBridgeTrimmedString(
        Language.isRTL ? category.nameAr : category.nameEn
    );
    if (displayName.length == 0) {
        NSString *generic = PPAccessoryBridgeTrimmedString([category displayName]);
        BOOL hasAr = PPAccessoryBridgeContainsArabicScript(generic);
        BOOL hasEn = PPAccessoryBridgeContainsLatinLetters(generic);
        if ((Language.isRTL && hasAr) || (!Language.isRTL && !hasAr && hasEn)) {
            displayName = generic;
        }
    }
    return displayName ?: @"";
}

+ (NSString *)typeNameForAccessory:(PetAccessory *)accessory
{
    return [PetAccessory typeTextForAccessory:accessory] ?: @"";
}

+ (NSString *)conditionNameForAccessory:(PetAccessory *)accessory
{
    return [PetAccessory conditionTextForAccessory:accessory] ?: @"";
}

+ (NSString *)stockTextForAccessory:(PetAccessory *)accessory
{
    return [accessory stockStatusText] ?: @"";
}

static BOOL PPAccessoryBridgeIsUniversalSizeCode(NSString *value)
{
    NSString *upper = [PPAccessoryBridgeTrimmedString(value) uppercaseString];
    if (upper.length == 0) return NO;
    NSSet<NSString *> *codes = [NSSet setWithArray:@[
        @"XXS", @"XS", @"S", @"M", @"L", @"XL", @"XXL", @"XXXL",
        @"2XL", @"3XL", @"4XL", @"5XL"
    ]];
    if ([codes containsObject:upper]) return YES;
    NSRegularExpression *dimensionRegex = [NSRegularExpression
        regularExpressionWithPattern:@"^[0-9٠-٩.,\\s×xX/*+-]+$"
                             options:0
                               error:nil];
    return [dimensionRegex numberOfMatchesInString:upper
                                           options:0
                                             range:NSMakeRange(0, upper.length)] > 0;
}

static NSString *PPAccessoryBridgeNormalizeWesternDigits(NSString *value)
{
    if (value.length == 0) return @"";
    NSMutableString *out = [NSMutableString stringWithCapacity:value.length];
    for (NSUInteger i = 0; i < value.length; i++) {
        unichar ch = [value characterAtIndex:i];
        if (ch >= 0x0660 && ch <= 0x0669) {
            [out appendFormat:@"%C", (unichar)('0' + (ch - 0x0660))];
        } else if (ch >= 0x06F0 && ch <= 0x06F9) {
            [out appendFormat:@"%C", (unichar)('0' + (ch - 0x06F0))];
        } else {
            [out appendFormat:@"%C", ch];
        }
    }
    return out;
}

static NSString *PPAccessoryBridgeLocalizedUnitToken(NSString *rawUnit, BOOL isRTL)
{
    NSString *trimmed = PPAccessoryBridgeTrimmedString(rawUnit);
    if (trimmed.length == 0) return @"";
    NSString *lower = [trimmed lowercaseString];
    if ([lower isEqualToString:@"kg"] || [lower isEqualToString:@"kgs"] ||
        [lower isEqualToString:@"kilogram"] || [lower isEqualToString:@"kilograms"] ||
        [trimmed isEqualToString:@"كجم"] || [trimmed isEqualToString:@"كغ"] ||
        [trimmed isEqualToString:@"كيلو"] || [trimmed isEqualToString:@"كيلوغرام"] ||
        [trimmed isEqualToString:@"كيلوجرام"]) {
        return isRTL ? @"كجم" : @"kg";
    }
    if ([lower isEqualToString:@"g"] || [lower isEqualToString:@"gm"] ||
        [lower isEqualToString:@"gram"] || [lower isEqualToString:@"grams"] ||
        [trimmed isEqualToString:@"جم"] || [trimmed isEqualToString:@"غ"] ||
        [trimmed isEqualToString:@"جرام"] || [trimmed isEqualToString:@"غرام"]) {
        return isRTL ? @"جم" : @"g";
    }
    if ([lower isEqualToString:@"mg"] || [trimmed isEqualToString:@"ملغ"] || [trimmed isEqualToString:@"مجم"]) {
        return isRTL ? @"ملغ" : @"mg";
    }
    if ([lower isEqualToString:@"ml"] || [lower isEqualToString:@"milliliter"] ||
        [lower isEqualToString:@"milliliters"] || [trimmed isEqualToString:@"مل"] ||
        [trimmed isEqualToString:@"ملل"]) {
        return isRTL ? @"مل" : @"ml";
    }
    if ([lower isEqualToString:@"l"] || [lower isEqualToString:@"liter"] ||
        [lower isEqualToString:@"liters"] || [lower isEqualToString:@"litre"] ||
        [lower isEqualToString:@"litres"] || [trimmed isEqualToString:@"لتر"]) {
        return isRTL ? @"لتر" : @"L";
    }
    if ([lower isEqualToString:@"cm"] || [trimmed isEqualToString:@"سم"]) {
        return isRTL ? @"سم" : @"cm";
    }
    if ([lower isEqualToString:@"mm"] || [trimmed isEqualToString:@"مم"]) {
        return isRTL ? @"مم" : @"mm";
    }
    if ([lower isEqualToString:@"oz"] || [trimmed isEqualToString:@"أونصة"]) {
        return isRTL ? @"أونصة" : @"oz";
    }
    if ([lower isEqualToString:@"lb"] || [lower isEqualToString:@"lbs"] || [trimmed isEqualToString:@"رطل"]) {
        return isRTL ? @"رطل" : @"lb";
    }
    if ([lower isEqualToString:@"pcs"] || [lower isEqualToString:@"pc"] ||
        [lower isEqualToString:@"piece"] || [lower isEqualToString:@"pieces"] ||
        [trimmed isEqualToString:@"قطعة"] || [trimmed isEqualToString:@"قطع"] ||
        [trimmed isEqualToString:@"حبة"]) {
        return isRTL ? @"قطعة" : @"pcs";
    }
    BOOL hasAr = PPAccessoryBridgeContainsArabicScript(trimmed);
    BOOL hasEn = PPAccessoryBridgeContainsLatinLetters(trimmed);
    if (isRTL && !hasAr && hasEn) return @"";
    if (!isRTL && hasAr) return @"";
    return trimmed;
}

static NSString *PPAccessoryBridgeSanitizeMeasurementString(NSString *rawValue, BOOL isRTL)
{
    NSString *trimmed = PPAccessoryBridgeTrimmedString(rawValue);
    if (trimmed.length == 0) return @"";
    if (PPAccessoryBridgeIsUniversalSizeCode(trimmed)) {
        return isRTL ? trimmed : PPAccessoryBridgeNormalizeWesternDigits(trimmed);
    }

    NSString *lower = [trimmed lowercaseString];
    if ([lower isEqualToString:@"small"] || [trimmed isEqualToString:@"صغير"]) {
        return isRTL ? @"صغير" : @"Small";
    }
    if ([lower isEqualToString:@"medium"] || [trimmed isEqualToString:@"وسط"] || [trimmed isEqualToString:@"متوسط"]) {
        return isRTL ? @"متوسط" : @"Medium";
    }
    if ([lower isEqualToString:@"large"] || [trimmed isEqualToString:@"كبير"]) {
        return isRTL ? @"كبير" : @"Large";
    }
    if ([lower isEqualToString:@"extra large"] || [trimmed isEqualToString:@"كبير جدا"] || [trimmed isEqualToString:@"كبير جداً"]) {
        return isRTL ? @"كبير جداً" : @"Extra Large";
    }

    // Parse simple `<number><optional space><unit>` expressions so units localize cleanly.
    NSString *western = PPAccessoryBridgeNormalizeWesternDigits(trimmed);
    NSRegularExpression *measureRegex = [NSRegularExpression
        regularExpressionWithPattern:@"^([0-9]+(?:\\.[0-9]+)?)\\s*([^0-9\\s]+)$"
                             options:0
                               error:nil];
    NSTextCheckingResult *match = [measureRegex firstMatchInString:western
                                                           options:0
                                                             range:NSMakeRange(0, western.length)];
    if (match && match.numberOfRanges == 3) {
        NSString *numStr = [western substringWithRange:[match rangeAtIndex:1]];
        NSString *unitRaw = [western substringWithRange:[match rangeAtIndex:2]];
        NSString *localizedUnit = PPAccessoryBridgeLocalizedUnitToken(unitRaw, isRTL);
        if (localizedUnit.length > 0) {
            NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:isRTL ? @"ar_QA" : @"en_QA"];
            formatter.maximumFractionDigits = 2;
            formatter.minimumFractionDigits = 0;
            double numeric = [numStr doubleValue];
            NSString *formattedNum = [formatter stringFromNumber:@(numeric)] ?: numStr;
            return [NSString stringWithFormat:@"%@ %@", formattedNum, localizedUnit];
        }
    }

    BOOL hasAr = PPAccessoryBridgeContainsArabicScript(trimmed);
    BOOL hasEn = PPAccessoryBridgeContainsLatinLetters(trimmed);
    if (!isRTL && hasAr) {
        return @"";
    }
    if (isRTL && !hasAr && hasEn) {
        return @"";
    }
    return trimmed;
}

+ (NSString *)weightTextForAccessory:(PetAccessory *)accessory
{
    BOOL isRTL = Language.isRTL;
    NSString *stored = PPAccessoryBridgeSanitizeMeasurementString(accessory.weightText, isRTL);
    if (stored.length > 0) {
        return stored;
    }
    if (!accessory.weight || accessory.weight.doubleValue <= 0.0) {
        return @"";
    }

    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:
        isRTL ? @"ar_QA" : @"en_QA"];
    formatter.maximumFractionDigits = 2;
    formatter.minimumFractionDigits = 0;
    NSString *number = [formatter stringFromNumber:accessory.weight] ?: @"";
    NSString *unit = PPAccessoryBridgeLocalizedUnitToken(accessory.weightUnit, isRTL);
    return unit.length > 0
        ? [NSString stringWithFormat:@"%@ %@", number, unit]
        : number;
}

+ (NSString *)sizeTextForAccessory:(PetAccessory *)accessory
{
    return PPAccessoryBridgeSanitizeMeasurementString(accessory.size, Language.isRTL);
}

+ (NSString *)locationNameForAccessory:(PetAccessory *)accessory
{
    NSString *city = [CitiesManager.shared cityNameForID:accessory.cityID];
    return PPAccessoryBridgeTrimmedString(city);
}

+ (NSString *)formattedDate:(NSDate *)date
{
    if (!date) {
        return @"";
    }
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:
        Language.isRTL ? @"ar_QA" : @"en_QA"];
    formatter.dateStyle = NSDateFormatterMediumStyle;
    formatter.timeStyle = NSDateFormatterNoStyle;
    return [formatter stringFromDate:date] ?: @"";
}

+ (NSString *)createdDateTextForAccessory:(PetAccessory *)accessory
{
    return [self formattedDate:accessory.createdAt];
}

+ (NSString *)expiryDateTextForAccessory:(PetAccessory *)accessory
{
    return [self formattedDate:accessory.expiryDate];
}

+ (BOOL)isUsedAccessory:(PetAccessory *)accessory
{
    return accessory.condition == AccessConditionsUsed;
}

+ (BOOL)isProviderMarketplaceAccessory:(PetAccessory *)accessory
{
    NSString *ownerID = PPAccessoryBridgeTrimmedString(accessory.ownerID);
    if (ownerID.length == 0 ||
        [[self currentUserID] isEqualToString:ownerID] ||
        [self isUsedAccessory:accessory]) {
        return NO;
    }
    if ([accessory.ownerType isEqualToString:@"partner"] ||
        [accessory.source isEqualToString:@"provider_marketplace"]) {
        return YES;
    }
    return YES;
}

+ (BOOL)isOwnAccessory:(PetAccessory *)accessory
{
    NSString *ownerID = PPAccessoryBridgeTrimmedString(accessory.ownerID);
    NSString *currentUserID = [self currentUserID];
    return ownerID.length > 0 &&
        currentUserID.length > 0 &&
        [ownerID isEqualToString:currentUserID];
}

+ (BOOL)isAccessoryUnavailable:(PetAccessory *)accessory
{
    // F-22: this is the app's nominal "is this unavailable" predicate, and it was
    // stock-blind — lifecycle flags only. Callers therefore had to write
    // `isUnavailable || quantity <= 0` everywhere, and any caller that forgot the
    // second half happily sold out-of-stock goods. Stock is now part of the answer,
    // sourced from the server's flag rather than re-derived here.
    return accessory.isBlocked ||
        accessory.isDeleted ||
        accessory.isDisabled ||
        accessory.isOutOfStock;
}

+ (BOOL)shouldShowCartForAccessory:(PetAccessory *)accessory
{
    return ![self isUsedAccessory:accessory];
}

+ (NSInteger)cartQuantityForAccessory:(PetAccessory *)accessory
{
    return [CartManager.sharedManager quantityForAccessory:accessory];
}

+ (NSInteger)cartItemsCount
{
    return [CartManager.sharedManager totalItemsCount];
}

+ (void)commitCartQuantity:(NSInteger)quantity
             forViewModel:(PPUniversalCellViewModel *)model
       fromViewController:(nullable UIViewController *)viewController
               completion:(PPUniversalCartCompletion)completion
{
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self commitCartQuantity:quantity forViewModel:model
                  fromViewController:viewController completion:completion];
        });
        return;
    }

    PetAccessory *accessory = [PPUniversalCellSwiftUIBridge accessoryForViewModel:model];
    if (!viewController || quantity < 0 || model.isSkeleton || !accessory.accessoryID.length ||
        ![PPUniversalCellSwiftUIBridge usesQuantityControlForViewModel:model] ||
        [PPUniversalCellSwiftUIBridge requiresVariantSelectionForViewModel:model]) {
        completion(NO, NO);
        return;
    }

    CartManager *cart = CartManager.sharedManager;
    CartItem *item = [cart getCartItemForItemID:accessory.accessoryID];
    // Recheck the live ceiling before increasing. A sell-out must still allow
    // the customer to reduce or remove an existing line.
    if (quantity > item.quantity) {
        NSInteger stock = accessory.quantity;
        if (!accessory.isPurchasable || stock == NSNotFound || quantity > stock) {
            completion(NO, NO);
            return;
        }
    }

    if (!item && quantity > 0) {
        // A provider decision needs a live presenter. The add path owns its
        // existing haptics and analytics, while the card confirms inline.
        if (!PPAccessoryResolvedPresenter(viewController).viewIfLoaded.window) {
            completion(NO, NO);
            return;
        }
        [self pp_addAccessory:accessory
                     quantity:quantity
           fromViewController:viewController
            showsSuccessToast:NO
        waitsForConfirmedSync:NO
                   completion:^(PPAccessoryCartResultCode result, NSInteger addedQuantity,
                                NSInteger cartQuantity, NSInteger remainingStock) {
            completion(result == PPAccessoryCartResultCodeSuccess && addedQuantity > 0,
                       result == PPAccessoryCartResultCodeCancelled);
        }];
        return;
    }

    if (!item || ![self isSignedIn]) {
        completion(NO, NO);
        return;
    }

    void (^finishEdit)(BOOL) = ^(BOOL accepted) {
        PPCommerceFeedbackEvent event = quantity == 0
            ? PPCommerceFeedbackEventCartItemRemoved
            : PPCommerceFeedbackEventCartQuantityChanged;
        [PPCommerceFeedbackManager.shared
         playEvent:accepted ? event : PPCommerceFeedbackEventPaymentFailure];
        completion(accepted, NO);
    };
    if (quantity == 0) {
        // The legacy viewer's fire-and-forget remover cannot report rejection.
        [cart removeItem:item completion:finishEdit];
        return;
    }

    [self updateCartQuantity:quantity forAccessory:accessory
                  completion:^(BOOL succeeded, NSInteger cartQuantity, NSInteger remainingStock) {
        finishEdit(succeeded && cartQuantity == quantity);
    }];
}

+ (void)updateCartQuantity:(NSInteger)quantity
              forAccessory:(PetAccessory *)accessory
                completion:(void (^)(BOOL,
                                     NSInteger,
                                     NSInteger))completion
{
    void (^finish)(BOOL) = ^(BOOL succeeded) {
        NSInteger cartQuantity =
            [CartManager.sharedManager quantityForAccessory:accessory];
        NSInteger remainingStock =
            MAX(0, accessory.quantity - cartQuantity);
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(succeeded, cartQuantity, remainingStock);
        });
    };

    if (!accessory || ![self isSignedIn]) {
        finish(NO);
        return;
    }

    CartManager *cartManager = CartManager.sharedManager;
    CartItem *item =
        [cartManager getCartItemForItemID:accessory.accessoryID];
    if (!item) {
        finish(NO);
        return;
    }

    NSInteger requestedQuantity = MAX(quantity, 0);
    if (requestedQuantity == 0) {
        [cartManager removeItemForAccessory:accessory];
        finish(YES);
        return;
    }

    // Restored variant lines may have no session stock hint, and non-default
    // variants need not exist in the catalogue list cache. The selected product
    // was resolved by the viewer; give CartManager that same per-product ceiling.
    item.stockQuantity = accessory.isPurchasable ? MAX(accessory.quantity, 0) : 0;
    [cartManager updateQuantity:requestedQuantity
                         forItem:item
                      completion:^(BOOL succeeded) {
        finish(succeeded);
    }];
}

+ (PPAccessoryCheckoutPreview *)checkoutPreviewForAccessory:(PetAccessory *)accessory
                                                    quantity:(NSInteger)quantity
{
    NSInteger safeQuantity = MAX(quantity, 1);
    CartManager *cartManager = CartManager.sharedManager;
    CartItem *item =
        [[CartItem alloc] initWithAccessory:accessory quantity:safeQuantity];
    PPCartAddProjection *projection =
        [cartManager projectionForAddingItem:item];
    BOOL requiresProviderSwitch = projection
        ? projection.requiresProviderSwitch
        : [cartManager shouldConfirmProviderSwitchForItem:item];
    double selectionSubtotal = projection
        ? projection.selectionSubtotal
        : MAX(0.0, item.lineSubtotal);
    double projectedSubtotal = projection
        ? projection.projectedSubtotal
        : cartManager.subtotalAmount;
    NSInteger projectedUnits = projection
        ? projection.totalUnits
        : cartManager.totalItemsCount;

    return [[PPAccessoryCheckoutPreview alloc]
        initWithSelectionTotalText:
            PPAccessoryBridgeFormattedCurrency(@(selectionSubtotal))
                 cartSubtotalText:
            PPAccessoryBridgeFormattedCurrency(@(projectedSubtotal))
                       unitsCount:projectedUnits
           requiresProviderSwitch:requiresProviderSwitch
                        canCommit:projection != nil];
}

+ (UserModel *)officialSupportOwner
{
    UserModel *user = [UserModel new];
    user.ID = PPAccessoryOfficialSupportUserID;
    user.UserName =
        [self localizedTextForKey:@"accessory_view_store_name"
                         fallback:@"Pure Pets Marketplace"];
    user.UserImageUrl =
        [NSURL URLWithString:PPAccessorySupportAvatarToken];
    return user;
}

+ (nullable id)listenToAccessoryID:(NSString *)accessoryID
                           onChange:(void (^)(PetAccessory * _Nullable updatedAccessory))onChange
{
    if (!onChange) {
        return nil;
    }
    return [self listenToAccessoryID:accessoryID
                            onUpdate:^(PPAccessoryLiveUpdateStatus status,
                                       PetAccessory * _Nullable updatedAccessory) {
        onChange(
            status == PPAccessoryLiveUpdateStatusUpdated
                ? updatedAccessory
                : nil
        );
    }];
}

+ (nullable id)listenToAccessoryID:(NSString *)accessoryID
                           onUpdate:(void (^)(PPAccessoryLiveUpdateStatus,
                                              PetAccessory * _Nullable))onUpdate
{
    NSString *cleanID = PPAccessoryBridgeTrimmedString(accessoryID);
    if (cleanID.length == 0 || !onUpdate) {
        return nil;
    }
    FIRFirestore *db = [FIRFirestore firestore];
    FIRDocumentReference *ref = [[db collectionWithPath:@"petAccessories"] documentWithPath:cleanID];
    // A metadata-only acknowledgement can turn an unchanged cached preview
    // into server-confirmed price and stock. Never commit a local deletion.
    return [ref addSnapshotListenerWithIncludeMetadataChanges:YES listener:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error || !snapshot || snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) {
            dispatch_async(dispatch_get_main_queue(), ^{
                onUpdate(PPAccessoryLiveUpdateStatusFailed, nil);
            });
            return;
        }
        if (!snapshot.exists) {
            dispatch_async(dispatch_get_main_queue(), ^{
                onUpdate(PPAccessoryLiveUpdateStatusMissing, nil);
            });
            return;
        }
        PetAccessory *acc = [[PetAccessory alloc] initWithDictionary:snapshot.data documentID:snapshot.documentID];
        dispatch_async(dispatch_get_main_queue(), ^{
            onUpdate(PPAccessoryLiveUpdateStatusUpdated, acc);
        });
    }];
}

+ (void)fetchOwnerForAccessory:(PetAccessory *)accessory
                    completion:(void (^)(UserModel * _Nullable,
                                         NSError * _Nullable))completion
{
    NSString *ownerID = PPAccessoryBridgeTrimmedString(accessory.ownerID);
    if (ownerID.length == 0 || [ownerID isEqualToString:@"unknown"]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil, nil);
        });
        return;
    }
    if ([ownerID isEqualToString:PPAccessoryOfficialSupportUserID]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion([self officialSupportOwner], nil);
        });
        return;
    }
    UserModel *currentUser = UserManager.sharedManager.currentUser;
    if (currentUser &&
        [currentUser.ID isEqualToString:ownerID]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(currentUser, nil);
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

+ (void)fetchProviderProfileImageURLForOwnerID:(NSString *)ownerID
                                    completion:(void (^)(NSString * _Nullable))completion
{
    [self fetchProviderProfileImageURLForOwnerID:ownerID
                                    providerType:@"marketplace"
                                      completion:completion];
}

+ (void)fetchProviderProfileImageURLForOwnerID:(NSString *)ownerID
                                  providerType:(NSString *)providerType
                                    completion:(void (^)(NSString * _Nullable))completion
{
    if (!completion) {
        NSLog(@"[PPAccessoryViewer][SellerImage] Missing completion while fetching provider profile image for ownerID=%@", ownerID ?: @"<nil>");
        return;
    }

    NSString *cleanOwnerID = PPAccessoryBridgeTrimmedString(ownerID);
    if (cleanOwnerID.length == 0 ||
        [cleanOwnerID isEqualToString:@"unknown"] ||
        [cleanOwnerID isEqualToString:PPAccessoryOfficialSupportUserID]) {
        NSLog(@"[PPAccessoryViewer][SellerImage] Skipping provider profile fetch because ownerID is invalid or official support. ownerID=%@", ownerID ?: @"<nil>");
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil);
        });
        return;
    }

    NSString *normalizedProviderType =
        [PPAccessoryBridgeTrimmedString(providerType) lowercaseString];
    NSString *profileType =
        [normalizedProviderType isEqualToString:@"pharmacy"] ? @"pharmacy" : @"marketplace";
    NSString *profileID =
        [NSString stringWithFormat:@"%@_%@", cleanOwnerID, profileType];
    NSLog(@"[PPAccessoryViewer][SellerImage] Fetching provider profile image. ownerID=%@ profileID=%@", cleanOwnerID, profileID);
    FIRDocumentReference *profileRef =
        [[[FIRFirestore firestore] collectionWithPath:@"providerProfiles"]
         documentWithPath:profileID];
    [profileRef getDocumentWithCompletion:^(
        FIRDocumentSnapshot * _Nullable snapshot,
        NSError * _Nullable error
    ) {
        NSString *imageURL = nil;
        if (error) {
            NSLog(@"[PPAccessoryViewer][SellerImage] Provider profile fetch failed. ownerID=%@ profileID=%@ error=%@", cleanOwnerID, profileID, error.localizedDescription ?: error);
        } else if (!snapshot.exists) {
            NSLog(@"[PPAccessoryViewer][SellerImage] Provider profile document does not exist. ownerID=%@ profileID=%@", cleanOwnerID, profileID);
        } else {
            imageURL =
                PPAccessoryBridgeProviderProfileImageURL(snapshot.data ?: @{});
        }
        NSLog(@"[PPAccessoryViewer][SellerImage] Provider profile fetch resolved. ownerID=%@ profileID=%@ imageURL=%@", cleanOwnerID, profileID, imageURL.length > 0 ? imageURL : @"<nil>");
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(imageURL.length > 0 ? imageURL : nil);
        });
    }];
}

+ (void)fetchSuggestionsForAccessory:(PetAccessory *)accessory
                          completion:(void (^)(NSArray<PetAccessory *> *,
                                               BOOL,
                                               NSError * _Nullable))completion
{
    void (^categoryFallback)(void) = ^{
        [PetAccessoryManager
         fetchSuggestedAccessoriesForAccess:accessory
         completion:^(NSArray<PetAccessory *> *items) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(items ?: @[], NO, nil);
            });
        }];
    };

    if (![self isProviderMarketplaceAccessory:accessory]) {
        categoryFallback();
        return;
    }

    [PetAccessoryManager
     fetchProviderMarketplaceAccessoriesForOwnerID:accessory.ownerID
     excludingAccessory:accessory
     completionWithError:^(NSArray<PetAccessory *> *items,
                           NSError * _Nullable error) {
        if (items.count >= 2) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(items, YES, error);
            });
        } else {
            categoryFallback();
        }
    }];
}

+ (void)fetchVariantFamilyForAccessory:(PetAccessory *)accessory
                            completion:(void (^)(NSArray<NSDictionary<NSString *, id> *> *,
                                                 NSString * _Nullable,
                                                 NSError * _Nullable))completion
{
    if (!completion) { return; }

    // No family id means standalone. Return empty without touching Firestore —
    // most products are not variants, and a colour rail must cost them nothing.
    NSString *familyID = accessory.productFamilyId;
    if (![familyID isKindOfClass:[NSString class]] || familyID.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(@[], nil, nil);
        });
        return;
    }

    [PetAccessoryManager
     fetchProductFamilyWithID:familyID
     completion:^(NSDictionary * _Nullable family, NSError * _Nullable error) {
        if (error || !family) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(@[], nil, error);
            });
            return;
        }

        NSArray *rawVariants = family[@"variants"];
        if (![rawVariants isKindOfClass:[NSArray class]]) {
            rawVariants = @[];
        }
        NSMutableArray<NSDictionary<NSString *, id> *> *variants =
            [NSMutableArray arrayWithCapacity:rawVariants.count];
        for (id entry in rawVariants) {
            if ([entry isKindOfClass:[NSDictionary class]]) {
                [variants addObject:entry];
            }
        }

        // `variantAxis` lives only on the family document — it is not stamped onto
        // member products — so this is the only place the client can learn it.
        NSString *axis = family[@"variantAxis"];
        if (![axis isKindOfClass:[NSString class]] || axis.length == 0) {
            axis = nil;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            completion(variants, axis, nil);
        });
    }];
}

+ (void)fetchProductFamilyForAccessory:(PetAccessory *)accessory
                            completion:(void (^)(NSDictionary<NSString *, id> * _Nullable family,
                                                 NSError * _Nullable error))completion
{
    if (!completion) { return; }

    NSString *familyID = accessory.productFamilyId;
    if (![familyID isKindOfClass:[NSString class]] || familyID.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil, nil);
        });
        return;
    }

    [PetAccessoryManager
     fetchProductFamilyWithID:familyID
     completion:^(NSDictionary * _Nullable family, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(family, error);
        });
    }];
}

+ (void)fetchAccessoryWithID:(NSString *)accessoryID
                  completion:(void (^)(PetAccessory * _Nullable,
                                       NSError * _Nullable))completion
{
    if (!completion) { return; }
    [PetAccessoryManager fetchAccessoryWithID:accessoryID completion:completion];
}

+ (void)loadFavoriteForAccessoryID:(NSString *)accessoryID
                        completion:(void (^)(BOOL,
                                             NSError * _Nullable))completion
{
    NSString *userID = [self currentUserID];
    if (![self isSignedIn] || userID.length == 0 ||
        accessoryID.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(NO, nil);
        });
        return;
    }

    [PetAdManager isAdFavorited:accessoryID
                        forUser:userID
                     collection:@"favoritesAccessories"
                     completion:^(BOOL favorited) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(favorited, nil);
        });
    }];
}

+ (void)setFavorite:(BOOL)isFavorite
      accessoryID:(NSString *)accessoryID
        completion:(void (^)(NSError * _Nullable))completion
{
    NSString *userID = [self currentUserID];
    if (![self isSignedIn] || userID.length == 0 ||
        accessoryID.length == 0) {
        NSError *error =
            [NSError errorWithDomain:PPAccessoryViewerBridgeErrorDomain
                                code:1001
                            userInfo:@{
            NSLocalizedDescriptionKey:
                [self localizedTextForKey:@"accessory_view_sign_in_required"
                                 fallback:@"Sign in to continue."]
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(error);
        });
        return;
    }

    if (isFavorite) {
        [PetAdManager addFavoriteAdWithID:accessoryID
                               collection:@"favoritesAccessories"
                                forUserID:userID
                               completion:^(NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(error);
            });
        }];
    } else {
        [PetAdManager removeFavoriteAdWithID:accessoryID
                                  collection:@"favoritesAccessories"
                                   forUserID:userID
                                  completion:^(NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(error);
            });
        }];
    }
}

+ (void)registerStockNotificationForAccessory:(PetAccessory *)accessory
                                    completion:(void (^)(BOOL))completion
{
    if (![accessory isKindOfClass:PetAccessory.class]) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(NO);
            });
        }
        return;
    }

    PPCellContext context =
        accessory.isFood ? PPCellForFood : PPCellForMarket;
    PPUniversalCellViewModel *viewModel =
        [[PPUniversalCellViewModel alloc] initWithModel:accessory
                                                context:context];
    [PPUniversalCellSwiftUIBridge
     registerStockNotificationForViewModel:viewModel
     completion:^(BOOL succeeded) {
        if (completion) {
            completion(succeeded);
        }
    }];
}

+ (void)addAccessory:(PetAccessory *)accessory
             quantity:(NSInteger)quantity
   fromViewController:(UIViewController *)viewController
            completion:(void (^)(PPAccessoryCartResultCode,
                                 NSInteger,
                                 NSInteger,
                                 NSInteger))completion
{
    [self pp_addAccessory:accessory
                 quantity:quantity
       fromViewController:viewController
        showsSuccessToast:YES
    waitsForConfirmedSync:NO
                completion:completion];
}

+ (void)prepareAccessoryForCheckout:(PetAccessory *)accessory
                            quantity:(NSInteger)quantity
                  fromViewController:(UIViewController *)viewController
                           completion:(void (^)(PPAccessoryCartResultCode,
                                                NSInteger,
                                                NSInteger,
                                                NSInteger))completion
{
    [self pp_addAccessory:accessory
                 quantity:quantity
       fromViewController:viewController
        showsSuccessToast:NO
    waitsForConfirmedSync:YES
                completion:completion];
}

+ (void)beginDirectCheckoutForAccessory:(PetAccessory *)accessory
                               quantity:(NSInteger)quantity
                     fromViewController:(UIViewController *)viewController
                             completion:(void (^)(PPAccessoryCartResultCode))completion
{
    [PPCommerceFeedbackManager.shared
     playEvent:PPCommerceFeedbackEventPaymentAction];

    void (^finish)(PPAccessoryCartResultCode) =
        ^(PPAccessoryCartResultCode result) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(result);
        });
    };

    NSString *accessoryID =
        PPAccessoryBridgeTrimmedString(accessory.accessoryID);
    if (![accessory isKindOfClass:PetAccessory.class] ||
        accessoryID.length == 0 ||
        [self isAccessoryUnavailable:accessory]) {
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
        finish(PPAccessoryCartResultCodeUnavailable);
        return;
    }

    if (![self isNetworkAvailable]) {
        UIViewController *presenter =
            PPAccessoryResolvedPresenter(viewController);
        [PPAlertHelper showWarningIn:presenter
                              title:[self localizedTextForKey:
                                     @"offline_action_title"
                                                          fallback:@"You're offline"]
                           subtitle:[self localizedTextForKey:
                                     @"offline_action_message"
                                                          fallback:@"Check your connection and try again."]
                         completion:nil];
        finish(PPAccessoryCartResultCodeOffline);
        return;
    }

    if (![self isSignedIn]) {
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
        [UserManager showPromptOnTopController];
        finish(PPAccessoryCartResultCodeAuthenticationRequired);
        return;
    }

    NSInteger requestedQuantity = MAX(quantity, 0);
    NSInteger availableStock = MAX(accessory.quantity, 0);
    if (requestedQuantity <= 0 ||
        availableStock <= 0 ||
        requestedQuantity > availableStock) {
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
        UIViewController *presenter =
            PPAccessoryResolvedPresenter(viewController);
        [PPAlertHelper showWarningIn:presenter
                               title:[self localizedTextForKey:@"Out of stock"
                                                      fallback:@"Out of stock"]
                            subtitle:nil
                          completion:nil];
        finish(PPAccessoryCartResultCodeOutOfStock);
        return;
    }

    CartItem *item =
        [[CartItem alloc] initWithAccessory:accessory
                                    quantity:requestedQuantity];
    UIViewController *presenter =
        PPAccessoryResolvedPresenter(viewController);
    UIViewController *routeSource =
        presenter.navigationController ? presenter : viewController;
    BOOL didOpen =
        [PPSelectPaymentVC pushFromViewController:routeSource
                                     checkoutItems:@[item]];
    if (!didOpen) {
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
        finish(PPAccessoryCartResultCodeFailed);
        return;
    }

    finish(PPAccessoryCartResultCodeSuccess);
}

+ (void)pp_addAccessory:(PetAccessory *)accessory
                quantity:(NSInteger)quantity
      fromViewController:(UIViewController *)viewController
       showsSuccessToast:(BOOL)showsSuccessToast
   waitsForConfirmedSync:(BOOL)waitsForConfirmedSync
               completion:(void (^)(PPAccessoryCartResultCode,
                                    NSInteger,
                                    NSInteger,
                                    NSInteger))completion
{
    [PPCommerceFeedbackManager.shared
     playEvent:PPCommerceFeedbackEventPaymentAction];

    void (^finish)(PPAccessoryCartResultCode, NSInteger) =
        ^(PPAccessoryCartResultCode result, NSInteger addedQuantity) {
        NSInteger cartQuantity =
            [CartManager.sharedManager quantityForAccessory:accessory];
        NSInteger remaining = MAX(0, accessory.quantity - cartQuantity);
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(result, addedQuantity, cartQuantity, remaining);
        });
    };

    if ([self isAccessoryUnavailable:accessory]) {
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
        finish(PPAccessoryCartResultCodeUnavailable, 0);
        return;
    }
    if (![self isNetworkAvailable]) {
        UIViewController *presenter =
            PPAccessoryResolvedPresenter(viewController);
        [PPAlertHelper showWarningIn:presenter
                              title:[self localizedTextForKey:
                                     @"offline_action_title"
                                                          fallback:@"You're offline"]
                           subtitle:[self localizedTextForKey:
                                     @"offline_action_message"
                                                          fallback:@"Check your connection and try again."]
                         completion:nil];
        finish(PPAccessoryCartResultCodeOffline, 0);
        return;
    }
    if (![self isSignedIn]) {
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
        [UserManager showPromptOnTopController];
        finish(PPAccessoryCartResultCodeAuthenticationRequired, 0);
        return;
    }

    NSInteger stock = MAX(accessory.quantity, 0);
    NSInteger existing =
        [CartManager.sharedManager quantityForAccessory:accessory];
    NSInteger requested = MAX(quantity, 1);
    NSInteger available = MAX(0, stock - existing);
    if (stock <= 0 || available <= 0) {
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
        UIViewController *presenter =
            PPAccessoryResolvedPresenter(viewController);
        [PPAlertHelper showWarningIn:presenter
                               title:[self localizedTextForKey:@"Out of stock"
                                                      fallback:@"Out of stock"]
                            subtitle:nil
                          completion:nil];
        finish(PPAccessoryCartResultCodeOutOfStock, 0);
        return;
    }

    NSInteger safeQuantity = MIN(requested, available);
    CartItem *item =
        [[CartItem alloc] initWithAccessory:accessory quantity:safeQuantity];
    UIViewController *presenter =
        PPAccessoryResolvedPresenter(viewController);
    CartManager *cartManager = CartManager.sharedManager;

    __block NSInteger quantityBeforeCommit = existing;
    void (^handleAddResult)(BOOL, BOOL) =
        ^(BOOL didAdd, BOOL didCancel) {
        if (didCancel) {
            finish(PPAccessoryCartResultCodeCancelled, 0);
            return;
        }
        if (!didAdd) {
            [PPCommerceFeedbackManager.shared
             playEvent:PPCommerceFeedbackEventPaymentFailure];
            finish(PPAccessoryCartResultCodeFailed, 0);
            return;
        }

        // CartManager can clamp again against a fresher/lower catalogue ceiling.
        // Report the selected line's actual local change, never the requested
        // amount as though it were committed. This is not a server sync receipt.
        NSInteger confirmedQuantity =
            [cartManager quantityForAccessory:accessory];
        NSInteger actualAddedQuantity = MAX(0, confirmedQuantity - quantityBeforeCommit);

        [PPAnalytics logAddToCartItemID:accessory.accessoryID
                                   name:accessory.name
                               category:[NSString stringWithFormat:
                                         @"acc-%ld",
                                         (long)accessory.petMainCategoryID]
                                  price:accessory.finalPrice.doubleValue
                               quantity:actualAddedQuantity];

        NSString *message = [NSString stringWithFormat:
            [self localizedTextForKey:@"accessory_view_added_quantity_format"
                             fallback:@"Added %@"],
            [NSNumberFormatter localizedStringFromNumber:@(actualAddedQuantity)
                                             numberStyle:NSNumberFormatterDecimalStyle]];
        if (showsSuccessToast) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [PPAddToCartSuccessToast showWithTitle:
                    [self localizedTextForKey:@"AddedToCart" fallback:@"Added"]
                                            subtitle:message];
            });
        }

        if ([viewController isKindOfClass:AccessViewerVC.class]) {
            AccessViewerVC *viewerController =
                (AccessViewerVC *)viewController;
            [viewerController.QtyDelegate updateCartAndReloadCollection];
        }
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventCartQuantityChanged];
        finish(PPAccessoryCartResultCodeSuccess, actualAddedQuantity);
    };

    void (^commitPreparedItem)(void) = ^{
        quantityBeforeCommit = [cartManager quantityForAccessory:accessory];
        if (waitsForConfirmedSync) {
            [cartManager addItemAndWaitForSync:item
                                    completion:^(BOOL succeeded) {
                handleAddResult(succeeded, NO);
            }];
            return;
        }

        [cartManager addItem:item
            presentingViewController:presenter
                       completion:handleAddResult];
    };

    if ([cartManager shouldConfirmProviderSwitchForItem:item]) {
        CartItem *currentItem = cartManager.cartItems.firstObject;
        NSString *currentFallback =
            currentItem.name.length > 0
                ? [NSString stringWithFormat:
                    [self localizedTextForKey:
                        @"accessory_view_provider_for_product_format"
                                         fallback:@"Seller for %@"],
                    currentItem.name]
                : [self localizedTextForKey:
                    @"accessory_view_current_provider_fallback"
                                     fallback:@"Current seller"];
        NSString *newFallback =
            accessory.name.length > 0
                ? [NSString stringWithFormat:
                    [self localizedTextForKey:
                        @"accessory_view_provider_for_product_format"
                                         fallback:@"Seller for %@"],
                    accessory.name]
                : [self localizedTextForKey:
                    @"accessory_view_new_provider_fallback"
                                     fallback:@"New seller"];
        NSString *currentProvider =
            PPAccessoryBridgeProviderDisplayName(
                currentItem.providerID,
                currentFallback
            );
        NSString *newProvider =
            PPAccessoryBridgeProviderDisplayName(
                item.providerID,
                newFallback
            );
        NSString *messageFormat =
            [self localizedTextForKey:
                @"accessory_view_provider_switch_message_format"
                             fallback:
                @"Current provider: %@\nCurrent cart: %@ items · %@\nNew provider: %@\nQuantity to add: %@\n\nStarting a new cart removes the current items."];
        NSString *message =
            [NSString stringWithFormat:
                messageFormat,
                currentProvider,
                PPAccessoryBridgeFormattedInteger(
                    cartManager.totalItemsCount
                ),
                PPAccessoryBridgeFormattedCurrency(
                    @(cartManager.subtotalAmount)
                ),
                newProvider,
                PPAccessoryBridgeFormattedInteger(safeQuantity)];
        NSString *title =
            [NSString stringWithFormat:
                @"⚠︎ %@",
                [self localizedTextForKey:
                    @"cart_provider_switch_title"
                                     fallback:
                    @"Cart belongs to another provider"]];
        [PPAlertHelper showThreeActionConfirmationIn:presenter
                                               title:title
                                            subtitle:message
                                       primaryButton:[self localizedTextForKey:@"accessory_view_start_new_cart" fallback:@"Start new cart & add"]
                                        primaryStyle:UIAlertActionStyleDestructive
                                     secondaryButton:[self localizedTextForKey:@"accessory_view_view_current_cart" fallback:@"View current cart"]
                                      secondaryStyle:UIAlertActionStyleDefault
                                      tertiaryButton:[self localizedTextForKey:@"cart_provider_switch_cancel" fallback:@"Cancel"]
                                       tertiaryStyle:UIAlertActionStyleCancel
                                        primaryBlock:^{
            [cartManager clearCartAndSyncToFirestoreWithCompletion:^(BOOL cleared) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!cleared) {
                        handleAddResult(NO, NO);
                        return;
                    }
                    commitPreparedItem();
                });
            }];
        } secondaryBlock:^{
            handleAddResult(NO, YES);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self openCartFromViewController:presenter];
            });
        } tertiaryBlock:^{
            handleAddResult(NO, YES);
        }];
        return;
    }

    commitPreparedItem();
}

+ (nullable NSString *)officialMarketplaceNameForUserID:(nullable NSString *)userID
{
    if (![PPAccessoryBridgeTrimmedString(userID) isEqualToString:PPAccessoryOfficialSupportUserID]) {
        return nil;
    }
    return [self localizedTextForKey:@"accessory_view_store_name"
                           fallback:@"Pure Pets Marketplace"];
}

+ (NSString *)displayNameForUser:(UserModel *)user
{
    NSString *officialName = [self officialMarketplaceNameForUserID:user.ID];
    if (officialName.length > 0) return officialName;
    NSString *name = [user bestDisplayName];
    return name.length > 0
        ? name
        : [self localizedTextForKey:@"accessory_view_seller_title"
                           fallback:@"Seller"];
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
    NSString *phone = PPAccessoryBridgeTrimmedString(user.MobileNo);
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

+ (void)shareAccessory:(PetAccessory *)accessory
     fromViewController:(UIViewController *)viewController
{
    [PetAccessory sharePetAccessory:accessory
                 fromViewController:PPAccessoryResolvedPresenter(viewController)
                         sourceView:viewController.view];
    [self trackInteractionCode:PPItemInteractionTypeShare
                  forAccessory:accessory];
    [PPCommerceFeedbackManager.shared
     playEvent:PPCommerceFeedbackEventPaymentAction];
}

+ (void)callOwner:(UserModel *)owner
      accessory:(PetAccessory *)accessory
fromViewController:(UIViewController *)viewController
{
    [self trackInteractionCode:PPItemInteractionTypeCall
                  forAccessory:accessory];
    NSString *phone = [self phoneNumberForUser:owner];
    UIViewController *presenter =
        PPAccessoryResolvedPresenter(viewController);
    if (phone.length == 0) {
        [PPAlertHelper
         showInfoIn:presenter
         title:[self localizedTextForKey:@"No Number"
                                fallback:@"No Number"]
         subtitle:[self localizedTextForKey:@"This user has no phone number"
                                   fallback:@"This user has no phone number"]];
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
        return;
    }
    [AppClasses callPhoneNumber:phone fromViewController:presenter];
    [PPCommerceFeedbackManager.shared
     playEvent:PPCommerceFeedbackEventPaymentAction];
}

+ (void)chatWithOwner:(UserModel *)owner
          accessory:(PetAccessory *)accessory
fromViewController:(UIViewController *)viewController
{
    [self chatWithOwner:owner accessory:accessory inquiryDraft:nil fromViewController:viewController];
}

+ (void)chatWithOwner:(UserModel *)owner
            accessory:(PetAccessory *)accessory
         inquiryDraft:(nullable NSString *)draft
   fromViewController:(UIViewController *)viewController
{
    if (!owner || !accessory) return;
    NSString *question = PPAccessoryBridgeTrimmedString(draft);
    NSString *accountID = [[self currentUserID] copy];
    NSString *sellerID = PPAccessoryBridgeTrimmedString(accessory.ownerID);
    NSString *productID = [accessory.accessoryID copy];
    BOOL isSupport = [sellerID isEqualToString:PPAccessoryOfficialSupportUserID];
    UIViewController *presenter = PPAccessoryResolvedPresenter(viewController);
    if (![self isSignedIn] || !accountID.length) {
        [UserManager showPromptOnTopController];
        return;
    }

    // The seller profile can also open a chat without a draft. Recheck the
    // original account, product and recipient on retry and before handoff.
    BOOL (^canPresent)(void) = ^BOOL{
        return [accountID isEqualToString:[self currentUserID]] &&
            [accountID isEqualToString:FIRAuth.auth.currentUser.uid] &&
            productID.length && [productID isEqualToString:accessory.accessoryID] &&
            sellerID.length && [sellerID isEqualToString:owner.ID] &&
            [sellerID isEqualToString:accessory.ownerID] && ![self isOwnAccessory:accessory] &&
            (!draft || isSupport || [self isChatAllowedForUser:owner]);
    };
    if ((draft && (!question.length || question.length > 4000)) || !canPresent()) {
        [PPAlertHelper showErrorIn:presenter
                             title:kLang(@"SomethingWentWrong")
                          subtitle:kLang(@"chat_start_failed_message")];
        return;
    }

    [self trackInteractionCode:PPItemInteractionTypeChat forAccessory:accessory];
    if (draft && isSupport) {
        // Keep product context in the editable support inquiry.
        [ChManager.sharedManager openSupportChatFromController:presenter
                                           initialInquiryDraft:question
                                                  generalTopic:nil
                                                    canPresent:canPresent
                                                    completion:nil];
        return;
    }
    [ChManager.sharedManager openChatFromController:presenter
                                              user:owner
                                           peerUID:nil
                                       contextType:nil
                                         contextID:nil
                                             petAd:nil
                                         accessory:accessory
                                      inquiryDraft:draft ? question : nil
                                        canPresent:canPresent
                                        completion:nil];
    [PPCommerceFeedbackManager.shared
     playEvent:PPCommerceFeedbackEventPaymentAction];
}

+ (void)openSupportFromViewController:(UIViewController *)viewController
{
    [PPCommerceFeedbackManager.shared
     playEvent:PPCommerceFeedbackEventPaymentAction];
    [ChManager.sharedManager
     openSupportChatFromController:
        PPAccessoryResolvedPresenter(viewController)];
}

+ (void)openCartFromViewController:(UIViewController *)viewController
{
    CartViewController *cart = [[CartViewController alloc] init];
    UIViewController *presenter =
        PPAccessoryResolvedPresenter(viewController);
    UINavigationController *navigation =
        presenter.navigationController ?: viewController.navigationController;
    if (navigation) {
        [navigation pushViewController:cart animated:YES];
    } else if (presenter == viewController && [viewController isKindOfClass:SellerProfileVC.class] &&
               !viewController.isBeingDismissed) {
        // A product card can present the shopfront directly without a navigation stack.
        PPNavigationController *wrapper = [[PPNavigationController alloc] initWithRootViewController:cart];
        wrapper.modalPresentationStyle = UIModalPresentationFullScreen;
        [presenter presentViewController:wrapper animated:YES completion:nil];
    }
}

+ (BOOL)openPaymentSelectionFromViewController:(UIViewController *)viewController
{
    UIViewController *presenter =
        PPAccessoryResolvedPresenter(viewController);
    UIViewController *routeSource =
        presenter.navigationController ? presenter : viewController;
    BOOL didOpen =
        [PPSelectPaymentVC pushFromViewController:routeSource];
    if (!didOpen) {
        [PPCommerceFeedbackManager.shared
         playEvent:PPCommerceFeedbackEventPaymentFailure];
    }
    return didOpen;
}

+ (void)openSellerProfileForAccessory:(PetAccessory *)accessory
                                owner:(UserModel *)owner
                          suggestions:(NSArray<PetAccessory *> *)suggestions
                   fromViewController:(UIViewController *)viewController
{
    NSString *ownerID = PPAccessoryBridgeTrimmedString(accessory.ownerID);
    NSMutableArray<PetAccessory *> *items = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSArray<PetAccessory *> *candidates =
        [@[accessory] arrayByAddingObjectsFromArray:suggestions ?: @[]];
    for (PetAccessory *item in candidates) {
        if (![item isKindOfClass:PetAccessory.class] ||
            item.isBlocked ||
            item.isDeleted ||
            item.isDisabled) {
            continue;
        }
        if (item.ownerID.length > 0 &&
            ownerID.length > 0 &&
            ![item.ownerID isEqualToString:ownerID]) {
            continue;
        }
        NSString *itemID =
            PPAccessoryBridgeTrimmedString(item.accessoryID);
        if (itemID.length > 0 && [seen containsObject:itemID]) {
            continue;
        }
        if (itemID.length > 0) {
            [seen addObject:itemID];
        }
        [items addObject:item];
    }

    SellerProfileVC *profile = [[SellerProfileVC alloc] init];
    profile.seller = owner;
    profile.sellerItems = items.copy;
    UIViewController *presenter =
        PPAccessoryResolvedPresenter(viewController);
    if ([viewController conformsToProtocol:
         @protocol(SellerProfileVCDelegate)]) {
        profile.delegate =
            (id<SellerProfileVCDelegate>)viewController;
    }
    profile.parentVC = viewController;
    [presenter.navigationController
     pushViewController:profile
     animated:YES];
}

+ (void)openAccessory:(PetAccessory *)accessory
    fromViewController:(UIViewController *)viewController
{
    AccessViewerVC *viewer = [[AccessViewerVC alloc] init];
    viewer.accessAds = accessory;
    viewer.hidesBottomBarWhenPushed = YES;
    if ([viewController isKindOfClass:AccessViewerVC.class]) {
        AccessViewerVC *source = (AccessViewerVC *)viewController;
        viewer.QtyDelegate = source.QtyDelegate;
        viewer.ParentVC = source;
    }

    UIViewController *presenter =
        PPAccessoryResolvedPresenter(viewController);
    UINavigationController *navigation =
        presenter.navigationController ?: viewController.navigationController;
    if (navigation) {
        [navigation pushViewController:viewer animated:YES];
    } else {
        PPNavigationController *wrapper =
            [[PPNavigationController alloc]
             initWithRootViewController:viewer];
        wrapper.modalPresentationStyle = UIModalPresentationFullScreen;
        [presenter presentViewController:wrapper
                                animated:YES
                              completion:nil];
    }
}

+ (void)closeFromViewController:(UIViewController *)viewController
{
    UINavigationController *navigation = viewController.navigationController;
    if (navigation.topViewController == viewController &&
        navigation.viewControllers.count > 1) {
        [navigation popViewControllerAnimated:YES];
        return;
    }
    if (navigation.presentingViewController) {
        [navigation dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    if (viewController.presentingViewController) {
        [viewController dismissViewControllerAnimated:YES completion:nil];
    }
}

+ (void)presentSignInFromViewController:(UIViewController *)viewController
                              completion:(void (^)(BOOL))completion
{
    if ([self isSignedIn]) {
        completion(YES);
        return;
    }
    [PPUserSigningManager
     presentSignInFrom:PPAccessoryResolvedPresenter(viewController)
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

+ (void)loadImageAtURL:(nullable NSString *)urlString
             completion:(void (^)(UIImage * _Nullable))completion
{
    NSString *cleanURL = PPAccessoryBridgeTrimmedString(urlString);
    if ([cleanURL hasPrefix:PPAccessorySupportAvatarToken]) {
        UIImage *supportImage =
            [UIImage imageNamed:@"newlogo"]
            ?: [UIImage systemImageNamed:@"person.crop.circle.fill"];
        NSLog(@"[PPAccessoryViewer][SellerImage] Resolved support avatar token locally. url=%@", cleanURL);
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(supportImage);
        });
        return;
    }

    [PPImageLoaderManager.shared
     fetchImageWithURL:cleanURL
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

+ (void)trackInteractionCode:(NSInteger)interactionCode
                forAccessory:(PetAccessory *)accessory
{
    if (accessory.accessoryID.length == 0) {
        return;
    }
    [PetAdManager trackInteraction:(PPItemInteractionType)interactionCode
                         forItemID:accessory.accessoryID
                        collection:@"petAccessories"
                            userID:[self currentUserID]
                        completion:nil];
}

+ (void)playFavoriteFeedback:(BOOL)isFavorite
{
    PPCommerceFeedbackEvent event = isFavorite
        ? PPCommerceFeedbackEventPaymentSuccess
        : PPCommerceFeedbackEventPaymentAction;
    [PPCommerceFeedbackManager.shared playEvent:event];
}

+ (void)playSelectionFeedback
{
    [PPCommerceFeedbackManager.shared
     playEvent:PPCommerceFeedbackEventCartQuantityChanged];
}

@end
