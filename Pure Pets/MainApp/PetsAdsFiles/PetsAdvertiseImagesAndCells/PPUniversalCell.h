#import <UIKit/UIKit.h>
#import "PPCollectionLayoutManager.h"
NS_ASSUME_NONNULL_BEGIN

extern BOOL PPUniversalCellShowsCTA;
BOOL PPUniversalCellGetShowsCTA(void) NS_SWIFT_NAME(PPUniversalCellShowsCTA());
void PPUniversalCellSetShowsCTA(BOOL showsCTA) NS_SWIFT_NAME(PPUniversalCellSetShowsCTA(_:));

typedef void (^PPImageLoader)(UIImageView *_Nullable imageView,
                              NSString *_Nullable url,
                              UIImage *_Nullable placeholder,
                              UIView *_Nullable card);

@class PPUniversalCellViewModel;

/// A cancelled provider change is distinct from a rejected write.
/// Add reports local CartManager acceptance. Edits report the manager's completion.
typedef void (^PPUniversalCartCompletion)(BOOL accepted, BOOL cancelled);

@protocol PPUniversalMoveToCartHandling <NSObject>
- (void)setMoveToCartHandler:(void (^)(PPUniversalCellViewModel *model))handler;
- (void)setSavedForLaterActionState:(NSString * _Nullable)operation blocked:(BOOL)blocked;
@end
 
@protocol PPUniversalCellDelegate <NSObject>

@optional
- (void)PPUniversalCell_tapCard:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_tapShare:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_tapVideo:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_tapFavorite:(PPUniversalCellViewModel *)universalModel;
/// Saved-library-only removal; must never delete the underlying listing or mutate save-for-later.
- (void)PPUniversalCell_removeSavedFavorite:(PPUniversalCellViewModel *)universalModel NS_SWIFT_NAME(ppRemoveSavedFavorite(_:));
- (void)PPUniversalCell_tapEdit:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_tapVisibilityToggle:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_tapDelete:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_changeQuantity:(PPUniversalCellViewModel *)universalModel quantity:(NSInteger)quantity;
- (void)PPUniversalCell_commitQuantity:(PPUniversalCellViewModel *)model
                             quantity:(NSInteger)quantity
                           completion:(PPUniversalCartCompletion)completion
    NS_SWIFT_NAME(ppCommitQuantity(_:quantity:completion:));
- (void)PPUniversalCell_tapChat:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_tapReport:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_tapSaveForLater:(PPUniversalCellViewModel *)universalModel;
- (void)PPUniversalCell_tapMoveToCart:(PPUniversalCellViewModel *)universalModel NS_SWIFT_NAME(ppUniversalCell_tapMove(toCart:));

@end

@interface PPUniversalGradientView : UIView
- (void)applyContextPaletteForContext:(PPCellContext)context;
@end

@interface PPUniversalCell : UICollectionViewCell
@property (nonatomic, weak) id<PPUniversalCellDelegate> delegate;
+ (NSString *)reuseIdentifier;
@property (nonatomic, strong) NSIndexPath *indexPath;
@property (nonatomic, assign) PPCellContext      context;
@property (nonatomic, assign) PPManagerCellLayoutMode   layoutMode;
@property (nonatomic, assign) PPDiscountStyle    discountStyle;
@property (nonatomic, copy, nullable) void (^onTap)(void);

@property (nonatomic, assign, readonly) NSInteger quantity;
- (void)setQuantity:(NSInteger)quantity animated:(BOOL)animated;
- (void)collapseStepper:(BOOL)animated;
- (void)refreshThemeAppearance;
- (void)stopMediaPlayback;

- (void)applyViewModel:(PPUniversalCellViewModel *)vm
               context:(PPCellContext)context
            layoutMode:(PPManagerCellLayoutMode)layout
          discountMode:(PPDiscountStyle)discountStyle
           imageLoader:(PPImageLoader)loader;

@property (nonatomic, assign) BOOL hideTopBadge;
@property (nonatomic, assign) BOOL showCTA;
@property (nonatomic, assign) BOOL forceShowsOwnerMenuButton;
@property (nonatomic, assign) BOOL showsSubtitle;
@property (nonatomic, assign) BOOL dataViewPresentation;
@property (nonatomic, assign) BOOL isHomePresentation;
@property (nonatomic, assign) BOOL usesCarePalette;
@property (nonatomic, assign) BOOL userBordersV2;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) PPUniversalGradientView *imageContainer;

/// Registers the SwiftUI PPUniversalCardHostingCell under reuseIdentifier @"PPUniversalCell".
+ (void)pp_registerInCollectionView:(UICollectionView *)collectionView;

/// Dequeues a PPUniversalCardHostingCell. Returns the cell as `id`; callers
/// should rely on dynamic dispatch for the PPUniversalCell-compatible API.
+ (id)pp_dequeueFromCollectionView:(UICollectionView *)collectionView
                         indexPath:(NSIndexPath *)indexPath;

/// Returns YES when the cell is a PPUniversalCardHostingCell.
+ (BOOL)pp_isUniversalCell:(UICollectionViewCell *)cell;
@end

NS_ASSUME_NONNULL_END
