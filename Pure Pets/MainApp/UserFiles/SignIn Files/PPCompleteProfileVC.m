//
//  PPCompleteProfileVC.m
//  Pure Pets
//

#import "PPCompleteProfileVC.h"
#import "PPAvatarPhotoActionSheet.h"
#import "UIImageView+YYWebImage.h"
#import <Pure_Pets-Swift.h>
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
    PPCompleteProfileSectionContact = 0,
    PPCompleteProfileSectionIdentity,
    PPCompleteProfileSectionBio,
    PPCompleteProfileSectionCount
};

typedef NS_ENUM(NSInteger, PPCompleteProfileIdentityRow) {
    PPCompleteProfileIdentityRowUserName = 0,
    PPCompleteProfileIdentityRowFirstName,
    PPCompleteProfileIdentityRowLastName,
    PPCompleteProfileIdentityRowCountry,
    PPCompleteProfileIdentityRowCount
};

typedef NS_ENUM(NSInteger, PPCompleteProfileContactRow) {
    PPCompleteProfileContactRowMobile = 0,
    PPCompleteProfileContactRowEmail,
    PPCompleteProfileContactRowDetails,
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
    PPAvatarPhotoActionDelegate,
    UIAdaptivePresentationControllerDelegate,
    UITableViewDelegate,
    UITableViewDataSource,
    UITextFieldDelegate,
    UITextViewDelegate
>

@property (nonatomic, strong) UITableView *tableView;

@property (nonatomic, strong) UIView *topBarView;
@property (nonatomic, strong) UIButton *saveBTN;
@property (nonatomic, strong) UIButton *skipBTN;

@property (nonatomic, assign) BOOL detailsExpanded;
@property (nonatomic, assign) BOOL editingPhone;
@property (nonatomic, strong) UITableViewCell *emailRow;
@property (nonatomic, strong) UITextField *emailField;
@property (nonatomic, strong) UILabel *emailHint;
@property (nonatomic, strong) UIImageView *cameraBadge;

@property (nonatomic, strong) UIView *headerRoot;
@property (nonatomic, strong) UILabel *headerTitleLabel;
@property (nonatomic, strong) UILabel *headerHandleLabel;
@property (nonatomic, strong) UIProgressView *identityProgressView;
@property (nonatomic, strong) UIView *profileSaveFooter;
@property (nonatomic, strong) UILabel *completionCountLabel;
@property (nonatomic, strong) UIImageView *avatarIMV;
@property (nonatomic, strong) UIButton *addPhotoBtn;
@property (nonatomic, copy, nullable) NSURL *pendingPresetURL;
@property (nonatomic, assign) NSUInteger avatarSelectionID;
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
    return UIColor.systemBackgroundColor;
}

- (UIColor *)pp_brandColor
{
    return AppPrimaryClr ?: UIColor.systemOrangeColor;
}

- (UIColor *)pp_verifiedColor
{
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithRed:0.435 green:0.855 blue:0.647 alpha:1]
            : [UIColor colorWithRed:0.086 green:0.455 blue:0.318 alpha:1];
    }];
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
    [self pp_prepareDraftState];
    [self pp_applyCanvas];
    [self pp_configureNavigationChrome];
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
    [self pp_updateProfileProgressUI];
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

    [self pp_performIntroAnimationIfNeeded];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    if (!self.isViewLoaded || !self.tableView) return;
    [self.cameraBadge pp_setBorderColor:UIColor.systemBackgroundColor];
    [self pp_updateEmailBorder];
    if (previousTraitCollection && ![previousTraitCollection.preferredContentSizeCategory isEqualToString:self.traitCollection.preferredContentSizeCategory]) {
        [self.view setNeedsLayout];
        if (!self.editingPhone && [self pp_verifiedDraftPhone].length) {
            NSIndexPath *mobile = [NSIndexPath indexPathForRow:PPCompleteProfileContactRowMobile inSection:PPCompleteProfileSectionContact];
            [self.tableView reloadRowsAtIndexPaths:@[mobile] withRowAnimation:UITableViewRowAnimationNone];
        }
    }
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

- (void)pp_configureNavigationChrome
{
    [PPAuthScaffoldView configureOnboardingNavigation:self step:3];
    if (!self.skipBTN) {
        UIButton *skip = [UIButton buttonWithType:UIButtonTypeSystem];
        [skip setTitle:kLang(@"auth_onboard_skip") forState:UIControlStateNormal];
        [skip addTarget:self action:@selector(onDismiss) forControlEvents:UIControlEventTouchUpInside];
        [PPAuthScaffoldView styleOnboardingLink:skip];
        skip.accessibilityIdentifier = @"pp.auth.navigation.skip";
        self.skipBTN = skip;
    }
    if (self.navigationController) {
        self.navigationItem.leftBarButtonItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:self.skipBTN];
    } else if (!self.topBarView) {
        UIView *bar = [UIView new];
        bar.translatesAutoresizingMaskIntoConstraints = NO;
        bar.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
        UIView *progress = [PPAuthScaffoldView onboardingProgressForStep:3];
        progress.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:bar];
        [bar addSubview:self.skipBTN];
        [bar addSubview:progress];
        [NSLayoutConstraint activateConstraints:@[
            [bar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
            [bar.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
            [bar.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
            [bar.heightAnchor constraintEqualToConstant:44],
            [progress.centerXAnchor constraintEqualToAnchor:bar.centerXAnchor],
            [progress.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
            [self.skipBTN.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:PPSpaceXL],
            [self.skipBTN.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
            [self.skipBTN.trailingAnchor constraintLessThanOrEqualToAnchor:progress.leadingAnchor constant:-PPSpaceSM]
        ]];
        self.topBarView = bar;
    }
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
    UIView *footer = [[UIView alloc] init];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    footer.backgroundColor = [self pp_canvasColor];
    [self.view addSubview:footer];
    self.profileSaveFooter = footer;
    UIButton *saveAction = [UIButton buttonWithType:UIButtonTypeSystem];
    saveAction.translatesAutoresizingMaskIntoConstraints = NO;
    [saveAction addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    [PPAuthScaffoldView addPressMotionToControl:saveAction];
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
        [saveAction.leadingAnchor constraintGreaterThanOrEqualToAnchor:footer.leadingAnchor constant:PPSpaceXL],
        [saveAction.trailingAnchor constraintLessThanOrEqualToAnchor:footer.trailingAnchor constant:-PPSpaceXL],
        [saveAction.widthAnchor constraintLessThanOrEqualToConstant:552.0],
        [saveAction.heightAnchor constraintGreaterThanOrEqualToConstant:54.0]
    ]];
    NSLayoutConstraint *preferredSaveWidth = [saveAction.widthAnchor constraintEqualToAnchor:footer.widthAnchor constant:-2.0 * PPSpaceXL];
    preferredSaveWidth.priority = UILayoutPriorityDefaultHigh;
    preferredSaveWidth.active = YES;
    [self pp_setSaving:self.isSavingProfile];
    NSLayoutConstraint *tableLeading = [tableView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor];
    NSLayoutConstraint *tableTrailing = [tableView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor];
    tableLeading.priority = UILayoutPriorityDefaultHigh;
    tableTrailing.priority = UILayoutPriorityDefaultHigh;

    [NSLayoutConstraint activateConstraints:@[
        [tableView.topAnchor constraintEqualToAnchor:(self.topBarView ? self.topBarView.bottomAnchor : self.view.safeAreaLayoutGuide.topAnchor)],
        tableLeading,
        tableTrailing,
        [tableView.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [tableView.widthAnchor constraintLessThanOrEqualToConstant:600.0],
        [tableView.bottomAnchor constraintEqualToAnchor:footer.topAnchor]
    ]];
    self.tableView = tableView;
}

- (UIStackView *)pp_profileStack:(NSArray<UIView *> *)views vertical:(BOOL)vertical spacing:(CGFloat)spacing
{
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:views];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    stack.axis = vertical ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    stack.alignment = vertical ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
    stack.spacing = spacing;
    return stack;
}

- (UIButton *)pp_profilePhotoButton
{
    UIButton *photo = [UIButton buttonWithType:UIButtonTypeCustom];
    photo.translatesAutoresizingMaskIntoConstraints = NO;
    photo.accessibilityLabel = kLang(@"Add_Photo");
    photo.accessibilityIdentifier = @"pp.auth.profilePhoto";
    photo.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    [photo addTarget:self action:@selector(didTapAddPhoto) forControlEvents:UIControlEventTouchUpInside];
    [PPAuthScaffoldView addPressMotionToControl:photo];

    UIImageView *avatar = [UIImageView new];
    avatar.translatesAutoresizingMaskIntoConstraints = NO;
    avatar.contentMode = UIViewContentModeScaleAspectFill;
    avatar.clipsToBounds = YES;
    avatar.layer.cornerRadius = 40;
    avatar.backgroundColor = UIColor.secondarySystemBackgroundColor;
    [photo addSubview:avatar];

    UIImageSymbolConfiguration *symbol = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
    UIImageView *badge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"camera.fill" withConfiguration:symbol]];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.contentMode = UIViewContentModeCenter;
    badge.tintColor = UIColor.systemBackgroundColor;
    badge.backgroundColor = [PPAuthScaffoldView onboardingTint];
    badge.layer.cornerRadius = 16;
    badge.layer.borderWidth = 2;
    [badge pp_setBorderColor:UIColor.systemBackgroundColor];
    [photo addSubview:badge];
    [NSLayoutConstraint activateConstraints:@[
        [photo.widthAnchor constraintEqualToConstant:80],
        [photo.heightAnchor constraintEqualToConstant:80],
        [avatar.widthAnchor constraintEqualToAnchor:photo.widthAnchor],
        [avatar.heightAnchor constraintEqualToAnchor:photo.heightAnchor],
        [avatar.centerXAnchor constraintEqualToAnchor:photo.centerXAnchor],
        [avatar.centerYAnchor constraintEqualToAnchor:photo.centerYAnchor],
        [badge.widthAnchor constraintEqualToConstant:32],
        [badge.heightAnchor constraintEqualToConstant:32],
        [badge.trailingAnchor constraintEqualToAnchor:photo.trailingAnchor],
        [badge.bottomAnchor constraintEqualToAnchor:photo.bottomAnchor]
    ]];
    self.avatarIMV = avatar;
    self.cameraBadge = badge;
    self.addPhotoBtn = photo;
    return photo;
}

- (void)pp_setupHeaderUI
{
    UIView *root = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 1)];
    root.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    UILabel *title = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_profile") size:30 bold:YES];
    UIImageView *companion = [PPAuthScaffoldView onboardingArtwork:@"PPAuthPaperProfile"];
    UIStackView *heading = [self pp_profileStack:@[title, companion] vertical:NO spacing:PPSpaceSM];
    [companion.heightAnchor constraintEqualToConstant:78].active = YES;
    NSLayoutConstraint *artWidth = [companion.widthAnchor constraintEqualToAnchor:heading.widthAnchor multiplier:0.45];
    artWidth.priority = UILayoutPriorityDefaultHigh - 1;
    artWidth.active = YES;

    self.headerTitleLabel = [PPAuthScaffoldView onboardingLabel:@"" size:26 bold:YES];
    self.headerHandleLabel = [PPAuthScaffoldView onboardingLabel:@"" size:18 bold:NO];
    UIStackView *name = [self pp_profileStack:@[self.headerTitleLabel, self.headerHandleLabel] vertical:YES spacing:PPSpaceXXS];
    UIStackView *identity = [self pp_profileStack:@[[self pp_profilePhotoButton], name] vertical:NO spacing:PPSpaceBase];

    UILabel *caption = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_completion") size:17 bold:YES];
    UILabel *count = [PPAuthScaffoldView onboardingLabel:@"" size:17 bold:YES];
    count.textColor = [PPAuthScaffoldView onboardingTint];
    [count setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [count setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *summary = [self pp_profileStack:@[caption, count] vertical:NO spacing:PPSpaceSM];
    UIProgressView *progress = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    progress.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    progress.progressTintColor = [PPAuthScaffoldView onboardingTint];
    progress.trackTintColor = UIColor.tertiarySystemFillColor;
    progress.isAccessibilityElement = NO;
    [progress.heightAnchor constraintEqualToConstant:4].active = YES;
    self.completionCountLabel = count;
    self.identityProgressView = progress;
    UIStackView *completion = [self pp_profileStack:@[summary, progress] vertical:YES spacing:PPSpaceSM];
    UIStackView *stack = [self pp_profileStack:@[heading, identity, completion] vertical:YES spacing:PPSpaceXL];
    [root addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:PPSpaceXL],
        [stack.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-PPSpaceXL],
        [stack.topAnchor constraintEqualToAnchor:root.topAnchor constant:PPSpaceMD],
        [stack.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-PPSpaceLG]
    ]];
    self.headerRoot = root;
    [self pp_updateHeaderLayoutForWidth:CGRectGetWidth(root.bounds)];
    [self pp_refreshAvatarImageView];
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

    self.headerTitleLabel.text = fullName.length ? fullName : kLang(@"auth_onboard_account");
    NSString *username = [handle hasPrefix:@"@"] ? handle : [@"@" stringByAppendingString:handle ?: @""];
    self.headerHandleLabel.text = handle.length ? [NSString stringWithFormat:@"\u2066%@\u2069", username] : @"";
    self.headerHandleLabel.hidden = !handle.length;
    // Refit the table header on the next layout pass if the name or handle wraps.
    [self.view setNeedsLayout];
}

- (NSURL *)pp_storedAvatarURL
{
    NSURL *url = self.editingUser.UserImageUrl;
    if (url.absoluteString.length) return url;
    FIRUser *account = [FIRAuth auth].currentUser;
    return [self.editingUser.ID isEqualToString:account.uid] ? account.photoURL : nil;
}

- (void)pp_refreshAvatarImageView
{
    [self.avatarIMV cancelCurrentImageRequest];
    if (self.pendingAvatarImage) {
        self.avatarIMV.image = self.pendingAvatarImage;
        return;
    }

    UIImage *fallback = [UIImage imageNamed:@"UserAvatarBerry"];
    self.avatarIMV.image = fallback;
    NSURL *url = [self pp_storedAvatarURL];
    if (!url.absoluteString.length) return;
    [self.avatarIMV setImageWithURL:url placeholder:fallback
                          options:(UIAccessibilityIsReduceMotionEnabled() ? 0 : YYWebImageOptionSetImageWithFadeAnimation)
                         progress:nil transform:nil completion:nil];
}

- (NSString *)pp_verifiedDraftPhone
{
    NSString *authenticated = [self pp_trimmedString:[FIRAuth auth].currentUser.phoneNumber];
    // The verified phone can belong to a different country than the residence.
    NSString *dial = (self.selectedPhoneCountry ?: self.selectedCountry).phoneCode;
    NSString *candidate = [self pp_normalizedE164FromInput:self.draftMobileLocal dialCode:dial];
    return authenticated.length && [authenticated isEqualToString:candidate] ? authenticated : nil;
}

- (void)pp_applyVerifiedPhonePresentationToCell:(PPProfilePhoneCell *)cell
{
    BOOL verified = [self pp_verifiedDraftPhone].length > 0;
    NSString *title = kLang(@"MobileNo_Palce");
    cell.titleLabel.text = verified ? [NSString stringWithFormat:@"%@ · %@", title, kLang(@"verified")] : title;
    cell.textField.accessibilityLabel = cell.titleLabel.text;
}

- (BOOL)pp_isDraftEmailVerified
{
    FIRUser *authUser = [FIRAuth auth].currentUser;
    NSString *draftEmail = [self pp_trimmedString:self.draftUserEmail].lowercaseString;
    return authUser.emailVerified && draftEmail.length > 0 &&
        [draftEmail isEqualToString:authUser.email.lowercaseString];
}

- (void)pp_updateEmailHint:(BOOL)verified
{
    if (!self.emailHint) return;
    NSString *hint = verified ? kLang(@"auth_onboard_email_verified") : kLang(@"auth_onboard_email_hint");
    if ([self.emailHint.text isEqualToString:hint]) return;
    self.emailHint.text = hint;
    self.emailHint.textColor = verified ? [self pp_verifiedColor] : UIColor.ppTextSecondary;
    if (self.emailField.isFirstResponder) {
        [UIView performWithoutAnimation:^{
            [self.tableView beginUpdates];
            [self.tableView endUpdates];
        }];
    }
}

- (void)pp_updateProfileProgressUI
{
    NSInteger completed = 0;
    NSInteger total = 6;

    if ([self pp_trimmedString:self.draftUserName].length >= 3) completed += 1;
    if ([self pp_trimmedString:self.draftFirstName].length > 0) completed += 1;
    if ([self pp_trimmedString:self.draftLastName].length > 0) completed += 1;
    BOOL verifiedEmail = [self pp_isDraftEmailVerified];
    if (verifiedEmail) completed += 1;
    [self pp_updateEmailHint:verifiedEmail];
    if ([self pp_trimmedString:self.draftMobileLocal].length > 0) completed += 1;
    if (self.selectedCountry.ID > 0) completed += 1;

    self.completionCountLabel.text = [NSString stringWithFormat:kLang(@"auth_onboard_count"), (long)completed, (long)total];
    [self.identityProgressView setProgress:(float)completed / (float)total animated:!UIAccessibilityIsReduceMotionEnabled() && self.view.window != nil];
    [self.headerRoot setNeedsLayout];
    NSIndexPath *phonePath = [NSIndexPath indexPathForRow:PPCompleteProfileContactRowMobile inSection:PPCompleteProfileSectionContact];
    UITableViewCell *phoneCell = [self.tableView cellForRowAtIndexPath:phonePath];
    if ([phoneCell isKindOfClass:PPProfilePhoneCell.class]) {
        [self pp_applyVerifiedPhonePresentationToCell:(PPProfilePhoneCell *)phoneCell];
    }
}

#pragma mark - Contact summary

- (UITableViewCell *)pp_contactRowWithView:(UIView *)view top:(CGFloat)top bottom:(CGFloat)bottom
{
    UITableViewCell *row = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    row.semanticContentAttribute = PPCompleteProfileCurrentSemanticAttribute();
    row.backgroundColor = UIColor.clearColor;
    row.selectionStyle = UITableViewCellSelectionStyleNone;
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [row.contentView addSubview:view];
    [NSLayoutConstraint activateConstraints:@[
        [view.topAnchor constraintEqualToAnchor:row.contentView.topAnchor constant:top],
        [view.bottomAnchor constraintEqualToAnchor:row.contentView.bottomAnchor constant:-bottom],
        [view.leadingAnchor constraintEqualToAnchor:row.contentView.leadingAnchor constant:PPSpaceXL],
        [view.trailingAnchor constraintEqualToAnchor:row.contentView.trailingAnchor constant:-PPSpaceXL]
    ]];
    return row;
}

- (UITableViewCell *)pp_verifiedPhoneRow:(NSString *)phone
{
    UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
    check.tintColor = [self pp_verifiedColor];
    check.contentMode = UIViewContentModeScaleAspectFit;
    [check.widthAnchor constraintEqualToConstant:18].active = YES;
    [check.heightAnchor constraintEqualToConstant:18].active = YES;

    UILabel *title = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_phone_verified") size:17 bold:YES];
    title.textColor = [self pp_verifiedColor];
    UIStackView *status = [self pp_profileStack:@[check, title] vertical:NO spacing:PPSpaceSM];
    UILabel *number = [PPAuthScaffoldView onboardingLabel:[PPAuthScaffoldView displayPhone:phone] size:16 bold:NO];
    number.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
                   scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:16 weight:UIFontWeightMedium]];
    number.textColor = UIColor.ppTextPrimary;
    UIStackView *info = [self pp_profileStack:@[status, number] vertical:YES spacing:PPSpaceXS];
    UILabel *edit = [PPAuthScaffoldView onboardingLabel:kLang(@"Edit") size:16 bold:YES];
    edit.textColor = [PPAuthScaffoldView onboardingTint];
    [edit setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [edit setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *line = [self pp_profileStack:@[info, edit] vertical:NO spacing:PPSpaceMD];
    if (UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) ||
        number.intrinsicContentSize.width + edit.intrinsicContentSize.width + 92 > CGRectGetWidth(self.tableView.bounds)) {
        line.axis = UILayoutConstraintAxisVertical;
        line.alignment = UIStackViewAlignmentLeading;
        line.spacing = PPSpaceXS;
    }
    line.layoutMarginsRelativeArrangement = YES;
    line.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    line.backgroundColor = UIColor.secondarySystemBackgroundColor;
    line.layer.cornerRadius = PPCorner16;
    line.layer.cornerCurve = kCACornerCurveContinuous;
    [line.heightAnchor constraintGreaterThanOrEqualToConstant:76].active = YES;

    UITableViewCell *row = [self pp_contactRowWithView:line top:0 bottom:PPSpaceLG];
    row.isAccessibilityElement = YES;
    row.accessibilityTraits = UIAccessibilityTraitButton;
    row.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", title.text, kLang(@"auth_change_number")];
    row.accessibilityValue = number.text;
    row.accessibilityIdentifier = @"pp.auth.editPhone";
    return row;
}

- (void)pp_updateEmailBorder
{
    BOOL focused = self.emailField.isFirstResponder;
    self.emailField.layer.borderWidth = focused ? 1.5 : 1;
    [self.emailField pp_setBorderColor:focused ? [PPAuthScaffoldView onboardingTint] : UIColor.separatorColor];
}

- (UITableViewCell *)pp_emailRow
{
    // A single retained editor keeps the selection and autofill session intact while details expand.
    if (!self.emailRow) {
        UILabel *title = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_email") size:17 bold:YES];
        UITextField *field = [UITextField new];
        field.tag = PPProfileFieldKindEmail;
        field.text = self.draftUserEmail;
        field.placeholder = kLang(@"UserEmail_Palce");
        field.textContentType = UITextContentTypeEmailAddress;
        field.keyboardType = UIKeyboardTypeEmailAddress;
        field.returnKeyType = UIReturnKeyDone;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.spellCheckingType = UITextSpellCheckingTypeNo;
        field.accessibilityLabel = title.text;
        field.accessibilityIdentifier = @"pp.auth.profileEmail";
        field.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM MidFontWithSize:18]];
        field.adjustsFontForContentSizeCategory = YES;
        field.textColor = UIColor.ppTextPrimary;
        field.tintColor = [PPAuthScaffoldView onboardingTint];
        field.textAlignment = PPCompleteProfileCurrentTextAlignment();
        field.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
        field.layer.cornerRadius = 14;
        field.layer.cornerCurve = kCACornerCurveContinuous;
        field.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 16, 1)];
        field.rightView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 16, 1)];
        field.leftViewMode = UITextFieldViewModeAlways;
        field.rightViewMode = UITextFieldViewModeAlways;
        field.delegate = self;
        [field addTarget:self action:@selector(pp_textFieldEditingChanged:) forControlEvents:UIControlEventEditingChanged];
        [field.heightAnchor constraintGreaterThanOrEqualToConstant:56].active = YES;
        self.emailField = field;
        [self pp_updateEmailBorder];
        self.emailHint = [PPAuthScaffoldView onboardingLabel:@"" size:15 bold:NO];
        UIStackView *form = [self pp_profileStack:@[title, field, self.emailHint] vertical:YES spacing:PPSpaceSM];
        self.emailRow = [self pp_contactRowWithView:form top:PPSpaceXS bottom:PPSpaceLG];
        self.emailRow.isAccessibilityElement = NO;
        title.isAccessibilityElement = NO;
        [self pp_updateEmailHint:[self pp_isDraftEmailVerified]];
    }
    return self.emailRow;
}

- (UITableViewCell *)pp_detailsRow
{
    UILabel *title = [PPAuthScaffoldView onboardingLabel:kLang(@"auth_onboard_details") size:18 bold:YES];
    UIImageView *arrow = [[UIImageView alloc] initWithImage:
                          [UIImage systemImageNamed:self.detailsExpanded ? @"chevron.up" : @"chevron.down"]];
    arrow.tintColor = UIColor.secondaryLabelColor;
    arrow.contentMode = UIViewContentModeScaleAspectFit;
    [arrow.widthAnchor constraintEqualToConstant:16].active = YES;
    UIStackView *line = [self pp_profileStack:@[title, arrow] vertical:NO spacing:PPSpaceMD];
    [line.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    UITableViewCell *row = [self pp_contactRowWithView:line top:PPSpaceXS bottom:PPSpaceXS];
    row.isAccessibilityElement = YES;
    row.accessibilityTraits = UIAccessibilityTraitButton;
    row.accessibilityLabel = title.text;
    row.accessibilityValue = self.detailsExpanded ? kLang(@"auth_onboard_expanded") : kLang(@"auth_onboard_collapsed");
    row.accessibilityIdentifier = @"pp.auth.accountDetails";
    return row;
}

- (void)pp_setDetailsExpanded:(BOOL)expanded
{
    if (self.detailsExpanded == expanded) return;
    self.detailsExpanded = expanded;
    NSIndexPath *toggle = [NSIndexPath indexPathForRow:PPCompleteProfileContactRowDetails inSection:PPCompleteProfileSectionContact];
    NSIndexSet *sections = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(PPCompleteProfileSectionIdentity, 2)];
    [UIView performWithoutAnimation:^{
        [self.tableView beginUpdates];
        [self.tableView reloadSections:sections withRowAnimation:UITableViewRowAnimationNone];
        [self.tableView reloadRowsAtIndexPaths:@[toggle] withRowAnimation:UITableViewRowAnimationNone];
        [self.tableView endUpdates];
        [self.tableView layoutIfNeeded];
    }];
    if (expanded) {
        CGRect rect = [self.tableView rectForRowAtIndexPath:toggle];
        rect = CGRectUnion(rect, [self.tableView rectForSection:PPCompleteProfileSectionIdentity]);
        rect.size.height = MIN(rect.size.height, CGRectGetHeight(self.tableView.bounds));
        [self.tableView scrollRectToVisible:rect animated:!UIAccessibilityIsReduceMotionEnabled() && !UIAccessibilityIsVoiceOverRunning()];
    }
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, [self.tableView cellForRowAtIndexPath:toggle]);
}

#pragma mark - UITableView

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return PPCompleteProfileSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    if (section != PPCompleteProfileSectionContact && !self.detailsExpanded) return 0;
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
        if (indexPath.row == PPCompleteProfileIdentityRowCountry) {
            PPProfileSelectorCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileSelectorCell" forIndexPath:indexPath];
            NSString *countryName = [self pp_trimmedString:self.selectedCountry.country];
            [cell configureWithTitle:kLang(@"code_Palce")
                               value:(countryName.length > 0 ? countryName : kLang(@"TapToSelect"))
                                flag:self.selectedCountry.flag ?: @""];
            return cell;
        }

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
        if (indexPath.row == PPCompleteProfileContactRowMobile) {
            NSString *verified = [self pp_verifiedDraftPhone];
            if (!self.editingPhone && verified.length) return [self pp_verifiedPhoneRow:verified];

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

        return indexPath.row == PPCompleteProfileContactRowEmail ? [self pp_emailRow] : [self pp_detailsRow];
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
    if ([cell isKindOfClass:PPProfilePhoneCell.class]) {
        PPProfilePhoneCell *phone = (PPProfilePhoneCell *)cell;
        phone.prefixLabel.textColor = UIColor.ppTextPrimary;
        phone.prefixLabel.backgroundColor = UIColor.ppSecondarySurface;
    }
    if (indexPath.section == PPCompleteProfileSectionContact &&
        indexPath.row != PPCompleteProfileContactRowEmail) return;
    UIView *separator = [cell.contentView viewWithTag:81731];
    if (!separator) {
        separator = [UIView new];
        separator.tag = 81731;
        separator.translatesAutoresizingMaskIntoConstraints = NO;
        separator.userInteractionEnabled = NO;
        [cell.contentView addSubview:separator];
        [NSLayoutConstraint activateConstraints:@[
            [separator.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:PPSpaceXL],
            [separator.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-PPSpaceXL],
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
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath
{
    return !self.isSavingProfile;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == PPCompleteProfileSectionContact) {
        if (indexPath.row == PPCompleteProfileContactRowDetails) {
            [self.view endEditing:YES];
            [self pp_setDetailsExpanded:!self.detailsExpanded];
            return;
        }
        if (indexPath.row == PPCompleteProfileContactRowMobile && !self.editingPhone && [self pp_verifiedDraftPhone].length) {
            self.editingPhone = YES;
            [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
            [tableView layoutIfNeeded];
        }
    }
    if (indexPath.section == PPCompleteProfileSectionIdentity &&
        indexPath.row == PPCompleteProfileIdentityRowCountry) {
        [self pp_presentCountryPicker];
        return;
    }

    [self pp_applyEditingRelayoutForFieldKind:[self pp_fieldKindForIndexPath:indexPath] animated:YES];
    [self pp_focusFieldAtIndexPath:indexPath];
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section
{
    return CGFLOAT_MIN;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section
{
    return CGFLOAT_MIN;
}

#pragma mark - Editing

- (void)pp_textFieldEditingChanged:(UITextField *)textField
{
    NSString *value = textField.text ?: @"";
    switch ((PPProfileFieldKind)textField.tag) {
        case PPProfileFieldKindUserName:
            self.draftUserName = value;
            if (!self.pendingAvatarImage && !self.editingUser.UserImageUrl.absoluteString.length) {
                [self pp_refreshAvatarImageView];
            }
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

    if (textField.tag != PPProfileFieldKindEmail && textField.tag != PPProfileFieldKindMobile) {
        [self pp_updateHeaderContent];
    }
    [self pp_updateProfileProgressUI];
}

- (void)textFieldDidBeginEditing:(UITextField *)textField
{
    if (textField == self.emailField) [self pp_updateEmailBorder];
    [self pp_applyEditingRelayoutForFieldKind:(PPProfileFieldKind)textField.tag animated:YES];
}

- (void)textFieldDidEndEditing:(UITextField *)textField
{
    if (textField == self.emailField) [self pp_updateEmailBorder];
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
            [self pp_focusFieldKind:PPProfileFieldKindAbout];
            return NO;
        case PPProfileFieldKindEmail:
            [textField resignFirstResponder];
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
        if (cell == self.emailRow && fieldKind == PPProfileFieldKindEmail) {
            [self.emailField becomeFirstResponder];
        } else if ([cell isKindOfClass:PPProfileTextFieldCell.class]) {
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
    if (!indexPath || (indexPath.section != PPCompleteProfileSectionContact && !self.detailsExpanded)) return;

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
                [NSIndexPath indexPathForRow:PPCompleteProfileIdentityRowCountry inSection:PPCompleteProfileSectionIdentity],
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
        [self pp_presentSessionExpiredRecoveryAfterEmailChange:(self.pendingVerificationEmail.length > 0)];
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
    messageLabel.lineBreakMode = NSLineBreakByWordWrapping;
    [messageLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [messageLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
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
    messageLabel.preferredMaxLayoutWidth = contentWidth;
    titleLabel.preferredMaxLayoutWidth = contentWidth;
    [contentStack layoutIfNeeded];
    CGSize fittingSize = [contentStack systemLayoutSizeFittingSize:
        CGSizeMake(contentWidth, UILayoutFittingCompressedSize.height)
        withHorizontalFittingPriority:UILayoutPriorityRequired
        verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat safeHeight = CGRectGetHeight(self.view.bounds) - self.view.safeAreaInsets.top - self.view.safeAreaInsets.bottom;
    CGFloat maximumCardHeight = MAX(0.0, safeHeight - PPSpaceXXL);
    CGFloat verticalChromePadding = (2.0 * PPSpaceXL) + PPSpaceSM;
    CGFloat desiredCardHeight = fittingSize.height > 0.0 ? ceil(fittingSize.height + verticalChromePadding) : PPEmailVerificationCardFallbackHeight;
    cardHeight.constant = MIN(MAX(PPEmailVerificationCardMinimumHeight, desiredCardHeight), maximumCardHeight);
    scrollView.alwaysBounceVertical = (desiredCardHeight > maximumCardHeight);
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

- (BOOL)pp_isSessionRevokedError:(nullable NSError *)error
{
    if (![error.domain isEqualToString:FIRAuthErrorDomain]) return NO;
    return error.code == FIRAuthErrorCodeUserTokenExpired ||
           error.code == FIRAuthErrorCodeInvalidUserToken;
}

- (void)pp_presentSessionExpiredRecoveryAfterEmailChange:(BOOL)afterEmailChange
{
    if (self.presentedViewController) return;
    NSString *title = kLang(afterEmailChange ? @"profile_email_relogin_title" : @"auth_session_expired_title");
    NSString *message = kLang(afterEmailChange ? @"profile_email_relogin_message" : @"profile_session_expired_relogin_message");
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:kLang(@"profile_email_relogin_action")
                                              style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        [weakSelf pp_returnToSignInAfterExpiredSession];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:kLang(@"profile_email_later")
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)pp_returnToSignInAfterExpiredSession
{
    [self.view endEditing:YES];
    self.pendingVerificationEmail = nil;
    self.pendingVerificationUID = nil;
    self.emailToVerifyAfterProfileSave = nil;
    self.keepProfileOpenAfterEmailSave = NO;
    Class signingClass = NSClassFromString(@"PPUserSigningController");
    if (self.navigationController) {
        if (signingClass) {
            for (UIViewController *controller in self.navigationController.viewControllers) {
                if ([controller isKindOfClass:signingClass]) {
                    [self.navigationController popToViewController:controller animated:YES];
                    return;
                }
            }
        }
        if (self.navigationController.viewControllers.count > 1) {
            [self.navigationController popToRootViewControllerAnimated:YES];
            return;
        }
    }
    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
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
                if (!current.uid.length || [self pp_isSessionRevokedError:error]) {
                    [self pp_presentSessionExpiredRecoveryAfterEmailChange:YES];
                }
                return;
            }
            if ([self pp_isSessionRevokedError:error]) {
                didFinishCheck = YES;
                [self pp_setSaving:NO];
                [PPHUD dismiss];
                [self pp_presentSessionExpiredRecoveryAfterEmailChange:YES];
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
                    FIRUser *refreshedCurrent = [FIRAuth auth].currentUser;
                    if (![uid isEqualToString:refreshedCurrent.uid]) {
                        didFinishCheck = YES;
                        [self pp_setSaving:NO];
                        [PPHUD dismiss];
                        if (!refreshedCurrent.uid.length || [self pp_isSessionRevokedError:tokenError]) {
                            [self pp_presentSessionExpiredRecoveryAfterEmailChange:YES];
                        }
                        return;
                    }
                    if (tokenError) {
                        didFinishCheck = YES;
                        [self pp_setSaving:NO];
                        [PPHUD dismiss];
                        if ([self pp_isSessionRevokedError:tokenError]) {
                            [self pp_presentSessionExpiredRecoveryAfterEmailChange:YES];
                        } else {
                            [self pp_presentOnboardingEmailError:tokenError.localizedDescription uid:uid];
                        }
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
    if (!authUID.length || ![authUID isEqualToString:[FIRAuth auth].currentUser.uid] ||
        (self.pendingAvatarImage && ![self.editingUser.ID isEqualToString:authUID])) {
        [self pp_presentSessionExpiredRecoveryAfterEmailChange:NO];
        return;
    }
    self.avatarSelectionID++;
    [self pp_setSaving:YES];
    [PPHUD showLoading:kLang(@"Saving")];

    __weak typeof(self) weakSelf = self;
    __block BOOL didCompleteWrite = NO;
    // Include a personal photo upload in the same timeout as the profile write.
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
    void (^performUserUpdate)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || didCompleteWrite) {
            return;
        }

        if (![authUID isEqualToString:[FIRAuth auth].currentUser.uid]) {
            didCompleteWrite = YES;
            [self pp_setSaving:NO];
            [PPHUD dismiss];
            self.keepProfileOpenAfterEmailSave = NO;
            self.emailToVerifyAfterProfileSave = nil;
            return;
        }
        [UsrMgr updateCurrentUserProfileWithValues:updates completion:^(NSError * _Nullable error) {
            PPCompleteProfileDispatchMain(^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || didCompleteWrite) {
                    return;
                }
                didCompleteWrite = YES;
                [self pp_setSaving:NO];
                [PPHUD dismiss];

                if (![authUID isEqualToString:[FIRAuth auth].currentUser.uid]) return;
                if (error) {
                    self.keepProfileOpenAfterEmailSave = NO;
                    self.emailToVerifyAfterProfileSave = nil;
                    [self pp_presentAlertWithTitle:kLang(@"StatusSaveFailed")
                                           message:error.localizedDescription.length ? error.localizedDescription : kLang(@"SomethingWentWrong")];
                    return;
                }

                [self pp_applyCommittedUpdates:updates toUser:self.editingUser];
                self.pendingPresetURL = nil;
                self.pendingAvatarImage = nil;
                __block BOOL didCompleteReload = NO;
                void (^finishProfileReload)(UserModel * _Nullable, NSError * _Nullable) =
                    ^(UserModel * _Nullable user, NSError * _Nullable reloadError) {
                    PPCompleteProfileDispatchMain(^{
                        if (didCompleteReload) return;
                        didCompleteReload = YES;
                        if (![authUID isEqualToString:[FIRAuth auth].currentUser.uid]) return;
                        UserModel *resolvedUser = user ?: UsrMgr.currentUser;
                        if (![resolvedUser.ID isEqualToString:authUID]) resolvedUser = self.editingUser;
                        if (![resolvedUser.ID isEqualToString:authUID]) return;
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

    if (self.pendingPresetURL.absoluteString.length > 0) {
        updates[FUUpdateKeyPhotoURL] = self.pendingPresetURL.absoluteString;
        updates[@"UserImageUrl"] = self.pendingPresetURL.absoluteString;
    } else if (self.pendingAvatarImage) {
        [self pp_uploadAvatar:self.pendingAvatarImage forUserID:authUID completion:^(NSURL * _Nullable url, NSError * _Nullable error) {
            PPCompleteProfileDispatchMain(^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || didCompleteWrite) return;
                if (error || !url.absoluteString.length) {
                    didCompleteWrite = YES;
                    [self pp_setSaving:NO];
                    [PPHUD dismiss];
                    self.keepProfileOpenAfterEmailSave = NO;
                    self.emailToVerifyAfterProfileSave = nil;
                    [self pp_presentAlertWithTitle:kLang(@"StatusSaveFailed")
                                          message:kLang(@"profile_photo_upload_failed")];
                    return;
                }
                updates[FUUpdateKeyPhotoURL] = url.absoluteString;
                updates[@"UserImageUrl"] = url.absoluteString;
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
    [PPAuthScaffoldView styleOnboardingAction:self.saveBTN title:kLang(@"Save") enabled:!isSaving loading:isSaving];
}

- (void)pp_showValidationErrorForField:(PPProfileFieldKind)fieldKind subtitle:(NSString *)subtitle
{
    NSIndexPath *indexPath = [self pp_indexPathForFieldKind:fieldKind];
    if (indexPath) {
        if (indexPath.section != PPCompleteProfileSectionContact) [self pp_setDetailsExpanded:YES];
        [self.tableView scrollRectToVisible:[self.tableView rectForRowAtIndexPath:indexPath] animated:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self pp_animateCell:[self.tableView cellForRowAtIndexPath:indexPath]];
        });
    }
    [self pp_presentAlertWithTitle:kLang(@"PleaseFillFields") message:subtitle ?: @""];
}

- (void)pp_showCountryValidationError
{
    [self pp_setDetailsExpanded:YES];
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:PPCompleteProfileIdentityRowCountry inSection:PPCompleteProfileSectionIdentity];
    [self.tableView scrollRectToVisible:[self.tableView rectForRowAtIndexPath:indexPath] animated:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self pp_animateCell:[self.tableView cellForRowAtIndexPath:indexPath]];
    });
    [self pp_presentAlertWithTitle:kLang(@"PleaseFillFields") message:kLang(@"TapToSelect")];
}

- (void)pp_animateCell:(UITableViewCell *)cell
{
    if (!cell || UIAccessibilityIsReduceMotionEnabled()) return;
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

- (BOOL)pp_canChooseAvatarPhoto
{
    return !self.isSavingProfile && [self.editingUser.ID isEqualToString:[FIRAuth auth].currentUser.uid];
}

- (void)didTapAddPhoto
{
    if (![self pp_canChooseAvatarPhoto] || self.presentedViewController) return;
    self.avatarSelectionID++;
    [PPAvatarPhotoActionSheet presentFrom:self subject:PPAvatarPhotoSubjectUser
                             previewImage:self.pendingAvatarImage ?: self.avatarIMV.image
                          placeholderName:self.draftUserName ?: @""
                                 hasPhoto:self.pendingAvatarImage != nil];
}

- (void)pp_chooseUserAvatar
{
    NSUInteger selection = self.avatarSelectionID;
    NSURL *url = self.pendingAvatarImage ? self.pendingPresetURL : [self pp_storedAvatarURL];
    __weak typeof(self) weakSelf = self;
    [PPUserAvatarPickerController presentFrom:self currentURL:url preview:self.avatarIMV.image
                                   completion:^(UIImage *image, NSURL *presetURL) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self.viewIfLoaded.window || ![self pp_canChooseAvatarPhoto] ||
            selection != self.avatarSelectionID) return;
        [self pp_stageAvatar:image presetURL:presetURL];
    }];
}

// Setup owns only an unsaved choice. Discarding it must never delete an
// existing account photo or write to Firebase.
- (void)pp_confirmAvatarRemoval
{
    if (!self.pendingAvatarImage || ![self pp_canChooseAvatarPhoto]) return;
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:kLang(@"profile_photo_remove")
        message:kLang(@"profile_photo_discard_confirm") preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:kLang(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [confirm addAction:[UIAlertAction actionWithTitle:kLang(@"profile_photo_remove")
        style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
            weakSelf.pendingPresetURL = nil;
            weakSelf.pendingAvatarImage = nil;
            [weakSelf pp_refreshAvatarImageView];
        }]];
    [self presentViewController:confirm animated:YES completion:nil];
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
        NSUInteger selection = self.avatarSelectionID;
        [provider loadObjectOfClass:UIImage.class completionHandler:^(__kindof id<NSItemProviderReading> object, NSError *error) {
            PPCompleteProfileDispatchMain(^{
                __strong typeof(weakSelf) self = weakSelf;
                if (selection != self.avatarSelectionID || ![self pp_canChooseAvatarPhoto]) return;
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
    [self pp_stageAvatar:image presetURL:nil];
    [cropViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)pp_stageAvatar:(UIImage *)image presetURL:(nullable NSURL *)presetURL
{
    if (![self pp_isRenderableAvatarImage:image]) {
        return;
    }

    if (![self pp_canChooseAvatarPhoto]) return;
    [self.avatarIMV cancelCurrentImageRequest];
    self.pendingPresetURL = presetURL;
    self.pendingAvatarImage = image;
    [UIView transitionWithView:self.avatarIMV
                      duration:(UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.28)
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
    if (self.didAnimateIntro || !self.tableView || !self.profileSaveFooter || !self.view.window) {
        return;
    }
    self.didAnimateIntro = YES;

    [PPAuthScaffoldView animateEntranceForViews:@[
        self.tableView,
        self.profileSaveFooter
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
