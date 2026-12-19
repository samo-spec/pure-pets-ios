#import <UIKit/UIKit.h>
#import "EnumValues.h"

NS_ASSUME_NONNULL_BEGIN

@class PPUniversalCellViewModel;
@class PetAccessory;

typedef NS_ENUM(NSInteger, PPUniversalAvailabilityTone) {
    PPUniversalAvailabilityToneNeutral = 0,
    PPUniversalAvailabilityToneAvailable,
    PPUniversalAvailabilityToneLimited,
    PPUniversalAvailabilityToneUnavailable,
    PPUniversalAvailabilityToneUsed
};

@interface PPCornerBlurView : UIView

@property (nonatomic, copy, nullable) void (^layoutSubviewsBlock)(void);
@property (nonatomic, strong, nullable) UIVisualEffectView *blurView;

- (void)applyBlurStyle:(UIBlurEffectStyle)style
             tintColor:(nullable UIColor *)tintColor;

@end

/// Keeps legacy app services and model-specific presentation rules out of SwiftUI.
/// The SwiftUI cell remains a renderer while this bridge preserves the existing
/// authentication, cart, favorite, and stock-notification contracts.
@interface PPUniversalCellSwiftUIBridge : NSObject

+ (NSString *)localizedStringForKey:(NSString *)key fallback:(NSString *)fallback;
+ (BOOL)isRightToLeft;
+ (BOOL)isUserLoggedIn;
+ (void)showLoginPrompt;

+ (BOOL)isAccessoryViewModel:(PPUniversalCellViewModel *)viewModel;
+ (BOOL)isAdvertisementViewModel:(PPUniversalCellViewModel *)viewModel;
+ (BOOL)isServiceLike:(PPUniversalCellViewModel *)viewModel;
+ (BOOL)isUsedAccessoryViewModel:(PPUniversalCellViewModel *)viewModel;
+ (BOOL)usesQuantityControlForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (BOOL)prefersContainedImageForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (BOOL)showsDiscountPresentationForViewModel:(PPUniversalCellViewModel *)viewModel;

+ (NSInteger)stockLimitForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (NSInteger)cartQuantityForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (NSString *)favoritesCollectionForContext:(PPCellContext)context;
+ (NSString *)favoriteUserID;
/// Adoption reads include legacy library records; new writes use Community.
+ (void)removeSavedAdoptionItem:(NSString *)itemID completion:(void (^)(NSError * _Nullable error))completion;
+ (void)readFavoriteItem:(NSString *)itemID collection:(NSString *)collection
              completion:(void (^)(BOOL known, BOOL saved))completion
    NS_SWIFT_NAME(readFavorite(itemID:collection:completion:));
+ (void)requestFavoriteChangeForItem:(NSString *)itemID collection:(NSString *)collection
                          completion:(void (^)(BOOL changed, BOOL saved))completion
    NS_SWIFT_NAME(requestFavoriteChange(itemID:collection:completion:));

+ (nullable NSString *)displaySubtitleForViewModel:(PPUniversalCellViewModel *)viewModel
                                           context:(PPCellContext)context
                                  horizontalLayout:(BOOL)horizontalLayout
                                  dataViewPresenter:(BOOL)dataViewPresenter
                                     showsSubtitle:(BOOL)showsSubtitle;
+ (nullable NSString *)descriptionTextForViewModel:(PPUniversalCellViewModel *)viewModel
    NS_SWIFT_NAME(descriptionText(for:));
+ (nullable NSString *)availabilityTextForViewModel:(PPUniversalCellViewModel *)viewModel
                                            context:(PPCellContext)context
                                   horizontalLayout:(BOOL)horizontalLayout
                                   dataViewPresenter:(BOOL)dataViewPresenter;
+ (PPUniversalAvailabilityTone)availabilityToneForViewModel:(PPUniversalCellViewModel *)viewModel
                                                     context:(PPCellContext)context;
+ (nullable NSString *)metadataTextForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (nullable NSString *)metadataSystemImageForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (nullable NSString *)advertisementGenderValueForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (BOOL)hasVariantsForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (nullable NSString *)variantInfoTextForViewModel:(PPUniversalCellViewModel *)viewModel;
+ (nullable NSString *)variantInfoIconForViewModel:(PPUniversalCellViewModel *)viewModel;

/// YES when the card represents a variant family, so a quantity mutation has no
/// single sellable target. Callers must resolve a variant before writing to the
/// cart instead of committing the family's default document.
+ (BOOL)requiresVariantSelectionForViewModel:(PPUniversalCellViewModel *)viewModel
    NS_SWIFT_NAME(requiresVariantSelection(for:));

/// The legacy catalogue model backing an accessory card, or nil for any other
/// kind of view model. Keeps model-class knowledge out of the SwiftUI layer.
+ (nullable PetAccessory *)accessoryForViewModel:(PPUniversalCellViewModel *)viewModel
    NS_SWIFT_NAME(accessory(for:));

+ (void)fetchOwnerProfileForUID:(NSString *)uid
                      viewModel:(PPUniversalCellViewModel *)viewModel
                     completion:(void (^)(NSString * _Nullable name, NSString * _Nullable avatarURL, double rating))completion;

+ (BOOL)isSuggestionsSectionForViewModel:(PPUniversalCellViewModel *)viewModel
                                delegate:(nullable id)delegate;

+ (void)registerStockNotificationForViewModel:(PPUniversalCellViewModel *)viewModel
                                    completion:(void (^)(BOOL succeeded))completion;

@end

NS_ASSUME_NONNULL_END
