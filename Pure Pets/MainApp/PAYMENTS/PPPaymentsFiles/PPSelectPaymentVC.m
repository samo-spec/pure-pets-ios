//
//  PPPaymentSelectionViewController.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 01/11/2025.
//

#import "PPSelectPaymentVC.h"
#import "PPAuthScaffoldView.h"
#import <Pure_Pets-Swift.h>
#import "PPSelectPaymentVC+Helper.h"
#import "PPImageLoaderManager.h"
#import "PPBottomSurfaceCoordinator.h"
#import "PPAddressPickerView.h"
#import "PPCheckoutCoordinator.h"
#import "PPPaymentManager.h"
#import "CartManager.h"
#import "CartViewController.h"
#import "CartItem.h"
#import "PetAccessory.h"
#import "PetAccessoryManager.h"
#import "PPCartCalculator.h"
#import "PPAddressesManager.h"
#import "UserModel.h"
#import "AddressFormVC.h"
#import "UserManager.h"
#import "CountryModel.h"
#import "CountryCodeModel.h"
#import "PPSelectOptionViewController.h"
#import "PPCommerceFeedbackManager.h"
#import "PPOrderDetailsRouter.h"

#import "PPSelectAddressVC.h"
#import <QuartzCore/QuartzCore.h>
#import <os/signpost.h>

@import FirebaseAuth;
@import FirebaseFirestore;

#define PPORDERLog(fmt, ...) NSLog((@"PPBackend > SELECT_PAYMENT : " fmt), ##__VA_ARGS__)

static NSString * const PPOrderCheckoutPreflightErrorDomain = @"PPOrderCheckoutPreflight";
static NSInteger const PPOrderCheckoutPreflightCodeInvalidQIBPhone = 1004;

static os_log_t PPPaymentPresentationLog(void)
{
    static os_log_t log;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        log = os_log_create("com.purepets", "CheckoutPresentation");
    });
    return log;
}

static BOOL PPPaymentUsesExpandedTextMetrics(UITraitCollection *traits)
{
    UIContentSizeCategory category = traits.preferredContentSizeCategory;
    return UIContentSizeCategoryIsAccessibilityCategory(category) ||
        [category isEqualToString:UIContentSizeCategoryExtraExtraLarge] ||
        [category isEqualToString:UIContentSizeCategoryExtraExtraExtraLarge];
}

#pragma mark - ViewController

// Flow layout authors a row in collection order. Mirror that row for the app's Arabic locale.
@interface PPPaymentWalletLayout : UICollectionViewFlowLayout
@end

@implementation PPPaymentWalletLayout
- (UIUserInterfaceLayoutDirection)developmentLayoutDirection { return UIUserInterfaceLayoutDirectionLeftToRight; }
- (BOOL)flipsHorizontallyInOppositeLayoutDirection { return YES; }
@end

@interface PPSelectPaymentVC (PPCheckoutChoices)
- (void)pp_refreshMethodList;
- (void)pp_showMethodList;
@end
@interface PPSelectPaymentVC () <AddressFormVCDelegate>
@property (nonatomic, strong) UIControl *reviewButton;
@property (nonatomic, strong) UILabel *receiptHeading;
@property (nonatomic, strong) UILabel *reviewTitle;
@property (nonatomic, strong) UILabel *subtotalAmount;
@property (nonatomic, strong) UILabel *feeAmount;
@property (nonatomic, strong) UIStackView *receiptContents;
@property (nonatomic, strong) UIStackView *orderPictures;
@property (nonatomic, copy) NSArray<NSString *> *receiptURLs;
@property (nonatomic, strong) PPCartSummary *confirmedQuote;
@property (nonatomic, copy) NSDictionary *confirmedSelection;
@property (nonatomic, strong, nullable) UIVisualEffectView *dimOverlay;
@property (nonatomic, strong) UILabel *collectionHintLabel;
@property (nonatomic, strong) NSArray<PPAddressModel *> *Addresses;
@property (nonatomic, strong) PPAddressModel *selectedAddress;
@property (nonatomic, strong) PPCheckoutCoordinator *checkoutCoordinator;
@property (nonatomic, copy, nullable) NSArray<CartItem *> *explicitCheckoutItems;
@property (nonatomic, assign) BOOL awaitingFeeVerification;
@property (nonatomic, copy) dispatch_block_t pendingDecision;
@property (nonatomic, weak) UIViewController *checkoutDecision;
@property (nonatomic, assign) BOOL isCheckoutInProgress;
@property (nonatomic, assign) BOOL isAwaitingCheckoutCancellation;
@property (nonatomic, strong, nullable) PPOrder *pendingCheckoutCancellationOrder;
@property (nonatomic, strong) id<FIRListenerRegistration> addressesListener;
@property (nonatomic, strong) PPAddressPickerView *locView;
@property (nonatomic, strong) UIStackView *navTitleSubtitleStack;
@property (nonatomic, strong) UIButton *heroBackButton;
@property (nonatomic, strong) UILabel *heroTitleLabel;
@property (nonatomic, strong) UILabel *heroSubtitleLabel;
@property (nonatomic, strong) UIStackView *paymentPreludeView;
@property (nonatomic, strong) UIStackView *deliveryDetailsView;
@property (nonatomic, strong) UIView *receiptDivider;
@property (nonatomic, strong) UIStackView *methodStatusStack;
@property (nonatomic, strong) UIStackView *methodStatusLine;
@property (nonatomic, strong) UILabel *methodStatusLabel;
@property (nonatomic, strong) UIActivityIndicatorView *methodLoadingIndicator;
@property (nonatomic, strong) UIButton *retryMethodsButton;
@property (nonatomic, assign) BOOL isLoadingPaymentInstruments;
@property (nonatomic, assign) BOOL paymentInstrumentsLoadFailed;
@property (nonatomic, assign) NSUInteger paymentInstrumentLoadGeneration;
@property (nonatomic, assign) CGFloat paymentContentWidth;
@property (nonatomic, copy) NSString *addressesUserID;
@property (nonatomic, copy) NSString *selectedAddressID;
@property (nonatomic, assign) NSUInteger addressSessionGeneration;
@property (nonatomic, assign) NSUInteger addressRefreshGeneration;
@property (nonatomic, assign) NSUInteger checkoutPreflightGeneration;
@property (nonatomic, assign) BOOL isPreparingCheckout;
@property (nonatomic, assign) BOOL isLoadingAddresses;
@property (nonatomic, assign) BOOL addressesLoadFailed;
@property (nonatomic, assign) BOOL hasLoadedAddresses;
@property (nonatomic, strong) UILabel *checkoutNoticeLabel;
@property (nonatomic, strong) UIButton *retryAddressButton;
@property (nonatomic, strong) UIStackView *addressStatusStack;
@property (nonatomic, strong) UIButton *paymentContactButton;
@property (nonatomic, copy) NSString *checkoutReviewMessage;
@property (nonatomic, copy, nullable) void (^dismissPhoneEditor)(void);
@property (nonatomic, assign) BOOL phoneEditorPresented;
@property (nonatomic, assign) NSUInteger phoneEditorGeneration;
@property (nonatomic, assign) os_signpost_id_t presentationTraceID;
@property (nonatomic, copy, nullable) NSString *lastCollectionLayoutSignature;


- (void)pp_applyPaymentHeroNavBar;
- (void)pp_applyPaymentHeroTheme;
- (void)pp_updatePaymentLayoutMetrics;
- (BOOL)pp_prefersCondensedCheckoutSummary;
- (void)pp_applyAdaptiveSummaryPresentation;
- (void)pp_updateMethodStatus;
- (NSString *)pp_normalizedValidPhoneFromString:(NSString *)rawPhone;
- (void)pp_showQIBMobileNumberSheetForAddress:(PPAddressModel *)address;
- (NSArray<CartItem *> *)pp_checkoutItems;
- (PPCartSummary *)pp_checkoutSummary;
+ (BOOL)pp_pushFromViewController:(UIViewController *)viewController
                     checkoutItems:(nullable NSArray<CartItem *> *)checkoutItems;
@end


@implementation PPSelectPaymentVC

+ (BOOL)pushFromViewController:(UIViewController *)viewController
{
    return [self pp_pushFromViewController:viewController
                             checkoutItems:nil];
}

+ (BOOL)pushFromViewController:(UIViewController *)viewController
                 checkoutItems:(NSArray<CartItem *> *)checkoutItems
{
    if (checkoutItems.count == 0) {
        return NO;
    }
    return [self pp_pushFromViewController:viewController
                             checkoutItems:checkoutItems];
}

+ (BOOL)pp_pushFromViewController:(UIViewController *)viewController
                     checkoutItems:(nullable NSArray<CartItem *> *)checkoutItems
{
    UINavigationController *navigationController = nil;
    if ([viewController isKindOfClass:UINavigationController.class]) {
        navigationController = (UINavigationController *)viewController;
    } else {
        navigationController = viewController.navigationController;
    }

    if (!navigationController) {
        return NO;
    }
    if ([navigationController.topViewController isKindOfClass:self]) {
        // A legacy caller may safely treat the existing cart payment screen
        // as open; a scoped request must never inherit that screen's items.
        return checkoutItems == nil;
    }

    os_signpost_id_t initializationTrace = os_signpost_id_generate(PPPaymentPresentationLog());
    os_signpost_interval_begin(PPPaymentPresentationLog(), initializationTrace, "PaymentControllerInit");
    PPSelectPaymentVC *paymentViewController = [[self alloc] init];
    os_signpost_interval_end(PPPaymentPresentationLog(), initializationTrace, "PaymentControllerInit");
    paymentViewController.explicitCheckoutItems = checkoutItems.copy;
    [paymentViewController pp_beginPresentationTrace];
    [navigationController pushViewController:paymentViewController animated:YES];
    return YES;
}

- (NSArray<CartItem *> *)pp_checkoutItems
{
    return self.explicitCheckoutItems ?: CartManager.sharedManager.cartItems;
}

- (PPCartSummary *)pp_checkoutSummary
{
    NSArray<CartItem *> *items = [self pp_checkoutItems];
    double shippingFee = items.count > 0
        ? MAX(0.0, CartManager.sharedManager.deliveryFee)
        : 0.0;
    return [PPCartCalculator summaryForItems:items shippingFee:shippingFee];
}

- (void)pp_beginPresentationTrace
{
    if (self.presentationTraceID != OS_SIGNPOST_ID_INVALID) return;
    self.presentationTraceID = os_signpost_id_generate(PPPaymentPresentationLog());
    os_signpost_interval_begin(PPPaymentPresentationLog(), self.presentationTraceID, "CartToPaymentPresentation");
}

- (void)pp_endPresentationTrace:(BOOL)appeared
{
    if (self.presentationTraceID == OS_SIGNPOST_ID_INVALID) return;
    os_signpost_interval_end(PPPaymentPresentationLog(), self.presentationTraceID, "CartToPaymentPresentation",
                            "%{public}s", appeared ? "appeared" : "cancelled");
    self.presentationTraceID = OS_SIGNPOST_ID_INVALID;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self pp_endPresentationTrace:YES];
    dispatch_block_t decision = self.pendingDecision;
    if (decision) decision();
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[CartManager sharedManager] refreshPricingConfiguration];
    [[CartManager sharedManager] refreshCartStockAvailabilityIfNeededWithCompletion:nil];
    [self pp_hydrateExplicitCheckoutItemsIfNeeded];
    [self pp_applyPaymentHeroNavBar];
    [self pp_applyPaymentHeroTheme];
    [self.summaryView setCheckoutLoading:self.isCheckoutInProgress || self.isPreparingCheckout];
    [_summaryView pp_startTrustBannerShimmer];
    [self pp_setupInitialAddressState];
    [self pp_updateCheckoutReview];
    [self pp_applyAdaptiveSummaryPresentation];

    self.navigationController.view.backgroundColor = AppBackgroundClr ?: UIColor.systemBackgroundColor;
    self.edgesForExtendedLayout = UIRectEdgeAll;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self pp_endPresentationTrace:NO];
    [self.summaryView pp_stopTrustBannerShimmer];

    [self pp_navBarSetVisible:YES animated:YES];
    // Leaving review invalidates unfinished preflight; QIB lifecycle remains with its coordinator.
    if (self.isPreparingCheckout) {
        self.checkoutPreflightGeneration += 1;
        [self pp_setPreparingCheckout:NO];
    }
    if (self.isMovingFromParentViewController && self.dismissPhoneEditor) self.dismissPhoneEditor();
}

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil {
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    if (self) {
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (PPBottomSurfaceKind)pp_preferredBottomSurfaceKind {
    return PPBottomSurfaceKindSummaryBottomBar;
}

- (void)viewDidLoad {
    os_signpost_id_t constructionTraceID = os_signpost_id_generate(PPPaymentPresentationLog());
    os_signpost_interval_begin(PPPaymentPresentationLog(), constructionTraceID, "PaymentViewConstruction");
    [super viewDidLoad];
    self.hidesBottomBarWhenPushed = YES;

    self.instrumentManager = [UserPaymentInstrumentManager sharedManager];
    self.availableMethods = [PaymentMethod defaultMethods];
    self.userInstruments = @[];
    self.paymentSelectionWasExplicit = NO;
    self.initialPaymentSelectionID = nil;
    self.view.backgroundColor = AppBackgroundClr;
    self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.navigationItem.title = nil;

    [self pp_setupHeroSection];
    [self pp_setupPaymentSections];
    [self setSummuryViewAtBottom];
    [self setupPaymentCollection];
    [self pp_applyDefaultSelectionIfNeeded];
    [self pp_refreshCheckoutCallToAction];
    [self fetchUserPaymentInstruments];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleAddressDidChangeNotification:)
                                                 name:PPAddressesDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleUserDidSyncNotification:)
                                                 name:PPUserManagerDidSyncCurrentUserNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleUserDidSignOutNotification:)
                                                 name:PPUserManagerDidSignOutNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handlePricingConfigurationDidChangeNotification:)
                                                 name:kCartPricingConfigurationDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handlePricingConfigurationDidChangeNotification:)
                                                 name:kCartUpdatedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleLanguageDidChangeNotification:)
                                                 name:@"LanguageDidChangeNotification"
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleLanguageDidChangeNotification:)
                                                 name:PPLanguageDidChangeNotification
                                               object:nil];
    os_signpost_interval_end(PPPaymentPresentationLog(), constructionTraceID, "PaymentViewConstruction");
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];

    [self pp_applyPaymentHeroTheme];
    [self pp_updatePaymentLayoutMetrics];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];

    BOOL appearanceChanged = !previousTraitCollection ||
        previousTraitCollection.userInterfaceStyle != self.traitCollection.userInterfaceStyle ||
        previousTraitCollection.accessibilityContrast != self.traitCollection.accessibilityContrast;
    if (appearanceChanged) {
        [self pp_applyPaymentHeroTheme];
    }

    BOOL contentSizeChanged = !previousTraitCollection ||
        ![previousTraitCollection.preferredContentSizeCategory
            isEqualToString:self.traitCollection.preferredContentSizeCategory];
    if (contentSizeChanged) {
        if (self.receiptContents) [self pp_adaptReceiptRows];
        [self pp_refreshMethodList];
        if (self.paymentContactButton) {
            [self pp_configurePaymentContactWithPhone:[self pp_validQIBPhoneForAddress:self.selectedAddress]];
        }
        [self pp_updatePaymentLayoutMetrics];
        [self pp_applyAdaptiveSummaryPresentation];
        [self.paymentCollection.collectionViewLayout invalidateLayout];
        [self.paymentCollection reloadData];
    }
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator
{
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    __weak typeof(self) weakSelf = self;
    [coordinator animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self pp_updatePaymentLayoutMetrics];
        [self pp_applyAdaptiveSummaryPresentation];
        [self.paymentCollection.collectionViewLayout invalidateLayout];
    }];
}

- (void)setSummuryViewAtBottom
{
    self.summaryView = [[PPContextAwareCheckoutView alloc] init];
    self.summaryView.presentationMode = PPContextAwareCheckoutModePayment;
    [self.view addSubview:self.summaryView];
    self.summaryView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.summaryView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:0.0].active = YES;
    [self.summaryView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor].active = YES;
    [self.summaryView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor].active = YES;

    // Keep the existing checkout dock immediately available during navigation.
    [self.summaryView skipCardEntranceAnimation];

    __weak typeof(self) weakSelf = self;
    self.summaryView.onTapCheckOut = ^{
        NSLog(@"Checkout tapped on PPSelectPaymentVC+Helper");
        [weakSelf finishPayments];
    };

    // Configure all data inside performWithoutAnimation so internal
    // setters (e.g. setShowsItemsPreview:) don't fire their own
    // UIView animations that conflict with the entrance reveal.
    NSArray<CartItem *> *checkoutItems = [self pp_checkoutItems];
    PPCartSummary *summary = [self pp_checkoutSummary];

    [UIView performWithoutAnimation:^{
        [self pp_updateOrderReceipt:summary items:checkoutItems];
        [self.summaryView updateTotalsWithItems:summary.subtotal shipping:summary.shippingFee showTitle:NO];
        [self.summaryView updatePreviewItems:checkoutItems];
        [self.summaryView setCheckoutBTNTitle:kLang(@"payment_pay_now") image:[UIImage pp_symbolNamed:@"creditcard.fill" pointSize:18
                                                                                        weight:UIImageSymbolWeightSemibold scale:UIImageSymbolScaleLarge palette:@[AppForgroundColr,AppForgroundColr] makeTemplate:NO]];
        [self.summaryView invalidateIntrinsicContentSize];
        [self.summaryView setNeedsLayout];
    }];
    [self pp_applyAdaptiveSummaryPresentation];

    if (checkoutItems.count > 0) {
        [_summaryView pp_startTrustBannerShimmer];
    }

    // The consequential action is visible as soon as the screen is ready.
    self.summaryView.alpha = 1.0;
    self.summaryView.accessibilityIdentifier = @"paymentSelection.checkout";
}

#pragma mark - Payment Review Presentation

- (UILabel *)pp_reviewLabelWithText:(NSString *)text
                              font:(UIFont *)font
                             style:(UIFontTextStyle)style
                             color:(UIColor *)color
{
    UILabel *label = [UILabel new];
    label.font = [[UIFontMetrics metricsForTextStyle:style]
        scaledFontForFont:font ?: [UIFont systemFontOfSize:PPFontBody weight:UIFontWeightRegular]];
    label.adjustsFontForContentSizeCategory = YES;
    label.text = text;
    label.textColor = color;
    label.numberOfLines = 0;
    label.textAlignment = Language.alignmentForCurrentLanguage;
    label.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    return label;
}

- (void)pp_reviewOrder
{
    if ([self pp_checkoutInteractionLocked] || self.presentedViewController || self.phoneEditorPresented) return;
    [self.summaryView presentOrderReview];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    (void)scrollView;
    self.navTitleSubtitleStack.hidden = NO;
}

- (UIStackView *)pp_quoteLine:(NSString *)caption amountLabel:(UILabel *)amount
{
    UILabel *label = [self pp_reviewLabelWithText:caption font:[GM MidFontWithSize:PPFontBody]
                                           style:UIFontTextStyleBody color:AppSecondaryTextClr];
    [amount setContentHuggingPriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
    [amount setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[label, amount]];
    line.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    BOOL expanded = PPPaymentUsesExpandedTextMetrics(self.traitCollection);
    line.axis = expanded ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    line.spacing = expanded ? PPSpaceXXS : PPSpaceSM;
    amount.textAlignment = expanded ? Language.alignmentForCurrentLanguage : (Language.isRTL ? NSTextAlignmentLeft : NSTextAlignmentRight);
    return line;
}

- (void)pp_adaptReceiptRows
{
    BOOL expanded = PPPaymentUsesExpandedTextMetrics(self.traitCollection);
    self.receiptContents.axis = expanded ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    self.receiptContents.alignment = expanded ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    for (UILabel *value in @[self.subtotalAmount, self.feeAmount]) {
        UIStackView *line = (UIStackView *)value.superview;
        line.axis = expanded ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
        line.spacing = expanded ? PPSpaceXXS : PPSpaceSM;
        value.textAlignment = expanded ? Language.alignmentForCurrentLanguage : (Language.isRTL ? NSTextAlignmentLeft : NSTextAlignmentRight);
    }
}

- (void)pp_installOrderReceipt
{
    self.receiptHeading = [self pp_reviewLabelWithText:kLang(@"checkout_user_payment") font:[GM boldFontWithSize:PPFontLargeTitle]
                                                style:UIFontTextStyleLargeTitle color:AppPrimaryTextClr];
    self.receiptHeading.accessibilityTraits = UIAccessibilityTraitHeader;
    self.receiptHeading.accessibilityIdentifier = @"checkout.orderHeading";
    self.receiptHeading.hidden = YES;

    self.reviewButton = [UIControl new];
    self.reviewButton.isAccessibilityElement = YES;
    self.reviewButton.accessibilityIdentifier = @"checkout.reviewItems";
    self.reviewButton.accessibilityTraits = UIAccessibilityTraitButton;
    self.reviewButton.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    [self.reviewButton addTarget:self action:@selector(pp_reviewOrder) forControlEvents:UIControlEventTouchUpInside];

    self.orderPictures = [UIStackView new];
    self.orderPictures.spacing = -PPSpaceMD;
    self.orderPictures.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.reviewTitle = [self pp_reviewLabelWithText:@"" font:[GM boldFontWithSize:PPFontTitle3]
                                             style:UIFontTextStyleHeadline color:AppPrimaryTextClr];
    UILabel *reviewHint = [self pp_reviewLabelWithText:kLang(@"checkout_user_review") font:[GM MidFontWithSize:PPFontCallout]
                                                style:UIFontTextStyleCallout color:AppSecondaryTextClr];
    UIStackView *copy = [[UIStackView alloc] initWithArrangedSubviews:@[self.reviewTitle, reviewHint]];
    copy.axis = UILayoutConstraintAxisVertical;
    copy.spacing = PPSpaceXXS;
    self.receiptContents = [[UIStackView alloc] initWithArrangedSubviews:@[self.orderPictures, copy]];
    self.receiptContents.spacing = PPSpaceBase;
    self.receiptContents.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UIImageView *arrow = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.forward"]];
    arrow.contentMode = UIViewContentModeScaleAspectFit;
    arrow.tintColor = AppSecondaryTextClr;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[self.receiptContents, arrow]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = PPSpaceSM;
    row.userInteractionEnabled = NO;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    [self.reviewButton addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [self.reviewButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin],
        [arrow.widthAnchor constraintEqualToConstant:PPSpaceBase],
        [row.topAnchor constraintEqualToAnchor:self.reviewButton.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:self.reviewButton.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:self.reviewButton.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:self.reviewButton.trailingAnchor]
    ]];
    [self.paymentPreludeView addArrangedSubview:self.reviewButton];
    [self.paymentPreludeView setCustomSpacing:PPSpaceMD afterView:self.reviewButton];
    [self.paymentPreludeView addArrangedSubview:self.receiptDivider];

    self.subtotalAmount = [self pp_reviewLabelWithText:@"" font:[GM boldFontWithSize:PPFontBody]
                                                style:UIFontTextStyleBody color:AppPrimaryTextClr];
    self.feeAmount = [self pp_reviewLabelWithText:@"" font:[GM boldFontWithSize:PPFontBody]
                                          style:UIFontTextStyleBody color:AppPrimaryTextClr];
    UIStackView *subtotal = [self pp_quoteLine:kLang(@"order_subtotal_label") amountLabel:self.subtotalAmount];
    UIStackView *fee = [self pp_quoteLine:kLang(@"checkout_user_delivery") amountLabel:self.feeAmount];
    [self.paymentPreludeView addArrangedSubview:subtotal];
    [self.paymentPreludeView setCustomSpacing:PPSpaceXS afterView:subtotal];
    [self.paymentPreludeView addArrangedSubview:fee];
    [self.paymentPreludeView setCustomSpacing:PPSpaceLG afterView:fee];
    [self pp_adaptReceiptRows];
}

- (void)pp_updateOrderReceipt:(PPCartSummary *)quote items:(NSArray<CartItem *> *)items
{
    self.reviewTitle.text = !items.count ? kLang(@"checkout_cart_empty") :
        quote.totalQuantity == 1 ? kLang(@"order_success_items_single") :
        [NSString stringWithFormat:kLang(@"order_success_items_count"), (long)quote.totalQuantity];
    self.reviewButton.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", self.reviewTitle.text, kLang(@"checkout_user_review")];
    self.subtotalAmount.text = [self.summaryView formattedCheckoutAmount:quote.subtotal];
    self.feeAmount.text = [self.summaryView formattedCheckoutAmount:quote.shippingFee];

    NSMutableArray<NSString *> *preview = [NSMutableArray arrayWithCapacity:3];
    for (CartItem *item in items) {
        [preview addObject:item.imageURL ?: @""];
        if (preview.count == 3) break;
    }
    if ([self.receiptURLs isEqualToArray:preview]) return;
    self.receiptURLs = preview;
    for (UIImageView *photo in self.orderPictures.arrangedSubviews) {
        [PPImageLoaderManager.shared cancelImageLoadForImageView:photo];
        [photo removeFromSuperview];
    }
    self.orderPictures.hidden = preview.count == 0;
    for (NSString *url in preview) {
        UIImageView *photo = [UIImageView new];
        photo.isAccessibilityElement = NO;
        photo.backgroundColor = AppSurfColor;
        photo.tintColor = AppSecondaryTextClr;
        photo.contentMode = UIViewContentModeScaleAspectFill;
        photo.layer.cornerRadius = PPSpaceXXXL / 2;
        photo.layer.borderColor = AppBackgroundClr.CGColor;
        photo.layer.borderWidth = 1.0;
        photo.clipsToBounds = YES;
        [photo.widthAnchor constraintEqualToConstant:PPSpaceXXXL].active = YES;
        [photo.heightAnchor constraintEqualToConstant:PPSpaceXXXL].active = YES;
        [self.orderPictures addArrangedSubview:photo];
        [PPImageLoaderManager.shared setImageOnImageView:photo url:url placeholder:[UIImage systemImageNamed:@"pawprint.fill"]
                                       transitionStyle:PPImageTransitionStyleNone complation:nil];
    }
}

- (void)pp_setupHeroSection
{
    self.heroTitleLabel = [self pp_reviewLabelWithText:kLang(@"checkout_user_payment")
                                                font:[GM boldFontWithSize:PPFontTitle1]
                                               style:UIFontTextStyleTitle1 color:AppPrimaryTextClr];
    self.heroTitleLabel.numberOfLines = 1;
    self.heroTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.heroTitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.heroTitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle1]
        scaledFontForFont:[GM boldFontWithSize:PPFontTitle1]];
    self.heroTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    self.heroTitleLabel.accessibilityIdentifier = @"paymentSelection.title";

    self.heroSubtitleLabel = [self pp_reviewLabelWithText:@""
                                                   font:[GM MidFontWithSize:PPFontCaption1]
                                                  style:UIFontTextStyleCaption1 color:AppSecondaryTextClr];
    self.heroSubtitleLabel.numberOfLines = 1;
    self.heroSubtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.heroSubtitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1]
        scaledFontForFont:[GM MidFontWithSize:PPFontCaption1] maximumPointSize:14.0];
    self.heroSubtitleLabel.accessibilityIdentifier = @"paymentSelection.subtitle";

    self.navTitleSubtitleStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.heroTitleLabel, self.heroSubtitleLabel]];
    self.heroSubtitleLabel.hidden = YES;
    self.navTitleSubtitleStack.hidden = NO;
    self.navTitleSubtitleStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.navTitleSubtitleStack.axis = UILayoutConstraintAxisVertical;
    self.navTitleSubtitleStack.alignment = UIStackViewAlignmentFill;
    self.navTitleSubtitleStack.distribution = UIStackViewDistributionFill;
    self.navTitleSubtitleStack.spacing = 1.0;
    self.navTitleSubtitleStack.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;

    self.paymentPreludeView = [UIStackView new];
    self.paymentPreludeView.translatesAutoresizingMaskIntoConstraints = NO;
    self.paymentPreludeView.axis = UILayoutConstraintAxisVertical;
    self.paymentPreludeView.alignment = UIStackViewAlignmentFill;
    self.paymentPreludeView.spacing = PPSpaceSM;
    self.paymentPreludeView.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    [self pp_applyPaymentHeroNavBar];
}

- (void)pp_setupPaymentSections
{
    self.locView = [PPAddressPickerView new];
    [self.locView configureForInlineCheckout];
    self.locView.accessibilityIdentifier = @"paymentSelection.address";
    __weak typeof(self) weakSelf = self;
    self.locView.onPickAddress = ^{ [weakSelf pp_presentAddressPickerOrPrompt]; };
    self.locView.onLayoutHeightChange = ^{
        [weakSelf.paymentCollection.collectionViewLayout invalidateLayout];
    };
    self.checkoutNoticeLabel = [self pp_reviewLabelWithText:@""
        font:[GM MidFontWithSize:PPFontFootnote] style:UIFontTextStyleFootnote color:AppSecondaryTextClr];
    self.checkoutNoticeLabel.accessibilityIdentifier = @"checkout.reviewNotice";
    self.retryAddressButton = [self pp_reviewActionButtonWithTitle:kLang(@"payment_review_retry")
                                                         action:@selector(pp_retryAddresses)];
    UIStackView *addressStatus = [[UIStackView alloc] initWithArrangedSubviews:@[self.checkoutNoticeLabel, self.retryAddressButton]];
    self.addressStatusStack = addressStatus;
    addressStatus.axis = UILayoutConstraintAxisVertical;
    addressStatus.spacing = PPSpaceXS;
    self.paymentContactButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.paymentContactButton.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.paymentContactButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    self.paymentContactButton.accessibilityIdentifier = @"checkout.paymentContact";
    [self.paymentContactButton addTarget:self action:@selector(pp_editPaymentContact) forControlEvents:UIControlEventTouchUpInside];
    NSLayoutConstraint *contactHeight = [self.paymentContactButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin];
    contactHeight.priority = UILayoutPriorityRequired - 1;
    contactHeight.active = YES;

    self.receiptDivider = [UIView new];
    self.receiptDivider.isAccessibilityElement = NO;
    self.receiptDivider.backgroundColor = [UIColor ppSurfaceBorder];
    NSLayoutConstraint *hairline = [self.receiptDivider.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale];
    hairline.priority = UILayoutPriorityRequired - 1;
    hairline.active = YES;

    self.deliveryDetailsView = [[UIStackView alloc] initWithArrangedSubviews:@[self.paymentContactButton]];
    self.deliveryDetailsView.translatesAutoresizingMaskIntoConstraints = NO;
    self.deliveryDetailsView.axis = UILayoutConstraintAxisVertical;
    self.deliveryDetailsView.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UIImageView *phoneDisclosure = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.forward"]];
    phoneDisclosure.tintColor = AppSecondaryTextClr;
    phoneDisclosure.translatesAutoresizingMaskIntoConstraints = NO;
    phoneDisclosure.isAccessibilityElement = NO;
    [self.paymentContactButton addSubview:phoneDisclosure];
    [NSLayoutConstraint activateConstraints:@[
        [phoneDisclosure.trailingAnchor constraintEqualToAnchor:self.paymentContactButton.trailingAnchor constant:-PPSpaceSM],
        [phoneDisclosure.centerYAnchor constraintEqualToAnchor:self.paymentContactButton.centerYAnchor]
    ]];

    UILabel *methodsTitle = [self pp_reviewLabelWithText:kLang(@"checkout_user_method")
                                                  font:[GM boldFontWithSize:PPFontTitle3]
                                                 style:UIFontTextStyleHeadline color:AppPrimaryTextClr];
    methodsTitle.accessibilityTraits = UIAccessibilityTraitHeader;
    methodsTitle.accessibilityIdentifier = @"paymentSelection.methodsTitle";
    self.methodStatusLabel = [self pp_reviewLabelWithText:@""
                                                    font:[GM MidFontWithSize:PPFontFootnote]
                                                   style:UIFontTextStyleFootnote color:AppSecondaryTextClr];
    [self.methodStatusLabel setContentCompressionResistancePriority:UILayoutPriorityRequired - 1.0
                                                            forAxis:UILayoutConstraintAxisVertical];
    self.methodLoadingIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.methodLoadingIndicator.hidesWhenStopped = YES;
    self.methodLoadingIndicator.isAccessibilityElement = NO;
    UIStackView *statusLine = [[UIStackView alloc] initWithArrangedSubviews:@[self.methodLoadingIndicator, self.methodStatusLabel]];
    statusLine.axis = UILayoutConstraintAxisHorizontal;
    statusLine.alignment = UIStackViewAlignmentCenter;
    statusLine.spacing = PPSpaceSM;
    statusLine.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.methodStatusLine = statusLine;

    self.retryMethodsButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.retryMethodsButton.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCallout]
        scaledFontForFont:[GM boldFontWithSize:PPFontCallout]];
    self.retryMethodsButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.retryMethodsButton.titleLabel.numberOfLines = 0;
    [self.retryMethodsButton setTitle:kLang(@"payment_review_retry") forState:UIControlStateNormal];
    [self.retryMethodsButton setTitleColor:AppPrimaryTextClr forState:UIControlStateNormal];
    self.retryMethodsButton.contentHorizontalAlignment = Language.isRTL
        ? UIControlContentHorizontalAlignmentRight : UIControlContentHorizontalAlignmentLeft;
    self.retryMethodsButton.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    NSLayoutConstraint *retryMinimumHeight = [self.retryMethodsButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin];
    retryMinimumHeight.priority = UILayoutPriorityRequired - 1.0;
    retryMinimumHeight.active = YES;
    [self.retryMethodsButton addTarget:self action:@selector(fetchUserPaymentInstruments) forControlEvents:UIControlEventTouchUpInside];
    self.retryMethodsButton.accessibilityIdentifier = @"paymentSelection.retryMethods";
    self.methodStatusStack = [[UIStackView alloc] initWithArrangedSubviews:@[statusLine, self.retryMethodsButton]];
    self.methodStatusStack.axis = UILayoutConstraintAxisVertical;
    self.methodStatusStack.spacing = PPSpaceXS;
    [self pp_installOrderReceipt];
    UILabel *addressTitle = [self pp_reviewLabelWithText:kLang(@"checkout_user_address") font:[GM boldFontWithSize:PPFontTitle3]
                                                   style:UIFontTextStyleHeadline color:AppPrimaryTextClr];
    addressTitle.accessibilityTraits = UIAccessibilityTraitHeader;
    [self.paymentPreludeView addArrangedSubview:addressTitle];
    [self.paymentPreludeView addArrangedSubview:self.locView];
    [self.paymentPreludeView setCustomSpacing:PPSpaceBase afterView:self.locView];
    [self.paymentPreludeView addArrangedSubview:addressStatus];
    [self.paymentPreludeView addArrangedSubview:methodsTitle];
    [self.paymentPreludeView addArrangedSubview:self.methodStatusStack];
    [self pp_updateMethodStatus];
    [self pp_setupInitialAddressState];
}

- (UIButton *)pp_reviewActionButtonWithTitle:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCallout]
        scaledFontForFont:[GM MidFontWithSize:PPFontCallout]];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    button.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    button.contentHorizontalAlignment = Language.isRTL ? UIControlContentHorizontalAlignmentRight : UIControlContentHorizontalAlignmentLeft;
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:AppPrimaryClr forState:UIControlStateNormal];
    NSLayoutConstraint *minimumHeight = [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin];
    // UIStackView requires zero height when retry/contact is hidden.
    minimumHeight.priority = UILayoutPriorityRequired - 1.0;
    minimumHeight.active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (BOOL)pp_checkoutInteractionLocked
{
    return self.isPreparingCheckout || self.isCheckoutInProgress || self.isAwaitingCheckoutCancellation;
}

- (NSString *)pp_checkoutRequiredActionTitle
{
    if (self.isAwaitingCheckoutCancellation) return kLang(@"checkout_payment_cancellation_retry");
    if (![self pp_checkoutItems].count) return kLang(@"checkout_user_cancel_back");
    if (self.awaitingFeeVerification) return kLang(@"payment_review_retry");
    if (self.addressesLoadFailed && !self.selectedAddress) return kLang(@"payment_review_retry");
    if (!self.selectedAddress) {
        return kLang(self.hasLoadedAddresses && self.Addresses.count == 0
            ? @"checkout_add_delivery_address" : @"checkout_choose_delivery_address");
    }
    if (![self pp_isAddressCheckoutValid:self.selectedAddress]) return kLang(@"checkout_complete_address");
    NSString *method = [self pp_selectedCheckoutPaymentMethodID];
    if (!method.length) return kLang(@"checkout_choose_payment");
    if ([self pp_checkoutMethodRequiresPhone:method] && ![self pp_validQIBPhoneForAddress:self.selectedAddress].length) {
        return kLang(@"payment_mobile_required_title");
    }
    return nil;
}

- (void)pp_updateCheckoutReview
{
    NSString *addressText = [self pp_bestAddressDisplayText:self.selectedAddress];
    [self.locView setAddressText:addressText.length ? addressText : kLang(@"PleaseSelectDeliveryLocation")];
    [self.locView configureCheckoutAddress:self.selectedAddress];
    NSString *message = self.checkoutReviewMessage;
    BOOL hasItems = [self pp_checkoutItems].count > 0;
    if (!hasItems && !self.isCheckoutInProgress && !self.isAwaitingCheckoutCancellation) {
        message = kLang(@"checkout_cart_empty");
    }
    if (!message.length && self.addressesLoadFailed) message = kLang(@"checkout_address_refresh_failed");
    if (!message.length && self.isLoadingAddresses && !self.selectedAddress) message = kLang(@"checkout_loading_addresses");
    if (!message.length && self.selectedAddressID.length && !self.selectedAddress && self.hasLoadedAddresses) {
        message = kLang(@"checkout_address_changed_review");
    }
    self.checkoutNoticeLabel.text = message ?: @"";
    self.checkoutNoticeLabel.hidden = message.length == 0;
    self.retryAddressButton.hidden = !self.addressesLoadFailed || self.isLoadingAddresses;
    self.addressStatusStack.hidden = self.checkoutNoticeLabel.hidden && self.retryAddressButton.hidden;
    NSString *method = [self pp_selectedCheckoutPaymentMethodID];
    self.paymentContactButton.hidden = !method.length || ![self pp_checkoutMethodRequiresPhone:method];
    NSString *phone = [self pp_validQIBPhoneForAddress:self.selectedAddress];
    NSString *contact = phone.length
        ? [NSString stringWithFormat:kLang(@"checkout_payment_contact_format"),
           [NSString stringWithFormat:@"\u2066%@\u2069", phone]]
        : kLang(@"checkout_payment_contact_missing");
    [self pp_configurePaymentContactWithPhone:phone];
    self.paymentContactButton.accessibilityLabel = contact;
    self.paymentContactButton.accessibilityHint = kLang(@"checkout_payment_contact_hint");
    BOOL locked = [self pp_checkoutInteractionLocked];
    self.paymentCollection.userInteractionEnabled = !locked;
    self.paymentContactButton.enabled = !locked;
    self.reviewButton.enabled = hasItems && !locked;
    self.retryAddressButton.enabled = !locked;
    [self pp_refreshCheckoutCallToAction];

    NSString *layoutSignature = [NSString stringWithFormat:@"%@|%@|%d|%d|%d|%d|%d",
                                 addressText ?: @"",
                                 message ?: @"",
                                 (int)self.checkoutNoticeLabel.hidden,
                                 (int)self.retryAddressButton.hidden,
                                 (int)self.addressStatusStack.hidden,
                                 (int)self.paymentContactButton.hidden,
                                 (int)phone.length];
    if (![self.lastCollectionLayoutSignature isEqualToString:layoutSignature]) {
        self.lastCollectionLayoutSignature = layoutSignature;
        if (self.paymentCollection.superview != nil && CGRectGetWidth(self.paymentCollection.bounds) > 0.0) {
            [self.paymentCollection.collectionViewLayout invalidateLayout];
        }
    }
}

- (void)pp_configurePaymentContactWithPhone:(NSString *)phone
{
    UIButtonConfiguration *row = [UIButtonConfiguration plainButtonConfiguration];
    row.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceXS, PPSpaceSM, PPSpaceXS, PPSpaceXXL);
    row.image = [UIImage systemImageNamed:phone.length ? @"phone" : @"plus.circle"];
    row.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightRegular];
    row.imagePadding = PPSpaceMD;
    row.baseForegroundColor = AppPrimaryTextClr;
    row.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
    row.titleLineBreakMode = NSLineBreakByWordWrapping;
    row.subtitleLineBreakMode = NSLineBreakByWordWrapping;
    UIFont *label = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
        scaledFontForFont:[GM MidFontWithSize:PPFontSubheadline]];
    UIFont *value = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
        scaledFontForFont:[GM boldFontWithSize:PPFontBody]];
    NSString *title = kLang(phone.length ? @"checkout_user_phone" : @"checkout_payment_contact_missing");
    row.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: value,
        NSForegroundColorAttributeName: AppPrimaryTextClr
    }];
    if (phone.length) {
        row.attributedSubtitle = [[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"\u2066%@\u2069", phone]
            attributes:@{NSFontAttributeName: label, NSForegroundColorAttributeName: AppSecondaryTextClr}];
    }
    self.paymentContactButton.configuration = row;
}

- (void)pp_retryAddresses
{
    if ([self pp_checkoutInteractionLocked]) return;
    self.checkoutReviewMessage = nil;
    [self pp_refreshLatestAddressesForCheckout:nil];
}

- (void)pp_editPaymentContact
{
    if ([self pp_checkoutInteractionLocked] || self.phoneEditorPresented) return;
    [self pp_showQIBMobileNumberSheetForAddress:self.selectedAddress];
}

- (void)pp_setPreparingCheckout:(BOOL)preparing
{
    self.isPreparingCheckout = preparing;
    [self.summaryView setCheckoutLoading:preparing || self.isCheckoutInProgress];
    [self pp_updateCheckoutReview];
}

- (void)pp_showCheckoutReviewMessage:(NSString *)message
{
    self.checkoutReviewMessage = message;
    [self pp_updateCheckoutReview];
    [self.paymentCollection setContentOffset:CGPointZero animated:!UIAccessibilityIsReduceMotionEnabled()];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
}

- (NSArray<NSDictionary *> *)pp_checkoutReviewItemsSnapshot
{
    NSMutableArray *snapshot = [NSMutableArray array];
    for (CartItem *item in [self pp_checkoutItems]) {
        [snapshot addObject:@{@"item":item.itemID ?: @"", @"sellable":item.sellableUnitId ?: @"",
            @"variant":item.variantId ?: @"", @"options":item.selectedOptions.copy ?: @{},
            @"quantity":@(item.quantity), @"price":@(item.price)}];
    }
    return snapshot.copy;
}

- (void)pp_applyPaymentHeroNavBar
{
    UIView *bar = [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto button:nil title:@"" showBack:NO];
    if (!bar) return;
    bar.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    if (!self.heroBackButton) {
        self.heroBackButton = [PPAuthScaffoldView navigationBackButton];
        self.heroBackButton.accessibilityLabel = kLang(@"Back");
        [self.heroBackButton addTarget:self action:@selector(onBack) forControlEvents:UIControlEventTouchUpInside];
        self.heroBackButton.accessibilityIdentifier = @"paymentSelection.back";
    }
    self.navTitleSubtitleStack.hidden = NO;
    if (self.heroBackButton.superview != bar || self.navTitleSubtitleStack.superview != bar) {
        [self.heroBackButton removeFromSuperview];
        [self.navTitleSubtitleStack removeFromSuperview];
        [bar addSubview:self.heroBackButton];
        [bar addSubview:self.navTitleSubtitleStack];
        [NSLayoutConstraint activateConstraints:@[
            [self.heroBackButton.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
            [self.heroBackButton.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
            [self.navTitleSubtitleStack.leadingAnchor constraintEqualToAnchor:self.heroBackButton.trailingAnchor constant:PPSpaceMD],
            [self.navTitleSubtitleStack.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-PPSpaceSM],
            [self.navTitleSubtitleStack.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor]
        ]];
    }
}

- (CGFloat)pp_paymentSectionHeightForKind:(NSString *)kind width:(CGFloat)width
{
    if ([kind isEqualToString:UICollectionElementKindSectionFooter] && self.paymentContactButton.hidden) return 0;
    CGFloat resolvedWidth = width;
    if (resolvedWidth <= 2.0 * PPScreenMargin) {
        CGFloat viewWidth = self.isViewLoaded ? CGRectGetWidth(self.view.bounds) : 0.0;
        resolvedWidth = viewWidth > 2.0 * PPScreenMargin ? viewWidth : CGRectGetWidth(UIScreen.mainScreen.bounds);
    }
    UIStackView *stack = [kind isEqualToString:UICollectionElementKindSectionHeader] ? self.paymentPreludeView : self.deliveryDetailsView;
    CGFloat contentWidth = MAX(1.0, resolvedWidth - 2.0 * PPPaymentColumnInset(resolvedWidth));
    CGSize size = [stack systemLayoutSizeFittingSize:CGSizeMake(contentWidth, UILayoutFittingCompressedSize.height)
                                      withHorizontalFittingPriority:UILayoutPriorityRequired
                                            verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    return ceil(size.height) + PPSpaceBase + PPSpaceSM;
}

- (void)pp_configurePaymentSection:(UICollectionReusableView *)section ofKind:(NSString *)kind
{
    UIStackView *stack = [kind isEqualToString:UICollectionElementKindSectionHeader] ? self.paymentPreludeView : self.deliveryDetailsView;
    if (stack.superview == section) return;
    [stack removeFromSuperview];
    [section addSubview:stack];
    NSLayoutConstraint *preferredWidth = [stack.widthAnchor constraintEqualToAnchor:section.widthAnchor constant:-2.0 * PPScreenMargin];
    // Fill the same column used at measurement time. Only the wide-screen cap
    // should win over this width, even when all the receipt labels are short.
    preferredWidth.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:section.topAnchor constant:PPSpaceBase],
        [stack.centerXAnchor constraintEqualToAnchor:section.centerXAnchor],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:PPPaymentColumnMaxWidth],
        preferredWidth
    ]];
}

- (void)pp_updateMethodStatus
{
    BOOL empty = [self pp_displayedInstruments].count == 0;
    self.methodStatusLine.hidden = !self.isLoadingPaymentInstruments && !self.paymentInstrumentsLoadFailed && !empty;
    self.methodStatusLabel.text = self.isLoadingPaymentInstruments
        ? kLang(@"payment_review_loading")
        : kLang(empty ? @"payment_review_unavailable" : @"payment_load_methods_failed");
    self.retryMethodsButton.hidden = self.isLoadingPaymentInstruments || (!self.paymentInstrumentsLoadFailed && !empty);
    self.methodStatusStack.hidden = self.methodStatusLine.hidden && self.retryMethodsButton.hidden;
    self.methodLoadingIndicator.hidden = !self.isLoadingPaymentInstruments;
    if (self.isLoadingPaymentInstruments) [self.methodLoadingIndicator startAnimating];
    else [self.methodLoadingIndicator stopAnimating];
    [self pp_refreshMethodList];
    [self.paymentCollection.collectionViewLayout invalidateLayout];
}

- (void)pp_updatePaymentLayoutMetrics
{
    CGFloat width = CGRectGetWidth(self.paymentCollection.bounds);
    if (width <= 0 || fabs(width - self.paymentContentWidth) < 0.5) return;
    self.paymentContentWidth = width;
    UICollectionViewFlowLayout *layout = (UICollectionViewFlowLayout *)self.paymentCollection.collectionViewLayout;
    CGFloat margin = PPPaymentColumnInset(width);
    layout.sectionInset = UIEdgeInsetsMake(PPSpaceXS, margin, 0, margin);
    [layout invalidateLayout];
}

- (BOOL)pp_prefersCondensedCheckoutSummary
{
    BOOL usesCompactHeight = CGRectGetHeight(self.view.bounds) > 0.0 &&
        CGRectGetHeight(self.view.bounds) < 760.0;
    return usesCompactHeight || PPPaymentUsesExpandedTextMetrics(self.traitCollection);
}

- (void)pp_applyAdaptiveSummaryPresentation
{
    if (!self.summaryView) return;
    BOOL usesCondensedSummary = [self pp_prefersCondensedCheckoutSummary];
    BOOL showsPreview = !usesCondensedSummary && [self pp_checkoutItems].count > 3;
    [UIView performWithoutAnimation:^{
        self.summaryView.showDetails = !usesCondensedSummary && !showsPreview;
        self.summaryView.showsItemsPreview = showsPreview;
        [self.summaryView invalidateIntrinsicContentSize];
        [self.summaryView setNeedsLayout];
    }];
}

- (void)pp_updateSummaryPresentationHeightIfNeeded
{
    if (!self.summaryView) return;
    [self.summaryView invalidateIntrinsicContentSize];
    [self.summaryView setNeedsLayout];
    [self.view setNeedsLayout];
}

- (void)pp_applyPaymentHeroTheme
{
    self.view.backgroundColor = AppBackgroundClr;
    self.heroTitleLabel.textColor = AppPrimaryTextClr;
    self.heroSubtitleLabel.textColor = AppSecondaryTextClr;
    for (UIImageView *photo in self.orderPictures.arrangedSubviews) photo.layer.borderColor = AppBackgroundClr.CGColor;
}

- (NSString *)pp_trimmedAddressString:(id)value
{
    if (![value isKindOfClass:NSString.class]) return @"";
    return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)pp_effectiveAddressID:(PPAddressModel *)address
{
    if (!address) return @"";
    NSString *documentID = [self pp_trimmedAddressString:address.documentID];
    if (documentID.length > 0) return documentID;
    return [self pp_trimmedAddressString:address.addressID];
}

- (NSString *)pp_bestAddressDisplayText:(PPAddressModel *)address
{
    if (!address) return @"";
    // displayName already includes both street lines, locality, postcode and the default marker.
    NSString *destination = [self pp_trimmedAddressString:address.displayName];
    if (!destination.length) destination = [self pp_trimmedAddressString:address.locatioName];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (id raw in @[address.fullName ?: @"", destination]) {
        NSString *part = [self pp_trimmedAddressString:raw];
        if (part.length > 0 && ![parts containsObject:part]) [parts addObject:part];
    }
    return [parts componentsJoinedByString:@"\n"];
}

- (void)pp_setupInitialAddressState
{
    NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";
    if ([self.addressesUserID isEqualToString:uid] && self.addressesListener) return;
    [self.addressesListener remove];
    self.addressesListener = nil;
    self.addressesUserID = uid;
    NSUInteger generation = ++self.addressSessionGeneration;
    self.addressRefreshGeneration += 1;
    self.Addresses = @[];
    self.selectedAddress = nil;
    self.selectedAddressID = nil;
    self.hasLoadedAddresses = NO;
    self.addressesLoadFailed = NO;
    self.isLoadingAddresses = uid.length > 0;
    [self pp_updateCheckoutReview];
    if (uid.length == 0) return;

    __weak typeof(self) weakSelf = self;
    self.addressesListener = [PPADDRESS listenToAddressesWithBlock:^(NSArray<PPAddressModel *> *addresses, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || generation != self.addressSessionGeneration ||
                ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) return;
            self.isLoadingAddresses = NO;
            self.addressesLoadFailed = error != nil;
            if (!error) [self pp_applyAddresses:addresses ?: @[]];
            else [self pp_updateCheckoutReview];
        });
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || generation != self.addressSessionGeneration || self.hasLoadedAddresses ||
            ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) return;
        self.isLoadingAddresses = NO;
        self.addressesLoadFailed = YES;
        [self pp_updateCheckoutReview];
    });
}

- (void)pp_applyAddresses:(NSArray<PPAddressModel *> *)addresses
{
    NSAssert(NSThread.isMainThread, @"Checkout review updates belong on the main thread");
    self.Addresses = addresses ?: @[];
    self.hasLoadedAddresses = YES;
    self.selectedAddress = [self pp_preferredAddressFrom:self.Addresses];
    if (self.selectedAddress) self.selectedAddressID = [self pp_effectiveAddressID:self.selectedAddress];
    // A deleted choice remains unresolved. Never substitute another delivery address silently.
    [self pp_updateCheckoutReview];
}

- (PPAddressModel *)pp_preferredAddressFrom:(NSArray<PPAddressModel *> *)addresses
{
    NSString *selectedID = self.selectedAddressID ?: [self pp_effectiveAddressID:self.selectedAddress];
    if (selectedID.length > 0) {
        for (PPAddressModel *address in addresses) {
            if ([[self pp_effectiveAddressID:address] isEqualToString:selectedID]) return address;
        }
        return nil;
    }
    for (PPAddressModel *address in addresses) {
        if (address.isDefault && [self pp_isAddressCheckoutValid:address]) return address;
    }
    for (PPAddressModel *address in addresses) {
        if ([self pp_isAddressCheckoutValid:address]) return address;
    }
    return addresses.firstObject;
}

- (void)pp_presentAddressPickerOrPrompt
{
    if ([self pp_checkoutInteractionLocked]) return;
    if (self.Addresses.count > 0) {
        __weak typeof(self) weakSelf = self;
        PPSelectAddressVC *vc = [[PPSelectAddressVC alloc] initWithOptions:self.Addresses
            title:kLang(@"select_delivery_location_title") row:nil
            presentationStyle:PPSelectOptionPresentationSheet completion:^(id selectedObject) {
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || ![selectedObject isKindOfClass:PPAddressModel.class] ||
                    ![[FIRAuth auth].currentUser.uid isEqualToString:self.addressesUserID]) return;
                self.selectedAddress = selectedObject;
                self.selectedAddressID = [self pp_effectiveAddressID:selectedObject];
                self.checkoutReviewMessage = nil;
                [self pp_updateCheckoutReview];
            }];
        vc.checkoutPresentation = YES;
        vc.selectedOption = self.selectedAddress;
        [PPFunc presentSheetFrom:self sheetVC:vc detentStyle:PPSheetDetentStyle80];
        return;
    }
    if (self.hasLoadedAddresses && !self.addressesLoadFailed) {
        [self pp_goToAddNewAddressScreen];
        return;
    }
    if (self.isLoadingAddresses) return;
    __weak typeof(self) weakSelf = self;
    [self pp_refreshLatestAddressesForCheckout:^(NSArray<PPAddressModel *> *addresses, NSError *error) {
        if (!error && weakSelf.navigationController.topViewController == weakSelf) {
            [weakSelf pp_presentAddressPickerOrPrompt];
        }
    }];
}

- (void)pp_goToAddNewAddressScreen {
    AddressFormVC *formVC = [[AddressFormVC alloc] initWithAddress:nil];
    formVC.checkoutPresentation = YES;
    formVC.delegate = self;
    [self.navigationController pushViewController:formVC animated:YES];
}

- (void)addressFormVC:(AddressFormVC *)controller didSaveAddress:(PPAddressModel *)address
{
    (void)controller;
    if (![address isKindOfClass:PPAddressModel.class]) {
        return;
    }

    self.selectedAddress = address;
    self.selectedAddressID = [self pp_effectiveAddressID:address];
    self.checkoutReviewMessage = nil;
    [self pp_updateCheckoutReview];
    NSString *selectedText = [self pp_bestAddressDisplayText:address];
    [self.locView setAddressText:selectedText.length > 0 ? selectedText : kLang(@"PleaseSelectDeliveryLocation")];
    [self.locView configureCheckoutAddress:self.selectedAddress];
    [self pp_refreshLatestAddressesForCheckout:nil];
}

- (void)addressFormVC:(AddressFormVC *)controller didDeleteAddress:(PPAddressModel *)address
{
    (void)controller;
    (void)address;
    [self pp_refreshLatestAddressesForCheckout:nil];
}

- (void)pp_handleAddressDidChangeNotification:(NSNotification *)notification
{
    NSString *uid = [notification.userInfo[@"uid"] isKindOfClass:NSString.class] ? notification.userInfo[@"uid"] : @"";
    NSString *currentUID = [PPADDRESS currentAuthenticatedUserID] ?: @"";
    if (uid.length > 0 &&
        currentUID.length > 0 &&
        ![uid isEqualToString:currentUID]) {
        return;
    }
    [self pp_refreshLatestAddressesForCheckout:nil];
}

- (void)pp_handleUserDidSyncNotification:(NSNotification *)notification
{
    (void)notification;
    [self pp_setupInitialAddressState];
    [self pp_updateCheckoutReview];
}

- (void)pp_handleUserDidSignOutNotification:(NSNotification *)notification
{
    (void)notification;
    self.checkoutPreflightGeneration += 1;
    self.confirmedQuote = nil;
    self.confirmedSelection = nil;
    self.awaitingFeeVerification = NO;
    self.pendingDecision = nil;
    [self.checkoutDecision dismissViewControllerAnimated:NO completion:nil];
    self.checkoutDecision = nil;
    [self pp_setPreparingCheckout:NO];
    if (self.dismissPhoneEditor) self.dismissPhoneEditor();
    [self pp_setupInitialAddressState];
    self.initialPaymentSelectionID = nil;
    self.paymentSelectionWasExplicit = NO;
    [self.instrumentManager resetForSignOut];
    self.paymentInstrumentLoadGeneration += 1;
    self.isLoadingPaymentInstruments = NO;
    self.paymentInstrumentsLoadFailed = NO;
    self.userInstruments = @[];
    [self pp_applyAddresses:@[]];
    [self.paymentCollection reloadData];
    [self pp_refreshCheckoutCallToAction];
    [self pp_updateMethodStatus];
}

- (void)pp_handlePricingConfigurationDidChangeNotification:(NSNotification *)notification
{
    (void)notification;
    [self pp_refreshCheckoutPricingPresentation];
}

- (void)pp_handleLanguageDidChangeNotification:(NSNotification *)notification
{
    (void)notification;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
        self.paymentCollection.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
        self.heroTitleLabel.text = kLang(@"checkout_user_payment");
        self.heroTitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
        self.heroBackButton.accessibilityLabel = kLang(@"Back");
        [[CartManager sharedManager] refreshCartStockAvailabilityIfNeededWithCompletion:nil];
        [self pp_hydrateExplicitCheckoutItemsIfNeeded];
        [self pp_applyPaymentHeroNavBar];
        [self pp_refreshCheckoutPricingPresentation];
    });
}

- (void)pp_hydrateExplicitCheckoutItemsIfNeeded
{
    if (self.explicitCheckoutItems.count == 0) return;
    BOOL activeIsRTL = Language.isRTL;
    FIRFirestore *db = [FIRFirestore firestore];
    __weak typeof(self) weakSelf = self;
    for (CartItem *item in self.explicitCheckoutItems) {
        if (item.itemID.length == 0 || [item.itemID containsString:@"/"]) continue;
        BOOL missingActive = activeIsRTL ? (item.nameAr.length == 0) : (item.nameEn.length == 0);
        if (!missingActive) continue;
        PetAccessory *cached = [[PetAccessoryManager sharedManager] cachedAccessoryForID:item.itemID];
        if (cached) {
            if (item.nameAr.length == 0 && cached.nameAr.length > 0) item.nameAr = cached.nameAr;
            if (item.nameEn.length == 0 && cached.nameEn.length > 0) item.nameEn = cached.nameEn;
            if (!(activeIsRTL ? (item.nameAr.length == 0) : (item.nameEn.length == 0))) {
                continue;
            }
        }
        NSString *targetID = item.itemID;
        [[[db collectionWithPath:@"petAccessories"] documentWithPath:targetID]
         getDocumentWithCompletion:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
            if (error || !snapshot.exists || !snapshot.data) return;
            PetAccessory *parsed = [[PetAccessory alloc] initWithDictionary:snapshot.data
                                                                 documentID:snapshot.documentID];
            [[PetAccessoryManager sharedManager] cacheAccessory:parsed];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                BOOL updated = NO;
                for (CartItem *candidate in self.explicitCheckoutItems) {
                    if (![candidate.itemID isEqualToString:targetID]) continue;
                    if (candidate.nameAr.length == 0 && parsed.nameAr.length > 0) {
                        candidate.nameAr = parsed.nameAr;
                        updated = YES;
                    }
                    if (candidate.nameEn.length == 0 && parsed.nameEn.length > 0) {
                        candidate.nameEn = parsed.nameEn;
                        updated = YES;
                    }
                }
                if (updated) {
                    [self pp_refreshCheckoutPricingPresentation];
                }
            });
        }];
    }
}

- (void)pp_refreshCheckoutPricingPresentation
{
    PPCartSummary *summary = [self pp_checkoutSummary];

    [self pp_updateOrderReceipt:summary items:[self pp_checkoutItems]];
    [self.summaryView updateTotalsWithItems:summary.subtotal shipping:summary.shippingFee showTitle:NO];
    [self.summaryView updatePreviewItems:[self pp_checkoutItems]];
    [self pp_applyAdaptiveSummaryPresentation];

    if (![self pp_checkoutInteractionLocked]) [self pp_applyDefaultSelectionIfNeeded];
    [self.paymentCollection reloadData];
    [self pp_updateMethodStatus];
    [self pp_updateCheckoutReview];
}

- (void)setupPaymentCollection {
    if (self.paymentCollection) return;

    UICollectionViewFlowLayout *layout = [PPPaymentWalletLayout new];
    layout.scrollDirection = UICollectionViewScrollDirectionVertical;
    layout.minimumInteritemSpacing = PPSpaceMD;
    layout.minimumLineSpacing = 0;
    layout.sectionInset = UIEdgeInsetsMake(
        PPSpaceSM,
        PPScreenMargin,
        PPSpaceXL,
        PPScreenMargin
    );
    layout.estimatedItemSize = CGSizeZero;
    self.paymentCollection = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.paymentCollection.translatesAutoresizingMaskIntoConstraints = NO;
    self.paymentCollection.delegate = self;
    self.paymentCollection.dataSource = self;
    self.paymentCollection.backgroundColor = UIColor.clearColor;
    self.paymentCollection.accessibilityIdentifier = @"paymentSelection.methods";
    self.paymentCollection.alwaysBounceVertical = YES;
    self.paymentCollection.showsVerticalScrollIndicator = YES;
    self.paymentCollection.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.paymentCollection.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.paymentCollection.contentInset = UIEdgeInsetsMake(0.0, 0.0, PPSpaceSM + 24.0, 0.0);
    self.paymentCollection.scrollIndicatorInsets = UIEdgeInsetsMake(0.0, 0.0, 24.0, 0.0);
    [self.paymentCollection registerClass:[PPPaymentMethodCell class] forCellWithReuseIdentifier:@"PaymentMethodCell"];
    [self.paymentCollection registerClass:[PPPaymentSectionHeaderView class]
               forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                      withReuseIdentifier:@"PPPaymentSectionHeaderView"];
    [self.paymentCollection registerClass:[UICollectionReusableView class]
               forSupplementaryViewOfKind:UICollectionElementKindSectionFooter
                      withReuseIdentifier:@"FooterView"];
    
    
    
    [self.view addSubview:self.paymentCollection];

    NSLayoutConstraint *minimumMethodViewport =
        [self.paymentCollection.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin * 2.0];
    minimumMethodViewport.priority = UILayoutPriorityRequired - 1.0;
    
    [NSLayoutConstraint activateConstraints:@[
        [self.paymentCollection.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.paymentCollection.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.paymentCollection.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.paymentCollection.bottomAnchor constraintEqualToAnchor:self.summaryView.topAnchor constant:0.0],
        minimumMethodViewport
    ]];
    
    [self pp_updatePaymentLayoutMetrics];
}
#pragma mark - Setup Payment Collection

- (void)fetchUserPaymentInstruments
{
    NSUInteger generation = ++self.paymentInstrumentLoadGeneration;
    NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";
    if (uid.length == 0) {
        self.userInstruments = @[];
        self.isLoadingPaymentInstruments = NO;
        self.paymentInstrumentsLoadFailed = NO;
        [self.paymentCollection reloadData];
        [self pp_refreshCheckoutCallToAction];
        [self pp_updateMethodStatus];
        return;
    }
    self.isLoadingPaymentInstruments = YES;
    self.paymentInstrumentsLoadFailed = NO;
    [self pp_updateMethodStatus];
    __weak typeof(self) weakSelf = self;
    [self.instrumentManager listenForInstrumentsForUser:uid
                                             completion:^(NSArray<UserPaymentInstrument *> * _Nullable instruments, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || self.paymentInstrumentLoadGeneration != generation ||
                ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) return;
            [PPHUD dismiss];
            self.isLoadingPaymentInstruments = NO;
            self.paymentInstrumentsLoadFailed = error != nil;
            if (!error) {
                self.userInstruments = instruments ?: @[];
                if (![self pp_checkoutInteractionLocked]) [self pp_applyDefaultSelectionIfNeeded];
                [self.paymentCollection reloadData];
                [self pp_updateCheckoutReview];
            }
            [self pp_updateMethodStatus];
        });
    }];
    // Bound the first-result loading state. Keep the listener/generation alive
    // so a late snapshot can recover, and never alter an in-flight checkout.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.paymentInstrumentLoadGeneration != generation ||
            !self.isLoadingPaymentInstruments ||
            ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) return;
        self.isLoadingPaymentInstruments = NO;
        self.paymentInstrumentsLoadFailed = YES;
        [self pp_updateMethodStatus];
    });
}

-(void)showPaymentSheetFull:(BOOL)showFull
{
    (void)showFull;
    PPPaymentFormViewController *paymentFormVC = [PPPaymentFormViewController new];
    paymentFormVC.mode = PPPaymentFormModeAdd;
    paymentFormVC.isEditingExisting = NO;
    self.paymentFormVC = paymentFormVC;
    [self.navigationController pushViewController:paymentFormVC animated:YES];
}

- (void)setupHint
{
    self.collectionHintLabel = [[UILabel alloc] init];
    self.collectionHintLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.collectionHintLabel.font = [GM MidFontWithSize:14];
    self.collectionHintLabel.textColor = UIColor.secondaryLabelColor;
    self.collectionHintLabel.textAlignment = NSTextAlignmentCenter;
    self.collectionHintLabel.numberOfLines = 2;
}
- (void)updateCollectionHintText {
    if (self.userInstruments.count == 0) {
        self.collectionHintLabel.text = nil;//kLang(@"PaymentHintAddNew");
    } else {
        self.collectionHintLabel.text = nil;//kLang(@"PaymentHintMoreOptions");
    }
}

- (BOOL)pp_isAddressCheckoutValid:(PPAddressModel *)address
{
    if (!address) return NO;
    NSString *effectiveID = [self pp_effectiveAddressID:address];
    if (effectiveID.length == 0) return NO;
    if (address.documentID.length == 0) {
        address.documentID = effectiveID;
    }
    if (address.addressID.length == 0) {
        address.addressID = effectiveID;
    }

    if (![address isSemanticallyValid]) return NO;

    NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";
    if (uid.length > 0 &&
        address.userID.length > 0 &&
        ![address.userID isEqualToString:uid]) {
        return NO;
    }
    return YES;
}

- (BOOL)pp_checkoutMethodRequiresPhone:(NSString *)paymentMethodID
{
    NSString *normalized = [[paymentMethodID ?: @"" lowercaseString] copy];
    return ![normalized isEqualToString:@"cash"];
}

- (BOOL)pp_isQIBMethodID:(NSString *)paymentMethodID
{
    NSString *normalized = [[paymentMethodID ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString copy];
    return [normalized isEqualToString:@"qib"] || [normalized isEqualToString:@"card"];
}

- (NSString *)pp_defaultDialCodeDigits
{
    CountryModel *country = [CountryModel safeUserCountryModel];
    NSString *dialCode = [country.countryCode isKindOfClass:NSString.class] ? country.countryCode : @"";
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    NSString *digits = [[dialCode componentsSeparatedByCharactersInSet:nonDigits] componentsJoinedByString:@""];
    return digits.length > 0 ? digits : @"974";
}

- (void)pp_phoneFieldEditingChanged:(UITextField *)textField {
    NSString *converted = [self pp_arabicToEnglishDigits:textField.text ?: @""];
    if (![converted isEqualToString:textField.text]) {
        textField.text = converted;
    }
}

- (NSString *)pp_arabicToEnglishDigits:(NSString *)string {
    if (string.length == 0) return string;
    unichar chars[string.length];
    [string getCharacters:chars range:NSMakeRange(0, string.length)];
    for (NSUInteger i = 0; i < string.length; i++) {
        unichar c = chars[i];
        if (c >= 0x0660 && c <= 0x0669) {
            chars[i] = '0' + (c - 0x0660);
        } else if (c >= 0x06F0 && c <= 0x06F9) {
            chars[i] = '0' + (c - 0x06F0);
        }
    }
    return [NSString stringWithCharacters:chars length:string.length];
}

- (NSString *)pp_normalizedValidPhoneFromString:(NSString *)rawPhone
{
    return [[PPPaymentManager shared] normalizedCheckoutPhoneFromString:rawPhone];
}

- (NSString *)pp_validQIBPhoneForAddress:(PPAddressModel *)address
{
    return [[PPPaymentManager shared] normalizedCheckoutPhoneForAddress:address];
}

- (UIButton *)pp_sheetCloseButton
{
    UIButton *close = [PPAuthScaffoldView navigationBackButton];
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.accessibilityLabel = kLang(@"checkout_user_close");
    return close;
}

- (UIButton *)pp_sheetAction:(NSString *)title primary:(BOOL)primary
{
    UIButtonConfiguration *config = primary ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration plainButtonConfiguration];
    config.title = title;
    config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIColor *actionColor = [UIColor colorNamed:@"AppPrimaryColor"] ?: AppPrimaryClr;
    UIColor *actionText = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark && [UIColor colorNamed:@"AppPrimaryColor"]
            ? UIColor.blackColor : UIColor.whiteColor;
    }];
    config.baseForegroundColor = primary ? actionText : actionColor;
    config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    config.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *incoming) {
        NSMutableDictionary *attributes = [incoming mutableCopy];
        attributes[NSFontAttributeName] = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:[GM boldFontWithSize:PPFontTitle3]];
        return attributes;
    };
    if (primary) {
        config.baseBackgroundColor = actionColor;
        config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
        config.background.cornerRadius = PPCornerMedium;
    }
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    button.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:(primary ? PPButtonHeightLG : PPTouchTargetMin)].active = YES;
    return button;
}

// Both the payment editor and checkout decisions share the same native sheet geometry.
// Height follows actual text content. Oversized translations and accessibility sizes scroll.
- (UIScrollView *)pp_installSheetContent:(UIStackView *)content inController:(UIViewController *)controller
{
    controller.modalPresentationStyle = UIModalPresentationPageSheet;
    controller.modalInPresentation = YES;
    controller.view.backgroundColor = AppBackgroundClr;
    controller.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    controller.view.accessibilityViewIsModal = YES;
    UIScrollView *scroll = [UIScrollView new];
    scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [controller.view addSubview:scroll];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = PPSpaceMD;
    content.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    [scroll addSubview:content];
    UILayoutGuide *safe = controller.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:controller.view.keyboardLayoutGuide.topAnchor],
        [content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:PPSpaceXL],
        [content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-PPSpaceBase],
        [content.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:PPScreenMargin],
        [content.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-PPScreenMargin],
        [content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-2 * PPScreenMargin]
    ]];
    UISheetPresentationController *sheet = controller.sheetPresentationController;
    sheet.preferredCornerRadius = PPCornerHero;
    sheet.detents = @[UISheetPresentationControllerDetent.largeDetent];
    if (@available(iOS 16.0, *)) {
        __weak UIStackView *weakContent = content;
        UISheetPresentationControllerDetent *fit =
            [UISheetPresentationControllerDetent customDetentWithIdentifier:@"checkout.content"
                resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
            UIStackView *stack = weakContent;
            CGFloat width = CGRectGetWidth(stack.superview.bounds);
            if (width < 1) width = MIN(540.0, CGRectGetWidth(UIScreen.mainScreen.bounds));
            CGSize target = CGSizeMake(MAX(1, width - 2 * PPScreenMargin), UILayoutFittingCompressedSize.height);
            CGSize size = [stack systemLayoutSizeFittingSize:target withHorizontalFittingPriority:UILayoutPriorityRequired
                                     verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
            return MIN(context.maximumDetentValue, MAX(250.0, ceil(size.height) + PPSpaceXL + PPSpaceBase));
        }];
        sheet.detents = @[fit, UISheetPresentationControllerDetent.largeDetent];
    }
    return scroll;
}

- (void)pp_showQIBMobileNumberSheetForAddress:(PPAddressModel *)address
{
    if (self.phoneEditorPresented || self.presentedViewController) return;
    self.phoneEditorPresented = YES;
    NSUInteger editorGeneration = ++self.phoneEditorGeneration;
    NSString *editorUserID = [FIRAuth auth].currentUser.uid ?: @"";
    __weak typeof(self) weakSelf = self;
    UIViewController *editor = [UIViewController new];
    __weak UIViewController *weakEditor = editor;
    UILabel *titleLabel = [self pp_reviewLabelWithText:kLang(@"checkout_user_contact") font:[GM boldFontWithSize:PPFontTitle2]
                                                style:UIFontTextStyleTitle2 color:AppPrimaryTextClr];
    titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel *subtitleLabel = [self pp_reviewLabelWithText:kLang(@"checkout_user_contact_hint") font:[GM MidFontWithSize:PPFontBody]
                                                   style:UIFontTextStyleBody color:AppSecondaryTextClr];
    UILabel *caption = [self pp_reviewLabelWithText:kLang(@"checkout_user_contact_number") font:[GM boldFontWithSize:PPFontCallout]
                                             style:UIFontTextStyleCallout color:AppPrimaryTextClr];
    caption.isAccessibilityElement = NO;
    UILabel *disclosure = [self pp_reviewLabelWithText:kLang(@"checkout_user_contact_notice") font:[GM MidFontWithSize:PPFontCallout]
                                                style:UIFontTextStyleCallout color:AppSecondaryTextClr];
    NSArray<CountryCodeModel *> *countries = [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]];
    NSString *existingMobile = [self pp_validQIBPhoneForAddress:address] ?: @"";
    NSString *existingDigits = [[existingMobile componentsSeparatedByCharactersInSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]] componentsJoinedByString:@""];
    __block CountryCodeModel *selectedCountry = countries.firstObject;
    NSInteger bestDialLength = 0;
    for (CountryCodeModel *country in countries ?: @[]) {
        NSString *dialDigits = [[country.phoneCode ?: @"" stringByReplacingOccurrencesOfString:@"+" withString:@""]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (dialDigits.length > bestDialLength && [existingDigits hasPrefix:dialDigits]) {
            selectedCountry = country;
            bestDialLength = dialDigits.length;
        }
    }
    if (!selectedCountry) {
        CountryCodeModel *fallback = [[CountryCodeModel alloc] init];
        fallback.phoneCode = @"+974";
        fallback.isoCountryCode = @"QA";
        fallback.country = @"Qatar";
        selectedCountry = fallback;
    }

    UIButton *countryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    countryButton.translatesAutoresizingMaskIntoConstraints = NO;
    countryButton.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM boldFontWithSize:16.0]];
    countryButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    countryButton.titleLabel.numberOfLines = 0;
    countryButton.accessibilityLabel = kLang(@"code_Palce");
    countryButton.tintColor = AppPrimaryClr;
    countryButton.backgroundColor = AppSurfColor;
    PPApplyContinuousCorners(countryButton, PPCornerMedium);
    [countryButton setImage:[UIImage systemImageNamed:@"chevron.down" withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:PPFontCaption2 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    countryButton.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    countryButton.titleLabel.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    countryButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    countryButton.titleLabel.adjustsFontSizeToFitWidth = YES;
    countryButton.titleLabel.minimumScaleFactor = 0.78;
    NSString *(^countryTitle)(CountryCodeModel *) = ^NSString *(CountryCodeModel *country) {
        NSString *phoneCode = country.phoneCode.length > 0 ? country.phoneCode : @"+974";
        return phoneCode;
    };
    [countryButton setTitle:countryTitle(selectedCountry) forState:UIControlStateNormal];
    countryButton.accessibilityValue = selectedCountry.phoneCode;

    UITextField *phoneField = [[UITextField alloc] init];
    phoneField.translatesAutoresizingMaskIntoConstraints = NO;
    phoneField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM boldFontWithSize:18.0]];
    phoneField.adjustsFontForContentSizeCategory = YES;
    phoneField.accessibilityLabel = kLang(@"checkout_user_contact_number");
    phoneField.placeholder = kLang(@"payment_mobile_placeholder");
    phoneField.keyboardType = UIKeyboardTypePhonePad;
    phoneField.textContentType = UITextContentTypeTelephoneNumber;
    phoneField.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    phoneField.textAlignment = NSTextAlignmentLeft;
    phoneField.backgroundColor = AppSurfColor;
    PPApplyContinuousCorners(phoneField, PPCornerMedium);
    phoneField.layer.borderWidth = 1.0;
    phoneField.layer.borderColor = [UIColor.separatorColor colorWithAlphaComponent:0.18].CGColor;
    phoneField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 16.0, 1.0)];
    phoneField.leftViewMode = UITextFieldViewModeAlways;
    phoneField.rightView = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 16.0, 1.0)];
    phoneField.rightViewMode = UITextFieldViewModeAlways;
    NSString *dialDigits = [[selectedCountry.phoneCode ?: @"" stringByReplacingOccurrencesOfString:@"+" withString:@""]
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *localDigits = existingDigits ?: @"";
    if (dialDigits.length > 0 && [localDigits hasPrefix:dialDigits]) {
        localDigits = [localDigits substringFromIndex:dialDigits.length];
    }
    phoneField.text = localDigits;

    [phoneField addTarget:self action:@selector(pp_phoneFieldEditingChanged:) forControlEvents:UIControlEventEditingChanged];

    UIStackView *phoneStack = [[UIStackView alloc] initWithArrangedSubviews:@[countryButton, phoneField]];
    phoneStack.translatesAutoresizingMaskIntoConstraints = NO;
    BOOL stackFields = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    phoneStack.axis = stackFields ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    phoneStack.alignment = UIStackViewAlignmentFill;
    phoneStack.distribution = UIStackViewDistributionFill;
    phoneStack.spacing = 10.0;
    phoneStack.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    [phoneField.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    [countryButton.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    if (!stackFields) {
        [countryButton.widthAnchor constraintGreaterThanOrEqualToConstant:84.0].active = YES;
        [countryButton.widthAnchor constraintLessThanOrEqualToAnchor:phoneStack.widthAnchor multiplier:0.42].active = YES;
    }

    __weak UIButton *weakCountryButton = countryButton;
    [countryButton addAction:[UIAction actionWithHandler:^(__kindof UIAction * _Nonnull action) {
        [phoneField resignFirstResponder];
        PPSelectOptionViewController *vc =
        [[PPSelectOptionViewController alloc] initWithOptions:[countries mutableCopy]
                                                        title:kLang(@"code_Palce")
                                                          row:nil
                                            presentationStyle:PPSelectOptionPresentationSheet
                                                    completion:^(id  _Nullable selectedObject) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (![selectedObject isKindOfClass:CountryCodeModel.class] ||
                    weakSelf.phoneEditorGeneration != editorGeneration) {
                    return;
                }
                selectedCountry = (CountryCodeModel *)selectedObject;
                [weakCountryButton setTitle:countryTitle(selectedCountry) forState:UIControlStateNormal];
                weakCountryButton.accessibilityValue = selectedCountry.phoneCode;
                [phoneField becomeFirstResponder];
            });
        }];
        vc.optionCellBackgroundColor = UIColor.secondarySystemBackgroundColor;
        [weakEditor presentViewController:vc animated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];

    UILabel *errorLabel = [[UILabel alloc] init];
    errorLabel.translatesAutoresizingMaskIntoConstraints = NO;
    errorLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[GM MidFontWithSize:12.5]];
    errorLabel.adjustsFontForContentSizeCategory = YES;
    errorLabel.textColor = UIColor.systemRedColor;
    errorLabel.text = @"";
    errorLabel.numberOfLines = 0;
    errorLabel.textAlignment = Language.alignmentForCurrentLanguage;
    errorLabel.hidden = YES;
    UIButton *cancelButton = [self pp_sheetCloseButton];
    UIButton *continueButton = [self pp_sheetAction:kLang(@"checkout_user_save") primary:YES];
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, cancelButton]];
    header.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = PPSpaceSM;
    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[header, subtitleLabel, caption, phoneStack, errorLabel, disclosure, continueButton]];
    [content setCustomSpacing:PPSpaceXS afterView:caption];
    [content setCustomSpacing:PPSpaceXL afterView:disclosure];
    UIScrollView *formScroll = [self pp_installSheetContent:content inController:editor];
    __weak UIScrollView *weakScroll = formScroll;
    void (^showContactError)(NSString *) = ^(NSString *message) {
        errorLabel.text = message;
        errorLabel.hidden = NO;
        if (@available(iOS 16.0, *)) [weakEditor.sheetPresentationController invalidateDetents];
        dispatch_async(dispatch_get_main_queue(), ^{
            CGRect rect = [errorLabel convertRect:errorLabel.bounds toView:weakScroll];
            [weakScroll scrollRectToVisible:rect animated:!UIAccessibilityIsReduceMotionEnabled()];
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
        });
    };
    __weak UIView *weakOverlay = editor.view;
    __block BOOL dismissed = NO;
    void (^dismissSheet)(void) = ^{
        if (dismissed) return;
        dismissed = YES;
        if (weakSelf.phoneEditorGeneration == editorGeneration) {
            [PPHUD dismiss];
            weakSelf.phoneEditorGeneration += 1;
            weakSelf.phoneEditorPresented = NO;
            weakSelf.dismissPhoneEditor = nil;
        }
        [weakOverlay endEditing:YES];
        [weakEditor.presentingViewController dismissViewControllerAnimated:YES completion:^{
            UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, weakSelf.paymentContactButton);
        }];
    };

    [cancelButton addAction:[UIAction actionWithHandler:^(__kindof UIAction * _Nonnull action) {
        dismissSheet();
    }] forControlEvents:UIControlEventTouchUpInside];

    self.dismissPhoneEditor = dismissSheet;
    __weak UIButton *weakContinueButton = continueButton;
    __weak UIButton *weakCancelButton = cancelButton;
    [continueButton addAction:[UIAction actionWithHandler:^(__kindof UIAction * _Nonnull action) {
        __strong typeof(weakSelf) self = weakSelf;
        UIButton *continueButton = weakContinueButton;
        UIButton *cancelButton = weakCancelButton;
        UIButton *countryButton = weakCountryButton;
        if (!self || self.phoneEditorGeneration != editorGeneration ||
            ![editorUserID isEqualToString:[FIRAuth auth].currentUser.uid]) {
            dismissSheet();
            return;
        }

        NSString *entered = [self pp_trimmedAddressString:phoneField.text];
        NSString *rawPhone = ([entered hasPrefix:@"+"] || [entered hasPrefix:@"00"])
            ? entered : [NSString stringWithFormat:@"%@%@", selectedCountry.phoneCode ?: @"", entered ?: @""];
        NSString *normalized = [self pp_normalizedValidPhoneFromString:rawPhone];
        if (normalized.length == 0) {
            showContactError(kLang(@"payment_mobile_invalid"));
            phoneField.layer.borderColor = UIColor.systemRedColor.CGColor;
            if (!UIAccessibilityIsReduceMotionEnabled()) {
                phoneField.transform = CGAffineTransformMakeTranslation(Language.isRTL ? 5.0 : -5.0, 0.0);
                [UIView animateWithDuration:0.28
                                      delay:0.0
                     usingSpringWithDamping:0.42
                      initialSpringVelocity:0.0
                                    options:UIViewAnimationOptionAllowUserInteraction
                                 animations:^{
                    phoneField.transform = CGAffineTransformIdentity;
                } completion:nil];
            }
            return;
        }

        errorLabel.hidden = YES;
        [phoneField resignFirstResponder];
        continueButton.enabled = NO;
        cancelButton.enabled = NO;
        countryButton.enabled = NO;
        phoneField.enabled = NO;
        continueButton.alpha = 0.72;
        [PPHUD showLoading:kLang(@"Save")];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (weakSelf.phoneEditorGeneration != editorGeneration || continueButton.enabled) return;
            [PPHUD dismiss];
            showContactError(kLang(@"checkout_contact_save_waiting"));
            cancelButton.enabled = YES;
        });
        [UsrMgr updateCurrentUserProfileWithValues:@{@"MobileNo": normalized}
                                        completion:^(NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || self.phoneEditorGeneration != editorGeneration) return;
                [PPHUD dismiss];
                if (![[FIRAuth auth].currentUser.uid isEqualToString:editorUserID]) { dismissSheet(); return; }
                cancelButton.enabled = YES;
                countryButton.enabled = YES;
                phoneField.enabled = YES;
                continueButton.enabled = YES;
                continueButton.alpha = 1.0;
                if (error) {
                    showContactError(kLang(@"checkout_user_contact_error"));
                    phoneField.layer.borderColor = UIColor.systemRedColor.CGColor;
                    return;
                }
                PPCurrentUser.MobileNo = normalized;
                dismissSheet();
                [self pp_updateCheckoutReview];
            });
        }];
    }] forControlEvents:UIControlEventTouchUpInside];

    [self presentViewController:editor animated:YES completion:^{
        if (weakSelf.phoneEditorGeneration != editorGeneration) return;
        if (UIAccessibilityIsVoiceOverRunning()) {
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, titleLabel);
        } else {
            [phoneField becomeFirstResponder];
        }
    }];
}

- (NSError *)pp_checkoutValidationErrorForAddress:(PPAddressModel *)address paymentMethodId:(NSString *)paymentMethodID
{
    if (paymentMethodID.length == 0) {
        return [NSError errorWithDomain:PPOrderCheckoutPreflightErrorDomain
                                   code:1000
                               userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_payment_method_unavailable")}];
    }

    if (![self pp_isAddressCheckoutValid:address]) {
        return [NSError errorWithDomain:PPOrderCheckoutPreflightErrorDomain
                                   code:1001
                               userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_invalid_address")}];
    }

    if ([self pp_checkoutMethodRequiresPhone:paymentMethodID]) {
        if ([self pp_isQIBMethodID:paymentMethodID]) {
            NSString *validPhone = [self pp_validQIBPhoneForAddress:address];
            if (validPhone.length == 0) {
                return [NSError errorWithDomain:PPOrderCheckoutPreflightErrorDomain
                                           code:PPOrderCheckoutPreflightCodeInvalidQIBPhone
                                       userInfo:@{NSLocalizedDescriptionKey: kLang(@"payment_qib_phone_invalid")}];
            }
        } else {
            NSString *phone = [self pp_trimmedAddressString:address.phoneNumber];
            if (phone.length == 0) {
                phone = [self pp_trimmedAddressString:PPCurrentUser.MobileNo];
            }
            if (phone.length == 0) {
                return [NSError errorWithDomain:PPOrderCheckoutPreflightErrorDomain
                                           code:1002
                                       userInfo:@{NSLocalizedDescriptionKey: kLang(@"payment_phone_required")}];
            }
        }
    }

    return nil;
}

- (BOOL)pp_hasAuthenticatedUser
{
    return [FIRAuth auth].currentUser.uid.length > 0;
}

- (void)pp_refreshLatestAddressesForCheckout:(void (^)(NSArray<PPAddressModel *> *, NSError *))completion
{
    NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";
    if (uid.length == 0) {
        if (completion) completion(@[], [NSError errorWithDomain:PPOrderCheckoutPreflightErrorDomain code:1003
            userInfo:@{NSLocalizedDescriptionKey:kLang(@"auth_register_required_title")}]);
        return;
    }
    NSUInteger generation = ++self.addressRefreshGeneration;
    self.isLoadingAddresses = YES;
    self.addressesLoadFailed = NO;
    [self pp_updateCheckoutReview];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || generation != self.addressRefreshGeneration || !self.isLoadingAddresses ||
            ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) return;
        self.addressRefreshGeneration += 1;
        self.isLoadingAddresses = NO;
        self.addressesLoadFailed = YES;
        [self pp_updateCheckoutReview];
    });
    [PPADDRESS getAllAddressesWithCompletion:^(NSArray<PPAddressModel *> *addresses, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) return;
            if (generation != self.addressRefreshGeneration) {
                if (completion) completion(@[], [NSError errorWithDomain:PPOrderCheckoutPreflightErrorDomain code:1004
                    userInfo:@{NSLocalizedDescriptionKey:kLang(@"checkout_details_changed_review")}]);
                return;
            }
            if (generation == self.addressRefreshGeneration) {
                self.isLoadingAddresses = NO;
                self.addressesLoadFailed = error != nil;
                if (!error) [self pp_applyAddresses:addresses ?: @[]];
                else [self pp_updateCheckoutReview];
            }
            if (completion) completion(addresses, error);
        });
    }];
}

- (NSString *)pp_trimmedCheckoutMessage:(NSString *)message
{
    if (![message isKindOfClass:NSString.class]) return @"";
    return [message stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (BOOL)pp_checkoutMessage:(NSString *)message containsAnyToken:(NSArray<NSString *> *)tokens
{
    NSString *lowercase = [self pp_trimmedCheckoutMessage:message].lowercaseString;
    if (lowercase.length == 0) return NO;
    for (NSString *token in tokens ?: @[]) {
        if (![token isKindOfClass:NSString.class] || token.length == 0) continue;
        if ([lowercase containsString:token.lowercaseString]) {
            return YES;
        }
    }
    return NO;
}

- (BOOL)pp_checkoutMessageContainsTechnicalIdentifier:(NSString *)message
{
    NSString *trimmed = [self pp_trimmedCheckoutMessage:message];
    if (trimmed.length == 0) return NO;

    static NSRegularExpression *uuidExpression;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        uuidExpression = [NSRegularExpression regularExpressionWithPattern:@"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}"
                                                                    options:0
                                                                      error:nil];
    });
    NSRange fullRange = NSMakeRange(0, trimmed.length);
    if ([uuidExpression firstMatchInString:trimmed options:0 range:fullRange]) {
        return YES;
    }

    return [self pp_checkoutMessage:trimmed containsAnyToken:@[
        @"catalog_",
        @"firebase",
        @"firebasefunctions",
        @"functions",
        @"exception",
        @"internal error",
        @"print and inspect",
        @"app check",
        @"appcheck",
        @"app attest",
        @"appattest",
        @"devicecheck",
        @"unauthenticated",
        @"auth token",
        @"id token",
        @"qibsessionid",
        @"paymentattemptid",
        @"backend response",
        @"payload",
        @"domain=",
        @"code="
    ]];
}

- (NSString *)pp_userFacingCheckoutFailureMessageForError:(NSError *)error retryable:(BOOL)retryable
{
    NSString *rawReason = [self pp_trimmedCheckoutMessage:error.localizedDescription];
    if (rawReason.length == 0) {
        return retryable ? kLang(@"payment_retryable_failure_message") : kLang(@"checkout_generic_error");
    }

    NSString *domainCode = [self pp_trimmedCheckoutMessage:error.userInfo[@"domainCode"]].uppercaseString;
    if ([domainCode hasPrefix:@"BRANCH_STOCK_"] ||
        [domainCode isEqualToString:@"CONSUMER_BRANCH_CONTEXT_REQUIRED"] ||
        [domainCode isEqualToString:@"PARTNER_SUBSCRIPTION_UNAVAILABLE"] ||
        [rawReason isEqualToString:kLang(@"checkout_items_unavailable_review_cart")] ||
        [rawReason.lowercaseString hasPrefix:@"catalog_"]) {
        return kLang(@"checkout_items_unavailable_review_cart");
    }
    if ([domainCode isEqualToString:@"CONSUMER_STOCK_SYNC_IN_PROGRESS"] ||
        [domainCode isEqualToString:@"CONSUMER_BRANCH_CHANGED"] ||
        [domainCode isEqualToString:@"CONSUMER_BRANCH_UNAVAILABLE"] ||
        [rawReason isEqualToString:kLang(@"checkout_store_stock_refresh_required")]) {
        return kLang(@"checkout_store_stock_refresh_required");
    }

    if ([error.domain isEqualToString:@"Checkout"] && error.code == 1001) {
        return kLang(@"checkout_cart_empty_message");
    }

    if ([error.domain isEqualToString:@"Checkout"] && error.code == 1005) {
        return kLang(@"checkout_invalid_address");
    }

    if ([error.domain isEqualToString:@"Checkout"] && error.code == 1003 &&
        [self pp_checkoutMessageContainsTechnicalIdentifier:rawReason]) {
        return kLang(@"checkout_items_unavailable_review_cart");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"must be a positive number", @"invalid price"]]) {
        return kLang(@"checkout_item_price_invalid");
    }

    BOOL mentionsItem = [self pp_checkoutMessage:rawReason containsAnyToken:@[@"item ", @"cart item", @"product"]];
    BOOL unavailable = [self pp_checkoutMessage:rawReason containsAnyToken:@[@"unavailable", @"not available", @"no longer available", @"out of stock"]];
    if (mentionsItem && unavailable) {
        return kLang(@"checkout_item_unavailable_review_cart");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"inventory", @"stock"]]) {
        return kLang(@"checkout_items_unavailable_review_cart");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"cart is empty", @"empty cart"]]) {
        return kLang(@"checkout_cart_empty_message");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"address"]]) {
        return kLang(@"checkout_invalid_address");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"phone"]]) {
        return kLang(@"payment_phone_required");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"payment request already", @"already in progress"]]) {
        return kLang(@"payment_request_in_progress");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"payment method"]]) {
        return kLang(@"checkout_payment_method_unavailable");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"offline", @"internet", @"network"]]) {
        return kLang(@"offline_action_message");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"permission denied", @"not allowed"]]) {
        return kLang(@"payment_backend_permission_denied");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"app check", @"appcheck", @"app attest", @"appattest", @"devicecheck"]]) {
        return kLang(@"pp_app_check_unavailable");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"unauthenticated", @"auth token", @"id token", @"refresh your session"]]) {
        return kLang(@"pp_auth_session_refresh_failed");
    }

    if ([self pp_checkoutMessage:rawReason containsAnyToken:@[@"internal error", @"print and inspect"]]) {
        return kLang(@"payment_backend_unreachable");
    }

    if ([self pp_checkoutMessageContainsTechnicalIdentifier:rawReason]) {
        return retryable ? kLang(@"payment_retryable_failure_message") : kLang(@"checkout_generic_error");
    }

    if (retryable && [self pp_checkoutMessage:rawReason containsAnyToken:@[@"payment failed", @"gateway", @"sdk"]]) {
        return kLang(@"payment_retryable_failure_message");
    }

    return rawReason;
}

- (NSString *)pp_userFacingCheckoutPendingMessageForError:(NSError *)error
{
    NSString *rawReason = [self pp_trimmedCheckoutMessage:error.localizedDescription];
    if (rawReason.length == 0 || [self pp_checkoutMessageContainsTechnicalIdentifier:rawReason]) {
        return kLang(@"checkout_payment_verification_pending");
    }
    return rawReason;
}

- (BOOL)pp_isDeliveryPriceChangeError:(NSError *)error
{
    if (!error) return NO;
    NSString *rawReason = [self pp_trimmedCheckoutMessage:error.localizedDescription];
    if ([rawReason isEqualToString:kLang(@"checkout_delivery_fee_changed")]) {
        return YES;
    }
    NSDictionary *userInfo = error.userInfo;
    if ([userInfo[@"domainCode"] isEqualToString:@"PRICE_CHANGED"]) return YES;
    NSDictionary *details = [userInfo[@"details"] isKindOfClass:NSDictionary.class] ? userInfo[@"details"] : nil;
    if ([details[@"domainCode"] isEqualToString:@"PRICE_CHANGED"]) return YES;
    return [self pp_checkoutMessage:rawReason containsAnyToken:@[
        @"delivery fee has changed",
        @"price_changed",
        @"pricing version has changed",
        @"quote was generated"
    ]];
}

- (BOOL)pp_checkoutFailureNeedsCartReviewForError:(NSError *)error userMessage:(NSString *)message
{
    if ([self pp_isDeliveryPriceChangeError:error]) {
        return NO;
    }
    NSString *rawReason = [self pp_trimmedCheckoutMessage:error.localizedDescription];
    NSString *safeMessage = [self pp_trimmedCheckoutMessage:message];
    if ([error.domain isEqualToString:@"Checkout"] && (error.code == 1001 || error.code == 1003)) {
        return YES;
    }
    if ([safeMessage isEqualToString:kLang(@"checkout_store_stock_refresh_required")] ||
        [safeMessage isEqualToString:kLang(@"checkout_item_unavailable_review_cart")] ||
        [safeMessage isEqualToString:kLang(@"checkout_items_unavailable_review_cart")] ||
        [safeMessage isEqualToString:kLang(@"checkout_item_price_invalid")] ||
        [safeMessage isEqualToString:kLang(@"checkout_cart_empty_message")]) {
        return YES;
    }
    return [self pp_checkoutMessage:rawReason containsAnyToken:@[
        @"item ",
        @"cart item",
        @"inventory",
        @"stock",
        @"invalid price",
        @"positive number"
    ]];
}


- (void)finishPayments
{
    if (![self pp_hasAuthenticatedUser]) {
        [PPAlertHelper showWarningIn:self title:kLang(@"auth_register_required_title")
                            subtitle:kLang(@"auth_register_required_subtitle")];
        return;
    }
    if (self.isCheckoutInProgress || self.isPreparingCheckout) return;
    if (self.isAwaitingCheckoutCancellation) {
        [self pp_presentCheckoutCancellationPendingPromptForOrder:self.pendingCheckoutCancellationOrder];
        return;
    }
    dispatch_block_t decision = self.pendingDecision;
    if (decision) { decision(); return; }
    if (![self pp_checkoutItems].count) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    if (self.awaitingFeeVerification) {
        [self pp_refreshChangedDeliveryFee];
        return;
    }
    if (!self.selectedAddress) {
        [self pp_presentAddressPickerOrPrompt];
        return;
    }
    if (![self pp_isAddressCheckoutValid:self.selectedAddress]) {
        AddressFormVC *editor = [[AddressFormVC alloc] initWithAddress:self.selectedAddress];
        editor.checkoutPresentation = YES;
        editor.delegate = self;
        [self.navigationController pushViewController:editor animated:YES];
        return;
    }
    NSString *methodID = [self pp_selectedCheckoutPaymentMethodID];
    if (!methodID.length) {
        if ([self pp_displayedInstruments].count) {
            [self pp_showMethodList];
            return;
        }
        [self pp_showCheckoutReviewMessage:kLang(@"checkout_choose_payment")];
        [self fetchUserPaymentInstruments];
        return;
    }
    if ([self pp_checkoutMethodRequiresPhone:methodID] && ![self pp_validQIBPhoneForAddress:self.selectedAddress].length) {
        [self pp_editPaymentContact];
        return;
    }
    if (!self.explicitCheckoutItems && CartManager.sharedManager.hasPendingSyncOperations) {
        [self pp_showCheckoutReviewMessage:kLang(@"checkout_wait_for_cart")];
        return;
    }

    // Freeze the customer's actual confirmation before the first asynchronous operation.
    NSString *uid = [FIRAuth auth].currentUser.uid;
    NSString *addressID = [self pp_effectiveAddressID:self.selectedAddress];
    NSString *instrumentID = [self pp_resolvedSelectedInstrument].instrumentID;
    NSString *phoneSnapshot = [self pp_validQIBPhoneForAddress:self.selectedAddress] ?: @"";
    NSDictionary *addressSnapshot = [self.selectedAddress toDictionary].copy;
    NSArray *itemsSnapshot = [self pp_checkoutReviewItemsSnapshot];
    double total = [self pp_checkoutSummary].finalTotal;
    NSUInteger generation = ++self.checkoutPreflightGeneration;
    self.checkoutReviewMessage = nil;
    [self pp_setPreparingCheckout:YES];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || generation != self.checkoutPreflightGeneration || !self.isPreparingCheckout) return;
        self.checkoutPreflightGeneration += 1;
        self.isLoadingAddresses = NO;
        self.addressesLoadFailed = YES;
        [self pp_setPreparingCheckout:NO];
        [self pp_showCheckoutReviewMessage:kLang(@"checkout_address_refresh_failed")];
    });
    [self pp_refreshLatestAddressesForCheckout:^(NSArray<PPAddressModel *> *addresses, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || generation != self.checkoutPreflightGeneration || !self.isPreparingCheckout ||
            ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) return;
        if (!self.view.window || self.navigationController.topViewController != self) {
            [self pp_setPreparingCheckout:NO];
            return;
        }
        [self pp_setPreparingCheckout:NO];
        if (error) {
            [self pp_showCheckoutReviewMessage:([error.domain isEqualToString:PPOrderCheckoutPreflightErrorDomain] && error.code == 1004)
                ? kLang(@"checkout_details_changed_review") : kLang(@"checkout_address_refresh_failed")];
            return;
        }
        PPAddressModel *confirmedAddress = nil;
        for (PPAddressModel *candidate in addresses) {
            if ([[self pp_effectiveAddressID:candidate] isEqualToString:addressID]) { confirmedAddress = candidate; break; }
        }
        // Selection removal, edits, price changes and pending cart writes require a new review.
        BOOL changed = !confirmedAddress || ![self.selectedAddressID isEqualToString:addressID] ||
            ![([self pp_validQIBPhoneForAddress:confirmedAddress] ?: @"") isEqualToString:phoneSnapshot] ||
            ![[self pp_resolvedSelectedInstrument].instrumentID isEqualToString:instrumentID] ||
            ![[self pp_selectedCheckoutPaymentMethodID] isEqualToString:methodID] ||
            ![[self pp_checkoutReviewItemsSnapshot] isEqualToArray:itemsSnapshot] ||
            fabs([self pp_checkoutSummary].finalTotal - total) > 0.0001 ||
            (!self.explicitCheckoutItems && CartManager.sharedManager.hasPendingSyncOperations);
        if (confirmedAddress) {
            // Timestamps/default preference do not change where a parcel goes.
            for (NSString *key in @[@"fullName", @"phoneNumber", @"addressLine1", @"addressLine2", @"postalCode", @"cityID", @"stateID", @"locationPoints"]) {
                id before = addressSnapshot[key] ?: @"";
                id after = [confirmedAddress toDictionary][key] ?: @"";
                id visible = [self.selectedAddress toDictionary][key] ?: @"";
                if (![before isEqual:after] || ![before isEqual:visible]) { changed = YES; break; }
            }
        }
        if (changed) {
            [self pp_refreshCheckoutPricingPresentation];
            [self pp_showCheckoutReviewMessage:kLang(@"checkout_details_changed_review")];
            return;
        }
        NSError *validation = [self pp_checkoutValidationErrorForAddress:confirmedAddress paymentMethodId:methodID];
        if (validation) {
            [self pp_showCheckoutReviewMessage:validation.localizedDescription];
            return;
        }
        self.selectedAddress = confirmedAddress;
        if (!self.checkoutCoordinator) {
            self.checkoutCoordinator = self.explicitCheckoutItems.count > 0
                ? [[PPCheckoutCoordinator alloc] initWithPresentingViewController:self checkoutItems:self.explicitCheckoutItems]
                : [[PPCheckoutCoordinator alloc] initWithPresentingViewController:self];
        }
        [self pp_startCheckoutWithPaymentMethodId:methodID];
    }];
}

#pragma mark - Checkout Execution & Retry (H-07)

// A retry sheet may remain open while the cart or the active address updates.
// Compare values copied at confirmation, including variants with identical totals.
- (NSDictionary *)pp_paymentSelectionSnapshot
{
    NSDictionary *source = [self.selectedAddress toDictionary];
    NSMutableDictionary *address = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"fullName", @"phoneNumber", @"addressLine1", @"addressLine2",
                             @"postalCode", @"cityID", @"stateID", @"locationPoints"]) {
        if (source[key]) address[key] = source[key];
    }
    return @{@"items": [self pp_checkoutReviewItemsSnapshot],
             @"address": address.copy,
             @"addressID": [self pp_effectiveAddressID:self.selectedAddress] ?: @"",
             @"paymentPhone": [self pp_validQIBPhoneForAddress:self.selectedAddress] ?: @"",
             @"instrumentID": [self pp_resolvedSelectedInstrument].instrumentID ?: @"",
             @"delivery": @([self pp_checkoutSummary].shippingFee)};
}

/// The first attempt and a confirmed retry both pass through finishPayments.
/// The coordinator's checkoutIdempotencyKey is preserved across failures,
/// so the backend safely deduplicates order creation on retry.
- (void)pp_startCheckoutWithPaymentMethodId:(NSString *)paymentMethodId
{
    if (self.isAwaitingCheckoutCancellation) {
        [self pp_presentCheckoutCancellationPendingPromptForOrder:self.pendingCheckoutCancellationOrder];
        return;
    }

    if (self.isCheckoutInProgress || self.isPreparingCheckout) return;
    self.confirmedQuote = [self pp_checkoutSummary];
    self.confirmedSelection = [self pp_paymentSelectionSnapshot];
    self.isCheckoutInProgress = YES;
    [self pp_updateCheckoutReview];
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
    [self.summaryView setCheckoutLoading:YES];
    PPORDERLog(@"Checkout starting | paymentMethod=%@ | addressId=%@",
               paymentMethodId,
               [self pp_effectiveAddressID:self.selectedAddress]);

    __weak typeof(self) weakSelf = self;
    [self.checkoutCoordinator startCheckoutWithAddress:self.selectedAddress
                                        paymentMethodId:paymentMethodId
                                             completion:^(PPCheckoutResult result,
                                                          PPOrder *order,
                                                          NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf pp_handleCheckoutResult:result
                                          order:order
                                          error:error
                                paymentMethodId:paymentMethodId];
        });
    }];
}

- (UIView *)pp_feeComparisonFrom:(PPCartSummary *)before to:(PPCartSummary *)after
{
    NSString *oldFee = [self.summaryView formattedCheckoutAmount:before.shippingFee];
    NSString *newFee = [self.summaryView formattedCheckoutAmount:after.shippingFee];
    UILabel *delivery = [self pp_reviewLabelWithText:@"" font:[GM boldFontWithSize:PPFontBody]
                                              style:UIFontTextStyleBody color:AppPrimaryTextClr];
    NSMutableAttributedString *amounts = [[NSMutableAttributedString alloc] initWithString:oldFee attributes:@{
        NSStrikethroughStyleAttributeName: @(NSUnderlineStyleSingle),
        NSForegroundColorAttributeName: AppSecondaryTextClr
    }];
    [amounts appendAttributedString:[[NSAttributedString alloc] initWithString:[@"   " stringByAppendingString:newFee]]];
    delivery.attributedText = amounts;
    if (fabs(before.shippingFee - after.shippingFee) < 0.0001) {
        delivery.attributedText = nil;
        delivery.text = newFee;
        delivery.accessibilityLabel = newFee;
    } else {
        delivery.accessibilityLabel = [NSString stringWithFormat:kLang(@"checkout_review_fee_change"), oldFee, newFee];
    }
    UILabel *previous = [self pp_reviewLabelWithText:[self.summaryView formattedCheckoutAmount:before.finalTotal]
                                               font:[GM MidFontWithSize:PPFontBody] style:UIFontTextStyleBody color:AppPrimaryTextClr];
    UILabel *total = [self pp_reviewLabelWithText:[self.summaryView formattedCheckoutAmount:after.finalTotal]
                                            font:[GM boldFontWithSize:PPFontTitle1] style:UIFontTextStyleTitle1 color:AppPrimaryTextClr];
    UIView *separator = [UIView new];
    separator.backgroundColor = [UIColor ppSurfaceBorder];
    [separator.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale].active = YES;
    UIStackView *group = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self pp_quoteLine:kLang(@"checkout_user_delivery") amountLabel:delivery],
        [self pp_quoteLine:kLang(@"checkout_user_old_total") amountLabel:previous], separator,
        [self pp_quoteLine:kLang(@"checkout_user_new_total") amountLabel:total]
    ]];
    group.axis = UILayoutConstraintAxisVertical;
    group.spacing = PPSpaceMD;
    return group;
}

- (UIView *)pp_pendingOrderSummary:(PPOrder *)order
{
    UIStackView *group = [UIStackView new];
    group.axis = UILayoutConstraintAxisVertical;
    group.spacing = PPSpaceXS;
    if (isfinite(order.totalAmount) && order.totalAmount > 0) {
        UILabel *amount = [self pp_reviewLabelWithText:[self.summaryView formattedCheckoutAmount:order.totalAmount currencyCode:order.currency]
            font:[GM boldFontWithSize:PPFontLargeTitle] style:UIFontTextStyleLargeTitle color:AppPrimaryTextClr];
        amount.textAlignment = NSTextAlignmentCenter;
        [group addArrangedSubview:amount];
    }
    NSString *reference = order.displayOrderReference;
    if (reference.length) {
        NSString *text = [NSString stringWithFormat:@"%@ · \u2066%@\u2069", kLang(@"order_success_reference"), reference];
        UILabel *number = [self pp_reviewLabelWithText:text font:[GM MidFontWithSize:PPFontBody]
            style:UIFontTextStyleBody color:AppSecondaryTextClr];
        number.textAlignment = NSTextAlignmentCenter;
        [group addArrangedSubview:number];
    }
    return group.arrangedSubviews.count ? group : nil;
}

- (void)pp_presentCheckoutDecision:(NSString *)title
                         subtitle:(NSString *)message
                    confirmButton:(NSString *)primary
                     cancelButton:(NSString *)secondary
                       comparison:(UIView *)comparison
                     confirmBlock:(dispatch_block_t)confirm
                      cancelBlock:(dispatch_block_t)cancel
{
    UIViewController *controller = [UIViewController new];
    __weak UIViewController *weakController = controller;
    __weak typeof(self) weakSelf = self;
    NSString *uid = [FIRAuth auth].currentUser.uid;
    if (!uid.length) return;
    __block BOOL consumed = NO;
    void (^resolve)(dispatch_block_t) = ^(dispatch_block_t action) {
        if (consumed || weakController.isBeingDismissed) return;
        consumed = YES;
        [weakController dismissViewControllerAnimated:YES completion:^{
            if (action && weakSelf.viewIfLoaded.window && [uid isEqualToString:[FIRAuth auth].currentUser.uid]) action();
        }];
    };

    UILabel *heading = [self pp_reviewLabelWithText:title font:[GM boldFontWithSize:PPFontTitle2]
                                             style:UIFontTextStyleTitle2 color:AppPrimaryTextClr];
    heading.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel *details = [self pp_reviewLabelWithText:message font:[GM MidFontWithSize:PPFontBody]
                                             style:UIFontTextStyleBody color:AppSecondaryTextClr];
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[heading]];
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = PPSpaceSM;
    // A pending transaction must leave by an explicit retry or an order-status route.
    if (comparison && secondary.length) {
        UIButton *close = [self pp_sheetCloseButton];
        [close addAction:[UIAction actionWithHandler:^(UIAction *action) { resolve(nil); }] forControlEvents:UIControlEventTouchUpInside];
        header.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
        [header addArrangedSubview:close];
    }
    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[header, details]];
    if (comparison && !secondary.length) [content insertArrangedSubview:comparison atIndex:1];
    else if (comparison) [content addArrangedSubview:comparison];
    UIButton *accept = [self pp_sheetAction:primary primary:YES];
    [accept addAction:[UIAction actionWithHandler:^(UIAction *action) { resolve(confirm); }] forControlEvents:UIControlEventTouchUpInside];
    [content addArrangedSubview:accept];
    if (secondary.length) {
        UIButton *alternative = [self pp_sheetAction:secondary primary:NO];
        [alternative addAction:[UIAction actionWithHandler:^(UIAction *action) { resolve(cancel); }] forControlEvents:UIControlEventTouchUpInside];
        [content addArrangedSubview:alternative];
    }
    [self pp_installSheetContent:content inController:controller];
    [content setCustomSpacing:PPSpaceXL afterView:((comparison && secondary.length) ? comparison : details)];
    [content setCustomSpacing:PPSpaceXS afterView:accept];

    void (^present)(void) = ^{
        if (!weakSelf.viewIfLoaded.window || weakSelf.presentedViewController || ![uid isEqualToString:[FIRAuth auth].currentUser.uid]) return;
        weakSelf.pendingDecision = nil;
        weakSelf.checkoutDecision = controller;
        [weakSelf presentViewController:controller animated:YES completion:nil];
    };
    self.pendingDecision = present;
    UIViewController *outgoing = self.presentedViewController;
    if (outgoing.isBeingDismissed &&
        [outgoing.transitionCoordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            dispatch_async(dispatch_get_main_queue(), present);
        }]) return;
    present();
}

// A changed price invalidates confirmation. Even after successful refresh, return to
// the order review and require an explicit tap through the complete checkout preflight.
- (void)pp_refreshChangedDeliveryFee
{
    if ([self pp_checkoutInteractionLocked]) return;
    self.awaitingFeeVerification = YES;
    NSUInteger generation = ++self.checkoutPreflightGeneration;
    NSString *uid = [FIRAuth auth].currentUser.uid;
    self.checkoutReviewMessage = nil;
    [self pp_setPreparingCheckout:YES];
    __weak typeof(self) weakSelf = self;
    void (^finish)(BOOL) = ^(BOOL fetched) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || generation != self.checkoutPreflightGeneration || !self.isPreparingCheckout) return;
        self.checkoutPreflightGeneration += 1;
        [self pp_setPreparingCheckout:NO];
        if (!self.viewIfLoaded.window || ![uid isEqualToString:[FIRAuth auth].currentUser.uid]) return;
        PPCartSummary *updated = [self pp_checkoutSummary];
        if (!fetched || !self.confirmedQuote || !isfinite(updated.finalTotal) || !isfinite(updated.shippingFee)) {
            [self pp_showCheckoutReviewMessage:kLang(@"checkout_user_fee_retry")];
            return;
        }
        self.awaitingFeeVerification = NO;
        [self pp_refreshCheckoutPricingPresentation];
        UIView *changes = [self pp_feeComparisonFrom:self.confirmedQuote to:updated];
        // A pricing version can expire without changing the numeric fee.
        BOOL feeChanged = fabs(self.confirmedQuote.shippingFee - updated.shippingFee) >= 0.0001;
        [self pp_presentCheckoutDecision:kLang(feeChanged ? @"checkout_delivery_fee_changed_title" : @"checkout_user_check_total")
                              subtitle:kLang(feeChanged ? @"checkout_user_fee_changed" : @"checkout_user_confirmed_fee")
                         confirmButton:kLang(@"checkout_user_price_review")
                          cancelButton:kLang(self.explicitCheckoutItems ? @"checkout_user_back" : @"checkout_user_cancel_back")
                            comparison:changes
                          confirmBlock:^{
            [weakSelf pp_refreshCheckoutPricingPresentation];
            [weakSelf pp_reviewOrder];
        } cancelBlock:^{
            [weakSelf.navigationController popViewControllerAnimated:YES];
        }];
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ finish(NO); });
    [[CartManager sharedManager] fetchLatestPricingConfigurationWithCompletion:^(double updatedDeliveryFee, NSError *fetchError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            finish(!fetchError && isfinite(updatedDeliveryFee) && updatedDeliveryFee >= 0);
        });
    }];
}

- (void)pp_presentCheckoutCancellationPendingPromptForOrder:(PPOrder * _Nullable)order
{
    PPOrder *orderToResolve = order ?: self.pendingCheckoutCancellationOrder;
    if (!orderToResolve || !self.checkoutCoordinator) {
        [self pp_presentCheckoutDecision:kLang(@"checkout_payment_cancellation_pending_title")
                              subtitle:kLang(@"checkout_payment_cancellation_pending_message")
                         confirmButton:kLang(@"OK") cancelButton:nil comparison:nil confirmBlock:nil cancelBlock:nil];
        return;
    }

    self.pendingCheckoutCancellationOrder = orderToResolve;
    __weak typeof(self) weakSelf = self;
    [self pp_presentCheckoutDecision:kLang(@"checkout_payment_cancellation_pending_title")
                             subtitle:kLang(@"checkout_payment_cancellation_pending_message")
                        confirmButton:kLang(@"checkout_payment_cancellation_retry")
                         cancelButton:kLang(@"view_order_status")
                                 comparison:nil
                         confirmBlock:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.isCheckoutInProgress = YES;
        [strongSelf.summaryView setCheckoutLoading:YES];
        [strongSelf.checkoutCoordinator retryCancellationForOrder:orderToResolve];
    }
                              cancelBlock:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf pp_openOrderDetailsForOrder:orderToResolve
                                  successMessage:kLang(@"checkout_payment_cancellation_pending_message")
                               presentationState:PPOrderDetailsEntryPresentationStateVerificationPending];
    }];
}

/// Handles every terminal checkout result.  Success, cancellation, and
/// non-retryable failures behave exactly as before.  For retryable QIB
/// payment failures and timeouts a "Retry Payment" button is offered.
- (void)pp_handleCheckoutResult:(PPCheckoutResult)result
                          order:(PPOrder * _Nullable)order
                          error:(NSError * _Nullable)error
                paymentMethodId:(NSString *)paymentMethodId
{
    self.isCheckoutInProgress = NO;
    [self.summaryView setCheckoutLoading:NO];
    [self pp_updateCheckoutReview];
    PPORDERLog(@"Checkout completed | result=%ld | orderId=%@ | error=%@",
               (long)result,
               order.orderId ?: @"",
               error.localizedDescription ?: @"");

    if (result == PPCheckoutResultSuccess) {
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentSuccess];
        NSString *successMessage = error.localizedDescription.length > 0
            ? error.localizedDescription
            : ((order && [order isCashOnDelivery])
               ? kLang(@"checkout_cod_success_subtitle")
               : kLang(@"order_paid_success_subtitle"));
        [self pp_openOrderDetailsForOrder:order
                           successMessage:successMessage
                        presentationState:PPOrderDetailsEntryPresentationStateCheckoutSuccess];

    } else if (result == PPCheckoutResultPendingVerification) {
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];

        // The bank can still settle the original attempt. Route to that order only.
        NSString *pendingMessage = [self pp_userFacingCheckoutPendingMessageForError:error];
        __weak typeof(self) weakStatus = self;
        [self pp_presentCheckoutDecision:kLang(@"checkout_user_verify")
                                subtitle:pendingMessage
                           confirmButton:kLang(order ? @"checkout_verify_status" : @"checkout_user_back")
                            cancelButton:nil
                              comparison:order ? [self pp_pendingOrderSummary:order] : nil
                            confirmBlock:^{
            if (order) {
                [weakStatus pp_openOrderDetailsForOrder:order
                                        successMessage:pendingMessage
                                     presentationState:PPOrderDetailsEntryPresentationStateVerificationPending];
            } else {
                [weakStatus.navigationController popViewControllerAnimated:YES];
            }
        } cancelBlock:nil];

    } else if (result == PPCheckoutResultCancellationPending) {
        // Do not permit a second method while the server still owns an unpaid
        // QIB order. The customer can retry the abandonment or inspect its
        // real state, but cannot create a duplicate checkout from this screen.
        self.isAwaitingCheckoutCancellation = YES;
        self.pendingCheckoutCancellationOrder = order;
        [self pp_updateCheckoutReview];
        PPORDERLog(@"Checkout cancellation is not yet server-confirmed | orderId=%@ | error=%@",
                   order.orderId ?: @"",
                   error.localizedDescription ?: @"");
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
        [self pp_presentCheckoutCancellationPendingPromptForOrder:order];

    } else if (result == PPCheckoutResultCancelled) {
        PPORDERLog(@"Payment cancelled by user | orderId=%@", order.orderId ?: @"");
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
        self.isAwaitingCheckoutCancellation = NO;
        self.pendingCheckoutCancellationOrder = nil;
        [self pp_updateCheckoutReview];
        // The abandoned order cannot be replayed for cash or another card.
        // Create a new coordinator only after its server cancellation succeeds.
        self.checkoutCoordinator = nil;

        // Return user to the payment screen with a clear choice:
        // choose another payment method or cancel the order entirely.
        __weak typeof(self) weakCancel = self;
        [self pp_presentCheckoutDecision:kLang(@"payment_cancelled_title")
                                 subtitle:kLang(@"payment_cancelled_choose_method_message")
                            confirmButton:kLang(@"payment_cancelled_choose_another")
                             cancelButton:kLang(@"payment_cancelled_cancel_order")
                                     comparison:nil
                             confirmBlock:^{
            [weakCancel pp_showMethodList];
        }
                              cancelBlock:^{
            __strong typeof(weakCancel) strongCancel = weakCancel;
            if (!strongCancel) return;
            PPORDERLog(@"User chose to cancel order after payment cancel");
            [strongCancel.navigationController popViewControllerAnimated:YES];
        }];

    } else {
        // PPCheckoutResultFailed
        // H-07: Offer retry for QIB payment failures (SDK error, verification
        // failure, Firestore-confirmed decline).  Validation errors (out-of-stock,
        // invalid address, etc.) remain non-retryable.
        BOOL isRetryable = [error.userInfo[PPCheckoutErrorIsRetryableKey] boolValue];
        NSString *rawReason = error.localizedDescription ?: @"";
        NSString *reason = [self pp_userFacingCheckoutFailureMessageForError:error retryable:isRetryable];
        BOOL needsCartReview = [self pp_checkoutFailureNeedsCartReviewForError:error userMessage:reason];
        PPORDERLog(@"Checkout failed | rawError=%@ | retryable=%d", rawReason, isRetryable);

        BOOL isPriceChange = [self pp_isDeliveryPriceChangeError:error];
        if (isPriceChange) {
            [self pp_refreshChangedDeliveryFee];
        } else if (isRetryable && !needsCartReview) {
            __weak typeof(self) weakRetry = self;
            BOOL canSwitch = [self pp_displayedInstruments].count > 1;
            [self pp_presentCheckoutDecision:kLang(@"payment_failed_title")
                                     subtitle:reason
                                confirmButton:kLang(@"retry_payment")
                                 cancelButton:kLang(canSwitch ? @"checkout_user_choose_another" : @"cancel")
                                   comparison:nil
                                 confirmBlock:^{
                __strong typeof(weakRetry) retryStrong = weakRetry;
                if (!retryStrong) return;
                if (![paymentMethodId isEqualToString:[retryStrong pp_selectedCheckoutPaymentMethodID]] ||
                    ![retryStrong.confirmedSelection isEqualToDictionary:[retryStrong pp_paymentSelectionSnapshot]] ||
                    fabs(retryStrong.confirmedQuote.finalTotal - [retryStrong pp_checkoutSummary].finalTotal) > 0.0001) {
                    [retryStrong pp_refreshCheckoutPricingPresentation];
                    [retryStrong pp_showCheckoutReviewMessage:kLang(@"checkout_details_changed_review")];
                    return;
                }
                [retryStrong finishPayments];
            } cancelBlock:^{
                if (canSwitch) [weakRetry pp_showMethodList];
            }];
        } else if (needsCartReview) {
            __weak typeof(self) weakReview = self;
            BOOL direct = self.explicitCheckoutItems.count > 0;
            [self pp_presentCheckoutDecision:direct ? kLang(@"checkout_review_product_title") : kLang(@"checkout_review_cart_title")
                                     subtitle:reason
                                confirmButton:direct ? kLang(@"checkout_review_product_action") : kLang(@"checkout_review_cart_action")
                                 cancelButton:kLang(@"OK")
                                         comparison:nil
                                 confirmBlock:^{
                __strong typeof(weakReview) strongReview = weakReview;
                UINavigationController *navigation = strongReview.navigationController;
                if (direct) {
                    [navigation popViewControllerAnimated:YES];
                    return;
                }
                for (UIViewController *screen in navigation.viewControllers.reverseObjectEnumerator) {
                    if ([screen isKindOfClass:CartViewController.class]) {
                        [navigation popToViewController:screen animated:YES];
                        return;
                    }
                }
                [navigation pushViewController:[[CartViewController alloc] init] animated:YES];
            }
                                  cancelBlock:nil];
        } else {
            [self pp_presentCheckoutDecision:kLang(@"checkout_failed_title") subtitle:reason
                              confirmButton:kLang(@"OK") cancelButton:nil comparison:nil confirmBlock:nil cancelBlock:nil];
        }
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
    }
}


-(void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    if (self.summaryView && self.view.subviews.lastObject != self.summaryView) {
        [self.view bringSubviewToFront:self.summaryView];
    }
    self.summaryView.userInteractionEnabled = YES;
}


- (void)dealloc
{
    [self pp_endPresentationTrace:NO];
    [self.addressesListener remove];
    self.addressesListener = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)pp_openOrderDetailsForOrder:(PPOrder *)order
                     successMessage:(NSString *)message
                  presentationState:(PPOrderDetailsEntryPresentationState)presentationState
{
    if (!order) {
        [PPAlertHelper showWarningIn:self
                               title:kLang(@"order_placed_title")
                            subtitle:message.length > 0 ? message : kLang(@"order_paid_success_subtitle")];
        return;
    }

    UIViewController *detailsVC =
        [PPOrderDetailsRouter controllerWithOrder:order
                          entryPresentationState:presentationState
                                         message:message ?: @""];

    UINavigationController *nav = self.navigationController;
    if (nav) {
        [nav pushViewController:detailsVC animated:YES];

        // Clean up navigation stack after push transition settles so UIKit doesn't
        // mutate viewControllers mid-animation.
        __weak UINavigationController *weakNav = nav;
        __weak typeof(self) weakSelf = self;
        void (^removePaymentScreen)(void) = ^{
            UINavigationController *strongNav = weakNav;
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongNav || !strongSelf) return;
            NSMutableArray<UIViewController *> *viewControllers = [strongNav.viewControllers mutableCopy];
            if ([viewControllers containsObject:strongSelf]) {
                [viewControllers removeObject:strongSelf];
                [strongNav setViewControllers:viewControllers animated:NO];
            }
        };
        if (nav.transitionCoordinator) {
            [nav.transitionCoordinator animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
                removePaymentScreen();
            }];
        } else {
            dispatch_async(dispatch_get_main_queue(), removePaymentScreen);
        }
    }
}
@end
