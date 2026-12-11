//
//  PPSearchViewController.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 05/01/2026.
//

#import "PPSearchViewController.h"

#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import <Pure_Pets-Swift.h>

#import "BBNavigationBar.h"
#import "AdoptPetModel.h"
#import "Language.h"
#import "PPImageLoaderManager.h"
#import "PPOverlayCoordinator.h"
#import "PPHUD.h"
#import "PPInsetLabel.h"
#import "PPSearchHelper.h"
#import "PPUniversalCell.h"
#import "PPUniversalCellViewModel.h"
#import "PPPinterestLayout.h"
#import "PetAccessory.h"
#import "PetAd.h"
#import "SearchCacheManager.h"
#import "ServiceModel.h"
#import "VetModel.h"
#import "PPPermissionHelper.h"
#import "PPImageSearchService.h"
#import "PPNovaChatViewController.h"
#import "PPHomeHelper.h"
#import <PhotosUI/PhotosUI.h>

#if __has_include(<Lottie/Lottie.h>)
#import <Lottie/Lottie.h>
#define PPSEARCH_HAS_LOTTIE 1
#elif __has_include("Lottie.h")
#import "Lottie.h"
#define PPSEARCH_HAS_LOTTIE 1
#elif __has_include(<lottie-ios_Oc/Lottie.h>)
#import <lottie-ios_Oc/Lottie.h>
#define PPSEARCH_HAS_LOTTIE 1
#elif __has_include(<lottie_ios_Oc/Lottie.h>)
#import <lottie_ios_Oc/Lottie.h>
#define PPSEARCH_HAS_LOTTIE 1
#else
@class LOTAnimationView;
#define PPSEARCH_HAS_LOTTIE 0
#endif

typedef NS_ENUM(NSUInteger, PPSearchSection) {
    PPSearchSectionResults = 0
};

typedef NS_ENUM(NSInteger, PPSearchSegment) {
    PPSearchSegmentAds = 0,
    PPSearchSegmentServices = 1,
    PPSearchSegmentAccessories = 2,
    PPSearchSegmentAll = 3,
    PPSearchSegmentFood = 4,
    PPSearchSegmentMedicines = 5,
    PPSearchSegmentVeterinary = 6
};

static CGFloat const kPPSearchHorizontalInset = 16.0;
static CGFloat const kPPSearchInteritemSpacing = 14.0;
static CGFloat const kPPSearchLineSpacing = 18.0;
static NSInteger const kPPSearchMinimumQueryLength = 2;
static NSInteger const kPPSearchSegmentIconTag = 9101;
static NSInteger const kPPSearchSegmentTitleTag = 9102;
static NSInteger const kPPSearchSegmentCountTag = 9103;
static NSInteger const kPPSearchScopeRailTag = 9104;
static CGFloat const kPPSearchControlHeight = 56.0;
static NSTimeInterval const kPPSearchDebounceDelay = 0.22;
static BOOL const kPPImageSearchUseLegacyLoadingCAAnimations = YES;
static NSString * const kPPImageSearchLoadingLottiePath = @"LottieAnimations/Shop.json";

#pragma mark - Lottie Retinting Helpers

static NSArray<NSNumber *> *PPImageSearchLottieRGBA(UIColor *color) {
    UIColor *resolved = color ?: UIColor.labelColor;
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 1.0;
    @try {
        if (![resolved getRed:&r green:&g blue:&b alpha:&a]) {
            const CGFloat *components = CGColorGetComponents(resolved.CGColor);
            size_t count = CGColorGetNumberOfComponents(resolved.CGColor);
            if (components && count >= 3) {
                r = components[0];
                g = components[1];
                b = components[2];
                a = (count >= 4) ? components[3] : 1.0;
            } else if (components && count >= 2) {
                r = components[0];
                g = components[0];
                b = components[0];
                a = components[1];
            }
        }
    } @catch (__unused NSException *e) {
        r = 0.95; g = 0.35; b = 0.45; a = 1.0;
    }
    return @[@(r), @(g), @(b), @(a)];
}

static BOOL PPImageSearchLottieColorArrayIsLight(NSArray *colorArray) {
    if (![colorArray isKindOfClass:NSArray.class] || colorArray.count < 3) {
        return NO;
    }
    CGFloat r = [colorArray[0] doubleValue];
    CGFloat g = [colorArray[1] doubleValue];
    CGFloat b = [colorArray[2] doubleValue];
    return ((r + g + b) / 3.0) > 0.86;
}

static void PPImageSearchApplyLottieRGBA(NSMutableArray *colorArray, NSArray<NSNumber *> *rgba) {
    if (![colorArray isKindOfClass:NSMutableArray.class] || colorArray.count < 3) {
        return;
    }
    colorArray[0] = rgba[0];
    colorArray[1] = rgba[1];
    colorArray[2] = rgba[2];
}

static void PPImageSearchRetintLottieColorObject(NSMutableDictionary *colorObject,
                                                 NSArray<NSNumber *> *primaryRGBA,
                                                 NSArray<NSNumber *> *highlightRGBA) {
    if (![colorObject isKindOfClass:NSMutableDictionary.class]) {
        return;
    }

    id k = colorObject[@"k"];
    if ([k isKindOfClass:NSMutableArray.class]) {
        NSMutableArray *array = (NSMutableArray *)k;
        if (array.count >= 3 && [array[0] isKindOfClass:NSNumber.class]) {
            PPImageSearchApplyLottieRGBA(array, PPImageSearchLottieColorArrayIsLight(array) ? highlightRGBA : primaryRGBA);
            return;
        }

        for (id frame in array) {
            if (![frame isKindOfClass:NSMutableDictionary.class]) {
                continue;
            }
            NSMutableDictionary *frameDict = (NSMutableDictionary *)frame;
            for (NSString *key in @[@"s", @"e", @"k"]) {
                id value = frameDict[key];
                if ([value isKindOfClass:NSMutableArray.class]) {
                    NSMutableArray *colorArray = (NSMutableArray *)value;
                    PPImageSearchApplyLottieRGBA(colorArray, PPImageSearchLottieColorArrayIsLight(colorArray) ? highlightRGBA : primaryRGBA);
                }
            }
        }
    }
}

static void PPImageSearchRetintLottieNode(id node,
                                         NSArray<NSNumber *> *primaryRGBA,
                                         NSArray<NSNumber *> *highlightRGBA) {
    if ([node isKindOfClass:NSMutableDictionary.class]) {
        NSMutableDictionary *dict = (NSMutableDictionary *)node;
        NSString *type = [dict[@"ty"] isKindOfClass:NSString.class] ? dict[@"ty"] : nil;
        if (([type isEqualToString:@"fl"] || [type isEqualToString:@"st"]) &&
            [dict[@"c"] isKindOfClass:NSMutableDictionary.class]) {
            PPImageSearchRetintLottieColorObject(dict[@"c"], primaryRGBA, highlightRGBA);
        }
        for (id value in dict.allValues) {
            PPImageSearchRetintLottieNode(value, primaryRGBA, highlightRGBA);
        }
    } else if ([node isKindOfClass:NSMutableArray.class]) {
        for (id value in (NSMutableArray *)node) {
            PPImageSearchRetintLottieNode(value, primaryRGBA, highlightRGBA);
        }
    }
}

static NSDictionary *PPImageSearchRetintedLottieJSON(NSDictionary *jsonDict, UIColor *primaryColor) {
    if (![jsonDict isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:jsonDict options:0 error:nil];
    if (!data) {
        return jsonDict;
    }
    id mutableJSON = [NSJSONSerialization JSONObjectWithData:data
                                                     options:NSJSONReadingMutableContainers
                                                       error:nil];
    if (![mutableJSON isKindOfClass:NSMutableDictionary.class]) {
        return jsonDict;
    }

    UIColor *primary = primaryColor ?: AppPrimaryClr ?: [UIColor systemPinkColor];
    UIColor *highlight = UIColor.whiteColor;
    PPImageSearchRetintLottieNode(mutableJSON, PPImageSearchLottieRGBA(primary), PPImageSearchLottieRGBA(highlight));
    return mutableJSON;
}

@interface PPSearchRankedResult : NSObject

@property (nonatomic, strong) id object;
@property (nonatomic, assign) PPSearchScore searchScore;
@property (nonatomic, copy) NSString *displayTitle;
@property (nonatomic, copy) NSString *stableIdentifier;

@end

@implementation PPSearchRankedResult
@end

@interface PPSearchViewController ()
<UITextFieldDelegate,
UICollectionViewDelegate,
UICollectionViewDelegateFlowLayout,
PPPinterestLayoutDelegate,
PPUniversalCellDelegate,
UIGestureRecognizerDelegate,
UIImagePickerControllerDelegate,
UINavigationControllerDelegate,
PHPickerViewControllerDelegate>

@property (nonatomic, strong) UIView *searchBarContainerView;
@property (nonatomic, strong) UIView *searchFieldChromeView;
@property (nonatomic, strong) UIImageView *searchFieldIconView;
@property (nonatomic, strong) UITextField *searchTextField;
@property (nonatomic, strong) UILabel *searchPlaceholderLabel;
@property (nonatomic, strong) UIView *bottomSearchFadeView;
@property (nonatomic, strong) CAGradientLayer *bottomSearchFadeLayer;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) PPPinterestLayout *pinterestLayout;
@property (nonatomic, strong) UICollectionViewDiffableDataSource<NSNumber *, PPUniversalCellViewModel *> *dataSource;

@property (nonatomic, copy) NSArray<PPUniversalCellViewModel *> *results;
@property (nonatomic, copy) NSArray<id> *allSearchResults;
@property (nonatomic, copy, nullable) NSString *lastQuery;

@property (nonatomic, strong) UIView *primaryGlowView;
@property (nonatomic, strong) UIView *secondaryGlowView;
@property (nonatomic, strong) UIView *heroCardShadowView;
@property (nonatomic, strong) UIView *heroCardView;
@property (nonatomic, strong) CAGradientLayer *heroGradientLayer;
@property (nonatomic, strong) CAGradientLayer *heroMeshLayer;
@property (nonatomic, strong) CAGradientLayer *heroShineLayer;
@property (nonatomic, strong) UILabel *eyebrowLabel;
@property (nonatomic, strong) UILabel *heroTitleLabel;
@property (nonatomic, strong) UILabel *heroSubtitleLabel;
@property (nonatomic, strong) UIScrollView *segmentScrollView;
@property (nonatomic, strong) UIStackView *segmentButtonsStackView;
@property (nonatomic, copy) NSArray<UIButton *> *segmentButtons;
@property (nonatomic, strong) UIStackView *metaStackView;
@property (nonatomic, strong) UILabel *statusPillLabel;
@property (nonatomic, strong) UILabel *scopePillLabel;
@property (nonatomic, strong) UILabel *countPillLabel;
@property (nonatomic, strong) UILabel *queryPillLabel;
@property (nonatomic, strong) UIButton *leadingNavigationButton;
@property (nonatomic, strong) UIButton *novaNavigationButton;

@property (nonatomic, assign) PPSearchSegment selectedSearchSegment;
@property (nonatomic, strong) UIView *segmentGlassView;
@property (nonatomic, strong) UIButton *searchSourceRetryButton;
@property (nonatomic, assign) NSInteger lastRevealedSegment;
@property (nonatomic, assign) BOOL searchCachePartial;
@property (nonatomic, strong) NSMutableDictionary<NSString *, PPUniversalCellViewModel *> *resultModelsByIdentity;

@property (nonatomic, strong) UIView *emptyStateView;
@property (nonatomic, strong) UIImageView *emptyStateIconView;
@property (nonatomic, strong) UILabel *emptyTitleLabel;
@property (nonatomic, strong) UILabel *emptySubtitleLabel;
@property (nonatomic, strong) UIStackView *discoveryActionsStack;
@property (nonatomic, copy) NSArray<UIButton *> *discoveryButtons;
@property (nonatomic, strong) UIButton *searchRecoveryButton;
@property (nonatomic, strong) NSArray<NSString *> *discoveryQueries;
@property (nonatomic, assign) BOOL imageSearchFailed;
@property (nonatomic, strong) UIView *searchProgressTrack;
@property (nonatomic, strong) CALayer *searchProgressSegment;
@property (nonatomic, assign) CGFloat searchProgressWidth;
@property (nonatomic, assign) BOOL searchPresentationVisible;
@property (nonatomic, strong) UIView *imageSearchLoadingView;
@property (nonatomic, strong) UIView *imageSearchLoadingCardView;
@property (nonatomic, strong) UIView *imageSearchLoadingOrbView;
@property (nonatomic, strong) UIImageView *imageSearchLoadingIconView;
@property (nonatomic, strong) UILabel *imageSearchLoadingTitleLabel;
@property (nonatomic, strong) UILabel *imageSearchLoadingSubtitleLabel;
@property (nonatomic, strong) CAGradientLayer *imageSearchLoadingOrbGradientLayer;
@property (nonatomic, strong) UIView *imageSearchLoadingOrbInnerGlowView;
@property (nonatomic, strong, nullable) LOTAnimationView *imageSearchLoadingLottieView;
@property (nonatomic, assign) BOOL imageSearchLoadingLottieRequested;
@property (nonatomic, assign) BOOL imageSearchLoadingLottieReady;
@property (nonatomic, assign) BOOL imageSearchLoadingLottieUnavailable;
@property (nonatomic, assign) BOOL imageSearchLoadingVisible;
@property (nonatomic, strong) UIActivityIndicatorView *imageSearchLoadingActivityIndicator;

@property (nonatomic, assign) BOOL isSearching;
@property (nonatomic, assign) BOOL didAnimateHero;
@property (nonatomic, assign) NSInteger currentSearchRequestID;
@property (nonatomic, assign) NSInteger imageSearchRequestGeneration;
@property (nonatomic, strong, nullable) UIImage *lastImageSearchImage;
@property (nonatomic, strong) UIButton *imageSearchButton;
@property (nonatomic, copy) NSArray<NSDictionary *> *imageSearchResultRefs;
@property (nonatomic, copy) NSArray<NSDictionary *> *imageSearchRawResults;
@property (nonatomic, copy) NSArray<PPUniversalCellViewModel *> *imageSearchAllResults;
@property (nonatomic, strong) dispatch_queue_t searchQueue;
@property (nonatomic, copy, nullable) dispatch_block_t pendingDebounceBlock;
@property (nonatomic, assign) BOOL pendingSearchFieldFocus;
@property (nonatomic, assign) BOOL previousIQKeyboardManagerEnabled;
@property (nonatomic, assign) BOOL previousIQKeyboardToolbarEnabled;
@property (nonatomic, assign) BOOL isOverridingIQKeyboardManager;

@property (nonatomic, strong) NSLayoutConstraint *segmentRowTopExpandedConstraint;
@property (nonatomic, strong) NSLayoutConstraint *segmentRowTopCollapsedConstraint;
@property (nonatomic, strong) NSLayoutConstraint *heroBottomConstraint;
@property (nonatomic, strong) NSLayoutConstraint *searchBarBottomConstraint;
@property (nonatomic, strong) NSLayoutConstraint *emptyStateCenterYConstraint;
@property (nonatomic, assign) BOOL isHeroCollapsed;
@property (nonatomic, strong) UIButton *heroCollapseToggleButton;

@end

@implementation PPSearchViewController

#pragma mark - Lifecycle

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;

    self.view.backgroundColor = UIColor.ppBackground;
    self.results = @[];
    self.allSearchResults = @[];
    self.selectedSearchSegment = PPSearchSegmentAll;
    self.lastRevealedSegment = NSNotFound;
    self.resultModelsByIdentity = [NSMutableDictionary dictionary];
    self.searchQueue = dispatch_queue_create("com.purepets.search.controller", DISPATCH_QUEUE_SERIAL);

    [self setupBackdrop];
    [self setupNavigation];
    [self setupSearch];
    [self setupHeroHeader];
    [self setupCollectionView];
    [self setupBottomSearchFade];
    [self setupDataSource];
    [self setupSearchSegment];
    [self setupEmptyState];
    [self setupImageSearchLoadingState];
    [self pp_updateSearchLayering];
    [self warmUpSearchCacheIfNeeded];
    [self updateHeaderStateAnimated:NO];
    [self updateEmptyState];
    [self pp_setRootBottomNavigationHidden:YES animated:NO];

    UITapGestureRecognizer *dismissTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pp_dismissKeyboard)];
    dismissTap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:dismissTap];

    self.pendingSearchFieldFocus = NO;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_searchMotionSettingsChanged) name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_searchMotionSettingsChanged) name:UIApplicationDidBecomeActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_searchMotionSettingsChanged) name:UIApplicationWillResignActiveNotification object:nil];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    self.searchPresentationVisible = YES;
    [self pp_updateSearchProgress];
    [self.heroCardView setNeedsLayout];
    [self.heroCardView layoutIfNeeded];
    [self.view setNeedsLayout];
    [self animateHeroIfNeeded];
    [[NovaAmbientAssistantCoordinator sharedCoordinator] screenDidAppearInViewController:self
                                                                                 screen:@"search"];
    [self pp_activatePendingSearchFieldFocusIfPossible];
    if (self.imageSearchLoadingVisible) {
        [self pp_startImageSearchLoadingAnimations];
    }
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self pp_setRootBottomNavigationHidden:YES animated:animated];
    [self pp_applySearchKeyboardManagerOverridesIfNeeded];
    [self pp_schedulePendingSearchFieldFocusIfNeeded];
    if (self.imageSearchLoadingVisible) {
        [self pp_startImageSearchLoadingAnimations];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    self.searchPresentationVisible = NO;
    [self pp_updateSearchProgress];
    [[self pp_searchTextField] resignFirstResponder];
    [[NovaAmbientAssistantCoordinator sharedCoordinator] hideNova];
    [self pp_restoreSearchKeyboardManagerOverridesIfNeeded];
    [self pp_stopImageSearchLoadingAnimations];

    BOOL isLeavingSearch =
        self.isMovingFromParentViewController ||
        self.isBeingDismissed ||
        self.navigationController.isBeingDismissed;
    if (!isLeavingSearch) {
        return;
    }

    [self pp_setRootBottomNavigationHidden:NO animated:animated];
    id<UIViewControllerTransitionCoordinator> coordinator = self.transitionCoordinator;
    if (coordinator) {
        __weak typeof(self) weakSelf = self;
        [coordinator animateAlongsideTransition:nil
                                     completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            if (!context.isCancelled) {
                return;
            }
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) {
                return;
            }
            [self pp_setRootBottomNavigationHidden:YES animated:YES];
        }];
    }
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    [self pp_updateSearchProgress];
    [self pp_updateSearchLayering];
    if (self.lastRevealedSegment == NSNotFound) [self pp_updateSegmentButtonsSelectionAnimated:NO];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    if (previousTraitCollection &&
        ![previousTraitCollection.preferredContentSizeCategory isEqualToString:self.traitCollection.preferredContentSizeCategory]) {
        self.pinterestLayout.columnCount = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) ? 1 : 0;
        [self.collectionView.collectionViewLayout invalidateLayout];
    }
    if (@available(iOS 13.0, *)) {
        if (previousTraitCollection.userInterfaceStyle != self.traitCollection.userInterfaceStyle) {
            [self pp_applyPremiumHeroBackgroundStyle];
            [self pp_updateBottomSearchFadeLayer];
            [self pp_updateSegmentButtonsSelectionAnimated:NO];
            [self pp_applyLeadingNavigationButtonStyle];
            [self pp_applyNovaNavigationButtonStyle];
            [self updateHeaderStateAnimated:NO];
            [self pp_applyImageSearchLoadingLottieVisualState];
        }
    }
}

- (void)dealloc
{
    if (self.pendingDebounceBlock) {
        dispatch_block_cancel(self.pendingDebounceBlock);
        self.pendingDebounceBlock = nil;
    }
    [self pp_restoreSearchKeyboardManagerOverridesIfNeeded];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIKeyboardWillShowNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)pp_keyboardWillShow:(NSNotification *)notification
{
    // The persistent query header never moves. Results and recovery scroll
    // views share the collection's keyboard-layout-guide boundary.
    (void)notification;
}

- (void)pp_keyboardWillHide:(NSNotification *)notification
{
    (void)notification;
}

- (CGFloat)pp_emptyStateCenterYOffsetForKeyboardFrame:(CGRect)keyboardFrame
{
    static CGFloat const kBaseOffset = -18.0;
    static CGFloat const kKeyboardGap = 24.0;

    if (!self.collectionView || CGRectIsEmpty(self.collectionView.frame)) {
        return kBaseOffset;
    }

    CGFloat keyboardTop = CGRectGetMinY(keyboardFrame);
    CGFloat viewBottom = CGRectGetMaxY(self.view.bounds);
    if (keyboardTop <= 0.0 || keyboardTop >= viewBottom) {
        return kBaseOffset;
    }

    CGFloat visibleTop = CGRectGetMinY(self.collectionView.frame);
    CGFloat visibleBottom = MAX(visibleTop, keyboardTop - kKeyboardGap);
    CGFloat targetCenterY = visibleTop + ((visibleBottom - visibleTop) * 0.5);
    CGFloat collectionCenterY = CGRectGetMidY(self.collectionView.frame);
    return MIN(kBaseOffset, targetCenterY - collectionCenterY);
}

- (void)pp_applyEmptyStateCenterYOffset:(CGFloat)offset notification:(NSNotification *)notification
{
    if (!self.emptyStateCenterYConstraint) {
        return;
    }

    self.emptyStateCenterYConstraint.constant = offset;

    NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    if (duration <= 0.0) {
        duration = 0.25;
    }

    UIViewAnimationOptions options = UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction;
    NSNumber *curveNumber = notification.userInfo[UIKeyboardAnimationCurveUserInfoKey];
    if (curveNumber) {
        options |= (UIViewAnimationOptions)(curveNumber.integerValue << 16);
    } else {
        options |= UIViewAnimationOptionCurveEaseInOut;
    }

    [UIView animateWithDuration:duration delay:0.0 options:options animations:^{
        [self.view layoutIfNeeded];
    } completion:nil];
}

- (void)pp_setRootBottomNavigationHidden:(BOOL)hidden animated:(BOOL)animated
{
    UITabBarController *tabBarController = self.tabBarController;
    if ([tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(id)tabBarController setPremiumTabDockViewHidden:hidden animation:animated];
        return;
    }
    if ([tabBarController respondsToSelector:@selector(pp_setBottomNavigationHidden:animated:)]) {
        [(id)tabBarController pp_setBottomNavigationHidden:hidden animated:animated];
        return;
    }

    UITabBar *tabBar = tabBarController.tabBar;
    if (!tabBar) {
        return;
    }
    if (!hidden) {
        tabBar.hidden = NO;
    }

    void (^changes)(void) = ^{
        tabBar.alpha = hidden ? 0.0 : 1.0;
    };
    void (^completion)(BOOL) = ^(__unused BOOL finished) {
        tabBar.hidden = hidden;
    };
    if (!animated) {
        changes();
        completion(YES);
        return;
    }
    [UIView animateWithDuration:0.22
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseInOut
                     animations:changes
                     completion:completion];
}

#pragma mark - Public

- (void)focusSearchField
{
    // The Home route calls this after the modal presentation completes. Keep the
    // request pending until the search field is attached to a visible window;
    // viewDidAppear and the transition coordinator retry the same guarded path.
    self.pendingSearchFieldFocus = YES;
    [self loadViewIfNeeded];
    [self pp_activatePendingSearchFieldFocusIfPossible];
}

- (void)openAccessoriesAll
{
    [self loadViewIfNeeded];
    self.selectedSearchSegment = PPSearchSegmentAccessories;
    [self pp_updateSegmentButtonsSelectionAnimated:NO];
    [self applySegmentFilter];
    [self focusSearchField];
}

#pragma mark - Setup

- (void)setupBackdrop
{
    self.view.backgroundColor = UIColor.ppBackground;
}

- (void)pp_sendBackdropGlowsToBack
{
    if (self.secondaryGlowView.superview == self.view) {
        [self.view sendSubviewToBack:self.secondaryGlowView];
    }
    if (self.primaryGlowView.superview == self.view) {
        [self.view sendSubviewToBack:self.primaryGlowView];
    }
}

- (void)BackToMain
{
    [self.navigationController popViewControllerAnimated:YES];
}


- (void)setupNavigation
{
    self.navigationItem.title = kLang(@"searchOnly");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
   // self.navigationItem.hidesBackButton = YES;
     
    
    //if(PPIsRL)
       //self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:PPChevronName] style:UIBarButtonItemStylePlain target:self action:@selector(BackToMain)];
  //  else
        //self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:PPChevronName] //style:UIBarButtonItemStylePlain target:self action:@selector(BackToMain)];
    //BBNavigationBar *bar = [BBNavigationBar new];
    //[bar attachTo:self];

    // Add dismiss button when presented modally (not pushed)
    BOOL isModal = (self.navigationController.viewControllers.firstObject == self &&
                    self.navigationController.presentingViewController != nil);
    if (!isModal && self.presentingViewController != nil && self.navigationController == nil) {
        isModal = YES;
    }
    if (isModal) {
        UIButton *dismissBtn = [self pp_makeOrderDetailsNavigationButtonWithSystemName:@"xmark"
                                                                                weight:UIImageSymbolWeightBold
                                                                    accessibilityLabel:kLang(@"Close")
                                                                                action:@selector(pp_dismissTapped)];
        self.leadingNavigationButton = dismissBtn;
        self.navigationItem.leftBarButtonItem = [self pp_standaloneBarButtonItemWithCustomView:dismissBtn];
    }
    else
    {
        UIButton *backBtn = [self pp_makeOrderDetailsNavigationButtonWithSystemName:PPChevronName
                                                                             weight:UIImageSymbolWeightBold
                                                                 accessibilityLabel:kLang(@"Back")
                                                                             action:@selector(BackToMain)];
        self.leadingNavigationButton = backBtn;
        self.navigationItem.leftBarButtonItem = [self pp_standaloneBarButtonItemWithCustomView:backBtn];
    }
    [self pp_applyLeadingNavigationButtonStyle];

    UIButton *novaBtn = [self pp_makeNovaNavigationButton];
    self.novaNavigationButton = novaBtn;
    self.navigationItem.rightBarButtonItem = [self pp_standaloneBarButtonItemWithCustomView:novaBtn];
    [self pp_applyNovaNavigationButtonStyle];
}

- (UIBarButtonItem *)pp_standaloneBarButtonItemWithCustomView:(UIView *)customView
{
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithCustomView:customView];
    if (@available(iOS 26.0, *)) {
        if ([item respondsToSelector:@selector(setHidesSharedBackground:)]) {
            item.hidesSharedBackground = YES;
        }
        if ([item respondsToSelector:@selector(setSharesBackground:)]) {
            item.sharesBackground = NO;
        }
    }
    return item;
}

- (UIButton *)pp_createBaseOrderDetailsNavigationButton
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.adjustsImageWhenHighlighted = NO;
    button.showsTouchWhenHighlighted = NO;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    button.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    button.accessibilityTraits = UIAccessibilityTraitButton;

    if (button.imageView) {
        button.imageView.contentMode = UIViewContentModeScaleAspectFit;
        button.imageView.clipsToBounds = YES;
    }

    [button addTarget:self action:@selector(pp_novaNavigationButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [button addTarget:self action:@selector(pp_novaNavigationButtonTouchUp:) forControlEvents:UIControlEventTouchUpInside];
    [button addTarget:self action:@selector(pp_novaNavigationButtonTouchUp:) forControlEvents:UIControlEventTouchUpOutside];
    [button addTarget:self action:@selector(pp_novaNavigationButtonTouchUp:) forControlEvents:UIControlEventTouchCancel];
    [button addTarget:self action:@selector(pp_novaNavigationButtonTouchUp:) forControlEvents:UIControlEventTouchDragExit];

    [button setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [button setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [NSLayoutConstraint activateConstraints:@[
        [button.widthAnchor constraintEqualToConstant:44.0],
        [button.heightAnchor constraintEqualToConstant:44.0]
    ]];

    return button;
}

- (void)pp_applyOrderDetailsSurfaceStyleToButton:(UIButton *)button
{
    if (!button) {
        return;
    }
    button.backgroundColor = [UIColor ppSurfaceElevated];
    button.tintColor = [UIColor ppTextPrimary];
    [button pp_setBorderColor:[UIColor ppSurfaceBorder]];
    button.layer.borderWidth = 1.0;
    button.layer.masksToBounds = YES;
    button.layer.shadowOpacity = 0.0f;
    PPApplyContinuousCorners(button, 13.0);
}

- (UIButton *)pp_makeOrderDetailsNavigationButtonWithSystemName:(NSString *)symbolName
                                                         weight:(UIImageSymbolWeight)weight
                                             accessibilityLabel:(NSString *)accessibilityLabel
                                                         action:(SEL)action
{
    UIButton *button = [self pp_createBaseOrderDetailsNavigationButton];
    button.accessibilityLabel = accessibilityLabel;

    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *config =
            [UIImageSymbolConfiguration configurationWithPointSize:17.0
                                                            weight:weight
                                                             scale:UIImageSymbolScaleMedium];
        UIImage *icon = [[UIImage systemImageNamed:symbolName withConfiguration:config]
            imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        [button setImage:icon forState:UIControlStateNormal];
        [button setImage:icon forState:UIControlStateHighlighted];
    }

    if (action) {
        [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    }

    [self pp_applyOrderDetailsSurfaceStyleToButton:button];
    return button;
}

- (void)pp_applyLeadingNavigationButtonStyle
{
    [self pp_applyOrderDetailsSurfaceStyleToButton:self.leadingNavigationButton];
}

- (UIButton *)pp_makeNovaNavigationButton
{
    UIButton *button = [self pp_createBaseOrderDetailsNavigationButton];
    button.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    button.accessibilityLabel = kLang(@"nova_title");
    button.accessibilityHint = kLang(@"nova_subtitle");
    button.contentEdgeInsets = UIEdgeInsetsMake(7.0, 7.0, 7.0, 7.0);
    button.titleEdgeInsets = UIEdgeInsetsZero;
    button.imageEdgeInsets = UIEdgeInsetsZero;

    [button addTarget:self action:@selector(pp_novaButtonTapped) forControlEvents:UIControlEventTouchUpInside];
    [self pp_applyOrderDetailsSurfaceStyleToButton:button];
    return button;
}

- (UIImage *)pp_novaNavigationIcon
{
    UIImage *puryImage = [UIImage imageNamed:@"PuryV1"];
    if (puryImage) {
        return [puryImage imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    }
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *config =
            [UIImageSymbolConfiguration configurationWithPointSize:17.0
                                                            weight:UIImageSymbolWeightSemibold];
        UIImage *image = [UIImage systemImageNamed:@"sparkles" withConfiguration:config];
        return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    return nil;
}

- (void)pp_applyNovaNavigationButtonStyle
{
    UIButton *button = self.novaNavigationButton;
    if (!button) {
        return;
    }

    UIImage *icon = [self pp_novaNavigationIcon];
    [button setImage:icon forState:UIControlStateNormal];
    [button setImage:icon forState:UIControlStateHighlighted];
    [button setAttributedTitle:nil forState:UIControlStateNormal];
    [button setAttributedTitle:nil forState:UIControlStateHighlighted];
    [button setTitle:nil forState:UIControlStateNormal];
    [button setTitle:nil forState:UIControlStateHighlighted];
    [self pp_applyOrderDetailsSurfaceStyleToButton:button];
}

- (void)pp_novaButtonTapped
{
    [self.view endEditing:YES];
    [PPFunc triggerLightHaptic];
    [PPNovaChatViewController presentNovaFromViewController:self];
}

- (void)pp_novaNavigationButtonTouchDown:(UIButton *)button
{
    if (!button) {
        return;
    }
    if (UIAccessibilityIsReduceMotionEnabled()) {
        button.alpha = 0.78;
        return;
    }

    [UIView animateWithDuration:0.14
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                     animations:^{
        button.transform = CGAffineTransformMakeScale(0.96, 0.96);
        button.alpha = 0.85;
    } completion:nil];
}

- (void)pp_novaNavigationButtonTouchUp:(UIButton *)button
{
    if (!button) {
        return;
    }

    void (^updates)(void) = ^{
        button.transform = CGAffineTransformIdentity;
        button.alpha = 1.0;
    };

    if (UIAccessibilityIsReduceMotionEnabled()) {
        updates();
        return;
    }

    [UIView animateWithDuration:0.28
                          delay:0.0
         usingSpringWithDamping:0.78
          initialSpringVelocity:0.42
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                     animations:updates
                     completion:nil];
}

- (void)pp_dismissTapped
{
    [self.view endEditing:YES];
    if (self.navigationController.presentingViewController) {
        [self.navigationController dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

- (void)pp_dismissKeyboard
{
    [self.view endEditing:YES];
}

- (void)setupSearch
{
    UIView *container = [UIView new];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    container.backgroundColor = UIColor.ppBackground;

    UIView *chrome = [UIView new];
    chrome.translatesAutoresizingMaskIntoConstraints = NO;
    chrome.backgroundColor = UIColor.ppSurface;
    chrome.layer.cornerRadius = 18.0;
    chrome.layer.cornerCurve = kCACornerCurveContinuous;
    chrome.layer.borderWidth = 1.0;
    [chrome pp_setBorderColor:UIColor.ppSurfaceBorder];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"
                                                        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium]]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = UIColor.ppTextSecondary;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.isAccessibilityElement = NO;

    UITextField *field = [UITextField new];
    field.translatesAutoresizingMaskIntoConstraints = NO;
    field.delegate = self;
    field.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    field.textAlignment = NSTextAlignmentNatural;
    field.textColor = UIColor.ppTextPrimary;
    field.tintColor = UIColor.ppAccentText;
    field.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
                  scaledFontForFont:([GM MidFontWithSize:17] ?: [UIFont systemFontOfSize:17])
                  maximumPointSize:30.0];
    field.adjustsFontForContentSizeCategory = YES;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.returnKeyType = UIReturnKeySearch;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeDefault;
    NSString *placeholder = [self pp_modernSearchPlaceholderText];
    field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder ?: @""
                                                                 attributes:@{NSForegroundColorAttributeName:UIColor.ppTextSecondary}];
    field.accessibilityLabel = placeholder;
    field.accessibilityHint = kLang(@"a11y_search_field_hint");
    field.accessibilityIdentifier = @"pp.search.query";
    [field addTarget:self action:@selector(searchTextFieldEditingChanged:) forControlEvents:UIControlEventEditingChanged];
    [field setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIButton *camera = [UIButton buttonWithType:UIButtonTypeSystem];
    camera.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *cameraConfig = [UIImageSymbolConfiguration configurationWithPointSize:23 weight:UIImageSymbolWeightMedium];
    [camera setImage:[UIImage systemImageNamed:@"camera.viewfinder" withConfiguration:cameraConfig] forState:UIControlStateNormal];
    camera.tintColor = UIColor.ppAccentText;
    camera.backgroundColor = [UIColor.ppAccentText colorWithAlphaComponent:0.075];
    camera.layer.cornerRadius = 12.0;
    camera.layer.cornerCurve = kCACornerCurveContinuous;
    camera.layer.borderWidth = 1.0;
    [camera pp_setBorderColor:[UIColor.ppAccentText colorWithAlphaComponent:0.12]];
    camera.accessibilityLabel = kLang(@"ImageSearchButtonAccessibilityLabel");
    camera.accessibilityHint = kLang(@"ImageSearchButtonAccessibilityHint");
    camera.accessibilityIdentifier = @"pp.search.photo";
    [camera addTarget:self action:@selector(didTapImageSearchButton) forControlEvents:UIControlEventTouchUpInside];
    [camera addTarget:self action:@selector(pp_imageSearchButtonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [camera addTarget:self action:@selector(pp_imageSearchButtonTouchUp:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    UIView *divider = [UIView new];
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    divider.backgroundColor = UIColor.ppSurfaceBorder;
    divider.userInteractionEnabled = NO;
    [chrome addSubview:icon];
    [chrome addSubview:field];
    [chrome addSubview:divider];
    [chrome addSubview:camera];
    [container addSubview:chrome];
    [self.view addSubview:container];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [container.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [container.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [container.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [chrome.topAnchor constraintEqualToAnchor:container.topAnchor constant:8],
        [chrome.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:kPPSearchHorizontalInset],
        [chrome.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-kPPSearchHorizontalInset],
        [chrome.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-8],
        [chrome.heightAnchor constraintGreaterThanOrEqualToConstant:kPPSearchControlHeight],
        [icon.leadingAnchor constraintEqualToAnchor:chrome.leadingAnchor constant:14],
        [icon.centerYAnchor constraintEqualToAnchor:chrome.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:22],
        [icon.heightAnchor constraintEqualToConstant:22],
        [field.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:10],
        [field.trailingAnchor constraintEqualToAnchor:divider.leadingAnchor constant:-8],
        [field.topAnchor constraintEqualToAnchor:chrome.topAnchor constant:8],
        [field.bottomAnchor constraintEqualToAnchor:chrome.bottomAnchor constant:-8],
        [divider.trailingAnchor constraintEqualToAnchor:camera.leadingAnchor],
        [divider.centerYAnchor constraintEqualToAnchor:chrome.centerYAnchor],
        [divider.widthAnchor constraintEqualToConstant:1],
        [divider.heightAnchor constraintEqualToConstant:26],
        [camera.trailingAnchor constraintEqualToAnchor:chrome.trailingAnchor constant:-4],
        [camera.centerYAnchor constraintEqualToAnchor:chrome.centerYAnchor],
        [camera.widthAnchor constraintEqualToConstant:44],
        [camera.heightAnchor constraintEqualToConstant:44]
    ]];
    self.searchBarContainerView = container;
    self.searchFieldChromeView = chrome;
    self.searchFieldIconView = icon;
    self.searchTextField = field;
    self.imageSearchButton = camera;
}

- (UIColor *)pp_imageSearchSymbolColor
{
    return AppPrimaryClr ?: [UIColor colorWithRed:1.0 green:0.22 blue:0.42 alpha:1.0];
}

- (UIImageSymbolConfiguration *)pp_imageSearchCameraSymbolConfigurationWithPointSize:(CGFloat)pointSize
                                                                              weight:(UIImageSymbolWeight)weight
{
    UIImageSymbolConfiguration *configuration =
        [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:weight];
    UIColor *symbolColor = [self pp_imageSearchSymbolColor];

    if (@available(iOS 15.0, *)) {
        UIImageSymbolConfiguration *hierarchical =
            [UIImageSymbolConfiguration configurationWithHierarchicalColor:symbolColor];
        configuration = [configuration configurationByApplyingConfiguration:hierarchical];
    }

    if (@available(iOS 26.0, *)) {
        UIImageSymbolConfiguration *gradient =
            [UIImageSymbolConfiguration configurationWithColorRenderingMode:UIImageSymbolColorRenderingModeGradient];
        configuration = [configuration configurationByApplyingConfiguration:gradient];
    }

    return configuration;
}

- (UIImage *)pp_imageSearchCameraSymbolWithConfiguration:(UIImageSymbolConfiguration *)configuration
{
    UIImage *image = [UIImage systemImageNamed:@"camera.viewfinder" withConfiguration:configuration];
    return image ?: [UIImage systemImageNamed:@"camera.fill" withConfiguration:configuration];
}

- (void)pp_applyImageSearchButtonSymbolEffectIfAvailable:(UIButton *)button
{
    // No idle symbol effects in a search control.
    (void)button;
}

- (BOOL)pp_heroUsesDarkSurface
{
    if (@available(iOS 13.0, *)) {
        return self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    return NO;
}

- (UIColor *)pp_heroPrimaryTextColor
{
    return [self pp_heroUsesDarkSurface]
    ? [UIColor colorWithWhite:0.96 alpha:1.0]
    : (AppPrimaryTextClr ?: UIColor.labelColor);
}

- (UIColor *)pp_heroSecondaryTextColor
{
    return [self pp_heroUsesDarkSurface]
    ? [UIColor colorWithWhite:0.78 alpha:1.0]
    : ([AppSecondaryTextClr colorWithAlphaComponent:0.78] ?: UIColor.secondaryLabelColor);
}

- (UIColor *)pp_heroPanelBackgroundColor
{
    return [self pp_heroUsesDarkSurface]
    ? [UIColor colorWithWhite:1.0 alpha:0.055]
    : [UIColor colorWithWhite:1.0 alpha:0.74];
}

- (UIColor *)pp_heroPanelBorderColor
{
    return [self pp_heroUsesDarkSurface]
    ? [UIColor colorWithWhite:1.0 alpha:0.09]
    : [UIColor colorWithWhite:0.0 alpha:0.055];
}

- (void)pp_applyPremiumHeroBackgroundStyle
{
    [self.searchFieldChromeView pp_setBorderColor:(self.searchTextField.isFirstResponder
                                                  ? UIColor.ppAccentText : UIColor.ppSurfaceBorder)];
}

- (void)setupHeroHeader
{
    // A single persistent scope rail, with measured counts rather than
    // decorative pills. At large text sizes it scrolls instead of shrinking.
    UIView *header = [UIView new];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.backgroundColor = UIColor.ppBackground;
    header.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UIScrollView *scroller = [UIScrollView new];
    scroller.translatesAutoresizingMaskIntoConstraints = NO;
    scroller.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    scroller.showsHorizontalScrollIndicator = NO;
    scroller.scrollEnabled = YES;
    scroller.alwaysBounceHorizontal = YES;
    scroller.directionalLockEnabled = YES;
    scroller.delaysContentTouches = NO;
    scroller.panGestureRecognizer.delegate = self;
    scroller.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    UIStackView *rail = [[UIStackView alloc] init];
    rail.translatesAutoresizingMaskIntoConstraints = NO;
    rail.axis = UILayoutConstraintAxisHorizontal;
    rail.alignment = UIStackViewAlignmentFill;
    rail.distribution = UIStackViewDistributionFill;
    rail.spacing = 7;
    rail.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    [scroller addSubview:rail];

    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    for (NSDictionary *descriptor in [self pp_searchSegmentDescriptors]) {
        PPSearchSegment segment = (PPSearchSegment)[descriptor[@"segment"] integerValue];
        UIButton *button = [self pp_makeSegmentBadgeButtonWithTitle:descriptor[@"title"]
                                                           iconName:descriptor[@"icon"] segment:segment];
        [rail addArrangedSubview:button];
        [buttons addObject:button];
    }

    UIView *seam = [UIView new];
    seam.translatesAutoresizingMaskIntoConstraints = NO;
    seam.backgroundColor = UIColor.ppSurfaceBorder;
    seam.userInteractionEnabled = NO;
    UILabel *status = [UILabel new];
    status.translatesAutoresizingMaskIntoConstraints = NO;
    status.textColor = UIColor.ppTextSecondary;
    status.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
                   scaledFontForFont:([GM MidFontWithSize:15] ?: [UIFont systemFontOfSize:15])];
    status.adjustsFontForContentSizeCategory = YES;
    status.textAlignment = NSTextAlignmentNatural;
    status.numberOfLines = 0;
    status.accessibilityIdentifier = @"pp.search.status";
    status.accessibilityTraits = UIAccessibilityTraitStaticText;
    // The seam becomes an indeterminate activity track while work is active.
    // Its moving segment represents activity, never fabricated completion.
    UIView *track = [UIView new];
    track.translatesAutoresizingMaskIntoConstraints = NO;
    track.clipsToBounds = YES;
    track.backgroundColor = UIColor.ppSurfaceBorder;
    track.userInteractionEnabled = NO;
    track.isAccessibilityElement = NO;
    track.layer.cornerRadius = 1.5;
    CALayer *segment = [CALayer layer];
    segment.cornerRadius = 1.5;
    segment.hidden = YES;
    [track.layer addSublayer:segment];
    self.searchProgressTrack = track;
    self.searchProgressSegment = segment;
    UIButton *retry = [UIButton buttonWithType:UIButtonTypeSystem];
    [retry setTitle:kLang(@"SearchUniversalRetrySources") forState:UIControlStateNormal];
    retry.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
                            scaledFontForFont:([GM boldFontWithSize:15] ?: [UIFont boldSystemFontOfSize:15])];
    retry.titleLabel.adjustsFontForContentSizeCategory = YES;
    retry.titleLabel.numberOfLines = 0;
    [retry setTitleColor:UIColor.ppAccentText forState:UIControlStateNormal];
    retry.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    retry.accessibilityIdentifier = @"pp.search.retrySources";
    [retry addTarget:self action:@selector(pp_retryIncompleteSearchSources) forControlEvents:UIControlEventTouchUpInside];
    NSLayoutConstraint *retryHeight = [retry.heightAnchor constraintGreaterThanOrEqualToConstant:44];
    retryHeight.priority = 999;
    retryHeight.active = YES;
    retry.hidden = YES;
    self.searchSourceRetryButton = retry;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[scroller,seam,track,status,retry]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 4;
    [header addSubview:stack];
    [self.view addSubview:header];

    NSLayoutConstraint *equalWidth = [rail.widthAnchor constraintEqualToAnchor:scroller.frameLayoutGuide.widthAnchor];
    equalWidth.priority = UILayoutPriorityDefaultHigh;
    NSLayoutConstraint *trackHeight = [track.heightAnchor constraintEqualToConstant:3];
    trackHeight.priority = 999; // UIStackView may collapse a hidden track.
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.searchBarContainerView.bottomAnchor],
        [header.leadingAnchor constraintEqualToAnchor:self.searchBarContainerView.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:self.searchBarContainerView.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:header.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:kPPSearchHorizontalInset],
        [stack.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-kPPSearchHorizontalInset],
        [stack.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-4],
        [seam.heightAnchor constraintEqualToConstant:1.0 / MAX(UIScreen.mainScreen.scale,1)],
        trackHeight,
        [rail.topAnchor constraintEqualToAnchor:scroller.contentLayoutGuide.topAnchor],
        [rail.bottomAnchor constraintEqualToAnchor:scroller.contentLayoutGuide.bottomAnchor],
        [rail.leadingAnchor constraintEqualToAnchor:scroller.contentLayoutGuide.leadingAnchor],
        [rail.trailingAnchor constraintEqualToAnchor:scroller.contentLayoutGuide.trailingAnchor],
        [rail.heightAnchor constraintEqualToAnchor:scroller.frameLayoutGuide.heightAnchor],
        [rail.widthAnchor constraintGreaterThanOrEqualToAnchor:scroller.frameLayoutGuide.widthAnchor],
        [scroller.heightAnchor constraintGreaterThanOrEqualToConstant:48],
        equalWidth
    ]];
    self.heroCardView = header; // Compatibility anchor for existing collection layout.
    self.segmentScrollView = scroller;
    self.segmentButtonsStackView = rail;
    self.segmentButtons = buttons.copy;
    self.heroTitleLabel = status;
    [self pp_applyPremiumHeroBackgroundStyle];
}

- (void)setupCollectionView
{
    PPPinterestLayout *layout = [[PPPinterestLayout alloc] init];
    layout.delegate = self;
    layout.columnCount = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) ? 1 : 0;
    layout.minimumInteritemSpacing = kPPSearchInteritemSpacing;
    layout.minimumLineSpacing = kPPSearchLineSpacing;
    layout.spacing = kPPSearchInteritemSpacing;
    layout.sectionInset = UIEdgeInsetsMake(0, kPPSearchHorizontalInset, 16, kPPSearchHorizontalInset);
    self.pinterestLayout = layout;
    UICollectionView *collection = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    collection.backgroundColor = UIColor.ppBackground;
    collection.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    collection.alwaysBounceVertical = YES;
    collection.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    collection.delegate = self;
    collection.translatesAutoresizingMaskIntoConstraints = NO;
    collection.accessibilityIdentifier = @"pp.search.results";
    self.collectionView = collection;
    [PPUniversalCell pp_registerInCollectionView:collection];
    [self.view addSubview:collection];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutYAxisAnchor *bottom = safe.bottomAnchor;
    if (@available(iOS 15.0, *)) bottom = self.view.keyboardLayoutGuide.topAnchor;
    NSLayoutConstraint *bottomConstraint = [collection.bottomAnchor constraintEqualToAnchor:bottom];
    bottomConstraint.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [collection.topAnchor constraintEqualToAnchor:self.heroCardView.bottomAnchor constant:8],
        [collection.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [collection.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [collection.heightAnchor constraintGreaterThanOrEqualToConstant:0],
        bottomConstraint
    ]];
}

- (void)setupBottomSearchFade
{
    // No bottom overlay: collection content ends at the keyboard/safe area.
}

- (void)pp_updateBottomSearchFadeLayer
{
    if (!self.bottomSearchFadeLayer || !self.bottomSearchFadeView) {
        return;
    }

    UIColor *backgroundColor = AppBackgroundClr ?: self.view.backgroundColor ?: UIColor.systemBackgroundColor;
    if (@available(iOS 13.0, *)) {
        backgroundColor = [backgroundColor resolvedColorWithTraitCollection:self.traitCollection];
    }

    self.bottomSearchFadeLayer.frame = self.bottomSearchFadeView.bounds;
    self.bottomSearchFadeLayer.colors = @[
        (id)[backgroundColor colorWithAlphaComponent:0.0].CGColor,
        (id)[backgroundColor colorWithAlphaComponent:0.76].CGColor,
        (id)[backgroundColor colorWithAlphaComponent:1.0].CGColor
    ];
}

- (void)pp_updateSearchLayering
{
    // The header, results and recovery views occupy separate layout regions.
    if (self.imageSearchLoadingVisible && self.imageSearchLoadingView.superview == self.view) {
        [self.view bringSubviewToFront:self.imageSearchLoadingView];
    }
}

- (void)setupDataSource
{
    if (self.collectionView) {
        [PPUniversalCell pp_registerInCollectionView:self.collectionView];
    }

    __weak typeof(self) weakSelf = self;
    self.dataSource = [[UICollectionViewDiffableDataSource alloc]
                       initWithCollectionView:self.collectionView
                       cellProvider:^UICollectionViewCell * _Nullable(UICollectionView *collectionView,
                                                                      NSIndexPath *indexPath,
                                                                      PPUniversalCellViewModel *viewModel) {
        __strong typeof(weakSelf) self = weakSelf;
        PPUniversalCell *cell = (PPUniversalCell *)[PPUniversalCell pp_dequeueFromCollectionView:collectionView indexPath:indexPath];
        viewModel.indexPath = indexPath;
        cell.showsSubtitle = YES;
        [cell applyViewModel:viewModel
                     context:viewModel.modelContext
                  layoutMode:PPCellLayoutModePinterest
                discountMode:PPDiscountStylePlain
                  imageLoader:^(UIImageView *iv,
                                NSString *url,
                                UIImage *placeholder,
                                UIView *card) {
            iv.image = placeholder ?: [UIImage imageNamed:@"placeholder"];
            [[PPImageLoaderManager shared]
             setImageOnImageView:iv
                             url:url
                      placeholder:placeholder
                 transitionStyle:PPImageTransitionStyleNone
                        complation:nil];
        }];
        [cell setDelegate:self];
        return cell;
    }];

    [self applyResultsAnimated:NO];
}

- (void)setupSearchSegment
{
    self.selectedSearchSegment = PPSearchSegmentAll;
    [self pp_hideAllBadges];
    [self pp_updateSegmentButtonsSelectionAnimated:NO];
}

- (void)setupEmptyState
{
    // Idle discovery and empty/recovery share one scrollable, accessible
    // surface. Nothing claims these examples are popular or in stock.
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.backgroundColor = UIColor.ppBackground;
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    scroll.hidden = YES;
    scroll.accessibilityIdentifier = @"pp.search.recovery";
    UIStackView *content = [[UIStackView alloc] init];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.axis = UILayoutConstraintAxisVertical;
    content.alignment = UIStackViewAlignmentFill;
    content.spacing = 10;
    UILabel *title = [UILabel new];
    title.numberOfLines = 0;
    title.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle1]
                  scaledFontForFont:([GM boldFontWithSize:27] ?: [UIFont boldSystemFontOfSize:27])];
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = UIColor.ppTextPrimary;
    title.textAlignment = NSTextAlignmentNatural;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel *subtitle = [UILabel new];
    subtitle.numberOfLines = 0;
    subtitle.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
                     scaledFontForFont:([GM MidFontWithSize:16] ?: [UIFont systemFontOfSize:16])];
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = UIColor.ppTextSecondary;
    subtitle.textAlignment = NSTextAlignmentNatural;
    [content addArrangedSubview:title];
    [content addArrangedSubview:subtitle];
    [content setCustomSpacing:24 afterView:subtitle];

    UIStackView *actions = [[UIStackView alloc] init];
    actions.axis = UILayoutConstraintAxisVertical;
    actions.alignment = UIStackViewAlignmentFill;
    actions.spacing = 8;
    UILabel *examples = [UILabel new];
    examples.text = kLang(@"SearchDockExamples");
    examples.textColor = UIColor.ppTextSecondary;
    examples.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote]
                     scaledFontForFont:([GM MidFontWithSize:14] ?: [UIFont systemFontOfSize:14])];
    examples.adjustsFontForContentSizeCategory = YES;
    examples.numberOfLines = 0;
    examples.accessibilityTraits = UIAccessibilityTraitHeader;
    [actions addArrangedSubview:examples];
    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    for (NSInteger index=0; index<3; index++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.tag = index;
        button.tintColor = UIColor.ppTextPrimary;
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
        button.contentEdgeInsets = UIEdgeInsetsMake(10, 14, 10, 14);
        button.backgroundColor = UIColor.ppSurface;
        button.layer.cornerRadius = 10;
        button.layer.cornerCurve = kCACornerCurveContinuous;
        button.layer.borderWidth = 1;
        [button pp_setBorderColor:UIColor.ppSurfaceBorder];
        button.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
                                  scaledFontForFont:([GM MidFontWithSize:16] ?: [UIFont systemFontOfSize:16])];
        button.titleLabel.adjustsFontForContentSizeCategory = YES;
        button.titleLabel.numberOfLines = 0;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"pp.search.example.%ld",(long)index];
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;
        [button addTarget:self action:@selector(pp_searchExampleTapped:) forControlEvents:UIControlEventTouchUpInside];
        [actions addArrangedSubview:button];
        [buttons addObject:button];
    }
    [content addArrangedSubview:actions];
    UIButton *recovery = [UIButton buttonWithType:UIButtonTypeSystem];
    recovery.tintColor = UIColor.ppAccentText;
    recovery.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    recovery.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
                                scaledFontForFont:([GM boldFontWithSize:17] ?: [UIFont boldSystemFontOfSize:17])];
    recovery.titleLabel.adjustsFontForContentSizeCategory = YES;
    recovery.titleLabel.numberOfLines = 0;
    recovery.accessibilityIdentifier = @"pp.search.recoveryAction";
    [recovery.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [recovery addTarget:self action:@selector(pp_searchRecoveryTapped) forControlEvents:UIControlEventTouchUpInside];
    [content addArrangedSubview:recovery];

    [scroll addSubview:content];
    [self.view addSubview:scroll];
    UILayoutGuide *guide = scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.collectionView.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.collectionView.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.collectionView.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.collectionView.bottomAnchor],
        [content.topAnchor constraintEqualToAnchor:guide.topAnchor constant:24],
        [content.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:kPPSearchHorizontalInset],
        [content.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-kPPSearchHorizontalInset],
        [content.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor constant:-24],
        [content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-2*kPPSearchHorizontalInset]
    ]];
    self.emptyStateView = scroll;
    self.emptyTitleLabel = title;
    self.emptySubtitleLabel = subtitle;
    self.discoveryActionsStack = actions;
    self.discoveryButtons = buttons.copy;
    self.searchRecoveryButton = recovery;
}

- (void)pp_updateDiscoveryExamples
{
    NSArray<NSString *> *keys;
    switch (self.selectedSearchSegment) {
        case PPSearchSegmentAccessories: keys = @[@"SearchUniversalExampleCollar",@"SearchDockExampleLitter",@"SearchDockExampleToys"]; break;
        case PPSearchSegmentFood: keys = @[@"SearchDockExampleFood",@"SearchUniversalExampleDogFood",@"SearchUniversalExampleTreats"]; break;
        case PPSearchSegmentMedicines: keys = @[@"SearchUniversalExampleMedicine",@"SearchUniversalExampleVitamins",@"SearchUniversalExampleFlea"]; break;
        case PPSearchSegmentVeterinary: keys = @[@"SearchUniversalExampleVet",@"SearchUniversalExampleClinic",@"SearchUniversalExampleHomeVisit"]; break;
        case PPSearchSegmentServices: keys = @[@"SearchDockExampleGrooming",@"SearchDockExampleBoarding",@"SearchDockExampleTraining"]; break;
        case PPSearchSegmentAll: keys = @[@"SearchDockExampleFood",@"SearchDockExampleCats",@"SearchUniversalExampleVet"]; break;
        default: keys = @[@"SearchDockExampleCats",@"SearchDockExampleDogs",@"SearchDockExampleBirds"]; break;
    }
    NSMutableArray<NSString *> *queries = [NSMutableArray arrayWithCapacity:keys.count];
    for (NSUInteger index=0; index<keys.count; index++) {
        NSString *query = kLang(keys[index]) ?: @"";
        [queries addObject:query];
        UIButton *button = self.discoveryButtons[index];
        [button setTitle:query forState:UIControlStateNormal];
        button.accessibilityLabel = query;
    }
    self.discoveryQueries = queries.copy;
}

- (void)pp_searchExampleTapped:(UIButton *)button
{
    if (button.tag < 0 || (NSUInteger)button.tag >= self.discoveryQueries.count) return;
    self.searchTextField.text = self.discoveryQueries[(NSUInteger)button.tag];
    [self searchTextFieldEditingChanged:self.searchTextField];
    [self.searchTextField resignFirstResponder];
    [PPFunc triggerLightHaptic];
}

- (void)pp_searchRecoveryTapped
{
    if (self.imageSearchFailed || [self pp_isImageSearchMode]) {
        [self didTapImageSearchButton];
        return;
    }
    self.searchTextField.text = @"";
    [self resetSearchState];
    [self.searchTextField becomeFirstResponder];
}

- (void)setupImageSearchLoadingState
{
    UIView *host = [UIView new];
    host.translatesAutoresizingMaskIntoConstraints = NO;
    host.backgroundColor = UIColor.ppBackground;
    host.hidden = YES;
    host.userInteractionEnabled = NO;
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.color = UIColor.ppAccentText;
    spinner.hidesWhenStopped = YES;
    UILabel *title = [UILabel new];
    title.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline]
                  scaledFontForFont:([GM boldFontWithSize:18] ?: [UIFont boldSystemFontOfSize:18])];
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = UIColor.ppTextPrimary;
    title.numberOfLines = 0;
    title.textAlignment = NSTextAlignmentCenter;
    UILabel *subtitle = [UILabel new];
    subtitle.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
                     scaledFontForFont:([GM MidFontWithSize:15] ?: [UIFont systemFontOfSize:15])];
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = UIColor.ppTextSecondary;
    subtitle.numberOfLines = 0;
    subtitle.textAlignment = NSTextAlignmentCenter;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[spinner,title,subtitle]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 10;
    [host addSubview:stack];
    [self.view addSubview:host];
    [NSLayoutConstraint activateConstraints:@[
        [host.topAnchor constraintEqualToAnchor:self.collectionView.topAnchor],
        [host.leadingAnchor constraintEqualToAnchor:self.collectionView.leadingAnchor],
        [host.trailingAnchor constraintEqualToAnchor:self.collectionView.trailingAnchor],
        [host.bottomAnchor constraintEqualToAnchor:self.collectionView.bottomAnchor],
        [stack.topAnchor constraintEqualToAnchor:host.topAnchor constant:24],
        [stack.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-20]
    ]];
    self.imageSearchLoadingView = host;
    self.imageSearchLoadingActivityIndicator = spinner;
    self.imageSearchLoadingTitleLabel = title;
    self.imageSearchLoadingSubtitleLabel = subtitle;
}

#pragma mark - UITextFieldDelegate

- (void)searchTextFieldEditingChanged:(UITextField *)textField
{
    [[NovaAmbientAssistantCoordinator sharedCoordinator] userDidBeginTyping];
    [self pp_updateSearchPlaceholderVisibility];
    [self handleSearchQueryUpdateWithRawText:textField.text];
}

- (BOOL)textFieldShouldClear:(UITextField *)textField
{
    (void)textField;
    [self resetSearchState];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self pp_updateSearchPlaceholderVisibility];
        [self pp_updateSegmentButtonsSelectionAnimated:YES];
    });
    return YES;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    [textField resignFirstResponder];
    return YES;
}

- (void)textFieldDidBeginEditing:(UITextField *)textField
{
    (void)textField;
    [self setHeroCollapsed:YES animated:YES];
    [self pp_applyPremiumHeroBackgroundStyle];
    [[NovaAmbientAssistantCoordinator sharedCoordinator] searchDidFocus];
}

- (void)textFieldDidEndEditing:(UITextField *)textField
{
    (void)textField;
    [self pp_applyPremiumHeroBackgroundStyle];
    [[NovaAmbientAssistantCoordinator sharedCoordinator] searchDidBlur];
    if (self.lastQuery.length < kPPSearchMinimumQueryLength) {
        [self setHeroCollapsed:NO animated:YES];
    }
}

#pragma mark - Search Flow

- (void)warmUpSearchCacheIfNeeded
{
    // A query joins this same warm-up, rather than searching an empty cache
    // and mistaking an in-flight network request for zero matches.
    [[SearchCacheManager shared] warmUpCacheIfNeeded:nil];
}

- (void)pp_retryIncompleteSearchSources
{
    NSString *query = self.lastQuery;
    if (query.length < kPPSearchMinimumQueryLength || [self pp_isImageSearchMode] || self.isSearching) return;
    self.isSearching = YES;
    NSInteger retryRequestID = ++self.currentSearchRequestID;
    self.searchSourceRetryButton.hidden = YES;
    [self updateHeaderStateAnimated:NO];
    [self updateEmptyState];
    __weak typeof(self) weakSelf = self;
    [[SearchCacheManager shared] retryIncompleteCacheWithCompletion:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || retryRequestID != strongSelf.currentSearchRequestID ||
            ![strongSelf.lastQuery isEqualToString:query] || [strongSelf pp_isImageSearchMode]) return;
        [strongSelf executeSearchForQuery:query];
    }];
}

- (void)performSearchDebounced:(NSString *)query
{
    if (self.pendingDebounceBlock) {
        dispatch_block_cancel(self.pendingDebounceBlock);
        self.pendingDebounceBlock = nil;
    }

    __weak typeof(self) weakSelf = self;
    dispatch_block_t block = dispatch_block_create(0, ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf executeSearchForQuery:query];
    });

    self.pendingDebounceBlock = block;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kPPSearchDebounceDelay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(),
                   block);
}

- (void)handleSearchQueryUpdateWithRawText:(nullable NSString *)rawText
{
    NSString *query = [self normalizedQueryFromRawString:rawText];

    if (query.length < kPPSearchMinimumQueryLength) {
        [self resetSearchState];
        return;
    }

    BOOL reuseSkeletons = self.isSearching && ![self pp_isImageSearchMode] && self.lastQuery.length >= kPPSearchMinimumQueryLength;
    if ([self pp_isImageSearchMode]) {
        self.imageSearchRequestGeneration += 1;
        [self pp_clearImageSearchState];
        self.selectedSearchSegment = PPSearchSegmentAll;
        [self pp_hideAllBadges];
    }

    if ([query isEqualToString:self.lastQuery]) {
        return;
    }

    self.imageSearchFailed = NO;
    self.currentSearchRequestID += 1;
    self.lastQuery = query;
    self.allSearchResults = @[];
    [self.resultModelsByIdentity removeAllObjects];
    self.searchCachePartial = NO;
    [self pp_hideAllBadges];
    // Never show the previous query's results or counts under a new query.
    self.isSearching = YES;
    if (!reuseSkeletons) [self pp_showSkeletonCells];
    [self updateEmptyState];
    [self updateHeaderStateAnimated:NO];
    [self performSearchDebounced:query];
}

- (void)executeSearchForQuery:(NSString *)query
{
    if (query.length < kPPSearchMinimumQueryLength) {
        [self resetSearchState];
        return;
    }
    if (![self.lastQuery isEqualToString:query] || [self pp_isImageSearchMode]) return;
    [self pp_showSkeletonIfNeeded];
    NSInteger requestID = ++self.currentSearchRequestID;
    NSString *searchToken = [query copy];
    __weak typeof(self) weakSelf = self;
    [[SearchCacheManager shared] warmUpCacheIfNeeded:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || requestID != strongSelf.currentSearchRequestID ||
            ![strongSelf.lastQuery isEqualToString:searchToken]) return;
        NSArray *items = [[SearchCacheManager shared] cachedSearchableItems];
        BOOL partial = [SearchCacheManager shared].hasPartialResults;
        dispatch_async(strongSelf.searchQueue, ^{
            NSArray *rankedItems = [strongSelf rankedResultsFromItems:items query:searchToken];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (requestID != strongSelf.currentSearchRequestID ||
                    ![strongSelf.lastQuery isEqualToString:searchToken] ||
                    [strongSelf pp_isImageSearchMode]) return;
                strongSelf.allSearchResults = rankedItems ?: @[];
                strongSelf.searchCachePartial = partial;
                [strongSelf.resultModelsByIdentity removeAllObjects];
                [strongSelf updateSegmentBadgesWithItems:strongSelf.allSearchResults];
                [strongSelf applySegmentFilter];
                [strongSelf pp_hideSkeleton];
            });
        });
    }];
}

- (NSArray<id> *)rankedResultsFromItems:(NSArray<id> *)items query:(NSString *)query
{
    if (items.count == 0) {
        return items ?: @[];
    }

    NSString *normalizedQuery = [PPSearchHelper pp_normalizedSearchString:query];
    if (normalizedQuery.length == 0) {
        return @[];
    }

    NSMutableArray<PPSearchRankedResult *> *scoredItems =
        [NSMutableArray arrayWithCapacity:items.count];
    for (id obj in items) {
        // Exact and prefix title matches outrank matches in provider metadata.
        NSString *title = [self displayTitleForObject:obj];
        PPSearchScore score = [PPSearchHelper pp_scoreForText:title normalizedQuery:normalizedQuery];
        if (!score.matched || score.rank >= PPSearchRankFuzzy) {
            PPSearchScore metadataScore = [PPSearchHelper pp_scoreForText:[self searchableTextForObject:obj]
                                                        normalizedQuery:normalizedQuery];
            if (!score.matched || (metadataScore.matched && metadataScore.rank < score.rank)) score = metadataScore;
        }
        if (!score.matched) {
            continue;
        }

        PPSearchRankedResult *rankedResult = [PPSearchRankedResult new];
        rankedResult.object = obj;
        rankedResult.searchScore = score;
        rankedResult.displayTitle = [self displayTitleForObject:obj];
        rankedResult.stableIdentifier = [self stableIdentifierForObject:obj];
        [scoredItems addObject:rankedResult];
    }

    if (scoredItems.count <= 1) {
        NSMutableArray<id> *singleResult = [NSMutableArray arrayWithCapacity:scoredItems.count];
        for (PPSearchRankedResult *rankedResult in scoredItems) {
            if (rankedResult.object) {
                [singleResult addObject:rankedResult.object];
            }
        }
        return singleResult.copy;
    }

    [scoredItems sortUsingComparator:^NSComparisonResult(PPSearchRankedResult *result1,
                                                         PPSearchRankedResult *result2) {
        PPSearchScore score1 = result1.searchScore;
        PPSearchScore score2 = result2.searchScore;

        if (score1.rank < score2.rank) return NSOrderedAscending;
        if (score1.rank > score2.rank) return NSOrderedDescending;

        if (score1.sortScore < score2.sortScore) return NSOrderedAscending;
        if (score1.sortScore > score2.sortScore) return NSOrderedDescending;

        NSString *title1 = result1.displayTitle ?: @"";
        NSString *title2 = result2.displayTitle ?: @"";
        NSComparisonResult titleCompare = [title1 localizedCaseInsensitiveCompare:title2];
        if (titleCompare != NSOrderedSame) {
            return titleCompare;
        }

        NSString *identifier1 = result1.stableIdentifier ?: @"";
        NSString *identifier2 = result2.stableIdentifier ?: @"";
        return [identifier1 compare:identifier2];
    }];

    NSMutableArray<id> *sortedObjects = [NSMutableArray arrayWithCapacity:scoredItems.count];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (PPSearchRankedResult *rankedResult in scoredItems) {
        if (rankedResult.object && ![seen containsObject:rankedResult.stableIdentifier]) {
            [seen addObject:rankedResult.stableIdentifier];
            [sortedObjects addObject:rankedResult.object];
        }
    }

    return sortedObjects.copy;
}

- (NSString *)normalizedQueryFromRawString:(nullable NSString *)rawText
{
    if (![rawText isKindOfClass:NSString.class]) {
        return @"";
    }

    NSString *trimmed = [rawText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return trimmed ?: @"";
}

- (void)resetSearchState
{
    if (self.pendingDebounceBlock) {
        dispatch_block_cancel(self.pendingDebounceBlock);
        self.pendingDebounceBlock = nil;
    }

    self.currentSearchRequestID += 1;
    self.imageSearchRequestGeneration += 1;
    self.lastQuery = nil;
    self.imageSearchFailed = NO;
    [self pp_clearImageSearchState];
    self.allSearchResults = @[];
    self.results = @[];
    self.searchCachePartial = NO;
    // Preserve an explicitly chosen scope during typing, including one-letter queries.
    [self.resultModelsByIdentity removeAllObjects];
    [self pp_hideSkeleton];
    [self pp_hideAllBadges];
    [self applyResultsAnimated:NO];
    [self updateEmptyState];
    [self updateHeaderStateAnimated:YES];

    if (!self.searchTextField.isFirstResponder) {
        [self setHeroCollapsed:NO animated:YES];
    }
}

#pragma mark - Hero Collapse

- (void)setHeroCollapsed:(BOOL)collapsed animated:(BOOL)animated
{
    // Existing callers retain their intent; the new fixed header has no
    // expandable decorative region and never shifts the query field.
    self.isHeroCollapsed = collapsed;
    (void)animated;
    [self pp_applyPremiumHeroBackgroundStyle];
}

- (void)heroCollapseToggleTapped
{
    [self setHeroCollapsed:!self.isHeroCollapsed animated:YES];
    [PPFunc triggerLightHaptic];
}

#pragma mark - Segment Filtering

- (void)segmentBadgeTapped:(UIButton *)sender
{
    PPSearchSegment segment = (PPSearchSegment)sender.tag;
    if (segment < PPSearchSegmentAds || segment > PPSearchSegmentVeterinary) {
        segment = PPSearchSegmentAll;
    }

    if (self.selectedSearchSegment != segment) {
        self.selectedSearchSegment = segment;
        [self pp_updateSegmentButtonsSelectionAnimated:YES];
        if (!self.isSearching) [self applySegmentFilter];
        [[NovaAmbientAssistantCoordinator sharedCoordinator] categoryDidOpen:[self selectedSegmentTitle]];
    } else {
        [self pp_scrollSegmentButtonIntoView:sender animated:YES];
    }

    [PPFunc triggerLightHaptic];
}

- (void)applySegmentFilter
{
    if ([self pp_isImageSearchMode]) {
        [self pp_applyImageSearchSegmentFilterAnimated:YES];
        return;
    }

    NSInteger selectedIndex = self.selectedSearchSegment;
    if (selectedIndex < PPSearchSegmentAds || selectedIndex > PPSearchSegmentVeterinary) {
        selectedIndex = PPSearchSegmentAll;
    }

    NSMutableArray<id> *filteredItems = [NSMutableArray array];
    for (id obj in self.allSearchResults) {
        if ([self object:obj belongsToSegment:selectedIndex]) {
            [filteredItems addObject:obj];
        }
    }

    [self buildViewModelsFromResults:filteredItems];
}

- (BOOL)object:(id)obj belongsToSegment:(PPSearchSegment)segment
{
    switch (segment) {
        case PPSearchSegmentAll:
            return [obj isKindOfClass:PetAd.class] || [obj isKindOfClass:PetAccessory.class] ||
                   [obj isKindOfClass:ServiceModel.class] || [obj isKindOfClass:VetModel.class];
        case PPSearchSegmentAds:
            return [obj isKindOfClass:PetAd.class];
        case PPSearchSegmentServices:
            return [obj isKindOfClass:ServiceModel.class];
        case PPSearchSegmentVeterinary:
            return [obj isKindOfClass:VetModel.class];
        case PPSearchSegmentAccessories:
            return [obj isKindOfClass:PetAccessory.class] && ((PetAccessory *)obj).accessKindType == AccessTypeAccessory;
        case PPSearchSegmentFood:
            return [obj isKindOfClass:PetAccessory.class] && ((PetAccessory *)obj).accessKindType == AccessTypeFood;
        case PPSearchSegmentMedicines:
            return [obj isKindOfClass:PetAccessory.class] && ((PetAccessory *)obj).accessKindType == AccessTypePetMedicine;
    }
    return NO;
}

- (void)updateSegmentBadgesWithItems:(NSArray<id> *)items
{
    for (UIButton *button in self.segmentButtons) {
        NSInteger count = 0;
        for (id obj in items) {
            if ([self object:obj belongsToSegment:(PPSearchSegment)button.tag]) count++;
        }
        [self pp_updateBadge:[self pp_segmentCountLabelForButton:button] count:count];
    }
}

#pragma mark - View Models

- (void)buildViewModelsFromResults:(NSArray<id> *)results
{
    NSMutableArray<PPUniversalCellViewModel *> *viewModels = [NSMutableArray arrayWithCapacity:results.count];
    NSMutableSet<NSString *> *seenIdentifiers = [NSMutableSet setWithCapacity:results.count];

    for (id obj in results) {
        NSString *identifier = [self stableIdentifierForObject:obj];
        if (identifier.length > 0) {
            if ([seenIdentifiers containsObject:identifier]) {
                continue;
            }
            [seenIdentifiers addObject:identifier];
        }

        PPUniversalCellViewModel *viewModel = self.resultModelsByIdentity[identifier];
        if (!viewModel) {
            viewModel = [self viewModelForObject:obj];
            if (viewModel && identifier.length > 0) self.resultModelsByIdentity[identifier] = viewModel;
        }
        if (viewModel) [viewModels addObject:viewModel];
    }

    self.results = viewModels.copy;
    [self applyResultsAnimated:YES];
    [self updateEmptyState];
    [self updateHeaderStateAnimated:YES];
}

- (nullable PPUniversalCellViewModel *)viewModelForObject:(id)obj
{
    if ([obj isKindOfClass:PetAd.class]) {
        return [[PPUniversalCellViewModel alloc] initWithModel:obj context:PPCellForAds];
    }

    if ([obj isKindOfClass:ServiceModel.class]) {
        return [[PPUniversalCellViewModel alloc] initWithModel:obj context:PPCellForServices];
    }

    if ([obj isKindOfClass:VetModel.class]) {
        return [[PPUniversalCellViewModel alloc] initWithModel:obj context:PPCellForVets];
    }

    if ([obj isKindOfClass:PetAccessory.class]) {
        PetAccessory *product = obj;
        return [[PPUniversalCellViewModel alloc] initWithModel:obj
            context:(product.accessKindType == AccessTypeFood ? PPCellForFood : PPCellForMarket)];
    }

    return nil;
}

- (void)applyResultsAnimated:(BOOL)animated
{
    NSDiffableDataSourceSnapshot<NSNumber *, PPUniversalCellViewModel *> *snapshot = [NSDiffableDataSourceSnapshot new];
    [snapshot appendSectionsWithIdentifiers:@[@(PPSearchSectionResults)]];
    if (self.results.count > 0) {
        [snapshot appendItemsWithIdentifiers:self.results];
    }
    [self.dataSource applySnapshot:snapshot animatingDifferences:animated && !UIAccessibilityIsReduceMotionEnabled() && self.searchPresentationVisible];
}

#pragma mark - Helpers

- (void)updateHeaderStateAnimated:(BOOL)animated
{
    BOOL photo = [self pp_isImageSearchMode];
    BOOL hasQuery = self.lastQuery.length >= kPPSearchMinimumQueryLength;
    NSString *status = @"";
    if (self.isSearching || self.imageSearchLoadingVisible) {
        status = kLang(photo ? @"ImageSearchPreparing" : @"SearchHeroSearchingBadge");
    } else if (self.imageSearchFailed) {
        status = kLang(@"ImageSearchHeroBadge");
    } else if (photo || hasQuery) {
        NSString *count = [NSString stringWithFormat:kLang(@"SearchHeroResultsCountFormat"),(long)self.results.count];
        status = [NSString stringWithFormat:@"%@ · %@", photo ? kLang(@"ImageSearchHeroBadge") : [self selectedSegmentTitle],count];
    }
    BOOL partial = !photo && hasQuery && !self.isSearching && self.searchCachePartial;
    if (partial) status = [NSString stringWithFormat:@"%@ · %@", status, kLang(@"SearchUniversalPartialResults")];
    self.searchSourceRetryButton.hidden = !partial;
    self.heroTitleLabel.text = status;
    self.heroTitleLabel.hidden = status.length == 0;
    [self pp_updateSearchProgress];
    [self pp_updateSegmentButtonsSelectionAnimated:animated && !UIAccessibilityIsReduceMotionEnabled()];
}

- (void)pp_searchMotionSettingsChanged
{
    [self pp_updateSearchProgress];
}

- (void)pp_updateSearchProgress
{
    UIView *track = self.searchProgressTrack;
    CALayer *segment = self.searchProgressSegment;
    if (!track || !segment) return;
    BOOL loading = self.isSearching || self.imageSearchLoadingVisible;
    BOOL visible = loading && self.searchPresentationVisible && self.view.window != nil;
    if (track.hidden != !visible) track.hidden = !visible;
    CGFloat width = CGRectGetWidth(track.bounds);
    BOOL animate = visible && width > 0 &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        !UIAccessibilityIsReduceMotionEnabled();
    BOOL rtl = self.view.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat extent = MIN(width, MAX(24.0, width * 0.28));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    segment.backgroundColor = [UIColor.ppAccentText resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    segment.hidden = !visible;
    segment.bounds = CGRectMake(0, 0, extent, 3);
    segment.position = CGPointMake(rtl ? width - extent/2 : extent/2, 1.5);
    [CATransaction commit];
    if (!animate) {
        [segment removeAnimationForKey:@"pp.search.activity"];
        self.searchProgressWidth = 0;
        return;
    }
    if (fabs(self.searchProgressWidth-width)<0.5 && [segment animationForKey:@"pp.search.activity"]) return;
    [segment removeAnimationForKey:@"pp.search.activity"];
    self.searchProgressWidth = width;
    CABasicAnimation *sweep = [CABasicAnimation animationWithKeyPath:@"position.x"];
    sweep.fromValue = @(rtl ? width + extent/2 : -extent/2);
    sweep.toValue = @(rtl ? -extent/2 : width + extent/2);
    sweep.duration = 1.35;
    sweep.repeatCount = HUGE_VALF;
    sweep.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [segment addAnimation:sweep forKey:@"pp.search.activity"];
}

- (void)updateEmptyState
{
    BOOL photo = [self pp_isImageSearchMode];
    BOOL query = self.lastQuery.length >= kPPSearchMinimumQueryLength;
    BOOL loading = self.isSearching || self.imageSearchLoadingVisible;
    BOOL idle = !photo && !query && !loading && !self.imageSearchFailed;
    BOOL noResults = !loading && (photo || query) && self.results.count == 0;
    BOOL failed = !loading && self.imageSearchFailed;
    BOOL visible = idle || noResults || failed;
    self.discoveryActionsStack.hidden = !idle;
    self.searchRecoveryButton.hidden = idle || !visible;
    if (idle) {
        self.emptyTitleLabel.text = kLang(@"SearchDockIdleTitle");
        self.emptySubtitleLabel.text = kLang(@"SearchDockIdleSubtitle");
        [self pp_updateDiscoveryExamples];
    } else if (failed) {
        self.emptyTitleLabel.text = kLang(@"SearchDockPhotoErrorTitle");
        self.emptySubtitleLabel.text = kLang(@"ImageSearchError");
        [self.searchRecoveryButton setTitle:kLang(@"ImageSearchChoosePhoto") forState:UIControlStateNormal];
    } else if (noResults) {
        self.emptyTitleLabel.text = kLang(photo ? @"ImageSearchNoResultsTitle" : @"SearchNoResultsTitle");
        self.emptySubtitleLabel.text = kLang(photo ? @"ImageSearchNoResultsSubtitle" :
            (self.searchCachePartial ? @"SearchUniversalPartialResults" : @"SearchDockNoMatchesHint"));
        [self.searchRecoveryButton setTitle:kLang(photo ? @"ImageSearchSourceTitle" : @"SearchDockChangeQuery") forState:UIControlStateNormal];
    }
    self.collectionView.hidden = visible || (photo && loading);
    [self setEmptyStateVisible:visible animated:NO];
    if (noResults || failed) [[NovaAmbientAssistantCoordinator sharedCoordinator] emptyStateDidAppear];
}

- (NSString *)searchableTextForObject:(id)obj
{
    return [SearchCacheManager searchableTextForObject:obj];
}

- (NSString *)displayTitleForObject:(id)obj
{
    if ([obj isKindOfClass:PetAd.class]) {
        return ((PetAd *)obj).adTitle ?: @"";
    }

    if ([obj isKindOfClass:PetAccessory.class]) {
        return ((PetAccessory *)obj).name ?: @"";
    }

    if ([obj isKindOfClass:ServiceModel.class]) {
        return ((ServiceModel *)obj).title ?: @"";
    }
    if ([obj isKindOfClass:VetModel.class]) return ((VetModel *)obj).title ?: @"";
    return @"";
}

- (NSString *)stableIdentifierForObject:(id)obj
{
    NSString *identifier = nil;
    if ([obj isKindOfClass:PetAd.class]) identifier = ((PetAd *)obj).adID;
    else if ([obj isKindOfClass:PetAccessory.class]) identifier = ((PetAccessory *)obj).accessoryID;
    else if ([obj isKindOfClass:ServiceModel.class]) identifier = ((ServiceModel *)obj).serviceID;
    else if ([obj isKindOfClass:VetModel.class]) identifier = ((VetModel *)obj).vetID;
    return [NSString stringWithFormat:@"%@:%@", NSStringFromClass([obj class]),
            identifier.length > 0 ? identifier : [NSString stringWithFormat:@"%p", obj]];
}

- (UILabel *)makeHeroPillLabel
{
    PPInsetLabel *label = [PPInsetLabel new];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.textInsets = UIEdgeInsetsMake(PPSpaceXS + 2.0, PPSpaceMD, PPSpaceXS + 2.0, PPSpaceMD);
    label.font = [GM MidFontWithSize:PPFontCaption1];
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = [self pp_heroSecondaryTextColor];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    label.backgroundColor = [self pp_heroPanelBackgroundColor];
    label.layer.cornerRadius = 14.0;
    label.layer.masksToBounds = YES;
    label.layer.borderWidth = 0.5;
    [label pp_setBorderColor:[self pp_heroPanelBorderColor]];
    [NSLayoutConstraint activateConstraints:@[
        [label.heightAnchor constraintEqualToConstant:28.0]
    ]];
    return label;
}

- (UILabel *)makeBadgeLabel
{
    UILabel *label = [UILabel new];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1]
                  scaledFontForFont:([GM MidFontWithSize:12] ?: [UIFont systemFontOfSize:12])];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = UIColor.ppTextSecondary;
    label.textAlignment = NSTextAlignmentCenter;
    label.isAccessibilityElement = NO;
    label.text = @" ";
    label.alpha = 0;
    return label;
}

- (void)pp_hideAllBadges
{
    for (UIButton *button in self.segmentButtons) {
        UILabel *badge = [self pp_segmentCountLabelForButton:button];
        badge.text = @" ";
        badge.alpha = 0;
        button.accessibilityValue = nil;
    }
}

- (void)pp_updateBadge:(UILabel *)badge count:(NSInteger)count
{
    if (!badge) return;
    UIView *parent = badge.superview;
    while (parent && ![parent isKindOfClass:UIButton.class]) parent = parent.superview;
    UIButton *button = (UIButton *)parent;
    NSString *value = [NSNumberFormatter localizedStringFromNumber:@(count) numberStyle:NSNumberFormatterDecimalStyle];
    badge.text = value;
    badge.alpha = 1;
    button.accessibilityValue = value;
}

- (void)pp_showSkeletonIfNeeded
{
    if (self.isSearching) {
        return;
    }

    self.isSearching = YES;
    [self pp_showSkeletonCells];
    [self pp_startSearchLoadingAnimation];
    [self updateEmptyState];
    [self updateHeaderStateAnimated:YES];
}

- (void)pp_hideSkeleton
{
    self.isSearching = NO;
    [self pp_stopSearchLoadingAnimation];
    [self updateEmptyState];
    [self updateHeaderStateAnimated:YES];
}

- (void)pp_showSkeletonCells
{
    NSMutableArray<PPUniversalCellViewModel *> *skeletons = [NSMutableArray array];
    NSInteger count = 6;
    for (NSInteger i = 0; i < count; i++) {
        [skeletons addObject:[[PPUniversalCellViewModel alloc] initSkeleton]];
    }
    self.results = skeletons.copy;
    [self applyResultsAnimated:NO];
}

- (void)pp_startSearchLoadingAnimation
{
    // The inline status and existing skeleton cells provide feedback.
}

- (void)pp_stopSearchLoadingAnimation
{
    [self pp_stopSearchBarLoadingPulse];
    [self pp_stopHeroLoadingShimmer];
}

- (void)pp_startSearchBarLoadingPulse
{
    if (!self.searchFieldIconView || UIAccessibilityIsReduceMotionEnabled()) return;

    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
    pulse.fromValue = @0.6;
    pulse.toValue = @1.0;
    pulse.duration = 0.6;
    pulse.autoreverses = YES;
    pulse.repeatCount = 3;
    pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [self.searchFieldIconView.layer addAnimation:pulse forKey:@"pp.search.loading.icon"];

    CABasicAnimation *tint = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    tint.fromValue = @1.0;
    tint.toValue = @1.12;
    tint.duration = 0.6;
    tint.autoreverses = YES;
    tint.repeatCount = 3;
    [self.searchFieldIconView.layer addAnimation:tint forKey:@"pp.search.loading.scale"];
}

- (void)pp_stopSearchBarLoadingPulse
{
    [self.searchFieldIconView.layer removeAnimationForKey:@"pp.search.loading.icon"];
    [self.searchFieldIconView.layer removeAnimationForKey:@"pp.search.loading.scale"];
}

- (void)pp_startHeroLoadingShimmer
{
    // Search state is already communicated by the status text and results skeleton.
    [self pp_stopHeroLoadingShimmer];
}

- (void)pp_stopHeroLoadingShimmer
{
    CAGradientLayer *shimmer = objc_getAssociatedObject(self, @selector(pp_startHeroLoadingShimmer));
    if (shimmer) {
        [shimmer removeAllAnimations];
        [shimmer removeFromSuperlayer];
        objc_setAssociatedObject(self, @selector(pp_startHeroLoadingShimmer), nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

- (NSString *)selectedSegmentTitle
{
    for (NSDictionary *descriptor in [self pp_searchSegmentDescriptors]) {
        if ([descriptor[@"segment"] integerValue] == self.selectedSearchSegment) return descriptor[@"title"];
    }
    return kLang(@"All") ?: @"All";
}

- (UITextField *)pp_searchTextField
{
    return self.searchTextField;
}

- (NSString *)pp_modernSearchPlaceholderText
{
    NSString *modernText = kLang(@"SearchPlaceholderModern");
    if (modernText.length > 0) {
        return modernText;
    }
    return kLang(@"SearchPlaceholder");
}

- (void)pp_applySearchKeyboardManagerOverridesIfNeeded
{
    IQKeyboardManager *manager = [IQKeyboardManager sharedManager];
    if (!self.isOverridingIQKeyboardManager) {
        self.previousIQKeyboardManagerEnabled = manager.enable;
        self.previousIQKeyboardToolbarEnabled = manager.enableAutoToolbar;
        self.isOverridingIQKeyboardManager = YES;
    }

    manager.enable = NO;
    manager.enableAutoToolbar = NO;
}

- (void)pp_restoreSearchKeyboardManagerOverridesIfNeeded
{
    if (!self.isOverridingIQKeyboardManager) {
        return;
    }

    IQKeyboardManager *manager = [IQKeyboardManager sharedManager];
    manager.enable = self.previousIQKeyboardManagerEnabled;
    manager.enableAutoToolbar = self.previousIQKeyboardToolbarEnabled;
    self.isOverridingIQKeyboardManager = NO;
}

- (void)pp_schedulePendingSearchFieldFocusIfNeeded
{
    if (!self.pendingSearchFieldFocus) {
        return;
    }

    id<UIViewControllerTransitionCoordinator> coordinator = self.transitionCoordinator;
    if (!coordinator) {
        [self pp_activatePendingSearchFieldFocusIfPossible];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [coordinator animateAlongsideTransition:nil
                                 completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        [weakSelf pp_activatePendingSearchFieldFocusIfPossible];
    }];
}

- (void)pp_activatePendingSearchFieldFocusIfPossible
{
    if (!self.pendingSearchFieldFocus || !self.isViewLoaded || self.view.window == nil) {
        return;
    }

    UITextField *textField = [self pp_searchTextField];
    if (!textField || textField.isFirstResponder) {
        self.pendingSearchFieldFocus = (textField == nil);
        return;
    }

    if ([textField becomeFirstResponder]) {
        self.pendingSearchFieldFocus = NO;
    }
}

- (void)pp_updateSearchPlaceholderVisibility
{
    // UITextField owns its native attributed placeholder.
}

- (NSArray<NSDictionary<NSString *, id> *> *)pp_searchSegmentDescriptors
{
    return @[
        @{@"title": kLang(@"All") ?: @"All", @"icon": @"square.grid.2x2", @"segment": @(PPSearchSegmentAll)},
        @{@"title": kLang(@"Accessories") ?: @"Accessories", @"icon": @"shippingbox", @"segment": @(PPSearchSegmentAccessories)},
        @{@"title": kLang(@"Ads") ?: @"Ads", @"icon": @"pawprint", @"segment": @(PPSearchSegmentAds)},
        @{@"title": kLang(@"Food") ?: @"Food", @"icon": @"fork.knife", @"segment": @(PPSearchSegmentFood)},
        @{@"title": kLang(@"pet_care_medicines") ?: @"Medicines", @"icon": @"pills", @"segment": @(PPSearchSegmentMedicines)},
        @{@"title": kLang(@"SearchUniversalVeterinary") ?: @"Veterinary", @"icon": @"stethoscope", @"segment": @(PPSearchSegmentVeterinary)},
        @{@"title": kLang(@"services") ?: @"Services", @"icon": @"heart.text.square", @"segment": @(PPSearchSegmentServices)}
    ];
}

- (UIButton *)pp_makeSegmentBadgeButtonWithTitle:(NSString *)title
                                        iconName:(NSString *)iconName
                                         segment:(PPSearchSegment)segment
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.tag = segment;
    button.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UILabel *name = [UILabel new];
    name.tag = kPPSearchSegmentTitleTag;
    name.text = title ?: @"";
    name.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
                 scaledFontForFont:([GM boldFontWithSize:15] ?: [UIFont boldSystemFontOfSize:15])];
    name.adjustsFontForContentSizeCategory = YES;
    name.textColor = UIColor.ppTextPrimary;
    name.textAlignment = NSTextAlignmentCenter;
    name.numberOfLines = 1;
    [name setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [name setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    UILabel *count = [self makeBadgeLabel];
    count.tag = kPPSearchSegmentCountTag;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:iconName
        withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleSubheadline scale:UIImageSymbolScaleSmall]]];
    icon.tag = kPPSearchSegmentIconTag;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = UIColor.ppTextSecondary;
    icon.isAccessibilityElement = NO;
    [icon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *headline = [[UIStackView alloc] initWithArrangedSubviews:@[icon,name]];
    headline.axis = UILayoutConstraintAxisHorizontal;
    headline.alignment = UIStackViewAlignmentCenter;
    headline.spacing = 5;
    headline.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[headline,count]];
    labels.translatesAutoresizingMaskIntoConstraints = NO;
    labels.axis = UILayoutConstraintAxisVertical;
    labels.alignment = UIStackViewAlignmentCenter;
    labels.spacing = 2;
    labels.userInteractionEnabled = NO;
    UIView *indicator = [UIView new];
    indicator.translatesAutoresizingMaskIntoConstraints = NO;
    indicator.tag = kPPSearchScopeRailTag;
    indicator.backgroundColor = UIColor.ppAccentText;
    indicator.layer.cornerRadius = 1.5;
    indicator.alpha = 0;
    indicator.userInteractionEnabled = NO;
    [button addSubview:labels];
    [button addSubview:indicator];
    button.layer.cornerRadius = 14.0;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.layer.borderWidth = 0.0;
    button.layer.masksToBounds = YES;
    button.backgroundColor = UIColor.clearColor;
    [button pp_setBorderColor:UIColor.clearColor];
    [NSLayoutConstraint activateConstraints:@[
        [button.widthAnchor constraintGreaterThanOrEqualToConstant:64],
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [labels.topAnchor constraintGreaterThanOrEqualToAnchor:button.topAnchor constant:5],
        [labels.bottomAnchor constraintLessThanOrEqualToAnchor:button.bottomAnchor constant:-5],
        [labels.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [labels.centerXAnchor constraintEqualToAnchor:button.centerXAnchor],
        [labels.leadingAnchor constraintGreaterThanOrEqualToAnchor:button.leadingAnchor constant:12],
        [labels.trailingAnchor constraintLessThanOrEqualToAnchor:button.trailingAnchor constant:-12],
        [indicator.centerXAnchor constraintEqualToAnchor:button.centerXAnchor],
        [indicator.bottomAnchor constraintEqualToAnchor:button.bottomAnchor],
        [indicator.widthAnchor constraintEqualToAnchor:headline.widthAnchor],
        [indicator.heightAnchor constraintEqualToConstant:2]
    ]];
    button.isAccessibilityElement = YES;
    button.accessibilityLabel = title;
    button.accessibilityTraits = UIAccessibilityTraitButton;
    button.accessibilityIdentifier = [NSString stringWithFormat:@"pp.search.scope.%ld",(long)segment];
    [button addTarget:self action:@selector(segmentBadgeTapped:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UILabel *)pp_segmentCountLabelForButton:(UIButton *)button
{
    return (UILabel *)[button viewWithTag:kPPSearchSegmentCountTag];
}

- (UIImageView *)pp_segmentIconViewForButton:(UIButton *)button
{
    return (UIImageView *)[button viewWithTag:kPPSearchSegmentIconTag];
}

- (UILabel *)pp_segmentTitleLabelForButton:(UIButton *)button
{
    return (UILabel *)[button viewWithTag:kPPSearchSegmentTitleTag];
}

- (void)pp_segmentButtonTouchDown:(UIButton *)button
{
    if (UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }

    [UIView animateWithDuration:0.12
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        button.transform = CGAffineTransformMakeScale(0.975, 0.975);
    } completion:nil];
}

- (void)pp_segmentButtonTouchUp:(UIButton *)button
{
    if (UIAccessibilityIsReduceMotionEnabled()) {
        button.transform = CGAffineTransformIdentity;
        return;
    }

    [UIView animateWithDuration:0.22
                          delay:0.0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.24
                        options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        button.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)pp_updateSegmentButtonsSelectionAnimated:(BOOL)animated
{
    __block UIButton *selectedButton = nil;
    [self.segmentButtons enumerateObjectsUsingBlock:^(UIButton * _Nonnull button, __unused NSUInteger idx, __unused BOOL * _Nonnull stop) {
        PPSearchSegment segment = (PPSearchSegment)button.tag;
        BOOL isSelected = (segment == self.selectedSearchSegment);
        if (isSelected && selectedButton == nil) {
            selectedButton = button;
        }
        [self pp_applySegmentButton:button selected:isSelected animated:animated];
    }];

    // Only selection changes reveal a scope. Repeated status updates must not
    // pull the rail away while the user is browsing the other categories.
    if (selectedButton != nil && self.lastRevealedSegment != selectedButton.tag &&
        selectedButton.bounds.size.width > 0 && self.segmentScrollView.bounds.size.width > 0) {
        self.lastRevealedSegment = selectedButton.tag;
        [self pp_scrollSegmentButtonIntoView:selectedButton animated:animated];
    }
}

- (void)pp_applySegmentButton:(UIButton *)button selected:(BOOL)selected animated:(BOOL)animated
{
    UILabel *name = [self pp_segmentTitleLabelForButton:button];
    UIView *rail = [button viewWithTag:kPPSearchScopeRailTag];
    button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    UIImageView *icon = [self pp_segmentIconViewForButton:button];
    name.textColor = selected ? UIColor.ppAccentText : UIColor.ppTextSecondary;
    icon.tintColor = name.textColor;
    UIColor *selectedFill = [UIColor.ppAccentText colorWithAlphaComponent:0.10];
    void (^changes)(void) = ^{
        button.backgroundColor = selected ? selectedFill : UIColor.clearColor;
        [button pp_setBorderColor:UIColor.clearColor];
        button.layer.borderWidth = 0.0;
        rail.alpha = 0.0; // Selection is carried by the borderless capsule, not an underline.
    };
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) changes();
    else [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:changes completion:nil];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    if (self.segmentScrollView != nil &&
        gestureRecognizer == self.segmentScrollView.panGestureRecognizer) {
        CGPoint velocity = [(UIPanGestureRecognizer *)gestureRecognizer velocityInView:self.segmentScrollView];
        // Keep vertical page scrolling with the results collection; the rail
        // exclusively claims deliberate horizontal finger movement.
        return fabs(velocity.x) > fabs(velocity.y) * 1.15;
    }
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer
{
    if (self.segmentScrollView != nil &&
        (gestureRecognizer == self.segmentScrollView.panGestureRecognizer ||
         otherGestureRecognizer == self.segmentScrollView.panGestureRecognizer)) {
        // Do not let an enclosing horizontal swipe recognizer steal the rail.
        return YES;
    }
    return NO;
}

- (void)pp_scrollSegmentButtonIntoView:(UIButton *)button animated:(BOOL)animated
{
    if (button == nil || self.segmentScrollView == nil) {
        return;
    }

    CGRect buttonRect = [button convertRect:button.bounds toView:self.segmentScrollView];
    CGFloat horizontalInset = 18.0;
    CGRect targetRect = CGRectInset(buttonRect, -horizontalInset, 0.0);
    if (!CGRectContainsRect(self.segmentScrollView.bounds, buttonRect)) {
        [self.segmentScrollView scrollRectToVisible:targetRect animated:animated && !UIAccessibilityIsReduceMotionEnabled()];
    }
}

- (UIColor *)pp_scopeTintColorForSelectedSegment
{
    return [self pp_scopeTintColorForSegment:self.selectedSearchSegment];
}

- (UIColor *)pp_scopeTintColorForSegment:(PPSearchSegment)segment
{
    switch (segment) {
        case PPSearchSegmentServices:
            return [UIColor colorWithRed:0.34 green:0.66 blue:0.72 alpha:1.0];
        case PPSearchSegmentAccessories:
            return [UIColor colorWithRed:0.83 green:0.56 blue:0.28 alpha:1.0];
        case PPSearchSegmentAds:
        default:
            return AppPrimaryClr ?: [UIColor colorWithRed:0.72 green:0.22 blue:0.36 alpha:1.0];
    }
}

- (void)setLabel:(UILabel *)label text:(NSString *)text animated:(BOOL)animated
{
    NSString *safeText = text ?: @"";
    if ([label.text isEqualToString:safeText]) {
        return;
    }

    void (^changes)(void) = ^{
        label.text = safeText;
    };

    if (!animated) {
        changes();
        return;
    }

    [UIView transitionWithView:label
                      duration:0.22
                       options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionBeginFromCurrentState
                    animations:changes
                    completion:nil];
}

- (void)setPill:(UILabel *)pill hidden:(BOOL)hidden animated:(BOOL)animated
{
    if (pill.hidden == hidden && fabs(pill.alpha - (hidden ? 0.0 : 1.0)) < 0.01) {
        return;
    }

    void (^changes)(void) = ^{
        pill.hidden = NO;
        pill.alpha = hidden ? 0.0 : 1.0;
        pill.transform = hidden ? CGAffineTransformMakeScale(0.92, 0.92) : CGAffineTransformIdentity;
    };

    void (^completion)(BOOL) = ^(BOOL finished) {
        if (finished) {
            pill.hidden = hidden;
        }
    };

    if (!animated) {
        changes();
        completion(YES);
        return;
    }

    [UIView animateWithDuration:0.22
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                     animations:changes
                     completion:completion];
}

- (void)setEmptyStateVisible:(BOOL)visible animated:(BOOL)animated
{
    (void)animated;
    self.emptyStateView.hidden = !visible;
    self.emptyStateView.alpha = 1;
}

- (void)animateHeroIfNeeded
{
    self.didAnimateHero = YES;
    // Every action is present and interactive on the first frame.
}

- (void)updateBackdropForOffset:(CGFloat)offset
{
    (void)offset;
}

#pragma mark - PPPinterestLayoutDelegate

- (CGFloat)collectionView:(UICollectionView *)collectionView
                   layout:(PPPinterestLayout *)layout
 heightForItemAtIndexPath:(NSIndexPath *)indexPath
                withWidth:(CGFloat)width
{
    PPUniversalCellViewModel *item = [self.dataSource itemIdentifierForIndexPath:indexPath];
    if (!item) {
        NSArray<PPUniversalCellViewModel *> *items = self.dataSource.snapshot.itemIdentifiers;
        if (indexPath.item < items.count) {
            item = items[indexPath.item];
        }
    }
    if (!item && indexPath.item < self.results.count) {
        item = self.results[indexPath.item];
    }
    if (!item) {
        return MAX(130.0, width);
    }

    NSString *contentSizeCategory = self.traitCollection.preferredContentSizeCategory ?: UIContentSizeCategoryLarge;

    if (@available(iOS 16.0, *)) {
        if (item.modelContext == PPCellForServices) {
            CGFloat serviceHeight = [PPUniversalCardHostingCell serviceFittingHeightForViewModel:item
                                                                                        width:width
                                                                          contentSizeCategory:contentSizeCategory];
            return MAX(130.0, serviceHeight);
        } else {
            CGFloat discoveryHeight = [PPUniversalCardHostingCell discoveryFittingHeightForViewModel:item
                                                                                               width:width
                                                                                 contentSizeCategory:contentSizeCategory
                                                                                dataViewPresentation:NO];
            return MAX(130.0, discoveryHeight);
        }
    }

    return MAX(130.0, ceil(width * 1.35));
}

#pragma mark - UICollectionViewDelegateFlowLayout

- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)collectionViewLayout
  sizeForItemAtIndexPath:(NSIndexPath *)indexPath
{
    UIEdgeInsets sectionInset = UIEdgeInsetsMake(0.0,
                                                 kPPSearchHorizontalInset,
                                                 96.0,
                                                 kPPSearchHorizontalInset);
    CGFloat interitemSpacing = kPPSearchInteritemSpacing;
    if ([collectionViewLayout isKindOfClass:[PPPinterestLayout class]]) {
        PPPinterestLayout *pLayout = (PPPinterestLayout *)collectionViewLayout;
        sectionInset = pLayout.sectionInset;
        interitemSpacing = pLayout.minimumInteritemSpacing;
    } else if ([collectionViewLayout isKindOfClass:[UICollectionViewFlowLayout class]]) {
        UICollectionViewFlowLayout *flowLayout = (UICollectionViewFlowLayout *)collectionViewLayout;
        sectionInset = flowLayout.sectionInset;
        interitemSpacing = flowLayout.minimumInteritemSpacing;
    }

    CGFloat availableWidth = collectionView.bounds.size.width - sectionInset.left - sectionInset.right;
    NSUInteger columns = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) ? 1 : 2;
    CGFloat gridWidth = floor((availableWidth - interitemSpacing * (columns - 1)) / columns);
    CGFloat itemWidth = MAX(1.0, gridWidth);

    CGFloat itemHeight = [self collectionView:collectionView
                                       layout:(PPPinterestLayout *)collectionViewLayout
                     heightForItemAtIndexPath:indexPath
                                    withWidth:itemWidth];
    return CGSizeMake(itemWidth, itemHeight);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    [self updateBackdropForOffset:scrollView.contentOffset.y];
    if (scrollView == self.collectionView) {
        [[NovaAmbientAssistantCoordinator sharedCoordinator] userDidScroll];
    }
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate
{
    if (scrollView == self.collectionView && !decelerate) {
        [[NovaAmbientAssistantCoordinator sharedCoordinator] userDidStopScrolling];
    }
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView
{
    if (scrollView == self.collectionView) {
        [[NovaAmbientAssistantCoordinator sharedCoordinator] userDidStopScrolling];
    }
}

- (void)scrollViewDidEndScrollingAnimation:(UIScrollView *)scrollView
{
    if (scrollView == self.collectionView) {
        [[NovaAmbientAssistantCoordinator sharedCoordinator] userDidStopScrolling];
    }
}

#pragma mark - PPUniversalCellDelegate

- (void)PPUniversalCell_tapCard:(PPUniversalCellViewModel *)universalModel
{
    if (!universalModel || !universalModel.ModelObject) {
        NSLog(@"[Search][TapCard] payload is nil");
        return;
    }

    id object = universalModel.ModelObject;

    if ([object isKindOfClass:[NSDictionary class]]) {
        NSDictionary *ref = (NSDictionary *)object;
        NSString *kind = ref[@"kind"];
        NSString *docID = ref[@"docID"] ?: ref[@"id"];

        if (!kind || !docID) {
            NSLog(@"[Search][TapCard] invalid image search ref");
            return;
        }

        [PPHUD showIndeterminateIn:self.view
                              title:kLang(@"Loading")
                           subtitle:nil];
        __weak typeof(self) weakSelf = self;
        [self fetchFullDocumentForKind:kind documentID:docID completion:^(id fullObject) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            [PPHUD dismiss];

            if (fullObject) {
                [PPOverlayCoordinator pp_openDetailForObject:fullObject
                                                      fromVC:strongSelf
                                                  routingNav:nil];
            } else {
                [AppMgr showSnakBar:kLang(@"UnableToLoadDetails") withColor:nil andDuration:2.0 containerView:strongSelf.view];
            }
        }];
        return;
    }

    [PPOverlayCoordinator pp_openDetailForObject:universalModel.ModelObject
                                          fromVC:self
                                      routingNav:nil];
}

#pragma mark - Image Search

- (void)didTapImageSearchButton
{
    [self.view endEditing:YES];
    [self pp_imageSearchButtonTouchUp:self.imageSearchButton];
    [PPFunc triggerLightHaptic];
    [self pp_presentImageSearchSourceSheet];
}

- (void)pp_presentImageSearchSourceSheet
{
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:kLang(@"ImageSearchSourceTitle")
                                                                   message:kLang(@"ImageSearchSourceSubtitle")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    __weak typeof(self) weakSelf = self;
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        UIAlertAction *cameraAction = [UIAlertAction actionWithTitle:kLang(@"ImageSearchTakePhoto")
                                                               style:UIAlertActionStyleDefault
                                                             handler:^(__unused UIAlertAction *action) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf pp_openImageSearchCamera];
            });
        }];
        [sheet addAction:cameraAction];
    }

    UIAlertAction *libraryAction = [UIAlertAction actionWithTitle:kLang(@"ImageSearchChoosePhoto")
                                                            style:UIAlertActionStyleDefault
                                                          handler:^(__unused UIAlertAction *action) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf pp_openImageSearchPhotoLibrary];
        });
    }];
    [sheet addAction:libraryAction];

    UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:(kLang(@"cancel") ?: kLang(@"Cancel"))
                                                           style:UIAlertActionStyleCancel
                                                         handler:nil];
    [sheet addAction:cancelAction];

    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover) {
        popover.sourceView = self.imageSearchButton ?: self.view;
        popover.sourceRect = self.imageSearchButton ? self.imageSearchButton.bounds : self.view.bounds;
        popover.permittedArrowDirections = UIPopoverArrowDirectionAny;
    }

    [PPHomeHelper presentViewControllerSafely:sheet from:self animated:YES completion:nil];
}

- (void)pp_openImageSearchCamera
{
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        [AppMgr showSnakBar:kLang(@"ImageSearchCameraUnavailable")
                  withColor:nil
                andDuration:2.0
              containerView:self.view];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [PPPermissionHelper requestCameraPermissionFromViewController:self completion:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !granted) {
                return;
            }
            [strongSelf pp_presentImageSearchPickerWithSourceType:UIImagePickerControllerSourceTypeCamera];
        });
    }];
}

- (void)pp_openImageSearchPhotoLibrary
{
    if (@available(iOS 14.0, *)) {
        PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
        config.selectionLimit = 1;
        config.filter = [PHPickerFilter imagesFilter];
        PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
        picker.delegate = self;
        [PPHomeHelper presentViewControllerSafely:picker from:self animated:YES completion:nil];
        return;
    }

    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) {
        [AppMgr showSnakBar:kLang(@"ImageSearchPhotoLibraryUnavailable")
                  withColor:nil
                andDuration:2.0
              containerView:self.view];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [PPPermissionHelper requestPhotoLibraryPermissionFromViewController:self completion:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !granted) {
                return;
            }
            [strongSelf pp_presentImageSearchPickerWithSourceType:UIImagePickerControllerSourceTypePhotoLibrary];
        });
    }];
}

- (void)pp_presentImageSearchPickerWithSourceType:(UIImagePickerControllerSourceType)sourceType
{
    if (![UIImagePickerController isSourceTypeAvailable:sourceType]) {
        NSString *message = (sourceType == UIImagePickerControllerSourceTypeCamera)
            ? kLang(@"ImageSearchCameraUnavailable")
            : kLang(@"ImageSearchPhotoLibraryUnavailable");
        [AppMgr showSnakBar:message withColor:nil andDuration:2.0 containerView:self.view];
        return;
    }

    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.delegate = self;
    picker.sourceType = sourceType;
    picker.allowsEditing = NO;

    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        if (sourceType == UIImagePickerControllerSourceTypePhotoLibrary) {
            picker.modalPresentationStyle = UIModalPresentationPopover;
            UIPopoverPresentationController *popover = picker.popoverPresentationController;
            if (popover) {
                popover.sourceView = self.imageSearchButton ?: self.view;
                popover.sourceRect = self.imageSearchButton ? self.imageSearchButton.bounds : self.view.bounds;
                popover.permittedArrowDirections = UIPopoverArrowDirectionAny;
            }
        } else {
            picker.modalPresentationStyle = UIModalPresentationFullScreen;
        }
    } else {
        picker.modalPresentationStyle = UIModalPresentationFullScreen;
    }

    [PPHomeHelper presentViewControllerSafely:picker from:self animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
 didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey,id> *)info
{
    UIImage *image = info[UIImagePickerControllerEditedImage];
    if (![image isKindOfClass:UIImage.class]) {
        image = info[UIImagePickerControllerOriginalImage];
    }

    __weak typeof(self) weakSelf = self;
    [picker dismissViewControllerAnimated:YES completion:^{
        if (image) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            [strongSelf runDirectImageSearch:image];
        }
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    [picker dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - PHPickerViewControllerDelegate

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results API_AVAILABLE(ios(14.0))
{
    PHPickerResult *result = results.firstObject;
    if (!result) {
        [picker dismissViewControllerAnimated:YES completion:nil];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [result.itemProvider loadObjectOfClass:[UIImage class]
                         completionHandler:^(__kindof id<NSItemProviderReading> _Nullable object, NSError * _Nullable error) {
        UIImage *pickedImage = [object isKindOfClass:[UIImage class]] ? (UIImage *)object : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            [picker dismissViewControllerAnimated:YES completion:^{
                if (pickedImage) {
                    __strong typeof(weakSelf) strongSelf = weakSelf;
                    [strongSelf runDirectImageSearch:pickedImage];
                }
            }];
        });
    }];
}

- (nullable NSDictionary *)pp_dictionaryFromObject:(id)object
{
    return [object isKindOfClass:NSDictionary.class] ? (NSDictionary *)object : nil;
}

- (NSArray *)pp_arrayFromObject:(id)object
{
    return [object isKindOfClass:NSArray.class] ? (NSArray *)object : @[];
}

- (NSString *)pp_stringFromObject:(id)object
{
    NSString *string = @"";
    if ([object isKindOfClass:NSString.class]) {
        string = (NSString *)object;
    } else if ([object isKindOfClass:NSNumber.class]) {
        string = [(NSNumber *)object stringValue];
    }
    return [string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

- (NSNumber *)pp_numberFromObject:(id)object
{
    if ([object isKindOfClass:NSNumber.class]) {
        return (NSNumber *)object;
    }
    NSString *string = [self pp_stringFromObject:object];
    if (string.length == 0) {
        return nil;
    }

    static NSNumberFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [NSNumberFormatter new];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
    });

    NSNumber *number = [formatter numberFromString:string];
    if (number) {
        return number;
    }

    double raw = string.doubleValue;
    return raw > 0.0 ? @(raw) : nil;
}

- (NSString *)pp_firstStringInDictionary:(NSDictionary *)dictionary
                                    keys:(NSArray<NSString *> *)keys
{
    if (![dictionary isKindOfClass:NSDictionary.class]) {
        return @"";
    }
    for (NSString *key in keys) {
        NSString *value = [self pp_stringFromObject:dictionary[key]];
        if (value.length > 0) {
            return value;
        }
    }
    return @"";
}

- (NSNumber *)pp_firstNumberInDictionary:(NSDictionary *)dictionary
                                    keys:(NSArray<NSString *> *)keys
{
    if (![dictionary isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    for (NSString *key in keys) {
        NSNumber *number = [self pp_numberFromObject:dictionary[key]];
        if (number) {
            return number;
        }
    }
    return nil;
}

- (NSString *)pp_normalizedImageSearchKindFromDictionary:(NSDictionary *)dictionary
{
    NSString *rawKind = [self pp_firstStringInDictionary:dictionary
                                                    keys:@[@"kind", @"type", @"resultKind", @"collection"]];
    NSString *kind = [[rawKind.lowercaseString stringByReplacingOccurrencesOfString:@"-" withString:@"_"]
                      stringByReplacingOccurrencesOfString:@" " withString:@"_"];

    if (kind.length == 0) {
        NSNumber *accessKindType = [self pp_numberFromObject:dictionary[@"accessKindType"]];
        if (accessKindType) {
            return accessKindType.integerValue == 4 ? @"medicine" : @"product";
        }
    }

    if ([kind isEqualToString:@"food"]) return @"product";

    if ([kind isEqualToString:@"product"] ||
        [kind isEqualToString:@"products"] ||
        [kind isEqualToString:@"accessory"] ||
        [kind isEqualToString:@"accessories"] ||
        [kind isEqualToString:@"petaccessories"] ||
        [kind isEqualToString:@"petaccessory"]) {
        NSNumber *accessKindType = [self pp_numberFromObject:dictionary[@"accessKindType"]];
        return accessKindType.integerValue == 4 ? @"medicine" : @"product";
    }

    if ([kind isEqualToString:@"medicine"] || [kind isEqualToString:@"medicines"]) {
        return @"medicine";
    }

    if ([kind isEqualToString:@"pet_ad"] ||
        [kind isEqualToString:@"pet_ads"] ||
        [kind isEqualToString:@"petad"] ||
        [kind isEqualToString:@"pets"] ||
        [kind isEqualToString:@"pets_for_sale"]) {
        return @"pet_ad";
    }

    if ([kind isEqualToString:@"adoption"] ||
        [kind isEqualToString:@"adopt"] ||
        [kind isEqualToString:@"adopt_pets"] ||
        [kind isEqualToString:@"adoptpet"]) {
        return @"adoption";
    }

    return kind;
}

- (NSString *)pp_imageSearchIdentityForKind:(NSString *)kind
                                      docID:(NSString *)docID
{
    if (kind.length == 0 || docID.length == 0) {
        return @"";
    }
    return [NSString stringWithFormat:@"%@|%@", kind, docID];
}

- (NSArray<NSDictionary *> *)pp_normalizedImageSearchRefsFromArray:(NSArray *)refs
{
    NSMutableArray<NSDictionary *> *normalizedRefs = [NSMutableArray array];
    for (id object in refs) {
        NSDictionary *rawRef = [self pp_dictionaryFromObject:object];
        if (!rawRef) {
            continue;
        }

        NSString *kind = [self pp_normalizedImageSearchKindFromDictionary:rawRef];
        NSString *docID = [self pp_firstStringInDictionary:rawRef
                                                      keys:@[@"id", @"docID", @"documentID", @"objectID", @"itemID", @"itemId"]];
        if (kind.length == 0 || docID.length == 0) {
            continue;
        }

        NSMutableDictionary *ref = rawRef.mutableCopy ?: [NSMutableDictionary dictionary];
        ref[@"kind"] = kind;
        NSString *originalKind = [[self pp_firstStringInDictionary:rawRef keys:@[@"kind", @"type", @"resultKind", @"collection"]] lowercaseString];
        if ([originalKind isEqualToString:@"food"] && !ref[@"accessKindType"]) ref[@"accessKindType"] = @(AccessTypeFood);
        ref[@"id"] = docID;
        ref[@"docID"] = docID;
        [normalizedRefs addObject:ref.copy];
    }
    return normalizedRefs.copy;
}

- (NSArray<NSDictionary *> *)pp_imageSearchResultRefsFromResponse:(NSDictionary *)response
                                                         metadata:(NSDictionary *)metadata
                                                          results:(NSArray *)results
{
    NSArray *candidateRefs = [self pp_arrayFromObject:metadata[@"resultRefs"]];
    if (candidateRefs.count == 0) {
        candidateRefs = [self pp_arrayFromObject:response[@"resultRefs"]];
    }

    NSArray<NSDictionary *> *normalizedRefs = [self pp_normalizedImageSearchRefsFromArray:candidateRefs];
    if (normalizedRefs.count > 0) {
        return normalizedRefs;
    }

    return [self pp_normalizedImageSearchRefsFromArray:results];
}

- (NSDictionary<NSString *, NSDictionary *> *)pp_imageSearchLightResultsByIdentity:(NSArray *)results
{
    NSMutableDictionary<NSString *, NSDictionary *> *lookup = [NSMutableDictionary dictionary];
    for (id object in results) {
        NSDictionary *result = [self pp_dictionaryFromObject:object];
        if (!result) {
            continue;
        }
        NSString *kind = [self pp_normalizedImageSearchKindFromDictionary:result];
        NSString *docID = [self pp_firstStringInDictionary:result
                                                      keys:@[@"id", @"docID", @"documentID", @"objectID", @"itemID", @"itemId"]];
        NSString *identity = [self pp_imageSearchIdentityForKind:kind docID:docID];
        if (identity.length > 0 && !lookup[identity]) {
            lookup[identity] = result;
        }
    }
    return lookup.copy;
}

- (NSString *)pp_imageSearchMediaURLFromObject:(id)object
{
    NSString *string = [self pp_stringFromObject:object];
    if (string.length > 0) {
        return string;
    }

    NSDictionary *dictionary = [self pp_dictionaryFromObject:object];
    if (dictionary) {
        NSString *mediaType = [[self pp_firstStringInDictionary:dictionary
                                                           keys:@[@"media_type", @"mediaType", @"type", @"mimeType", @"contentType"]] lowercaseString];
        NSString *thumbnail = [self pp_firstStringInDictionary:dictionary
                                                          keys:@[@"thumbnail_url", @"thumbnailURL", @"thumbnailUrl", @"thumbURL", @"coverURL", @"coverUrl"]];
        NSString *direct = [self pp_firstStringInDictionary:dictionary
                                                       keys:@[@"url", @"imageUrl", @"imageURL", @"downloadURL", @"downloadUrl", @"path"]];
        BOOL isVideo = [mediaType isEqualToString:@"video"] || [mediaType hasPrefix:@"video/"];
        return isVideo ? (thumbnail.length > 0 ? thumbnail : direct) : (direct.length > 0 ? direct : thumbnail);
    }

    NSArray *array = [self pp_arrayFromObject:object];
    for (id item in array) {
        NSString *url = [self pp_imageSearchMediaURLFromObject:item];
        if (url.length > 0) {
            return url;
        }
    }
    return @"";
}

- (NSDictionary *)pp_firstImageSearchMediaMetadataFromObject:(id)object
{
    NSDictionary *dictionary = [self pp_dictionaryFromObject:object];
    if (dictionary) {
        return dictionary;
    }

    NSArray *array = [self pp_arrayFromObject:object];
    for (id item in array) {
        NSDictionary *itemDictionary = [self pp_dictionaryFromObject:item];
        if (itemDictionary) {
            return itemDictionary;
        }
    }
    return nil;
}

- (NSDictionary *)pp_firstImageSearchMediaMetadataFromDictionary:(NSDictionary *)dictionary
{
    for (NSString *key in @[@"imageMeta", @"imageItems", @"imageItemsRaw", @"media", @"images", @"photos"]) {
        NSDictionary *metadata = [self pp_firstImageSearchMediaMetadataFromObject:dictionary[key]];
        if (metadata) {
            return metadata;
        }
    }
    return nil;
}

- (NSString *)pp_firstImageSearchImageURLFromDictionary:(NSDictionary *)dictionary
{
    NSString *direct = [self pp_firstStringInDictionary:dictionary
                                                   keys:@[@"imageUrl", @"imageURL", @"thumbnailURL", @"thumbnailUrl", @"thumbnail_url", @"mainImage", @"mainImageUrl", @"photoURL", @"thumbnail", @"coverImage", @"coverUrl", @"image"]];
    if (direct.length > 0) {
        return direct;
    }

    for (NSString *key in @[@"imageMeta", @"imageItems", @"imageItemsRaw", @"imageURLsArray", @"imageURLs", @"imageUrls", @"imagesURLs", @"images", @"photos", @"media", @"files"]) {
        NSString *url = [self pp_imageSearchMediaURLFromObject:dictionary[key]];
        if (url.length > 0) {
            return url;
        }
    }
    return @"";
}

- (CGFloat)pp_imageSearchAspectRatioFromMetadata:(NSDictionary *)metadata
                                        fallback:(CGFloat)fallback
{
    NSNumber *width = [self pp_firstNumberInDictionary:metadata
                                                  keys:@[@"thumbnail_width", @"thumbnailWidth", @"width", @"imageWidth"]];
    NSNumber *height = [self pp_firstNumberInDictionary:metadata
                                                   keys:@[@"thumbnail_height", @"thumbnailHeight", @"height", @"imageHeight"]];
    if (width.doubleValue <= 0.0 || height.doubleValue <= 0.0) {
        return fallback;
    }
    CGFloat ratio = height.doubleValue / width.doubleValue;
    return MAX(0.68, MIN(1.24, ratio));
}

- (void)runDirectImageSearch:(UIImage *)image
{
    if (!image) {
        [AppMgr showSnakBar:kLang(@"ImageSearchImageRequired")
                  withColor:nil
                andDuration:2.0
              containerView:self.view];
        return;
    }

    NSInteger generation = self.imageSearchRequestGeneration + 1;
    self.imageSearchRequestGeneration = generation;
    self.currentSearchRequestID += 1;
    self.lastImageSearchImage = image;
    self.selectedSearchSegment = PPSearchSegmentAll;
    self.searchCachePartial = NO;
    [self.resultModelsByIdentity removeAllObjects];
    self.imageSearchFailed = NO;
    if (self.pendingDebounceBlock) {
        dispatch_block_cancel(self.pendingDebounceBlock);
        self.pendingDebounceBlock = nil;
    }
    self.lastQuery = nil;
    self.searchTextField.text = @"";
    [self pp_updateSearchPlaceholderVisibility];

    self.imageSearchResultRefs = @[];
    self.imageSearchRawResults = @[];
    self.imageSearchAllResults = @[];
    self.allSearchResults = @[];
    self.results = @[];
    self.isSearching = YES;
    [self pp_hideAllBadges];
    [self applyResultsAnimated:NO];
    [self pp_setImageSearchLoading:YES];
    [self pp_setImageSearchLoadingOverlayVisible:YES animated:YES];
    [self pp_stopSearchLoadingAnimation];
    [self updateEmptyState];
    [self updateHeaderStateAnimated:YES];

    if (!self.isHeroCollapsed) {
        [self setHeroCollapsed:YES animated:YES];
    }

    __weak typeof(self) weakSelf = self;
    [[PPImageSearchService shared] searchWithImage:image
                                              mode:PPImageSearchModeAuto
                                             limit:@20
                                        completion:^(NSDictionary * _Nullable response, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || generation != strongSelf.imageSearchRequestGeneration) {
                return;
            }

            strongSelf.isSearching = NO;
            [strongSelf pp_setImageSearchLoading:NO];
            [strongSelf pp_setImageSearchLoadingOverlayVisible:NO animated:YES];

            if (error) {
                NSLog(@"Image search error: %@", error.localizedDescription);
                [strongSelf pp_clearImageSearchState];
                strongSelf.imageSearchFailed = YES;
                [strongSelf pp_hideAllBadges];
                strongSelf.results = @[];
                [strongSelf applyResultsAnimated:NO];
                [strongSelf updateEmptyState];
                [strongSelf updateHeaderStateAnimated:YES];
                [strongSelf pp_animateImageSearchErrorFeedback];
                NSString *message = error.localizedDescription.length > 0 ? error.localizedDescription : kLang(@"ImageSearchError");
                [AppMgr showSnakBar:message withColor:nil andDuration:2.0 containerView:strongSelf.view];
                return;
            }

            NSDictionary *safeResponse = [strongSelf pp_dictionaryFromObject:response] ?: @{};
            NSDictionary *metadata = [strongSelf pp_dictionaryFromObject:safeResponse[@"metadata"]] ?: @{};
            NSDictionary *detected = [strongSelf pp_dictionaryFromObject:safeResponse[@"detected"]] ?: @{};
            NSArray *results = [strongSelf pp_arrayFromObject:safeResponse[@"results"]];
            NSArray *resultRefs = [strongSelf pp_imageSearchResultRefsFromResponse:safeResponse
                                                                          metadata:metadata
                                                                           results:results];

            [strongSelf renderDirectImageSearchResults:results resultRefs:resultRefs metadata:detected];
        });
    }];
}

- (void)renderDirectImageSearchResults:(NSArray *)results
                            resultRefs:(NSArray *)resultRefs
                              metadata:(NSDictionary *)metadata
{
    NSDictionary *safeMetadata = [self pp_dictionaryFromObject:metadata] ?: @{};
    NSArray *safeResults = [self pp_arrayFromObject:results];
    NSArray *safeResultRefs = [self pp_normalizedImageSearchRefsFromArray:[self pp_arrayFromObject:resultRefs]];
    if (safeResultRefs.count == 0) {
        safeResultRefs = [self pp_normalizedImageSearchRefsFromArray:safeResults];
    }

    if (safeMetadata[@"speciesText"] || safeMetadata[@"productType"]) {
        NSString *species = [self pp_stringFromObject:safeMetadata[@"speciesText"]];
        NSString *breed = [self pp_stringFromObject:safeMetadata[@"breedText"]];
        NSString *product = [self pp_stringFromObject:safeMetadata[@"productType"]];

        if (species.length > 0) {
            NSString *full = [NSString stringWithFormat:@"%@ %@", species.capitalizedString, breed];
            self.heroTitleLabel.text = [full stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            self.heroSubtitleLabel.text = kLang(@"ImageSearchDetectedSubtitle");
        } else if (product.length > 0) {
            self.heroTitleLabel.text = product.capitalizedString;
            self.heroSubtitleLabel.text = kLang(@"ImageSearchDetectedSubtitle");
        }
    }

    if (safeResultRefs.count == 0) {
        self.imageSearchResultRefs = @[];
        self.imageSearchRawResults = @[];
        self.imageSearchAllResults = @[];
        self.allSearchResults = @[];
        self.results = @[];
        [self pp_hideAllBadges];
        [self applyResultsAnimated:NO];
        [self updateEmptyState];
        [self updateHeaderStateAnimated:YES];
        return;
    }

    self.imageSearchResultRefs = safeResultRefs;
    self.imageSearchRawResults = safeResults;

    NSDictionary<NSString *, NSDictionary *> *lightResultsByIdentity =
        [self pp_imageSearchLightResultsByIdentity:safeResults];
    NSMutableArray<PPUniversalCellViewModel *> *viewModels = [NSMutableArray arrayWithCapacity:safeResultRefs.count];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];

    for (NSUInteger i = 0; i < safeResultRefs.count; i++) {
        NSDictionary *ref = safeResultRefs[i];
        NSString *kind = [self pp_stringFromObject:ref[@"kind"]];
        NSString *docID = [self pp_stringFromObject:ref[@"docID"]];
        NSString *refID = [self pp_imageSearchIdentityForKind:kind docID:docID];
        if (refID.length == 0 || [seen containsObject:refID]) {
            continue;
        }
        [seen addObject:refID];

        NSDictionary *lightResult = lightResultsByIdentity[refID];
        if (!lightResult && i < safeResults.count) {
            lightResult = [self pp_dictionaryFromObject:safeResults[i]];
        }

        PPUniversalCellViewModel *vm = [self viewModelForImageSearchRef:ref lightResult:lightResult];
        if (vm) {
            [viewModels addObject:vm];
        }
    }

    self.imageSearchAllResults = viewModels.copy;
    self.allSearchResults = @[];
    [self pp_updateImageSearchSegmentBadgesWithRefs:safeResultRefs];
    [self pp_updateSegmentButtonsSelectionAnimated:YES];
    [self pp_applyImageSearchSegmentFilterAnimated:YES];

    if (!self.isHeroCollapsed) {
        [self setHeroCollapsed:YES animated:YES];
    }
}

- (BOOL)pp_isImageSearchMode
{
    return self.lastImageSearchImage != nil;
}

- (void)pp_clearImageSearchState
{
    self.lastImageSearchImage = nil;
    self.imageSearchResultRefs = @[];
    self.imageSearchRawResults = @[];
    self.imageSearchAllResults = @[];
    [self pp_setImageSearchLoading:NO];
    [self pp_setImageSearchLoadingOverlayVisible:NO animated:YES];
}

- (void)pp_applyImageSearchSegmentFilterAnimated:(BOOL)animated
{
    NSInteger selectedIndex = self.selectedSearchSegment;
    if (selectedIndex < PPSearchSegmentAds || selectedIndex > PPSearchSegmentVeterinary) {
        selectedIndex = PPSearchSegmentAll;
    }

    NSMutableArray<PPUniversalCellViewModel *> *filtered = [NSMutableArray array];
    for (PPUniversalCellViewModel *viewModel in self.imageSearchAllResults) {
        if ([self pp_imageSearchViewModel:viewModel belongsToSegment:selectedIndex]) {
            [filtered addObject:viewModel];
        }
    }

    self.results = filtered.copy;
    [self applyResultsAnimated:animated];
    [self updateEmptyState];
    [self updateHeaderStateAnimated:YES];

    if (animated && self.results.count > 0) {
        [self pp_animateVisibleImageSearchResultsIfNeeded];
    }
}

- (BOOL)pp_imageSearchViewModel:(PPUniversalCellViewModel *)viewModel
               belongsToSegment:(PPSearchSegment)segment
{
    NSDictionary *ref = [viewModel.ModelObject isKindOfClass:NSDictionary.class] ? viewModel.ModelObject : nil;
    NSString *kind = [ref[@"kind"] isKindOfClass:NSString.class] ? ref[@"kind"] : nil;
    NSInteger productKind = [self pp_numberFromObject:ref[@"accessKindType"]].integerValue;
    BOOL product = [kind isEqualToString:@"product"] || [kind isEqualToString:@"medicine"];
    BOOL medicine = [kind isEqualToString:@"medicine"] || (product && productKind == AccessTypePetMedicine);
    switch (segment) {
        case PPSearchSegmentAll: return YES;
        case PPSearchSegmentAds: return [kind isEqualToString:@"pet_ad"] || [kind isEqualToString:@"adoption"];
        case PPSearchSegmentAccessories: return product && !medicine && (productKind == 0 || productKind == AccessTypeAccessory);
        case PPSearchSegmentFood: return product && !medicine && productKind == AccessTypeFood;
        case PPSearchSegmentMedicines: return medicine;
        case PPSearchSegmentServices:
        case PPSearchSegmentVeterinary: return NO;
    }
    return NO;
}

- (void)pp_updateImageSearchSegmentBadgesWithRefs:(NSArray<NSDictionary *> *)refs
{
    (void)refs;
    // Count the deduplicated renderable models rather than raw provider refs.
    for (UIButton *button in self.segmentButtons) {
        NSInteger count = 0;
        for (PPUniversalCellViewModel *model in self.imageSearchAllResults) {
            if ([self pp_imageSearchViewModel:model belongsToSegment:(PPSearchSegment)button.tag]) count++;
        }
        [self pp_updateBadge:[self pp_segmentCountLabelForButton:button] count:count];
    }
}


- (void)pp_setImageSearchLoading:(BOOL)loading
{
    self.imageSearchButton.enabled = !loading;
    self.imageSearchButton.alpha = loading ? 0.55 : 1.0;
    self.imageSearchButton.accessibilityValue = loading ? kLang(@"ImageSearchPreparing") : nil;
    self.imageSearchButton.transform = CGAffineTransformIdentity;
}

- (void)pp_setImageSearchLoadingOverlayVisible:(BOOL)visible animated:(BOOL)animated
{
    (void)animated;
    self.imageSearchLoadingVisible = visible;
    self.imageSearchLoadingView.hidden = !visible;
    self.imageSearchLoadingTitleLabel.text = kLang(@"ImageSearchLoadingTitle");
    self.imageSearchLoadingSubtitleLabel.text = kLang(@"SearchDockPhotoLoading");
    if (visible) {
        [self pp_startImageSearchLoadingAnimations];
        [self pp_updateSearchLayering];
    } else {
        [self pp_stopImageSearchLoadingAnimations];
    }
}

- (void)pp_prepareImageSearchLoadingLottieIfNeeded
{
#if PPSEARCH_HAS_LOTTIE
    LOTAnimationView *lottieView = self.imageSearchLoadingLottieView;
    if (!lottieView) {
        return;
    }

    BOOL (^applyLottieDict)(NSDictionary *, BOOL) = ^BOOL(NSDictionary *jsonDict, BOOL retint) {
        if (![jsonDict isKindOfClass:NSDictionary.class] || jsonDict.count == 0) {
            return NO;
        }

        NSDictionary *effectiveJSON = jsonDict;
        if (retint) {
            effectiveJSON = PPImageSearchRetintedLottieJSON(jsonDict, AppPrimaryClr) ?: jsonDict;
        }

        LOTComposition *composition = nil;
        @try {
            composition = [LOTComposition animationFromJSON:effectiveJSON];
        } @catch (NSException *exception) {
            NSLog(@"[PPSearchViewController] Lottie composition parsing exception: %@", exception);
            composition = nil;
        }

        if (!composition) {
            return NO;
        }

        @try {
            [lottieView setSceneModel:composition];
            lottieView.loopAnimation = YES;
            lottieView.animationSpeed = 1.0;
            lottieView.animationProgress = 0.0;
            lottieView.hidden = NO;
            lottieView.alpha = 1.0;
            self.imageSearchLoadingLottieReady = YES;
            self.imageSearchLoadingLottieUnavailable = NO;
            [self pp_applyImageSearchLoadingLottieVisualState];
            [self pp_updateImageSearchLoadingLottiePlayback];
            return YES;
        } @catch (NSException *exception) {
            NSLog(@"[PPSearchViewController] Lottie setSceneModel exception: %@", exception);
            return NO;
        }
    };

    // 1. FAST-PATH: Load bundled Shop2.json immediately (0ms synchronous latency)
    if (!self.imageSearchLoadingLottieReady) {
        NSString *bundledPath = [[NSBundle mainBundle] pathForResource:@"Shop2" ofType:@"json"];
        if (bundledPath.length > 0) {
            NSData *bundledData = [NSData dataWithContentsOfFile:bundledPath];
            if (bundledData.length > 0) {
                NSDictionary *bundledDict = [NSJSONSerialization JSONObjectWithData:bundledData options:0 error:nil];
                if ([bundledDict isKindOfClass:NSDictionary.class]) {
                    applyLottieDict(bundledDict, YES);
                }
            }
        }
    }

    // 2. REMOTE / CACHED PATH: Asynchronously fetch user-requested LottieAnimations/Shop.json
    if (self.imageSearchLoadingLottieRequested) {
        return;
    }
    self.imageSearchLoadingLottieRequested = YES;

    __weak typeof(self) weakSelf = self;
    __weak LOTAnimationView *weakLottieView = lottieView;
    [AppClasses fetchLottieJSONFromFirebasePath:kPPImageSearchLoadingLottiePath
                                     completion:^(NSDictionary *jsonDict, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || !weakLottieView) {
                return;
            }

            if (jsonDict && [jsonDict isKindOfClass:NSDictionary.class]) {
                if (applyLottieDict(jsonDict, YES)) {
                    return;
                }
            }

            // Fallback: If Firebase fetch failed or was invalid, ensure bundled Shop2.json is applied
            if (!self.imageSearchLoadingLottieReady) {
                NSString *fallbackPath = [[NSBundle mainBundle] pathForResource:@"Shop2" ofType:@"json"];
                if (fallbackPath.length > 0) {
                    NSData *fallbackData = [NSData dataWithContentsOfFile:fallbackPath];
                    if (fallbackData.length > 0) {
                        NSDictionary *fallbackDict = [NSJSONSerialization JSONObjectWithData:fallbackData options:0 error:nil];
                        if ([fallbackDict isKindOfClass:NSDictionary.class]) {
                            if (applyLottieDict(fallbackDict, YES)) {
                                return;
                            }
                        }
                    }
                }

                self.imageSearchLoadingLottieReady = NO;
                self.imageSearchLoadingLottieUnavailable = YES;
                [self pp_applyImageSearchLoadingLottieVisualState];
            }
        });
    }];
#endif
}

- (void)pp_applyImageSearchLoadingLottieVisualState
{
    // Legacy decorative image-loading layers are not mounted.
}

- (void)pp_updateImageSearchLoadingLottiePlayback
{
#if PPSEARCH_HAS_LOTTIE
    LOTAnimationView *lottieView = self.imageSearchLoadingLottieView;
    if (!lottieView || !self.imageSearchLoadingLottieReady) {
        return;
    }

    BOOL shouldPlay =
        self.view.window != nil &&
        self.imageSearchLoadingVisible &&
        self.imageSearchLoadingView.hidden == NO &&
        !UIAccessibilityIsReduceMotionEnabled();

    if (shouldPlay) {
        @try {
            [lottieView setNeedsLayout];
            [lottieView layoutIfNeeded];
            lottieView.loopAnimation = YES;
            if (!lottieView.isAnimationPlaying) {
                [lottieView play];
            }
        } @catch (NSException *exception) {
            NSLog(@"[PPSearchViewController] Lottie play exception: %@", exception);
            self.imageSearchLoadingLottieReady = NO;
            self.imageSearchLoadingLottieUnavailable = YES;
            [self pp_applyImageSearchLoadingLottieVisualState];
            [self pp_startImageSearchLoadingAnimations];
        }
        return;
    }

    @try {
        [lottieView stop];
        lottieView.animationProgress = 0.0;
    } @catch (NSException *exception) {
        NSLog(@"[PPSearchViewController] Lottie stop exception: %@", exception);
    }
#endif
}

- (void)pp_pauseLegacyImageSearchLoadingCAAnimations
{
    [self.imageSearchLoadingOrbView.layer removeAnimationForKey:@"pp.imageSearch.loading.orbSpin"];
    [self.imageSearchLoadingOrbView.layer removeAnimationForKey:@"pp.imageSearch.loading.orbPulse"];
    [self.imageSearchLoadingIconView.layer removeAnimationForKey:@"pp.imageSearch.loading.iconPulse"];
    self.imageSearchLoadingOrbView.transform = CGAffineTransformIdentity;
    [self pp_applyImageSearchLoadingLottieVisualState];
}

- (void)pp_startImageSearchLoadingAnimations
{
    [self.imageSearchLoadingActivityIndicator startAnimating];
}

- (void)pp_stopImageSearchLoadingAnimations
{
    [self.imageSearchLoadingActivityIndicator stopAnimating];
}

- (void)pp_imageSearchButtonTouchDown:(UIButton *)button
{
    if (!button.enabled || UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }

    [UIView animateWithDuration:0.12
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        button.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:nil];
}

- (void)pp_imageSearchButtonTouchUp:(UIButton *)button
{
    if (!button || UIAccessibilityIsReduceMotionEnabled()) {
        button.transform = CGAffineTransformIdentity;
        return;
    }

    [UIView animateWithDuration:0.24
                          delay:0.0
         usingSpringWithDamping:0.74
          initialSpringVelocity:0.45
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        button.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)pp_animateVisibleImageSearchResultsIfNeeded
{
    // The diffable data source owns result insertion; no delayed mutations
    // to reusable cell transforms or opacity.
}

- (void)pp_animateImageSearchEmptyStateIfNeeded
{
    if (UIAccessibilityIsReduceMotionEnabled() || self.emptyStateIconView.hidden) {
        return;
    }

    [self.emptyStateIconView.layer removeAnimationForKey:@"pp.imageSearch.emptyPulse"];
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    pulse.fromValue = @(0.96);
    pulse.toValue = @(1.04);
    pulse.duration = 0.42;
    pulse.autoreverses = YES;
    pulse.repeatCount = 1;
    pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [self.emptyStateIconView.layer addAnimation:pulse forKey:@"pp.imageSearch.emptyPulse"];
}

- (void)pp_animateImageSearchErrorFeedback
{
    if (UIAccessibilityIsReduceMotionEnabled() || !self.imageSearchButton) {
        return;
    }

    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    shake.values = @[@0.0, @(-5.0), @4.0, @(-2.0), @0.0];
    shake.duration = 0.28;
    shake.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [self.imageSearchButton.layer addAnimation:shake forKey:@"pp.imageSearch.errorShake"];
}

- (nullable PPUniversalCellViewModel *)viewModelForImageSearchRef:(NSDictionary *)ref
                                                       lightResult:(nullable NSDictionary *)lightResult
{
    NSDictionary *safeRef = [self pp_dictionaryFromObject:ref] ?: @{};
    NSDictionary *safeLightResult = [self pp_dictionaryFromObject:lightResult] ?: @{};
    NSString *kind = [self pp_normalizedImageSearchKindFromDictionary:safeRef];
    NSString *docID = [self pp_firstStringInDictionary:safeRef
                                                  keys:@[@"docID", @"id", @"documentID", @"objectID", @"itemID", @"itemId"]];

    if (kind.length == 0 || docID.length == 0) return nil;

    NSMutableDictionary *refWithDoc = safeRef.mutableCopy ?: [NSMutableDictionary dictionary];
    refWithDoc[@"kind"] = kind;
    refWithDoc[@"id"] = docID;
    refWithDoc[@"docID"] = docID;
    NSNumber *productKind = [self pp_numberFromObject:safeRef[@"accessKindType"]] ?:
                            [self pp_numberFromObject:safeLightResult[@"accessKindType"]];
    if (productKind) refWithDoc[@"accessKindType"] = productKind;

    NSString *title = [self pp_firstStringInDictionary:safeLightResult
                                                  keys:@[@"title", @"name", @"nameEn", @"adTitle", @"details", @"desc", @"description"]];
    if (title.length == 0) {
        title = [self pp_firstStringInDictionary:safeRef
                                            keys:@[@"title", @"name", @"nameEn", @"adTitle", @"details", @"desc", @"description"]];
    }

    NSString *imageURL = [self pp_firstImageSearchImageURLFromDictionary:safeLightResult];
    if (imageURL.length == 0) {
        imageURL = [self pp_firstImageSearchImageURLFromDictionary:safeRef];
    }

    NSNumber *price = [self pp_firstNumberInDictionary:safeLightResult
                                                  keys:@[@"finalPrice", @"price", @"sellPrice"]];
    if (!price) {
        price = [self pp_firstNumberInDictionary:safeRef
                                            keys:@[@"finalPrice", @"price", @"sellPrice"]];
    }

    NSString *currencyCode = [self pp_firstStringInDictionary:safeLightResult
                                                         keys:@[@"currencyCode", @"currency"]];
    if (currencyCode.length == 0) {
        currencyCode = [self pp_firstStringInDictionary:safeRef
                                                   keys:@[@"currencyCode", @"currency"]];
    }

    NSDictionary *mediaMetadata = [self pp_firstImageSearchMediaMetadataFromDictionary:safeLightResult];
    if (!mediaMetadata) {
        mediaMetadata = [self pp_firstImageSearchMediaMetadataFromDictionary:safeRef];
    }
    NSString *mediaType = [[self pp_firstStringInDictionary:mediaMetadata
                                                       keys:@[@"media_type", @"mediaType", @"type", @"mimeType", @"contentType"]] lowercaseString];
    BOOL isVideo = [mediaType isEqualToString:@"video"] || [mediaType hasPrefix:@"video/"];
    NSString *videoThumbnailURL = [self pp_firstStringInDictionary:mediaMetadata
                                                              keys:@[@"thumbnail_url", @"thumbnailURL", @"thumbnailUrl"]];
    NSString *videoURL = [self pp_firstStringInDictionary:mediaMetadata
                                                     keys:@[@"url", @"downloadURL", @"downloadUrl"]];

    if ([kind isEqualToString:@"pet_ad"]) {
        PPUniversalCellViewModel *vm = [[PPUniversalCellViewModel alloc] initWithModel:refWithDoc context:PPCellForAds];
        vm.ModelID = docID;
        vm.title = title;
        vm.modelType = kind;
        vm.price = price;
        vm.finalPrice = price;
        if (currencyCode.length > 0) vm.currencyCode = currencyCode;
        vm.priceText = price ? ([GM formatPrice:price currencyCode:vm.currencyCode] ?: @"") : @"";
        vm.imageURL = imageURL;
        vm.mediaMetadata = mediaMetadata;
        vm.isVideoMedia = isVideo;
        vm.videoURL = isVideo ? videoURL : @"";
        vm.videoThumbnailURL = isVideo ? videoThumbnailURL : @"";
        vm.badgeText = kLang(@"Ads");
        vm.availabilityText = kLang(@"Available");
        vm.preferredAspectRatio = [self pp_imageSearchAspectRatioFromMetadata:mediaMetadata fallback:0.98];
        vm.ModelObject = refWithDoc;
        return vm;
    }

    if ([kind isEqualToString:@"product"] || [kind isEqualToString:@"medicine"]) {
        PPUniversalCellViewModel *vm = [[PPUniversalCellViewModel alloc] initWithModel:refWithDoc context:PPCellForMarket];
        vm.ModelID = docID;
        vm.title = title;
        vm.modelType = kind;
        vm.price = price;
        vm.finalPrice = price;
        if (currencyCode.length > 0) vm.currencyCode = currencyCode;
        vm.priceText = price ? ([GM formatPrice:price currencyCode:vm.currencyCode] ?: @"") : @"";
        vm.imageURL = imageURL;
        vm.mediaMetadata = mediaMetadata;
        vm.isVideoMedia = isVideo;
        vm.videoURL = isVideo ? videoURL : @"";
        vm.videoThumbnailURL = isVideo ? videoThumbnailURL : @"";
        vm.badgeText = [kind isEqualToString:@"medicine"] || productKind.integerValue == AccessTypePetMedicine
            ? kLang(@"pet_care_medicines")
            : (productKind.integerValue == AccessTypeFood ? kLang(@"Food") : kLang(@"Accessories"));
        vm.availabilityText = @"";
        vm.preferredAspectRatio = [self pp_imageSearchAspectRatioFromMetadata:mediaMetadata fallback:0.78];
        vm.ModelObject = refWithDoc;
        return vm;
    }

    if ([kind isEqualToString:@"adoption"]) {
        PPUniversalCellViewModel *vm = [[PPUniversalCellViewModel alloc] initWithModel:refWithDoc context:PPCellForAdopt];
        vm.ModelID = docID;
        vm.title = title.length > 0 ? title : kLang(@"AdoptPet");
        vm.modelType = kind;
        vm.priceText = @"";
        vm.imageURL = imageURL;
        vm.mediaMetadata = mediaMetadata;
        vm.isVideoMedia = isVideo;
        vm.videoURL = isVideo ? videoURL : @"";
        vm.videoThumbnailURL = isVideo ? videoThumbnailURL : @"";
        vm.badgeText = kLang(@"For Adoption");
        vm.availabilityText = kLang(@"Available");
        vm.preferredAspectRatio = [self pp_imageSearchAspectRatioFromMetadata:mediaMetadata fallback:0.98];
        vm.ModelObject = refWithDoc;
        return vm;
    }

    return nil;
}

- (void)fetchFullDocumentForKind:(NSString *)kind
                      documentID:(NSString *)docID
                      completion:(void (^)(id fullObject))completion
{
    NSString *collection;
    if ([kind isEqualToString:@"pet_ad"]) {
        collection = @"pet_ads";
    } else if ([kind isEqualToString:@"product"] || [kind isEqualToString:@"medicine"]) {
        collection = @"petAccessories";
    } else if ([kind isEqualToString:@"adoption"]) {
        collection = @"adopt_pets";
    } else {
        if (completion) completion(nil);
        return;
    }

    FIRFirestore *db = [AppManager sharedInstance].dF ?: [FIRFirestore firestore];
    FIRDocumentReference *documentRef =
    [db documentWithPath:[NSString stringWithFormat:@"%@/%@", collection, docID]];
    [documentRef getDocumentWithCompletion:^(FIRDocumentSnapshot *snapshot, NSError *error) {
        if (error || !snapshot.exists) {
            if (completion) completion(nil);
            return;
        }
        NSDictionary *data = snapshot.data;
        if (!data) {
            if (completion) completion(nil);
            return;
        }

        id object = nil;
        if ([kind isEqualToString:@"pet_ad"]) {
            object = [PetAd adFromFirestoreData:data documentID:docID];
        } else if ([kind isEqualToString:@"product"] || [kind isEqualToString:@"medicine"]) {
            object = [[PetAccessory alloc] initWithDictionary:data documentID:docID];
        } else if ([kind isEqualToString:@"adoption"]) {
            object = [[AdoptPetModel alloc] initWithSnapshot:snapshot];
        }

        if (completion) completion(object);
    }];
}

- (void)updateEmptyStateForImageSearch:(BOOL)show
{
    self.emptyStateIconView.image = [UIImage systemImageNamed:show ? @"camera.metering.none" : @"sparkle.magnifyingglass"];
}

- (void)showLoading:(BOOL)show
{
    if (show) {
        [self pp_showSkeletonIfNeeded];
    } else {
        [self pp_hideSkeleton];
    }
}

@end
