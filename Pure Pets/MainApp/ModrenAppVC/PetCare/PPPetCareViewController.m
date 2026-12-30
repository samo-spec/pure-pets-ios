#import "PPPetCareViewController.h"
#import "PPPetCareDiscoveryView.h"
#import "PetCareHelpers.h"
#import "PPDesignTokens.h"
#import "PPUniversalCell.h"
#import "PPUniversalCellViewModel.h"
#import <Pure_Pets-Swift.h>
#import "PPImageLoaderManager.h"
#import "PPOverlayCoordinator.h"
#import "PetAccessory.h"
#import "PetAccessoryManager.h"
#import "VetManager.h"
#import "VetModel.h"
#import "MainKindsModel.h"
#import "ArabicNormalizer.h"
#import "CartManager.h"
#import "CartViewController.h"
#import "PPNavigationController.h"
#import "PPRootTabBarController.h"
#import "PPHomeHelper.h"
#import "AppClasses.h"
#import "PPNetworkRetryHelper.h"
#import "PPAlertHelper.h"
#import "PPHUD.h"
#import "PPFunc.h"
#import "PPPetCareVetCell.h"
#import "PPSelectOptionViewController.h"
#import "OptionModel.h"
 
#import "PPPetCareViewerVC.h"
#import "PPPetCareVetViewrVC.h"

static NSString * const PPCareResultsStatusIdentifier = @"petCare.resultsStatus";

typedef NS_ENUM(NSInteger, PPPetCareMedicineFilter) {
    PPPetCareMedicineFilterAll = 0,
    PPPetCareMedicineFilterAvailable,
    PPPetCareMedicineFilterInStock,
    PPPetCareMedicineFilterNew
};

typedef NS_ENUM(NSInteger, PPPetCareVetFilter) {
    PPPetCareVetFilterAll = 0,
    PPPetCareVetFilterWithPhone
};



static BOOL PPPetCareUsesAccessibilityLayout(UITraitCollection *traitCollection)
{
    return UIContentSizeCategoryIsAccessibilityCategory(traitCollection.preferredContentSizeCategory);
}



static NSString *PPPetCareNormalizedText(NSString *value)
{
    NSString *trimmed = [PPPetCareSafeString(value) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) {
        return @"";
    }
    NSString *normalized = [ArabicNormalizer normalize:trimmed] ?: trimmed;
    return normalized.lowercaseString;
}

@interface PPPetCareViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UITextFieldDelegate, PPUniversalCellDelegate>
@property (nonatomic, assign) PPPetCareInitialSection selectedSection;
@property (nonatomic, assign) PPPetCareMedicineFilter medicineFilter;
@property (nonatomic, assign) PPPetCareVetFilter vetFilter;
@property (nonatomic, assign) PPPetCareVetFilter clinicFilter;
@property (nonatomic, strong, nullable) MainKindsModel *selectedMainKind;
@property (nonatomic, copy) NSArray<MainKindsModel *> *mainKinds;
@property (nonatomic, copy) NSArray<VetMedicineModel *> *allMedicines;
@property (nonatomic, copy) NSArray<VetMedicineModel *> *filteredMedicines;
@property (nonatomic, copy) NSArray<VetModel *> *allVets;
@property (nonatomic, copy) NSArray<VetModel *> *filteredVets;
@property (nonatomic, copy) NSArray<VetModel *> *filteredClinics;
@property (nonatomic, copy, readonly) NSArray<VetModel *> *visibleVets;
@property (nonatomic, strong) PPPetCareDiscoveryView *discoveryView;
@property (nonatomic, strong) UIView *discoveryOverscrollView;
@property (nonatomic, strong) CAGradientLayer *discoveryOverscrollTintLayer;
@property (nonatomic, strong) UIView *deckSafeAreaBackgroundView;
@property (nonatomic, strong) CAGradientLayer *deckSafeAreaTintLayer;
@property (nonatomic, strong) UIStackView *navigationRow;
@property (nonatomic, strong) NSLayoutConstraint *navigationRowWidthConstraint;
@property (nonatomic, strong) UIButton *navBackButton;
@property (nonatomic, strong) UILabel *navTitleLabel;
@property (nonatomic, strong) UIView *navBottomHairline;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UIButton *filterButton;
@property (nonatomic, strong) UIButton *navCartButton;
@property (nonatomic, strong) PPInsetLabel *navCartBadgeLabel;
@property (nonatomic, assign) NSInteger renderedCartBadgeCount;
@property (nonatomic, copy) NSString *selectedMedicineID;
@property (nonatomic, copy) NSString *medicineQuery;
@property (nonatomic, copy) NSString *vetQuery;
@property (nonatomic, copy) NSString *clinicQuery;
@property (nonatomic, strong, nullable) NSError *medicineLoadError;
@property (nonatomic, strong, nullable) NSError *vetLoadError;
@property (nonatomic, assign) BOOL loadingMedicines;
@property (nonatomic, assign) BOOL loadingVets;
@property (nonatomic, assign) BOOL previousIQKeyboardManagerEnabled;
@property (nonatomic, assign) BOOL previousIQKeyboardToolbarEnabled;
@property (nonatomic, assign) BOOL isOverridingIQKeyboardManager;
@property (nonatomic, assign) BOOL didAnimateEntrance;
@property (nonatomic, assign) BOOL hasAppliedInitialDiscoveryOffset;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@property (nonatomic, assign) BOOL openingProviderContact;
- (void)pp_applyFiltersAndReload;
- (void)pp_updateDiscoveryAnimated:(BOOL)animated;
- (void)pp_updateSafeAreaDeckBackground;
- (void)pp_layoutDiscovery;
- (void)pp_loadSection:(PPPetCareInitialSection)section;
- (PPPetCareVetFilter)pp_selectedProviderFilter;
- (BOOL)pp_vet:(VetModel *)vet matchesQuery:(NSString *)query;
- (void)pp_presentMedicineDetails:(VetMedicineModel *)medicine;
- (void)pp_presentVetDetails:(VetModel *)vet;
- (void)pp_openPetCareViewer:(UIViewController *)viewer;
- (void)pp_selectMedicine:(VetMedicineModel *)medicine;
- (void)pp_reloadMedicineCellForViewModel:(PPUniversalCellViewModel *)vm;
- (void)pp_reloadVisibleMedicineCells;
- (BOOL)pp_ensureSignedInForAction;
- (PPUniversalCellViewModel *)pp_universalViewModelForMedicine:(VetMedicineModel *)medicine mainKindName:(NSString *)mainKindName indexPath:(NSIndexPath *)indexPath;
@end

@implementation PPPetCareViewController

- (instancetype)initWithInitialSection:(PPPetCareInitialSection)section mainKind:(MainKindsModel *)mainKind
{
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    _selectedSection = (section == PPPetCareInitialSectionVeterinarians || section == PPPetCareInitialSectionClinics)
        ? section : PPPetCareInitialSectionMedicines;
    _selectedMainKind = mainKind;
    _mainKinds = @[];
    _allMedicines = @[];
    _filteredMedicines = @[];
    _allVets = @[];
    _filteredVets = @[];
    _filteredClinics = @[];
    _medicineQuery = @"";
    _vetQuery = @"";
    _clinicQuery = @"";
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    [self pp_setupViews];
    [self pp_setupNavigation];
    [self pp_applyKeyboardManagerOverridesIfNeeded];
    [self pp_loadFilters];
    [self pp_loadData];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_appWillEnterForeground) name:UIApplicationWillEnterForegroundNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_handleCartUpdated:) name:kCartUpdatedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_reduceMotionStatusDidChange) name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_accessibilityTransparencyDidChange) name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_languageDidChange) name:@"LanguageDidChangeNotification" object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_languageDidChange) name:PPLanguageDidChangeNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    if ([self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(PPRootTabBarController *)self.tabBarController setPremiumTabDockViewHidden:YES animation:animated];
    }
    [[self.view viewWithTag:8726] removeFromSuperview];
    [self pp_applyKeyboardManagerOverridesIfNeeded];
    [self pp_setupNavigation];
    [self pp_updateLocalizedText];
    [self pp_updateCartBadge];
    [self.discoveryView resumeCareAnimationIfNeeded];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self.discoveryView resumeCareAnimationIfNeeded];
    if (self.didAnimateEntrance) return;
    self.didAnimateEntrance = YES;
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    self.discoveryView.alpha = 0;
    if (self.selectedSection != PPPetCareInitialSectionMedicines) {
        self.discoveryView.transform = CGAffineTransformMakeTranslation(0, 6);
    }
    [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.discoveryView.alpha = 1;
        self.discoveryView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self.searchField resignFirstResponder];
    [self pp_reduceMotionStatusDidChange];
    [self pp_restoreKeyboardManagerOverridesIfNeeded];
    if ((self.isMovingFromParentViewController || self.isBeingDismissed) &&
        [self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(PPRootTabBarController *)self.tabBarController setPremiumTabDockViewHidden:NO animation:animated];
    }
}

- (void)dealloc
{
    [self pp_restoreKeyboardManagerOverridesIfNeeded];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    if (![self.traitCollection.preferredContentSizeCategory isEqualToString:previousTraitCollection.preferredContentSizeCategory] ||
        self.traitCollection.legibilityWeight != previousTraitCollection.legibilityWeight ||
        self.traitCollection.accessibilityContrast != previousTraitCollection.accessibilityContrast ||
        [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        [self pp_refreshCartButtonAppearance];
        [self pp_updateLocalizedText];
        [self.collectionView.collectionViewLayout invalidateLayout];
        [self.collectionView reloadData];
    }
}

- (void)pp_languageDidChange
{
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (self.allMedicines.count > 1) {
            self.allMedicines = [self.allMedicines sortedArrayUsingComparator:^NSComparisonResult(VetMedicineModel *a, VetMedicineModel *b) {
                return [PPPetCareSafeString(a.title) localizedCaseInsensitiveCompare:PPPetCareSafeString(b.title)];
            }];
        }
        [self pp_updateLocalizedText];
        [self pp_applyFiltersAndReload];
        [self.collectionView.collectionViewLayout invalidateLayout];
    });
}

- (void)pp_appWillEnterForeground
{
    [self pp_loadFilters];
    [self pp_updateLocalizedText];
    [self.discoveryView resumeCareAnimationIfNeeded];
}

- (void)pp_accessibilityTransparencyDidChange
{
    [self pp_updateLocalizedText];
}

- (void)pp_reduceMotionStatusDidChange
{
    [self.discoveryView.layer removeAllAnimations];
    self.discoveryView.alpha = 1;
    self.discoveryView.transform = CGAffineTransformIdentity;
    [self.discoveryView updateIllustrationForPullDistance:0];
    for (UICollectionViewCell *cell in self.collectionView.visibleCells) {
        [cell.layer removeAllAnimations];
        cell.alpha = 1;
        cell.transform = CGAffineTransformIdentity;
    }
}

#pragma mark - Discovery surface

- (void)pp_setupViews
{
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumLineSpacing = PPSpaceBase;
    layout.minimumInteritemSpacing = PPSpaceBase;
    layout.sectionInset = UIEdgeInsetsMake(PPSpaceSM, PPScreenMargin, PPSpaceXL, PPScreenMargin);

    // Fixed, static top navigation bar; all discovery content below scrolls with the list.
    self.deckSafeAreaBackgroundView = [[UIView alloc] init];
    self.deckSafeAreaBackgroundView.translatesAutoresizingMaskIntoConstraints = NO;
    self.deckSafeAreaBackgroundView.backgroundColor = PPPetCareSurfaceColor();
    self.deckSafeAreaBackgroundView.accessibilityIdentifier = @"petCare.pinnedHeader";
    self.deckSafeAreaTintLayer = [CAGradientLayer layer];
    [self.deckSafeAreaBackgroundView.layer addSublayer:self.deckSafeAreaTintLayer];

    self.navBackButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.navBackButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.navBackButton.tintColor = PPPetCareTextColor();
    [self.navBackButton addTarget:self action:@selector(onBack) forControlEvents:UIControlEventTouchUpInside];
    NSLayoutConstraint *backWidth = [self.navBackButton.widthAnchor constraintEqualToConstant:44.0];
    backWidth.priority = 999;
    [NSLayoutConstraint activateConstraints:@[backWidth, [self.navBackButton.heightAnchor constraintEqualToConstant:44.0]]];

    self.navTitleLabel = [[UILabel alloc] init];
    self.navTitleLabel.numberOfLines = 0;
    self.navTitleLabel.adjustsFontForContentSizeCategory = YES;
    self.navTitleLabel.textAlignment = NSTextAlignmentCenter;
    self.navTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [self.navTitleLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1 forAxis:UILayoutConstraintAxisVertical];

    UIButton *cartButton = [self pp_ensureCartNavigationButton];
    self.navigationRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.navBackButton, self.navTitleLabel, cartButton]];
    self.navigationRow.translatesAutoresizingMaskIntoConstraints = NO;
    self.navigationRow.accessibilityIdentifier = @"petCare.navigationRow";
    self.navigationRow.axis = UILayoutConstraintAxisHorizontal;
    self.navigationRow.alignment = UIStackViewAlignmentCenter;
    self.navigationRow.spacing = PPSpaceSM;
    [self.deckSafeAreaBackgroundView addSubview:self.navigationRow];
    self.navigationRowWidthConstraint = [self.navigationRow.widthAnchor constraintEqualToConstant:0.0];
    self.navigationRowWidthConstraint.priority = 999;

    self.navBottomHairline = [[UIView alloc] init];
    self.navBottomHairline.translatesAutoresizingMaskIntoConstraints = NO;
    self.navBottomHairline.alpha = 0.0;
    self.navBottomHairline.userInteractionEnabled = NO;
    self.navBottomHairline.isAccessibilityElement = NO;
    [self.deckSafeAreaBackgroundView addSubview:self.navBottomHairline];

    self.collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    self.collectionView.backgroundColor = UIColor.clearColor;
    self.collectionView.clipsToBounds = YES;
    self.collectionView.delegate = self;
    self.collectionView.dataSource = self;
    self.collectionView.alwaysBounceVertical = YES;
    self.collectionView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.collectionView.contentInset = UIEdgeInsetsMake(0, 0, PPSpaceBase, 0);
    self.collectionView.accessibilityIdentifier = @"petCare.results";
    [self.collectionView registerClass:UICollectionReusableView.class
           forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                  withReuseIdentifier:PPCareResultsStatusIdentifier];
    [PPUniversalCell pp_registerInCollectionView:self.collectionView];
    [self.collectionView registerClass:PPPetCareVetCell.class forCellWithReuseIdentifier:PPPetCareVetCell.reuseIdentifier];
    UIRefreshControl *refresh = [[UIRefreshControl alloc] init];
    refresh.tintColor = UIColor.ppCareAccent;
    [refresh addTarget:self action:@selector(pp_refreshSelectedSection) forControlEvents:UIControlEventValueChanged];
    self.collectionView.refreshControl = refresh;
    [self.view addSubview:self.collectionView];

    // Seamless overscroll backdrop above the discovery header when pulling to refresh.
    self.discoveryOverscrollView = [[UIView alloc] initWithFrame:CGRectZero];
    self.discoveryOverscrollView.userInteractionEnabled = NO;
    self.discoveryOverscrollTintLayer = [CAGradientLayer layer];
    [self.discoveryOverscrollView.layer addSublayer:self.discoveryOverscrollTintLayer];
    [self.collectionView insertSubview:self.discoveryOverscrollView atIndex:0];

    // Discovery view is mounted directly inside collectionView's top inset so it scrolls
    // 1:1 with the list without ever being reused or reparented during reloadData.
    self.discoveryView = [[PPPetCareDiscoveryView alloc] initWithFrame:CGRectZero];
    [self.collectionView addSubview:self.discoveryView];

    // Keep the fixed navigation bar above the scrolling collection view.
    [self.view addSubview:self.deckSafeAreaBackgroundView];

    [NSLayoutConstraint activateConstraints:@[
        [self.deckSafeAreaBackgroundView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.deckSafeAreaBackgroundView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.deckSafeAreaBackgroundView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.navigationRow.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:6.0],
        [self.navigationRow.bottomAnchor constraintEqualToAnchor:self.deckSafeAreaBackgroundView.bottomAnchor constant:-8.0],
        [self.navigationRow.centerXAnchor constraintEqualToAnchor:self.deckSafeAreaBackgroundView.centerXAnchor],
        [self.navigationRow.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:PPSpaceBase],
        [self.navigationRow.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-PPSpaceBase],
        self.navigationRowWidthConstraint,
        [self.navBottomHairline.leadingAnchor constraintEqualToAnchor:self.deckSafeAreaBackgroundView.leadingAnchor],
        [self.navBottomHairline.trailingAnchor constraintEqualToAnchor:self.deckSafeAreaBackgroundView.trailingAnchor],
        [self.navBottomHairline.bottomAnchor constraintEqualToAnchor:self.deckSafeAreaBackgroundView.bottomAnchor],
        [self.navBottomHairline.heightAnchor constraintEqualToConstant:0.5],
        [self.collectionView.topAnchor constraintEqualToAnchor:self.deckSafeAreaBackgroundView.bottomAnchor],
        [self.collectionView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [self.collectionView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [self.collectionView.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor]
    ]];
    self.searchField = self.discoveryView.searchField;
    self.searchField.delegate = self;
    self.filterButton = self.discoveryView.filterButton;
    [self.discoveryView.kindButton addTarget:self action:@selector(pp_presentCareKindPicker) forControlEvents:UIControlEventTouchUpInside];
    [self.discoveryView.filterButton addTarget:self action:@selector(pp_presentCareFilterPicker) forControlEvents:UIControlEventTouchUpInside];
    [self.searchField addTarget:self action:@selector(pp_searchTextChanged:) forControlEvents:UIControlEventEditingChanged];
    [self.discoveryView.medicineButton addTarget:self action:@selector(pp_sectionTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.discoveryView.vetsButton addTarget:self action:@selector(pp_sectionTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.discoveryView.clinicsButton addTarget:self action:@selector(pp_sectionTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.discoveryView.primaryButton addTarget:self action:@selector(pp_recoverDiscovery) forControlEvents:UIControlEventTouchUpInside];
    [self.discoveryView.alternateButton addTarget:self action:@selector(pp_exploreOtherSection) forControlEvents:UIControlEventTouchUpInside];
    [self.discoveryView.refreshButton addTarget:self action:@selector(pp_refreshSelectedSection) forControlEvents:UIControlEventTouchUpInside];
    [self.discoveryView.resetFiltersButton addTarget:self action:@selector(pp_clearSearchAndFilters) forControlEvents:UIControlEventTouchUpInside];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    if (self.deckSafeAreaTintLayer) {
        self.deckSafeAreaTintLayer.frame = self.deckSafeAreaBackgroundView.bounds;
    }
    [self pp_layoutDiscovery];
}

- (void)pp_updateSafeAreaDeckBackground
{
    if (!self.deckSafeAreaBackgroundView || !self.deckSafeAreaTintLayer) return;
    BOOL medicines = self.selectedSection == PPPetCareInitialSectionMedicines;
    self.view.backgroundColor = medicines ? PPPetCareMedicineCanvas() : PPPetCareCanvasColor();
    self.deckSafeAreaTintLayer.hidden = medicines;
    self.discoveryOverscrollTintLayer.hidden = medicines;
    if (medicines) {
        self.deckSafeAreaBackgroundView.backgroundColor = PPPetCareCompanionMint();
        self.discoveryOverscrollView.backgroundColor = PPPetCareCompanionMint();
    } else {
        self.deckSafeAreaBackgroundView.backgroundColor = PPPetCareSurfaceColor();
        self.deckSafeAreaTintLayer.frame = self.deckSafeAreaBackgroundView.bounds;
        PPPetCareApplyDeckTintLayer(self.deckSafeAreaTintLayer, self.traitCollection);
        self.discoveryOverscrollView.backgroundColor = PPPetCareSurfaceColor();
        self.discoveryOverscrollTintLayer.frame = self.discoveryOverscrollView.bounds;
        PPPetCareApplyDeckTintLayer(self.discoveryOverscrollTintLayer, self.traitCollection);
    }
    if (self.navBackButton) {
        self.navBackButton.backgroundColor = medicines
            ? PPPetCareDynamicHex(255, 255, 255, 1, 33, 25, 28, 1)
            : UIColor.clearColor;
        self.navBackButton.layer.cornerRadius = medicines ? 22.0 : 0.0;
    }
    self.navBottomHairline.backgroundColor = [PPPetCareCoolBorderColor() colorWithAlphaComponent:0.5];
}

- (void)pp_layoutDiscovery
{
    CGFloat width = CGRectGetWidth(self.collectionView.bounds);
    if (width <= 0) return;
    CGFloat navWidth = MIN(920.0, MAX(1.0, width - 2.0 * PPSpaceBase));
    if (fabs(self.navigationRowWidthConstraint.constant - navWidth) > 0.5) {
        self.navigationRowWidthConstraint.constant = navWidth;
    }

    CGFloat height = [self.discoveryView fittingHeightForWidth:width];
    CGSize size = CGSizeMake(width, height);
    BOOL sizeChanged = !CGSizeEqualToSize(self.discoveryView.bounds.size, size);
    if (sizeChanged) {
        CGFloat previousTopInset = self.collectionView.contentInset.top;
        BOOL wasAtTop = !self.hasAppliedInitialDiscoveryOffset ||
            (self.collectionView.contentOffset.y <= -previousTopInset + 1.0);

        // Keep the one-time entrance transform independent of the resting geometry.
        self.discoveryView.bounds = (CGRect){CGPointZero, size};
        self.discoveryView.center = CGPointMake(width * 0.5, -height * 0.5);
        self.discoveryOverscrollView.frame = CGRectMake(0, -height - 500.0, width, 500.0);
        self.discoveryOverscrollTintLayer.frame = self.discoveryOverscrollView.bounds;

        UIEdgeInsets inset = self.collectionView.contentInset;
        inset.top = height;
        self.collectionView.contentInset = inset;
        self.collectionView.scrollIndicatorInsets = UIEdgeInsetsMake(0, 0, PPSpaceBase, 0);

        if (wasAtTop) {
            self.hasAppliedInitialDiscoveryOffset = YES;
            self.collectionView.contentOffset = CGPointMake(0, -height);
        } else {
            CGFloat delta = height - previousTopInset;
            if (fabs(delta) > 0.5) {
                CGPoint offset = self.collectionView.contentOffset;
                offset.y = MAX(-height, offset.y - delta);
                self.collectionView.contentOffset = offset;
            }
        }
    }

    UICollectionViewFlowLayout *layout = (UICollectionViewFlowLayout *)self.collectionView.collectionViewLayout;
    CGFloat statusHeight = [self.discoveryView resultsStatusHeightForWidth:width];
    CGSize statusSize = statusHeight > 0 ? CGSizeMake(width, statusHeight) : CGSizeZero;
    if (fabs(width - self.lastLayoutWidth) > 0.5 || !CGSizeEqualToSize(layout.headerReferenceSize, statusSize)) {
        self.lastLayoutWidth = width;
        CGFloat margin = MAX(PPScreenMargin, (width - 920) / 2);
        layout.sectionInset = UIEdgeInsetsMake(PPSpaceSM, margin, PPSpaceXL, margin);
        layout.headerReferenceSize = statusSize;
        [layout invalidateLayout];
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    if (scrollView != self.collectionView) return;
    CGFloat scrollDistance = scrollView.contentOffset.y + scrollView.contentInset.top;
    if (self.navBottomHairline) {
        CGFloat targetAlpha = scrollDistance > 4.0 ? 1.0 : 0.0;
        if (fabs(self.navBottomHairline.alpha - targetAlpha) > 0.01) {
            self.navBottomHairline.alpha = targetAlpha;
        }
    }
    if (self.selectedSection == PPPetCareInitialSectionMedicines) {
        [self.discoveryView updateIllustrationForPullDistance:-scrollDistance];
    }
}

- (void)pp_updateLocalizedText
{
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.collectionView.semanticContentAttribute = self.view.semanticContentAttribute;
    [self pp_updateSafeAreaDeckBackground];
    self.collectionView.backgroundColor = UIColor.clearColor;
    self.title = nil;
    self.navigationItem.title = nil;
    self.navigationItem.titleView = nil;
    [self pp_setupNavigation];
    self.navCartButton.semanticContentAttribute = self.view.semanticContentAttribute;
    self.navCartButton.accessibilityLabel = kLang(@"Cart");
    [self pp_updateCartBadge];
    [self pp_updateFilterMenu];
    [self pp_updateDiscoveryAnimated:NO];
}

- (BOOL)pp_hasSearchCriteria
{
    BOOL medicine = self.selectedSection == PPPetCareInitialSectionMedicines;
    return self.selectedMainKind != nil || PPPetCareNormalizedText(self.searchField.text).length > 0 ||
        (medicine ? self.medicineFilter != PPPetCareMedicineFilterAll : [self pp_selectedProviderFilter] != PPPetCareVetFilterAll);
}

- (NSArray<VetModel *> *)visibleVets
{
    return self.selectedSection == PPPetCareInitialSectionClinics ? self.filteredClinics : self.filteredVets;
}

- (PPPetCareVetFilter)pp_selectedProviderFilter
{
    return self.selectedSection == PPPetCareInitialSectionClinics ? self.clinicFilter : self.vetFilter;
}

- (void)pp_updateDiscoveryAnimated:(BOOL)animated
{
    BOOL medicine = self.selectedSection == PPPetCareInitialSectionMedicines;
    BOOL loading = medicine ? self.loadingMedicines : self.loadingVets;
    NSError *error = medicine ? self.medicineLoadError : self.vetLoadError;
    NSUInteger count = medicine ? self.filteredMedicines.count : self.visibleVets.count;
    PPPetCareDiscoveryState state = PPPetCareDiscoveryStateResults;
    if (count > 0 && error) state = PPPetCareDiscoveryStateRetainedError;
    else if (count == 0 && loading) state = PPPetCareDiscoveryStateLoading;
    else if (count == 0 && error) state = PPPetCareDiscoveryStateError;
    else if (count == 0) state = [self pp_hasSearchCriteria] ? PPPetCareDiscoveryStateNoMatches : PPPetCareDiscoveryStateEmpty;
    NSArray<NSString *> *filterKeys = medicine
        ? @[@"pet_care_filter_all", @"pet_care_filter_available", @"pet_care_filter_in_stock", @"pet_care_filter_new"]
        : @[@"pet_care_filter_all", @"pet_care_filter_with_phone"];
    NSInteger filter = medicine ? (NSInteger)self.medicineFilter : (NSInteger)[self pp_selectedProviderFilter];
    NSString *filterName = filter > 0 && filter < filterKeys.count ? kLang(filterKeys[filter]) : nil;
    NSString *kindName = self.selectedMainKind ? [self pp_mainKindNameForID:self.selectedMainKind.ID] : nil;
    [self.discoveryView configureForSection:self.selectedSection kindName:kindName filterName:filterName count:count state:state loading:loading animated:animated];
    [self pp_layoutDiscovery];
}


#pragma mark - Keyboard and navigation

- (void)pp_applyKeyboardManagerOverridesIfNeeded
{
    IQKeyboardManager *manager = [IQKeyboardManager sharedManager];
    if (!self.isOverridingIQKeyboardManager) {
        self.previousIQKeyboardManagerEnabled = manager.enable;
        self.previousIQKeyboardToolbarEnabled = manager.enableAutoToolbar;
        self.isOverridingIQKeyboardManager = YES;
    }

    manager.enable = NO;
    manager.enableAutoToolbar = NO;
    self.searchField.inputAccessoryView = nil;
    [self.searchField reloadInputViews];
}

- (void)pp_restoreKeyboardManagerOverridesIfNeeded
{
    if (!self.isOverridingIQKeyboardManager) {
        return;
    }

    IQKeyboardManager *manager = [IQKeyboardManager sharedManager];
    manager.enable = self.previousIQKeyboardManagerEnabled;
    manager.enableAutoToolbar = self.previousIQKeyboardToolbarEnabled;
    self.isOverridingIQKeyboardManager = NO;
}

- (void)pp_setupNavigation
{
    self.title = nil;
    self.navigationItem.title = nil;
    self.navigationItem.titleView = nil;
    self.navigationItem.rightBarButtonItem = nil;
    [self pp_ensureCartNavigationButton];
    BOOL showBack = (self.navigationController.viewControllers.count > 1) || (self.presentingViewController != nil);
    [self pp_removeNavBar];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    self.navigationRow.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [self.navBackButton setImage:[UIImage systemImageNamed:Language.isRTL ? @"chevron.right" : @"chevron.left"] forState:UIControlStateNormal];
    self.navBackButton.tintColor = PPPetCareTextColor();
    self.navBackButton.accessibilityLabel = kLang(@"Back");
    self.navBackButton.hidden = !showBack;
    self.navTitleLabel.text = kLang(@"pet_care_title");
    self.navTitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:[GM boldFontWithSize:19.0] compatibleWithTraitCollection:self.traitCollection];
    self.navTitleLabel.textColor = PPPetCareTextColor();
    [self pp_updateSafeAreaDeckBackground];
    [self pp_refreshCartButtonAppearance];
    [self pp_updateCartBadge];
}

- (UIButton *)pp_ensureCartNavigationButton
{
    if (self.navCartButton) {
        return self.navCartButton;
    }

    CGFloat btnSize = 44.0;
    CGFloat cornerRadius = btnSize * 0.5;

    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:17.0
                                                                                       weight:UIImageSymbolWeightSemibold
                                                                                        scale:UIImageSymbolScaleMedium];
    UIImage *cartIcon = [UIImage systemImageNamed:@"cart.fill" withConfiguration:symCfg];
    UIButton *cartNavBtn = nil;

    if (@available(iOS 26.0, *)) {
        UIButtonConfiguration *cfg = [UIButtonConfiguration glassButtonConfiguration];
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(6.0, 6.0, 6.0, 6.0);
        cfg.cornerStyle = UIButtonConfigurationCornerStyleFixed;
        cfg.background.cornerRadius = cornerRadius;
        cfg.baseForegroundColor = PPPetCareDarkAccentTextColor();
        cfg.image = cartIcon;
        cartNavBtn = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    } else if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *cfg = [UIButtonConfiguration plainButtonConfiguration];
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(6.0, 6.0, 6.0, 6.0);
        cfg.cornerStyle = UIButtonConfigurationCornerStyleFixed;
        cfg.background.cornerRadius = cornerRadius;
        cfg.background.backgroundColor = PPPetCareSurfaceColor();
        cfg.background.strokeColor = [PPPetCareCoolBorderColor() colorWithAlphaComponent:0.62];
        cfg.background.strokeWidth = 0.7;
        cfg.baseForegroundColor = PPPetCareDarkAccentTextColor();
        cfg.image = cartIcon;
        cartNavBtn = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    } else {
        cartNavBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [cartNavBtn setImage:cartIcon forState:UIControlStateNormal];
        cartNavBtn.backgroundColor = PPPetCareSurfaceColor();
        cartNavBtn.tintColor = PPPetCareDarkAccentTextColor();
        cartNavBtn.layer.borderWidth = 0.7;
        [cartNavBtn pp_setBorderColor:PPPetCareCoolBorderColor()];
    }

    cartNavBtn.translatesAutoresizingMaskIntoConstraints = NO;
    cartNavBtn.layer.cornerRadius = cornerRadius;
    if (@available(iOS 13.0, *)) {
        cartNavBtn.layer.cornerCurve = kCACornerCurveContinuous;
    }
    cartNavBtn.layer.shadowOpacity = 0.0;
    cartNavBtn.layer.shadowOffset = CGSizeZero;
    cartNavBtn.layer.shadowRadius = 0.0;
    cartNavBtn.layer.masksToBounds = NO;
    cartNavBtn.clipsToBounds = NO;
    cartNavBtn.accessibilityLabel = PPPetCareLocalized(@"Cart", @"Cart");
    cartNavBtn.accessibilityIdentifier = @"petCare.cart";
    [cartNavBtn addTarget:self action:@selector(onCartTapped) forControlEvents:UIControlEventTouchUpInside];
    [PPButtonFactory pp_addPressAnimationToButton:cartNavBtn];

    [NSLayoutConstraint activateConstraints:@[
        [cartNavBtn.widthAnchor constraintEqualToConstant:btnSize],
        [cartNavBtn.heightAnchor constraintEqualToConstant:btnSize]
    ]];

    PPInsetLabel *badge = [[PPInsetLabel alloc] init];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.textInsets = UIEdgeInsetsMake(1.0, 5.0, 1.0, 5.0);
    badge.textAlignment = NSTextAlignmentCenter;
    badge.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold];
    badge.textColor = UIColor.whiteColor;
    badge.backgroundColor = PPPetCareDarkAccentColor();
    badge.adjustsFontSizeToFitWidth = YES;
    badge.minimumScaleFactor = 0.82;
    badge.layer.cornerRadius = 9.0;
    badge.layer.borderWidth = 1.5;
    [badge pp_setBorderColor:UIColor.ppBackground];
    badge.layer.masksToBounds = YES;
    if (@available(iOS 13.0, *)) {
        badge.layer.cornerCurve = kCACornerCurveContinuous;
    }
    badge.hidden = YES;
    badge.alpha = 0.0;
    badge.userInteractionEnabled = NO;
    badge.isAccessibilityElement = NO;
    [cartNavBtn addSubview:badge];
    [NSLayoutConstraint activateConstraints:@[
        [badge.widthAnchor constraintGreaterThanOrEqualToConstant:18.0],
        [badge.heightAnchor constraintEqualToConstant:18.0],
        [badge.topAnchor constraintEqualToAnchor:cartNavBtn.topAnchor constant:-1.5],
        [badge.trailingAnchor constraintEqualToAnchor:cartNavBtn.trailingAnchor constant:2.5]
    ]];

    self.navCartButton = cartNavBtn;
    self.navCartBadgeLabel = badge;
    self.renderedCartBadgeCount = 0;
    return cartNavBtn;
}

- (void)pp_refreshCartButtonAppearance
{
    if (!self.navCartButton) {
        return;
    }
    [self.navCartButton pp_resolveLayerColors];
    if (self.navCartBadgeLabel) {
        self.navCartBadgeLabel.backgroundColor = PPPetCareDarkAccentColor();
        [self.navCartBadgeLabel pp_setBorderColor:UIColor.ppBackground];
    }
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *cfg = self.navCartButton.configuration;
        if (cfg) {
            cfg.baseForegroundColor = PPPetCareDarkAccentTextColor();
            if (@available(iOS 26.0, *)) {
                // Glass background adapts natively to current trait appearance.
            } else {
                cfg.background.backgroundColor = PPPetCareSurfaceColor();
                cfg.background.strokeColor = [PPPetCareCoolBorderColor() colorWithAlphaComponent:0.62];
            }
            self.navCartButton.configuration = cfg;
        }
    }
}

- (NSInteger)pp_currentCartItemCount
{
    return [CartManager.sharedManager totalItemsCount];
}

- (void)pp_updateCartBadge
{
    if (!self.navCartButton || !self.navCartBadgeLabel) {
        return;
    }

    NSInteger count = MAX(0, [self pp_currentCartItemCount]);
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:Language.isRTL ? @"ar" : @"en"];
    formatter.numberStyle = NSNumberFormatterDecimalStyle;
    NSString *localizedCount = [formatter stringFromNumber:@(count)];
    self.navCartButton.accessibilityValue = [NSString stringWithFormat:kLang(@"pet_care_cart_count_format"), localizedCount];

    if (count <= 0) {
        self.renderedCartBadgeCount = 0;
        self.navCartBadgeLabel.text = nil;
        self.navCartBadgeLabel.alpha = 0.0;
        self.navCartBadgeLabel.hidden = YES;
        self.navCartBadgeLabel.transform = CGAffineTransformIdentity;
        return;
    }

    NSString *badgeText = (count > 99) ? kLang(@"pet_care_count_over_99") : localizedCount;
    BOOL wasHidden = self.navCartBadgeLabel.hidden;
    BOOL countChanged = (self.renderedCartBadgeCount != count);
    self.renderedCartBadgeCount = count;

    self.navCartBadgeLabel.text = badgeText;
    self.navCartBadgeLabel.hidden = NO;
    self.navCartBadgeLabel.alpha = 1.0;

    if (!UIAccessibilityIsReduceMotionEnabled() && (wasHidden || countChanged)) {
        self.navCartBadgeLabel.transform = CGAffineTransformMakeScale(0.82, 0.82);
        [UIView animateWithDuration:0.22
                              delay:0.0
             usingSpringWithDamping:0.72
              initialSpringVelocity:0.18
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            self.navCartBadgeLabel.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else {
        self.navCartBadgeLabel.transform = CGAffineTransformIdentity;
    }
}

- (void)pp_handleCartUpdated:(NSNotification *)notification
{
    (void)notification;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self pp_handleCartUpdated:nil];
        });
        return;
    }
    [self pp_updateCartBadge];
    if (self.selectedSection == PPPetCareInitialSectionMedicines) {
        [self pp_reloadVisibleMedicineCells];
    }
}

- (void)onCartTapped
{
    if (!UserManager.sharedManager.isUserLoggedIn) {
        [UserManager showPromptOnTopController];
        return;
    }

    CartViewController *vc = [[CartViewController alloc] init];
    PPNavigationController *nav = [[PPNavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [PPHomeHelper presentViewControllerSafely:nav
                                         from:self
                                     animated:YES
                                   completion:nil];
}

- (void)pp_loadFilters
{
    NSArray *kinds = [MKM.MainKindsArray isKindOfClass:NSArray.class] ? MKM.MainKindsArray : @[];
    self.mainKinds = kinds;
    [self pp_updateFilterMenu];
}

- (void)pp_updateFilterMenu
{
    // The selection sheets take a fresh snapshot on presentation.
    self.discoveryView.kindButton.menu = nil;
    self.discoveryView.filterButton.menu = nil;
}

- (void)pp_presentCareKindPicker
{
    if (self.presentedViewController) return;
    [self.view endEditing:YES];
    NSArray *kinds = [self.mainKinds copy] ?: @[];
    NSMutableArray<OptionModel *> *options = [NSMutableArray array];
    OptionModel *all = [OptionModel optionWithID:@"all" title:PPPetCareLocalized(@"pet_care_all_pets", @"All pets") systemImage:@"pawprint"];
    [options addObject:all];
    OptionModel *selected = self.selectedMainKind ? nil : all;
    NSMutableDictionary<NSString *, MainKindsModel *> *mapping = [NSMutableDictionary dictionary];
    for (MainKindsModel *kind in kinds) {
        NSString *title = PPPetCareSafeString(Language.isRTL ? kind.KindNameAr : kind.KindNameEn);
        if (!title.length) continue;
        NSString *identifier = [NSString stringWithFormat:@"kind:%ld", (long)kind.ID];
        OptionModel *option = [OptionModel optionWithID:identifier title:title systemImage:@"pawprint.fill"];
        mapping[identifier] = kind;
        [options addObject:option];
        if (self.selectedMainKind && self.selectedMainKind.ID == kind.ID) selected = option;
    }
    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *picker = [[PPSelectOptionViewController alloc]
        initWithOptions:options title:PPPetCareLocalized(@"pet_care_kind_filter", @"Pet Kind")
        row:nil presentationStyle:PPSelectOptionPresentationSheet completion:^(id object) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || ![object isKindOfClass:OptionModel.class]) return;
        OptionModel *option = object;
        if (![option.optID isEqualToString:@"all"] && !mapping[option.optID]) return;
        self.selectedMainKind = mapping[option.optID];
        [self pp_applyFiltersAndReload];
    }];
    picker.selectedOption = selected;
    picker.showSearchBar = YES;
    picker.usesCompactOptionIcons = YES;
    picker.usesCompactPremiumHero = YES;
    picker.premiumHeroAccentColor = PPPetCareAccentColor();
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)pp_presentCareFilterPicker
{
    if (self.presentedViewController) return;
    [self.view endEditing:YES];
    PPPetCareInitialSection menuSection = self.selectedSection;
    BOOL medicines = menuSection == PPPetCareInitialSectionMedicines;
    NSArray<NSDictionary *> *items = medicines
        ? @[
            @{@"title": PPPetCareLocalized(@"pet_care_filter_all", @"All"), @"tag": @(PPPetCareMedicineFilterAll), @"icon": @"square.grid.2x2"},
            @{@"title": PPPetCareLocalized(@"pet_care_filter_available", @"Available"), @"tag": @(PPPetCareMedicineFilterAvailable), @"icon": @"checkmark.circle"},
            @{@"title": PPPetCareLocalized(@"pet_care_filter_in_stock", @"In stock"), @"tag": @(PPPetCareMedicineFilterInStock), @"icon": @"shippingbox"},
            @{@"title": PPPetCareLocalized(@"pet_care_filter_new", @"New"), @"tag": @(PPPetCareMedicineFilterNew), @"icon": @"sparkles"}
        ] : @[
            @{@"title": PPPetCareLocalized(@"pet_care_filter_all", @"All"), @"tag": @(PPPetCareVetFilterAll), @"icon": @"square.grid.2x2"},
            @{@"title": PPPetCareLocalized(@"pet_care_filter_with_phone", @"Contact ready"), @"tag": @(PPPetCareVetFilterWithPhone), @"icon": @"phone"}
        ];
    NSInteger current = medicines ? self.medicineFilter : [self pp_selectedProviderFilter];
    NSMutableArray<OptionModel *> *options = [NSMutableArray array];
    OptionModel *selected = nil;
    for (NSDictionary *item in items) {
        NSNumber *tag = item[@"tag"];
        OptionModel *option = [OptionModel optionWithID:tag.stringValue title:item[@"title"] systemImage:item[@"icon"]];
        [options addObject:option];
        if (tag.integerValue == current) selected = option;
    }
    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *picker = [[PPSelectOptionViewController alloc]
        initWithOptions:options title:PPPetCareLocalized(@"pet_care_filter_by", @"Filter By")
        row:nil presentationStyle:PPSelectOptionPresentationSheet completion:^(id object) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.selectedSection != menuSection || ![object isKindOfClass:OptionModel.class]) return;
        NSInteger tag = [(OptionModel *)object optID].integerValue;
        if (medicines) self.medicineFilter = (PPPetCareMedicineFilter)tag;
        else if (menuSection == PPPetCareInitialSectionClinics) self.clinicFilter = (PPPetCareVetFilter)tag;
        else self.vetFilter = (PPPetCareVetFilter)tag;
        [self pp_applyFiltersAndReload];
    }];
    picker.selectedOption = selected;
    picker.showSearchBar = NO;
    picker.usesCompactOptionIcons = YES;
    picker.usesCompactPremiumHero = YES;
    picker.premiumHeroAccentColor = PPPetCareAccentColor();
    [self presentViewController:picker animated:YES completion:nil];
}

#pragma mark - Data and recovery

- (void)pp_loadData
{
    [self pp_loadSection:PPPetCareInitialSectionMedicines];
    [self pp_loadSection:PPPetCareInitialSectionVeterinarians];
}

- (void)pp_loadSection:(PPPetCareInitialSection)section
{
    BOOL medicines = section == PPPetCareInitialSectionMedicines;
    // Doctors and clinics share the veterinarian directory, request, and recovery state.
    // Refresh and retry coalesce; switching tabs never starts duplicate requests.
    if (medicines ? self.loadingMedicines : self.loadingVets) return;
    if (medicines) {
        self.loadingMedicines = YES;
        self.medicineLoadError = nil;
    } else {
        self.loadingVets = YES;
        self.vetLoadError = nil;
    }
    [self pp_updateDiscoveryAnimated:NO];
    __weak typeof(self) weakSelf = self;
    if (medicines) {
        [[VetManager sharedManager] fetchAllPetMedicinesWithCompletion:^(NSArray<VetMedicineModel *> *items, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                self.loadingMedicines = NO;
                self.medicineLoadError = error;
                // A refresh failure preserves the last successful result and explains its state.
                if (!error) {
                    NSMutableArray<VetMedicineModel *> *onlyMedicines = [NSMutableArray array];
                    for (VetMedicineModel *m in (items ?: @[])) {
                        if (![m isCareProduct]) {
                            [onlyMedicines addObject:m];
                        }
                    }
                    self.allMedicines = [onlyMedicines sortedArrayUsingComparator:^NSComparisonResult(VetMedicineModel *a, VetMedicineModel *b) {
                        return [PPPetCareSafeString(a.title) localizedCaseInsensitiveCompare:PPPetCareSafeString(b.title)];
                    }];
                }
                [self pp_finishDataLoad];
            });
        }];
    } else {
        [[VetManager sharedManager] fetchAllVetsWithCompletion:^(NSArray<VetModel *> *items, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                self.loadingVets = NO;
                self.vetLoadError = error;
                if (!error) {
                    self.allVets = [(items ?: @[]) sortedArrayUsingComparator:^NSComparisonResult(VetModel *a, VetModel *b) {
                        return [PPPetCareSafeString(a.title) localizedCaseInsensitiveCompare:PPPetCareSafeString(b.title)];
                    }];
                }
                [self pp_finishDataLoad];
            });
        }];
    }
}

- (void)pp_finishDataLoad
{
    BOOL loading = self.selectedSection == PPPetCareInitialSectionMedicines ? self.loadingMedicines : self.loadingVets;
    if (!loading) [self.collectionView.refreshControl endRefreshing];
    [self pp_applyFiltersAndReload];
}

- (void)pp_refreshSelectedSection
{
    [self pp_loadSection:self.selectedSection];
}

- (void)pp_clearSearchAndFilters
{
    self.selectedMainKind = nil;
    self.searchField.text = @"";
    if (self.selectedSection == PPPetCareInitialSectionMedicines) {
        self.medicineQuery = @"";
        self.medicineFilter = PPPetCareMedicineFilterAll;
    } else if (self.selectedSection == PPPetCareInitialSectionClinics) {
        self.clinicQuery = @"";
        self.clinicFilter = PPPetCareVetFilterAll;
    } else {
        self.vetQuery = @"";
        self.vetFilter = PPPetCareVetFilterAll;
    }
    [self pp_updateFilterMenu];
    [self pp_applyFiltersAndReload];
    [PPFunc triggerLightHaptic];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, self.discoveryView.kindButton);
}

- (void)pp_recoverDiscovery
{
    NSError *error = self.selectedSection == PPPetCareInitialSectionMedicines ? self.medicineLoadError : self.vetLoadError;
    if (!error && [self pp_hasSearchCriteria]) {
        [self pp_clearSearchAndFilters];
    } else {
        [self pp_refreshSelectedSection];
    }
}

- (void)pp_exploreOtherSection
{
    PPPetCareInitialSection destination = self.selectedSection == PPPetCareInitialSectionVeterinarians
        ? PPPetCareInitialSectionMedicines : PPPetCareInitialSectionVeterinarians;
    [self pp_selectSection:destination];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, self.selectedSection == PPPetCareInitialSectionMedicines ? self.discoveryView.medicineButton : self.discoveryView.vetsButton);
}

- (void)pp_sectionTapped:(UIButton *)sender
{
    if (sender.tag < PPPetCareInitialSectionMedicines || sender.tag > PPPetCareInitialSectionClinics) return;
    [self pp_selectSection:(PPPetCareInitialSection)sender.tag];
}

- (void)pp_selectSection:(PPPetCareInitialSection)section
{
    if (section < PPPetCareInitialSectionMedicines || section > PPPetCareInitialSectionClinics) return;
    if (section == self.selectedSection) return;
    [self.searchField resignFirstResponder];
    self.selectedSection = section;
    [self pp_updateSafeAreaDeckBackground];
    self.searchField.text = section == PPPetCareInitialSectionMedicines
        ? self.medicineQuery : (section == PPPetCareInitialSectionClinics ? self.clinicQuery : self.vetQuery);
    [self.collectionView.refreshControl endRefreshing];
    [self.discoveryView updateIllustrationForPullDistance:0];
    // Update selection before reloading; the discovery view owns the only tab animation.
    [self pp_updateDiscoveryAnimated:YES];
    [self pp_updateFilterMenu];
    [self.collectionView.collectionViewLayout invalidateLayout];
    [self.collectionView reloadData];
    [self.collectionView setContentOffset:CGPointMake(0, -self.collectionView.contentInset.top) animated:NO];
    self.navBottomHairline.alpha = 0.0;
    [PPFunc triggerLightHaptic];
}

- (void)pp_searchTextChanged:(UITextField *)textField
{
    if (self.selectedSection == PPPetCareInitialSectionMedicines) self.medicineQuery = textField.text ?: @"";
    else if (self.selectedSection == PPPetCareInitialSectionClinics) self.clinicQuery = textField.text ?: @"";
    else self.vetQuery = textField.text ?: @"";
    [self pp_applyFiltersAndReload];
}

- (void)textFieldDidBeginEditing:(UITextField *)textField
{
    CGRect rect = [textField convertRect:textField.bounds toView:self.collectionView];
    [self.collectionView scrollRectToVisible:CGRectInset(rect, 0, -PPSpaceBase) animated:!UIAccessibilityIsReduceMotionEnabled()];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    [textField resignFirstResponder];
    return YES;
}

- (void)pp_applyFiltersAndReload
{
    NSString *medicineQuery = PPPetCareNormalizedText(self.medicineQuery);
    NSString *vetQuery = PPPetCareNormalizedText(self.vetQuery);
    NSString *clinicQuery = PPPetCareNormalizedText(self.clinicQuery);
    NSInteger kindID = self.selectedMainKind ? self.selectedMainKind.ID : 0;

    NSMutableArray<VetMedicineModel *> *medicines = [NSMutableArray array];
    for (VetMedicineModel *item in self.allMedicines) {
        if ([item isCareProduct]) {
            continue;
        }
        if (kindID > 0 && ![self pp_animalTypes:item.animalTypes matchMainKind:self.selectedMainKind]) {
            continue;
        }
        if (![self pp_medicine:item matchesFilter:self.medicineFilter]) {
            continue;
        }
        if (medicineQuery.length > 0) {
            NSString *haystack = PPPetCareNormalizedText([@[PPPetCareSafeString(item.title),
                                                           PPPetCareSafeString(item.title_lowercase)]
                                                         componentsJoinedByString:@" "]);
            if (![haystack containsString:medicineQuery]) {
                continue;
            }
        }
        [medicines addObject:item];
    }
    self.filteredMedicines = medicines.copy;

    NSMutableArray<VetModel *> *vets = [NSMutableArray array];
    NSMutableArray<VetModel *> *clinics = [NSMutableArray array];
    for (VetModel *vet in self.allVets) {
        if (kindID > 0 && ![self pp_vet:vet matchesMainKind:self.selectedMainKind]) {
            continue;
        }
        // Provider identity belongs to the tab and cannot be cleared by a filter.
        if (vet.type == VetTypePersonal && [self pp_vet:vet matchesFilter:self.vetFilter] &&
            [self pp_vet:vet matchesQuery:vetQuery]) {
            [vets addObject:vet];
        }
        if (vet.type == VetTypeCompany && [self pp_vet:vet matchesFilter:self.clinicFilter] &&
            [self pp_vet:vet matchesQuery:clinicQuery]) {
            [clinics addObject:vet];
        }
    }
    self.filteredVets = vets.copy;
    self.filteredClinics = clinics.copy;

    [self.collectionView reloadData];
    [self pp_updateDiscoveryAnimated:NO];
}

- (BOOL)pp_vet:(VetModel *)vet matchesQuery:(NSString *)query
{
    if (query.length == 0) return YES;
    NSMutableArray<NSString *> *searchParts = [NSMutableArray array];
    if (vet.title.length > 0) [searchParts addObject:vet.title];
    if (vet.name_lowercase.length > 0) [searchParts addObject:vet.name_lowercase];
    if (vet.cityName.length > 0) [searchParts addObject:vet.cityName];
    if (vet.address.length > 0) [searchParts addObject:vet.address];
    if (vet.licenseNumber.length > 0) [searchParts addObject:vet.licenseNumber];
    if (vet.workingHours.length > 0) [searchParts addObject:vet.workingHours];
    if (vet.workingAreas.count > 0) [searchParts addObjectsFromArray:vet.workingAreas];
    if (vet.animalTypes.count > 0) [searchParts addObjectsFromArray:vet.animalTypes];
    NSString *haystack = PPPetCareNormalizedText([searchParts componentsJoinedByString:@" "]);
    return [haystack containsString:query];
}

- (BOOL)pp_medicine:(VetMedicineModel *)medicine matchesFilter:(PPPetCareMedicineFilter)filter
{
    if (medicine.isPublished == NO || medicine.isDisabled) {
        return NO;
    }
    switch (filter) {
        case PPPetCareMedicineFilterAvailable:
            return medicine.isAvailable && medicine.stockQuantity > 0;
        case PPPetCareMedicineFilterInStock:
            return medicine.stockQuantity > 0;
        case PPPetCareMedicineFilterNew:
            if (medicine.isNew) {
                return YES;
            }
            if (!medicine.createdAt) {
                return YES;
            }
            return [medicine.createdAt timeIntervalSinceNow] >= -(30.0 * 24.0 * 60.0 * 60.0);
        case PPPetCareMedicineFilterAll:
        default:
            return YES;
    }
}

- (BOOL)pp_vet:(VetModel *)vet matchesFilter:(PPPetCareVetFilter)filter
{
    if (vet.isDisabled) {
        return NO;
    }
    if (![self pp_vetIsApprovedForListing:vet]) {
        return NO;
    }
    switch (filter) {
        case PPPetCareVetFilterWithPhone:
            return [PPVetContactRouting callURLWithPhone:vet.phone ?: @"" whatsapp:vet.whatsapp ?: @""] != nil;
        case PPPetCareVetFilterAll:
        default:
            return YES;
    }
}

- (BOOL)pp_vetIsApprovedForListing:(VetModel *)vet
{
    NSString *verificationStatus = PPPetCareSafeString(vet.verificationStatus).lowercaseString;
    if (verificationStatus.length == 0) {
        return YES;
    }

    static NSSet<NSString *> *approvedStatuses = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        approvedStatuses = [NSSet setWithArray:@[@"approved", @"active", @"verified"]];
    });

    return [approvedStatuses containsObject:verificationStatus];
}

- (BOOL)pp_animalTypes:(NSArray<NSString *> *)animalTypes matchMainKind:(MainKindsModel *)mainKind
{
    if (!mainKind) {
        return YES;
    }
    if (animalTypes.count == 0) {
        return YES;
    }

    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
    if (mainKind.ID > 0) {
        [candidates addObject:[NSString stringWithFormat:@"%ld", (long)mainKind.ID]];
    }
    for (NSString *value in @[PPPetCareSafeString(mainKind.KindName), PPPetCareSafeString(mainKind.KindNameEn), PPPetCareSafeString(mainKind.KindNameAr)]) {
        NSString *normalized = PPPetCareNormalizedText(value);
        if (normalized.length > 0) {
            [candidates addObject:normalized];
        }
    }

    for (NSString *animalType in animalTypes) {
        NSString *normalizedAnimalType = PPPetCareNormalizedText(animalType);
        for (NSString *candidate in candidates) {
            if ([normalizedAnimalType isEqualToString:candidate]) {
                return YES;
            }
        }
    }
    return NO;
}

- (BOOL)pp_vet:(VetModel *)vet matchesMainKind:(MainKindsModel *)mainKind
{
    if (!mainKind) {
        return YES;
    }
    if (vet.supportedKindIDs.count > 0) {
        for (NSNumber *kindID in vet.supportedKindIDs) {
            if (kindID.integerValue == mainKind.ID) {
                return YES;
            }
        }
    }
    if (vet.animalTypes.count > 0) {
        return [self pp_animalTypes:vet.animalTypes matchMainKind:mainKind];
    }
    return vet.petMainKindID == mainKind.ID;
}


#pragma mark - Collection

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)indexPath
{
    UICollectionReusableView *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                        withReuseIdentifier:PPCareResultsStatusIdentifier
                                                                               forIndexPath:indexPath];
    UIStackView *status = self.discoveryView.resultsStatusView;
    status.frame = header.bounds;
    status.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    if (status.superview != header) [header addSubview:status];
    return header;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section
{
    if (self.selectedSection == PPPetCareInitialSectionMedicines) {
        return self.filteredMedicines.count;
    }
    return self.visibleVets.count;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                          cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (self.selectedSection == PPPetCareInitialSectionMedicines) {
        PPUniversalCell *cell = (PPUniversalCell *)[PPUniversalCell pp_dequeueFromCollectionView:collectionView indexPath:indexPath];
        cell.delegate = self;
        cell.indexPath = indexPath;
        cell.hideTopBadge = YES;
        cell.showsSubtitle = YES;
        cell.usesCarePalette = YES;
        cell.onTap = nil;
        if (indexPath.item < self.filteredMedicines.count) {
            VetMedicineModel *medicine = self.filteredMedicines[indexPath.item];
            NSString *mainKindName = self.selectedMainKind ? [self pp_mainKindNameForID:self.selectedMainKind.ID] : PPPetCareLocalized(@"pet_care_all_pets", @"All pets");
            PPUniversalCellViewModel *vm = [self pp_universalViewModelForMedicine:medicine
                                                                      mainKindName:mainKindName
                                                                        indexPath:indexPath];
            [cell applyViewModel:vm
                         context:PPCellForMarket
                       layoutMode:PPCellLayoutModeMarket
                     discountMode:PPDiscountStylePlain
                      imageLoader:^(UIImageView *imageView,
                                    NSString *url,
                                    UIImage *placeholder,
                                    UIView *card) {
                (void)card;
                imageView.contentMode = UIViewContentModeScaleAspectFit;
                imageView.clipsToBounds = YES;
                [[PPImageLoaderManager shared] setImageOnImageView:imageView
                                                               url:url
                                                       placeholder:placeholder
                                                  transitionStyle:PPImageTransitionStyleFade
                                                        complation:nil];
            }];
            cell.selected = [PPPetCareMedicineItemIdentifier(medicine) isEqualToString:self.selectedMedicineID];
        }
        return cell;
    }

    PPPetCareVetCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:PPPetCareVetCell.reuseIdentifier
                                                                       forIndexPath:indexPath];
    if (indexPath.item < self.visibleVets.count) {
        VetModel *vet = self.visibleVets[indexPath.item];
        [cell configureWithVet:vet mainKindName:[self pp_mainKindNameForID:vet.petMainKindID]];
        __weak typeof(self) weakSelf = self;
        cell.onDetailsTap = ^{
            __strong typeof(weakSelf) self = weakSelf;
            [self pp_openObject:vet];
        };
        cell.onCallTap = ^{
            __strong typeof(weakSelf) self = weakSelf;
            [self pp_callVet:vet];
        };
        cell.onWhatsAppTap = ^{
            __strong typeof(weakSelf) self = weakSelf;
            [self pp_openWhatsAppForVet:vet];
        };
    }
    return cell;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath
{
    CGFloat width = CGRectGetWidth(collectionView.bounds);
    UIEdgeInsets inset = ((UICollectionViewFlowLayout *)collectionViewLayout).sectionInset;
    CGFloat available = MAX(1, width - inset.left - inset.right);
    if (self.selectedSection == PPPetCareInitialSectionMedicines) {
        BOOL accessibility = PPPetCareUsesAccessibilityLayout(self.traitCollection);
        NSInteger columns = accessibility ? 1 : (available >= 680 ? 3 : (available >= 328 ? 2 : 1));
        CGFloat itemWidth = floor((available - (columns - 1) * ((UICollectionViewFlowLayout *)collectionViewLayout).minimumInteritemSpacing) / columns);
        if (@available(iOS 16.0, *)) {
            if (indexPath.item < self.filteredMedicines.count) {
                // Flow layout centers unequal items vertically. Measure the same row
                // together so every package and price begins on a stable baseline.
                NSUInteger first = (indexPath.item / columns) * columns;
                NSUInteger end = MIN(self.filteredMedicines.count, first + columns);
                CGFloat rowHeight = 0;
                for (NSUInteger item = first; item < end; item++) {
                    NSIndexPath *path = [NSIndexPath indexPathForItem:item inSection:indexPath.section];
                    PPUniversalCellViewModel *vm = [self pp_universalViewModelForMedicine:self.filteredMedicines[item]
                                                                             mainKindName:@""
                                                                                indexPath:path];
                    vm.badgeText = @"";
                    CGFloat height = [PPUniversalCardHostingCell discoveryFittingHeightForViewModel:vm
                        width:itemWidth contentSizeCategory:self.traitCollection.preferredContentSizeCategory
                        dataViewPresentation:NO];
                    rowHeight = MAX(rowHeight, height);
                }
                return CGSizeMake(itemWidth, rowHeight);
            }
        }
        // Geometry depends only on width and text category, never on image arrival or scrolling.
        CGFloat informationHeight = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
            scaledValueForValue:192 compatibleWithTraitCollection:self.traitCollection];
        CGFloat imageHeight = MIN(220, MAX(128, itemWidth * 0.72));
        return CGSizeMake(itemWidth, ceil(imageHeight + informationHeight));
    }
    if (indexPath.item < self.visibleVets.count) {
        VetModel *vet = self.visibleVets[indexPath.item];
        CGFloat measuredHeight = [PPPetCareVetCell preferredHeightForVet:vet
                                                             mainKindName:[self pp_mainKindNameForID:vet.petMainKindID]
                                                                    width:available
                                                          traitCollection:self.traitCollection];
        return CGSizeMake(available, measuredHeight);
    }
    return CGSizeMake(available, 400.0);
}

- (BOOL)collectionView:(UICollectionView *)collectionView shouldSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    // Provider information and actions have their own SwiftUI hit regions.
    // UIKit selection must never open Details while a contact button is used.
    return self.selectedSection == PPPetCareInitialSectionMedicines;
}

- (BOOL)collectionView:(UICollectionView *)collectionView shouldHighlightItemAtIndexPath:(NSIndexPath *)indexPath
{
    return self.selectedSection == PPPetCareInitialSectionMedicines;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (self.selectedSection == PPPetCareInitialSectionMedicines) {
        if (indexPath.item < self.filteredMedicines.count) {
            [self pp_selectMedicine:self.filteredMedicines[indexPath.item]];
        }
        return;
    } else {
        if (indexPath.item < self.visibleVets.count) {
            [self pp_openObject:self.visibleVets[indexPath.item]];
        }
    }
}

- (void)collectionView:(UICollectionView *)collectionView didHighlightItemAtIndexPath:(NSIndexPath *)indexPath
{
    UICollectionViewCell *cell = [collectionView cellForItemAtIndexPath:indexPath];
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.12 animations:^{
        cell.transform = UIAccessibilityIsReduceMotionEnabled() ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.985, 0.985);
        cell.alpha = 0.92;
    }];
}

- (void)collectionView:(UICollectionView *)collectionView didUnhighlightItemAtIndexPath:(NSIndexPath *)indexPath
{
    UICollectionViewCell *cell = [collectionView cellForItemAtIndexPath:indexPath];
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.20
                          delay:0.0
         usingSpringWithDamping:0.78
          initialSpringVelocity:0.4
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        cell.transform = CGAffineTransformIdentity;
        cell.alpha = 1.0;
    } completion:nil];
}

#pragma mark - Universal Cell

- (void)PPUniversalCell_tapCard:(PPUniversalCellViewModel *)universalModel
{
    if ([universalModel.ModelObject isKindOfClass:VetMedicineModel.class]) {
        [self pp_selectMedicine:(VetMedicineModel *)universalModel.ModelObject];
    }
    [self pp_openObject:universalModel.ModelObject];
}

- (void)PPUniversalCell_changeQuantity:(PPUniversalCellViewModel *)vm
                              quantity:(NSInteger)quantity
{
    if (![vm.ModelObject isKindOfClass:VetMedicineModel.class]) {
        return;
    }

    VetMedicineModel *medicine = (VetMedicineModel *)vm.ModelObject;
    [self pp_selectMedicine:medicine];

    if (![PPNetworkRetryHelper isNetworkAvailable]) {
        [PPAlertHelper showWarningIn:self
                               title:kLang(@"offline_action_title")
                            subtitle:kLang(@"offline_action_message")
                          completion:nil];
        [self pp_reloadMedicineCellForViewModel:vm];
        return;
    }

    if (![self pp_ensureSignedInForAction]) {
        [self pp_reloadMedicineCellForViewModel:vm];
        return;
    }

    NSInteger maxStock = MAX(medicine.stockQuantity, 0);
    NSInteger safeQuantity = MAX(0, quantity);

    if (!medicine.isAvailable || maxStock <= 0) {
        if (safeQuantity > 0) {
            [PPHUD showError:kLang(@"Out of stock")];
            [PPFunc triggerWarningHaptic];
        }
        [self pp_reloadMedicineCellForViewModel:vm];
        return;
    }

    if (safeQuantity > maxStock) {
        safeQuantity = maxStock;
        [PPHUD showInfo:[NSString stringWithFormat:@"%@ %ld %@",
                         kLang(@"Only"),
                         (long)maxStock,
                         kLang(@"left in stock")]];
    }

    CartManager *cart = [CartManager sharedManager];
    NSString *itemID = PPPetCareMedicineItemIdentifier(medicine);
    CartItem *existing = itemID.length > 0 ? [cart getCartItemForItemID:itemID] : nil;

    if (safeQuantity == 0) {
        if (existing) {
            [cart removeItem:existing];
            [PPFunc triggerWarningHaptic];
        }
        [self pp_reloadMedicineCellForViewModel:vm];
        return;
    }

    CartItem *item = PPPetCareCartItemForMedicine(medicine, safeQuantity);
    if (!item) {
        [self pp_reloadMedicineCellForViewModel:vm];
        return;
    }

    if (existing) {
        __weak typeof(self) weakSelf = self;
        [cart updateQuantity:safeQuantity
                     forItem:item
                  completion:^(BOOL success) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!success) {
                    [PPHUD showError:kLang(@"Out of stock")];
                    [PPFunc triggerWarningHaptic];
                } else if (safeQuantity == 1) {
                    [PPFunc triggerLightHaptic];
                } else {
                    [PPFunc triggerMediumHaptic];
                }
                [self pp_reloadMedicineCellForViewModel:vm];
                [self pp_updateCartBadge];
            });
        }];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [cart addItem:item
presentingViewController:self
       completion:^(BOOL didAdd, BOOL didCancel) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) { return; }
        if (didCancel) {
            [self pp_reloadMedicineCellForViewModel:vm];
            return;
        }
        if (!didAdd) {
            [PPHUD showError:kLang(@"Out of stock")];
            [PPFunc triggerWarningHaptic];
            [self pp_reloadMedicineCellForViewModel:vm];
            return;
        }

        if (safeQuantity == 1) {
            [PPFunc triggerLightHaptic];
        } else {
            [PPFunc triggerMediumHaptic];
        }
        [self pp_updateCartBadge];
        [self pp_reloadMedicineCellForViewModel:vm];
    }];
}

- (PPUniversalCellViewModel *)pp_universalViewModelForMedicine:(VetMedicineModel *)medicine
                                                   mainKindName:(NSString *)mainKindName
                                                     indexPath:(NSIndexPath *)indexPath
{
    PPUniversalCellViewModel *vm = [[PPUniversalCellViewModel alloc] initWithModel:nil
                                                                           context:PPCellForMarket];
    NSString *currency = PPPetCareMedicineCurrencyCode(medicine);
    NSNumber *price = @(MAX(medicine.price, 0.0));
    NSString *fallbackTitle = PPPetCareLocalized(@"pet_care_medicine_untitled", @"Medicine");
    NSString *fallbackSubtitle = PPPetCareLocalized(@"pet_care_medicine_default_subtitle", @"Care essentials prepared by approved veterinary partners.");
    NSString *stockText = medicine.stockQuantity > 0
        ? [NSString stringWithFormat:PPPetCareLocalized(@"pet_care_viewer_stock_units_format", @"%ld in stock"), (long)medicine.stockQuantity]
        : PPPetCareLocalized(@"pet_care_medicine_out_of_stock", @"Out of stock");

    vm.ModelObject = medicine;
    vm.ModelID = PPPetCareMedicineItemIdentifier(medicine);
    vm.modelType = NSStringFromClass([VetMedicineModel class]);
    vm.modelContext = PPCellForMarket;
    vm.indexPath = indexPath;
    vm.title = medicine.title.length > 0 ? medicine.title : fallbackTitle;
    vm.subtitle = medicine.medicineDescription.length > 0 ? medicine.medicineDescription : fallbackSubtitle;
    vm.price = price;
    vm.finalPrice = price;
    vm.priceText = [GM formatPrice:price currencyCode:currency] ?: [NSString stringWithFormat:@"%.2f %@", medicine.price, currency];
    vm.currencyCode = currency;
    vm.imageURL = medicine.imageUrl ?: @"";
    vm.blurHash = medicine.blurHash ?: @"";
    vm.placeholder = [UIImage imageNamed:@"petcare_placeholder"];
    vm.preferredAspectRatio = 1.0;
    vm.imageSize = CGSizeMake(1.0, 1.0);
    vm.itemQuantitiy = MAX(medicine.stockQuantity, 0);
    NSArray<NSString *> *names = PPPetCareListedSpecies(medicine);
    NSMutableArray<NSString *> *isolated = [NSMutableArray arrayWithCapacity:names.count];
    for (NSString *name in names) {
        [isolated addObject:[NSString stringWithFormat:@"\u2068%@\u2069", name]];
    }
    NSString *listed = isolated.count ? [isolated componentsJoinedByString:kLang(@"medicine_record_list_separator")]
                                     : kLang(@"medicine_record_not_supplied");
    vm.careListedSpeciesText = [NSString stringWithFormat:kLang(@"care_listing_species"), listed];
    BOOL eligible = PPPetCareMedicinePurchaseEligible(medicine);
    vm.careListingAvailable = eligible && medicine.stockQuantity > 0;
    vm.availabilityText = kLang(!eligible ? @"pet_care_medicine_not_available"
        : (vm.careListingAvailable ? @"pet_care_medicine_available" : @"pet_care_medicine_out_of_stock"));
    vm.stockStatusText = stockText;
    vm.badgeText = mainKindName.length > 0 ? mainKindName : PPPetCareLocalized(@"pet_care_all_pets", @"All pets");
    vm.location = @"";
    vm.isOwner = NO;
    vm.isNew = medicine.createdAt == nil || [medicine.createdAt timeIntervalSinceNow] >= -(14.0 * 24.0 * 60.0 * 60.0);
    vm.hasOffer = NO;

    return vm;
}

- (NSIndexPath *)pp_indexPathForMedicineID:(NSString *)medicineID
{
    if (medicineID.length == 0) {
        return nil;
    }

    NSUInteger index = [self.filteredMedicines indexOfObjectPassingTest:^BOOL(VetMedicineModel * _Nonnull obj, NSUInteger idx, BOOL * _Nonnull stop) {
        (void)idx;
        return [PPPetCareMedicineItemIdentifier(obj) isEqualToString:medicineID];
    }];
    if (index == NSNotFound) {
        return nil;
    }
    return [NSIndexPath indexPathForItem:index inSection:0];
}

- (void)pp_selectMedicine:(VetMedicineModel *)medicine
{
    NSString *medicineID = PPPetCareMedicineItemIdentifier(medicine);
    NSString *previousID = self.selectedMedicineID ?: @"";
    if ((medicineID.length == 0 && previousID.length == 0) || [previousID isEqualToString:medicineID]) {
        return;
    }

    self.selectedMedicineID = medicineID ?: @"";
    if (!self.collectionView) {
        return;
    }

    NSMutableArray<NSIndexPath *> *indexPaths = [NSMutableArray array];
    NSIndexPath *previousIndexPath = [self pp_indexPathForMedicineID:previousID];
    NSIndexPath *currentIndexPath = [self pp_indexPathForMedicineID:self.selectedMedicineID];
    if (previousIndexPath) {
        [indexPaths addObject:previousIndexPath];
    }
    if (currentIndexPath && ![currentIndexPath isEqual:previousIndexPath]) {
        [indexPaths addObject:currentIndexPath];
    }

    if (indexPaths.count > 0) {
        [self.collectionView reloadItemsAtIndexPaths:indexPaths];
    } else {
        [self.collectionView reloadData];
    }
}

- (void)pp_reloadMedicineCellForViewModel:(PPUniversalCellViewModel *)vm
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self pp_reloadMedicineCellForViewModel:vm];
        });
        return;
    }

    if (!self.collectionView || self.selectedSection != PPPetCareInitialSectionMedicines) {
        return;
    }

    NSIndexPath *indexPath = vm.indexPath;
    if ((!indexPath || indexPath.item >= self.filteredMedicines.count) && vm.ModelID.length > 0) {
        indexPath = [self pp_indexPathForMedicineID:vm.ModelID];
    }

    if (indexPath && indexPath.item < self.filteredMedicines.count) {
        [self.collectionView reloadItemsAtIndexPaths:@[indexPath]];
        return;
    }

    [self pp_reloadVisibleMedicineCells];
}

- (void)pp_reloadVisibleMedicineCells
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self pp_reloadVisibleMedicineCells];
        });
        return;
    }

    if (!self.collectionView || self.selectedSection != PPPetCareInitialSectionMedicines) {
        return;
    }

    NSArray<NSIndexPath *> *visible = self.collectionView.indexPathsForVisibleItems;
    if (visible.count == 0) {
        return;
    }
    [self.collectionView reloadItemsAtIndexPaths:visible];
}

- (BOOL)pp_ensureSignedInForAction
{
    if (UserManager.sharedManager.isUserLoggedIn) {
        return YES;
    }
    [PPFunc triggerWarningHaptic];
    [UserManager showPromptOnTopController];
    return NO;
}

#pragma mark - Routing

- (void)pp_openObject:(id)object
{
    if (!object) {
        return;
    }
    if ([object isKindOfClass:VetMedicineModel.class]) {
        [self pp_presentMedicineDetails:(VetMedicineModel *)object];
        return;
    }
    if ([object isKindOfClass:VetModel.class]) {
        [self pp_presentVetDetails:(VetModel *)object];
        return;
    }
    [PPOverlayCoordinator pp_openDetailForObject:object
                                         fromVC:self
                                     routingNav:(PPNavigationController *)self.navigationController];
}

- (void)pp_presentMedicineDetails:(VetMedicineModel *)medicine
{
    NSString *mainKindName = self.selectedMainKind
        ? [self pp_mainKindNameForID:self.selectedMainKind.ID]
        : PPPetCareLocalized(@"pet_care_all_pets", @"All pets");
    PPPetCareViewerVC *viewer = [[PPPetCareViewerVC alloc] initWithMedicine:medicine
                                                               mainKindName:mainKindName];
    [self pp_openPetCareViewer:viewer];
}

- (void)pp_presentVetDetails:(VetModel *)vet
{
    PPPetCareVetViewrVC *viewer = [[PPPetCareVetViewrVC alloc] initWithVet:vet
                                                              mainKindName:[self pp_mainKindNameForID:vet.petMainKindID]];
    [self pp_openPetCareViewer:viewer];
}

- (void)pp_openPetCareViewer:(UIViewController *)viewer
{
    if (!viewer) {
        return;
    }
    viewer.hidesBottomBarWhenPushed = YES;
    UINavigationController *nav = self.navigationController;
    if (nav) {
        if (!PPIOS26()) {
            UIView *dimView = [[UIView alloc] initWithFrame:self.view.bounds];
            dimView.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.0];
            dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            dimView.tag = 8726;
            dimView.accessibilityLabel = @"pp.serviceViewerDim";
            [self.view addSubview:dimView];
            [UIView animateWithDuration:0.22
                                  delay:0.0
                                options:UIViewAnimationOptionCurveEaseOut
                             animations:^{
                dimView.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.22];
            } completion:nil];
        }
        [nav pushViewController:viewer animated:YES];
        return;
    }

    PPNavigationController *wrapped = [[PPNavigationController alloc] initWithRootViewController:viewer];
    wrapped.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:wrapped animated:YES completion:nil];
}

- (void)pp_callVet:(VetModel *)vet
{
    if (![PPVetContactRouting isContactAllowedWithStatus:vet.verificationStatus ?: @"" disabled:vet.isDisabled]) return;
    [self pp_openProviderContactURL:[PPVetContactRouting callURLWithPhone:vet.phone ?: @""
                                                                whatsapp:vet.whatsapp ?: @""]];
}

- (void)pp_openWhatsAppForVet:(VetModel *)vet
{
    if (![PPVetContactRouting isContactAllowedWithStatus:vet.verificationStatus ?: @"" disabled:vet.isDisabled]) return;
    [self pp_openProviderContactURL:[PPVetContactRouting whatsAppURLWithPhone:vet.phone ?: @""
                                                                    whatsapp:vet.whatsapp ?: @""]];
}

- (void)pp_openProviderContactURL:(NSURL *)url
{
    if (self.openingProviderContact || self.presentedViewController) return;
    if (!url || ![UIApplication.sharedApplication canOpenURL:url]) {
        [self pp_showProviderContactError];
        return;
    }
    self.openingProviderContact = YES;
    __weak typeof(self) weakSelf = self;
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL success) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.openingProviderContact = NO;
            if (!success && self.viewIfLoaded.window) [self pp_showProviderContactError];
        });
    }];
}

- (void)pp_showProviderContactError
{
    if (self.presentedViewController) return;
    [PPAlertHelper showWarningIn:self
                          title:[PPVetDetailLocalization textForKey:@"vet_detail_contact_error_title"]
                       subtitle:[PPVetDetailLocalization textForKey:@"vet_card_contact_error_body"]];
}

- (NSString *)pp_mainKindNameForID:(NSInteger)kindID
{
    if (kindID <= 0) {
        return PPPetCareLocalized(@"pet_care_all_pets", @"All pets");
    }
    for (MainKindsModel *kind in self.mainKinds) {
        if (kind.ID == kindID) {
            NSString *strictName = PPPetCareSafeString(Language.isRTL ? kind.KindNameAr : kind.KindNameEn);
            return strictName.length > 0 ? strictName : PPPetCareLocalized(@"pet_care_all_pets", @"All pets");
        }
    }
    return PPPetCareLocalized(@"pet_care_all_pets", @"All pets");
}

@end
