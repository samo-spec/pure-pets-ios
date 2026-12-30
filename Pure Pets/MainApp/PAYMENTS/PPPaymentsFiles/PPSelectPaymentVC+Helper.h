#import "PPSelectPaymentVC.h"
#import "PPPaymentFormViewController.h"
#import "PPPaymentMethodCell.h"
#import "PPDesignTokens.h"
 

NS_ASSUME_NONNULL_BEGIN

@class UserPaymentInstrument;
@class UserPaymentInstrumentManager;
@class PaymentMethod;
@class PPPaymentSectionHeaderView;

// Measurement, collection rows and supplementary views use the same column.
static const CGFloat PPPaymentColumnMaxWidth = 680.0;

NS_INLINE CGFloat PPPaymentColumnInset(CGFloat width) {
    return MAX(PPScreenMargin, (width - PPPaymentColumnMaxWidth) / 2.0);
}

@interface PPSelectPaymentVC ()

@property (nonatomic, strong, nullable) PPPaymentFormViewController *paymentFormVC;
@property (nonatomic, strong) NSArray<PaymentMethod *> *availableMethods;
@property (nonatomic, strong) PPContextAwareCheckoutView *summaryView;
@property (nonatomic, strong) UICollectionView *paymentCollection;
@property (nonatomic, strong) PPPaymentMethodCell *methodSizingCell;
@property (nonatomic, strong) UserPaymentInstrumentManager *instrumentManager;
@property (nonatomic, strong) NSArray<UserPaymentInstrument *> *userInstruments;
@property (nonatomic, assign) BOOL paymentSelectionWasExplicit;
@property (nonatomic, copy, nullable) NSString *initialPaymentSelectionID;

- (void)pp_configurePaymentSection:(UICollectionReusableView *)view ofKind:(NSString *)kind;
- (CGFloat)pp_paymentSectionHeightForKind:(NSString *)kind width:(CGFloat)width;
- (void)pp_updateCheckoutReview;
- (BOOL)pp_checkoutInteractionLocked;
- (void)setSummuryViewAtBottom;
- (nullable NSString *)pp_checkoutRequiredActionTitle;

@end

@interface PPPaymentSectionHeaderView : UICollectionReusableView
@end

@interface PPSelectPaymentVC (PPPaymentHelper) <UICollectionViewDelegate,
                                                UICollectionViewDataSource,
                                                UICollectionViewDelegateFlowLayout,
                                                UISheetPresentationControllerDelegate,
                                                PaymentHeightDelegate,
                                                PPPaymentMethodCellDelegate>

- (PaymentMethod *)method:(NSString *)title icon:(NSString *)icon color:(UIColor *)color;
- (void)onSelectPayment:(UIButton *)sender;
- (void)pp_applyDefaultSelectionIfNeeded;
- (NSArray<UserPaymentInstrument *> *)pp_displayedInstruments;
- (BOOL)pp_usesPairedPocketsInCollection:(UICollectionView *)collection count:(NSUInteger)count;
- (nullable UserPaymentInstrument *)pp_resolvedSelectedInstrument;
- (NSString *)pp_selectedCheckoutPaymentMethodID;
- (void)pp_refreshCheckoutCallToAction;

@end

NS_ASSUME_NONNULL_END
