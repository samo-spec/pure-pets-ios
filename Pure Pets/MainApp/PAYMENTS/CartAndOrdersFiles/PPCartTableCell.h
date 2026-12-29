//  PPCartTableCell.h
//  Pure Pets

#import <UIKit/UIKit.h>
@class CartItem;

NS_ASSUME_NONNULL_BEGIN

/// Callback for quantity intent and saved-item actions.
typedef void(^PPCartCellActionBlock)(CartItem *item, NSString *action);

@interface PPCartTableCell : UITableViewCell

@property (nonatomic, strong, readonly) UIImageView *itemImageView;
@property (nonatomic, strong, readonly) UILabel *nameLabel;
@property (nonatomic, strong, readonly) UILabel *variantOptionsLabel;
@property (nonatomic, strong, readonly) UILabel *priceLabel;
@property (nonatomic, strong, readonly) UILabel *quantityLabel;
@property (nonatomic, strong, readonly) UIButton *saveForLaterButton;

/// Called for quantity/saved-item buttons. The cell never mutates CartItem quantity.
@property (nonatomic, copy, nullable) PPCartCellActionBlock onAction;

/// Configure the cell with a cart item
- (void)configureWithItem:(CartItem *)item;
/// Uses the same product, price and availability hierarchy in the item and stock sheets.
- (void)prepareForCartSheetWithReadOnlyQuantity:(BOOL)readOnly;
- (BOOL)representsCartItem:(CartItem *)item;
/// Presentation of manager-owned availability and synchronization, without mutating the item.
- (void)updateCartStateWithAvailableQuantity:(NSInteger)availableQuantity
                               syncPending:(BOOL)syncPending
                                    locked:(BOOL)locked
                    quantityChangesEnabled:(BOOL)quantityChangesEnabled;
- (void)configureWithSavedForLaterItem:(CartItem *)item
                      pendingOperation:(nullable NSString *)pendingOperation
                             completed:(BOOL)completed;
- (void)playSavedForLaterArrivalAnimation;
- (void)playSavedForLaterArrivalAnimationWithCompletion:(nullable dispatch_block_t)completion;
- (void)pp_setCardHighlighted:(BOOL)highlighted animated:(BOOL)animated;
- (void)pp_applyPressTargetsToButton:(UIButton *)button;
- (void)pp_buttonTouchDown:(UIButton *)button;
- (void)pp_buttonTouchUp:(UIButton *)button;
@end

NS_ASSUME_NONNULL_END
