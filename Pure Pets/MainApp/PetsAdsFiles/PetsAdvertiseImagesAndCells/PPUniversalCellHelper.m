#import "PPUniversalCellHelper.h"
#import "PPUniversalCellViewModel.h"
#import "CartManager.h"
#import "PetAccessory.h"
#import "PetAd.h"
#import "PetAdManager.h"
#import "AdoptPetManager.h"
#import "AdoptPetModel.h"
#import "PPAlertHelper.h"
@import FirebaseAuth;
@import FirebaseFirestore;
#import "ServiceModel.h"
#import "VetModel.h"
#import "VetManager.h"
#import "UserManager.h"
#import "UserModel.h"
#import "PPAccessoryViewerLegacyBridge.h"
#import "PPHUD.h"
#import "PPFunc.h"
@import FirebaseFunctions;

static NSString * const PPUniversalSwiftUIStockNotificationCallableName =
    @"registerStockNotificationRequest";

static NSString *PPUniversalSwiftUISafeString(id value)
{
    if ([value isKindOfClass:NSString.class]) {
        return [(NSString *)value stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }
    if ([value isKindOfClass:NSNumber.class]) {
        return [(NSNumber *)value stringValue];
    }
    return @"";
}

static NSString *PPUniversalSwiftUIItemIdentifier(PPUniversalCellViewModel *viewModel)
{
    if ([viewModel.ModelObject isKindOfClass:PetAccessory.class]) {
        return ((PetAccessory *)viewModel.ModelObject).accessoryID ?: @"";
    }
    return viewModel.ModelID ?: @"";
}

static NSString *PPUniversalSwiftUICompactNumber(NSNumber *number)
{
    if (!number) {
        return @"";
    }
    double value = number.doubleValue;
    if (!isfinite(value)) {
        return @"";
    }
    if (fabs(value - round(value)) < 0.0001) {
        return [NSString stringWithFormat:@"%.0f", value];
    }
    return [NSString stringWithFormat:@"%.2f", value];
}

static double PPUniversalSwiftUIOwnerRating(UserModel *user, id modelObject)
{
    double rating = 0.0;
    if ([modelObject isKindOfClass:ServiceModel.class]) {
        NSNumber *serviceRating = [modelObject valueForKey:@"ratingValue"];
        if (serviceRating) {
            rating = [serviceRating doubleValue];
        }
    }
    if (rating == 0.0 && user) {
        @try {
            NSNumber *userRating = [user valueForKey:@"providerRatingValue"];
            if (userRating) rating = [userRating doubleValue];
        } @catch (__unused NSException *e) {}
    }
    if (rating == 0.0 && user) {
        @try {
            NSNumber *userRating = [user valueForKey:@"rate"];
            if (userRating) rating = [userRating doubleValue];
        } @catch (__unused NSException *e) {}
    }
    return rating;
}

/// A product that belongs to `ProductFamilies/{familyId}`: one of several
/// sellable `petAccessories` documents presented behind a single parent listing.
static BOOL PPUniversalAccessoryBelongsToVariantFamily(PetAccessory *accessory)
{
    return accessory.productFamilyId.length > 0;
}

/// Units of any variant of this family already in the cart.
///
/// Read-only. Each variant is its own cart line keyed by its own product id, so
/// a family card cannot report a single line's count without lying about the
/// others.
static NSInteger PPUniversalFamilyCartQuantity(PetAccessory *accessory)
{
    NSString *productFamilyID = accessory.productFamilyId;
    if (productFamilyID.length == 0) {
        return 0;
    }
    NSInteger total = 0;
    for (CartItem *item in CartManager.sharedManager.cartItems) {
        // The product-id branch also includes an older cart line saved before
        // family metadata was introduced, without counting that line twice.
        if ([item.productFamilyId isEqualToString:productFamilyID] ||
            [item.itemID isEqualToString:accessory.accessoryID]) {
            total += MAX(item.quantity, 0);
        }
    }
    return total;
}

@implementation PPCornerBlurView

- (void)layoutSubviews
{
    [super layoutSubviews];

    self.blurView.frame = self.bounds;

    for (CALayer *sublayer in self.layer.sublayers) {
        if ([sublayer.name isEqualToString:@"pp.cornerBlur.tint"]) {
            sublayer.frame = self.bounds;
        }
    }

    if (self.layoutSubviewsBlock) {
        self.layoutSubviewsBlock();
    }
}

- (void)applyBlurStyle:(UIBlurEffectStyle)style
             tintColor:(nullable UIColor *)tintColor
{
    if (self.blurView.superview != self) {
        UIVisualEffectView *blurView =
            [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:style]];
        blurView.userInteractionEnabled = NO;
        blurView.translatesAutoresizingMaskIntoConstraints = NO;
        [self insertSubview:blurView atIndex:0];
        self.blurView = blurView;
        [NSLayoutConstraint activateConstraints:@[
            [blurView.topAnchor constraintEqualToAnchor:self.topAnchor],
            [blurView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [blurView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [blurView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor]
        ]];
    } else {
        self.blurView.effect = [UIBlurEffect effectWithStyle:style];
    }

    CALayer *existingTint = nil;
    for (CALayer *sublayer in self.layer.sublayers) {
        if ([sublayer.name isEqualToString:@"pp.cornerBlur.tint"]) {
            existingTint = sublayer;
            break;
        }
    }

    if (tintColor) {
        
        if (!existingTint) {
            existingTint = [CALayer layer];
            existingTint.name = @"pp.cornerBlur.tint";
            [self.layer addSublayer:existingTint];
        }
        existingTint.backgroundColor = tintColor.CGColor;
        existingTint.frame = self.bounds;
    } else {
        [existingTint removeFromSuperlayer];
    }
}

@end

typedef void (^PPUniversalOwnerReply)(NSString * _Nullable, NSString * _Nullable, double);

// Only share overlapping requests for identical public card identities. The
// leader delivers on main in both branches. Drop the entry before fan-out so
// reentrant refreshes, misses and failures can start a fresh read immediately.
static PPUniversalOwnerReply _Nullable PPUniversalJoinOwnerRead(
    NSString *ownerID, NSString *kind, PPUniversalOwnerReply reply)
{
    if (![NSThread isMainThread]) return reply;
    static NSMutableDictionary<NSArray *, NSMutableArray *> *pending;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pending = [NSMutableDictionary dictionary]; });

    NSString *viewer = [FIRAuth.auth.currentUser.uid copy] ?: @"";
    NSArray *key = @[viewer, [ownerID copy], kind];
    NSMutableArray *subscribers = pending[key];
    if (subscribers) {
        [subscribers addObject:[reply copy]];
        return nil;
    }

    subscribers = [NSMutableArray arrayWithObject:[reply copy]];
    pending[key] = subscribers;
    return ^(NSString *name, NSString *avatar, double rating) {
        if (pending[key] != subscribers) return;
        [pending removeObjectForKey:key];
        for (PPUniversalOwnerReply callback in subscribers) {
            BOOL current = [(FIRAuth.auth.currentUser.uid ?: @"") isEqualToString:viewer];
            if (current) callback(name, avatar, rating);
            else callback(nil, nil, 0.0);
        }
    };
}

@implementation PPUniversalCellSwiftUIBridge

+ (NSString *)localizedStringForKey:(NSString *)key fallback:(NSString *)fallback
{
    NSString *value = [Language get:key alter:nil];
    if (value.length == 0 || [value isEqualToString:key]) {
        return fallback ?: key;
    }
    return value;
}

+ (BOOL)isRightToLeft
{
    return Language.isRTL;
}

+ (BOOL)isUserLoggedIn
{
    return UserManager.sharedManager.isUserLoggedIn;
}

+ (void)showLoginPrompt
{
    [UserManager showPromptOnTopController];
}

+ (BOOL)isAccessoryViewModel:(PPUniversalCellViewModel *)viewModel
{
    return [viewModel.ModelObject isKindOfClass:PetAccessory.class];
}

+ (BOOL)isUsedAccessoryViewModel:(PPUniversalCellViewModel *)viewModel
{
    if (![self isAccessoryViewModel:viewModel]) {
        return NO;
    }
    PetAccessory *accessory = (PetAccessory *)viewModel.ModelObject;
    return accessory.condition == AccessConditionsUsed;
}

+ (BOOL)isAdvertisementViewModel:(PPUniversalCellViewModel *)viewModel
{
    return [viewModel.ModelObject isKindOfClass:PetAd.class] ||
           [self isUsedAccessoryViewModel:viewModel] ||
           viewModel.modelContext == PPCellForAds ||
           viewModel.modelContext == PPCellForHomeAds;
}

+ (BOOL)isServiceLike:(PPUniversalCellViewModel *)viewModel
{
    return [viewModel.ModelObject isKindOfClass:ServiceModel.class] ||
           [viewModel.ModelObject isKindOfClass:VetModel.class] ||
           viewModel.modelContext == PPCellForServices ||
           viewModel.modelContext == PPCellForVets;
}

+ (BOOL)usesQuantityControlForViewModel:(PPUniversalCellViewModel *)viewModel
{
    if (![self isAccessoryViewModel:viewModel]) {
        return NO;
    }
    PetAccessory *accessory = (PetAccessory *)viewModel.ModelObject;
    return accessory.condition != AccessConditionsUsed;
}

+ (BOOL)prefersContainedImageForViewModel:(PPUniversalCellViewModel *)viewModel
{
    return [self isAccessoryViewModel:viewModel] ||
           viewModel.cellSection == CellSectionAccessories ||
           viewModel.cellSection == CellSectionFood;
}

+ (BOOL)showsDiscountPresentationForViewModel:(PPUniversalCellViewModel *)viewModel
{
    if (![self isAccessoryViewModel:viewModel]) {
        return viewModel.modelContext == PPCellForMarket ||
               viewModel.modelContext == PPCellForContextAccessory;
    }
    PetAccessory *accessory = (PetAccessory *)viewModel.ModelObject;
    return !accessory.isFood && !accessory.isPetMedicine;
}

+ (NSInteger)stockLimitForViewModel:(PPUniversalCellViewModel *)viewModel
{
    if (viewModel.modelContext == PPCellForSavedForLater) return viewModel.itemQuantitiy;
    if ([self isAccessoryViewModel:viewModel]) {
        PetAccessory *accessory = (PetAccessory *)viewModel.ModelObject;
        // F-22: this ceiling governs every card stepper in the app. Reading
        // `quantity` alone meant a product the server had flagged unavailable still
        // offered a positive ceiling and could be added to the basket.
        if (accessory.isOutOfStock) {
            return 0;
        }
        return MAX(accessory.quantity, 0);
    }
    return MAX(viewModel.itemQuantitiy, 0);
}

+ (NSInteger)cartQuantityForViewModel:(PPUniversalCellViewModel *)viewModel
{
    NSInteger quantity = 0;
    if ([self isAccessoryViewModel:viewModel]) {
        PetAccessory *accessory = (PetAccessory *)viewModel.ModelObject;
        if (PPUniversalAccessoryBelongsToVariantFamily(accessory)) {
            // Every variant is its own cart line, so the family card reports the
            // total it is responsible for rather than one sibling's count.
            // Cart intent remains truthful even if availability has since fallen.
            // No family aggregate is a ceiling for any individual variant.
            return PPUniversalFamilyCartQuantity(accessory);
        } else {
            quantity = [CartManager.sharedManager quantityForAccessory:accessory];
        }
    }
    if (quantity <= 0) {
        NSString *itemID = PPUniversalSwiftUIItemIdentifier(viewModel);
        if (itemID.length > 0) {
            CartItem *item = [CartManager.sharedManager getCartItemForItemID:itemID];
            quantity = MAX(item.quantity, 0);
        }
    }

    NSInteger stock = [self stockLimitForViewModel:viewModel];
    return stock > 0 ? MIN(quantity, stock) : quantity;
}

+ (NSString *)favoritesCollectionForContext:(PPCellContext)context
{
    switch (context) {
        case PPCellForMarket:
        case PPCellForFood:
        case PPCellForContextAccessory:
            return @"favoritesAccessories";
        case PPCellForVets:
            return @"favoritesVets";
        case PPCellForServices:
            return @"favoritesServices";
        case PPCellForAdopt:
            return @"favoritesAdoptPets";
        case PPCellForHomeAds:
        case PPCellForAds:
        default:
            return @"favoritesAds";
    }
}

// Real account-scoped favorites. Save-for-later is intentionally not used here.
+ (NSString *)favoriteUserID
{
    return UserManager.sharedManager.isUserLoggedIn ? (FIRAuth.auth.currentUser.uid ?: @"") : @"";
}

+ (void)readFavoriteItem:(NSString *)itemID collection:(NSString *)collection
              completion:(void (^)(BOOL known, BOOL saved))completion
{
    NSString *uid = [self favoriteUserID];
    if (!uid.length) { completion(YES, NO); return; }
    if (!itemID.length || [itemID containsString:@"/"] || !collection.length) {
        completion(NO, NO); return;
    }
    if ([collection isEqualToString:@"favoritesAdoptPets"]) {
        // Community browsing uses one bounded account-scoped saved-items read.
        // Coalesce simultaneous card reads; do not launch one callable per cell.
        static NSMutableDictionary<NSString *, NSMutableArray *> *waiters;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ waiters = [NSMutableDictionary dictionary]; });
        void (^checkLegacy)(NSSet<NSString *> *, NSError *) = ^(NSSet<NSString *> *savedIDs, NSError *error) {
            if (![[self favoriteUserID] isEqualToString:uid] || error) { completion(NO, NO); return; }
            if ([savedIDs containsObject:itemID]) { completion(YES, YES); return; }
            FIRDocumentReference *legacy = [[[[FIRFirestore.firestore collectionWithPath:kUsersCollection]
                documentWithPath:uid] collectionWithPath:collection] documentWithPath:itemID];
            [legacy getDocumentWithCompletion:^(FIRDocumentSnapshot *snapshot, NSError *legacyError) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    BOOL sameUser = [[self favoriteUserID] isEqualToString:uid];
                    completion(sameUser && !legacyError && snapshot != nil, sameUser && !legacyError && snapshot.exists);
                });
            }];
        };
        if (waiters[uid]) { [waiters[uid] addObject:[checkLegacy copy]]; return; }
        waiters[uid] = [NSMutableArray arrayWithObject:[checkLegacy copy]];
        [AdoptPetManager.shared fetchSavedPetsWithCompletion:^(NSArray<AdoptPetModel *> *pets, NSError *error) {
            NSMutableSet *ids = [NSMutableSet set];
            for (AdoptPetModel *pet in pets) if (pet.documentID.length) [ids addObject:pet.documentID];
            NSArray *callbacks = [waiters[uid] copy];
            [waiters removeObjectForKey:uid];
            for (void (^callback)(NSSet *, NSError *) in callbacks) callback(ids, error);
        }];
        return;
    }
    FIRDocumentReference *doc = [[[[FIRFirestore.firestore collectionWithPath:kUsersCollection]
        documentWithPath:uid] collectionWithPath:collection] documentWithPath:itemID];
    [doc getDocumentWithCompletion:^(FIRDocumentSnapshot *snapshot, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL sameUser = [[self favoriteUserID] isEqualToString:uid];
            completion(sameUser && !error && snapshot != nil, sameUser && !error && snapshot.exists);
        });
    }];
}

// Remove canonical Community saved state first; clean the legacy library alias
// only when it exists. Never delete an adoption listing.
+ (void)removeSavedAdoptionItem:(NSString *)itemID completion:(void (^)(NSError *))completion
{
    NSString *uid = [self favoriteUserID];
    if (!uid.length || !itemID.length) {
        completion([NSError errorWithDomain:@"PPUniversalFavorite" code:400 userInfo:nil]); return;
    }
    [AdoptPetManager.shared setSaved:NO forPetID:itemID completion:^(BOOL success, NSError *error) {
        if (!success || ![[self favoriteUserID] isEqualToString:uid]) {
            completion(error ?: [NSError errorWithDomain:@"PPUniversalFavorite" code:401 userInfo:nil]); return;
        }
        FIRDocumentReference *legacy = [[[[FIRFirestore.firestore collectionWithPath:kUsersCollection]
            documentWithPath:uid] collectionWithPath:@"favoritesAdoptPets"] documentWithPath:itemID];
        [legacy getDocumentWithCompletion:^(FIRDocumentSnapshot *snapshot, NSError *readError) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (readError || !snapshot || ![[self favoriteUserID] isEqualToString:uid]) {
                    completion(readError ?: [NSError errorWithDomain:@"PPUniversalFavorite" code:401 userInfo:nil]); return;
                }
                if (!snapshot.exists) { completion(nil); return; }
                [PetAdManager removeFavoriteAdWithID:itemID collection:@"favoritesAdoptPets" forUserID:uid completion:completion];
            });
        }];
    }];
}

+ (void)requestFavoriteChangeForItem:(NSString *)itemID collection:(NSString *)collection
                          completion:(void (^)(BOOL changed, BOOL saved))completion
{
    NSString *uid = [self favoriteUserID];
    if (!uid.length) { [self showLoginPrompt]; completion(NO, NO); return; }
    if (!itemID.length || [itemID containsString:@"/"] || !collection.length) {
        completion(NO, NO); return;
    }
    static NSMutableSet<NSString *> *pending;
    static BOOL confirmationPending = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pending = [NSMutableSet set]; });
    NSString *key = [NSString stringWithFormat:@"%@/%@/%@", uid, collection, itemID];
    if (confirmationPending || [pending containsObject:key]) { completion(NO, NO); return; }
    confirmationPending = YES;
    [pending addObject:key];
    [self readFavoriteItem:itemID collection:collection completion:^(BOOL known, BOOL saved) {
        if (![[self favoriteUserID] isEqualToString:uid]) {
            confirmationPending = NO;
            [pending removeObject:key]; completion(NO, NO); return;
        }
        if (!known) {
            confirmationPending = NO;
            [pending removeObject:key];
            [PPAlertHelper showErrorIn:nil title:kLang(@"Error") subtitle:kLang(@"universal_favorite_read_failed")];
            completion(NO, NO); return;
        }
        NSString *title = kLang(saved ? @"myitems_orion_remove_title" : @"universal_favorite_add_title");
        NSString *message = kLang(saved ? @"myitems_orion_remove_message" : @"universal_favorite_add_message");
        NSString *action = kLang(saved ? @"myitems_orion_remove" : @"universal_favorite_add");
        NSString *cancel = kLang(saved ? @"myitems_orion_keep" : @"Cancel");
        [PPAlertHelper showActionSheetIn:nil title:title subtitle:message actions:@[action]
            actionStyles:@[@(saved ? PPAlertActionStyleDestructive : PPAlertActionStylePrimary)]
            cancelTitle:cancel completion:^(NSInteger index) {
            confirmationPending = NO;
            if (index != 0 || ![[self favoriteUserID] isEqualToString:uid]) {
                [pending removeObject:key]; completion(NO, saved); return;
            }
            void (^finish)(NSError *) = ^(NSError *error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [pending removeObject:key];
                    if (![[self favoriteUserID] isEqualToString:uid]) { completion(NO, NO); return; }
                    if (error) {
                        [PPAlertHelper showErrorIn:nil title:kLang(@"Error")
                            subtitle:kLang(saved ? @"myitems_orion_remove_failed" : @"universal_favorite_add_failed")];
                        completion(NO, saved);
                        return;
                    }
                    [[NSNotificationCenter defaultCenter] postNotificationName:@"PPUniversalFavoriteChanged"
                        object:nil userInfo:@{@"userID":uid, @"collection":collection, @"itemID":itemID, @"saved":@(!saved)}];
                    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                        kLang(saved ? @"myitems_orion_removed" : @"universal_favorite_added"));
                    completion(YES, !saved);
                });
            };
            if ([collection isEqualToString:@"favoritesAdoptPets"]) {
                if (saved) {
                    [self removeSavedAdoptionItem:itemID completion:finish];
                } else {
                    [AdoptPetManager.shared setSaved:YES forPetID:itemID completion:^(BOOL success, NSError *error) {
                        finish(success ? nil : (error ?: [NSError errorWithDomain:@"PPUniversalFavorite" code:500 userInfo:nil]));
                    }];
                }
            } else if (saved) {
                [PetAdManager removeFavoriteAdWithID:itemID collection:collection forUserID:uid completion:finish];
            } else {
                [PetAdManager addFavoriteAdWithID:itemID collection:collection forUserID:uid completion:finish];
            }
        }];
    }];
}

+ (NSString *)displaySubtitleForViewModel:(PPUniversalCellViewModel *)viewModel
                                  context:(PPCellContext)context
                         horizontalLayout:(BOOL)horizontalLayout
                         dataViewPresenter:(BOOL)dataViewPresenter
                            showsSubtitle:(BOOL)showsSubtitle
{
    if (!dataViewPresenter &&
        (context == PPCellForMarket || context == PPCellForHomeAds)) {
        return @"";
    }

    if (horizontalLayout) {
        NSString *descriptionText = @"";
        if ([viewModel.ModelObject isKindOfClass:PetAd.class]) {
            descriptionText = PPUniversalSwiftUISafeString(
                ((PetAd *)viewModel.ModelObject).adDescription);
        } else if ([viewModel.ModelObject isKindOfClass:PetAccessory.class]) {
            descriptionText = PPUniversalSwiftUISafeString(
                ((PetAccessory *)viewModel.ModelObject).desc);
        } else if ([viewModel.ModelObject isKindOfClass:VetMedicineModel.class]) {
            descriptionText = PPUniversalSwiftUISafeString(
                ((VetMedicineModel *)viewModel.ModelObject).medicineDescription);
        } else if ([viewModel.ModelObject isKindOfClass:ServiceModel.class]) {
            descriptionText = PPUniversalSwiftUISafeString(
                ((ServiceModel *)viewModel.ModelObject).descriptionText);
        }
        return descriptionText.length > 0
            ? descriptionText
            : PPUniversalSwiftUISafeString(viewModel.subtitle);
    }

    if (dataViewPresenter &&
        (context == PPCellForMarket || context == PPCellForContextAccessory)) {
        if ([viewModel.ModelObject isKindOfClass:PetAccessory.class]) {
            NSString *descriptionText = PPUniversalSwiftUISafeString(
                ((PetAccessory *)viewModel.ModelObject).desc);
            if (descriptionText.length > 0) {
                return descriptionText;
            }
        } else if ([viewModel.ModelObject isKindOfClass:VetMedicineModel.class]) {
            NSString *descriptionText = PPUniversalSwiftUISafeString(
                ((VetMedicineModel *)viewModel.ModelObject).medicineDescription);
            if (descriptionText.length > 0) {
                return descriptionText;
            }
        }
    }

    if ([self isAdvertisementViewModel:viewModel]) {
        return dataViewPresenter
            ? PPUniversalSwiftUISafeString(viewModel.location)
            : @"";
    }
    return showsSubtitle ? PPUniversalSwiftUISafeString(viewModel.subtitle) : @"";
}

+ (nullable NSString *)descriptionTextForViewModel:(PPUniversalCellViewModel *)viewModel
{
    id modelObject = viewModel.ModelObject;
    NSString *raw = @"";
    if ([modelObject isKindOfClass:PetAccessory.class]) {
        raw = PPUniversalSwiftUISafeString(((PetAccessory *)modelObject).desc);
        if (raw.length == 0) {
            raw = PPUniversalSwiftUISafeString(viewModel.subtitle);
        }
    } else if ([modelObject isKindOfClass:VetMedicineModel.class]) {
        raw = PPUniversalSwiftUISafeString(((VetMedicineModel *)modelObject).medicineDescription);
        if (raw.length == 0) {
            raw = PPUniversalSwiftUISafeString(viewModel.subtitle);
        }
    } else if ([modelObject isKindOfClass:PetAd.class]) {
        raw = PPUniversalSwiftUISafeString(((PetAd *)modelObject).adDescription);
    } else if ([modelObject isKindOfClass:ServiceModel.class]) {
        ServiceModel *service = (ServiceModel *)modelObject;
        raw = PPUniversalSwiftUISafeString(service.desc);
        if (raw.length == 0) {
            raw = PPUniversalSwiftUISafeString(service.descriptionText);
        }
    } else if ([modelObject isKindOfClass:AdoptPetModel.class]) {
        raw = PPUniversalSwiftUISafeString(((AdoptPetModel *)modelObject).details);
    } else if ([modelObject isKindOfClass:VetModel.class]) {
        raw = PPUniversalSwiftUISafeString(((VetModel *)modelObject).descriptionText);
    } else {
        raw = PPUniversalSwiftUISafeString(viewModel.subtitle);
    }

    if (raw.length == 0) {
        return nil;
    }

    // Collapse multi-line whitespace so a 2-line preview never wastes a line on blank breaks.
    NSArray<NSString *> *parts =
        [raw componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray<NSString *> *nonEmpty = [NSMutableArray arrayWithCapacity:parts.count];
    for (NSString *part in parts) {
        if (part.length > 0) {
            [nonEmpty addObject:part];
        }
    }
    NSString *normalized = [nonEmpty componentsJoinedByString:@" "];
    return normalized.length > 0 ? normalized : nil;
}

+ (NSString *)availabilityTextForViewModel:(PPUniversalCellViewModel *)viewModel
                                   context:(PPCellContext)context
                          horizontalLayout:(BOOL)horizontalLayout
                          dataViewPresenter:(BOOL)dataViewPresenter
{
    if (context == PPCellForSavedForLater) return PPUniversalSwiftUISafeString(viewModel.availabilityText);
    if ([self isUsedAccessoryViewModel:viewModel]) {
        return [self localizedStringForKey:@"used_accessory_badge"
                                  fallback:[self localizedStringForKey:@"Used" fallback:@"Used"]];
    }
    if (context == PPCellForAdopt) {
        return @"";
    }
    if ([self isAdvertisementViewModel:viewModel]) {
        NSString *identity = PPUniversalSwiftUISafeString(viewModel.subtitle);
        if ([viewModel.ModelObject isKindOfClass:PetAd.class]) {
            NSString *genderText = PPUniversalSwiftUISafeString(
                ((PetAd *)viewModel.ModelObject).genderText);
            if (genderText.length > 0 && identity.length > 0) {
                NSMutableArray<NSString *> *details = [NSMutableArray array];
                for (NSString *part in [identity componentsSeparatedByString:@" · "]) {
                    if (![part isEqualToString:genderText]) {
                        [details addObject:part];
                    }
                }
                identity = [details componentsJoinedByString:@" · "];
            }
        }
        NSString *location = PPUniversalSwiftUISafeString(viewModel.location);
        if (horizontalLayout && identity.length > 0 && location.length > 0) {
            return [NSString stringWithFormat:@"%@ - %@", identity, location];
        }
        if (dataViewPresenter || horizontalLayout) {
            return identity.length > 0 ? identity : location;
        }
        return identity;
    }

    if ([self usesQuantityControlForViewModel:viewModel]) {
        NSInteger stock = [self stockLimitForViewModel:viewModel];
        if (stock <= 0) {
            return [self localizedStringForKey:@"Out of stock" fallback:@"Out of stock"];
        }
        if (stock < 5) {
            return [NSString stringWithFormat:@"%@ %ld %@",
                    [self localizedStringForKey:@"Only" fallback:@"Only"],
                    (long)stock,
                    [self localizedStringForKey:@"left in stock" fallback:@"left in stock"]];
        }
    }

    NSString *availability = PPUniversalSwiftUISafeString(viewModel.availabilityText);
    return availability.length > 0
        ? availability
        : [self localizedStringForKey:@"Available" fallback:@"Available"];
}

+ (PPUniversalAvailabilityTone)availabilityToneForViewModel:(PPUniversalCellViewModel *)viewModel
                                                    context:(PPCellContext)context
{
    if (context == PPCellForSavedForLater) {
        NSInteger stock = viewModel.itemQuantitiy;
        if (stock == NSNotFound) return PPUniversalAvailabilityToneNeutral;
        return stock <= 0 ? PPUniversalAvailabilityToneUnavailable : PPUniversalAvailabilityToneAvailable;
    }
    if ([self isUsedAccessoryViewModel:viewModel]) {
        return PPUniversalAvailabilityToneUsed;
    }
    if ([self usesQuantityControlForViewModel:viewModel]) {
        NSInteger stock = [self stockLimitForViewModel:viewModel];
        if (stock <= 0) {
            return PPUniversalAvailabilityToneUnavailable;
        }
        if (stock < 5) {
            return PPUniversalAvailabilityToneLimited;
        }
        return PPUniversalAvailabilityToneAvailable;
    }

    NSString *lower = viewModel.availabilityText.lowercaseString;
    BOOL unavailable = [lower containsString:@"sold"] ||
                       [lower containsString:@"out"] ||
                       [lower containsString:@"نف"] ||
                       [lower containsString:@"غير"];
    return unavailable
        ? PPUniversalAvailabilityToneUnavailable
        : PPUniversalAvailabilityToneAvailable;
}

+ (NSString *)metadataTextForViewModel:(PPUniversalCellViewModel *)viewModel
{
    if ([viewModel.ModelObject isKindOfClass:ServiceModel.class]) {
        ServiceModel *service = (ServiceModel *)viewModel.ModelObject;
        if (service.hasDisplayableRating) {
            return [NSString stringWithFormat:@"%.1f",
                    MAX(service.ratingValue.doubleValue, 0.0)];
        }
    }

    if ([viewModel.ModelObject isKindOfClass:PetAccessory.class]) {
        PetAccessory *accessory = (PetAccessory *)viewModel.ModelObject;
        NSString *sizeText = PPUniversalSwiftUISafeString(
            [PPAccessoryViewerLegacyBridge sizeTextForAccessory:accessory]);
        NSString *weightText = PPUniversalSwiftUISafeString(
            [PPAccessoryViewerLegacyBridge weightTextForAccessory:accessory]);
        if (sizeText.length > 0 && weightText.length > 0) {
            return [NSString stringWithFormat:@"%@ • %@", sizeText, weightText];
        }
        if (sizeText.length > 0) {
            return sizeText;
        }
        if (weightText.length > 0) {
            return weightText;
        }
    }
    return nil;
}

+ (NSString *)metadataSystemImageForViewModel:(PPUniversalCellViewModel *)viewModel
{
    if ([viewModel.ModelObject isKindOfClass:ServiceModel.class] &&
        [(ServiceModel *)viewModel.ModelObject hasDisplayableRating]) {
        return @"star.fill";
    }
    if ([viewModel.ModelObject isKindOfClass:PetAccessory.class]) {
        PetAccessory *accessory = (PetAccessory *)viewModel.ModelObject;
        if ([PPAccessoryViewerLegacyBridge sizeTextForAccessory:accessory].length > 0) {
            return @"ruler.fill";
        }
    }
    return [self metadataTextForViewModel:viewModel].length > 0
        ? @"scalemass.fill"
        : nil;
}

+ (NSString *)advertisementGenderValueForViewModel:(PPUniversalCellViewModel *)viewModel
{
    if (![viewModel.ModelObject isKindOfClass:PetAd.class]) {
        return nil;
    }

    PetAd *ad = (PetAd *)viewModel.ModelObject;
    NSString *gender = [PPUniversalSwiftUISafeString(ad.gender).lowercaseString
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([gender isEqualToString:@"male"] ||
        [gender isEqualToString:@"female"] ||
        [gender isEqualToString:@"undefined"]) {
        return gender;
    }
    if (gender.length > 0) {
        return @"undefined";
    }

    // Preserve legacy ads that predate the canonical string field.
    return ad.isFemale ? @"female" : @"male";
}

+ (BOOL)hasVariantsForViewModel:(PPUniversalCellViewModel *)viewModel
{
    return viewModel.hasVariants;
}

+ (NSString *)variantInfoTextForViewModel:(PPUniversalCellViewModel *)viewModel
{
    return viewModel.variantInfoText;
}

+ (NSString *)variantInfoIconForViewModel:(PPUniversalCellViewModel *)viewModel
{
    return viewModel.variantInfoIconName;
}

+ (BOOL)requiresVariantSelectionForViewModel:(PPUniversalCellViewModel *)viewModel
{
    if (![self usesQuantityControlForViewModel:viewModel]) {
        return NO;
    }
    return viewModel.requiresVariantSelection;
}

+ (PetAccessory *)accessoryForViewModel:(PPUniversalCellViewModel *)viewModel
{
    if (![self isAccessoryViewModel:viewModel]) {
        return nil;
    }
    return (PetAccessory *)viewModel.ModelObject;
}

+ (void)registerStockNotificationForViewModel:(PPUniversalCellViewModel *)viewModel
                                    completion:(void (^)(BOOL))completion
{
    NSString *itemID = PPUniversalSwiftUIItemIdentifier(viewModel);
    if (itemID.length == 0) {
        [PPHUD showError:[self localizedStringForKey:@"stock_notify_item_unavailable"
                                            fallback:@"We could not identify this item right now."]];
        [PPFunc triggerWarningHaptic];
        if (completion) {
            completion(NO);
        }
        return;
    }

    NSMutableDictionary *payload = [@{
        @"itemId": itemID,
        @"source": @"ios_market_cell",
        @"locale": Language.isRTL ? @"ar" : @"en"
    } mutableCopy];
    if (viewModel.title.length > 0) {
        payload[@"clientItemTitle"] = viewModel.title;
    }

    [PPHUD showLoading:[self localizedStringForKey:@"notify_me_loading"
                                          fallback:@"Saving alert"]];

    FIRHTTPSCallable *callable = [[FIRFunctions functionsForRegion:@"us-central1"]
                                  HTTPSCallableWithName:
                                  PPUniversalSwiftUIStockNotificationCallableName];
    callable.timeoutInterval = 30.0;
    [callable callWithObject:payload
                  completion:^(FIRHTTPSCallableResult * _Nullable result,
                               NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                [PPHUD showError:[self localizedStringForKey:@"stock_notify_failed"
                                                    fallback:@"We could not save this alert. Try again."]];
                [PPFunc triggerWarningHaptic];
                if (completion) {
                    completion(NO);
                }
                return;
            }

            NSDictionary *response =
                [result.data isKindOfClass:NSDictionary.class] ? result.data : @{};
            NSString *status =
                [response[@"status"] isKindOfClass:NSString.class] ? response[@"status"] : @"";
            if ([status isEqualToString:@"already_available"]) {
                [PPHUD showInfo:[self localizedStringForKey:@"stock_notify_already_available"
                                                   fallback:@"This item is available now."]];
                [PPFunc triggerMediumHaptic];
                if (completion) {
                    completion(NO);
                }
                return;
            }

            NSString *successKey = [status isEqualToString:@"already_registered"]
                ? @"stock_notify_already_registered"
                : @"stock_notify_success";
            NSString *message = [self localizedStringForKey:successKey
                                                   fallback:@"We will notify you when it is back."];
            if ([status isEqualToString:@"already_registered"]) {
                [PPHUD showInfo:message];
            } else {
                [PPHUD showSuccess:message];
            }
            [PPFunc triggerMediumHaptic];
            if (completion) {
                completion(YES);
            }
        });
    }];
}

+ (BOOL)isSuggestionsSectionForViewModel:(PPUniversalCellViewModel *)viewModel
                                delegate:(nullable id)delegate
{
    if (!viewModel || !delegate || !viewModel.indexPath) {
        return NO;
    }
    SEL sel = NSSelectorFromString(@"sectionTypeForIndexPath:");
    if ([delegate respondsToSelector:sel]) {
        NSMethodSignature *sig = [delegate methodSignatureForSelector:sel];
        if (sig) {
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setSelector:sel];
            [inv setTarget:delegate];
            NSIndexPath *ip = viewModel.indexPath;
            [inv setArgument:&ip atIndex:2];
            [inv invoke];
            NSInteger result = 0;
            [inv getReturnValue:&result];
            return result == PPHomeSectionSuggestions;
        }
    }
    return NO;
}

+ (void)fetchOwnerProfileForUID:(NSString *)uid
                      viewModel:(PPUniversalCellViewModel *)viewModel
                     completion:(void (^)(NSString * _Nullable name, NSString * _Nullable avatarURL, double rating))completion
{
    if (uid.length == 0 || !completion) {
        if (completion) {
            completion(nil, nil, 0.0);
        }
        return;
    }

    NSString *officialName = [PPAccessoryViewerLegacyBridge officialMarketplaceNameForUserID:uid];
    if (officialName.length > 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(officialName, @"purepets://support-logo", 0.0);
        });
        return;
    }

    id modelObject = viewModel.ModelObject;
    PetAccessory *providerAccessory =
        [modelObject isKindOfClass:PetAccessory.class] ? (PetAccessory *)modelObject : nil;
    BOOL usesProviderProfile = providerAccessory &&
        [PPAccessoryViewerLegacyBridge isProviderMarketplaceAccessory:providerAccessory];

    if (usesProviderProfile) {
        NSString *providerType = providerAccessory.isPetMedicine ? @"pharmacy" : @"marketplace";
        PPUniversalOwnerReply deliver = PPUniversalJoinOwnerRead(uid, providerType, completion);
        if (!deliver) return;
        dispatch_group_t group = dispatch_group_create();
        __block UserModel *user = nil;
        __block NSString *providerAvatarURL = nil;

        // Resolve both sources concurrently. Provider profile media is authoritative;
        // the public user avatar remains a graceful fallback for legacy providers.
        dispatch_group_enter(group);
        [UsrMgr getOtherUserModelFromFirestoreWithUID:uid completion:^(UserModel * _Nullable loadedUser, NSError * _Nullable error) {
            user = loadedUser;
            dispatch_group_leave(group);
        }];

        dispatch_group_enter(group);
        [PPAccessoryViewerLegacyBridge fetchProviderProfileImageURLForOwnerID:uid
                                                                  providerType:providerType
                                                                    completion:^(NSString * _Nullable imageURL) {
            providerAvatarURL = imageURL;
            dispatch_group_leave(group);
        }];

        dispatch_group_notify(group, dispatch_get_main_queue(), ^{
            NSString *name = user.userName;
            if (name.length == 0) {
                name = [self localizedStringForKey:@"provider_marketplace_title"
                                          fallback:@"Marketplace"];
            }
            NSString *userAvatarURL = [PPAccessoryViewerLegacyBridge avatarURLForUser:user];
            NSString *avatarURL = providerAvatarURL.length > 0
                ? providerAvatarURL
                : userAvatarURL;
            deliver(name, avatarURL, PPUniversalSwiftUIOwnerRating(user, modelObject));
        });
        return;
    }

    if ([modelObject isKindOfClass:PetAd.class]) {
        PPUniversalOwnerReply deliver = PPUniversalJoinOwnerRead(uid, @"publicAd", completion);
        if (!deliver) return;
        [UsrMgr fetchPublicProfileWithUID:uid completion:^(NSDictionary<NSString *,id> * _Nullable profile, NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                NSString *name = [profile[@"displayName"] isKindOfClass:NSString.class] ? profile[@"displayName"] : nil;
                NSString *avatarURL = [profile[@"avatarURL"] isKindOfClass:NSString.class] ? profile[@"avatarURL"] : nil;
                deliver(error ? nil : name, error ? nil : avatarURL, 0.0);
            });
        }];
        return;
    }

    [UsrMgr getOtherUserModelFromFirestoreWithUID:uid completion:^(UserModel * _Nullable user, NSError * _Nullable error) {
        if (error || !user) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(nil, nil, 0.0);
            });
            return;
        }

        NSString *name = user.userName;
        NSString *avatarURL = [PPAccessoryViewerLegacyBridge avatarURLForUser:user];
        double rating = PPUniversalSwiftUIOwnerRating(user, modelObject);
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(name, avatarURL, rating);
        });
    }];
}

@end
