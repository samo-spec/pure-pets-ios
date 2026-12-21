#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "PPUniversalCellViewModel.h"
#import "PPUniversalCell.h"

@class MainKindsModel;
@class PetAccessory;
@class UserModel;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PPAccessoryCartResultCode) {
    PPAccessoryCartResultCodeSuccess = 0,
    PPAccessoryCartResultCodeCancelled,
    PPAccessoryCartResultCodeOffline,
    PPAccessoryCartResultCodeAuthenticationRequired,
    PPAccessoryCartResultCodeOutOfStock,
    PPAccessoryCartResultCodeUnavailable,
    PPAccessoryCartResultCodeFailed,
};

typedef NS_ENUM(NSInteger, PPAccessoryLiveUpdateStatus) {
    PPAccessoryLiveUpdateStatusUpdated = 0,
    PPAccessoryLiveUpdateStatusMissing,
    PPAccessoryLiveUpdateStatusFailed,
};

/// Read-only projection of the cart that would result from adding the current
/// selection. Delivery and the final payable total remain owned by checkout.
@interface PPAccessoryCheckoutPreview : NSObject

@property (nonatomic, copy, readonly) NSString *selectionTotalText;
@property (nonatomic, copy, readonly) NSString *cartSubtotalText;
@property (nonatomic, assign, readonly) NSInteger unitsCount;
@property (nonatomic, assign, readonly) BOOL requiresProviderSwitch;
@property (nonatomic, assign, readonly) BOOL canCommit;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

/// Narrow interoperability boundary for the SwiftUI accessory viewer.
///
/// All reads, writes, validation, analytics, navigation, and side effects are
/// forwarded to the same Objective-C managers used by AccessViewerVC.
/// The class name is retained for Swift/Objective-C compatibility; the legacy
/// UIKit accessory viewer UI has been removed from AccessViewerVC.
@interface PPAccessoryViewerLegacyBridge : NSObject

+ (BOOL)isSignedIn NS_SWIFT_NAME(isSignedIn());
+ (BOOL)isNetworkAvailable NS_SWIFT_NAME(isNetworkAvailable());
+ (BOOL)isRTL NS_SWIFT_NAME(isRTL());
+ (nullable NSString *)currentUserID NS_SWIFT_NAME(currentUserID());

+ (BOOL)usesCategoryAccentColors NS_SWIFT_NAME(usesCategoryAccentColors());
+ (nullable UIColor *)categoryAccentColorForAccessory:(nullable PetAccessory *)accessory
    NS_SWIFT_NAME(categoryAccentColor(for:));
+ (UIColor *)resolvedAccentColorForAccessory:(nullable PetAccessory *)accessory
    NS_SWIFT_NAME(resolvedAccentColor(for:));

+ (NSString *)localizedTextForKey:(NSString *)key
                         fallback:(NSString *)fallback
    NS_SWIFT_NAME(localizedText(key:fallback:));

+ (NSString *)formattedPriceForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(formattedPrice(for:));
+ (NSString *)formattedPriceForAccessory:(PetAccessory *)accessory quantity:(NSInteger)quantity
    NS_SWIFT_NAME(formattedPrice(for:quantity:));
+ (NSString *)formattedOriginalPriceForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(formattedOriginalPrice(for:));
/// Present a species only when a single resolved animal category exists.
+ (nullable MainKindsModel *)petCheckKindForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(petCheckKind(for:));
+ (NSString *)categoryNameForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(categoryName(for:));
+ (NSString *)subcategoryNameForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(subcategoryName(for:));
+ (NSString *)accessoryCategoryNameForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(accessoryCategoryName(for:));
+ (NSString *)typeNameForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(typeName(for:));
+ (NSString *)conditionNameForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(conditionName(for:));
+ (NSString *)stockTextForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(stockText(for:));
+ (NSString *)weightTextForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(weightText(for:));
+ (NSString *)sizeTextForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(sizeText(for:));
+ (NSString *)locationNameForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(locationName(for:));
+ (NSString *)createdDateTextForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(createdDateText(for:));
+ (NSString *)expiryDateTextForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(expiryDateText(for:));

+ (BOOL)isUsedAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(isUsed(_:));
+ (BOOL)isProviderMarketplaceAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(isProviderMarketplace(_:));
+ (BOOL)isOwnAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(isOwn(_:));
+ (BOOL)isAccessoryUnavailable:(PetAccessory *)accessory
    NS_SWIFT_NAME(isUnavailable(_:));
+ (BOOL)shouldShowCartForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(shouldShowCart(for:));

+ (NSInteger)cartQuantityForAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(cartQuantity(for:));
+ (NSInteger)cartItemsCount NS_SWIFT_NAME(cartItemsCount());
/// Universal cards submit an absolute quantity. Adds report local acceptance
/// after any provider decision. Edits and removals await CartManager's result.
+ (void)commitCartQuantity:(NSInteger)quantity
             forViewModel:(PPUniversalCellViewModel *)model
       fromViewController:(nullable UIViewController *)viewController
               completion:(PPUniversalCartCompletion)completion
    NS_SWIFT_NAME(commitCartQuantity(_:for:from:completion:));
+ (void)updateCartQuantity:(NSInteger)quantity
              forAccessory:(PetAccessory *)accessory
                completion:(void (^)(BOOL succeeded,
                                     NSInteger cartQuantity,
                                     NSInteger remainingStock))completion
    NS_SWIFT_NAME(updateCartQuantity(_:for:completion:));
+ (PPAccessoryCheckoutPreview *)checkoutPreviewForAccessory:(PetAccessory *)accessory
                                                    quantity:(NSInteger)quantity
    NS_SWIFT_NAME(checkoutPreview(for:quantity:));

+ (nullable id)listenToAccessoryID:(NSString *)accessoryID
                           onChange:(void (^)(PetAccessory * _Nullable updatedAccessory))onChange
    NS_SWIFT_NAME(listenToAccessory(accessoryID:onChange:));
+ (nullable id)listenToAccessoryID:(NSString *)accessoryID
                           onUpdate:(void (^)(PPAccessoryLiveUpdateStatus status,
                                              PetAccessory * _Nullable updatedAccessory))onUpdate
    NS_SWIFT_NAME(listenToAccessory(accessoryID:onUpdate:));

+ (void)fetchOwnerForAccessory:(PetAccessory *)accessory
                    completion:(void (^)(UserModel * _Nullable user,
                                         NSError * _Nullable error))completion
    NS_SWIFT_NAME(fetchOwner(for:completion:));
+ (void)fetchProviderProfileImageURLForOwnerID:(NSString *)ownerID
                                    completion:(void (^)(NSString * _Nullable imageURL))completion
    NS_SWIFT_NAME(fetchProviderProfileImageURL(ownerID:completion:));
+ (void)fetchProviderProfileImageURLForOwnerID:(NSString *)ownerID
                                  providerType:(NSString *)providerType
                                    completion:(void (^)(NSString * _Nullable imageURL))completion
    NS_SWIFT_NAME(fetchProviderProfileImageURL(ownerID:providerType:completion:));

+ (void)fetchSuggestionsForAccessory:(PetAccessory *)accessory
                          completion:(void (^)(NSArray<PetAccessory *> *items,
                                               BOOL fromSameProvider,
                                               NSError * _Nullable error))completion
    NS_SWIFT_NAME(fetchSuggestions(for:completion:));

/// Resolves the sibling colours of a product, or an empty result when it is standalone.
///
/// Reads `ProductFamilies/{productFamilyId}`, which is world-readable so the colour
/// picker works before sign-in. Performs **no** read at all when the product carries
/// no `productFamilyId`, so the overwhelming majority of products cost nothing.
///
/// The returned dictionaries are the server's ordered `variants[]` projection, already
/// sorted by `sortOrder`. They are display identity only — colour, swatch, SKU,
/// primary image, default flag — and are explicitly **not** an authority for price or
/// stock, which must come from each member's own `petAccessories` document.
+ (void)fetchVariantFamilyForAccessory:(PetAccessory *)accessory
                            completion:(void (^)(NSArray<NSDictionary<NSString *, id> *> *variants,
                                                 NSString * _Nullable variantAxis,
                                                 NSError * _Nullable error))completion
    NS_SWIFT_NAME(fetchVariantFamily(for:completion:));

/// Resolves the full product family document (options, variants, default variant, metadata)
/// or nil when the product is standalone.
+ (void)fetchProductFamilyForAccessory:(PetAccessory *)accessory
                            completion:(void (^)(NSDictionary<NSString *, id> * _Nullable family,
                                                 NSError * _Nullable error))completion
    NS_SWIFT_NAME(fetchProductFamily(for:completion:));

/// Reads one product document by id, unfiltered, for resolving a tapped colour.
+ (void)fetchAccessoryWithID:(NSString *)accessoryID
                  completion:(void (^)(PetAccessory * _Nullable accessory,
                                       NSError * _Nullable error))completion
    NS_SWIFT_NAME(fetchAccessory(accessoryID:completion:));

+ (void)loadFavoriteForAccessoryID:(NSString *)accessoryID
                        completion:(void (^)(BOOL isFavorite,
                                             NSError * _Nullable error))completion
    NS_SWIFT_NAME(loadFavorite(accessoryID:completion:));

+ (void)setFavorite:(BOOL)isFavorite
      accessoryID:(NSString *)accessoryID
        completion:(void (^)(NSError * _Nullable error))completion
    NS_SWIFT_NAME(setFavorite(_:accessoryID:completion:));

+ (void)registerStockNotificationForAccessory:(PetAccessory *)accessory
                                    completion:(void (^)(BOOL succeeded))completion
    NS_SWIFT_NAME(registerStockNotification(for:completion:));

+ (void)addAccessory:(PetAccessory *)accessory
             quantity:(NSInteger)quantity
   fromViewController:(UIViewController *)viewController
            completion:(void (^)(PPAccessoryCartResultCode result,
                                 NSInteger addedQuantity,
                                 NSInteger cartQuantity,
                                 NSInteger remainingStock))completion
    NS_SWIFT_NAME(addToCart(_:quantity:from:completion:));

+ (void)prepareAccessoryForCheckout:(PetAccessory *)accessory
                            quantity:(NSInteger)quantity
                  fromViewController:(UIViewController *)viewController
                           completion:(void (^)(PPAccessoryCartResultCode result,
                                                NSInteger addedQuantity,
                                                NSInteger cartQuantity,
                                                NSInteger remainingStock))completion
    NS_SWIFT_NAME(prepareForCheckout(_:quantity:from:completion:));

/// Opens payment for an immutable, one-item accessory snapshot without
/// reading, mutating, synchronizing, or clearing the shared cart.
+ (void)beginDirectCheckoutForAccessory:(PetAccessory *)accessory
                               quantity:(NSInteger)quantity
                     fromViewController:(UIViewController *)viewController
                             completion:(void (^)(PPAccessoryCartResultCode result))completion
    NS_SWIFT_NAME(beginDirectCheckout(_:quantity:from:completion:));

/// Returns the localized official marketplace title only for the canonical account.
+ (nullable NSString *)officialMarketplaceNameForUserID:(nullable NSString *)userID
    NS_SWIFT_NAME(officialMarketplaceName(forUserID:));
+ (NSString *)displayNameForUser:(UserModel *)user
    NS_SWIFT_NAME(displayName(for:));
+ (nullable NSString *)avatarURLForUser:(UserModel *)user
    NS_SWIFT_NAME(avatarURL(for:));
+ (nullable NSString *)phoneNumberForUser:(UserModel *)user
    NS_SWIFT_NAME(phoneNumber(for:));
+ (BOOL)isUserVerified:(UserModel *)user
    NS_SWIFT_NAME(isVerified(user:));
+ (BOOL)isChatAllowedForUser:(UserModel *)user
    NS_SWIFT_NAME(isChatAllowed(for:));

+ (void)shareAccessory:(PetAccessory *)accessory
     fromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(share(_:from:));
+ (void)callOwner:(UserModel *)owner
      accessory:(PetAccessory *)accessory
fromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(call(owner:accessory:from:));
+ (void)chatWithOwner:(UserModel *)owner
          accessory:(PetAccessory *)accessory
fromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(chat(owner:accessory:from:));
+ (void)chatWithOwner:(UserModel *)owner
            accessory:(PetAccessory *)accessory
         inquiryDraft:(nullable NSString *)draft
   fromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(chat(owner:accessory:inquiryDraft:from:));
+ (void)openSupportFromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(openSupport(from:));
+ (void)openCartFromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(openCart(from:));
+ (BOOL)openPaymentSelectionFromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(openPaymentSelection(from:));
+ (void)openSellerProfileForAccessory:(PetAccessory *)accessory
                                owner:(UserModel *)owner
                          suggestions:(NSArray<PetAccessory *> *)suggestions
                   fromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(openSellerProfile(accessory:owner:suggestions:from:));
+ (void)openAccessory:(PetAccessory *)accessory
    fromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(openAccessory(_:from:));
+ (void)closeFromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(close(from:));

+ (void)presentSignInFromViewController:(UIViewController *)viewController
                              completion:(void (^)(BOOL signedIn))completion
    NS_SWIFT_NAME(presentSignIn(from:completion:));

+ (void)loadImageAtURL:(nullable NSString *)urlString
             completion:(void (^)(UIImage * _Nullable image))completion
    NS_SWIFT_NAME(loadImage(url:completion:));
+ (void)prefetchImageURLs:(NSArray<NSString *> *)urlStrings
    NS_SWIFT_NAME(prefetch(urls:));

+ (void)trackInteractionCode:(NSInteger)interactionCode
                forAccessory:(PetAccessory *)accessory
    NS_SWIFT_NAME(track(interactionCode:accessory:));
+ (void)playFavoriteFeedback:(BOOL)isFavorite
    NS_SWIFT_NAME(playFavoriteFeedback(isFavorite:));
+ (void)playSelectionFeedback NS_SWIFT_NAME(playSelectionFeedback());

@end

NS_ASSUME_NONNULL_END
