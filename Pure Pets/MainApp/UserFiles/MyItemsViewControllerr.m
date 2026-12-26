//
//  MyItemsViewControllerr.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 31/05/2025.
//

#import "MyItemsViewController.h"
#import "PetAdManager.h"
#import "PetAccessoryManager.h"
#import "AdoptPetManager.h"
#import "PetAd.h"
#import "PetAccessory.h"
#import "AdoptPetModel.h"
#import "AppClasses.h"
#import "GM.h"
#import "PPImageLoaderManager.h"
#import "UserManager.h"
#import "PPUniversalCell.h"
#import "PPUniversalCellHelper.h"
#import "PPAlertHelper.h"
#import "PPFunc+Haptics.h"
#import "AddAdoptPetViewController.h"
#import "CitiesManager.h"
#import "AppManager.h"
#import "PPAdSharingHelper.h"
#import "AddNewAd.h"
#import "AddNewAccessory.h"
#import "AccessViewerVC.h"
#import "CartManager.h"
#import "CartItem.h"
#import <Pure_Pets-Swift.h>

static CGFloat const PPMyItemsGridInteritemSpacing = 10.0;
static CGFloat const PPMyItemsGridVerticalSpacing = 12.0;
static CGFloat const PPMyItemsMyAdsHorizontalInset = 12.0;
static NSInteger const PPMyItemsSkeletonCount = 6;

typedef NS_ENUM(NSUInteger, PPMyItemsContentState) {
    PPMyItemsContentStateLoading,
    PPMyItemsContentStateContent,
    PPMyItemsContentStateEmpty,
    PPMyItemsContentStateError,
    PPMyItemsContentStateSignedOut
};

static UIColor *PPMyItemsDynamicColor(UIColor *lightColor, UIColor *darkColor)
{
    if (@available(iOS 13.0, *)) {
        return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traits) {
            return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? darkColor : lightColor;
        }];
    }
    return lightColor;
}

static UIFont *PPMyItemsScaledFont(UIFont *font, UIFontTextStyle textStyle)
{
    UIFont *resolvedFont = font ?: [UIFont preferredFontForTextStyle:textStyle];
    if (@available(iOS 11.0, *)) {
        return [[UIFontMetrics metricsForTextStyle:textStyle] scaledFontForFont:resolvedFont];
    }
    return resolvedFont;
}

static UIColor *PPMyItemsAccentColor(void)
{
    return AppPrimaryClr ?: UIColor.systemPinkColor;
}

#pragma mark - Premium State View

@interface PPMyItemsStateView : UIView
@property (nonatomic, strong) UIView *iconPlate;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *actionButton;
- (void)configureWithSymbol:(NSString *)symbol
                      title:(NSString *)title
                   subtitle:(NSString *)subtitle
                actionTitle:(nullable NSString *)actionTitle
                     target:(nullable id)target
                     action:(nullable SEL)action;
@end

@implementation PPMyItemsStateView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) {
        return nil;
    }

    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.backgroundColor = UIColor.clearColor;
    self.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.hidden = YES;

    _iconPlate = [UIView new];
    _iconPlate.translatesAutoresizingMaskIntoConstraints = NO;
    _iconPlate.backgroundColor = [AppPrimaryClr colorWithAlphaComponent:0.09];
    PPApplyContinuousCorners(_iconPlate, PPCornerMedium);

    _iconView = [UIImageView new];
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.tintColor = AppPrimaryClr;
    [_iconPlate addSubview:_iconView];

    _titleLabel = [UILabel new];
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _titleLabel.font = PPMyItemsScaledFont([GM boldFontWithSize:22.0], UIFontTextStyleTitle2);
    _titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    _titleLabel.numberOfLines = 0;
    _titleLabel.adjustsFontForContentSizeCategory = YES;

    _subtitleLabel = [UILabel new];
    _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _subtitleLabel.font = PPMyItemsScaledFont([GM MidFontWithSize:15.0], UIFontTextStyleBody);
    _subtitleLabel.textColor = AppSecondaryTextClr ?: UIColor.secondaryLabelColor;
    _subtitleLabel.textAlignment = NSTextAlignmentCenter;
    _subtitleLabel.numberOfLines = 0;
    _subtitleLabel.adjustsFontForContentSizeCategory = YES;

    _actionButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _actionButton.translatesAutoresizingMaskIntoConstraints = NO;
    _actionButton.titleLabel.font =
        PPMyItemsScaledFont([GM boldFontWithSize:15.0], UIFontTextStyleHeadline);
    _actionButton.tintColor = UIColor.whiteColor;
    _actionButton.backgroundColor = AppPrimaryClr;
    PPApplyContinuousCorners(_actionButton, PPCornerSmall);
    _actionButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    _actionButton.titleLabel.numberOfLines = 0;
    _actionButton.titleLabel.textAlignment = NSTextAlignmentCenter;
    _actionButton.contentEdgeInsets = UIEdgeInsetsMake(PPSpaceSM, PPSpaceBase, PPSpaceSM, PPSpaceBase);
    [_actionButton addTarget:self
                      action:@selector(pp_touchDown)
            forControlEvents:UIControlEventTouchDown];
    [_actionButton addTarget:self
                      action:@selector(pp_touchUp)
            forControlEvents:UIControlEventTouchUpInside |
                             UIControlEventTouchUpOutside |
                             UIControlEventTouchCancel];

    UIStackView *textStack =
        [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
    textStack.translatesAutoresizingMaskIntoConstraints = NO;
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.alignment = UIStackViewAlignmentFill;
    textStack.spacing = 7.0;

    UIStackView *stack =
        [[UIStackView alloc] initWithArrangedSubviews:@[_iconPlate, textStack, _actionButton]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = PPSpaceBase;

    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.showsVerticalScrollIndicator = NO;
    scroll.alwaysBounceVertical = NO;
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self addSubview:scroll];

    UIView *surface = [UIView new];
    surface.translatesAutoresizingMaskIntoConstraints = NO;
    surface.backgroundColor = AppForgroundColr ?: UIColor.secondarySystemBackgroundColor;
    PPApplyContinuousCorners(surface, PPCornerCard);
    [scroll addSubview:surface];
    [surface addSubview:stack];

    // A hidden arranged button must be allowed to collapse to zero height.
    NSLayoutConstraint *minimumActionHeight =
        [_actionButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0];
    minimumActionHeight.priority = UILayoutPriorityRequired - 1;

    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [surface.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:PPSpaceBase],
        [surface.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:PPScreenMargin],
        [surface.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-PPScreenMargin],
        [surface.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-PPSpaceXL],
        [surface.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-2.0 * PPScreenMargin],
        [stack.topAnchor constraintEqualToAnchor:surface.topAnchor constant:PPSpaceLG],
        [stack.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor constant:PPSpaceLG],
        [stack.trailingAnchor constraintEqualToAnchor:surface.trailingAnchor constant:-PPSpaceLG],
        [stack.bottomAnchor constraintEqualToAnchor:surface.bottomAnchor constant:-PPSpaceLG],
        [_iconPlate.widthAnchor constraintEqualToConstant:52.0],
        [_iconPlate.heightAnchor constraintEqualToConstant:52.0],
        [_iconView.centerXAnchor constraintEqualToAnchor:_iconPlate.centerXAnchor],
        [_iconView.centerYAnchor constraintEqualToAnchor:_iconPlate.centerYAnchor],
        [_iconView.widthAnchor constraintEqualToConstant:25.0],
        [_iconView.heightAnchor constraintEqualToConstant:25.0],
        [textStack.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        minimumActionHeight,
        [_actionButton.widthAnchor constraintEqualToAnchor:stack.widthAnchor]
    ]];

    return self;
}

- (void)configureWithSymbol:(NSString *)symbol
                      title:(NSString *)title
                   subtitle:(NSString *)subtitle
                actionTitle:(NSString *)actionTitle
                     target:(id)target
                     action:(SEL)action
{
    UIImageSymbolConfiguration *configuration =
        [UIImageSymbolConfiguration configurationWithPointSize:24.0
                                                         weight:UIImageSymbolWeightSemibold
                                                          scale:UIImageSymbolScaleMedium];
    self.iconView.image = [UIImage systemImageNamed:symbol withConfiguration:configuration];
    self.titleLabel.text = title;
    self.subtitleLabel.text = subtitle;
    [self.actionButton removeTarget:nil action:NULL forControlEvents:UIControlEventTouchUpInside];
    [self.actionButton addTarget:self action:@selector(pp_touchUp) forControlEvents:UIControlEventTouchUpInside];
    BOOL showsAction = actionTitle.length > 0 && target && action;
    self.actionButton.hidden = !showsAction;
    if (showsAction) {
        [self.actionButton setTitle:actionTitle forState:UIControlStateNormal];
        [self.actionButton addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
        self.actionButton.accessibilityLabel = actionTitle;
    }
}

- (void)pp_touchDown
{
    if (UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }
    [UIView animateWithDuration:0.09
                     animations:^{
        self.actionButton.transform = CGAffineTransformMakeScale(0.965, 0.965);
    }];
}

- (void)pp_touchUp
{
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0.0 : 0.20
                          delay:0.0
         usingSpringWithDamping:0.84
          initialSpringVelocity:0.3
                        options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.actionButton.transform = CGAffineTransformIdentity;
    } completion:nil];
}

@end

#pragma mark - Skeleton Cell

@interface PPMyItemsSkeletonCell : UICollectionViewCell
@property (nonatomic, strong) UIView *surfaceView;
@property (nonatomic, strong) UIView *imagePlaceholder;
@property (nonatomic, strong) NSArray<UIView *> *pulseViews;
- (void)startAnimating;
- (void)stopAnimating;
@end

@implementation PPMyItemsSkeletonCell

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) {
        return nil;
    }

    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;

    _surfaceView = [UIView new];
    _surfaceView.translatesAutoresizingMaskIntoConstraints = NO;
    _surfaceView.backgroundColor =
        PPMyItemsDynamicColor([UIColor colorWithWhite:1.0 alpha:0.76],
                              [UIColor colorWithWhite:0.12 alpha:0.84]);
    _surfaceView.layer.cornerRadius = 26.0;
    _surfaceView.layer.borderWidth = 0.75;
    [_surfaceView pp_setBorderColor:
        PPMyItemsDynamicColor([UIColor colorWithWhite:0.90 alpha:0.88],
                              [UIColor colorWithWhite:1.0 alpha:0.08])];
    PPApplyContinuousCorners(_surfaceView, 26.0);
    [self.contentView addSubview:_surfaceView];

    UIColor *placeholderColor =
        PPMyItemsDynamicColor([UIColor colorWithWhite:0.88 alpha:0.88],
                              [UIColor colorWithWhite:0.22 alpha:0.94]);

    _imagePlaceholder = [UIView new];
    _imagePlaceholder.translatesAutoresizingMaskIntoConstraints = NO;
    _imagePlaceholder.backgroundColor = placeholderColor;
    _imagePlaceholder.layer.cornerRadius = 20.0;
    PPApplyContinuousCorners(_imagePlaceholder, 20.0);
    [_surfaceView addSubview:_imagePlaceholder];

    UIView *titleLine = [UIView new];
    UIView *metadataLine = [UIView new];
    UIView *actionLine = [UIView new];
    for (UIView *line in @[titleLine, metadataLine, actionLine]) {
        line.translatesAutoresizingMaskIntoConstraints = NO;
        line.backgroundColor = placeholderColor;
        line.layer.cornerRadius = 7.0;
        [_surfaceView addSubview:line];
    }
    actionLine.layer.cornerRadius = 16.0;
    self.pulseViews = @[_imagePlaceholder, titleLine, metadataLine, actionLine];

    [NSLayoutConstraint activateConstraints:@[
        [_surfaceView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:3.0],
        [_surfaceView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:2.0],
        [_surfaceView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-2.0],
        [_surfaceView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-3.0],
        [_imagePlaceholder.topAnchor constraintEqualToAnchor:_surfaceView.topAnchor constant:12.0],
        [_imagePlaceholder.leadingAnchor constraintEqualToAnchor:_surfaceView.leadingAnchor constant:12.0],
        [_imagePlaceholder.trailingAnchor constraintEqualToAnchor:_surfaceView.trailingAnchor constant:-12.0],
        [_imagePlaceholder.heightAnchor constraintEqualToAnchor:_surfaceView.heightAnchor multiplier:0.57],
        [titleLine.topAnchor constraintEqualToAnchor:_imagePlaceholder.bottomAnchor constant:14.0],
        [titleLine.leadingAnchor constraintEqualToAnchor:_surfaceView.leadingAnchor constant:16.0],
        [titleLine.widthAnchor constraintEqualToAnchor:_surfaceView.widthAnchor multiplier:0.62],
        [titleLine.heightAnchor constraintEqualToConstant:14.0],
        [metadataLine.topAnchor constraintEqualToAnchor:titleLine.bottomAnchor constant:9.0],
        [metadataLine.leadingAnchor constraintEqualToAnchor:titleLine.leadingAnchor],
        [metadataLine.widthAnchor constraintEqualToAnchor:_surfaceView.widthAnchor multiplier:0.42],
        [metadataLine.heightAnchor constraintEqualToConstant:11.0],
        [actionLine.leadingAnchor constraintEqualToAnchor:_surfaceView.leadingAnchor constant:14.0],
        [actionLine.trailingAnchor constraintEqualToAnchor:_surfaceView.trailingAnchor constant:-14.0],
        [actionLine.bottomAnchor constraintEqualToAnchor:_surfaceView.bottomAnchor constant:-14.0],
        [actionLine.heightAnchor constraintEqualToConstant:34.0]
    ]];

    return self;
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    [self stopAnimating];
    self.contentView.alpha = 1.0;
    self.contentView.transform = CGAffineTransformIdentity;
}

- (void)startAnimating
{
    [self stopAnimating];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }
    for (NSUInteger index = 0; index < self.pulseViews.count; index++) {
        UIView *view = self.pulseViews[index];
        [UIView animateWithDuration:0.92
                              delay:0.08 * (NSTimeInterval)index
                            options:UIViewAnimationOptionAutoreverse |
                                    UIViewAnimationOptionRepeat |
                                    UIViewAnimationOptionAllowUserInteraction |
                                    UIViewAnimationOptionCurveEaseInOut
                         animations:^{
            view.alpha = 0.52;
        } completion:nil];
    }
}

- (void)stopAnimating
{
    for (UIView *view in self.pulseViews) {
        [view.layer removeAllAnimations];
        view.alpha = 1.0;
    }
}

@end

#pragma mark - My Items

@interface MyItemsViewController () <
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout,
    PPUniversalCellDelegate,
    AddNewAdDelegate
>

@property (nonatomic, assign) MyItemsMode mode;
@property (nonatomic, strong) PPMyAdsNextGenHostingController *myAdsHostingController;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) NSArray<PPUniversalCellViewModel *> *items;
@property (nonatomic, strong) NSArray *rawItems;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) PPMyItemsStateView *stateView;

@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UIStackView *headerIdentityRow;
@property (nonatomic, strong) UILabel *resultLabel;
@property (nonatomic, strong) NSMutableSet<NSString *> *pendingFavoriteRemovals;
@property (nonatomic, strong) NSMutableSet<NSString *> *pendingCartAdds;
@property (nonatomic, strong) UIButton *refreshButton;

@property (nonatomic, assign) PPMyItemsContentState contentState;
@property (nonatomic, strong, nullable) NSError *contentError;
@property (nonatomic, assign) NSUInteger requestGeneration;
@property (nonatomic, assign) BOOL showsAllFavoriteCategories;
@property (nonatomic, assign) BOOL hasLoadedOnce;
@property (nonatomic, assign) BOOL entrancePrepared;
@property (nonatomic, assign) BOOL entranceCompleted;
@property (nonatomic, strong) NSMutableSet<NSIndexPath *> *pendingEntranceIndexPaths;

@end

@implementation MyItemsViewController

#pragma mark - Initialization

- (instancetype)initWithMode:(MyItemsMode)mode
{
    self = [super init];
    if (self) {
        _mode = mode;
        _viewType = ViewTypeAds;
        _showsAllFavoriteCategories = mode == MyItemsModeFavorites;
        _items = @[];
        _rawItems = @[];
        _pendingEntranceIndexPaths = [NSMutableSet set];
        _pendingFavoriteRemovals = [NSMutableSet set];
        _pendingCartAdds = [NSMutableSet set];
    }
    return self;
}

- (instancetype)initWithMode:(MyItemsMode)mode viewType:(ViewType)viewType
{
    self = [self initWithMode:mode];
    if (self) {
        if (viewType == ViewTypeAccess || viewType == ViewTypeFood) {
            _viewType = mode == MyItemsModeFavorites ? ViewTypeAccess : ViewTypeAds;
        } else {
            _viewType = viewType;
        }
        _showsAllFavoriteCategories = NO;
    }
    return self;
}

#pragma mark - Lifecycle

- (void)viewDidLoad
{
    [super viewDidLoad];

    if (self.mode == MyItemsModeMyAds) {
        self.view.backgroundColor = AppBackgroundClr ?: UIColor.systemBackgroundColor;
        self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];

        self.myAdsHostingController = [PPMyAdsNextGenHostingController new];
        [self addChildViewController:self.myAdsHostingController];
        self.myAdsHostingController.view.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:self.myAdsHostingController.view];

        [NSLayoutConstraint activateConstraints:@[
            [self.myAdsHostingController.view.topAnchor constraintEqualToAnchor:self.view.topAnchor],
            [self.myAdsHostingController.view.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
            [self.myAdsHostingController.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
            [self.myAdsHostingController.view.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
        ]];
        [self.myAdsHostingController didMoveToParentViewController:self];
        return;
    }

    [self setupBaseUI];
    [self setupHeader];
    [self setupSegmentedControl];
    [self setupCollectionView];
    [self setupStateView];
    [self prepareEntranceStateIfNeeded];
    [self fetchDataForCurrentSegment];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];

    if (self.mode == MyItemsModeMyAds) {
        [self.navigationController setNavigationBarHidden:YES animated:animated];
        [self.myAdsHostingController refreshState];
        return;
    }

    NSString *title = kLang(@"myitems_dock_title");
    BOOL isNavigationRoot =
        self.navigationController.viewControllers.firstObject == self;
    BOOL shouldHideBackButton =
        isNavigationRoot || self.hidesBackButtonWhenOpenedFromHomeDeck;
    self.navigationItem.hidesBackButton = shouldHideBackButton;
    [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto
                     button:nil
                      title:title
                   showBack:!shouldHideBackButton];

    if ((self.hasLoadedOnce && self.contentState != PPMyItemsContentStateLoading) ||
        (self.contentState == PPMyItemsContentStateSignedOut && [UserManager sharedManager].currentUser.ID.length > 0)) {
        [self fetchDataForCurrentSegment];
    }
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (self.mode != MyItemsModeMyAds) {
        [self runEntranceIfNeeded];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];

    if (self.mode == MyItemsModeMyAds) {
        [self.navigationController setNavigationBarHidden:NO animated:animated];
        return;
    }

    for (UICollectionViewCell *cell in self.collectionView.visibleCells) {
        if ([PPUniversalCell pp_isUniversalCell:cell]) {
            [(PPUniversalCell *)cell stopMediaPlayback];
        }
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];

    BOOL contentSizeChanged =
        previousTraitCollection &&
        ![previousTraitCollection.preferredContentSizeCategory
            isEqualToString:self.traitCollection.preferredContentSizeCategory];
    if (contentSizeChanged) {
        [self.collectionView.collectionViewLayout invalidateLayout];
        [self pp_styleSegment:self.segmentedControl];
    }
}

#pragma mark - UI Setup

- (void)setupBaseUI
{
    self.view.backgroundColor = AppBackgroundClr;
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
}

- (CGFloat)pp_horizontalContentInset
{
    return self.mode == MyItemsModeMyAds
        ? PPMyItemsMyAdsHorizontalInset
        : PPScreenMargin;
}

- (void)setupHeader
{
    UIView *header = [UIView new];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    header.accessibilityIdentifier = @"myitems.library.header";
    [self.view addSubview:header];
    self.headerView = header;

    UIView *plate = [UIView new];
    plate.translatesAutoresizingMaskIntoConstraints = NO;
    plate.backgroundColor = [PPMyItemsAccentColor() colorWithAlphaComponent:0.09];
    PPApplyContinuousCorners(plate, PPCornerSmall);
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium]]];
    icon.tintColor = PPMyItemsAccentColor();
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.isAccessibilityElement = NO;
    [plate addSubview:icon];

    UILabel *caption = [UILabel new];
    caption.font = PPMyItemsScaledFont([GM boldFontWithSize:18], UIFontTextStyleHeadline);
    caption.adjustsFontForContentSizeCategory = YES;
    caption.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    caption.text = kLang(@"myitems_orion_library");
    caption.numberOfLines = 0;
    caption.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *result = [UILabel new];
    result.font = PPMyItemsScaledFont([GM MidFontWithSize:14], UIFontTextStyleSubheadline);
    result.adjustsFontForContentSizeCategory = YES;
    result.textColor = AppSecondaryTextClr ?: UIColor.secondaryLabelColor;
    result.numberOfLines = 0;
    result.accessibilityTraits = UIAccessibilityTraitUpdatesFrequently;
    self.resultLabel = result;
    UIStackView *identity = [[UIStackView alloc] initWithArrangedSubviews:@[caption, result]];
    identity.axis = UILayoutConstraintAxisVertical;
    identity.spacing = 2;
    [identity setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIButton *refresh = [UIButton buttonWithType:UIButtonTypeSystem];
    refresh.translatesAutoresizingMaskIntoConstraints = NO;
    refresh.tintColor = PPMyItemsAccentColor();
    [refresh setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
    refresh.backgroundColor = AppForgroundColr ?: UIColor.secondarySystemBackgroundColor;
    PPApplyContinuousCorners(refresh, PPCornerSmall);
    refresh.accessibilityLabel = kLang(@"myitems_refresh_accessibility");
    [refresh addTarget:self action:@selector(refreshTriggered) forControlEvents:UIControlEventTouchUpInside];
    self.refreshButton = refresh;

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[plate, identity, refresh]];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = PPSpaceSM;
    [header addSubview:row];
    self.headerIdentityRow = row;

    CGFloat inset = [self pp_horizontalContentInset];
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:PPSpaceSM],
        [header.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:inset],
        [header.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-inset],
        [row.topAnchor constraintEqualToAnchor:header.topAnchor],
        [row.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [plate.widthAnchor constraintEqualToConstant:44],
        [plate.heightAnchor constraintEqualToConstant:44],
        [icon.centerXAnchor constraintEqualToAnchor:plate.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:24],
        [icon.heightAnchor constraintEqualToConstant:24],
        [refresh.widthAnchor constraintEqualToConstant:44],
        [refresh.heightAnchor constraintEqualToConstant:44]
    ]];
}

- (void)setupSegmentedControl
{
    // All was previously an invisible default; expose the same existing data mode.
    NSArray<NSString *> *titles = @[kLang(@"All"), kLang(@"Ads"), kLang(@"For Adoption"), kLang(@"myitems_orion_products")];
    self.segmentedControl = [[UISegmentedControl alloc] initWithItems:titles];
    self.segmentedControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.segmentedControl.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [self.segmentedControl addTarget:self action:@selector(segmentChanged:)
                    forControlEvents:UIControlEventValueChanged];
    [self pp_styleSegment:self.segmentedControl];
    [self.headerView addSubview:self.segmentedControl];

    [NSLayoutConstraint activateConstraints:@[
        [self.segmentedControl.topAnchor constraintEqualToAnchor:self.headerIdentityRow.bottomAnchor constant:PPSpaceMD],
        [self.segmentedControl.leadingAnchor constraintEqualToAnchor:self.headerView.leadingAnchor],
        [self.segmentedControl.trailingAnchor constraintEqualToAnchor:self.headerView.trailingAnchor],
        [self.segmentedControl.heightAnchor constraintGreaterThanOrEqualToConstant:48.0],
        [self.segmentedControl.bottomAnchor constraintEqualToAnchor:self.headerView.bottomAnchor constant:-PPSpaceMD]
    ]];

    self.segmentedControl.selectedSegmentIndex = self.showsAllFavoriteCategories ? 0
        : (self.viewType == ViewTypeAdopt ? 2 : (self.viewType == ViewTypeAccess || self.viewType == ViewTypeFood ? 3 : 1));
    self.segmentedControl.accessibilityLabel = kLang(@"myitems_segment_accessibility");
}

- (void)setupCollectionView
{
    self.collectionView =
        [[UICollectionView alloc] initWithFrame:CGRectZero
                           collectionViewLayout:[self createFavoritesLayout]];
    self.collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    self.collectionView.delegate = self;
    self.collectionView.dataSource = self;
    self.collectionView.backgroundColor = UIColor.clearColor;
    self.collectionView.alwaysBounceVertical = YES;
    self.collectionView.showsVerticalScrollIndicator = YES;
    self.collectionView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.collectionView.contentInset = UIEdgeInsetsMake(0, 0, PPSpaceXL, 0);

    [PPUniversalCell pp_registerInCollectionView:self.collectionView];
    [self.collectionView registerClass:PPMyItemsSkeletonCell.class
            forCellWithReuseIdentifier:@"PPMyItemsSkeletonCell"];

    UIRefreshControl *refreshControl = [UIRefreshControl new];
    refreshControl.tintColor = AppPrimaryClr;
    refreshControl.accessibilityLabel = kLang(@"myitems_refresh_accessibility");
    [refreshControl addTarget:self
                       action:@selector(refreshTriggered)
             forControlEvents:UIControlEventValueChanged];
    self.collectionView.refreshControl = refreshControl;
    self.refreshControl = refreshControl;

    [self.view addSubview:self.collectionView];
    [NSLayoutConstraint activateConstraints:@[
        [self.collectionView.topAnchor constraintEqualToAnchor:self.headerView.bottomAnchor],
        [self.collectionView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.collectionView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.collectionView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor]
    ]];
}

- (UICollectionViewFlowLayout *)createFavoritesLayout
{
    UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
    layout.minimumInteritemSpacing = PPMyItemsGridInteritemSpacing;
    layout.minimumLineSpacing = PPMyItemsGridVerticalSpacing;
    layout.estimatedItemSize = CGSizeZero;
    return layout;
}

- (CGFloat)pp_favoritesItemWidthForCollection:(UICollectionView *)collection
{
    CGFloat width = CGRectGetWidth(collection.bounds);
    CGFloat available = MAX(1, width - 2 * [self pp_horizontalContentInset]);
    BOOL accessibility = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    if (accessibility || available < 300) return available;
    if (self.contentState == PPMyItemsContentStateContent && self.items.count == 1) {
        return MIN(available, 300);
    }
    NSUInteger columns = available >= 690 ? 3 : 2;
    return floor((available - (columns - 1) * PPMyItemsGridInteritemSpacing) / columns);
}

- (UIEdgeInsets)collectionView:(UICollectionView *)collectionView
                        layout:(UICollectionViewLayout *)layout
        insetForSectionAtIndex:(NSInteger)section
{
    CGFloat inset = [self pp_horizontalContentInset];
    if (self.contentState == PPMyItemsContentStateContent && self.items.count == 1) {
        inset = MAX(inset, floor((CGRectGetWidth(collectionView.bounds) -
                    [self pp_favoritesItemWidthForCollection:collectionView]) / 2));
    }
    return UIEdgeInsetsMake(PPSpaceSM, inset, PPSpaceMD, inset);
}

- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)layout
  sizeForItemAtIndexPath:(NSIndexPath *)indexPath
{
    CGFloat width = [self pp_favoritesItemWidthForCollection:collectionView];
    CGFloat height = width + 145;
    if (self.contentState == PPMyItemsContentStateLoading) {
        return CGSizeMake(width, height);
    }
    if (indexPath.item < self.items.count) {
        PPUniversalCellViewModel *model = self.items[indexPath.item];
        if (@available(iOS 16.0, *)) {
            height = [PPUniversalCardHostingCell discoveryFittingHeightForViewModel:model
                           width:width
                           contentSizeCategory:self.traitCollection.preferredContentSizeCategory
                           dataViewPresentation:NO];
        } else if (UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)) {
            height = width + 320;
        }
    }
    return CGSizeMake(width, MAX(1, ceil(height)));
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator
{
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [coordinator animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        [self.collectionView.collectionViewLayout invalidateLayout];
    } completion:nil];
}

- (void)setupStateView
{
    PPMyItemsStateView *stateView = [PPMyItemsStateView new];
    [self.view addSubview:stateView];
    self.stateView = stateView;

    [NSLayoutConstraint activateConstraints:@[
        [stateView.topAnchor constraintEqualToAnchor:self.headerView.bottomAnchor],
        [stateView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [stateView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [stateView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor]
    ]];
}

#pragma mark - Motion

- (void)prepareEntranceStateIfNeeded
{
    if (self.entranceCompleted || self.entrancePrepared) {
        return;
    }
    self.entrancePrepared = YES;
    // Keep navigation and category controls available immediately. Content owns its existing state transition.
}

- (void)runEntranceIfNeeded
{
    if (self.entranceCompleted) {
        return;
    }
    self.entranceCompleted = YES;
    [self.view layoutIfNeeded];
}

- (void)prepareItemEntrances
{
    [self.pendingEntranceIndexPaths removeAllObjects];
    NSUInteger count = self.mode == MyItemsModeFavorites || UIAccessibilityIsReduceMotionEnabled() ? 0 : MIN(self.items.count, 8);
    for (NSUInteger index = 0; index < count; index++) {
        [self.pendingEntranceIndexPaths addObject:[NSIndexPath indexPathForItem:index inSection:0]];
    }
}

#pragma mark - Actions

- (void)segmentChanged:(UISegmentedControl *)sender
{
    NSInteger selected = sender.selectedSegmentIndex;
    if (selected < 0 || selected > 3) {
        return;
    }
    self.showsAllFavoriteCategories = selected == 0;
    self.viewType = selected == 3 ? ViewTypeAccess : (selected == 2 ? ViewTypeAdopt : ViewTypeAds);
    [self.collectionView setContentOffset:CGPointZero animated:NO];

    UISelectionFeedbackGenerator *feedback = [UISelectionFeedbackGenerator new];
    [feedback selectionChanged];
    [self fetchDataForCurrentSegment];
}

- (void)refreshTriggered
{
    [self fetchDataForCurrentSegment];
}

- (void)retryTapped
{
    [self fetchDataForCurrentSegment];
}

- (void)signInTapped
{
    [UserManager showPromptOnTopController];
}

#pragma mark - Data Fetching

- (void)fetchDataForCurrentSegment
{
    NSString *userID =
        [[UserManager sharedManager].currentUser.ID
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (userID.length == 0) {
        self.requestGeneration += 1;
        self.contentError = nil;
        self.rawItems = @[];
        self.items = @[];
        [self finishRefreshControl];
        [self applyContentState:PPMyItemsContentStateSignedOut animated:YES];
        return;
    }

    NSUInteger request = ++self.requestGeneration;
    [self applyContentState:PPMyItemsContentStateLoading animated:self.hasLoadedOnce];

    __weak typeof(self) weakSelf = self;
    void (^completion)(NSArray *, NSError *) = ^(NSArray *fetchedItems, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || request != strongSelf.requestGeneration) {
                return;
            }

            strongSelf.hasLoadedOnce = YES;
            strongSelf.contentError = error;
            [strongSelf finishRefreshControl];

            if (error) {
                [strongSelf applyContentState:PPMyItemsContentStateError animated:YES];
                return;
            }

            strongSelf.rawItems = fetchedItems ?: @[];
            strongSelf.items =
                [strongSelf pp_generateUniversalModelsArrayFromArray:strongSelf.rawItems];
            [strongSelf prepareItemEntrances];
            [strongSelf applyContentState:
                strongSelf.items.count > 0
                    ? PPMyItemsContentStateContent
                    : PPMyItemsContentStateEmpty
                                  animated:YES];
        });
    };

    if (self.mode == MyItemsModeMyAds) {
        switch (self.viewType) {
            case ViewTypeAds: {
                [PetAdManager fetchAdsForUserID:userID
                                      completion:^(NSArray *items) {
                    completion(items, nil);
                }];
                break;
            }
            case ViewTypeAccess: {
                [PetAccessoryManager fetchAccessoriesForUserID:userID
                                                 accessKindType:AccessTypeAccessory
                                                     completion:^(NSArray *items) {
                    completion(items, nil);
                }];
                break;
            }
            case ViewTypeFood: {
                [PetAccessoryManager fetchAccessoriesForUserID:userID
                                                 accessKindType:AccessTypeFood
                                                     completion:^(NSArray *items) {
                    completion(items, nil);
                }];
                break;
            }
            case ViewTypeAdopt: {
                [AdoptPetManager.shared fetchPetsForUserID:userID
                                                completion:^(NSArray *pets, NSError *error) {
                    completion(pets, error);
                }];
                break;
            }
        }
        return;
    }

    if (self.showsAllFavoriteCategories) {
        [self fetchAllFavoritesForUserID:userID
                                 request:request
                              completion:completion];
        return;
    }

    if (self.viewType == ViewTypeAdopt) {
        [self pp_fetchSavedAdoptionPetsForUserID:userID completion:completion];
        return;
    }
    NSString *collection = @"";
    switch (self.viewType) {
        case ViewTypeAds:
            collection = @"favoritesAds";
            break;
        case ViewTypeAccess:
        case ViewTypeFood:
            collection = @"favoritesAccessories";
            break;
        case ViewTypeAdopt:
            collection = @"favoritesAdoptPets";
            break;
    }

    [PetAdManager fetchFavoriteAdIDsForUserID:userID
                                   collection:collection
                                   completion:^(NSArray<NSString *> *adIDs) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || request != strongSelf.requestGeneration) {
            return;
        }
        if (adIDs.count == 0) {
            completion(@[], nil);
            return;
        }

        switch (strongSelf.viewType) {
            case ViewTypeAds: {
                [PetAdManager fetchAdsWithIDs:adIDs
                                   completion:^(NSArray *items) {
                    completion(items, nil);
                }];
                break;
            }
            case ViewTypeAccess:
            case ViewTypeFood: {
                [PetAccessoryManager fetchAccessoriesWithIDs:adIDs
                                                   completion:^(NSArray *items) {
                    completion(items, nil);
                }];
                break;
            }
            case ViewTypeAdopt: {
                [AdoptPetManager.shared fetchPetsWithIDs:adIDs
                                               completion:^(NSArray *pets, NSError *error) {
                    completion(pets, error);
                }];
                break;
            }
        }
    }];
}

- (void)pp_fetchSavedAdoptionPetsForUserID:(NSString *)userID
                                    completion:(void (^)(NSArray *, NSError *))completion
{
    // Retain access to previously saved legacy records without creating new
    // legacy documents. The server-owned Community list is the new authority.
    [AdoptPetManager.shared fetchSavedPetsWithCompletion:^(NSArray<AdoptPetModel *> *canonical, NSError *canonicalError) {
        if (![[UserManager sharedManager].currentUser.ID isEqualToString:userID]) {
            completion(@[], canonicalError); return;
        }
        [PetAdManager fetchFavoriteAdIDsForUserID:userID collection:@"favoritesAdoptPets"
            completion:^(NSArray<NSString *> *legacyIDs) {
            NSMutableSet *known = [NSMutableSet set];
            for (AdoptPetModel *pet in canonical) if (pet.documentID.length) [known addObject:pet.documentID];
            NSMutableArray *remaining = [NSMutableArray array];
            for (NSString *identifier in legacyIDs) if (![known containsObject:identifier]) [remaining addObject:identifier];
            [AdoptPetManager.shared fetchPetsWithIDs:remaining completion:^(NSArray *legacy, NSError *legacyError) {
                NSMutableArray *combined = [NSMutableArray arrayWithArray:canonical ?: @[]];
                [combined addObjectsFromArray:legacy ?: @[]];
                completion(combined.copy, combined.count ? nil : (canonicalError ?: legacyError));
            }];
        }];
    }];
}

- (void)fetchAllFavoritesForUserID:(NSString *)userID
                           request:(NSUInteger)request
                        completion:(void (^)(NSArray *, NSError *))completion
{
    dispatch_group_t group = dispatch_group_create();
    __block NSArray *ads = @[];
    __block NSArray *accessories = @[];
    __block NSArray *adoptionPets = @[];
    __block NSError *adoptionError = nil;
    __weak typeof(self) weakSelf = self;

    dispatch_group_enter(group);
    [PetAdManager fetchFavoriteAdIDsForUserID:userID
                                   collection:@"favoritesAds"
                                   completion:^(NSArray<NSString *> *identifiers) {
        if (identifiers.count == 0) {
            dispatch_group_leave(group);
            return;
        }
        [PetAdManager fetchAdsWithIDs:identifiers
                           completion:^(NSArray *items) {
            ads = items ?: @[];
            dispatch_group_leave(group);
        }];
    }];

    dispatch_group_enter(group);
    [PetAdManager fetchFavoriteAdIDsForUserID:userID
                                   collection:@"favoritesAccessories"
                                   completion:^(NSArray<NSString *> *identifiers) {
        if (identifiers.count == 0) {
            dispatch_group_leave(group);
            return;
        }
        [PetAccessoryManager fetchAccessoriesWithIDs:identifiers
                                           completion:^(NSArray *items) {
            accessories = items ?: @[];
            dispatch_group_leave(group);
        }];
    }];

    dispatch_group_enter(group);
    [self pp_fetchSavedAdoptionPetsForUserID:userID completion:^(NSArray *pets, NSError *error) {
        adoptionPets = pets ?: @[];
        adoptionError = error;
        dispatch_group_leave(group);
    }];

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || request != strongSelf.requestGeneration) {
            return;
        }
        NSMutableArray *combined = [NSMutableArray array];
        [combined addObjectsFromArray:ads];
        [combined addObjectsFromArray:accessories];
        [combined addObjectsFromArray:adoptionPets];
        NSError *resolvedError = combined.count == 0 ? adoptionError : nil;
        completion(combined.copy, resolvedError);
    });
}

- (void)finishRefreshControl
{
    if (self.refreshControl.isRefreshing) {
        [self.refreshControl endRefreshing];
    }
}

- (void)applyContentState:(PPMyItemsContentState)state animated:(BOOL)animated
{
    self.contentState = state;
    self.refreshButton.enabled = state != PPMyItemsContentStateLoading;
    [self.collectionView.collectionViewLayout invalidateLayout];
    BOOL showsCollection =
        state == PPMyItemsContentStateLoading || state == PPMyItemsContentStateContent;
    self.collectionView.hidden = !showsCollection;
    self.collectionView.userInteractionEnabled = state == PPMyItemsContentStateContent;
    self.stateView.hidden = showsCollection;

    [self updateResultLabel];
    if (!showsCollection) {
        [self configureStateViewForState:state];
    }

    void (^updates)(void) = ^{
        self.collectionView.alpha = showsCollection ? 1.0 : 0.0;
        self.stateView.alpha = showsCollection ? 0.0 : 1.0;
        self.stateView.transform = CGAffineTransformIdentity;
    };

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        if (!showsCollection) {
            self.stateView.alpha = 0.0;
            self.stateView.transform = CGAffineTransformMakeTranslation(0.0, 8.0);
        }
        [UIView transitionWithView:self.collectionView
                          duration:0.18
                           options:UIViewAnimationOptionTransitionCrossDissolve |
                                   UIViewAnimationOptionBeginFromCurrentState |
                                   UIViewAnimationOptionAllowUserInteraction
                        animations:^{
            [self.collectionView reloadData];
            updates();
        } completion:nil];
    } else {
        [self.collectionView reloadData];
        updates();
    }
}

- (void)updateResultLabel
{
    NSString *text = @"";
    switch (self.contentState) {
        case PPMyItemsContentStateLoading:
            text = kLang(@"myitems_loading");
            break;
        case PPMyItemsContentStateContent:
            text = self.items.count == 1
                ? kLang(@"myitems_count_single")
                : [NSString stringWithFormat:kLang(@"myitems_count_format"),
                   (long)self.items.count];
            break;
        case PPMyItemsContentStateEmpty:
            text = [NSString stringWithFormat:kLang(@"myitems_count_format"), 0L];
            break;
        case PPMyItemsContentStateError:
            text = kLang(@"myitems_status_unavailable");
            break;
        case PPMyItemsContentStateSignedOut:
            text = kLang(@"myitems_status_signin");
            break;
    }
    self.resultLabel.text = text;
    self.resultLabel.accessibilityLabel = text;
}

- (void)configureStateViewForState:(PPMyItemsContentState)state
{
    switch (state) {
        case PPMyItemsContentStateEmpty: {
            BOOL isAds = self.mode == MyItemsModeMyAds;
            [self.stateView
                configureWithSymbol:isAds ? @"square.stack.3d.up" : @"heart"
                              title:kLang(isAds ? @"myitems_empty_ads_title" : @"myitems_empty_favorites_title")
                           subtitle:kLang(isAds ? @"myitems_empty_ads_subtitle" :
                               (self.showsAllFavoriteCategories ? @"myitems_empty_favorites_subtitle" :
                               (self.viewType == ViewTypeAdopt ? @"myitems_orion_empty_adoption" :
                               (self.viewType == ViewTypeAccess || self.viewType == ViewTypeFood ? @"myitems_orion_empty_products" : @"myitems_orion_empty_ads"))))
                        actionTitle:nil
                             target:nil
                             action:nil];
            break;
        }
        case PPMyItemsContentStateError:
            [self.stateView
                configureWithSymbol:@"arrow.clockwise"
                              title:kLang(@"myitems_error_title")
                           subtitle:kLang(@"myitems_error_subtitle")
                        actionTitle:kLang(@"Retry")
                             target:self
                             action:@selector(retryTapped)];
            break;
        case PPMyItemsContentStateSignedOut:
            [self.stateView
                configureWithSymbol:@"person.crop.circle"
                              title:kLang(@"myitems_signin_title")
                           subtitle:kLang(@"myitems_signin_subtitle")
                        actionTitle:kLang(@"auth_signin_required_action")
                             target:self
                             action:@selector(signInTapped)];
            break;
        case PPMyItemsContentStateLoading:
        case PPMyItemsContentStateContent:
            break;
    }
}

#pragma mark - UICollectionViewDataSource

- (NSInteger)collectionView:(UICollectionView *)collectionView
     numberOfItemsInSection:(NSInteger)section
{
    return self.contentState == PPMyItemsContentStateLoading
        ? PPMyItemsSkeletonCount
        : self.items.count;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                           cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (self.contentState == PPMyItemsContentStateLoading) {
        return [collectionView
            dequeueReusableCellWithReuseIdentifier:@"PPMyItemsSkeletonCell"
                                      forIndexPath:indexPath];
    }

    PPUniversalCellViewModel *viewModel = self.items[indexPath.item];
    PPUniversalCell *cell = (PPUniversalCell *)[PPUniversalCell pp_dequeueFromCollectionView:collectionView indexPath:indexPath];
    cell.delegate = self;
    cell.forceShowsOwnerMenuButton = self.mode == MyItemsModeMyAds;
    cell.showsSubtitle = YES;
    viewModel.indexPath = indexPath;
    [cell applyViewModel:viewModel
                 context:viewModel.modelContext
              layoutMode:PPCellLayoutModePinterest
            discountMode:PPDiscountStyleBadge
             imageLoader:^(UIImageView *imageView,
                           NSString *urlString,
                           __unused UIImage *placeholder,
                           __unused UIView *card) {
        [[PPImageLoaderManager shared] setImageOnImageView:imageView
                                                       url:urlString
                                                complation:nil];
    }];
    UICollectionViewCell *resolvedCell = cell;

    if ([self.pendingEntranceIndexPaths containsObject:indexPath]) {
        resolvedCell.alpha = 0.0;
        resolvedCell.transform =
            CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, 10.0),
                                    CGAffineTransformMakeScale(0.985, 0.985));
    } else {
        resolvedCell.alpha = 1.0;
        resolvedCell.transform = CGAffineTransformIdentity;
    }
    return resolvedCell;
}

#pragma mark - UICollectionViewDelegate

- (void)collectionView:(UICollectionView *)collectionView
       willDisplayCell:(UICollectionViewCell *)cell
    forItemAtIndexPath:(NSIndexPath *)indexPath
{
    if ([cell isKindOfClass:PPMyItemsSkeletonCell.class]) {
        [(PPMyItemsSkeletonCell *)cell startAnimating];
        return;
    }
    if (![self.pendingEntranceIndexPaths containsObject:indexPath]) {
        return;
    }
    [self.pendingEntranceIndexPaths removeObject:indexPath];

    NSTimeInterval delay = MIN(indexPath.item, 5) * 0.035;
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0.0 : 0.34
                          delay:delay
                        options:UIViewAnimationOptionCurveEaseOut |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        cell.alpha = 1.0;
        cell.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)collectionView:(UICollectionView *)collectionView
  didEndDisplayingCell:(UICollectionViewCell *)cell
    forItemAtIndexPath:(NSIndexPath *)indexPath
{
    if ([cell isKindOfClass:PPMyItemsSkeletonCell.class]) {
        [(PPMyItemsSkeletonCell *)cell stopAnimating];
    } else if ([PPUniversalCell pp_isUniversalCell:cell]) {
        [(PPUniversalCell *)cell stopMediaPlayback];
    }
}

- (void)collectionView:(UICollectionView *)collectionView
didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (self.contentState != PPMyItemsContentStateContent ||
        indexPath.item >= (NSInteger)self.rawItems.count) {
        return;
    }

    [self pp_openDetailsForObject:self.rawItems[indexPath.item]];
}

- (void)pp_openDetailsForObject:(id)object
{
    if (!object) {
        return;
    }

    if ([object isKindOfClass:PetAd.class] ||
        [object isKindOfClass:PetAccessory.class]) {
        [PPOverlayCoordinator pp_openDetailForObject:object
                                             fromVC:self
                                         routingNav:nil];
        return;
    }

    if ([object isKindOfClass:AdoptPetModel.class]) {
        AdoptPetModel *model = (AdoptPetModel *)object;
        NSString *currentUserID = [UserManager sharedManager].currentUser.ID ?: @"";
        BOOL isOwner =
            self.mode == MyItemsModeMyAds ||
            (model.ownerID.length > 0 && [model.ownerID isEqualToString:currentUserID]);
        AdoptPetDetailsViewController *viewController =
            [[AdoptPetDetailsViewController alloc] initWithModel:model
                                                         isOwner:isOwner];
        if (!isOwner) {
            [viewController openDetailsFrom:self];
            return;
        }
        viewController.modalPresentationStyle = UIModalPresentationPageSheet;
        if (@available(iOS 15.0, *)) {
            UISheetPresentationController *sheet =
                viewController.sheetPresentationController;
            sheet.detents = @[[UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = PPCornerCard;
            sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
            sheet.prefersEdgeAttachedInCompactHeight = YES;
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = NO;
        }
        [self presentViewController:viewController animated:YES completion:nil];
    }
}

#pragma mark - PPUniversalCellDelegate

- (void)PPUniversalCell_removeSavedFavorite:(PPUniversalCellViewModel *)model
{
    if (self.mode != MyItemsModeFavorites || self.presentedViewController) return;
    id object = model.ModelObject;
    NSString *identifier = nil;
    NSString *collection = nil;
    if ([object isKindOfClass:PetAccessory.class]) {
        identifier = ((PetAccessory *)object).accessoryID;
        collection = @"favoritesAccessories";
    } else if ([object isKindOfClass:PetAd.class]) {
        identifier = ((PetAd *)object).adID;
        collection = @"favoritesAds";
    } else if ([object isKindOfClass:AdoptPetModel.class]) {
        identifier = ((AdoptPetModel *)object).documentID;
        collection = @"favoritesAdoptPets";
    }
    NSString *userID = [UserManager sharedManager].currentUser.ID;
    if (!userID.length) { [self signInTapped]; return; }
    if (!identifier.length || !collection.length) return;
    NSString *key = [NSString stringWithFormat:@"%@/%@/%@", userID, collection, identifier];
    if ([self.pendingFavoriteRemovals containsObject:key]) return;

    [self.pendingFavoriteRemovals addObject:key];
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showActionSheetIn:self title:kLang(@"myitems_orion_remove_title")
        subtitle:kLang(@"myitems_orion_remove_message") actions:@[kLang(@"myitems_orion_remove")]
        actionStyles:@[@(PPAlertActionStyleDestructive)] cancelTitle:kLang(@"myitems_orion_keep")
        completion:^(NSInteger choice) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (choice != 0 || ![[UserManager sharedManager].currentUser.ID isEqualToString:userID]) {
            [self.pendingFavoriteRemovals removeObject:key]; return;
        }
        void (^finishRemoval)(NSError *) = ^(NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                [self.pendingFavoriteRemovals removeObject:key];
                if (![[UserManager sharedManager].currentUser.ID isEqualToString:userID]) return;
                if (error) {
                    if (self.viewIfLoaded.window) {
                        [PPAlertHelper showErrorIn:self title:kLang(@"Error")
                            subtitle:kLang(@"myitems_orion_remove_failed")];
                    }
                    return;
                }
                [[NSNotificationCenter defaultCenter] postNotificationName:@"PPUniversalFavoriteChanged" object:nil
                    userInfo:@{@"userID":[PPUniversalCellSwiftUIBridge favoriteUserID], @"collection":collection,
                               @"itemID":identifier, @"saved":@NO}];
                // Invalidate any fetch that may have started before the write completed.
                if (self.contentState == PPMyItemsContentStateLoading) {
                    [self fetchDataForCurrentSegment];
                } else {
                    NSUInteger index = [self.rawItems indexOfObjectIdenticalTo:object];
                    if (index == NSNotFound) {
                        [self fetchDataForCurrentSegment];
                    } else {
                        self.requestGeneration += 1;
                        NSMutableArray *next = self.rawItems.mutableCopy;
                        [next removeObjectAtIndex:index];
                        self.rawItems = next.copy;
                        self.items = [self pp_generateUniversalModelsArrayFromArray:self.rawItems];
                        [self applyContentState:self.items.count ? PPMyItemsContentStateContent : PPMyItemsContentStateEmpty animated:YES];
                    }
                }
                if (self.viewIfLoaded.window) {
                    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, kLang(@"myitems_orion_removed"));
                }
            });
        };
        if ([collection isEqualToString:@"favoritesAdoptPets"]) {
            [PPUniversalCellSwiftUIBridge removeSavedAdoptionItem:identifier completion:finishRemoval];
        } else {
            [PetAdManager removeFavoriteAdWithID:identifier collection:collection forUserID:userID completion:finishRemoval];
        }
    }];
}

- (void)PPUniversalCell_tapFavorite:(PPUniversalCellViewModel *)model
{
    [self PPUniversalCell_removeSavedFavorite:model];
}

- (void)PPUniversalCell_commitQuantity:(PPUniversalCellViewModel *)model
                              quantity:(NSInteger)quantity
                            completion:(PPUniversalCartCompletion)completion
{
    [self pp_favoritesApplyQuantity:quantity toModel:model completion:completion];
}

- (void)PPUniversalCell_changeQuantity:(PPUniversalCellViewModel *)model quantity:(NSInteger)quantity
{
    [self pp_favoritesApplyQuantity:quantity toModel:model completion:nil];
}

- (void)pp_favoritesApplyQuantity:(NSInteger)quantity
                         toModel:(PPUniversalCellViewModel *)model
                      completion:(PPUniversalCartCompletion _Nullable)completion
{
    if (self.mode != MyItemsModeFavorites ||
        ![PPUniversalCellSwiftUIBridge usesQuantityControlForViewModel:model] ||
        model.requiresVariantSelection || quantity < 0) {
        if (completion) completion(NO, NO);
        return;
    }
    PetAccessory *accessory = model.ModelObject;
    NSString *identifier = [accessory.accessoryID copy];
    if (!identifier.length) {
        if (completion) completion(NO, NO);
        return;
    }
    if (![UserManager sharedManager].isUserLoggedIn) {
        [self signInTapped];
        [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
        if (completion) completion(NO, NO);
        return;
    }
    if ([self.pendingCartAdds containsObject:identifier]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
        if (completion) completion(NO, NO);
        return;
    }
    NSInteger stock = MAX(accessory.quantity, 0);
    if (quantity > 0 && (!accessory.isPurchasable || stock <= 0 || stock == NSNotFound)) {
        if (!completion) [PPAlertHelper showWarningIn:self title:kLang(@"Out of stock") subtitle:@""];
        [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
        if (completion) completion(NO, NO);
        return;
    }
    if (quantity > stock) {
        if (completion) {
            completion(NO, NO);
            return;
        }
        [PPAlertHelper showInfoIn:self title:kLang(@"Only")
                         subtitle:[NSString stringWithFormat:@"%@ %ld %@", kLang(@"Only"), (long)stock, kLang(@"left in stock")]];
    }

    CartManager *cart = [CartManager sharedManager];
    CartItem *existing = [cart getCartItemForItemID:identifier];
    if (quantity == 0 && !existing) {
        [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
        if (completion) completion(NO, NO);
        return;
    }

    NSInteger safeQuantity = MIN(quantity, stock);
    BOOL adding = !existing;
    __weak typeof(self) weakSelf = self;
    PPUniversalCartCompletion finish = ^(BOOL accepted, BOOL didCancel) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (adding) [self.pendingCartAdds removeObject:identifier];
            [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
            if (completion) {
                if (accepted && self.viewIfLoaded.window) {
                    if (safeQuantity == 0) [PPFunc triggerWarningHaptic];
                    else if (safeQuantity == 1) [PPFunc triggerLightHaptic];
                    else [PPFunc triggerMediumHaptic];
                }
                completion(accepted, didCancel);
                return;
            }
            if (!self.viewIfLoaded.window || didCancel || safeQuantity == 0) return;
            if (!accepted) {
                NSString *message = adding ? kLang(@"myitems_orion_cart_failed") : kLang(@"myitems_orion_cart_update_failed");
                [PPAlertHelper showErrorIn:self title:kLang(@"Error") subtitle:message];
            } else if (adding) {
                [PPAddToCartSuccessToast showWithTitle:kLang(@"ItemAddedToCart") ?: @""];
            }
        });
    };

    void (^finishEdit)(BOOL) = ^(BOOL success) { finish(success, NO); };
    if (quantity == 0) {
        [cart removeItem:existing completion:finishEdit];
        return;
    }
    CartItem *item = [[CartItem alloc] initWithAccessory:accessory quantity:safeQuantity];
    if (existing) {
        [cart updateQuantity:safeQuantity forItem:item completion:finishEdit];
    } else {
        [self.pendingCartAdds addObject:identifier];
        [cart addItem:item presentingViewController:self completion:finish];
    }
}

- (void)PPUniversalCell_tapCard:(PPUniversalCellViewModel *)universalModel
{
    [self pp_openDetailsForObject:universalModel.ModelObject];
}

- (void)PPUniversalCell_tapEdit:(PPUniversalCellViewModel *)universalModel
{
    if (!universalModel.ModelObject) {
        return;
    }

    if ([universalModel.ModelObject isKindOfClass:PetAd.class]) {
        PetAd *ad = (PetAd *)universalModel.ModelObject;
        AddNewAd *viewController =
        [[AddNewAd alloc] init];
        viewController.mode = AdEditorModeEdit;
        viewController.editingAd = ad;
        viewController.delegate = self;
        UINavigationController *navigationController =
            [[UINavigationController alloc] initWithRootViewController:viewController];
        navigationController.modalPresentationStyle = UIModalPresentationFullScreen;
        [self presentViewController:navigationController animated:YES completion:nil];
    } else if ([universalModel.ModelObject isKindOfClass:PetAccessory.class]) {
        AddNewAccessory *viewController = [AddNewAccessory new];
        viewController.editingAccessory =
            (PetAccessory *)universalModel.ModelObject;
        UINavigationController *navigationController =
            [[UINavigationController alloc] initWithRootViewController:viewController];
        navigationController.modalPresentationStyle = UIModalPresentationFullScreen;
        [self presentViewController:navigationController animated:YES completion:nil];
    }
}

- (void)PPUniversalCell_tapDelete:(PPUniversalCellViewModel *)universalModel
{
    if (!universalModel.ModelObject) {
        return;
    }

    __weak typeof(self) weakSelf = self;
    [GM showDeleteConfirmationFrom:self
                             title:kLang(@"Confirm Deletion")
                           message:kLang(@"Are you sure you want to delete this item?")
                        completion:^(BOOL confirmed) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !confirmed) {
            return;
        }

        if ([universalModel.ModelObject isKindOfClass:PetAd.class]) {
            [[PetAdManager sharedManager]
                deletePetAd:(PetAd *)universalModel.ModelObject
                  completion:^(NSError *error) {
                if (!error) {
                    [strongSelf fetchDataForCurrentSegment];
                }
            }];
        } else if ([universalModel.ModelObject isKindOfClass:PetAccessory.class]) {
            PetAccessory *accessory =
                (PetAccessory *)universalModel.ModelObject;
            [[PetAccessoryManager sharedManager]
                deleteAccessory:accessory.accessoryID
                     completion:^(NSError *error) {
                if (!error) {
                    [strongSelf fetchDataForCurrentSegment];
                }
            }];
        }
    }];
}

- (void)PPUniversalCell_tapVisibilityToggle:(PPUniversalCellViewModel *)universalModel
{
    if (!universalModel.ModelObject) {
        return;
    }

    BOOL nextVisible = !universalModel.isPubliclyVisible;
    NSString *successMessage =
        nextVisible ? kLang(@"listing_visible_success") : kLang(@"listing_hidden_success");
    __weak typeof(self) weakSelf = self;
    void (^showResult)(NSError *) = ^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) {
                return;
            }
            if (error) {
                [PPAlertHelper showErrorIn:strongSelf
                                     title:kLang(@"Error")
                                  subtitle:error.localizedDescription
                                           ?: kLang(@"listing_visibility_failed")];
                return;
            }
            [strongSelf fetchDataForCurrentSegment];
            [AppManager.sharedInstance showSnakBar:successMessage
                                        withColor:GM.appPrimaryColor
                                      andDuration:0.6
                                    containerView:strongSelf.view];
        });
    };

    if ([universalModel.ModelObject isKindOfClass:PetAd.class]) {
        PetAd *ad = (PetAd *)universalModel.ModelObject;
        if (ad.adID.length == 0) {
            return;
        }
        [[PetAdManager sharedManager]
            updatePetAdID:ad.adID
               visibility:nextVisible ? PetAdVisibilityPublic : PetAdVisibilityHidden
               completion:showResult];
    } else if ([universalModel.ModelObject isKindOfClass:PetAccessory.class]) {
        PetAccessory *accessory = (PetAccessory *)universalModel.ModelObject;
        if (accessory.accessoryID.length == 0) {
            return;
        }
        [[PetAccessoryManager sharedManager]
            updateAccessoryID:accessory.accessoryID
              showInAppMarket:nextVisible
                   completion:showResult];
    } else if ([universalModel.ModelObject isKindOfClass:AdoptPetModel.class]) {
        AdoptPetModel *model = (AdoptPetModel *)universalModel.ModelObject;
        if (model.documentID.length == 0) {
            return;
        }
        [[AdoptPetManager shared]
            updatePetVisibilityWithID:model.documentID
                           visibility:nextVisible ? 0 : 1
                           completion:^(BOOL success, NSError *error) {
            showResult(success ? nil : error);
        }];
    }
}

- (void)PPUniversalCell_tapShare:(PPUniversalCellViewModel *)universalModel
{
    if (universalModel.ModelObject) {
        [PPAdSharingHelper shareItem:universalModel.ModelObject
                 fromViewController:self];
    }
}

#pragma mark - AddNewAdDelegate

- (void)addNewAd:(AddNewAd *)viewController didCreateAd:(PetAd *)ad
{
    [self fetchDataForCurrentSegment];
}

- (void)addNewAd:(AddNewAd *)viewController didUpdateAd:(PetAd *)ad
{
    [self fetchDataForCurrentSegment];
}

#pragma mark - Styling

- (void)pp_styleSegment:(UISegmentedControl *)segment
{
    if (!segment) {
        return;
    }
    segment.backgroundColor = AppForgroundColr ?: UIColor.secondarySystemBackgroundColor;
    segment.selectedSegmentTintColor = PPMyItemsAccentColor();
    PPApplyContinuousCorners(segment, PPCornerSmall);
    segment.clipsToBounds = YES;

    // Native selection/VoiceOver semantics are retained; cap the compact control's text
    // while the rest of the library and state content reflows at larger text sizes.
    UIFontMetrics *metrics = [UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline];
    UIFont *normalFont = [metrics scaledFontForFont:([GM MidFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0])
                                    maximumPointSize:19.0];
    UIFont *selectedFont = [metrics scaledFontForFont:([GM boldFontWithSize:15.0] ?: [UIFont boldSystemFontOfSize:15.0])
                                      maximumPointSize:19.0];
    [segment setTitleTextAttributes:@{
        NSForegroundColorAttributeName: AppSecondaryTextClr ?: UIColor.secondaryLabelColor,
        NSFontAttributeName: normalFont
    } forState:UIControlStateNormal];
    [segment setTitleTextAttributes:@{
        NSForegroundColorAttributeName: UIColor.whiteColor,
        NSFontAttributeName: selectedFont
    } forState:UIControlStateSelected];
}

#pragma mark - ViewModel Generation

- (NSArray<PPUniversalCellViewModel *> *)pp_generateUniversalModelsArrayFromArray:(NSArray *)objects
{
    NSMutableArray<PPUniversalCellViewModel *> *result = [NSMutableArray array];
    NSString *currentUserID = [UserManager sharedManager].currentUser.ID ?: @"";

    for (id object in objects) {
        PPCellContext context = PPCellForAds;
        if ([object isKindOfClass:PetAccessory.class]) {
            PetAccessory *accessory = (PetAccessory *)object;
            context = accessory.accessKindType == AccessTypeFood
                ? PPCellForFood
                : PPCellForMarket;
        } else if ([object isKindOfClass:AdoptPetModel.class]) {
            context = PPCellForAdopt;
        }

        PPUniversalCellViewModel *viewModel =
            [[PPUniversalCellViewModel alloc] initWithModel:object context:context];

        if (self.mode == MyItemsModeMyAds) {
            viewModel.isOwner = YES;
        } else if ([object isKindOfClass:PetAd.class]) {
            viewModel.isOwner =
                [currentUserID isEqualToString:((PetAd *)object).ownerID];
        } else if ([object isKindOfClass:PetAccessory.class]) {
            viewModel.isOwner =
                [currentUserID isEqualToString:((PetAccessory *)object).ownerID];
        } else if ([object isKindOfClass:AdoptPetModel.class]) {
            viewModel.isOwner =
                [currentUserID isEqualToString:((AdoptPetModel *)object).ownerID];
        }

        [result addObject:viewModel];
    }
    return result.copy;
}

@end
