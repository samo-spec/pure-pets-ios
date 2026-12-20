//
//  PPCompleteProfileVC.m
//  Pure Pets
//

#import "PPCompleteProfileVC.h"
#import "PPPermissionHelper.h"
#import "PPModernAvatarRenderer.h"
#import "PPProfileTextFieldCell.h"
#import "PPProfilePhoneCell.h"
#import "PPProfileTextViewCell.h"
#import "PPProfileSelectorCell.h"
#import "UserModel.h"
#import "UserManager.h"
#import "PPVerificationCodeViewController.h"
#import "CitiesManager.h"
#import "CountryCodeModel.h"
#import "CountryModel.h"
#import "Language.h"
#import "PPFirebaseSessionBridge.h"
#import "PPAuthScaffoldView.h"
#import "PPAlertHelper.h"

@import FirebaseAuth;
@import FirebaseStorage;
@import PhotosUI;

static inline void PPCompleteProfileDispatchMain(dispatch_block_t block)
{
    dispatch_async(dispatch_get_main_queue(), block);
}

typedef NS_ENUM(NSInteger, PPCompleteProfileSection) {
    PPCompleteProfileSectionIdentity = 0,
    PPCompleteProfileSectionContact,
    PPCompleteProfileSectionBio,
    PPCompleteProfileSectionCount
};

typedef NS_ENUM(NSInteger, PPCompleteProfileIdentityRow) {
    PPCompleteProfileIdentityRowUserName = 0,
    PPCompleteProfileIdentityRowFirstName,
    PPCompleteProfileIdentityRowLastName,
    PPCompleteProfileIdentityRowCount
};

typedef NS_ENUM(NSInteger, PPCompleteProfileContactRow) {
    PPCompleteProfileContactRowCountry = 0,
    PPCompleteProfileContactRowMobile,
    PPCompleteProfileContactRowEmail,
    PPCompleteProfileContactRowCount
};

typedef NS_ENUM(NSInteger, PPCompleteProfileBioRow) {
    PPCompleteProfileBioRowAbout = 0,
    PPCompleteProfileBioRowCount
};

typedef NS_ENUM(NSInteger, PPEmailVerificationSheetAction) {
    PPEmailVerificationSheetActionCheck = 1,
    PPEmailVerificationSheetActionSend,
    PPEmailVerificationSheetActionSave,
    PPEmailVerificationSheetActionLater
};

typedef NS_ENUM(NSInteger, PPEmailVerificationButtonStyle) {
    PPEmailVerificationButtonStylePrimary = 0,
    PPEmailVerificationButtonStyleSecondary,
    PPEmailVerificationButtonStyleAlternative,
    PPEmailVerificationButtonStyleQuiet
};

typedef void (^PPCompleteProfileCountrySelection)(CountryCodeModel *country);

static CGFloat const PPCompleteProfilePreferredSheetRatio = 0.89;
static CGFloat const PPCompleteProfileDefaultBottomInset = 24.0;
static CGFloat const PPCompleteProfileAvatarUploadMaxPixel = 1200.0;
static CGFloat const PPEmailVerificationCardMaximumWidth = 440.0;
static CGFloat const PPEmailVerificationCardMinimumWidth = 260.0;
static CGFloat const PPEmailVerificationCardMinimumHeight = 320.0;
static CGFloat const PPEmailVerificationCardFallbackHeight = 460.0;
static CGFloat const PPEmailVerificationCardMinimumContentWidth = 220.0;
static CGFloat const PPEmailVerificationIconBadgeSize = 56.0;
static CGFloat const PPEmailVerificationIconGlyphSize = 24.0;

static UISemanticContentAttribute PPCompleteProfileCurrentSemanticAttribute(void)
{
    return [Language semanticAttributeForCurrentLanguage];
}

static NSTextAlignment PPCompleteProfileCurrentTextAlignment(void)
{
    return [Language alignmentForCurrentLanguage];
}

@interface PPCompleteProfileCountryPickerController : UITableViewController <UISearchResultsUpdating>
@property (nonatomic, copy) NSArray<CountryCodeModel *> *allCountries;
@property (nonatomic, copy) NSArray<CountryCodeModel *> *filteredCountries;
@property (nonatomic, strong) CountryCodeModel *selectedCountry;
@property (nonatomic, copy) PPCompleteProfileCountrySelection onSelect;
- (instancetype)initWithCountries:(NSArray<CountryCodeModel *> *)countries
                  selectedCountry:(CountryCodeModel *)selectedCountry
                         onSelect:(PPCompleteProfileCountrySelection)onSelect;
@end

@implementation PPCompleteProfileCountryPickerController

- (instancetype)initWithCountries:(NSArray<CountryCodeModel *> *)countries
                  selectedCountry:(CountryCodeModel *)selectedCountry
                         onSelect:(PPCompleteProfileCountrySelection)onSelect
{
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (!self) {
        return nil;
    }
    _allCountries = [countries copy] ?: @[];
    _filteredCountries = _allCountries;
    _selectedCountry = selectedCountry;
    _onSelect = [onSelect copy];
    return self;
}

- (UIColor *)pp_canvasColor
{
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:1.0];
        }
        return [UIColor colorWithRed:0.969 green:0.961 blue:0.949 alpha:1.0];
    }];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = kLang(@"code_Palce");
    self.view.backgroundColor = [self pp_canvasColor];
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight = 64.0;
    self.tableView.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    [PPAuthScaffoldView applyNavigationTitleTypographyToBar:self.navigationController.navigationBar];

    UIButton *cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [cancelButton setTitle:kLang(@"Cancel") forState:UIControlStateNormal];
    cancelButton.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    [cancelButton addTarget:self action:@selector(pp_cancelTapped) forControlEvents:UIControlEventTouchUpInside];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:cancelButton];
    self.navigationItem.leftBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:cancelButton];

    UISearchController *searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    searchController.searchResultsUpdater = self;
    searchController.obscuresBackgroundDuringPresentation = NO;
    searchController.searchBar.placeholder = kLang(@"TapToSelect");
    self.navigationItem.searchController = searchController;
    self.definesPresentationContext = YES;
}

- (void)pp_cancelTapped
{
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.filteredCountries.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *cellIdentifier = @"PPCompleteProfileCountryCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellIdentifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellIdentifier];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.backgroundColor = UIColor.clearColor;
        cell.contentView.backgroundColor = UIColor.clearColor;
        cell.textLabel.font = [GM boldFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
        cell.detailTextLabel.font = [GM MidFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
        cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    }

    CountryCodeModel *country = self.filteredCountries[indexPath.row];
    NSString *name = country.country ?: @"";
    NSString *flag = country.flag ?: @"";
    cell.textLabel.text = flag.length > 0 ? [NSString stringWithFormat:@"%@  %@", flag, name] : name;
    NSArray<NSString *> *detailParts = [@[country.phoneCode ?: @"", country.isoCountryCode ?: @""]
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    cell.detailTextLabel.text = [detailParts componentsJoinedByString:@"  "];
    cell.accessoryType = country.ID == self.selectedCountry.ID ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    cell.textLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    cell.detailTextLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= self.filteredCountries.count) {
        return;
    }
    CountryCodeModel *country = self.filteredCountries[indexPath.row];
    if (self.onSelect) {
        self.onSelect(country);
    }
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController
{
    NSString *query = [[searchController.searchBar.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    if (query.length == 0) {
        self.filteredCountries = self.allCountries;
    } else {
        self.filteredCountries = [self.allCountries filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(CountryCodeModel *country, NSDictionary<NSString *,id> *bindings) {
            NSString *name = [country.country ?: @"" lowercaseString];
            NSString *phone = [country.phoneCode ?: @"" lowercaseString];
            NSString *iso = [country.isoCountryCode ?: @"" lowercaseString];
            return [name containsString:query] || [phone containsString:query] || [iso containsString:query];
        }]];
    }
    [self.tableView reloadData];
}

@end

@interface PPCompleteProfileVC ()
<
    UIAdaptivePresentationControllerDelegate,
    UITableViewDelegate,
    UITableViewDataSource,
    UITextFieldDelegate,
    UITextViewDelegate
>

@property (nonatomic, strong) UITableView *tableView;

@property (nonatomic, strong) PPAuthScaffoldView *authScaffoldView;
@property (nonatomic, strong) UIView *backgroundGlowViewTop;
@property (nonatomic, strong) UIView *backgroundGlowViewBottom;
@property (nonatomic, strong) UIView *topBarView;
@property (nonatomic, strong) PPAuthStepIndicatorView *authStepIndicatorView;
@property (nonatomic, strong) UIButton *saveBTN;
@property (nonatomic, strong) UIButton *skipBTN;

@property (nonatomic, strong) UIView *headerRoot;
@property (nonatomic, strong) UIView *headerCardView;
@property (nonatomic, strong) UILabel *headerEyebrowLabel;
@property (nonatomic, strong) UILabel *headerTitleLabel;
@property (nonatomic, strong) UILabel *headerHandleLabel;
@property (nonatomic, strong) UILabel *headerSubtitleLabel;
@property (nonatomic, strong) UIView *progressPillView;
@property (nonatomic, strong) UIProgressView *identityProgressView;
@property (nonatomic, strong) UIView *profileSaveFooter;
@property (nonatomic, strong) UILabel *progressPillLabel;
@property (nonatomic, strong) UIImageView *avatarIMV;
@property (nonatomic, strong) UIButton *addPhotoBtn;
@property (nonatomic, strong) UIImage *avatarPlaceholderImage;
@property (nonatomic, strong) UIImage *pendingAvatarImage;

@property (nonatomic, copy) NSString *draftUserName;
@property (nonatomic, copy) NSString *draftFirstName;
@property (nonatomic, copy) NSString *draftLastName;
@property (nonatomic, copy) NSString *draftUserEmail;
@property (nonatomic, copy) NSString *pendingVerificationEmail;
@property (nonatomic, copy) NSString *pendingVerificationUID;
@property (nonatomic, copy) NSString *emailToVerifyAfterProfileSave;
@property (nonatomic, assign) BOOL keepProfileOpenAfterEmailSave;
@property (nonatomic, strong) UIView *emailVerificationOverlay;
@property (nonatomic, copy) NSString *emailChoiceEmail;
@property (nonatomic, copy) NSString *emailChoiceUID;
@property (nonatomic, assign) BOOL emailSheetPreviousModalLock;
@property (nonatomic, copy) NSString *draftUserAbout;
@property (nonatomic, copy) NSString *draftMobileLocal;
@property (nonatomic, strong) CountryCodeModel *selectedPhoneCountry;

@property (nonatomic, assign) BOOL isSavingProfile;
@property (nonatomic, assign) BOOL didAnimateIntro;
@property (nonatomic, assign) BOOL didManuallySelectCountry;
@property (nonatomic, assign) CGFloat baseBottomContentInset;

@end

@implementation PPCompleteProfileVC

#pragma mark - Initializer

- (instancetype)initWithUser:(UserModel *)user
{
    self = [super initWithNibName:nil bundle:nil];
    if (!self) {
        return nil;
    }
    _editingUser = user ?: PPCurrentUser;
    return self;
}

- (instancetype)init
{
    NSAssert(NO, @"Use initWithUser: instead");
    return [self initWithUser:nil];
}

#pragma mark - Appearance

- (UIColor *)pp_canvasColor
{
    return [PPAuthScaffoldView identityCanvasColor];
}

- (UIColor *)pp_surfaceColor
{
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.17 green:0.17 blue:0.19 alpha:0.92];
        }
        return UIColor.whiteColor;
    }];
}

- (UIColor *)pp_surfaceBorderColor
{
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.85 green:0.80 blue:0.78 alpha:0.10];
        }
        return [UIColor colorWithRed:0.25 green:0.17 blue:0.18 alpha:0.08];
    }];
}

- (UIColor *)pp_brandColor
{
    return AppPrimaryClr ?: UIColor.systemOrangeColor;
}

- (void)pp_applyCanvas
{
    self.view.backgroundColor = [self pp_canvasColor];
    self.view.opaque = YES;
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.opaque = NO;
}

- (void)pp_applySheetPresentationIfNeeded
{
    CGFloat targetHeight = floor(UIScreen.mainScreen.bounds.size.height * PPCompleteProfilePreferredSheetRatio);
    self.preferredContentSize = CGSizeMake(CGRectGetWidth(self.view.bounds), targetHeight);

    if (@available(iOS 16.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        if (!sheet) {
            return;
        }

        UISheetPresentationControllerDetentIdentifier detentIdentifier = @"pp.complete-profile.detent";
        __weak typeof(self) weakSelf = self;
        UISheetPresentationControllerDetent *detent =
        [UISheetPresentationControllerDetent customDetentWithIdentifier:detentIdentifier
                                                               resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
            __strong typeof(weakSelf) self = weakSelf;
            CGFloat screenHeight = self.view.window.bounds.size.height > 0.0
                ? self.view.window.bounds.size.height
                : UIScreen.mainScreen.bounds.size.height;
            return MIN(context.maximumDetentValue, floor(screenHeight * PPCompleteProfilePreferredSheetRatio));
        }];
        sheet.detents = @[detent];
        sheet.selectedDetentIdentifier = detentIdentifier;
        sheet.largestUndimmedDetentIdentifier = detentIdentifier;
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 34.0;
        sheet.prefersScrollingExpandsWhenScrolledToEdge = NO;
        return;
    }

    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        sheet.detents = @[[UISheetPresentationControllerDetent largeDetent]];
        sheet.largestUndimmedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 34.0;
        sheet.prefersScrollingExpandsWhenScrolledToEdge = NO;
    }
}

#pragma mark - Lifecycle

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.edgesForExtendedLayout = UIRectEdgeAll;
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.baseBottomContentInset = PPCompleteProfileDefaultBottomInset;
    self.modalInPresentation = YES;
    self.presentationController.delegate = self;
    self.view.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    self.view.clipsToBounds = YES;
    self.view.layer.cornerRadius = 36.0;
    if (@available(iOS 13.0, *)) {
        self.view.layer.cornerCurve = kCACornerCurveContinuous;
    }

    [self pp_prepareDraftState];
    [self pp_applyCanvas];
    self.authScaffoldView = [[PPAuthScaffoldView alloc] initWithFrame:self.view.bounds];
    self.authScaffoldView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.authScaffoldView];
    [self pp_buildBackdrop];
    [self pp_buildTopBar];
    [self pp_configureNavigationChrome];
    [self pp_buildAuthStepIndicator];
    [self pp_buildTableView];
    [self pp_setupHeaderUI];
    [self pp_updateHeaderContent];
    [self pp_updateProfileProgressUI];
    [self pp_applySheetPresentationIfNeeded];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self pp_configureNavigationChrome];
    self.view.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    self.tableView.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    [self pp_applyCanvas];
    [self.tableView reloadData];
    [self pp_registerKeyboardNotifications];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [PPHUD dismiss];
    [self pp_unregisterKeyboardNotifications];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self pp_updateHeaderLayoutForWidth:CGRectGetWidth(self.tableView.bounds)];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];

    CGFloat topGlowWidth = CGRectGetWidth(self.backgroundGlowViewTop.bounds);
    CGFloat bottomGlowWidth = CGRectGetWidth(self.backgroundGlowViewBottom.bounds);
    self.backgroundGlowViewTop.layer.cornerRadius = topGlowWidth * 0.5;
    self.backgroundGlowViewBottom.layer.cornerRadius = bottomGlowWidth * 0.5;

    [self.headerCardView pp_setBorderColor:[self pp_surfaceBorderColor]];
    [self.avatarIMV pp_setBorderColor:[[UIColor whiteColor] colorWithAlphaComponent:0.62]];
    [self.addPhotoBtn pp_setBorderColor:[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithRed:0.17 green:0.17 blue:0.19 alpha:1.0]
            : UIColor.whiteColor;
    }]];

    [self pp_performIntroAnimationIfNeeded];
}

- (void)dealloc
{
    [self pp_unregisterKeyboardNotifications];
}

- (BOOL)presentationControllerShouldDismiss:(UIPresentationController *)presentationController
{
    return NO;
}

#pragma mark - Setup

- (void)pp_buildBackdrop
{
    UIView *topGlow = [[UIView alloc] init];
    topGlow.translatesAutoresizingMaskIntoConstraints = NO;
    topGlow.userInteractionEnabled = NO;
    topGlow.backgroundColor = [[self pp_brandColor] colorWithAlphaComponent:0.10];
    [topGlow pp_setShadowColor:[[self pp_brandColor] colorWithAlphaComponent:0.50]];
    topGlow.layer.shadowOpacity = 0.12;
    topGlow.layer.shadowRadius = 64.0;
    topGlow.layer.shadowOffset = CGSizeZero;
    [self.view addSubview:topGlow];

    UIView *bottomGlow = [[UIView alloc] init];
    bottomGlow.translatesAutoresizingMaskIntoConstraints = NO;
    bottomGlow.userInteractionEnabled = NO;
    bottomGlow.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat alpha = tc.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.05 : 0.08;
        return [UIColor colorWithRed:0.72 green:0.45 blue:0.42 alpha:alpha];
    }];
    [bottomGlow pp_setShadowColor:[UIColor colorWithRed:0.68 green:0.27 blue:0.33 alpha:1.0]];
    bottomGlow.layer.shadowOpacity = 0.08;
    bottomGlow.layer.shadowRadius = 72.0;
    bottomGlow.layer.shadowOffset = CGSizeZero;
    [self.view addSubview:bottomGlow];
    topGlow.hidden = YES;
    bottomGlow.hidden = YES;

    [NSLayoutConstraint activateConstraints:@[
        [topGlow.widthAnchor constraintEqualToConstant:220.0],
        [topGlow.heightAnchor constraintEqualToConstant:220.0],
        [topGlow.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:-72.0],
        [topGlow.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:84.0],

        [bottomGlow.widthAnchor constraintEqualToConstant:200.0],
        [bottomGlow.heightAnchor constraintEqualToConstant:200.0],
        [bottomGlow.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:48.0],
        [bottomGlow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:-64.0]
    ]];

    self.backgroundGlowViewTop = topGlow;
    self.backgroundGlowViewBottom = bottomGlow;
}

- (void)pp_buildTopBar
{
    UIView *topBar = [[UIView alloc] init];
    topBar.translatesAutoresizingMaskIntoConstraints = NO;
    topBar.backgroundColor = UIColor.clearColor;
    topBar.layer.cornerRadius = 0.0;
    topBar.layer.borderWidth = 0.0;
    topBar.layer.masksToBounds = NO;
    [topBar pp_setBorderColor:[self pp_surfaceBorderColor]];
    [topBar pp_setShadowColor:UIColor.blackColor];
    topBar.layer.shadowOpacity = 0.0;
    topBar.layer.shadowRadius = 0.0;
    topBar.layer.shadowOffset = CGSizeZero;
    if (@available(iOS 13.0, *)) {
        topBar.layer.cornerCurve = kCACornerCurveContinuous;
    }
    [self.view addSubview:topBar];
    self.topBarView = topBar;

    UIButton *skipButton = [self pp_actionButtonWithTitle:kLang(@"Skip") systemImageName:nil filled:NO action:@selector(onDismiss)];
    UIButton *saveButton = [self pp_actionButtonWithTitle:kLang(@"Save") systemImageName:nil filled:YES action:@selector(saveTapped)];
    [topBar addSubview:skipButton];
    [topBar addSubview:saveButton];
    self.skipBTN = skipButton;
    self.saveBTN = saveButton;

    NSLayoutConstraint *topBarLeading = [topBar.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:20.0];
    NSLayoutConstraint *topBarTrailing = [topBar.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-20.0];
    topBarLeading.priority = UILayoutPriorityDefaultHigh;
    topBarTrailing.priority = UILayoutPriorityDefaultHigh;

    [NSLayoutConstraint activateConstraints:@[
        [topBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12.0],
        topBarLeading,
        topBarTrailing,
        [topBar.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [topBar.widthAnchor constraintLessThanOrEqualToConstant:600.0],
        [topBar.heightAnchor constraintEqualToConstant:52.0],

        [skipButton.leadingAnchor constraintEqualToAnchor:topBar.leadingAnchor constant:10.0],
        [skipButton.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [skipButton.widthAnchor constraintGreaterThanOrEqualToConstant:82.0],
        [skipButton.heightAnchor constraintEqualToConstant:44.0],

        [saveButton.trailingAnchor constraintEqualToAnchor:topBar.trailingAnchor constant:-10.0],
        [saveButton.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [saveButton.widthAnchor constraintGreaterThanOrEqualToConstant:108.0],
        [saveButton.heightAnchor constraintEqualToConstant:44.0]
    ]];
}

- (void)pp_configureNavigationChrome
{
    if (!self.navigationController) {
        return;
    }

    self.navigationController.navigationBarHidden = NO;
    self.navigationController.navigationBar.translucent = YES;
    UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
    [appearance configureWithTransparentBackground];
    appearance.backgroundColor = UIColor.clearColor;
    appearance.backgroundEffect = nil;
    appearance.shadowColor = UIColor.clearColor;
    appearance.shadowImage = [UIImage new];
    self.navigationController.navigationBar.standardAppearance = appearance;
    self.navigationController.navigationBar.scrollEdgeAppearance = appearance;
    self.navigationController.navigationBar.compactAppearance = appearance;
    if (@available(iOS 15.0, *)) {
        self.navigationController.navigationBar.compactScrollEdgeAppearance = appearance;
    }
    self.navigationController.navigationBar.backgroundColor = UIColor.clearColor;
    [self.navigationController.navigationBar setBackgroundImage:[UIImage new] forBarMetrics:UIBarMetricsDefault];
    self.navigationController.navigationBar.shadowImage = [UIImage new];
    self.navigationController.navigationBar.tintColor = [self pp_brandColor];
    [PPAuthScaffoldView applyNavigationTitleTypographyToBar:self.navigationController.navigationBar];
    self.navigationItem.title = kLang(@"Complete_Profile");

    self.topBarView.hidden = YES;
    self.skipBTN.hidden = YES;
    if (!self.profileSaveFooter) self.saveBTN.hidden = YES;

    UIButton *skipButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [skipButton setTitle:kLang(@"Skip") forState:UIControlStateNormal];
    skipButton.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    [skipButton addTarget:self action:@selector(onDismiss) forControlEvents:UIControlEventTouchUpInside];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:skipButton];
    skipButton.accessibilityIdentifier = @"pp.auth.navigation.skip";
    self.navigationItem.leftBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:skipButton];
    self.navigationItem.rightBarButtonItem = nil;
    self.skipBTN = skipButton;
    [self pp_setSaving:self.isSavingProfile];
}

- (void)pp_buildAuthStepIndicator
{
    PPAuthStepIndicatorView *stepView = [[PPAuthStepIndicatorView alloc] initWithStepTitles:[PPAuthScaffoldView defaultStepTitles]];
    [stepView updateCurrentStepIndex:2 completedStepIndex:1 animated:NO];
    [self.view addSubview:stepView];
    self.authStepIndicatorView = stepView;

    NSLayoutConstraint *stepLeading = [stepView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:24.0];
    NSLayoutConstraint *stepTrailing = [stepView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-24.0];
    stepLeading.priority = UILayoutPriorityDefaultHigh;
    stepTrailing.priority = UILayoutPriorityDefaultHigh;

    NSLayoutConstraint *stepTop = self.navigationController
        ? [stepView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8.0]
        : [stepView.topAnchor constraintEqualToAnchor:self.topBarView.bottomAnchor constant:12.0];

    [NSLayoutConstraint activateConstraints:@[
        stepTop,
        stepLeading,
        stepTrailing,
        [stepView.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [stepView.widthAnchor constraintLessThanOrEqualToConstant:560.0],
        [stepView.heightAnchor constraintEqualToConstant:38.0]
    ]];
}

- (UIButton *)pp_actionButtonWithTitle:(NSString *)title
                       systemImageName:(NSString *)systemImageName
                                filled:(BOOL)filled
                                action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button setTitle:title ?: @"" forState:UIControlStateNormal];
    UIImage *image = systemImageName.length > 0 ? [UIImage systemImageNamed:systemImageName] : nil;
    [button setImage:image forState:UIControlStateNormal];
    BOOL hasImage = (image != nil);
    button.titleLabel.font = [GM boldFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    button.layer.cornerRadius = 22.0;
    button.layer.masksToBounds = NO;
    button.contentEdgeInsets = UIEdgeInsetsMake(10.0, hasImage ? 14.0 : 18.0, 10.0, hasImage ? 14.0 : 18.0);
    button.imageEdgeInsets = hasImage ? UIEdgeInsetsMake(0.0, -3.0, 0.0, 3.0) : UIEdgeInsetsZero;
    button.titleEdgeInsets = hasImage ? UIEdgeInsetsMake(0.0, 3.0, 0.0, -3.0) : UIEdgeInsetsZero;
    button.semanticContentAttribute = hasImage ? UISemanticContentAttributeForceLeftToRight : PPCompleteProfileCurrentSemanticAttribute();
    button.tintColor = filled ? UIColor.whiteColor : [self pp_brandColor];
    [button setTitleColor:(filled ? UIColor.whiteColor : (AppPrimaryTextClr ?: UIColor.labelColor)) forState:UIControlStateNormal];
    button.backgroundColor = filled ? [self pp_brandColor] : [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat alpha = tc.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.08 : 0.54;
        return [[UIColor whiteColor] colorWithAlphaComponent:alpha];
    }];
    [button pp_setShadowColor:UIColor.blackColor];
    button.layer.shadowOpacity = filled ? 0.12 : 0.0;
    button.layer.shadowRadius = filled ? 16.0 : 0.0;
    button.layer.shadowOffset = CGSizeMake(0.0, filled ? 8.0 : 0.0);
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    if (filled) {
        [PPAuthScaffoldView applyPrimaryButtonStyleToButton:button enabled:YES loading:NO];
    } else {
        [PPAuthScaffoldView applySecondaryButtonStyleToButton:button];
    }
    button.titleLabel.font = filled
        ? ([GM boldFontWithSize:17.0] ?: [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold])
        : ([GM MidFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium]);
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = button.configuration;
        NSString *buttonTitle = title ?: @"";
        UIColor *titleColor = filled ? UIColor.whiteColor : (AppPrimaryTextClr ?: UIColor.labelColor);
        UIFont *resolvedFont = button.titleLabel.font;
        if (buttonTitle.length > 0) {
            config.attributedTitle = [[NSAttributedString alloc] initWithString:buttonTitle
                                                                     attributes:@{
                NSFontAttributeName: resolvedFont,
                NSForegroundColorAttributeName: titleColor
            }];
        }
        config.image = hasImage ? image : nil;
        config.imagePadding = hasImage ? 6.0 : 0.0;
        config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> * _Nonnull(NSDictionary<NSAttributedStringKey,id> * _Nonnull incoming) {
            NSMutableDictionary<NSAttributedStringKey,id> *attributes = [incoming mutableCopy];
            attributes[NSFontAttributeName] = resolvedFont;
            attributes[NSForegroundColorAttributeName] = titleColor;
            return attributes;
        };
        button.configuration = config;
    }
    [PPAuthScaffoldView addPressMotionToControl:button];
    return button;
}

- (void)pp_buildTableView
{
    UITableView *tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    tableView.translatesAutoresizingMaskIntoConstraints = NO;
    tableView.delegate = self;
    tableView.dataSource = self;
    tableView.backgroundColor = UIColor.clearColor;
    tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    tableView.showsVerticalScrollIndicator = NO;
    tableView.showsHorizontalScrollIndicator = NO;
    tableView.delaysContentTouches = NO;
    tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    tableView.rowHeight = UITableViewAutomaticDimension;
    tableView.estimatedRowHeight = 72.0;
    tableView.contentInset = UIEdgeInsetsMake(0.0, 0.0, self.baseBottomContentInset, 0.0);
    tableView.scrollIndicatorInsets = tableView.contentInset;
    tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    tableView.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    if (@available(iOS 15.0, *)) {
        tableView.sectionHeaderTopPadding = 0.0;
    }

    [tableView registerClass:PPProfileTextFieldCell.class forCellReuseIdentifier:@"PPProfileTextFieldCell"];
    [tableView registerClass:PPProfilePhoneCell.class forCellReuseIdentifier:@"PPProfilePhoneCell"];
    [tableView registerClass:PPProfileTextViewCell.class forCellReuseIdentifier:@"PPProfileTextViewCell"];
    [tableView registerClass:PPProfileSelectorCell.class forCellReuseIdentifier:@"PPProfileSelectorCell"];

    [self.view addSubview:tableView];
    self.saveBTN.hidden = YES;
    UIView *footer = [[UIView alloc] init];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    footer.backgroundColor = UIColor.ppSurfaceElevated;
    [self.view addSubview:footer];
    self.profileSaveFooter = footer;
    UIButton *saveAction = [self pp_actionButtonWithTitle:kLang(@"Save") systemImageName:nil filled:YES action:@selector(saveTapped)];
    saveAction.accessibilityIdentifier = @"pp.auth.profileSave";
    [footer addSubview:saveAction];
    self.saveBTN = saveAction;
    NSLayoutYAxisAnchor *footerBottom = self.view.safeAreaLayoutGuide.bottomAnchor;
    if (@available(iOS 15.0, *)) {
        footerBottom = self.view.keyboardLayoutGuide.topAnchor;
    }
    [NSLayoutConstraint activateConstraints:@[
        [footer.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [footer.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [footer.bottomAnchor constraintEqualToAnchor:footerBottom],
        [saveAction.topAnchor constraintEqualToAnchor:footer.topAnchor constant:8.0],
        [saveAction.bottomAnchor constraintEqualToAnchor:footer.bottomAnchor constant:-8.0],
        [saveAction.centerXAnchor constraintEqualToAnchor:footer.centerXAnchor],
        [saveAction.leadingAnchor constraintGreaterThanOrEqualToAnchor:footer.leadingAnchor constant:18.0],
        [saveAction.trailingAnchor constraintLessThanOrEqualToAnchor:footer.trailingAnchor constant:-18.0],
        [saveAction.widthAnchor constraintLessThanOrEqualToConstant:564.0],
        [saveAction.heightAnchor constraintGreaterThanOrEqualToConstant:50.0]
    ]];
    NSLayoutConstraint *preferredSaveWidth = [saveAction.widthAnchor constraintEqualToAnchor:footer.widthAnchor constant:-36.0];
    preferredSaveWidth.priority = UILayoutPriorityDefaultHigh;
    preferredSaveWidth.active = YES;
    [self pp_setSaving:self.isSavingProfile];
    NSLayoutConstraint *tableLeading = [tableView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor];
    NSLayoutConstraint *tableTrailing = [tableView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor];
    tableLeading.priority = UILayoutPriorityDefaultHigh;
    tableTrailing.priority = UILayoutPriorityDefaultHigh;

    [NSLayoutConstraint activateConstraints:@[
        [tableView.topAnchor constraintEqualToAnchor:self.authStepIndicatorView.bottomAnchor constant:10.0],
        tableLeading,
        tableTrailing,
        [tableView.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [tableView.widthAnchor constraintLessThanOrEqualToConstant:600.0],
        [tableView.bottomAnchor constraintEqualToAnchor:footer.topAnchor]
    ]];
    self.tableView = tableView;
}

- (void)pp_setupHeaderUI
{
    UIView *root = [[UIView alloc] init];
    root.backgroundColor = UIColor.clearColor;
    self.headerRoot = root;
    root.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();

    UIView *cardView = [[UIView alloc] init];
    cardView.translatesAutoresizingMaskIntoConstraints = NO;
    [PPAuthScaffoldView applyPremiumCardStyleToView:cardView];
    cardView.backgroundColor = UIColor.clearColor;
    cardView.layer.borderWidth = 0.0;
    cardView.layer.cornerRadius = 18.0;
    cardView.layer.shadowOpacity = 0.0;
    cardView.layer.shadowRadius = 28.0;
    cardView.layer.shadowOffset = CGSizeMake(0.0, 18.0);
    [root addSubview:cardView];
    self.headerCardView = cardView;

    UIView *tintView = [[UIView alloc] init];
    tintView.translatesAutoresizingMaskIntoConstraints = NO;
    tintView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithWhite:1.0 alpha:0.035];
        }
        return [[UIColor whiteColor] colorWithAlphaComponent:PPIOS26() ? 0.24 : 0.36];
    }];
    tintView.layer.cornerRadius = 30.0;
    tintView.layer.masksToBounds = YES;
    [cardView addSubview:tintView];
    tintView.hidden = YES;

    UIView *accentBar = [[UIView alloc] init];
    accentBar.translatesAutoresizingMaskIntoConstraints = NO;
    accentBar.backgroundColor = [self pp_brandColor];
    accentBar.layer.cornerRadius = 2.5;
    [cardView addSubview:accentBar];
    accentBar.hidden = YES;

    UILabel *eyebrowLabel = [[UILabel alloc] init];
    eyebrowLabel.translatesAutoresizingMaskIntoConstraints = NO;
    eyebrowLabel.font = [GM boldFontWithSize:11.0] ?: [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
    eyebrowLabel.textColor = [[self pp_brandColor] colorWithAlphaComponent:0.92];
    eyebrowLabel.textAlignment = NSTextAlignmentCenter;
    eyebrowLabel.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat alpha = tc.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.12 : 0.74;
        return [[UIColor whiteColor] colorWithAlphaComponent:alpha];
    }];
    eyebrowLabel.layer.cornerRadius = 14.0;
    eyebrowLabel.layer.masksToBounds = YES;
    [cardView addSubview:eyebrowLabel];
    self.headerEyebrowLabel = eyebrowLabel;
    eyebrowLabel.hidden = YES;

    const CGFloat avatarDiameter = 72.0;
    const CGFloat haloDiameter = avatarDiameter + 2.0 * PPSpaceSM;
    UIView *avatarHalo = [[UIView alloc] init];
    avatarHalo.translatesAutoresizingMaskIntoConstraints = NO;
    avatarHalo.backgroundColor = [[self pp_brandColor] colorWithAlphaComponent:0.10];
    avatarHalo.layer.cornerRadius = haloDiameter * 0.5;
    [avatarHalo pp_setShadowColor:[[self pp_brandColor] colorWithAlphaComponent:0.26]];
    avatarHalo.layer.shadowOpacity = 0.0;
    avatarHalo.layer.shadowRadius = 28.0;
    avatarHalo.layer.shadowOffset = CGSizeMake(0.0, 14.0);

    self.avatarPlaceholderImage = [PPModernAvatarRenderer avatarImageForName:self.draftUserName ?: self.editingUser.UserName size:96.0];
    UIImageView *avatarView = [[UIImageView alloc] initWithImage:self.avatarPlaceholderImage];
    avatarView.translatesAutoresizingMaskIntoConstraints = NO;
    avatarView.userInteractionEnabled = YES;
    avatarView.contentMode = UIViewContentModeScaleAspectFill;
    avatarView.clipsToBounds = YES;
    avatarView.layer.cornerRadius = avatarDiameter * 0.5;
    avatarView.layer.borderWidth = 3.0;
    [avatarView pp_setBorderColor:[[UIColor whiteColor] colorWithAlphaComponent:0.62]];
    [avatarHalo addSubview:avatarView];
    self.avatarIMV = avatarView;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(didTapAddPhoto)];
    [avatarView addGestureRecognizer:tap];

    UIButton *editBadge = [UIButton buttonWithType:UIButtonTypeSystem];
    editBadge.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *cameraConfig = [UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold];
    [editBadge setImage:[[UIImage systemImageNamed:@"camera.fill" withConfiguration:cameraConfig] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    editBadge.tintColor = UIColor.whiteColor;
    editBadge.backgroundColor = [self pp_brandColor];
    editBadge.layer.cornerRadius = PPTouchTargetMin * 0.5;
    editBadge.layer.borderWidth = 2.5;
    editBadge.accessibilityLabel = kLang(@"Add_Photo");
    [editBadge addTarget:self action:@selector(didTapAddPhoto) forControlEvents:UIControlEventTouchUpInside];
    self.addPhotoBtn = editBadge;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [PPAuthScaffoldView titleFontWithSize:20.0 textStyle:UIFontTextStyleTitle2];
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    titleLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    titleLabel.numberOfLines = 0;
    self.headerTitleLabel = titleLabel;

    UILabel *handleLabel = [[UILabel alloc] init];
    handleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    UIFont *handleFont = [GM MidFontWithSize:14.0] ?: [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    handleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:handleFont];
    handleLabel.adjustsFontForContentSizeCategory = YES;
    handleLabel.textColor = UIColor.secondaryLabelColor;
    handleLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    handleLabel.numberOfLines = 0;
    self.headerHandleLabel = handleLabel;

    UIStackView *identityLabels = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, handleLabel]];
    identityLabels.axis = UILayoutConstraintAxisVertical;
    identityLabels.spacing = PPSpaceXXS;

    UIStackView *identityRow = [[UIStackView alloc] initWithArrangedSubviews:@[avatarHalo, identityLabels]];
    identityRow.translatesAutoresizingMaskIntoConstraints = NO;
    identityRow.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    identityRow.axis = UILayoutConstraintAxisHorizontal;
    identityRow.alignment = UIStackViewAlignmentCenter;
    identityRow.spacing = PPSpaceLG;
    [cardView addSubview:identityRow];
    // Keep the full camera target tappable where it extends past the halo.
    [cardView addSubview:editBadge];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.font = [GM MidFontWithSize:13.5] ?: [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    subtitleLabel.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.92];
    subtitleLabel.textAlignment = NSTextAlignmentCenter;
    subtitleLabel.numberOfLines = 3;
    [cardView addSubview:subtitleLabel];
    self.headerSubtitleLabel = subtitleLabel;
    subtitleLabel.hidden = YES;

    UIView *progressPill = [[UIView alloc] init];
    progressPill.translatesAutoresizingMaskIntoConstraints = NO;
    progressPill.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat alpha = tc.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.12 : 0.78;
        return [[UIColor whiteColor] colorWithAlphaComponent:alpha];
    }];
    progressPill.layer.cornerRadius = 17.0;
    progressPill.layer.borderWidth = 0.0;
    [progressPill pp_setBorderColor:[[self pp_brandColor] colorWithAlphaComponent:0.10]];
    progressPill.layer.masksToBounds = YES;
    progressPill.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [cardView addSubview:progressPill];
    self.progressPillView = progressPill;

    UIImageView *progressIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"list.bullet.rectangle"]];
    progressIcon.translatesAutoresizingMaskIntoConstraints = NO;
    progressIcon.tintColor = [self pp_brandColor];
    progressIcon.contentMode = UIViewContentModeScaleAspectFit;
    [progressPill addSubview:progressIcon];

    UILabel *progressLabel = [[UILabel alloc] init];
    progressLabel.translatesAutoresizingMaskIntoConstraints = NO;
    progressLabel.font = [GM boldFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
    progressLabel.textColor = [[self pp_brandColor] colorWithAlphaComponent:0.92];
    progressLabel.textAlignment = NSTextAlignmentCenter;
    progressLabel.numberOfLines = 1;
    [progressPill addSubview:progressLabel];
    self.progressPillLabel = progressLabel;
    UIProgressView *identityProgress = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    identityProgress.translatesAutoresizingMaskIntoConstraints = NO;
    identityProgress.progressTintColor = [self pp_brandColor];
    identityProgress.trackTintColor = [[self pp_brandColor] colorWithAlphaComponent:0.15];
    identityProgress.isAccessibilityElement = NO;
    identityProgress.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    [cardView addSubview:identityProgress];
    self.identityProgressView = identityProgress;

    [NSLayoutConstraint activateConstraints:@[
        [cardView.topAnchor constraintEqualToAnchor:root.topAnchor constant:12.0],
        [cardView.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:18.0],
        [cardView.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-18.0],
        [cardView.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-18.0],

        [tintView.topAnchor constraintEqualToAnchor:cardView.topAnchor],
        [tintView.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor],
        [tintView.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor],
        [tintView.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor],

        [accentBar.topAnchor constraintEqualToAnchor:cardView.topAnchor],
        [accentBar.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor],
        [accentBar.widthAnchor constraintEqualToConstant:0.0],
        [accentBar.heightAnchor constraintEqualToConstant:0.0],
        [eyebrowLabel.topAnchor constraintEqualToAnchor:cardView.topAnchor],
        [eyebrowLabel.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor],
        [eyebrowLabel.widthAnchor constraintEqualToConstant:0.0],
        [eyebrowLabel.heightAnchor constraintEqualToConstant:0.0],

        [identityRow.topAnchor constraintEqualToAnchor:cardView.topAnchor constant:PPSpaceSM],
        [identityRow.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:PPSpaceBase],
        [identityRow.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:-PPSpaceBase],
        [avatarHalo.widthAnchor constraintEqualToConstant:haloDiameter],
        [avatarHalo.heightAnchor constraintEqualToConstant:haloDiameter],
        [avatarView.centerXAnchor constraintEqualToAnchor:avatarHalo.centerXAnchor],
        [avatarView.centerYAnchor constraintEqualToAnchor:avatarHalo.centerYAnchor],
        [avatarView.widthAnchor constraintEqualToConstant:avatarDiameter],
        [avatarView.heightAnchor constraintEqualToConstant:avatarDiameter],
        [editBadge.widthAnchor constraintEqualToConstant:PPTouchTargetMin],
        [editBadge.heightAnchor constraintEqualToConstant:PPTouchTargetMin],
        [editBadge.trailingAnchor constraintEqualToAnchor:avatarHalo.trailingAnchor constant:PPSpaceSM],
        [editBadge.bottomAnchor constraintEqualToAnchor:avatarHalo.bottomAnchor constant:PPSpaceXS],

        [subtitleLabel.topAnchor constraintEqualToAnchor:handleLabel.bottomAnchor],
        [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [subtitleLabel.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [subtitleLabel.heightAnchor constraintEqualToConstant:0.0],

        [progressPill.topAnchor constraintEqualToAnchor:identityRow.bottomAnchor constant:PPSpaceMD],
        [progressPill.centerXAnchor constraintEqualToAnchor:cardView.centerXAnchor],
        [progressPill.leadingAnchor constraintGreaterThanOrEqualToAnchor:identityRow.leadingAnchor],
        [progressPill.trailingAnchor constraintLessThanOrEqualToAnchor:identityRow.trailingAnchor],
        [progressPill.heightAnchor constraintGreaterThanOrEqualToConstant:30.0],
        [identityProgress.topAnchor constraintEqualToAnchor:progressPill.bottomAnchor constant:12.0],
        [identityProgress.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:16.0],
        [identityProgress.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:-16.0],
        [identityProgress.heightAnchor constraintEqualToConstant:4.0],
        [identityProgress.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor constant:-16.0],

        [progressIcon.leadingAnchor constraintEqualToAnchor:progressPill.leadingAnchor constant:12.0],
        [progressIcon.centerYAnchor constraintEqualToAnchor:progressPill.centerYAnchor],
        [progressIcon.widthAnchor constraintEqualToConstant:14.0],
        [progressIcon.heightAnchor constraintEqualToConstant:14.0],

        [progressLabel.leadingAnchor constraintEqualToAnchor:progressIcon.trailingAnchor constant:8.0],
        [progressLabel.trailingAnchor constraintEqualToAnchor:progressPill.trailingAnchor constant:-14.0],
        [progressLabel.topAnchor constraintEqualToAnchor:progressPill.topAnchor constant:8.0],
        [progressLabel.bottomAnchor constraintEqualToAnchor:progressPill.bottomAnchor constant:-8.0]
    ]];

    [self pp_refreshAvatarImageView];
    [self pp_updateHeaderLayoutForWidth:CGRectGetWidth(self.view.bounds)];
}

- (void)pp_updateHeaderLayoutForWidth:(CGFloat)width
{
    if (width <= 0.0 || !self.headerRoot) {
        return;
    }

    CGSize targetSize = CGSizeMake(width, UILayoutFittingCompressedSize.height);
    CGSize headerSize = [self.headerRoot systemLayoutSizeFittingSize:targetSize
                                      withHorizontalFittingPriority:UILayoutPriorityRequired
                                            verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat resolvedHeight = MAX(1.0, ceil(headerSize.height));

    if (fabs(self.headerRoot.frame.size.width - width) > 1.0 ||
        fabs(self.headerRoot.frame.size.height - resolvedHeight) > 1.0) {
        self.headerRoot.frame = CGRectMake(0.0, 0.0, width, resolvedHeight);
        self.tableView.tableHeaderView = self.headerRoot;
    }
}

#pragma mark - Draft State

- (void)pp_prepareDraftState
{
    if (!self.editingUser) {
        self.editingUser = PPCurrentUser;
    }

    self.contriesArray = [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]];
    NSString *storedMobile = [self pp_trimmedString:self.editingUser.MobileNo];
    NSString *authMobile = [self pp_trimmedString:[FIRAuth auth].currentUser.phoneNumber];
    NSString *effectiveMobile = storedMobile.length > 0 ? storedMobile : authMobile;

    self.selectedCountry = [self pp_resolveAutomaticCountryFromMobile:effectiveMobile];
    self.selectedPhoneCountry = [self pp_countryFromStoredMobileNumber:effectiveMobile] ?: self.selectedCountry;

    self.draftUserName = [self pp_trimmedString:self.editingUser.UserName];
    self.draftFirstName = [self pp_trimmedString:self.editingUser.FirstName];
    self.draftLastName = [self pp_trimmedString:self.editingUser.LastName];
    // Firebase Auth owns email identity; a stale Firestore mirror is not a verified address.
    self.draftUserEmail = [self pp_trimmedString:[FIRAuth auth].currentUser.email];
    self.draftUserAbout = [self pp_trimmedString:self.editingUser.UserAbout];
    NSString *phoneDialCode = [self pp_normalizedDialCode:self.selectedPhoneCountry.phoneCode];
    if (effectiveMobile.length > 0 && phoneDialCode.length > 0) {
        self.draftMobileLocal = [self pp_localPhonePartFromE164:effectiveMobile dialCode:phoneDialCode];
    } else {
        self.draftMobileLocal = effectiveMobile ?: @"";
    }
}

- (void)pp_updateHeaderContent
{
    NSString *firstName = [self pp_trimmedString:self.draftFirstName];
    NSString *lastName = [self pp_trimmedString:self.draftLastName];
    NSArray<NSString *> *nameParts = [@[firstName ?: @"", lastName ?: @""]
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    NSString *fullName = [nameParts componentsJoinedByString:@" "];
    NSString *handle = [self pp_trimmedString:self.draftUserName];

    self.headerEyebrowLabel.text = kLang(@"account");
    self.headerTitleLabel.text = fullName.length > 0 ? fullName : kLang(@"Complete_Profile");
    self.headerHandleLabel.text = handle.length > 0
        ? ([handle hasPrefix:@"@"] ? handle : [@"@" stringByAppendingString:handle])
        : kLang(@"profile_identity_hint");
    self.headerSubtitleLabel.text = kLang(@"auth_complete_profile_subtitle");
    self.headerTitleLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    self.headerTitleLabel.adjustsFontForContentSizeCategory = YES;
    self.headerHandleLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    self.headerSubtitleLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    [self pp_refreshAvatarImageView];
    // Refit the table header on the next layout pass if the name or handle wraps.
    [self.view setNeedsLayout];
}

- (void)pp_refreshAvatarImageView
{
    if (self.pendingAvatarImage) {
        self.avatarIMV.image = self.pendingAvatarImage;
        return;
    }

    NSString *avatarURL = [self pp_trimmedString:self.editingUser.UserImageUrl.absoluteString];
    if (avatarURL.length > 0) {
        [GM setImageFromUrlString:avatarURL
                        imageView:self.avatarIMV
                          phImage:@"person.crop.circle.fill"];
        return;
    }

    self.avatarPlaceholderImage = [PPModernAvatarRenderer avatarImageForName:(self.draftUserName ?: self.editingUser.UserName)
                                                                        size:90.0];
    self.avatarIMV.image = self.avatarPlaceholderImage;
}

- (void)pp_applyVerifiedPhonePresentationToCell:(PPProfilePhoneCell *)cell
{
    if (!cell) return;
    NSString *authenticated = [self pp_trimmedString:[FIRAuth auth].currentUser.phoneNumber];
    NSString *draft = [self pp_trimmedString:self.draftMobileLocal];
    NSString *dial = [self pp_normalizedDialCode:self.selectedCountry.phoneCode];
    NSString *candidate = [draft hasPrefix:@"+"]
        ? [self pp_normalizedE164FromInput:draft dialCode:dial]
        : (dial.length && draft.length ? [dial stringByAppendingString:[self pp_digitsOnlyString:draft]] : @"");
    BOOL verified = authenticated.length > 0 && [authenticated isEqualToString:candidate];
    NSString *title = kLang(@"MobileNo_Palce");
    cell.titleLabel.text = verified ? [NSString stringWithFormat:@"%@ · %@", title, kLang(@"verified")] : title;
    cell.textField.accessibilityLabel = cell.titleLabel.text;
}

- (void)pp_updateProfileProgressUI
{
    NSInteger completed = 0;
    NSInteger total = 6;

    if ([self pp_trimmedString:self.draftUserName].length >= 3) completed += 1;
    if ([self pp_trimmedString:self.draftFirstName].length > 0) completed += 1;
    if ([self pp_trimmedString:self.draftLastName].length > 0) completed += 1;
    FIRUser *authUser = [FIRAuth auth].currentUser;
    NSString *draftEmail = [self pp_trimmedString:self.draftUserEmail].lowercaseString;
    if (authUser.emailVerified && draftEmail.length > 0 &&
        [draftEmail isEqualToString:authUser.email.lowercaseString]) completed += 1;
    if ([self pp_trimmedString:self.draftMobileLocal].length > 0) completed += 1;
    if (self.selectedCountry.ID > 0) completed += 1;

    self.progressPillLabel.text = [NSString stringWithFormat:kLang(@"auth_profile_progress_format"), (long)completed, (long)total];
    [self.identityProgressView setProgress:(float)completed / (float)total animated:!UIAccessibilityIsReduceMotionEnabled() && self.view.window != nil];
    [self.headerRoot setNeedsLayout];
    NSIndexPath *phonePath = [NSIndexPath indexPathForRow:PPCompleteProfileContactRowMobile inSection:PPCompleteProfileSectionContact];
    UITableViewCell *phoneCell = [self.tableView cellForRowAtIndexPath:phonePath];
    if ([phoneCell isKindOfClass:PPProfilePhoneCell.class]) {
        [self pp_applyVerifiedPhonePresentationToCell:(PPProfilePhoneCell *)phoneCell];
    }
}

#pragma mark - UITableView

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return PPCompleteProfileSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    switch (section) {
        case PPCompleteProfileSectionIdentity:
            return PPCompleteProfileIdentityRowCount;
        case PPCompleteProfileSectionContact:
            return PPCompleteProfileContactRowCount;
        case PPCompleteProfileSectionBio:
            return PPCompleteProfileBioRowCount;
        default:
            return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == PPCompleteProfileSectionIdentity) {
        PPProfileTextFieldCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileTextFieldCell" forIndexPath:indexPath];
        switch (indexPath.row) {
            case PPCompleteProfileIdentityRowUserName:
                [cell configureWithTitle:kLang(@"UserName_Palce")
                                    text:self.draftUserName
                             placeholder:kLang(@"UserName_Palce")
                            keyboardType:UIKeyboardTypeDefault
                         textContentType:UITextContentTypeNickname
                           returnKeyType:UIReturnKeyNext
                  autocapitalizationType:UITextAutocapitalizationTypeWords
                               fieldKind:PPProfileFieldKindUserName
                                  target:self
                                  action:@selector(pp_textFieldEditingChanged:)
                                delegate:self];
                break;
            case PPCompleteProfileIdentityRowFirstName:
                [cell configureWithTitle:kLang(@"firstName_Palce")
                                    text:self.draftFirstName
                             placeholder:kLang(@"Enter_First_Name")
                            keyboardType:UIKeyboardTypeDefault
                         textContentType:UITextContentTypeGivenName
                           returnKeyType:UIReturnKeyNext
                  autocapitalizationType:UITextAutocapitalizationTypeWords
                               fieldKind:PPProfileFieldKindFirstName
                                  target:self
                                  action:@selector(pp_textFieldEditingChanged:)
                                delegate:self];
                break;
            default:
                [cell configureWithTitle:kLang(@"LastName_Palce")
                                    text:self.draftLastName
                             placeholder:kLang(@"Enter_Last_Name")
                            keyboardType:UIKeyboardTypeDefault
                         textContentType:UITextContentTypeFamilyName
                           returnKeyType:UIReturnKeyNext
                  autocapitalizationType:UITextAutocapitalizationTypeWords
                               fieldKind:PPProfileFieldKindLastName
                                  target:self
                                  action:@selector(pp_textFieldEditingChanged:)
                                delegate:self];
                break;
        }
        return cell;
    }

    if (indexPath.section == PPCompleteProfileSectionContact) {
        if (indexPath.row == PPCompleteProfileContactRowCountry) {
            PPProfileSelectorCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileSelectorCell" forIndexPath:indexPath];
            NSString *countryName = [self pp_trimmedString:self.selectedCountry.country];
            [cell configureWithTitle:kLang(@"code_Palce")
                               value:(countryName.length > 0 ? countryName : kLang(@"TapToSelect"))
                                flag:self.selectedCountry.flag ?: @""];
            return cell;
        }

        if (indexPath.row == PPCompleteProfileContactRowMobile) {
            PPProfilePhoneCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfilePhoneCell" forIndexPath:indexPath];
            [cell configureWithTitle:kLang(@"MobileNo_Palce")
                              prefix:[self pp_trimmedString:(self.selectedPhoneCountry ?: self.selectedCountry).phoneCode]
                                text:self.draftMobileLocal
                         placeholder:kLang(@"MobileNo_Palce")
                           fieldKind:PPProfileFieldKindMobile
                              target:self
                              action:@selector(pp_textFieldEditingChanged:)
                            delegate:self];
            [self pp_applyVerifiedPhonePresentationToCell:cell];
            return cell;
        }

        PPProfileTextFieldCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileTextFieldCell" forIndexPath:indexPath];
        [cell configureWithTitle:kLang(@"UserEmail_Palce")
                            text:self.draftUserEmail
                     placeholder:kLang(@"UserEmail_Palce")
                    keyboardType:UIKeyboardTypeEmailAddress
                 textContentType:UITextContentTypeEmailAddress
                   returnKeyType:UIReturnKeyNext
          autocapitalizationType:UITextAutocapitalizationTypeNone
                       fieldKind:PPProfileFieldKindEmail
                          target:self
                          action:@selector(pp_textFieldEditingChanged:)
                        delegate:self];
        cell.textField.autocorrectionType = UITextAutocorrectionTypeNo;
        return cell;
    }

    PPProfileTextViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileTextViewCell" forIndexPath:indexPath];
    [cell configureWithTitle:kLang(@"UserAbout_Palce")
                        text:self.draftUserAbout
                 placeholder:kLang(@"UserAbout_Palce")
                   fieldKind:PPProfileFieldKindAbout
                    delegate:self];
    return cell;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath
{
    cell.backgroundColor = UIColor.clearColor;
    cell.clipsToBounds = NO;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.contentView.backgroundColor = UIColor.clearColor;
    BOOL first = indexPath.row == 0;
    BOOL last = indexPath.row == [self tableView:tableView numberOfRowsInSection:indexPath.section] - 1;
    CACornerMask corners = 0;
    if (first) corners |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    if (last) corners |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    cell.contentView.layer.cornerRadius = 0.0;
    cell.contentView.layer.maskedCorners = corners;
    cell.contentView.layer.masksToBounds = YES;
    cell.contentView.layer.borderWidth = 0.0;
    UIView *separator = [cell.contentView viewWithTag:81731];
    if (!separator) {
        separator = [UIView new];
        separator.tag = 81731;
        separator.translatesAutoresizingMaskIntoConstraints = NO;
        separator.userInteractionEnabled = NO;
        [cell.contentView addSubview:separator];
        [NSLayoutConstraint activateConstraints:@[
            [separator.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:18.0],
            [separator.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-18.0],
            [separator.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
            [separator.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale]
        ]];
    }
    separator.backgroundColor = UIColor.ppSurfaceBorder;
    separator.hidden = NO;
    if ([cell isKindOfClass:PPProfileTextFieldCell.class]) {
        PPProfileTextFieldCell *field = (PPProfileTextFieldCell *)cell;
        field.titleLabel.textColor = UIColor.ppTextSecondary;
        field.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[GM MidFontWithSize:13.0]];
        field.textField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM boldFontWithSize:17.0]];
        field.titleLabel.adjustsFontForContentSizeCategory = YES;
        field.textField.adjustsFontForContentSizeCategory = YES;
    }
    if ([cell isKindOfClass:PPProfilePhoneCell.class]) {
        PPProfilePhoneCell *phone = (PPProfilePhoneCell *)cell;
        phone.prefixLabel.textColor = UIColor.ppTextPrimary;
        phone.prefixLabel.backgroundColor = UIColor.ppSecondarySurface;
    }
    [cell pp_setShadowColor:UIColor.blackColor];
    cell.layer.shadowOpacity = 0.0;
    cell.layer.shadowRadius = 12.0;
    cell.layer.shadowOffset = CGSizeMake(0.0, 6.0);
    cell.layer.masksToBounds = NO;
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath
{
    return !self.isSavingProfile;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == PPCompleteProfileSectionContact &&
        indexPath.row == PPCompleteProfileContactRowCountry) {
        [self pp_presentCountryPicker];
        return;
    }

    [self pp_applyEditingRelayoutForFieldKind:[self pp_fieldKindForIndexPath:indexPath] animated:YES];
    [self pp_focusFieldAtIndexPath:indexPath];
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section
{
    return UITableViewAutomaticDimension;
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForHeaderInSection:(NSInteger)section
{
    return 66.0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section
{
    return 8.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section
{
    return [UIView new];
}

- (NSArray<NSString *> *)pp_sectionHeaderContentForSection:(NSInteger)section
{
    switch (section) {
        case PPCompleteProfileSectionIdentity:
            return @[kLang(@"profile_details"), kLang(@"profile_details_hint")];
        case PPCompleteProfileSectionContact:
            return @[kLang(@"contact_and_bio"), kLang(@"contact_and_bio_hint")];
        case PPCompleteProfileSectionBio:
            return @[kLang(@"UserAbout_Palce"), kLang(@"auth_profile_bio_optional_hint")];
        default:
            return @[@"", @""];
    }
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section
{
    NSArray<NSString *> *content = [self pp_sectionHeaderContentForSection:section];
    return [self pp_sectionHeaderViewWithTitle:content.firstObject subtitle:content.lastObject];
}

- (UIView *)pp_sectionHeaderViewWithTitle:(NSString *)title subtitle:(NSString *)subtitle
{
    UIView *container = [[UIView alloc] init];
    container.backgroundColor = [self pp_canvasColor];

    UIView *accentBar = [[UIView alloc] init];
    accentBar.translatesAutoresizingMaskIntoConstraints = NO;
    accentBar.backgroundColor = [self pp_brandColor];
    accentBar.layer.cornerRadius = 2.0;
    accentBar.hidden = YES;
    [container addSubview:accentBar];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [PPAuthScaffoldView titleFontWithSize:17.0 textStyle:UIFontTextStyleHeadline];
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.numberOfLines = 0;
    titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    titleLabel.text = title ?: @"";
    titleLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    [container addSubview:titleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.font = [GM MidFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    subtitleLabel.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.9];
    subtitleLabel.text = subtitle ?: @"";
    subtitleLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    subtitleLabel.numberOfLines = 2;
    [container addSubview:subtitleLabel];

    [NSLayoutConstraint activateConstraints:@[
        [accentBar.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:20.0],
        [accentBar.topAnchor constraintEqualToAnchor:container.topAnchor constant:6.0],
        [accentBar.widthAnchor constraintEqualToConstant:28.0],
        [accentBar.heightAnchor constraintEqualToConstant:4.0],
        [container.heightAnchor constraintGreaterThanOrEqualToConstant:66.0],

        [titleLabel.topAnchor constraintEqualToAnchor:container.topAnchor constant:12.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:accentBar.leadingAnchor],
        [titleLabel.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-20.0],

        [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:4.0],
        [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [subtitleLabel.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],
        [subtitleLabel.bottomAnchor constraintLessThanOrEqualToAnchor:container.bottomAnchor constant:-8.0]
    ]];

    return container;
}

#pragma mark - Editing

- (void)pp_textFieldEditingChanged:(UITextField *)textField
{
    NSString *value = textField.text ?: @"";
    switch ((PPProfileFieldKind)textField.tag) {
        case PPProfileFieldKindUserName:
            self.draftUserName = value;
            break;
        case PPProfileFieldKindFirstName:
            self.draftFirstName = value;
            break;
        case PPProfileFieldKindLastName:
            self.draftLastName = value;
            break;
        case PPProfileFieldKindMobile:
            self.draftMobileLocal = value;
            break;
        case PPProfileFieldKindEmail:
            self.draftUserEmail = value;
            break;
        default:
            break;
    }

    [self pp_updateHeaderContent];
    [self pp_updateProfileProgressUI];
}

- (void)textFieldDidBeginEditing:(UITextField *)textField
{
    [self pp_applyEditingRelayoutForFieldKind:(PPProfileFieldKind)textField.tag animated:YES];
}

- (void)textFieldDidEndEditing:(UITextField *)textField
{
    [self pp_applyEditingRelayoutForFieldKind:(PPProfileFieldKind)textField.tag animated:NO];
}

- (void)textViewDidChange:(UITextView *)textView
{
    if ((PPProfileFieldKind)textView.tag == PPProfileFieldKindAbout) {
        self.draftUserAbout = textView.text ?: @"";
    }

    UIView *view = textView;
    while (view && ![view isKindOfClass:PPProfileTextViewCell.class]) {
        view = view.superview;
    }
    if ([view isKindOfClass:PPProfileTextViewCell.class]) {
        PPProfileTextViewCell *cell = (PPProfileTextViewCell *)view;
        [cell updatePlaceholderVisibility];
        [cell updatePreferredHeight];
    }

    [self.tableView beginUpdates];
    [self.tableView endUpdates];
}

- (void)textViewDidBeginEditing:(UITextView *)textView
{
    [self pp_applyEditingRelayoutForFieldKind:(PPProfileFieldKind)textView.tag animated:YES];
}

- (void)textViewDidEndEditing:(UITextView *)textView
{
    [self pp_applyEditingRelayoutForFieldKind:(PPProfileFieldKind)textView.tag animated:NO];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    switch ((PPProfileFieldKind)textField.tag) {
        case PPProfileFieldKindUserName:
            [self pp_focusFieldKind:PPProfileFieldKindFirstName];
            return NO;
        case PPProfileFieldKindFirstName:
            [self pp_focusFieldKind:PPProfileFieldKindLastName];
            return NO;
        case PPProfileFieldKindLastName:
            [self pp_focusFieldKind:PPProfileFieldKindMobile];
            return NO;
        case PPProfileFieldKindEmail:
            [self pp_focusFieldKind:PPProfileFieldKindAbout];
            return NO;
        default:
            [textField resignFirstResponder];
            return YES;
    }
}

- (NSIndexPath *)pp_indexPathForFieldKind:(PPProfileFieldKind)fieldKind
{
    switch (fieldKind) {
        case PPProfileFieldKindUserName:
            return [NSIndexPath indexPathForRow:PPCompleteProfileIdentityRowUserName inSection:PPCompleteProfileSectionIdentity];
        case PPProfileFieldKindFirstName:
            return [NSIndexPath indexPathForRow:PPCompleteProfileIdentityRowFirstName inSection:PPCompleteProfileSectionIdentity];
        case PPProfileFieldKindLastName:
            return [NSIndexPath indexPathForRow:PPCompleteProfileIdentityRowLastName inSection:PPCompleteProfileSectionIdentity];
        case PPProfileFieldKindMobile:
            return [NSIndexPath indexPathForRow:PPCompleteProfileContactRowMobile inSection:PPCompleteProfileSectionContact];
        case PPProfileFieldKindEmail:
            return [NSIndexPath indexPathForRow:PPCompleteProfileContactRowEmail inSection:PPCompleteProfileSectionContact];
        case PPProfileFieldKindAbout:
            return [NSIndexPath indexPathForRow:PPCompleteProfileBioRowAbout inSection:PPCompleteProfileSectionBio];
        default:
            return nil;
    }
}

- (PPProfileFieldKind)pp_fieldKindForIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == PPCompleteProfileSectionIdentity) {
        switch (indexPath.row) {
            case PPCompleteProfileIdentityRowUserName:
                return PPProfileFieldKindUserName;
            case PPCompleteProfileIdentityRowFirstName:
                return PPProfileFieldKindFirstName;
            case PPCompleteProfileIdentityRowLastName:
                return PPProfileFieldKindLastName;
            default:
                return 0;
        }
    }

    if (indexPath.section == PPCompleteProfileSectionContact) {
        switch (indexPath.row) {
            case PPCompleteProfileContactRowMobile:
                return PPProfileFieldKindMobile;
            case PPCompleteProfileContactRowEmail:
                return PPProfileFieldKindEmail;
            default:
                return 0;
        }
    }

    if (indexPath.section == PPCompleteProfileSectionBio &&
        indexPath.row == PPCompleteProfileBioRowAbout) {
        return PPProfileFieldKindAbout;
    }

    return 0;
}

- (void)pp_focusFieldAtIndexPath:(NSIndexPath *)indexPath
{
    PPProfileFieldKind fieldKind = [self pp_fieldKindForIndexPath:indexPath];
    if (fieldKind == 0) {
        return;
    }
    [self pp_focusFieldKind:fieldKind];
}

- (void)pp_focusFieldKind:(PPProfileFieldKind)fieldKind
{
    NSIndexPath *indexPath = [self pp_indexPathForFieldKind:fieldKind];
    if (!indexPath) {
        return;
    }

    [self.tableView scrollRectToVisible:[self.tableView rectForRowAtIndexPath:indexPath] animated:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
        if ([cell isKindOfClass:PPProfileTextFieldCell.class]) {
            [((PPProfileTextFieldCell *)cell).textField becomeFirstResponder];
        } else if ([cell isKindOfClass:PPProfilePhoneCell.class]) {
            [((PPProfilePhoneCell *)cell).textField becomeFirstResponder];
        } else if ([cell isKindOfClass:PPProfileTextViewCell.class]) {
            [((PPProfileTextViewCell *)cell).textView becomeFirstResponder];
        }
    });
}

- (void)pp_applyEditingRelayoutForFieldKind:(PPProfileFieldKind)fieldKind animated:(BOOL)animated
{
    NSIndexPath *indexPath = [self pp_indexPathForFieldKind:fieldKind];
    if (!indexPath) {
        return;
    }

    [self.tableView beginUpdates];
    [self.tableView endUpdates];

    void (^layoutBlock)(void) = ^{
        [self.tableView scrollRectToVisible:[self.tableView rectForRowAtIndexPath:indexPath] animated:NO];
        [self.view layoutIfNeeded];
    };

    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.22
                              delay:0.0
             usingSpringWithDamping:0.92
              initialSpringVelocity:0.1
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:layoutBlock
                         completion:nil];
    } else {
        layoutBlock();
    }
}

#pragma mark - Country Picker

- (void)pp_presentCountryPicker
{
    if (self.contriesArray.count == 0) {
        [self pp_presentAlertWithTitle:kLang(@"PleaseFillFields") message:kLang(@"TapToSelect")];
        return;
    }

    __weak typeof(self) weakSelf = self;
    PPCompleteProfileCountryPickerController *picker =
    [[PPCompleteProfileCountryPickerController alloc] initWithCountries:self.contriesArray
                                                        selectedCountry:self.selectedCountry
                                                               onSelect:^(CountryCodeModel *country) {
        PPCompleteProfileDispatchMain(^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || ![country isKindOfClass:CountryCodeModel.class]) {
                return;
            }
            BOOL hasExistingMobile =
                [self pp_trimmedString:self.editingUser.MobileNo].length > 0 ||
                [self pp_trimmedString:[FIRAuth auth].currentUser.phoneNumber].length > 0;
            self.selectedCountry = country;
            if (!hasExistingMobile) {
                self.selectedPhoneCountry = country;
            }
            self.didManuallySelectCountry = YES;
            [self.tableView reloadRowsAtIndexPaths:@[
                [NSIndexPath indexPathForRow:PPCompleteProfileContactRowCountry inSection:PPCompleteProfileSectionContact],
                [NSIndexPath indexPathForRow:PPCompleteProfileContactRowMobile inSection:PPCompleteProfileSectionContact]
            ] withRowAnimation:UITableViewRowAnimationNone];
            [self pp_updateProfileProgressUI];
        });
    }];

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = nav.sheetPresentationController;
        sheet.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 28.0;
    }
    [self presentViewController:nav animated:YES completion:nil];
}

#pragma mark - Save / Validation

- (void)saveTapped
{
    [self pp_saveProfileIgnoringEmail:NO];
}

- (void)pp_saveProfileIgnoringEmail:(BOOL)ignoreEmail
{
    if (self.isSavingProfile) {
        return;
    }

    FIRUser *authUser = [FIRAuth auth].currentUser;
    if (!authUser.uid.length) {
        [self pp_presentAlertWithTitle:kLang(@"auth_register_required_title") message:kLang(@"SomethingWentWrong")];
        return;
    }

    [self.view endEditing:YES];

    NSString *firstName = [self pp_trimmedString:self.draftFirstName];
    NSString *lastName = [self pp_trimmedString:self.draftLastName];
    NSString *userName = [self pp_trimmedString:self.draftUserName];
    NSString *userEmail = [[self pp_trimmedString:self.draftUserEmail] lowercaseString];
    NSString *about = [self pp_trimmedString:self.draftUserAbout];
    NSString *mobileInput = [self pp_trimmedString:self.draftMobileLocal];

    if (!ignoreEmail && userEmail.length > 0 && ![self pp_isValidEmail:userEmail]) {
        [self pp_showValidationErrorForField:PPProfileFieldKindEmail subtitle:kLang(@"UserEmail_Palce")];
        return;
    }

    BOOL didProvideMobile = mobileInput.length > 0;
    BOOL shouldResolveCountry = didProvideMobile || self.didManuallySelectCountry || self.editingUser.CountryID > 0;
    CountryCodeModel *country = shouldResolveCountry ? [self pp_validatedCountryForCurrentSelection] : nil;
    NSString *countryDialCode = [self pp_normalizedDialCode:country.phoneCode];
    NSString *countryISOCode = [[self pp_trimmedString:country.isoCountryCode] uppercaseString];
    CountryCodeModel *phoneCountry = self.selectedPhoneCountry ?: country;
    NSString *phoneDialCode = [self pp_normalizedDialCode:phoneCountry.phoneCode];
    NSString *normalizedMobile = @"";

    if (didProvideMobile) {
        if (!country || country.ID <= 0 || countryDialCode.length == 0 || countryISOCode.length != 2) {
            [self pp_showCountryValidationError];
            return;
        }

        if (phoneDialCode.length == 0) {
            [self pp_showCountryValidationError];
            return;
        }
        normalizedMobile = [self pp_normalizedE164FromInput:mobileInput dialCode:phoneDialCode];
        if (normalizedMobile.length == 0) {
            [self pp_showValidationErrorForField:PPProfileFieldKindMobile subtitle:kLang(@"MobileNo_Palce")];
            return;
        }

        NSInteger mobileDigitsCount = [[normalizedMobile stringByReplacingOccurrencesOfString:@"+" withString:@""] length];
        if (mobileDigitsCount < 8 || mobileDigitsCount > 15) {
            [self pp_showValidationErrorForField:PPProfileFieldKindMobile subtitle:kLang(@"MobileNo_Palce")];
            return;
        }

        // MobileNo is stored as E.164 independently from the residence CountryID.
        // If a full international number was pasted, keep its own prefix for the phone row.
        CountryCodeModel *detectedPhoneCountry = [self pp_countryFromStoredMobileNumber:normalizedMobile];
        if (detectedPhoneCountry) {
            self.selectedPhoneCountry = detectedPhoneCountry;
        }
    } else if (self.didManuallySelectCountry &&
               (!country || country.ID <= 0 || countryDialCode.length == 0 || countryISOCode.length != 2)) {
        [self pp_showCountryValidationError];
        return;
    }

    NSString *currentAuthEmail = [[self pp_trimmedString:authUser.email] lowercaseString];
    BOOL emailDiffersFromAuth = userEmail.length > 0 && [userEmail caseInsensitiveCompare:currentAuthEmail] != NSOrderedSame;
    BOOL currentEmailNeedsVerification =
        userEmail.length > 0 && [userEmail caseInsensitiveCompare:currentAuthEmail] == NSOrderedSame && !authUser.emailVerified;
    if (!ignoreEmail && (emailDiffersFromAuth || currentEmailNeedsVerification)) {
        // Commit identity and residence data first. Email verification is a separate
        // Firebase Auth operation and must not prevent CountryID from reaching UsersCol.
        self.emailToVerifyAfterProfileSave = [userEmail copy];
        self.keepProfileOpenAfterEmailSave = YES;
        [self pp_saveProfileIgnoringEmail:YES];
        return;
    }

    NSMutableDictionary<NSString *, id> *updates = [NSMutableDictionary dictionary];
    updates[@"FirstName"] = firstName ?: @"";
    updates[@"LastName"] = lastName ?: @"";
    updates[@"UserAbout"] = about ?: @"";
    // Email is never part of this general profile write. Firebase Auth owns verification.

    if (userName.length > 0) {
        updates[@"UserName"] = userName;
        updates[FUUpdateKeyDisplayName] = userName;
    }

    if (normalizedMobile.length > 0) {
        updates[@"MobileNo"] = normalizedMobile;
    }

    BOOL shouldPersistCountry = country.ID > 0 && (self.didManuallySelectCountry || self.editingUser.CountryID > 0 || normalizedMobile.length > 0);
    if (shouldPersistCountry) {
        updates[@"CountryID"] = @(country.ID);
        updates[@"CountryName"] = country.country ?: @"";
        updates[@"CountryDialCode"] = countryDialCode;
        updates[@"CountryIsoCode"] = countryISOCode;
    }

    __weak typeof(self) weakSelf = self;
    void (^commitUpdates)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        if (![authUser.uid isEqualToString:[FIRAuth auth].currentUser.uid]) return;
        [self pp_commitProfileUpdates:updates authUID:authUser.uid];
    };

    NSString *existingAuthMobile = [self pp_trimmedString:authUser.phoneNumber];
    BOOL phoneProviderChanged = [self pp_authUser:authUser hasProviderID:@"phone"] &&
                                normalizedMobile.length > 0 &&
                                existingAuthMobile.length > 0 &&
                                ![normalizedMobile isEqualToString:existingAuthMobile];
    if (phoneProviderChanged) {
        [self pp_presentPhoneVerificationForMobile:normalizedMobile completion:^(NSError * _Nullable error) {
            PPCompleteProfileDispatchMain(^{
                if (error) {
                    [weakSelf pp_presentAlertWithTitle:kLang(@"StatusSaveFailed") message:error.localizedDescription ?: kLang(@"SomethingWentWrong")];
                    return;
                }
                commitUpdates();
            });
        }];
        return;
    }

    commitUpdates();
}

// Email verification is optional during onboarding and independent of the general save.
- (void)pp_presentEmailChoice:(NSString *)email uid:(NSString *)uid
{
    FIRUser *user = [FIRAuth auth].currentUser;
    if (self.isSavingProfile || !uid.length || ![uid isEqualToString:user.uid] ||
        !self.view.window || self.presentedViewController || self.emailVerificationOverlay) return;

    BOOL managed = user.email.length > 0 &&
        ([self pp_authUser:user hasProviderID:@"google.com"] || [self pp_authUser:user hasProviderID:@"apple.com"]);
    BOOL pending = [self.pendingVerificationUID isEqualToString:uid] &&
                   [self.pendingVerificationEmail isEqualToString:email];

    NSString *message = managed ? kLang(@"profile_email_managed_by_provider") :
        kLang(pending ? @"auth_profile_email_sheet_pending_message" : @"auth_profile_email_sheet_new_message");

    self.emailChoiceEmail = [email copy];
    self.emailChoiceUID = [uid copy];
    [self pp_presentEmailVerificationSheetWithMessage:message pending:pending managed:managed];
}

- (UIButton *)pp_emailVerificationButtonWithTitle:(NSString *)title
                                          hintKey:(NSString *)hintKey
                                      identifier:(NSString *)identifier
                                           action:(PPEmailVerificationSheetAction)action
                                            style:(PPEmailVerificationButtonStyle)style
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.tag = action;
    button.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    button.contentEdgeInsets = UIEdgeInsetsMake(PPSpaceMD, PPSpaceLG, PPSpaceMD, PPSpaceLG);
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.lineBreakMode = NSLineBreakByWordWrapping;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    UIFont *baseFont = [GM boldFontWithSize:PPFontHeadline - 1.0f] ?: [UIFont systemFontOfSize:PPFontHeadline weight:UIFontWeightSemibold];
    button.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:baseFont];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.accessibilityHint = kLang(hintKey);
    button.accessibilityIdentifier = identifier;
    button.layer.cornerRadius = PPCorner16;
    button.layer.borderWidth = 0.0;
    button.layer.masksToBounds = YES;
    PPApplyContinuousCorners(button, PPCorner16);

    UIColor *brand = [self pp_brandColor];
    switch (style) {
        case PPEmailVerificationButtonStylePrimary:
            button.backgroundColor = brand;
            [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
            break;
        case PPEmailVerificationButtonStyleSecondary:
            button.backgroundColor = [brand colorWithAlphaComponent:0.11];
            button.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
            button.layer.borderColor = [brand colorWithAlphaComponent:0.16].CGColor;
            [button setTitleColor:brand forState:UIControlStateNormal];
            break;
        case PPEmailVerificationButtonStyleAlternative:
            button.backgroundColor = UIColor.ppSurfaceElevated;
            button.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
            button.layer.borderColor = UIColor.ppSurfaceBorder.CGColor;
            [button setTitleColor:UIColor.ppTextPrimary forState:UIControlStateNormal];
            break;
        case PPEmailVerificationButtonStyleQuiet:
            button.backgroundColor = UIColor.clearColor;
            [button setTitleColor:UIColor.ppTextSecondary forState:UIControlStateNormal];
            break;
    }

    CGFloat minimumHeight = style == PPEmailVerificationButtonStyleQuiet ? PPTouchTargetMin : PPButtonHeightLG;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:minimumHeight].active = YES;
    [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:@selector(pp_handleEmailVerificationAction:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_presentEmailVerificationSheetWithMessage:(NSString *)message
                                             pending:(BOOL)pending
                                              managed:(BOOL)managed
{
    [self.view endEditing:YES];

    UIView *overlay = [[UIView alloc] init];
    overlay.translatesAutoresizingMaskIntoConstraints = NO;
    overlay.backgroundColor = UIColor.clearColor;
    overlay.accessibilityViewIsModal = YES;
    overlay.accessibilityIdentifier = @"pp.emailVerification.overlay";
    [self.view addSubview:overlay];
    self.emailVerificationOverlay = overlay;

    UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:
        [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    blurView.translatesAutoresizingMaskIntoConstraints = NO;
    blurView.userInteractionEnabled = YES;
    [overlay addSubview:blurView];

    UIView *dimmingView = [[UIView alloc] init];
    dimmingView.translatesAutoresizingMaskIntoConstraints = NO;
    dimmingView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        CGFloat alpha = traits.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.34 : 0.22;
        return [UIColor colorWithWhite:0.0 alpha:alpha];
    }];
    dimmingView.userInteractionEnabled = YES;
    [overlay addSubview:dimmingView];

    UIView *cardView = [[UIView alloc] init];
    cardView.translatesAutoresizingMaskIntoConstraints = NO;
    cardView.tag = 73119;
    cardView.backgroundColor = UIColor.ppSurfaceElevated;
    cardView.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    cardView.layer.borderColor = UIColor.ppSurfaceBorder.CGColor;
    cardView.layer.masksToBounds = NO;
    PPApplyContinuousCorners(cardView, PPCornerHero);
    PPApplyElevatedShadow(cardView);
    [overlay addSubview:cardView];

    UIScrollView *scrollView = [[UIScrollView alloc] init];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.alwaysBounceVertical = NO;
    scrollView.showsVerticalScrollIndicator = YES;
    scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [cardView addSubview:scrollView];

    UIStackView *contentStack = [[UIStackView alloc] init];
    contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    contentStack.axis = UILayoutConstraintAxisVertical;
    contentStack.alignment = UIStackViewAlignmentFill;
    contentStack.distribution = UIStackViewDistributionFill;
    contentStack.spacing = PPSpaceSM;
    contentStack.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    [scrollView addSubview:contentStack];

    NSLayoutConstraint *cardPreferredWidth = [cardView.widthAnchor constraintEqualToAnchor:overlay.widthAnchor constant:-(2.0 * PPScreenMargin)];
    cardPreferredWidth.priority = UILayoutPriorityDefaultHigh;

    [NSLayoutConstraint activateConstraints:@[
        [overlay.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [overlay.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [overlay.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [overlay.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [blurView.topAnchor constraintEqualToAnchor:overlay.topAnchor],
        [blurView.leadingAnchor constraintEqualToAnchor:overlay.leadingAnchor],
        [blurView.trailingAnchor constraintEqualToAnchor:overlay.trailingAnchor],
        [blurView.bottomAnchor constraintEqualToAnchor:overlay.bottomAnchor],

        [dimmingView.topAnchor constraintEqualToAnchor:overlay.topAnchor],
        [dimmingView.leadingAnchor constraintEqualToAnchor:overlay.leadingAnchor],
        [dimmingView.trailingAnchor constraintEqualToAnchor:overlay.trailingAnchor],
        [dimmingView.bottomAnchor constraintEqualToAnchor:overlay.bottomAnchor],

        [cardView.widthAnchor constraintLessThanOrEqualToConstant:PPEmailVerificationCardMaximumWidth],
        [cardView.widthAnchor constraintGreaterThanOrEqualToConstant:PPEmailVerificationCardMinimumWidth],
        cardPreferredWidth,
        [cardView.centerXAnchor constraintEqualToAnchor:overlay.centerXAnchor],
        [cardView.centerYAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerYAnchor],
        [cardView.topAnchor constraintGreaterThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:PPSpaceBase],
        [cardView.bottomAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-PPSpaceBase],

        [scrollView.topAnchor constraintEqualToAnchor:cardView.topAnchor constant:PPSpaceXL],
        [scrollView.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:PPSpaceXL],
        [scrollView.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:-PPSpaceXL],
        [scrollView.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor constant:-PPSpaceXL],

        [contentStack.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor],
        [contentStack.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor],
        [contentStack.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor],
        [contentStack.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor],
        [contentStack.widthAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.widthAnchor]
    ]];

    UIView *iconRow = [[UIView alloc] init];
    iconRow.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *iconBadge = [[UIView alloc] init];
    iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    iconBadge.backgroundColor = [[self pp_brandColor] colorWithAlphaComponent:0.11];
    PPApplyContinuousCorners(iconBadge, PPCornerMedium);
    [iconRow addSubview:iconBadge];

    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"envelope.fill"]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    iconView.tintColor = [self pp_brandColor];
    iconView.accessibilityElementsHidden = YES;
    [iconBadge addSubview:iconView];

    [NSLayoutConstraint activateConstraints:@[
        [iconRow.heightAnchor constraintEqualToConstant:PPEmailVerificationIconBadgeSize],
        [iconBadge.widthAnchor constraintEqualToConstant:PPEmailVerificationIconBadgeSize],
        [iconBadge.heightAnchor constraintEqualToConstant:PPEmailVerificationIconBadgeSize],
        [iconBadge.centerXAnchor constraintEqualToAnchor:iconRow.centerXAnchor],
        [iconBadge.centerYAnchor constraintEqualToAnchor:iconRow.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:PPEmailVerificationIconGlyphSize],
        [iconView.heightAnchor constraintEqualToConstant:PPEmailVerificationIconGlyphSize],
        [iconView.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor]
    ]];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.text = kLang(@"profile_email_verify_title");
    titleLabel.font = [PPAuthScaffoldView titleFontWithSize:PPFontTitle2 - 1.0f
                                                   textStyle:UIFontTextStyleTitle3];
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.textColor = UIColor.ppTextPrimary;
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.numberOfLines = 0;
    titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    titleLabel.accessibilityIdentifier = @"pp.emailVerification.title";

    UILabel *messageLabel = [[UILabel alloc] init];
    messageLabel.translatesAutoresizingMaskIntoConstraints = NO;
    messageLabel.text = message ?: @"";
    messageLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
        scaledFontForFont:([GM MidFontWithSize:PPFontCallout - 1.0f] ?: [UIFont systemFontOfSize:PPFontCallout])];
    messageLabel.adjustsFontForContentSizeCategory = YES;
    messageLabel.textColor = UIColor.ppTextSecondary;
    messageLabel.textAlignment = PPCompleteProfileCurrentTextAlignment();
    messageLabel.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    messageLabel.numberOfLines = 0;
    messageLabel.accessibilityIdentifier = @"pp.emailVerification.message";

    UIView *emailPill = [[UIView alloc] init];
    emailPill.translatesAutoresizingMaskIntoConstraints = NO;
    emailPill.backgroundColor = UIColor.ppSecondarySurface;
    emailPill.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    emailPill.layer.borderColor = UIColor.ppSurfaceBorder.CGColor;
    PPApplyContinuousCorners(emailPill, PPCorner16);

    UILabel *emailLabel = [[UILabel alloc] init];
    emailLabel.translatesAutoresizingMaskIntoConstraints = NO;
    emailLabel.text = self.emailChoiceEmail ?: @"";
    emailLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
        scaledFontForFont:([GM boldFontWithSize:PPFontSubheadline - 1.0f] ?: [UIFont systemFontOfSize:PPFontSubheadline weight:UIFontWeightSemibold])];
    emailLabel.adjustsFontForContentSizeCategory = YES;
    emailLabel.textColor = UIColor.ppTextPrimary;
    emailLabel.textAlignment = NSTextAlignmentCenter;
    emailLabel.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    emailLabel.numberOfLines = 0;
    emailLabel.lineBreakMode = NSLineBreakByCharWrapping;
    emailLabel.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", kLang(@"auth_profile_email_address"), self.emailChoiceEmail ?: @""];
    emailLabel.accessibilityIdentifier = @"pp.emailVerification.email";

    UIImageView *emailIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"envelope.fill"]];
    emailIcon.translatesAutoresizingMaskIntoConstraints = NO;
    emailIcon.contentMode = UIViewContentModeScaleAspectFit;
    emailIcon.tintColor = [self pp_brandColor];
    emailIcon.accessibilityElementsHidden = YES;
    [emailPill addSubview:emailLabel];
    [emailPill addSubview:emailIcon];

    [NSLayoutConstraint activateConstraints:@[
        [emailPill.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightMD],
        [emailLabel.leadingAnchor constraintEqualToAnchor:emailPill.leadingAnchor constant:PPSpaceBase],
        [emailLabel.trailingAnchor constraintEqualToAnchor:emailIcon.leadingAnchor constant:-PPSpaceSM],
        [emailLabel.topAnchor constraintEqualToAnchor:emailPill.topAnchor constant:PPSpaceMD],
        [emailLabel.bottomAnchor constraintEqualToAnchor:emailPill.bottomAnchor constant:-PPSpaceMD],
        [emailIcon.trailingAnchor constraintEqualToAnchor:emailPill.trailingAnchor constant:-PPSpaceBase],
        [emailIcon.centerYAnchor constraintEqualToAnchor:emailPill.centerYAnchor],
        [emailIcon.widthAnchor constraintEqualToConstant:PPCornerMedium],
        [emailIcon.heightAnchor constraintEqualToConstant:PPCornerMedium]
    ]];

    UIButton *primaryButton = nil;
    if (!managed) {
        NSString *primaryTitle = pending ? kLang(@"profile_email_check") : kLang(@"auth_profile_email_send");
        NSString *primaryHint = pending ? @"auth_profile_email_sheet_check_hint" : @"auth_profile_email_sheet_send_hint";
        NSString *primaryIdentifier = pending ? @"pp.emailVerification.primary.check" : @"pp.emailVerification.primary.send";
        PPEmailVerificationSheetAction primaryAction = pending
            ? PPEmailVerificationSheetActionCheck : PPEmailVerificationSheetActionSend;
        primaryButton = [self pp_emailVerificationButtonWithTitle:primaryTitle
            hintKey:primaryHint identifier:primaryIdentifier action:primaryAction
            style:PPEmailVerificationButtonStylePrimary];
    }

    [contentStack addArrangedSubview:iconRow];
    [contentStack addArrangedSubview:titleLabel];
    [contentStack addArrangedSubview:messageLabel];
    [contentStack addArrangedSubview:emailPill];
    [contentStack setCustomSpacing:PPSpaceLG afterView:iconRow];
    [contentStack setCustomSpacing:PPSpaceSM afterView:titleLabel];
    [contentStack setCustomSpacing:PPSpaceBase afterView:messageLabel];
    [contentStack setCustomSpacing:PPSpaceLG afterView:emailPill];

    if (primaryButton) {
        [contentStack addArrangedSubview:primaryButton];
        [contentStack setCustomSpacing:PPSpaceSM afterView:primaryButton];
    }

    if (pending && !managed) {
        UIButton *resendButton = [self pp_emailVerificationButtonWithTitle:kLang(@"profile_email_resend")
            hintKey:@"auth_profile_email_sheet_resend_hint"
            identifier:@"pp.emailVerification.secondary.resend"
            action:PPEmailVerificationSheetActionSend
            style:PPEmailVerificationButtonStyleSecondary];
        [contentStack addArrangedSubview:resendButton];
        [contentStack setCustomSpacing:PPSpaceSM afterView:resendButton];
    }

    UIButton *saveButton = [self pp_emailVerificationButtonWithTitle:kLang(@"auth_profile_save_without_email")
        hintKey:@"auth_profile_email_sheet_save_hint"
        identifier:@"pp.emailVerification.alternative.save"
        action:PPEmailVerificationSheetActionSave
        style:managed ? PPEmailVerificationButtonStylePrimary : PPEmailVerificationButtonStyleAlternative];
    [contentStack addArrangedSubview:saveButton];
    [contentStack setCustomSpacing:PPSpaceXS afterView:saveButton];

    UIButton *laterButton = [self pp_emailVerificationButtonWithTitle:kLang(@"profile_email_later")
        hintKey:@"auth_profile_email_sheet_later_hint"
        identifier:@"pp.emailVerification.quiet.later"
        action:PPEmailVerificationSheetActionLater
        style:PPEmailVerificationButtonStyleQuiet];
    [contentStack addArrangedSubview:laterButton];

    NSLayoutConstraint *cardHeight = [cardView.heightAnchor constraintEqualToConstant:PPEmailVerificationCardFallbackHeight];
    cardHeight.active = YES;
    [self.view layoutIfNeeded];

    CGFloat contentWidth = MAX(PPEmailVerificationCardMinimumContentWidth, CGRectGetWidth(scrollView.bounds));
    CGSize fittingSize = [contentStack systemLayoutSizeFittingSize:
        CGSizeMake(contentWidth, UILayoutFittingCompressedSize.height)
        withHorizontalFittingPriority:UILayoutPriorityRequired
        verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat safeHeight = CGRectGetHeight(self.view.bounds) - self.view.safeAreaInsets.top - self.view.safeAreaInsets.bottom;
    CGFloat maximumCardHeight = MAX(0.0, safeHeight - PPSpaceXXL);
    CGFloat desiredCardHeight = fittingSize.height > 0.0 ? ceil(fittingSize.height + PPTouchTargetMin) : PPEmailVerificationCardFallbackHeight;
    cardHeight.constant = MIN(MAX(PPEmailVerificationCardMinimumHeight, desiredCardHeight), maximumCardHeight);
    [self.view layoutIfNeeded];

    self.emailSheetPreviousModalLock = self.isModalInPresentation;
    self.modalInPresentation = YES;

    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    overlay.alpha = 0.0;
    cardView.transform = reduceMotion ? CGAffineTransformIdentity : CGAffineTransformMakeScale(PPTapCardScaleDown, PPTapCardScaleDown);
    if (reduceMotion) {
        [UIView animateWithDuration:PPAnimDurationFast delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            overlay.alpha = 1.0;
        } completion:^(__unused BOOL finished) {
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, titleLabel);
        }];
    } else {
        [UIView animateWithDuration:PPAnimDurationNormal delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            overlay.alpha = 1.0;
            cardView.transform = CGAffineTransformIdentity;
        } completion:^(__unused BOOL finished) {
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, titleLabel);
        }];
    }
}

- (void)pp_handleEmailVerificationAction:(UIButton *)sender
{
    PPEmailVerificationSheetAction action = (PPEmailVerificationSheetAction)sender.tag;
    NSString *email = [self.emailChoiceEmail copy];
    NSString *uid = [self.emailChoiceUID copy];

    [self pp_dismissEmailVerificationSheetWithCompletion:^{
        if (action == PPEmailVerificationSheetActionLater) return;

        FIRUser *currentUser = [FIRAuth auth].currentUser;
        if (!uid.length || ![uid isEqualToString:currentUser.uid]) return;

        switch (action) {
            case PPEmailVerificationSheetActionCheck:
                [self pp_checkOnboardingEmail:email uid:uid];
                break;
            case PPEmailVerificationSheetActionSend:
                [self pp_sendOnboardingEmail:email uid:uid];
                break;
            case PPEmailVerificationSheetActionSave:
                [self pp_saveProfileIgnoringEmail:YES];
                break;
            case PPEmailVerificationSheetActionLater:
                break;
        }
    }];
}

- (void)pp_dismissEmailVerificationSheetWithCompletion:(dispatch_block_t)completion
{
    UIView *overlay = self.emailVerificationOverlay;
    if (!overlay) {
        if (completion) completion();
        return;
    }

    UIView *cardView = [overlay viewWithTag:73119];
    overlay.userInteractionEnabled = NO;
    self.emailVerificationOverlay = nil;
    self.emailChoiceEmail = nil;
    self.emailChoiceUID = nil;

    void (^finish)(BOOL) = ^(__unused BOOL finished) {
        [overlay removeFromSuperview];
        self.modalInPresentation = self.emailSheetPreviousModalLock;
        UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, self.profileSaveFooter ?: self.view);
        if (completion) completion();
    };

    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:PPAnimDurationFast delay:0.0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            overlay.alpha = 0.0;
        } completion:finish];
    } else {
        [UIView animateWithDuration:PPAnimDurationFast delay:0.0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            overlay.alpha = 0.0;
            cardView.transform = CGAffineTransformMakeScale(PPTapCardScaleDown, PPTapCardScaleDown);
        } completion:finish];
    }
}

- (void)pp_sendOnboardingEmail:(NSString *)email uid:(NSString *)uid
{
    [self pp_sendOnboardingEmail:email uid:uid didReauthenticate:NO];
}

- (void)pp_sendOnboardingEmail:(NSString *)email
                           uid:(NSString *)uid
             didReauthenticate:(BOOL)didReauthenticate
{
    FIRUser *user = [FIRAuth auth].currentUser;
    if (self.isSavingProfile || !uid.length || ![uid isEqualToString:user.uid] || email.length == 0) return;

    BOOL isCurrentEmail = user.email.length > 0 &&
        [email caseInsensitiveCompare:user.email] == NSOrderedSame;
    if (isCurrentEmail && user.emailVerified) {
        [self pp_checkOnboardingEmail:email uid:uid];
        return;
    }

    [self pp_setSaving:YES];
    [PPHUD showLoading:kLang(@"profile_email_sending")];
    __weak typeof(self) weakSelf = self;
    __block BOOL didCompleteSend = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (didCompleteSend) return;
        didCompleteSend = YES;
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self pp_setSaving:NO];
        [PPHUD dismiss];
        [self pp_presentOnboardingEmailError:kLang(@"save_timeout_message") uid:uid];
    });

    void (^handleSendResult)(NSError * _Nullable) = ^(NSError * _Nullable error) {
        PPCompleteProfileDispatchMain(^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || didCompleteSend) return;
            didCompleteSend = YES;
            if (![uid isEqualToString:[FIRAuth auth].currentUser.uid]) {
                [self pp_setSaving:NO];
                [PPHUD dismiss];
                return;
            }

            if ([error.domain isEqualToString:FIRAuthErrorDomain] && error.code == FIRAuthErrorCodeRequiresRecentLogin && !didReauthenticate) {
                [self pp_setSaving:NO];
                [PPHUD dismiss];
                [PPFirebaseSessionBridge reauthenticateCurrentUserFromViewController:self completion:^(NSError * _Nullable reauthError) {
                    if (![uid isEqualToString:[FIRAuth auth].currentUser.uid]) return;
                    if (reauthError) {
                        if ([reauthError.domain isEqualToString:NSCocoaErrorDomain] && reauthError.code == NSUserCancelledError) {
                            [self pp_presentEmailChoice:email uid:uid];
                        } else {
                            [self pp_presentOnboardingEmailError:kLang(@"profile_email_reauth_failed") uid:uid];
                        }
                        return;
                    }
                    [self pp_sendOnboardingEmail:email uid:uid didReauthenticate:YES];
                }];
                return;
            }

            [self pp_setSaving:NO];
            [PPHUD dismiss];
            if (error) {
                NSLog(@"[PPEmailVerification] Onboarding request failed domain=%@ code=%ld",
                      error.domain ?: @"", (long)error.code);
                [self pp_presentOnboardingEmailError:error.localizedDescription uid:uid];
                return;
            }

            NSLog(@"[PPEmailVerification] Onboarding request accepted mode=%@",
                  isCurrentEmail ? @"verify-existing" : @"verify-before-update");
            self.pendingVerificationEmail = email;
            self.pendingVerificationUID = uid;
            [self pp_presentEmailChoice:email uid:uid];
        });
    };

    if (isCurrentEmail) {
        [user sendEmailVerificationWithCompletion:handleSendResult];
    } else {
        [user sendEmailVerificationBeforeUpdatingEmail:email completion:handleSendResult];
    }
}

- (void)pp_presentOnboardingEmailError:(NSString *)message uid:(NSString *)uid
{
    if (![uid isEqualToString:[FIRAuth auth].currentUser.uid] || self.presentedViewController) return;
    NSString *safeMessage = [PPFirebaseSessionBridge publicMessageForText:message ?: @"" fallbackKey:@"SomethingWentWrong"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:kLang(@"auth_profile_email_unavailable")
        message:safeMessage preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:kLang(@"auth_profile_save_without_email") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        if ([uid isEqualToString:[FIRAuth auth].currentUser.uid]) [weakSelf pp_saveProfileIgnoringEmail:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:kLang(@"profile_email_later") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)pp_checkOnboardingEmail:(NSString *)email uid:(NSString *)uid
{
    FIRUser *user = [FIRAuth auth].currentUser;
    if (self.isSavingProfile || !uid.length || ![uid isEqualToString:user.uid]) return;
    [self pp_setSaving:YES];
    [PPHUD showLoading:kLang(@"profile_email_check")];
    __weak typeof(self) weakSelf = self;
    __block BOOL didFinishCheck = NO;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (didFinishCheck) return;
        didFinishCheck = YES;
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self pp_setSaving:NO];
        [PPHUD dismiss];
        [self pp_presentOnboardingEmailError:kLang(@"profile_email_check_timeout") uid:uid];
    });

    [user reloadWithCompletion:^(NSError *error) {
        PPCompleteProfileDispatchMain(^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || didFinishCheck) return;
            FIRUser *current = [FIRAuth auth].currentUser;
            if (![uid isEqualToString:current.uid]) {
                didFinishCheck = YES;
                [self pp_setSaving:NO];
                [PPHUD dismiss];
                return;
            }
            if (error || !current.emailVerified ||
                [current.email caseInsensitiveCompare:email] != NSOrderedSame) {
                didFinishCheck = YES;
                [self pp_setSaving:NO];
                [PPHUD dismiss];
                if (error) [self pp_presentOnboardingEmailError:error.localizedDescription uid:uid];
                else [self pp_presentEmailChoice:email uid:uid];
                return;
            }

            [current getIDTokenForcingRefresh:YES completion:^(__unused NSString *token, NSError *tokenError) {
                PPCompleteProfileDispatchMain(^{
                    __strong typeof(weakSelf) self = weakSelf;
                    if (!self || didFinishCheck) return;
                    if (![uid isEqualToString:[FIRAuth auth].currentUser.uid]) {
                        didFinishCheck = YES;
                        [self pp_setSaving:NO];
                        [PPHUD dismiss];
                        return;
                    }
                    if (tokenError) {
                        didFinishCheck = YES;
                        [self pp_setSaving:NO];
                        [PPHUD dismiss];
                        [self pp_presentOnboardingEmailError:tokenError.localizedDescription uid:uid];
                        return;
                    }

                    didFinishCheck = YES;
                    [self pp_setSaving:NO];
                    [PPHUD dismiss];
                    self.pendingVerificationEmail = nil;
                    self.pendingVerificationUID = nil;
                    [self pp_saveProfileIgnoringEmail:NO];
                });
            }];
        });
    }];
}

- (void)pp_commitProfileUpdates:(NSMutableDictionary<NSString *, id> *)updates authUID:(NSString *)authUID
{
    [self pp_setSaving:YES];
    [PPHUD showLoading:kLang(@"Saving")];

    __weak typeof(self) weakSelf = self;
    __block BOOL didCompleteWrite = NO;
    void (^performUserUpdate)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }

        if (![authUID isEqualToString:[FIRAuth auth].currentUser.uid]) {
            [self pp_setSaving:NO];
            [PPHUD dismiss];
            self.keepProfileOpenAfterEmailSave = NO;
            self.emailToVerifyAfterProfileSave = nil;
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (didCompleteWrite) return;
            didCompleteWrite = YES;
            __strong typeof(weakSelf) timeoutSelf = weakSelf;
            if (!timeoutSelf) return;
            [timeoutSelf pp_setSaving:NO];
            [PPHUD dismiss];
            timeoutSelf.keepProfileOpenAfterEmailSave = NO;
            timeoutSelf.emailToVerifyAfterProfileSave = nil;
            [timeoutSelf pp_presentAlertWithTitle:kLang(@"StatusSaveFailed")
                                          message:kLang(@"save_timeout_message")];
        });
        [UsrMgr updateCurrentUserProfileWithValues:updates completion:^(NSError * _Nullable error) {
            PPCompleteProfileDispatchMain(^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || didCompleteWrite) {
                    return;
                }
                didCompleteWrite = YES;
                [self pp_setSaving:NO];
                [PPHUD dismiss];

                if (error) {
                    self.keepProfileOpenAfterEmailSave = NO;
                    self.emailToVerifyAfterProfileSave = nil;
                    [self pp_presentAlertWithTitle:kLang(@"StatusSaveFailed")
                                           message:error.localizedDescription.length ? error.localizedDescription : kLang(@"SomethingWentWrong")];
                    return;
                }

                [self pp_applyCommittedUpdates:updates toUser:self.editingUser];
                __block BOOL didCompleteReload = NO;
                void (^finishProfileReload)(UserModel * _Nullable, NSError * _Nullable) =
                    ^(UserModel * _Nullable user, NSError * _Nullable reloadError) {
                    PPCompleteProfileDispatchMain(^{
                        if (didCompleteReload) return;
                        didCompleteReload = YES;
                        UserModel *resolvedUser = user ?: UsrMgr.currentUser ?: self.editingUser;
                        if (resolvedUser) {
                            [self pp_applyCommittedUpdates:updates toUser:resolvedUser];
                            self.editingUser = resolvedUser;
                            [UsrMgr cacheUser:resolvedUser];
                        }
                        if (reloadError) {
                            NSLog(@"[PPCompleteProfileVC] Post-save refresh used committed local profile: %@",
                                  reloadError.localizedDescription ?: @"timeout");
                        }

                        if (self.keepProfileOpenAfterEmailSave) {
                            self.keepProfileOpenAfterEmailSave = NO;
                            NSString *emailToVerify = [self.emailToVerifyAfterProfileSave copy];
                            self.emailToVerifyAfterProfileSave = nil;
                            [self pp_updateProfileProgressUI];
                            [PPHUD showSuccess:kLang(@"Saved")];
                            if (emailToVerify.length > 0) {
                                [self pp_presentEmailChoice:emailToVerify uid:authUID];
                            }
                            return;
                        }

                        [PPHUD showSuccess:kLang(@"Saved")];
                        void (^completedCallback)(UserModel *) = self.onProfileCompleted;
                        if (completedCallback && self.navigationController && self.navigationController.viewControllers.firstObject != self) {
                            completedCallback(resolvedUser);
                            return;
                        }
                        [self dismissViewControllerAnimated:YES completion:^{
                            if (completedCallback) {
                                completedCallback(resolvedUser);
                            }
                        }];
                    });
                };
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    if (didCompleteReload) return;
                    NSError *refreshTimeout = [NSError errorWithDomain:@"PPProfileRefresh"
                                                                   code:408
                                                               userInfo:@{NSLocalizedDescriptionKey: kLang(@"save_timeout_message")}];
                    finishProfileReload(UsrMgr.currentUser ?: self.editingUser, refreshTimeout);
                });
                [UsrMgr reloadCurrentUserWithCompletion:finishProfileReload];
            });
        }];
    };

    if (self.pendingAvatarImage) {
        [self pp_uploadAvatar:self.pendingAvatarImage forUserID:authUID completion:^(NSURL * _Nullable url, NSError * _Nullable error) {
            PPCompleteProfileDispatchMain(^{
                if (url.absoluteString.length > 0) {
                    updates[FUUpdateKeyPhotoURL] = url.absoluteString;
                    updates[@"UserImageUrl"] = url.absoluteString;
                    updates[@"photoURL"] = url.absoluteString;
                } else if (error) {
                    NSLog(@"[PPCompleteProfileVC] Avatar upload failed, continuing profile save: %@", error.localizedDescription);
                }
                performUserUpdate();
            });
        }];
        return;
    }

    performUserUpdate();
}

- (void)pp_applyCommittedUpdates:(NSDictionary<NSString *, id> *)updates toUser:(UserModel *)user
{
    if (!user) {
        return;
    }

    if (updates[@"FirstName"] != nil) {
        user.FirstName = [self pp_trimmedString:updates[@"FirstName"]];
    }
    if (updates[@"LastName"] != nil) {
        user.LastName = [self pp_trimmedString:updates[@"LastName"]];
    }
    if (updates[@"UserName"] != nil) {
        user.UserName = [self pp_trimmedString:updates[@"UserName"]];
    }
    if (updates[@"UserAbout"] != nil) {
        user.UserAbout = [self pp_trimmedString:updates[@"UserAbout"]];
    }
    if (updates[@"UserEmail"] != nil) {
        user.UserEmail = [self pp_trimmedString:updates[@"UserEmail"]];
    }
    if (updates[@"MobileNo"] != nil) {
        user.MobileNo = [self pp_trimmedString:updates[@"MobileNo"]];
    }
    if ([updates[@"CountryID"] respondsToSelector:@selector(integerValue)]) {
        user.CountryID = [updates[@"CountryID"] integerValue];
    }
    NSString *imageURL = [self pp_trimmedString:updates[@"UserImageUrl"]];
    if (imageURL.length > 0) {
        user.UserImageUrl = [NSURL URLWithString:imageURL];
    }
}

- (void)pp_setSaving:(BOOL)isSaving
{
    self.isSavingProfile = isSaving;
    self.tableView.userInteractionEnabled = !isSaving;
    self.saveBTN.enabled = !isSaving;
    self.skipBTN.enabled = !isSaving;
    self.skipBTN.alpha = isSaving ? 0.62 : 1.0;
    [PPAuthScaffoldView applyPrimaryButtonStyleToButton:self.saveBTN enabled:!isSaving loading:isSaving];
}

- (void)pp_showValidationErrorForField:(PPProfileFieldKind)fieldKind subtitle:(NSString *)subtitle
{
    NSIndexPath *indexPath = [self pp_indexPathForFieldKind:fieldKind];
    if (indexPath) {
        [self.tableView scrollRectToVisible:[self.tableView rectForRowAtIndexPath:indexPath] animated:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self pp_animateCell:[self.tableView cellForRowAtIndexPath:indexPath]];
        });
    }
    [self pp_presentAlertWithTitle:kLang(@"PleaseFillFields") message:subtitle ?: @""];
}

- (void)pp_showCountryValidationError
{
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:PPCompleteProfileContactRowCountry inSection:PPCompleteProfileSectionContact];
    [self.tableView scrollRectToVisible:[self.tableView rectForRowAtIndexPath:indexPath] animated:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self pp_animateCell:[self.tableView cellForRowAtIndexPath:indexPath]];
    });
    [self pp_presentAlertWithTitle:kLang(@"PleaseFillFields") message:kLang(@"TapToSelect")];
}

- (void)pp_animateCell:(UITableViewCell *)cell
{
    if (!cell) {
        return;
    }
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animation];
    animation.keyPath = @"position.x";
    animation.values = @[@0, @18, @-18, @9, @0];
    animation.keyTimes = @[@0, @(1 / 6.0), @(3 / 6.0), @(5 / 6.0), @1];
    animation.duration = 0.28;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    animation.additive = YES;
    [cell.layer addAnimation:animation forKey:@"shake"];
}

- (void)pp_presentAlertWithTitle:(NSString *)title message:(NSString *)message
{
    NSString *safeMessage = message.length > 0
        ? [PPFirebaseSessionBridge publicMessageForText:message fallbackKey:@"SomethingWentWrong"]
        : message;
    [PPAlertHelper showErrorIn:self
                         title:title ?: kLang(@"Error")
                      subtitle:safeMessage ?: @""];
}

#pragma mark - Avatar Picker

- (void)didTapAddPhoto
{
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        [sheet addAction:[UIAlertAction actionWithTitle:kLang(@"Camera")
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            [self openCamera];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:kLang(@"Photo_Library")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        [self openPhotoPicker];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:kLang(@"Cancel")
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];

    sheet.popoverPresentationController.sourceView = self.addPhotoBtn ?: self.avatarIMV;
    sheet.popoverPresentationController.sourceRect = (self.addPhotoBtn ?: self.avatarIMV).bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)openPhotoPicker
{
    if (@available(iOS 14.0, *)) {
        PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
        config.filter = [PHPickerFilter imagesFilter];
        config.selectionLimit = 1;

        PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
        return;
    }

    [self openLegacyPicker];
}

- (void)openLegacyPicker
{
    [PPPermissionHelper requestPhotoLibraryPermissionFromViewController:self completion:^(BOOL granted) {
        if (!granted) {
            return;
        }

        UIImagePickerController *picker = [[UIImagePickerController alloc] init];
        picker.delegate = self;
        picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        [self presentViewController:picker animated:YES completion:nil];
    }];
}

- (void)openCamera
{
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        return;
    }

    [PPPermissionHelper requestCameraPermissionFromViewController:self completion:^(BOOL granted) {
        if (!granted) {
            return;
        }
        UIImagePickerController *picker = [[UIImagePickerController alloc] init];
        picker.delegate = self;
        picker.sourceType = UIImagePickerControllerSourceTypeCamera;
        [self presentViewController:picker animated:YES completion:nil];
    }];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results
{
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (results.count == 0) {
        return;
    }

    PHPickerResult *result = results.firstObject;
    NSItemProvider *provider = result.itemProvider;
    if ([provider canLoadObjectOfClass:UIImage.class]) {
        __weak typeof(self) weakSelf = self;
        [provider loadObjectOfClass:UIImage.class completionHandler:^(__kindof id<NSItemProviderReading> object, NSError *error) {
            PPCompleteProfileDispatchMain(^{
                __strong typeof(weakSelf) self = weakSelf;
                UIImage *image = [object isKindOfClass:UIImage.class] ? (UIImage *)object : nil;
                [self handlePickedImage:image];
            });
        }];
    }
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<NSString *,id> *)info
{
    UIImage *image = info[UIImagePickerControllerEditedImage];
    if (![self pp_isRenderableAvatarImage:image]) {
        image = info[UIImagePickerControllerOriginalImage];
    }

    [picker dismissViewControllerAnimated:YES completion:^{
        [self handlePickedImage:image];
    }];
}

- (void)handlePickedImage:(UIImage *)image
{
    if (![self pp_isRenderableAvatarImage:image]) {
        return;
    }
    [UIImage pp_presentCircularCropperWithImage:image fromController:self];
}

- (void)cropViewController:(TOCropViewController *)cropViewController
     didCropToCircularImage:(UIImage *)image
                   withRect:(CGRect)cropRect
                      angle:(NSInteger)angle
{
    [self updateAvatar:image];
    [cropViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)updateAvatar:(UIImage *)image
{
    if (![self pp_isRenderableAvatarImage:image]) {
        return;
    }

    self.pendingAvatarImage = image;
    [UIView transitionWithView:self.avatarIMV
                      duration:0.28
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
        self.avatarIMV.image = image;
        self.avatarIMV.tintColor = nil;
        self.avatarIMV.backgroundColor = UIColor.clearColor;
    } completion:nil];

    [PPFunc triggerLightHaptic];
}

#pragma mark - Upload / Phone Verification

- (void)pp_uploadAvatar:(UIImage *)image
              forUserID:(NSString *)userID
             completion:(void (^)(NSURL * _Nullable url, NSError * _Nullable error))completion
{
    if (![self pp_isRenderableAvatarImage:image] || userID.length == 0) {
        if (completion) {
            NSError *error = [NSError errorWithDomain:@"PPCompleteProfileVC.Avatar"
                                                 code:1001
                                             userInfo:@{NSLocalizedDescriptionKey: kLang(@"SomethingWentWrong")}];
            completion(nil, error);
        }
        return;
    }

    UIImage *uploadImage = [self pp_resizedImageForUpload:image maxPixel:PPCompleteProfileAvatarUploadMaxPixel];
    NSData *jpeg = UIImageJPEGRepresentation(uploadImage, 0.82);
    if (jpeg.length == 0) {
        if (completion) {
            NSError *error = [NSError errorWithDomain:@"PPCompleteProfileVC.Avatar"
                                                 code:1002
                                             userInfo:@{NSLocalizedDescriptionKey: kLang(@"SomethingWentWrong")}];
            completion(nil, error);
        }
        return;
    }

    NSString *fileName = [NSString stringWithFormat:@"avatar_%lld.jpg", (long long)(NSDate.date.timeIntervalSince1970 * 1000.0)];
    NSString *path = [NSString stringWithFormat:@"UsersImages/%@/%@", userID, fileName];
    FIRStorageReference *storageRef = [[[FIRStorage storage] reference] child:path];
    FIRStorageMetadata *metadata = [FIRStorageMetadata new];
    metadata.contentType = @"image/jpeg";

    [storageRef putData:jpeg metadata:metadata completion:^(FIRStorageMetadata * _Nullable metadata, NSError * _Nullable error) {
        if (error) {
            if (completion) {
                completion(nil, error);
            }
            return;
        }

        [storageRef downloadURLWithCompletion:^(NSURL * _Nullable URL, NSError * _Nullable downloadError) {
            if (completion) {
                completion(URL, downloadError);
            }
        }];
    }];
}

- (void)pp_presentPhoneVerificationForMobile:(NSString *)mobile
                                  completion:(void (^)(NSError * _Nullable error))completion
{
    NSString *safePhone = [self pp_trimmedString:mobile];
    if (safePhone.length == 0) {
        if (completion) {
            NSError *error = [NSError errorWithDomain:@"PPCompleteProfileVC.Phone"
                                                 code:2001
                                             userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_phone_required_message")}];
            completion(error);
        }
        return;
    }

    [PPHUD showLoading:kLang(@"auth_sending_code_title")];

    __weak typeof(self) weakSelf = self;
    __block NSString *currentVerificationID = @"";
    [[FIRPhoneAuthProvider provider] verifyPhoneNumber:safePhone UIDelegate:nil completion:^(NSString * _Nullable verificationID, NSError * _Nullable error) {
        PPCompleteProfileDispatchMain(^{
            __strong typeof(weakSelf) self = weakSelf;
            [PPHUD dismiss];
            if (!self) {
                if (completion) {
                    NSError *sessionError = [NSError errorWithDomain:@"PPCompleteProfileVC.Phone"
                                                                code:2002
                                                            userInfo:@{NSLocalizedDescriptionKey: kLang(@"SomethingWentWrong")}];
                    completion(sessionError);
                }
                return;
            }

            if (error || verificationID.length == 0) {
                if (completion) {
                    NSError *resolvedError = error ?: [NSError errorWithDomain:@"PPCompleteProfileVC.Phone"
                                                                           code:2003
                                                                       userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_sending_code_failed_title")}];
                    completion(resolvedError);
                }
                return;
            }

            currentVerificationID = verificationID ?: @"";

            DLog(@"[Auth][OTP] Presenting profile verification | phoneLength=%lu", (unsigned long)safePhone.length);
            PPVerificationCodeViewController *vc = [[PPVerificationCodeViewController alloc] initWithPhone:safePhone];
            vc.verificationID = currentVerificationID;
            __weak PPVerificationCodeViewController *weakVerificationVC = vc;
            vc.onCodeVerificationRequested = ^(NSString *code, PPVerificationCodeCheckCompletion codeCompletion) {
                DLog(@"[Auth][OTP] Profile verification submitted | codeLength=%lu", (unsigned long)code.length);
                NSString *verificationIDForCode = currentVerificationID ?: @"";
                if (verificationIDForCode.length == 0) {
                    DLog(@"[Auth][OTP] Missing in-memory profile verification binding");
                    NSError *missingVerificationError = [NSError errorWithDomain:@"PPCompleteProfileVC.Phone"
                                                                            code:2004
                                                                        userInfo:@{NSLocalizedDescriptionKey: kLang(@"invalid_code_message")}];
                    if (codeCompletion) {
                        codeCompletion(NO, missingVerificationError);
                    }
                    return;
                }

                FIRUser *currentAuthUser = [FIRAuth auth].currentUser;
                if (!currentAuthUser) {
                    NSLog(@"[PPVerticationOTP] [PPCompleteProfileVC] ERROR: [FIRAuth auth].currentUser is nil!");
                    NSError *authMissingError = [NSError errorWithDomain:@"PPCompleteProfileVC.Phone"
                                                                    code:2005
                                                                userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_register_required_title")}];
                    if (codeCompletion) {
                        codeCompletion(NO, authMissingError);
                    }
                    return;
                }

                DLog(@"[Auth][OTP] Updating profile phone credential | hasUser=%d", currentAuthUser.uid.length > 0);
                FIRPhoneAuthCredential *credential = [[FIRPhoneAuthProvider provider] credentialWithVerificationID:verificationIDForCode
                                                                                                  verificationCode:code ?: @""];
                [currentAuthUser updatePhoneNumberCredential:credential completion:^(NSError * _Nullable updateError) {
                    PPCompleteProfileDispatchMain(^{
                        if (updateError) {
                            DLog(@"[Auth][OTP] Profile phone credential update failed | domain=%@ code=%ld", updateError.domain ?: @"", (long)updateError.code);
                            if (codeCompletion) {
                                codeCompletion(NO, updateError);
                            }
                            return;
                        }

                        DLog(@"[Auth][OTP] Profile phone credential update succeeded");
                        currentVerificationID = @"";
                        weakVerificationVC.verificationID = nil;
                        if (completion) {
                            completion(nil);
                        }
                        if (codeCompletion) {
                            codeCompletion(YES, nil);
                        }
                    });
                }];
            };

            [self presentViewController:vc animated:YES completion:nil];
        });
    }];
}

#pragma mark - Keyboard

- (void)pp_registerKeyboardNotifications
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIKeyboardWillChangeFrameNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIKeyboardWillHideNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_keyboardWillChangeFrame:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_keyboardWillHide:)
                                                 name:UIKeyboardWillHideNotification
                                               object:nil];
}

- (void)pp_unregisterKeyboardNotifications
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIKeyboardWillChangeFrameNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIKeyboardWillHideNotification object:nil];
}

- (void)pp_keyboardWillChangeFrame:(NSNotification *)notification
{
    CGRect keyboardFrame = [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect keyboardInView = [self.view convertRect:keyboardFrame fromView:nil];
    CGFloat overlap = MAX(0.0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(keyboardInView));
    CGFloat bottomInset = self.baseBottomContentInset;
    // The footer follows the keyboard guide on iOS 15+, so table height already excludes the keyboard.
    if (@available(iOS 15.0, *)) {
        if (!self.profileSaveFooter) bottomInset += MAX(0.0, overlap - self.view.safeAreaInsets.bottom);
    } else {
        bottomInset += MAX(0.0, overlap - self.view.safeAreaInsets.bottom);
    }
    [self pp_animateTableInsets:UIEdgeInsetsMake(0.0, 0.0, bottomInset, 0.0) notification:notification];
}

- (void)pp_keyboardWillHide:(NSNotification *)notification
{
    [self pp_animateTableInsets:UIEdgeInsetsMake(0.0, 0.0, self.baseBottomContentInset, 0.0) notification:notification];
}

- (void)pp_animateTableInsets:(UIEdgeInsets)insets notification:(NSNotification *)notification
{
    NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions options = ([notification.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue] << 16);
    [UIView animateWithDuration:duration delay:0.0 options:options animations:^{
        self.tableView.contentInset = insets;
        self.tableView.scrollIndicatorInsets = insets;
    } completion:nil];
}

#pragma mark - Helpers

- (CountryCodeModel *)pp_validatedCountryForCurrentSelection
{
    CountryCodeModel *country = self.selectedCountry;
    if (country.ID > 0) {
        return country;
    }
    if (self.editingUser.CountryID > 0) {
        country = [self pp_countryWithID:self.editingUser.CountryID];
    }
    if (!country) {
        country = [self pp_countryWithISOCode:[GM getCurrentCountryFromCarrier]];
    }
    if (!country) {
        country = [self pp_countryWithISOCode:CitiesManager.shared.CurrentCountry.iso];
    }
    if (!country) {
        country = [self pp_countryWithISOCode:[[NSLocale currentLocale] objectForKey:NSLocaleCountryCode]];
    }
    return country ?: [self pp_qatarCountry];
}

- (CountryCodeModel *)pp_resolveAutomaticCountryFromMobile:(NSString *)mobile
{
    CountryCodeModel *resolved = nil;
    if (self.editingUser.CountryID > 0) {
        resolved = [self pp_countryWithID:self.editingUser.CountryID];
    }
    if (!resolved) {
        resolved = [self pp_countryFromStoredMobileNumber:mobile];
    }
    if (!resolved) {
        resolved = [self pp_countryWithISOCode:[GM getCurrentCountryFromCarrier]];
    }
    if (!resolved) {
        resolved = [self pp_countryWithISOCode:CitiesManager.shared.CurrentCountry.iso];
    }
    if (!resolved) {
        resolved = [self pp_countryWithPhoneCode:CitiesManager.shared.CurrentCountry.countryCode];
    }
    if (!resolved) {
        resolved = [self pp_countryWithISOCode:[[NSLocale currentLocale] objectForKey:NSLocaleCountryCode]];
    }
    return resolved ?: [self pp_qatarCountry];
}

- (CountryCodeModel *)pp_countryWithID:(NSInteger)countryID
{
    if (countryID <= 0) {
        return nil;
    }
    for (CountryCodeModel *country in self.contriesArray ?: @[]) {
        if (country.ID == countryID) {
            return country;
        }
    }
    return nil;
}

- (CountryCodeModel *)pp_countryWithISOCode:(NSString *)isoCode
{
    NSString *trimmedISO = [[self pp_trimmedString:isoCode] uppercaseString];
    if (trimmedISO.length != 2) {
        return nil;
    }
    for (CountryCodeModel *country in self.contriesArray ?: @[]) {
        NSString *candidateISO = [[self pp_trimmedString:country.isoCountryCode] uppercaseString];
        if ([candidateISO isEqualToString:trimmedISO]) {
            return country;
        }
    }
    return nil;
}

- (CountryCodeModel *)pp_countryWithPhoneCode:(NSString *)phoneCode
{
    NSString *normalized = [self pp_normalizedDialCode:phoneCode];
    if (normalized.length == 0) {
        return nil;
    }
    for (CountryCodeModel *country in self.contriesArray ?: @[]) {
        if ([[self pp_normalizedDialCode:country.phoneCode] isEqualToString:normalized]) {
            return country;
        }
    }
    return nil;
}

- (CountryCodeModel *)pp_countryFromStoredMobileNumber:(NSString *)mobile
{
    NSString *trimmed = [self pp_trimmedString:mobile];
    if (trimmed.length == 0 || ![trimmed hasPrefix:@"+"]) {
        return nil;
    }

    CountryCodeModel *best = nil;
    NSUInteger bestLength = 0;
    for (CountryCodeModel *country in self.contriesArray ?: @[]) {
        NSString *dial = [self pp_normalizedDialCode:country.phoneCode];
        if (dial.length == 0) {
            continue;
        }
        if ([trimmed hasPrefix:dial] && dial.length > bestLength) {
            best = country;
            bestLength = dial.length;
        }
    }
    return best;
}

- (CountryCodeModel *)pp_qatarCountry
{
    CountryCodeModel *qatar = [self pp_countryWithISOCode:@"QA"];
    return qatar ?: self.contriesArray.firstObject;
}

- (NSString *)pp_localPhonePartFromE164:(NSString *)mobile dialCode:(NSString *)dialCode
{
    NSString *trimmedMobile = [self pp_trimmedString:mobile];
    NSString *trimmedDialCode = [self pp_normalizedDialCode:dialCode];
    if (trimmedMobile.length == 0 || trimmedDialCode.length == 0) {
        return trimmedMobile;
    }

    NSString *dialDigits = [trimmedDialCode stringByReplacingOccurrencesOfString:@"+" withString:@""];
    NSString *mobileDigits = [[trimmedMobile stringByReplacingOccurrencesOfString:@"+" withString:@""]
        stringByReplacingOccurrencesOfString:@" " withString:@""];
    if (dialDigits.length > 0 && [mobileDigits hasPrefix:dialDigits]) {
        return [mobileDigits substringFromIndex:dialDigits.length];
    }
    return trimmedMobile;
}

- (NSString *)pp_normalizedE164FromInput:(id)input dialCode:(NSString *)dialCode
{
    NSString *raw = [self pp_trimmedString:input];
    if (raw.length == 0) {
        return @"";
    }

    NSString *digits = [self pp_digitsOnlyString:raw];
    if (digits.length == 0) {
        return @"";
    }

    NSString *dialDigits = [[self pp_normalizedDialCode:dialCode] stringByReplacingOccurrencesOfString:@"+" withString:@""];
    if (dialDigits.length > 0) {
        if ([digits hasPrefix:dialDigits] || [raw hasPrefix:@"+"]) {
            return [NSString stringWithFormat:@"+%@", digits];
        }
        return [NSString stringWithFormat:@"+%@%@", dialDigits, digits];
    }
    return [NSString stringWithFormat:@"+%@", digits];
}

- (NSString *)pp_normalizedDialCode:(NSString *)dialCode
{
    NSString *digits = [self pp_digitsOnlyString:dialCode];
    if (digits.length == 0) {
        return @"";
    }
    return [@"+" stringByAppendingString:digits];
}

- (NSString *)pp_digitsOnlyString:(id)value
{
    NSString *raw = [self pp_trimmedString:value];
    if (raw.length == 0) {
        return @"";
    }

    NSMutableString *digits = [NSMutableString string];
    NSCharacterSet *digitSet = NSCharacterSet.decimalDigitCharacterSet;
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar ch = [raw characterAtIndex:i];
        if (ch >= '0' && ch <= '9') {
            [digits appendFormat:@"%c", (char)ch];
            continue;
        }
        if (ch >= 0x0660 && ch <= 0x0669) {
            [digits appendFormat:@"%c", (char)('0' + (ch - 0x0660))];
            continue;
        }
        if (ch >= 0x06F0 && ch <= 0x06F9) {
            [digits appendFormat:@"%c", (char)('0' + (ch - 0x06F0))];
            continue;
        }
        if (ch >= 0xFF10 && ch <= 0xFF19) {
            [digits appendFormat:@"%c", (char)('0' + (ch - 0xFF10))];
            continue;
        }
        if ([digitSet characterIsMember:ch]) {
            NSString *scalar = [NSString stringWithCharacters:&ch length:1];
            NSInteger numeric = [scalar integerValue];
            if (numeric >= 0 && numeric <= 9) {
                [digits appendFormat:@"%ld", (long)numeric];
            }
        }
    }
    return digits;
}

- (NSString *)pp_trimmedString:(id)value
{
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }
    return [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (BOOL)pp_isValidEmail:(NSString *)email
{
    if (email.length == 0) {
        return NO;
    }
    NSString *pattern = @"^[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}$";
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"SELF MATCHES[c] %@", pattern];
    return [predicate evaluateWithObject:email];
}

- (BOOL)pp_authUser:(FIRUser *)authUser hasProviderID:(NSString *)providerID
{
    NSString *targetProviderID = [[self pp_trimmedString:providerID] lowercaseString];
    if (!authUser || targetProviderID.length == 0) {
        return NO;
    }

    for (id<FIRUserInfo> provider in authUser.providerData) {
        NSString *candidate = [[self pp_trimmedString:provider.providerID] lowercaseString];
        if ([candidate isEqualToString:targetProviderID]) {
            return YES;
        }
    }
    return NO;
}

- (BOOL)pp_isRenderableAvatarImage:(UIImage *)image
{
    return [image isKindOfClass:UIImage.class] &&
           image.size.width > 1.0 &&
           image.size.height > 1.0;
}

- (UIImage *)pp_resizedImageForUpload:(UIImage *)image maxPixel:(CGFloat)maxPixel
{
    if (![self pp_isRenderableAvatarImage:image]) {
        return image;
    }

    CGFloat longestSide = MAX(image.size.width, image.size.height);
    if (longestSide <= maxPixel) {
        return image;
    }

    CGFloat scale = maxPixel / longestSide;
    CGSize targetSize = CGSizeMake(floor(image.size.width * scale), floor(image.size.height * scale));
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:targetSize];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(0.0, 0.0, targetSize.width, targetSize.height)];
    }];
}

- (void)pp_performIntroAnimationIfNeeded
{
    if (self.didAnimateIntro || !self.tableView || !self.topBarView) {
        return;
    }
    self.didAnimateIntro = YES;

    [PPAuthScaffoldView animateEntranceForViews:@[
        self.topBarView,
        self.authStepIndicatorView,
        self.tableView
    ] inContainer:self.view];
}

#pragma mark - Skip

- (void)onDismiss
{
    [self.view endEditing:YES];
    void (^completedCallback)(UserModel *) = self.onProfileCompleted;
    UserModel *user = self.editingUser;
    if (completedCallback && self.navigationController && self.navigationController.viewControllers.firstObject != self) {
        completedCallback(user);
        return;
    }
    [self dismissViewControllerAnimated:YES completion:^{
        if (completedCallback) {
            completedCallback(user);
        }
    }];
}

@end
