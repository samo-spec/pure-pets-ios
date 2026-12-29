//
//  ProfileVC.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 06/08/2024.
//

#import "ProfileVC.h"
#import "PPAuthScaffoldView.h"
#import "PPAvatarPhotoActionSheet.h"
#import "PPVerificationCodeViewController.h"
#import "PPSelectOptionViewController.h"
#import "SettingVC.h"
#import "PPPetProfilesViewController.h"
#import "UIImageView+YYWebImage.h"
#import "PPRootTabBarController.h"
#import "PPFirebaseSessionBridge.h"
#import <Pure_Pets-Swift.h>

#import "PPProfilePortraitViews.h"
#import "PPProfileDraftSheet.h"
#import "PPFormEngine.h"
#import "CitiesManager.h"

#define PPDispatchMain(block) dispatch_async(dispatch_get_main_queue(), block)

@import FirebaseAuth;
@import FirebaseStorage;
@import PhotosUI;

// The profile hides the root dock and is pinned to the safe area.
static CGFloat PPProfileBottomBarClearance(void) {
    return 16.0;
}

@interface ProfileVC ()<UITableViewDelegate, UITableViewDataSource, AddressFormVCDelegate, TOCropViewControllerDelegate, PPAvatarPhotoActionDelegate>
- (void)pp_scrollToProfileSection:(NSInteger)section;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) NSDictionary<NSString *, PPFormFieldConfig *> *draftFields;
@property (nonatomic, strong) NSUndoManager *profileUndo;
@property (nonatomic, strong) NSObject *photoUndoTarget;
@property (nonatomic, strong) CountryCodeModel *baselineCountry;
@property (nonatomic, copy) NSString *profileOwnerID;
@property (nonatomic, assign) NSInteger petProfilesCount;
@property (nonatomic, strong) NSArray<PPAddressModel *> *addresses;
@property (nonatomic, strong) id<FIRListenerRegistration> addressListener;
@property (nonatomic, strong) NSMutableArray<CountryCodeModel *> *contriesArray;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *formDataArray;
@property (nonatomic, strong) CountryCodeModel *selectedCountry;
@property (nonatomic, assign) BOOL profileCountryConfirmed;

@property (nonatomic, copy) NSString *draftUserName;
@property (nonatomic, copy) NSString *draftFirstName;
@property (nonatomic, copy) NSString *draftLastName;
@property (nonatomic, copy) NSString *draftUserEmail;
@property (nonatomic, copy) NSString *pendingVerificationEmail;
@property (nonatomic, copy) NSString *pendingVerificationUID;
@property (nonatomic, copy) NSString *draftUserAbout;
@property (nonatomic, copy) NSString *draftMobileLocal;

@property (nonatomic, assign) BOOL showingSave;
@property (nonatomic, assign) BOOL isSavingProfile;
@property (nonatomic, assign) BOOL suppressEditTracking;
@property (nonatomic, copy) NSDictionary<NSString *, id> *profileDraftBaseline;

@property (nonatomic, strong) UIView *headerRoot;
@property (nonatomic, strong) UIControl *nameAction;
@property (nonatomic, strong) UILabel *headerNameLabel;
@property (nonatomic, strong) UILabel *headerDraftStatusLabel;
@property (nonatomic, strong) UIStackView *profileWorkspaceShortcuts;
@property (nonatomic, strong) UIView *shortcutDivider;
@property (nonatomic, strong) PPProfileShortcut *profileAddressesShortcut;
@property (nonatomic, strong) PPProfileShortcut *profilePetsShortcut;
@property (nonatomic, strong) UIView *draftBar;
@property (nonatomic, strong) UIStackView *draftActions;
@property (nonatomic, strong) UIControl *reviewAction;
@property (nonatomic, strong) UILabel *reviewSummary;
@property (nonatomic, strong) NSLayoutConstraint *saveWidth;
@property (nonatomic, strong) NSLayoutConstraint *tableAboveDraftBar;
@property (nonatomic, strong) NSLayoutConstraint *tableAtSafeBottom;
@property (nonatomic, assign) BOOL didLoadPetCount;
@property (nonatomic, strong) UIButton *profileSaveAction;
@property (nonatomic, strong) RoundedImageViewWithShadow *avatarIMV;
// Only a received catalog URL bypasses the personal-image upload at Save.
@property (nonatomic, copy, nullable) NSURL *pendingPresetURL;
@property (nonatomic, copy, nullable) NSString *pendingAvatarOwnerID;
@property (nonatomic, strong) UIButton *addPhotoBtn;
@property (nonatomic, strong, nullable) UIImage *pendingAvatarImage;
@property (nonatomic, assign) NSUInteger avatarSelectionID;
@end

@implementation ProfileVC

#pragma mark - Lifecycle

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    if (self) {
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) {
        self.hidesBottomBarWhenPushed = YES;
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.hidesBottomBarWhenPushed = YES;

    self.formDataArray = [NSMutableDictionary dictionary];
    self.profileOwnerID = [PPCurrentUser.ID copy];
    self.profileUndo = [NSUndoManager new];
    self.profileUndo.groupsByEvent = NO;
    self.profileUndo.levelsOfUndo = 12;
    self.photoUndoTarget = [NSObject new];
    self.view.backgroundColor = AppBackgroundClr;
    self.view.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    self.addresses = PPCurrentUser.Addresses ?: @[];
    self.suppressEditTracking = YES;

    [self pp_prepareDraftState];
    [self pp_rebuildFormEngineFields];
    [self pp_buildTableView];
    [self setupHeaderUI];
    [self pp_buildDraftBar];
    [self pp_refreshProfileHeaderContent];
    [self listenToAddresses];
    [self pp_captureProfileDraftBaseline];
    self.showingSave = NO;
    self.suppressEditTracking = NO;
    [self pp_refreshDraftBar];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    if ([self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(PPRootTabBarController *)self.tabBarController setPremiumTabDockViewHidden:YES animation:animated];
    }
    self.view.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    self.tableView.semanticContentAttribute = PPProfileCurrentSemanticAttribute();

    if (!UserManager.sharedManager.isUserLoggedIn || ![self.profileOwnerID isEqualToString:PPCurrentUser.ID]) {
        [UserManager showPromptOnTopController];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.navigationController) {
                [self.navigationController popViewControllerAnimated:YES];
            } else {
                [self dismissViewControllerAnimated:YES completion:nil];
            }
        });
        return;
    }

    [self BellowIos26Buttons];
    [self pp_refreshAvatarImageView];
    [self.tableView reloadData];

    __weak typeof(self) weakSelf = self;
    [[UserManager sharedManager] fetchPetProfilesForCurrentUserWithCompletion:^(NSArray<PPPetProfile *> * _Nullable pets, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![weakSelf.profileOwnerID isEqualToString:PPCurrentUser.ID]) return;
            if (!error) {
                weakSelf.petProfilesCount = pets.count;
                weakSelf.didLoadPetCount = YES;
            }
            if (weakSelf.isViewLoaded) {
                [weakSelf pp_refreshProfileWorkspaceShortcuts];
                [weakSelf.tableView reloadData];
            }
        });
    }];

}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];

    if (self.shouldFocusCountryField) {
        self.shouldFocusCountryField = NO;
        [self.tableView layoutIfNeeded];
        [self pp_scrollToProfileSection:PPProfileSectionDetails];
        [self pp_presentCountryPicker];
    }

    if (self.shouldFocusSavedAddressesSection) {
        self.shouldFocusSavedAddressesSection = NO;
        [self.tableView layoutIfNeeded];
        [self pp_scrollToProfileSection:PPProfileSectionAddresses];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [PPHUD dismiss];
    if ((self.isMovingFromParentViewController || self.isBeingDismissed) &&
        [self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(PPRootTabBarController *)self.tabBarController setPremiumTabDockViewHidden:NO animation:animated];
    }
}

- (BOOL)pp_stackForWidth:(CGFloat)width
{
    UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory;
    return width < 360 || UIContentSizeCategoryIsAccessibilityCategory(category) ||
        UIContentSizeCategoryCompareToCategory(category, UIContentSizeCategoryExtraExtraLarge) != NSOrderedAscending;
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width <= 0 || !self.headerRoot) return;
    BOOL stacked = [self pp_stackForWidth:width];
    UILayoutConstraintAxis axis = stacked ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    if (self.profileWorkspaceShortcuts.axis != axis) {
        self.profileWorkspaceShortcuts.axis = axis;
        self.profileWorkspaceShortcuts.alignment = stacked ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
        self.profileWorkspaceShortcuts.distribution = stacked ? UIStackViewDistributionFill : UIStackViewDistributionFillEqually;
        self.profileWorkspaceShortcuts.spacing = stacked ? 8 : 20;
        self.shortcutDivider.hidden = stacked;
        self.saveWidth.active = NO;
        self.draftActions.axis = axis;
        self.draftActions.alignment = stacked ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
        self.draftActions.spacing = stacked ? 6 : 16;
        self.saveWidth.active = !stacked;
        self.reviewSummary.hidden = stacked;
    }
    CGSize fit = [self.headerRoot systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                               withHorizontalFittingPriority:UILayoutPriorityRequired
                                     verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGRect frame = self.headerRoot.frame;
    if (fabs(CGRectGetWidth(frame) - width) > 0.5 || fabs(CGRectGetHeight(frame) - ceil(fit.height)) > 0.5) {
        frame.size = CGSizeMake(width, ceil(fit.height));
        self.headerRoot.frame = frame;
        self.tableView.tableHeaderView = self.headerRoot;
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous
{
    [super traitCollectionDidChange:previous];
    if (self.isViewLoaded && ![previous.preferredContentSizeCategory isEqual:self.traitCollection.preferredContentSizeCategory]) {
        [self pp_refreshProfileWorkspaceShortcuts];
        [self.tableView reloadData];
        [self.view setNeedsLayout];
    }
}

- (void)dealloc
{
    [self.addressListener remove];
    self.addressListener = nil;
}

#pragma mark - Motion

- (BOOL)pp_profileReduceMotionEnabled
{
    return UIAccessibilityIsReduceMotionEnabled();
}

#pragma mark - Profile list

- (void)pp_buildTableView
{
    UITableView *tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    tableView.translatesAutoresizingMaskIntoConstraints = NO;
    tableView.delegate = self;
    tableView.dataSource = self;
    tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    tableView.showsVerticalScrollIndicator = YES;
    tableView.showsHorizontalScrollIndicator = NO;
    tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    tableView.rowHeight = UITableViewAutomaticDimension;
    tableView.estimatedRowHeight = 84.0;
    tableView.backgroundColor = UIColor.clearColor;
    tableView.alwaysBounceVertical = YES;
    tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    tableView.contentInset = UIEdgeInsetsMake(0, 0, PPProfileBottomBarClearance(), 0);
    tableView.verticalScrollIndicatorInsets = tableView.contentInset;
    tableView.sectionHeaderTopPadding = 0;
    tableView.estimatedSectionHeaderHeight = 54;
    [tableView registerClass:PPProfilePortraitCell.class forCellReuseIdentifier:@"profile.row"];

    UIView *linen = [UIView new];
    linen.backgroundColor = PPStitchedHero.linen;
    linen.translatesAutoresizingMaskIntoConstraints = NO;
    linen.userInteractionEnabled = NO;
    [self.view addSubview:linen];
    [self.view addSubview:tableView];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    self.tableAtSafeBottom = [tableView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor];
    [NSLayoutConstraint activateConstraints:@[
        [linen.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [linen.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [linen.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [linen.bottomAnchor constraintEqualToAnchor:safe.topAnchor],
        [tableView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [tableView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [tableView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        self.tableAtSafeBottom
    ]];
    self.tableView = tableView;
}

#pragma mark - Field editors

- (UIColor *)pp_profileFieldSurfaceColor
{
    return [UIColor ppSurface];
}

- (PPFormStyle *)pp_profileFormStyle
{
    PPFormStyle *style = [PPFormStyle defaultStyle];
    // One surface per editable field. Keep the non-grouped error layout.
    style.groupedMode = NO;
    style.hideAccentStrip = YES;
    style.cardBackgroundColor = UIColor.clearColor;
    style.cardBorderColor = UIColor.clearColor;
    style.cardBorderWidth = 0.0;
    style.fieldBackgroundColor = [self pp_profileFieldSurfaceColor];
    style.fieldBorderColor = [UIColor ppSurfaceBorder];
    style.fieldBorderWidth = 1.0 / UIScreen.mainScreen.scale;
    style.accentColor = AppPrimaryClr;
    style.primaryTextColor = AppPrimaryTextClr ?: UIColor.labelColor;
    style.secondaryTextColor = UIColor.secondaryLabelColor;
    style.titleFont = [GM boldFontWithSize:PPFontSubheadline];
    style.inputFont = [GM MidFontWithSize:PPFontBody];
    style.placeholderFont = [GM MidFontWithSize:PPFontBody];
    style.errorFont = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote]
                       scaledFontForFont:[GM MidFontWithSize:PPFontFootnote]];
    style.fieldCornerRadius = 12;
    style.fieldLeading = 0;
    style.fieldTrailing = 0;
    style.accentTop = 2;
    style.titleToFieldSpacing = 6;
    style.fieldHorizontalInset = 14;
    style.fieldTopInset = 10;
    style.fieldBottomInset = 10;
    style.rowBottomInset = 3;
    style.errorTopSpacing = 4;
    style.stackSpacing = 10;
    style.minimumSingleLineFieldHeight = 48;
    style.minimumTextViewFieldHeight = 84.0;
    style.shadowOpacity = 0.0;
    style.shadowRadius = 0.0;
    style.shadowOffset = CGSizeZero;
    return style;
}

- (void)pp_rebuildFormEngineFields
{
    __weak typeof(self) weakSelf = self;

    // --- User Details Form ---
    PPFormFieldConfig *username = [PPFormFieldConfig fieldWithIdentifier:@"username"
                                                                   title:kLang(@"profile_portrait_display")
                                                             placeholder:kLang(@"profile_portrait_display")
                                                               inputType:PPFormInputTypeText];
    username.value = self.draftUserName ?: @"";
    username.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftUserName = value ?: @"";
        [self setformDataArray:value forKey:@"UserName"];
    };

    PPFormFieldConfig *firstname = [PPFormFieldConfig fieldWithIdentifier:@"firstname"
                                                                    title:kLang(@"profile_portrait_first")
                                                              placeholder:kLang(@"Enter_First_Name")
                                                                inputType:PPFormInputTypeText];
    firstname.value = self.draftFirstName ?: @"";
    firstname.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftFirstName = value ?: @"";
        [self setformDataArray:value forKey:@"firstName"];
    };

    PPFormFieldConfig *lastname = [PPFormFieldConfig fieldWithIdentifier:@"lastname"
                                                                   title:kLang(@"profile_portrait_last")
                                                             placeholder:kLang(@"Enter_Last_Name")
                                                               inputType:PPFormInputTypeText];
    lastname.value = self.draftLastName ?: @"";
    lastname.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftLastName = value ?: @"";
        [self setformDataArray:value forKey:@"LastName"];
    };

    NSString *countryName = self.profileCountryConfirmed ? [self pp_trimmedString:self.selectedCountry.country] : @"";
    PPFormFieldConfig *country = [PPFormFieldConfig fieldWithIdentifier:@"country"
                                                                  title:kLang(@"profile_overview_country")
                                                            placeholder:kLang(@"TapToSelect")
                                                              inputType:PPFormInputTypePicker];
    country.value = countryName;
    // --- Contact Details Form ---
    PPFormFieldConfig *mobile = [PPFormFieldConfig fieldWithIdentifier:@"mobile"
                                                                 title:kLang(@"profile_portrait_mobile")
                                                           placeholder:kLang(@"profile_portrait_mobile")
                                                             inputType:PPFormInputTypePhone];
    mobile.value = self.draftMobileLocal ?: @"";
    mobile.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftMobileLocal = value ?: @"";
        NSString *countryCode = [self pp_trimmedString:self.selectedCountry.phoneCode];
        NSString *localNumber = [self pp_trimmedString:value];
        NSString *combined = [self pp_normalizedE164FromInput:localNumber dialCode:countryCode];
        NSString *original = [self pp_normalizedE164FromInput:self.profileDraftBaseline[@"mobileLocal"]
                                                    dialCode:self.baselineCountry.phoneCode];
        BOOL changed = combined.length && ![combined isEqualToString:original];
        [self setformDataArray:changed ? combined : nil forKey:@"MobileNo"];
        [self setformDataArray:changed ? localNumber : nil forKey:kMobileNoRow];
    };

    PPFormFieldConfig *email = [PPFormFieldConfig fieldWithIdentifier:@"email"
                                                                title:kLang(@"profile_portrait_email")
                                                          placeholder:kLang(@"profile_portrait_email")
                                                            inputType:PPFormInputTypeText];
    email.keyboardType = UIKeyboardTypeEmailAddress;
    email.value = self.draftUserEmail ?: @"";
    email.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftUserEmail = value ?: @"";
        [self setformDataArray:value forKey:@"UserEmail"];
    };

    PPFormFieldConfig *about = [PPFormFieldConfig fieldWithIdentifier:@"about"
                                                                title:kLang(@"profile_portrait_bio")
                                                          placeholder:kLang(@"profile_portrait_bio")
                                                            inputType:PPFormInputTypeTextView];
    about.value = self.draftUserAbout ?: @"";
    about.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftUserAbout = value ?: @"";
        [self setformDataArray:value forKey:@"UserAbout"];
    };

    self.draftFields = @{@"userName": username, @"firstName": firstname, @"lastName": lastname,
                         @"countryID": country, @"mobileLocal": mobile, @"userEmail": email, @"userAbout": about};
}

- (void)pp_applyProfileFieldAccessibility:(PPFormFieldRowView *)row field:(PPFormFieldConfig *)field
{
    row.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[GM boldFontWithSize:PPFontSubheadline]];
    row.titleLabel.adjustsFontForContentSizeCategory = YES;
    row.titleLabel.numberOfLines = 0;
    row.titleLabel.adjustsFontSizeToFitWidth = NO;
    row.textField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM MidFontWithSize:PPFontBody]];
    row.textField.adjustsFontForContentSizeCategory = YES;
    row.textField.accessibilityLabel = field.title;
    row.textField.returnKeyType = UIReturnKeyDone;
    row.textView.font = row.textField.font ?: [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM MidFontWithSize:PPFontBody]];
    row.textView.adjustsFontForContentSizeCategory = YES;
    row.textView.textAlignment = Language.alignmentForCurrentLanguage;
    row.textView.accessibilityLabel = field.title;
    if ([field.identifier isEqual:@"email"] || [field.identifier isEqual:@"mobile"]) {
        row.textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        row.textField.autocorrectionType = UITextAutocorrectionTypeNo;
        row.textField.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
        row.textField.textAlignment = NSTextAlignmentLeft;
        row.textField.textContentType = [field.identifier isEqual:@"email"] ? UITextContentTypeEmailAddress : UITextContentTypeTelephoneNumber;
    } else if ([field.identifier isEqual:@"firstname"]) {
        row.textField.textContentType = UITextContentTypeGivenName;
    } else if ([field.identifier isEqual:@"lastname"]) {
        row.textField.textContentType = UITextContentTypeFamilyName;
    }
}

- (void)pp_editDisplayName
{
    [self pp_editField:@"userName" error:nil];
}

- (NSString *)pp_errorForValue:(NSString *)value key:(NSString *)key
{
    NSString *next = [self pp_trimmedString:value];
    if ([key isEqual:@"userName"] && !next.length && ![self pp_trimmedString:self.draftFirstName].length &&
        ![self pp_trimmedString:self.draftLastName].length) {
        return kLang(@"profile_portrait_invalid_name");
    }
    if ([key isEqual:@"userEmail"] && ![self pp_isValidEmail:next]) return kLang(@"profile_portrait_invalid_email");
    if ([key isEqual:@"mobileLocal"] && next.length) {
        NSMutableCharacterSet *allowed = [NSCharacterSet.decimalDigitCharacterSet mutableCopy];
        [allowed addCharactersInString:@" .()-"];
        NSString *body = [next hasPrefix:@"+"] ? [next substringFromIndex:1] : next;
        NSString *number = [self pp_normalizedE164FromInput:next dialCode:self.selectedCountry.phoneCode];
        if ([body rangeOfCharacterFromSet:allowed.invertedSet].location != NSNotFound ||
            number.length < 9 || number.length > 16) return kLang(@"profile_portrait_invalid_phone");
    }
    return nil;
}

- (NSString *)pp_helpForKey:(NSString *)key
{
    if ([key isEqual:@"userName"]) return kLang(@"profile_portrait_name_help");
    if ([key isEqual:@"userEmail"]) return kLang(@"profile_portrait_email_help");
    if ([key isEqual:@"mobileLocal"]) return kLang(@"profile_portrait_phone_help");
    return nil;
}

- (void)pp_editField:(NSString *)key error:(NSString *)error
{
    if (self.presentedViewController || self.isSavingProfile) return;
    if ([key isEqual:@"countryID"]) {
        [self pp_presentCountryPicker];
        return;
    }
    PPFormFieldConfig *field = self.draftFields[key];
    if (!field.textChangeBlock) return;

    // Isolate the input from the profile draft until Done. Interactive dismissal
    // or Close therefore leaves all previously accepted edits intact.
    PPFormFieldConfig *input = [field copy];
    input.textChangeBlock = nil;
    if (input.inputType == PPFormInputTypeTextView) input.placeholder = @"";
    PPFormStyle *style = [self pp_profileFormStyle];
    style.minimumTextViewFieldHeight = 126;
    PPFormFieldRowView *row = [[PPFormFieldRowView alloc] initWithConfig:input style:style];
    [self pp_applyProfileFieldAccessibility:row field:field];
    if (error.length) [row setErrorText:error];
    __weak typeof(self) weakSelf = self;
    PPProfileDraftSheet *sheet = [[PPProfileDraftSheet alloc] initWithTitle:kLang(@"profile_portrait_edit")
        primaryTitle:kLang(@"Done") action:^{
            [weakSelf pp_acceptValue:row.value forKey:key];
        }];
    sheet.canConfirm = ^BOOL{
        NSString *message = [weakSelf pp_errorForValue:row.value key:key];
        if (!message.length) return YES;
        [row setErrorText:message];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
        return NO;
    };
    sheet.initialInput = (UIView *)row.textField ?: row.textView;
    row.externalTextFieldDelegate = sheet;
    UILabel *preview = nil;
    if ([key isEqual:@"userName"]) {
        UIImageView *photo = [[UIImageView alloc] initWithImage:self.avatarIMV.imageView.image];
        photo.layer.cornerRadius = 22;
        photo.clipsToBounds = YES;
        photo.contentMode = UIViewContentModeScaleAspectFill;
        [photo.widthAnchor constraintEqualToConstant:44].active = YES;
        [photo.heightAnchor constraintEqualToConstant:44].active = YES;
        preview = PPPortraitLabel(21, YES, UIFontTextStyleTitle2);
        preview.text = self.headerNameLabel.text;
        [sheet.body addArrangedSubview:PPPortraitStack(@[photo, preview], UILayoutConstraintAxisHorizontal, 12)];
    }
    row.textChangeHandler = ^(PPFormFieldRowView *changed, NSString *value) {
        [changed clearError];
        if (!preview) return;
        NSMutableDictionary *snapshot = [[weakSelf pp_profileDraftSnapshot] mutableCopy];
        snapshot[@"userName"] = [weakSelf pp_trimmedString:value];
        NSString *displayName = [weakSelf pp_displayNameForSnapshot:snapshot];
        preview.text = displayName.length ? displayName : kLang(@"profile_portrait_add_name");
    };
    [sheet.body addArrangedSubview:row];
    NSString *hint = [self pp_helpForKey:key];
    if (hint.length) {
        UILabel *help = PPPortraitLabel(15, NO, UIFontTextStyleSubheadline);
        help.text = hint;
        [sheet.body addArrangedSubview:help];
    }
    [sheet presentFrom:self];
    if (error.length) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, error);
}

- (void)pp_acceptValue:(NSString *)value forKey:(NSString *)key
{
    PPFormFieldConfig *field = self.draftFields[key];
    NSString *next = [self pp_trimmedString:value];
    NSString *previous = field.value ?: @"";
    if (!field.textChangeBlock || [previous isEqualToString:next] || self.isSavingProfile) return;
    // The save pipeline preserves an existing login contact when given an empty
    // string. Do not advertise an account removal in the change comparison.
    if (!next.length && ([key isEqual:@"userEmail"] || [key isEqual:@"mobileLocal"])) {
        next = self.profileDraftBaseline[key] ?: @"";
        if ([key isEqual:@"mobileLocal"] && ![self.baselineCountry.phoneCode isEqualToString:self.selectedCountry.phoneCode]) {
            next = [self pp_normalizedE164FromInput:next dialCode:self.baselineCountry.phoneCode];
        }
        if ([previous isEqualToString:next]) return;
    }
    [self pp_recordUndo:^(ProfileVC *profile) {
        PPFormFieldConfig *prior = profile.draftFields[key];
        if (prior.textChangeBlock) prior.textChangeBlock(prior, previous);
    }];
    field.textChangeBlock(field, next);
    [self pp_rebuildFormEngineFields];
    [self pp_refreshProfileHeaderContent];
    [self.tableView reloadData];
    [self markFormAsEdited];
}

- (void)pp_prepareDraftState
{
    self.contriesArray = [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]];
    self.selectedCountry = [self pp_resolvedSelectedCountry];
    self.profileCountryConfirmed = PPCurrentUser.CountryID > 0 && self.selectedCountry.ID == PPCurrentUser.CountryID;
    [self pp_loadDraftValuesFromUser:PPCurrentUser];
    [self setformDataArray:@(self.selectedCountry.ID) forKey:@"CountryID"];
}

- (CountryCodeModel *)pp_resolvedSelectedCountry
{
    NSInteger selectedCountryID = PPCurrentUser.CountryID;
    CountryCodeModel *countryByID = selectedCountryID > 0
        ? [[self.contriesArray filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF.ID == %ld", selectedCountryID]] firstObject]
        : nil;
    CountryCodeModel *countryByMobile = [self pp_countryFromStoredMobileNumber:PPCurrentUser.MobileNo];
    NSString *carrierISO = [self pp_trimmedString:[GM getCurrentCountryFromCarrier]];
    CountryCodeModel *countryByCarrier = carrierISO.length > 0 ? [self pp_countryWithISOCode:carrierISO] : nil;
    NSString *currentISO = [self pp_trimmedString:CitiesManager.shared.CurrentCountry.iso];
    CountryCodeModel *countryByCurrent = currentISO.length > 0 ? [self pp_countryWithISOCode:currentISO] : nil;
    NSString *localeISO = [self pp_trimmedString:[[NSLocale currentLocale] objectForKey:NSLocaleCountryCode]];
    CountryCodeModel *countryByLocale = localeISO.length > 0 ? [self pp_countryWithISOCode:localeISO] : nil;

    CountryCodeModel *resolved = countryByID ?: countryByMobile ?: countryByCarrier ?: countryByCurrent ?: countryByLocale ?: [self pp_qatarCountry];
    return resolved ?: [self pp_qatarCountry];
}

- (void)pp_loadDraftValuesFromUser:(UserModel *)user
{
    self.draftUserName = [self pp_trimmedString:user.UserName];
    self.draftFirstName = [self pp_trimmedString:user.FirstName];
    self.draftLastName = [self pp_trimmedString:user.LastName];
    self.draftUserEmail = [self pp_trimmedString:[FIRAuth auth].currentUser.email];
    self.draftUserAbout = [self pp_trimmedString:user.UserAbout];

    NSString *storedMobile = [self pp_trimmedString:user.MobileNo];
    if (storedMobile.length > 0 && self.selectedCountry.phoneCode.length > 0) {
        self.draftMobileLocal = [self pp_localPhonePartFromE164:storedMobile dialCode:self.selectedCountry.phoneCode];
    } else {
        self.draftMobileLocal = storedMobile ?: @"";
    }
}

- (void)pp_syncDraftStateFromCurrentUser
{
    self.suppressEditTracking = YES;
    self.selectedCountry = [self pp_resolvedSelectedCountry];
    self.profileCountryConfirmed = PPCurrentUser.CountryID > 0 && self.selectedCountry.ID == PPCurrentUser.CountryID;
    [self pp_loadDraftValuesFromUser:PPCurrentUser];
    [self pp_rebuildFormEngineFields];
    [self.formDataArray removeAllObjects];
    [self setformDataArray:@(self.selectedCountry.ID) forKey:@"CountryID"];
    [self pp_captureProfileDraftBaseline];
    self.pendingAvatarImage = nil;
    self.pendingPresetURL = nil;
    self.pendingAvatarOwnerID = nil;
    self.suppressEditTracking = NO;
    [self pp_refreshAvatarImageView];
    [self.tableView reloadData];
    [self pp_refreshProfileHeaderContent];
    [self pp_refreshDraftBar];
}

- (NSString *)pp_avatarPlaceholderDisplayName
{
    NSString *userName = [self pp_trimmedString:self.draftUserName];
    if (userName.length > 0) return userName;
    userName = [self pp_trimmedString:PPCurrentUser.UserName];
    if (userName.length > 0) return userName;
    NSString *firstName = [self pp_trimmedString:self.draftFirstName];
    if (firstName.length > 0) return firstName;
    return [self pp_trimmedString:PPCurrentUser.FirstName] ?: @"";
}

- (NSURL *)pp_storedAvatarURL
{
    NSURL *url = PPCurrentUser.UserImageUrl;
    if (url.absoluteString.length) return url;
    FIRUser *account = [FIRAuth auth].currentUser;
    return [account.uid isEqualToString:PPCurrentUser.ID] ? account.photoURL : nil;
}

- (void)pp_refreshAvatarImageView
{
    UIImageView *view = self.avatarIMV.imageView;
    [self.avatarIMV.imageView cancelCurrentImageRequest];
    if ([self pp_isRenderableAvatarImage:self.pendingAvatarImage]) {
        view.image = self.pendingAvatarImage;
        return;
    }
    UIImage *fallback = [UIImage imageNamed:@"UserAvatarBerry"];
    view.image = fallback;
    NSURL *avatarURL = [self pp_storedAvatarURL];
    if (!avatarURL.absoluteString.length) return;
    [view setImageWithURL:avatarURL
              placeholder:fallback
                  options:(UIAccessibilityIsReduceMotionEnabled() ? 0 : YYWebImageOptionSetImageWithFadeAnimation)
                 progress:nil
                transform:nil
               completion:nil];
}

#pragma mark - Draft / Dirty State

- (NSDictionary<NSString *, id> *)pp_profileDraftSnapshot
{
    CountryCodeModel *country = self.selectedCountry ?: [self pp_qatarCountry];
    return @{
        @"firstName": [self pp_trimmedString:self.draftFirstName] ?: @"",
        @"lastName": [self pp_trimmedString:self.draftLastName] ?: @"",
        @"userName": [self pp_trimmedString:self.draftUserName] ?: @"",
        @"userEmail": [[self pp_trimmedString:self.draftUserEmail] lowercaseString] ?: @"",
        @"userAbout": [self pp_trimmedString:self.draftUserAbout] ?: @"",
        @"mobileLocal": [self pp_trimmedString:self.draftMobileLocal] ?: @"",
        @"countryID": @((long)(self.profileCountryConfirmed && country ? country.ID : 0))
    };
}

- (void)pp_captureProfileDraftBaseline
{
    self.profileDraftBaseline = [self pp_profileDraftSnapshot];
    self.baselineCountry = self.selectedCountry;
    [self.profileUndo removeAllActions];
}

#pragma mark - Portrait draft and comparison

- (NSString *)pp_formattedPhone:(NSString *)value country:(CountryCodeModel *)country
{
    if (!value.length) return @"";
    NSString *number = [self pp_normalizedE164FromInput:value dialCode:country.phoneCode];
    if (!number.length) return value;
    NSString *code = [self pp_digitsOnlyString:country.phoneCode];
    NSString *prefix = [@"+" stringByAppendingString:code ?: @""];
    if (!code.length || ![number hasPrefix:prefix] || number.length <= prefix.length) return number;
    NSString *local = [number substringFromIndex:prefix.length];
    if (local.length == 8) {
        local = [NSString stringWithFormat:@"%@ %@", [local substringToIndex:4], [local substringFromIndex:4]];
    }
    return [NSString stringWithFormat:@"%@ %@", prefix, local];
}

- (NSString *)pp_valueForKey:(NSString *)key baseline:(BOOL)baseline
{
    NSDictionary *values = baseline ? self.profileDraftBaseline : [self pp_profileDraftSnapshot];
    CountryCodeModel *country = baseline ? self.baselineCountry : self.selectedCountry;
    if ([key isEqual:@"countryID"]) return [values[key] integerValue] ? country.country ?: @"" : @"";
    if ([key isEqual:@"userName"]) return [self pp_displayNameForSnapshot:values];
    NSString *value = values[key] ?: @"";
    BOOL phone = [key isEqual:@"mobileLocal"];
    if (phone) value = [self pp_formattedPhone:value country:country];
    if (value.length && (phone || [key isEqual:@"userEmail"])) {
        // Keep dial prefixes and Latin contact text together inside an Arabic line.
        return [NSString stringWithFormat:@"\u2066%@\u2069", value];
    }
    return value;
}

- (NSArray<NSString *> *)pp_changedKeys
{
    NSDictionary *draft = [self pp_profileDraftSnapshot];
    NSMutableArray *keys = [NSMutableArray array];
    if (self.pendingAvatarImage) [keys addObject:@"photo"];
    for (NSString *key in @[@"userName", @"firstName", @"lastName", @"countryID", @"mobileLocal", @"userEmail", @"userAbout"]) {
        if ([key isEqual:@"mobileLocal"]) {
            // A residence change alone is never a request to update a login phone.
            if (!self.formDataArray[@"MobileNo"] && !self.formDataArray[kMobileNoRow]) continue;
        } else if ([key isEqual:@"userName"]) {
            if ([[self pp_displayNameForSnapshot:draft] isEqual:[self pp_displayNameForSnapshot:self.profileDraftBaseline]]) continue;
        } else if ([draft[key] isEqual:self.profileDraftBaseline[key]]) {
            continue;
        }
        [keys addObject:key];
    }
    return keys;
}

- (BOOL)pp_hasPendingProfileChanges
{
    return self.pp_changedKeys.count > 0;
}

- (void)pp_recordUndo:(void (^)(ProfileVC *profile))restore
{
    [self.profileUndo beginUndoGrouping];
    [self.profileUndo registerUndoWithTarget:self handler:^(id target) { restore(target); }];
    [self.profileUndo endUndoGrouping];
}

- (void)pp_undoEdit
{
    if (self.isSavingProfile) return;
    if (self.profileUndo.canUndo) {
        [self.profileUndo undo];
    } else if ([self.pp_changedKeys isEqual:@[@"userEmail"]]) {
        // A pending email may be restored by the verification flow after the other changes saved.
        self.draftUserEmail = self.profileDraftBaseline[@"userEmail"] ?: @"";
        [self.formDataArray removeObjectForKey:@"UserEmail"];
    } else {
        return;
    }
    [self pp_rebuildFormEngineFields];
    [self pp_refreshAvatarImageView];
    [self pp_refreshProfileHeaderContent];
    [self.tableView reloadData];
    [self markFormAsEdited];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, kLang(@"profile_portrait_undone"));
}

- (void)pp_reviewChanges
{
    if (self.isSavingProfile || self.presentedViewController || !self.pp_hasPendingProfileChanges) return;
    __weak typeof(self) weakSelf = self;
    PPProfileDraftSheet *sheet = [[PPProfileDraftSheet alloc] initWithTitle:kLang(@"profile_portrait_review")
        primaryTitle:kLang(@"Save") action:^{
            [weakSelf updateUserData];
        }];
    NSArray *keys = self.pp_changedKeys;
    for (NSString *key in keys) {
        if ([key isEqual:@"photo"]) {
            UIImageView *original = [UIImageView new];
            original.image = [UIImage imageNamed:@"UserAvatarBerry"];
            NSURL *url = [self pp_storedAvatarURL];
            if (url) [original setImageWithURL:url placeholder:original.image options:0 progress:nil transform:nil completion:nil];
            [sheet addPhotoFrom:original to:self.pendingAvatarImage edit:^{ [weakSelf didTapAddPhoto]; }];
            continue;
        }
        NSString *before = [self pp_valueForKey:key baseline:YES];
        NSString *after = [self pp_valueForKey:key baseline:NO];
        [sheet addChange:self.draftFields[key].title
                  before:before.length ? before : kLang(@"profile_portrait_empty")
                   after:after.length ? after : kLang(@"profile_portrait_empty")
                    edit:^{ [weakSelf pp_editField:key error:nil]; }];
    }
    for (NSString *contactKey in @[@"mobileLocal", @"userEmail"]) {
        if (![keys containsObject:contactKey]) continue;
        UILabel *help = PPPortraitLabel(15, NO, UIFontTextStyleSubheadline);
        help.text = [self pp_helpForKey:contactKey];
        [sheet.body addArrangedSubview:help];
    }
    if (self.profileUndo.canUndo || [keys isEqual:@[@"userEmail"]]) {
        sheet.undoAction = ^{ [weakSelf pp_undoEdit]; };
    }
    [sheet presentFrom:self];
}

- (void)pp_buildDraftBar
{
    UIView *bar = [UIView new];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.backgroundColor = UIColor.ppElevatedSurface;
    bar.hidden = YES;
    [self.view addSubview:bar];
    self.draftBar = bar;

    UIControl *review = [UIControl new];
    review.accessibilityIdentifier = @"profile.review";
    review.accessibilityLabel = kLang(@"profile_portrait_review");
    review.accessibilityTraits = UIAccessibilityTraitButton;
    review.isAccessibilityElement = YES;
    [review addTarget:self action:@selector(pp_reviewChanges) forControlEvents:UIControlEventTouchUpInside];
    self.reviewAction = review;
    UILabel *title = PPPortraitLabel(16, YES, UIFontTextStyleHeadline);
    title.text = review.accessibilityLabel;
    self.reviewSummary = PPPortraitLabel(14, NO, UIFontTextStyleFootnote);
    self.reviewSummary.numberOfLines = 1;
    self.reviewSummary.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.reviewSummary setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *labels = PPPortraitStack(@[title, self.reviewSummary], UILayoutConstraintAxisVertical, 2);
    UIImageView *arrow = PPPortraitSymbol(Language.isRTL ? @"chevron.left" : @"chevron.right", 13, UIColor.ppTextSecondary);
    UIStackView *line = PPPortraitStack(@[labels, arrow], UILayoutConstraintAxisHorizontal, 8);
    line.userInteractionEnabled = NO;
    [review addSubview:line];

    UIButton *saveButton = PPPortraitPrimaryButton(kLang(@"Save"));
    [saveButton addTarget:self action:@selector(updateUserData) forControlEvents:UIControlEventTouchUpInside];
    saveButton.accessibilityIdentifier = @"profile.save";
    self.profileSaveAction = saveButton;
    UIStackView *actions = PPPortraitStack(@[review, saveButton], UILayoutConstraintAxisHorizontal, 16);
    self.draftActions = actions;
    [bar addSubview:actions];
    self.saveWidth = [saveButton.widthAnchor constraintEqualToAnchor:actions.widthAnchor multiplier:0.34];
    self.saveWidth.active = YES;
    UIView *lineView = [UIView new];
    lineView.backgroundColor = UIColor.ppSeparator;
    lineView.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:lineView];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bar.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [lineView.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [lineView.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [lineView.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor],
        [lineView.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale],
        [actions.topAnchor constraintEqualToAnchor:bar.topAnchor constant:10],
        [actions.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],
        [actions.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [actions.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
        [line.leadingAnchor constraintEqualToAnchor:review.leadingAnchor],
        [line.trailingAnchor constraintEqualToAnchor:review.trailingAnchor],
        [line.centerYAnchor constraintEqualToAnchor:review.centerYAnchor],
        [line.heightAnchor constraintLessThanOrEqualToAnchor:review.heightAnchor],
        [review.heightAnchor constraintGreaterThanOrEqualToConstant:44]
    ]];
    self.tableAboveDraftBar = [self.tableView.bottomAnchor constraintEqualToAnchor:bar.topAnchor];
}

- (void)pp_refreshDraftBar
{
    NSArray<NSString *> *keys = self.pp_changedKeys;
    BOOL hasChanges = keys.count > 0;
    self.showingSave = hasChanges;
    if (!hasChanges) [self.profileUndo removeAllActions];
    NSString *statusKey = hasChanges ? @"profile_portrait_unsaved" : @"profile_portrait_hint";
    if (self.pendingPresetURL) statusKey = @"profile_avatar_draft_hint";
    self.headerDraftStatusLabel.text = kLang(self.isSavingProfile ? @"Saving" : statusKey);
    self.headerDraftStatusLabel.accessibilityHint = self.isSavingProfile ? nil :
        kLang(hasChanges ? @"profile_workspace_unsaved" : @"profile_workspace_no_changes");
    self.headerDraftStatusLabel.textColor = hasChanges ? PPPortraitInk() : UIColor.ppTextSecondary;
    self.draftBar.hidden = !hasChanges;
    NSLayoutConstraint *active = hasChanges ? self.tableAboveDraftBar : self.tableAtSafeBottom;
    NSLayoutConstraint *inactive = hasChanges ? self.tableAtSafeBottom : self.tableAboveDraftBar;
    inactive.active = NO;
    active.active = YES;
    self.profileSaveAction.enabled = hasChanges && !self.isSavingProfile;
    self.reviewAction.enabled = self.profileSaveAction.enabled;
    self.draftBar.alpha = self.isSavingProfile ? 0.7 : 1;
    [self.profileSaveAction setTitle:kLang(self.isSavingProfile ? @"Saving" : @"Save") forState:UIControlStateNormal];
    NSMutableArray *titles = [NSMutableArray array];
    for (NSString *key in keys) {
        NSString *label = [key isEqual:@"photo"] ? kLang(@"profile_portrait_photo") : self.draftFields[key].title;
        [titles addObject:label];
        if (keys.count == 1 && ![key isEqual:@"photo"]) {
            NSString *value = [self pp_valueForKey:key baseline:NO];
            if (value.length) [titles addObject:value];
        }
    }
    self.reviewSummary.text = [titles componentsJoinedByString:@" · "];
    self.reviewAction.accessibilityValue = self.reviewSummary.text;
    [self.view setNeedsLayout];
}

- (void)markFormAsEdited
{
    if (self.suppressEditTracking) {
        return;
    }
    [self pp_refreshDraftBar];
}

- (void)setformDataArray:(id)obj forKey:(NSString *)key
{
    if (key.length == 0) {
        return;
    }
    if (!self.formDataArray) {
        self.formDataArray = [NSMutableDictionary dictionary];
    }
    if (!obj || obj == [NSNull null]) {
        [self.formDataArray removeObjectForKey:key];
        return;
    }
    if ([obj isKindOfClass:NSString.class]) {
        NSString *trimmed = [(NSString *)obj stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length == 0) {
            [self.formDataArray removeObjectForKey:key];
            return;
        }
        self.formDataArray[key] = trimmed;
        return;
    }
    self.formDataArray[key] = obj;
}

#pragma mark - Nav Bar

- (void)BellowIos26Buttons
{
    self.navigationItem.hidesBackButton = YES;
    self.navigationItem.leftBarButtonItem = nil;
    self.navigationItem.rightBarButtonItem = nil;
    self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"" style:UIBarButtonItemStylePlain target:nil action:nil];
    if (@available(iOS 14.0, *)) {
        self.navigationItem.backButtonTitle = @"";
    }

    [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto button:nil title:kLang(@"profile_portrait_title") showBack:NO];
    UIButton *backButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [backButton setImage:[UIImage systemImageNamed:([Language isRTL] ? @"chevron.right" : @"chevron.left")] forState:UIControlStateNormal];
    [backButton addTarget:self action:@selector(onBack) forControlEvents:UIControlEventTouchUpInside];
    backButton.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:backButton];
    backButton.backgroundColor = UIColor.ppElevatedSurface;
    backButton.layer.cornerRadius = 22;
    backButton.layer.cornerCurve = kCACornerCurveCircular;
    backButton.layer.borderWidth = 0;
    backButton.accessibilityLabel = kLang(@"Back");
    [self pp_navBarAddLeftButton:backButton key:kPPKeyBaseBack];
    [self pp_refreshDraftBar];
}

- (void)pp_setProfileSaving:(BOOL)isSaving
{
    if (isSaving) self.avatarSelectionID++;
    self.isSavingProfile = isSaving;
    self.navigationItem.rightBarButtonItem = nil;
    self.navigationItem.leftBarButtonItem = nil;
    self.tableView.userInteractionEnabled = !isSaving;
    [self pp_refreshDraftBar];
}

#pragma mark - Portrait

- (void)setupHeaderUI
{
    UIView *root = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 300)];
    root.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    self.headerRoot = root;
    UIView *fabric = [PPStitchedHero compactFabricView];
    fabric.translatesAutoresizingMaskIntoConstraints = NO;
    fabric.semanticContentAttribute = root.semanticContentAttribute;
    [root addSubview:fabric];
    // Continue the fabric behind the navigation area during a downward bounce.
    UIView *overscroll = [UIView new];
    overscroll.translatesAutoresizingMaskIntoConstraints = NO;
    overscroll.backgroundColor = PPStitchedHero.linen;
    overscroll.userInteractionEnabled = NO;
    [root addSubview:overscroll];

    PPProfilePortraitArt *art = [[PPProfilePortraitArt alloc] initWithFrame:CGRectZero];
    art.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:art];
    RoundedImageViewWithShadow *avatar = [[RoundedImageViewWithShadow alloc] initWithFrame:CGRectMake(0, 0, 84, 84)];
    avatar.translatesAutoresizingMaskIntoConstraints = NO;
    avatar.layer.shadowOpacity = 0;
    avatar.userInteractionEnabled = YES;
    avatar.isAccessibilityElement = NO;
    [avatar addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(didTapAddPhoto)]];
    [root addSubview:avatar];
    self.avatarIMV = avatar;

    UIButton *photo = [UIButton buttonWithType:UIButtonTypeSystem];
    photo.translatesAutoresizingMaskIntoConstraints = NO;
    photo.accessibilityLabel = kLang(@"profile_photo_actions_title");
    photo.accessibilityIdentifier = @"profile.photo";
    [photo setImage:[UIImage systemImageNamed:@"camera" withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    photo.tintColor = PPPortraitInk();
    UIView *disc = [UIView new];
    disc.translatesAutoresizingMaskIntoConstraints = NO;
    disc.userInteractionEnabled = NO;
    disc.backgroundColor = UIColor.ppElevatedSurface;
    disc.layer.cornerRadius = 18;
    disc.layer.shadowOpacity = 0.10;
    disc.layer.shadowOffset = CGSizeMake(0, 2);
    disc.layer.shadowRadius = 4;
    [root addSubview:disc];
    [photo addTarget:self action:@selector(didTapAddPhoto) forControlEvents:UIControlEventTouchUpInside];
    [root addSubview:photo];
    self.addPhotoBtn = photo;

    UIControl *name = [UIControl new];
    name.translatesAutoresizingMaskIntoConstraints = NO;
    name.isAccessibilityElement = YES;
    name.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitHeader;
    name.accessibilityIdentifier = @"profile.username";
    name.accessibilityLabel = kLang(@"profile_portrait_display");
    [name addTarget:self action:@selector(pp_editDisplayName) forControlEvents:UIControlEventTouchUpInside];
    self.nameAction = name;
    self.headerNameLabel = PPPortraitLabel(28, YES, UIFontTextStyleTitle1);
    self.headerNameLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle1]
                                scaledFontForFont:[PPStitchedHero titleFontWithSize:28]];
    self.headerNameLabel.textAlignment = NSTextAlignmentCenter;
    UIStackView *identity = PPPortraitStack(@[self.headerNameLabel, PPPortraitSymbol(@"pencil", 17, PPPortraitInk())],
                                            UILayoutConstraintAxisHorizontal, 7);
    identity.userInteractionEnabled = NO;
    [name addSubview:identity];
    [root addSubview:name];
    self.headerDraftStatusLabel = PPPortraitLabel(15, NO, UIFontTextStyleSubheadline);
    self.headerDraftStatusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.headerDraftStatusLabel.textAlignment = NSTextAlignmentCenter;
    self.headerDraftStatusLabel.accessibilityIdentifier = @"profile_workspace_draft_status";
    [root addSubview:self.headerDraftStatusLabel];

    self.profileAddressesShortcut = [[PPProfileShortcut alloc] initWithSymbol:@"house" tint:PPPortraitInk()];
    self.profileAddressesShortcut.tag = PPProfileSectionAddresses;
    self.profileAddressesShortcut.accessibilityIdentifier = @"profile.savedAddresses";
    self.profilePetsShortcut = [[PPProfileShortcut alloc] initWithSymbol:@"pawprint" tint:UIColor.ppMenuPetsAccent];
    self.profilePetsShortcut.tag = PPProfileSectionPets;
    self.profilePetsShortcut.accessibilityIdentifier = @"profile.myPets";
    for (PPProfileShortcut *shortcut in @[self.profileAddressesShortcut, self.profilePetsShortcut]) {
        [shortcut addTarget:self action:@selector(pp_jumpToProfileSection:) forControlEvents:UIControlEventTouchUpInside];
    }
    UIStackView *shortcuts = PPPortraitStack(@[self.profileAddressesShortcut, self.profilePetsShortcut],
                                              UILayoutConstraintAxisHorizontal, 20);
    shortcuts.distribution = UIStackViewDistributionFillEqually;
    [root addSubview:shortcuts];
    self.profileWorkspaceShortcuts = shortcuts;
    self.shortcutDivider = [UIView new];
    self.shortcutDivider.translatesAutoresizingMaskIntoConstraints = NO;
    self.shortcutDivider.backgroundColor = UIColor.ppSeparator;
    [root addSubview:self.shortcutDivider];

    [NSLayoutConstraint activateConstraints:@[
        [overscroll.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [overscroll.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [overscroll.bottomAnchor constraintEqualToAnchor:root.topAnchor],
        [overscroll.heightAnchor constraintEqualToAnchor:root.heightAnchor],
        [fabric.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [fabric.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [fabric.topAnchor constraintEqualToAnchor:root.topAnchor],
        [art.topAnchor constraintEqualToAnchor:root.topAnchor constant:10],
        [art.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [art.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [art.heightAnchor constraintEqualToConstant:108],
        [avatar.centerXAnchor constraintEqualToAnchor:art.centerXAnchor],
        [avatar.centerYAnchor constraintEqualToAnchor:art.centerYAnchor],
        [avatar.widthAnchor constraintEqualToConstant:84], [avatar.heightAnchor constraintEqualToConstant:84],
        [photo.trailingAnchor constraintEqualToAnchor:avatar.trailingAnchor constant:13],
        [photo.bottomAnchor constraintEqualToAnchor:avatar.bottomAnchor constant:11],
        [photo.heightAnchor constraintEqualToConstant:44], [photo.widthAnchor constraintEqualToConstant:44],
        [disc.centerXAnchor constraintEqualToAnchor:photo.centerXAnchor],
        [disc.centerYAnchor constraintEqualToAnchor:photo.centerYAnchor],
        [disc.widthAnchor constraintEqualToConstant:36], [disc.heightAnchor constraintEqualToConstant:36],
        [name.topAnchor constraintEqualToAnchor:art.bottomAnchor constant:5],
        [name.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:20],
        [name.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-20],
        [name.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [identity.centerXAnchor constraintEqualToAnchor:name.centerXAnchor],
        [identity.centerYAnchor constraintEqualToAnchor:name.centerYAnchor],
        [identity.widthAnchor constraintLessThanOrEqualToAnchor:name.widthAnchor],
        [identity.heightAnchor constraintLessThanOrEqualToAnchor:name.heightAnchor],
        [self.headerDraftStatusLabel.topAnchor constraintEqualToAnchor:name.bottomAnchor],
        [self.headerDraftStatusLabel.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [self.headerDraftStatusLabel.trailingAnchor constraintEqualToAnchor:name.trailingAnchor],
        [fabric.bottomAnchor constraintEqualToAnchor:self.headerDraftStatusLabel.bottomAnchor constant:30],
        [shortcuts.topAnchor constraintEqualToAnchor:fabric.bottomAnchor constant:18],
        [shortcuts.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [shortcuts.trailingAnchor constraintEqualToAnchor:name.trailingAnchor],
        [shortcuts.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-4],
        [self.shortcutDivider.centerXAnchor constraintEqualToAnchor:shortcuts.centerXAnchor],
        [self.shortcutDivider.centerYAnchor constraintEqualToAnchor:shortcuts.centerYAnchor],
        [self.shortcutDivider.heightAnchor constraintEqualToConstant:44],
        [self.shortcutDivider.widthAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale]
    ]];
    root.accessibilityElements = @[photo, name, self.headerDraftStatusLabel, self.profileAddressesShortcut, self.profilePetsShortcut];
    self.tableView.tableHeaderView = root;
    [self pp_refreshAvatarImageView];
}

- (NSString *)pp_displayNameForSnapshot:(NSDictionary *)values
{
    if ([values[@"userName"] length]) return values[@"userName"];
    return [self pp_trimmedString:[NSString stringWithFormat:@"%@ %@", values[@"firstName"] ?: @"", values[@"lastName"] ?: @""]];
}

- (void)pp_refreshProfileHeaderContent
{
    NSString *name = [self pp_displayNameForSnapshot:self.pp_profileDraftSnapshot];
    self.headerNameLabel.text = name.length ? name : kLang(@"profile_portrait_add_name");
    self.nameAction.accessibilityValue = self.headerNameLabel.text;
    [self pp_refreshProfileWorkspaceShortcuts];
    [self.view setNeedsLayout];
}

- (NSString *)pp_title:(NSString *)title count:(NSInteger)count
{
    return [NSString stringWithFormat:@"%@  %@", title,
            [NSNumberFormatter localizedStringFromNumber:@(count) numberStyle:NSNumberFormatterDecimalStyle]];
}

- (NSString *)pp_petTitle
{
    NSString *title = kLang(@"profile_workspace_pets");
    return self.didLoadPetCount ? [self pp_title:title count:self.petProfilesCount] : title;
}

- (NSString *)pp_petDetail
{
    return self.didLoadPetCount && self.petProfilesCount == 0 ? kLang(@"profile_portrait_first_pet") : kLang(@"pet_profiles_manage");
}

- (void)pp_refreshProfileWorkspaceShortcuts
{
    PPAddressModel *address = self.addresses.firstObject;
    for (PPAddressModel *item in self.addresses) {
        if (item.isDefault) { address = item; break; }
    }
    NSString *detail = [self pp_trimmedString:address.locatioName];
    CityModel *city = address.cityID > 0 ? [CitiesManager.shared cityByID:address.cityID] : nil;
    NSString *cityName = Language.isRTL ? city.arName : city.enName;
    if (cityName.length && ![detail isEqualToString:cityName]) {
        detail = detail.length ? [NSString stringWithFormat:@"%@ · %@", detail, cityName] : cityName;
    }
    if (!detail.length) detail = address ? kLang(@"profile_portrait_manage_addresses") : kLang(@"profile_portrait_add_address");
    [self.profileAddressesShortcut setTitle:[self pp_title:kLang(@"profile_portrait_addresses") count:self.addresses.count]
                                     detail:detail];
    [self.profilePetsShortcut setTitle:self.pp_petTitle detail:self.pp_petDetail];
    [self.view setNeedsLayout];
}

- (void)pp_jumpToProfileSection:(UIControl *)sender
{
    [self pp_scrollToProfileSection:sender.tag];
}

- (void)pp_scrollToProfileSection:(NSInteger)section
{
    if (self.isSavingProfile || section < 0 || section >= self.tableView.numberOfSections ||
        [self.tableView numberOfRowsInSection:section] == 0) return;
    [self.view endEditing:YES];
    [PPFunc triggerLightHaptic];
    if (section == PPProfileSectionPets) {
        // Use the same route as the existing pet action row.
        [self tableView:self.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:section]];
        return;
    }
    CGRect header = [self.tableView rectForHeaderInSection:section];
    CGFloat minY = -self.tableView.adjustedContentInset.top;
    CGFloat maxY = MAX(minY, self.tableView.contentSize.height - self.tableView.bounds.size.height +
                       self.tableView.adjustedContentInset.bottom);
    CGFloat targetY = MIN(maxY, MAX(minY, CGRectGetMinY(header) - self.tableView.adjustedContentInset.top));
    BOOL animated = ![self pp_profileReduceMotionEnabled] && !UIAccessibilityIsVoiceOverRunning();
    [self.tableView setContentOffset:CGPointMake(self.tableView.contentOffset.x, targetY) animated:animated];
    if (UIAccessibilityIsVoiceOverRunning()) {
        [self.tableView layoutIfNeeded];
        UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,
            [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:section]]);
    }
}

- (BOOL)pp_isAddressActionRow:(NSIndexPath *)indexPath
{
    return indexPath.section == PPProfileSectionAddresses && indexPath.row == self.addresses.count;
}

- (BOOL)pp_isAddressRow:(NSIndexPath *)indexPath
{
    return indexPath.section == PPProfileSectionAddresses && indexPath.row < self.addresses.count;
}

#pragma mark - Grouped profile rows

- (BOOL)pp_canReviewPendingEmail
{
    if (!self.pendingVerificationEmail.length || ![self.pendingVerificationUID isEqualToString:self.profileOwnerID]) return NO;
    // A second, newer email draft must never be replaced by checking the earlier address.
    NSString *draft = [self pp_trimmedString:self.draftUserEmail].lowercaseString;
    return [draft isEqual:self.profileDraftBaseline[@"userEmail"]] || [draft isEqual:self.pendingVerificationEmail.lowercaseString];
}

- (NSArray<NSString *> *)pp_keysForSection:(NSInteger)section
{
    switch (section) {
        case PPProfileSectionDetails: return @[@"firstName", @"lastName", @"countryID"];
        case PPProfileSectionContact:
            return self.pp_canReviewPendingEmail ? @[@"mobileLocal", @"userEmail", @"pendingEmail", @"userAbout"]
                                                 : @[@"mobileLocal", @"userEmail", @"userAbout"];
        default: return @[];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return PPProfileSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    switch (section) {
        case PPProfileSectionDetails:
        case PPProfileSectionContact: return [self pp_keysForSection:section].count;
        case PPProfileSectionAddresses: return self.addresses.count + 1;
        case PPProfileSectionPets:
        case PPProfileSectionLogout: return 1;
        default: return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    PPProfilePortraitCell *cell = [tableView dequeueReusableCellWithIdentifier:@"profile.row" forIndexPath:indexPath];
    NSArray<NSString *> *fields = [self pp_keysForSection:indexPath.section];
    if (fields.count && [fields[indexPath.row] isEqual:@"pendingEmail"]) {
        NSString *address = [NSString stringWithFormat:@"\u2066%@\u2069", self.pendingVerificationEmail];
        [cell showField:kLang(@"profile_portrait_pending") value:address placeholder:@"" picker:NO stacked:YES];
        cell.accessibilityIdentifier = @"profile.reviewEmail";
        cell.accessibilityHint = kLang(@"profile_portrait_review_email");
    } else if (fields.count) {
        NSString *key = fields[indexPath.row];
        PPFormFieldConfig *field = self.draftFields[key];
        BOOL picker = field.inputType == PPFormInputTypePicker;
        NSString *missing = picker ? @"profile_portrait_choose" : ([key isEqual:@"userAbout"] ? @"profile_portrait_add_bio" : @"profile_portrait_add");
        NSString *value = [self pp_valueForKey:key baseline:NO];
        BOOL stacked = [self pp_stackForWidth:CGRectGetWidth(tableView.bounds)] || value.length > 26;
        [cell showField:field.title value:value placeholder:kLang(missing) picker:picker stacked:stacked];
        cell.accessibilityIdentifier = [@"profile." stringByAppendingString:field.identifier];
    } else if ([self pp_isAddressRow:indexPath]) {
        PPAddressModel *address = self.addresses[indexPath.row];
        NSString *title = address.locatioName.length ? address.locatioName : address.fullName;
        NSString *detail = address.displayName ?: @"";
        if (address.locatioName.length && address.fullName.length && ![address.locatioName isEqualToString:address.fullName]) {
            detail = [NSString stringWithFormat:@"%@ · %@", address.fullName, detail];
        }
        [cell showDestination:title.length ? title : kLang(@"Shipping Addresses") detail:detail passport:NO isDefault:address.isDefault];
        cell.accessibilityIdentifier = @"profile.address";
    } else if ([self pp_isAddressActionRow:indexPath]) {
        [cell showAction:kLang(@"profile_portrait_add_address") logout:NO];
        cell.accessibilityIdentifier = @"profile.addAddress";
    } else if (indexPath.section == PPProfileSectionPets) {
        [cell showDestination:self.pp_petTitle detail:self.pp_petDetail passport:YES isDefault:NO];
        cell.accessibilityIdentifier = @"profile_pet_profiles_card";
    } else {
        [cell showAction:kLang(@"logout") logout:YES];
        cell.accessibilityIdentifier = @"profile_logout_button";
    }
    NSInteger rows = [self tableView:tableView numberOfRowsInSection:indexPath.section];
    [cell roundFirst:indexPath.row == 0 last:indexPath.row == rows - 1];
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section
{
    if (section == PPProfileSectionPets || section == PPProfileSectionLogout) return 20;
    return UITableViewAutomaticDimension;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section
{
    return CGFLOAT_MIN;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section
{
    NSString *title;
    switch (section) {
        case PPProfileSectionDetails: title = kLang(@"profile_portrait_details"); break;
        case PPProfileSectionContact: title = kLang(@"profile_portrait_contact"); break;
        case PPProfileSectionAddresses:
            title = [self pp_title:kLang(@"profile_workspace_addresses") count:self.addresses.count];
            break;
        default: return nil;
    }
    UIView *header = [UIView new];
    UILabel *label = PPPortraitLabel(21, YES, UIFontTextStyleTitle2);
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = title;
    label.accessibilityTraits |= UIAccessibilityTraitHeader;
    [header addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [label.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
        [label.topAnchor constraintEqualToAnchor:header.topAnchor constant:18],
        [label.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-10]
    ]];
    return header;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.isSavingProfile || self.presentedViewController) return;
    NSArray<NSString *> *fields = [self pp_keysForSection:indexPath.section];
    if (fields.count && indexPath.row >= fields.count) return;
    if (fields.count && [fields[indexPath.row] isEqual:@"pendingEmail"]) {
        [self pp_presentEmailVerificationPending:self.pendingVerificationEmail uid:self.pendingVerificationUID];
        return;
    }
    if (fields.count) {
        [self pp_editField:fields[indexPath.row] error:nil];
        return;
    }

    if (indexPath.section == PPProfileSectionPets) {
        PPPetProfilesViewController *petsVC = [PPPetProfilesViewController new];
        [self.navigationController pushViewController:petsVC animated:YES];
        return;
    }

    if (indexPath.section == PPProfileSectionLogout) {
        [PPFunc triggerLightHaptic];
        [self logoutTapped];
        return;
    }

    if ([self pp_isAddressActionRow:indexPath]) {
        [self openAddressFormForNew];
        return;
    }

    if ([self pp_isAddressRow:indexPath]) {
        PPAddressModel *address = self.addresses[indexPath.row];
        [self openAddressFormFor:address];
    }
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath
{
    return [self pp_isAddressRow:indexPath];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (editingStyle != UITableViewCellEditingStyleDelete || ![self pp_isAddressRow:indexPath]) {
        return;
    }

    PPAddressModel *address = self.addresses[indexPath.row];
    if (!address) {
        return;
    }

    [[PPAddressesManager sharedManager] deleteAddress:address completion:^(BOOL success, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (success) {
                [PPHUD showSuccess:kLang(@"AddressesDeleted") subtitle:@""];
            } else {
                [PPHUD showError:kLang(@"DeleteFailed") subtitle:error.localizedDescription ?: @""];
            }
            [self reloadAddressesSection];
        });
    }];
}

- (void)pp_presentCountryPicker
{
    NSMutableArray<CountryCodeModel *> *countries = [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]];
    if (countries.count == 0) {
        [PPAlertHelper showInfoIn:self title:kLang(@"SelectCountry") subtitle:kLang(@"SomethingWentWrong")];
        return;
    }

    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:countries
                  title:kLang(@"profile_overview_country")
                    row:nil
       presentationStyle:PPSelectOptionPresentationSheet
             completion:^(id _Nullable selectedObject) {
        PPDispatchMain(^{
            if (![selectedObject isKindOfClass:[CountryCodeModel class]]) {
                return;
            }
            [weakSelf pp_updateSelectedCountry:(CountryCodeModel *)selectedObject userInitiated:YES];
        });
    }];
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)pp_updateSelectedCountry:(CountryCodeModel *)country userInitiated:(BOOL)userInitiated
{
    if (![country isKindOfClass:CountryCodeModel.class]) {
        return;
    }

    if (userInitiated && (!self.profileCountryConfirmed || self.selectedCountry.ID != country.ID)) {
        CountryCodeModel *previous = self.selectedCountry;
        BOOL confirmed = self.profileCountryConfirmed;
        NSString *mobile = self.draftMobileLocal;
        [self pp_recordUndo:^(ProfileVC *profile) {
            profile.selectedCountry = previous;
            profile.profileCountryConfirmed = confirmed;
            profile.draftMobileLocal = mobile;
            [profile setformDataArray:@(previous.ID) forKey:@"CountryID"];
        }];
    }

    if (userInitiated) {
        NSString *oldDial = self.selectedCountry.phoneCode ?: @"";
        NSString *newDial = country.phoneCode ?: @"";
        if (![oldDial isEqualToString:newDial] && self.draftMobileLocal.length > 0) {
            NSString *fullNumber = [self pp_normalizedE164FromInput:self.draftMobileLocal dialCode:oldDial];
            if (fullNumber.length > 0) {
                self.draftMobileLocal = [fullNumber hasPrefix:newDial]
                    ? [self pp_localPhonePartFromE164:fullNumber dialCode:newDial] : fullNumber;
            }
        }
        self.profileCountryConfirmed = YES;
    }
    self.selectedCountry = country;
    [self setformDataArray:@(country.ID) forKey:@"CountryID"];
    [self pp_refreshProfileHeaderContent];
    [self pp_rebuildFormEngineFields];
    [self.tableView reloadData];

    if (userInitiated) {
        [self markFormAsEdited];
    }
}

#pragma mark - Addresses

- (void)listenToAddresses
{
    [self.addressListener remove];
    self.addressListener = nil;

    if (PPCurrentUser.Addresses.count > 0) {
        [self pp_applyLatestAddresses:PPCurrentUser.Addresses];
    }

    NSString *authenticatedUID = [PPADDRESS currentAuthenticatedUserID] ?: @"";
    if (authenticatedUID.length == 0) {
        [self pp_applyLatestAddresses:@[]];
        return;
    }

    __weak typeof(self) weakSelf = self;
    self.addressListener = [[PPAddressesManager sharedManager]
        listenToAddressesWithBlock:^(NSArray<PPAddressModel *> * _Nullable addresses, NSError * _Nullable error) {
        if (error) {
            BOOL isUnauthenticatedError = [error.domain isEqualToString:@"PPAddressesManager"] && error.code == 401;
            if (isUnauthenticatedError || [PPADDRESS currentAuthenticatedUserID].length == 0) {
                [weakSelf pp_applyLatestAddresses:@[]];
                return;
            }
            NSLog(@"Address listener error: %@", error.localizedDescription);
            dispatch_async(dispatch_get_main_queue(), ^{
                [PPHUD showError:kLang(@"SomethingWentWrong") subtitle:error.localizedDescription ?: @""];
            });
            return;
        }
        [weakSelf pp_applyLatestAddresses:addresses ?: @[]];
    }];
}

- (void)pp_applyLatestAddresses:(NSArray<PPAddressModel *> *)addresses
{
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self pp_applyLatestAddresses:addresses]; });
        return;
    }
    if (![self.profileOwnerID isEqualToString:PPCurrentUser.ID]) return;
    self.addresses = addresses ?: @[];
    [self pp_refreshProfileWorkspaceShortcuts];
    UserModel *currentUser = UserManager.sharedManager.currentUser;
    if (currentUser) {
        currentUser.Addresses = self.addresses.mutableCopy;
        [UserManager.sharedManager cacheUser:currentUser];
    }
    // Change the section count and table together, including while sheets are presented.
    [self.tableView reloadData];
}

- (void)reloadAddressesSection
{
    [self.tableView reloadData];
}

- (void)openAddressFormForNew
{
    AddressFormVC *vc = [[AddressFormVC alloc] init];
    vc.delegate = self;
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)openAddressFormFor:(PPAddressModel *)address
{
    AddressFormVC *vc = [[AddressFormVC alloc] initWithAddress:address];
    vc.delegate = self;
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)addressFormVC:(AddressFormVC *)controller didSaveAddress:(PPAddressModel *)address
{
    __weak typeof(self) weakSelf = self;
    [PPADDRESS getAllAddressesWithCompletion:^(NSArray<PPAddressModel *> * _Nonnull addresses, NSError * _Nullable error) {
        if (error) {
            return;
        }
        [weakSelf pp_applyLatestAddresses:addresses ?: @[]];
    }];
}

- (void)addressFormVC:(AddressFormVC *)controller didDeleteAddress:(PPAddressModel *)address
{
    __weak typeof(self) weakSelf = self;
    [PPADDRESS getAllAddressesWithCompletion:^(NSArray<PPAddressModel *> * _Nonnull addresses, NSError * _Nullable error) {
        if (error) {
            return;
        }
        [weakSelf pp_applyLatestAddresses:addresses ?: @[]];
    }];
}

#pragma mark - Avatar

- (BOOL)pp_canChooseAvatarPhoto
{
    return !self.isSavingProfile;
}

- (void)didTapAddPhoto
{
    if (![self pp_canChooseAvatarPhoto] || self.presentedViewController) return;
    // Reopening the menu supersedes any earlier library download.
    self.avatarSelectionID++;
    UIImage *current = self.pendingAvatarImage ?: self.avatarIMV.imageView.image;
    // Berry is a visual fallback. It never makes an empty profile removable.
    BOOL hasPhoto = self.pendingAvatarImage != nil || [self pp_storedAvatarURL].absoluteString.length > 0;
    [PPAvatarPhotoActionSheet presentFrom:self
                                subject:PPAvatarPhotoSubjectUser
                           previewImage:current
                        placeholderName:[self pp_avatarPlaceholderDisplayName]
                               hasPhoto:hasPhoto];
}

- (void)pp_chooseUserAvatar
{
    FIRUser *auth = [FIRAuth auth].currentUser;
    NSString *owner = [auth.uid copy];
    if (!owner.length || auth.isAnonymous || ![self.profileOwnerID isEqualToString:owner] ||
        ![PPCurrentUser.ID isEqualToString:owner]) {
        [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:kLang(@"PleaseRegister")];
        return;
    }
    self.avatarSelectionID++;
    NSUInteger selection = self.avatarSelectionID;
    NSURL *url = self.pendingAvatarImage ? self.pendingPresetURL : [self pp_storedAvatarURL];
    __weak typeof(self) weakSelf = self;
    [PPUserAvatarPickerController presentFrom:self currentURL:url preview:self.avatarIMV.imageView.image
                                   completion:^(UIImage *image, NSURL *presetURL) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !self.viewIfLoaded.window || selection != self.avatarSelectionID ||
            ![self pp_canChooseAvatarPhoto] || ![owner isEqualToString:[FIRAuth auth].currentUser.uid] ||
            ![owner isEqualToString:PPCurrentUser.ID] || ![self pp_isRenderableAvatarImage:image]) return;
        [self pp_stageAvatar:image presetURL:presetURL];
    }];
}

- (void)pp_confirmAvatarRemoval
{
    if (self.isSavingProfile || self.presentedViewController) return;
    BOOL hasStoredPhoto = PPCurrentUser.UserImageUrl.absoluteString.length > 0 ||
        [FIRAuth auth].currentUser.photoURL.absoluteString.length > 0;
    UIAlertController *confirmation = [UIAlertController alertControllerWithTitle:kLang(@"profile_photo_remove")
        message:kLang(hasStoredPhoto ? @"profile_photo_remove_confirm" : @"profile_photo_discard_confirm")
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [confirmation addAction:[UIAlertAction actionWithTitle:kLang(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [confirmation addAction:[UIAlertAction actionWithTitle:kLang(@"profile_photo_remove") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        [weakSelf pp_removeCurrentAvatar];
    }]];
    [self presentViewController:confirmation animated:YES completion:nil];
}

- (void)pp_removeCurrentAvatar
{
    if (self.isSavingProfile) return;
    FIRUser *auth = [FIRAuth auth].currentUser;
    if (!auth.uid.length || ![self.profileOwnerID isEqualToString:auth.uid] || ![PPCurrentUser.ID isEqualToString:auth.uid]) {
        [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:kLang(@"PleaseRegister")];
        return;
    }
    BOOL hasStoredPhoto = PPCurrentUser.UserImageUrl.absoluteString.length > 0 || auth.photoURL.absoluteString.length > 0;
    if (!hasStoredPhoto) {
        [self.profileUndo removeAllActionsWithTarget:self.photoUndoTarget];
        self.pendingAvatarImage = nil;
        self.pendingPresetURL = nil;
        self.pendingAvatarOwnerID = nil;
        [self pp_refreshAvatarImageView];
        [self markFormAsEdited];
        return;
    }

    NSString *uid = [auth.uid copy];
    [self pp_setProfileSaving:YES];
    self.addPhotoBtn.enabled = NO;
    __weak typeof(self) weakSelf = self;
    [UsrMgr deleteUserAvatarWithCompletion:^(NSError *error) {
        PPDispatchMain(^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.addPhotoBtn.enabled = YES;
            [self pp_setProfileSaving:NO];
            if (![[FIRAuth auth].currentUser.uid isEqualToString:uid]) return;
            if (error) {
                [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:kLang(@"profile_photo_remove_failed")];
                return;
            }
            // Do not reset the other unsaved profile fields.
            [self.profileUndo removeAllActionsWithTarget:self.photoUndoTarget];
            self.pendingAvatarImage = nil;
            self.pendingPresetURL = nil;
            self.pendingAvatarOwnerID = nil;
            [self pp_refreshAvatarImageView];
            [self markFormAsEdited];
            if ([self.delegate respondsToSelector:@selector(refereshAvatar)]) {
                [self.delegate refereshAvatar];
            }
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, kLang(@"profile_photo_removed"));
            [PPHUD showSuccess:kLang(@"profile_photo_removed")];
        });
    }];
}

- (BOOL)pp_isRenderableAvatarImage:(UIImage *)image
{
    return [image isKindOfClass:UIImage.class] &&
           image.size.width > 0.0 &&
           image.size.height > 0.0;
}

- (void)pp_processPickedAvatarImage:(UIImage *)image error:(NSError *)error selectionID:(NSUInteger)selectionID
{
    if (error) {
        NSLog(@"Profile avatar picker failed: %@", error.localizedDescription ?: @"Unknown error");
        return;
    }

    if (![self pp_isRenderableAvatarImage:image]) {
        NSLog(@"Profile avatar picker returned a non-renderable image.");
        return;
    }

    PPDispatchMain(^{
        if (selectionID == self.avatarSelectionID) [self handlePickedImage:image];
    });
}

- (void)pp_loadAvatarImageFromItemProvider:(NSItemProvider *)itemProvider
{
    if (!itemProvider) {
        return;
    }

    NSUInteger selectionID = self.avatarSelectionID;
    __weak typeof(self) weakSelf = self;
    if ([itemProvider canLoadObjectOfClass:UIImage.class]) {
        [itemProvider loadObjectOfClass:UIImage.class completionHandler:^(id<NSItemProviderReading>  _Nullable object, NSError * _Nullable error) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) {
                return;
            }
            UIImage *image = [object isKindOfClass:UIImage.class] ? (UIImage *)object : nil;
            [self pp_processPickedAvatarImage:image error:error selectionID:selectionID];
        }];
        return;
    }

    if ([itemProvider hasItemConformingToTypeIdentifier:@"public.image"]) {
        [itemProvider loadDataRepresentationForTypeIdentifier:@"public.image"
                                            completionHandler:^(NSData * _Nullable data, NSError * _Nullable error) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) {
                return;
            }

            UIImage *image = data.length > 0 ? [UIImage imageWithData:data] : nil;
            [self pp_processPickedAvatarImage:image error:error selectionID:selectionID];
        }];
    }
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results
{
    NSItemProvider *provider = results.firstObject.itemProvider;
    [picker dismissViewControllerAnimated:YES completion:^{
        if (provider && [self pp_canChooseAvatarPhoto]) {
            [self pp_loadAvatarImageFromItemProvider:provider];
        }
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    [picker dismissViewControllerAnimated:YES completion:nil];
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
    if (!self.viewIfLoaded.window || self.presentedViewController || ![self pp_canChooseAvatarPhoto] ||
        ![self pp_isRenderableAvatarImage:image]) {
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
    UIImage *priorImage = self.pendingAvatarImage;
    NSURL *priorURL = self.pendingPresetURL;
    NSString *priorOwner = self.pendingAvatarOwnerID;
    __weak typeof(self) weakSelf = self;
    [self.profileUndo beginUndoGrouping];
    [self.profileUndo registerUndoWithTarget:self.photoUndoTarget handler:^(id target) {
        __strong typeof(weakSelf) profile = weakSelf;
        profile.avatarSelectionID++;
        profile.pendingAvatarImage = priorImage;
        profile.pendingPresetURL = priorURL;
        profile.pendingAvatarOwnerID = priorOwner;
    }];
    [self.profileUndo endUndoGrouping];
    [UIView transitionWithView:self.avatarIMV
                      duration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.18
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
        self.pendingAvatarOwnerID = [PPCurrentUser.ID copy];
        self.pendingPresetURL = presetURL;
        [self.avatarIMV.imageView cancelCurrentImageRequest];
        self.pendingAvatarImage = image;
        self.avatarIMV.imageView.image = image;
        self.avatarIMV.tintColor = nil;
        self.avatarIMV.backgroundColor = UIColor.clearColor;
        [self markFormAsEdited];
    } completion:nil];

    [PPFunc triggerLightHaptic];
}

#pragma mark - Save / Validation

- (void)updateUserData
{
    if (self.isSavingProfile || self.presentedViewController || ![self pp_hasPendingProfileChanges]) {
        return;
    }

    FIRUser *authUser = [FIRAuth auth].currentUser;
    if (!authUser.uid.length || ![authUser.uid isEqualToString:self.profileOwnerID] ||
        ![authUser.uid isEqualToString:PPCurrentUser.ID] ||
        (self.pendingAvatarImage && ![self.pendingAvatarOwnerID isEqualToString:authUser.uid])) {
        [PPAlertHelper showErrorIn:self title:kLang(@"PleaseRegister") subtitle:@""];
        return;
    }

    [self.view endEditing:YES];

    NSString *firstName = [self pp_trimmedString:self.draftFirstName];
    NSString *lastName = [self pp_trimmedString:self.draftLastName];
    NSString *userName = [self pp_trimmedString:self.draftUserName];
    NSString *userEmail = [[self pp_trimmedString:self.draftUserEmail] lowercaseString];
    NSString *about = [self pp_trimmedString:self.draftUserAbout];

    if (userName.length == 0) {
        NSString *composed = [NSString stringWithFormat:@"%@ %@", firstName ?: @"", lastName ?: @""];
        userName = [self pp_trimmedString:composed];
    }
    if (userName.length == 0) {
        [self pp_showValidationErrorForField:PPProfileFieldKindUserName subtitle:kLang(@"UserName_Palce")];
        return;
    }

    if (![self pp_isValidEmail:userEmail]) {
        [self pp_showValidationErrorForField:PPProfileFieldKindEmail subtitle:kLang(@"UserEmail_Palce")];
        return;
    }

    CountryCodeModel *country = self.selectedCountry;
    if (!country) {
        NSInteger fallbackCountryID = PPCurrentUser.CountryID;
        if (fallbackCountryID > 0) {
            country = [[self.contriesArray filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF.ID == %ld", fallbackCountryID]] firstObject];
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
    }
    if (!country && self.contriesArray.count > 0) {
        country = [self pp_qatarCountry];
    }
    if (!country || country.ID <= 0) {
        [self pp_showCountryValidationError];
        return;
    }
    self.selectedCountry = country;

    NSString *countryDialCode = [self pp_trimmedString:country.phoneCode];
    if (countryDialCode.length > 0 && ![countryDialCode hasPrefix:@"+"]) {
        countryDialCode = [@"+" stringByAppendingString:countryDialCode];
    }
    NSString *countryISOCode = [[self pp_trimmedString:country.isoCountryCode] uppercaseString];
    if (countryDialCode.length == 0 || countryISOCode.length != 2) {
        [self pp_showCountryValidationError];
        return;
    }

    BOOL editedDataIncludesMobileNumber = (self.formDataArray[@"MobileNo"] != nil) || (self.formDataArray[kMobileNoRow] != nil);
    NSString *rawMobileInput = [self pp_trimmedString:self.draftMobileLocal];
    NSString *normalizedMobile = [self pp_normalizedE164FromInput:rawMobileInput dialCode:countryDialCode];
    NSString *existingMobile = [self pp_trimmedString:PPCurrentUser.MobileNo];
    if (rawMobileInput.length == 0 && existingMobile.length > 0) {
        NSString *fallbackDialCode = [existingMobile hasPrefix:@"+"] ? @"" : countryDialCode;
        normalizedMobile = [self pp_normalizedE164FromInput:existingMobile dialCode:fallbackDialCode];
    }
    if (editedDataIncludesMobileNumber && rawMobileInput.length > 0 && normalizedMobile.length == 0) {
        [self pp_showValidationErrorForField:PPProfileFieldKindMobile subtitle:kLang(@"MobileNo_Palce")];
        return;
    }
    NSInteger mobileDigitsCount = [[normalizedMobile stringByReplacingOccurrencesOfString:@"+" withString:@""] length];
    if (editedDataIncludesMobileNumber && normalizedMobile.length > 0 && (mobileDigitsCount < 8 || mobileDigitsCount > 15)) {
        [self pp_showValidationErrorForField:PPProfileFieldKindMobile subtitle:kLang(@"MobileNo_Palce")];
        return;
    }
    // A residence can differ from the international phone prefix.
    // Do not replace an explicitly saved/selected country with the phone country.
    if (editedDataIncludesMobileNumber && normalizedMobile.length > 0 && ![normalizedMobile hasPrefix:countryDialCode] &&
        ![self pp_countryFromStoredMobileNumber:normalizedMobile]) {
        [self pp_showValidationErrorForField:PPProfileFieldKindMobile subtitle:kLang(@"MobileNo_Palce")];
        return;
    }

    NSString *currentEmail = [[self pp_trimmedString:authUser.email] lowercaseString];
    NSString *baselineEmail = @"";
    id baselineEmailValue = self.profileDraftBaseline[@"userEmail"];
    if ([baselineEmailValue isKindOfClass:NSString.class]) {
        baselineEmail = [[self pp_trimmedString:baselineEmailValue] lowercaseString];
    }
    BOOL emailFieldEdited = [userEmail caseInsensitiveCompare:baselineEmail] != NSOrderedSame;
    if (userEmail.length == 0) {
        userEmail = currentEmail;
    }

    BOOL emailChanged = emailFieldEdited && [userEmail caseInsensitiveCompare:currentEmail] != NSOrderedSame;
    BOOL emailVerificationPending =
        [self.pendingVerificationUID isEqualToString:authUser.uid] &&
        self.pendingVerificationEmail.length > 0 &&
        [self.pendingVerificationEmail caseInsensitiveCompare:userEmail] == NSOrderedSame;
    BOOL currentEmailNeedsVerification =
        emailFieldEdited && !authUser.emailVerified &&
        userEmail.length > 0 && [userEmail caseInsensitiveCompare:currentEmail] == NSOrderedSame;
    // Persist the profile independently. A failed or pending email operation must
    // never discard a selected residence country or other profile edits.
    NSString *emailToVerifyAfterSave =
        (emailChanged || emailVerificationPending || currentEmailNeedsVerification)
            ? [userEmail copy] : nil;

    NSString *existingAuthMobile = [self pp_trimmedString:authUser.phoneNumber];
    NSString *baselineMobileForCompare = existingAuthMobile.length > 0 ? existingAuthMobile : existingMobile;
    NSString *baselineDialHint = [baselineMobileForCompare hasPrefix:@"+"] ? @"" : countryDialCode;
    NSString *baselineNormalizedMobile = [self pp_normalizedE164FromInput:baselineMobileForCompare dialCode:baselineDialHint];

    BOOL mobileChanged = editedDataIncludesMobileNumber && normalizedMobile.length > 0 &&
        ![normalizedMobile isEqualToString:baselineNormalizedMobile];
    BOOL authUsesPhoneProvider = [self pp_authUser:authUser hasProviderID:@"phone"];

    NSMutableDictionary<NSString *, id> *updates = [NSMutableDictionary dictionary];
    updates[@"FirstName"] = firstName ?: @"";
    updates[@"LastName"] = lastName ?: @"";
    updates[@"UserName"] = userName;
    updates[@"UserAbout"] = about ?: @"";
    if (self.profileCountryConfirmed) {
        updates[@"CountryID"] = @(country.ID);
        updates[@"CountryName"] = country.country ?: @"";
        updates[@"CountryDialCode"] = countryDialCode;
        updates[@"CountryIsoCode"] = countryISOCode;
    }
    if (editedDataIncludesMobileNumber && normalizedMobile.length > 0) {
        updates[@"MobileNo"] = normalizedMobile;
    }
    updates[FUUpdateKeyDisplayName] = userName;

    __weak typeof(self) weakSelf = self;
    __block BOOL didCompleteSave = NO;
    void (^commitUpdates)(void) = ^{
        if (didCompleteSave) return;
        if (![authUser.uid isEqualToString:[FIRAuth auth].currentUser.uid] ||
            ![authUser.uid isEqualToString:PPCurrentUser.ID]) {
            didCompleteSave = YES;
            [weakSelf pp_setProfileSaving:NO];
            [PPHUD dismiss];
            return;
        }
        [UsrMgr updateCurrentUserProfileWithValues:updates completion:^(NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || didCompleteSave) {
                    return;
                }
                didCompleteSave = YES;

                [self pp_setProfileSaving:NO];
                [PPHUD dismiss];

                if (![authUser.uid isEqualToString:[FIRAuth auth].currentUser.uid] ||
                    ![authUser.uid isEqualToString:PPCurrentUser.ID]) return;
                if (error) {
                    NSLog(@"Profile update failed: %@", error.localizedDescription);
                    [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:error.localizedDescription ?: @""];
                    return;
                }

                // UserManager applies the persisted profile fields to its current-user cache
                // before completing; do not add a second blocking reload here.
                [self pp_syncDraftStateFromCurrentUser];
                if (emailToVerifyAfterSave.length > 0) {
                    FIRUser *currentAuthUser = [FIRAuth auth].currentUser;
                    [self pp_requestVerifiedProfileEmail:emailToVerifyAfterSave authUser:currentAuthUser];
                } else {
                    [PPHUD showSuccess:kLang(@"Saved")];
                }
                if ([self.delegate respondsToSelector:@selector(refereshAvatar)]) {
                    [self.delegate refereshAvatar];
                }
            });
        }];
    };

    void (^performSavePipeline)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }

        [self pp_setProfileSaving:YES];
        [PPHUD showLoading:kLang(@"Saving")];

        // Start the watchdog before avatar upload as well as the Firestore write.
        // Every asynchronous stage of a profile save must have a terminal UI path.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (didCompleteSave) return;
            didCompleteSave = YES;
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self pp_setProfileSaving:NO];
            [PPHUD dismiss];
            [PPAlertHelper showErrorIn:self
                                 title:kLang(@"StatusSaveFailed")
                              subtitle:kLang(@"save_timeout_message")];
        });

        if (self.pendingPresetURL.absoluteString.length > 0) {
            updates[FUUpdateKeyPhotoURL] = self.pendingPresetURL.absoluteString;
            updates[@"UserImageUrl"] = self.pendingPresetURL.absoluteString;
        } else if (self.pendingAvatarImage) {
            [self uploadAvatar:self.pendingAvatarImage forUserID:authUser.uid completion:^(NSURL * _Nullable url, NSError * _Nullable err) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) self = weakSelf;
                    if (!self || didCompleteSave) return;
                    if (url.absoluteString.length > 0) {
                        updates[FUUpdateKeyPhotoURL] = url.absoluteString;
                        updates[@"UserImageUrl"] = url.absoluteString;
                        updates[@"photoURL"] = url.absoluteString;
                        commitUpdates();
                        return;
                    }

                    // An avatar is part of this save. Never report success for the
                    // remaining fields while silently dropping the selected photo.
                    didCompleteSave = YES;
                    NSLog(@"[ProfileVC] Avatar upload failed: %@",
                          err.localizedDescription ?: @"Storage returned no download URL.");
                    [self pp_setProfileSaving:NO];
                    [PPHUD dismiss];
                    [PPAlertHelper showErrorIn:self
                                         title:kLang(@"StatusSaveFailed")
                                      subtitle:kLang(@"profile_photo_upload_failed")];
                    return;
                });
            }];
            return;
        }

        commitUpdates();
    };

    if (authUsesPhoneProvider && editedDataIncludesMobileNumber && mobileChanged) {
        [self pp_presentPhoneVerificationForProfileMobileChange:normalizedMobile completion:^(NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) {
                    return;
                }

                if (error) {
                    [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:error.localizedDescription ?: @""];
                    return;
                }

                if (![self.profileOwnerID isEqualToString:[FIRAuth auth].currentUser.uid] ||
                    ![self.profileOwnerID isEqualToString:PPCurrentUser.ID]) return;
                PPCurrentUser.MobileNo = normalizedMobile;
                performSavePipeline();
            });
        }];
        return;
    }

    performSavePipeline();
}

- (void)pp_requestVerifiedProfileEmail:(NSString *)email authUser:(FIRUser *)authUser
{
    [self pp_requestVerifiedProfileEmail:email authUser:authUser didReauthenticate:NO];
}

- (void)pp_requestVerifiedProfileEmail:(NSString *)email
                              authUser:(FIRUser *)authUser
                    didReauthenticate:(BOOL)didReauthenticate
{
    NSString *uid = [authUser.uid copy];
    if (self.isSavingProfile || email.length == 0 || !uid.length ||
        ![uid isEqualToString:[FIRAuth auth].currentUser.uid]) {
        return;
    }

    if ([self pp_authUser:authUser hasProviderID:@"google.com"] ||
        [self pp_authUser:authUser hasProviderID:@"apple.com"]) {
        self.draftUserEmail = email;
        [self pp_rebuildFormEngineFields];
        [self.tableView reloadData];
        [self pp_refreshDraftBar];
        [PPAlertHelper showErrorIn:self
                             title:kLang(@"auth_profile_email_unavailable")
                          subtitle:kLang(@"profile_email_managed_by_provider")];
        return;
    }

    if ([self.pendingVerificationUID isEqualToString:uid] &&
        [self.pendingVerificationEmail isEqualToString:email]) {
        [self pp_checkVerifiedProfileEmail:email uid:uid];
        return;
    }

    BOOL isCurrentEmail = authUser.email.length > 0 &&
        [email caseInsensitiveCompare:authUser.email] == NSOrderedSame;
    if (isCurrentEmail && authUser.emailVerified) {
        [self pp_checkVerifiedProfileEmail:email uid:uid];
        return;
    }

    [self pp_setProfileSaving:YES];
    [PPHUD showLoading:kLang(@"profile_email_sending")];
    __weak typeof(self) weakSelf = self;
    __block BOOL didCompleteSend = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (didCompleteSend) return;
        didCompleteSend = YES;
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self pp_setProfileSaving:NO];
        [PPHUD dismiss];
        self.draftUserEmail = email;
        [self pp_rebuildFormEngineFields];
        [self.tableView reloadData];
        [self pp_refreshDraftBar];
        [PPAlertHelper showErrorIn:self
                             title:kLang(@"auth_profile_email_unavailable")
                          subtitle:kLang(@"profile_email_send_timeout")];
    });

    void (^handleSendResult)(NSError * _Nullable) = ^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || didCompleteSend) return;
            didCompleteSend = YES;
            if (![uid isEqualToString:[FIRAuth auth].currentUser.uid]) {
                [self pp_setProfileSaving:NO];
                [PPHUD dismiss];
                return;
            }

            if ([error.domain isEqualToString:FIRAuthErrorDomain] && error.code == FIRAuthErrorCodeRequiresRecentLogin && !didReauthenticate) {
                [self pp_setProfileSaving:NO];
                [PPHUD dismiss];
                [PPFirebaseSessionBridge reauthenticateCurrentUserFromViewController:self completion:^(NSError * _Nullable reauthError) {
                    if (![uid isEqualToString:[FIRAuth auth].currentUser.uid]) return;
                    if (reauthError) {
                        if (!([reauthError.domain isEqualToString:NSCocoaErrorDomain] && reauthError.code == NSUserCancelledError)) {
                            self.draftUserEmail = email;
                            [self pp_rebuildFormEngineFields];
                            [self.tableView reloadData];
                            [self pp_refreshDraftBar];
                            [PPAlertHelper showErrorIn:self
                                                 title:kLang(@"auth_profile_email_unavailable")
                                              subtitle:kLang(@"profile_email_reauth_failed")];
                        } else {
                            self.draftUserEmail = email;
                            [self pp_rebuildFormEngineFields];
                            [self.tableView reloadData];
                            [self pp_refreshDraftBar];
                        }
                        return;
                    }
                    FIRUser *freshUser = [FIRAuth auth].currentUser;
                    [self pp_requestVerifiedProfileEmail:email
                                                authUser:freshUser
                                      didReauthenticate:YES];
                }];
                return;
            }

            [self pp_setProfileSaving:NO];
            [PPHUD dismiss];
            if (error) {
                self.draftUserEmail = email;
                [self pp_rebuildFormEngineFields];
                [self.tableView reloadData];
                [self pp_refreshDraftBar];
                NSLog(@"[PPEmailVerification] Profile request failed domain=%@ code=%ld",
                      error.domain ?: @"", (long)error.code);
                [PPAlertHelper showErrorIn:self
                                     title:kLang(@"auth_profile_email_unavailable")
                                  subtitle:error.localizedDescription ?: kLang(@"SomethingWentWrong")];
                return;
            }

            NSLog(@"[PPEmailVerification] Profile request accepted mode=%@",
                  isCurrentEmail ? @"verify-existing" : @"verify-before-update");
            self.pendingVerificationEmail = email;
            self.pendingVerificationUID = uid;
            [self.tableView reloadData];
            [self pp_presentEmailVerificationPending:email uid:uid];
        });
    };

    if (isCurrentEmail) {
        [authUser sendEmailVerificationWithCompletion:handleSendResult];
    } else {
        [authUser sendEmailVerificationBeforeUpdatingEmail:email completion:handleSendResult];
    }
}

- (void)pp_presentEmailVerificationPending:(NSString *)email uid:(NSString *)uid
{
    if (!self.view.window || self.presentedViewController ||
        ![uid isEqualToString:[FIRAuth auth].currentUser.uid]) return;
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showThreeActionConfirmationIn:self
        title:kLang(@"profile_email_verify_title")
        subtitle:[NSString stringWithFormat:kLang(@"profile_email_verify_message"), email]
        primaryButton:kLang(@"profile_email_check") primaryStyle:UIAlertActionStyleDefault
        secondaryButton:kLang(@"profile_email_resend") secondaryStyle:UIAlertActionStyleDefault
        tertiaryButton:kLang(@"profile_email_later") tertiaryStyle:UIAlertActionStyleCancel
        primaryBlock:^{ [weakSelf pp_checkVerifiedProfileEmail:email uid:uid]; }
        secondaryBlock:^{
            __strong typeof(weakSelf) self = weakSelf;
            FIRUser *user = [FIRAuth auth].currentUser;
            if (!self || ![uid isEqualToString:user.uid]) return;
            self.pendingVerificationEmail = nil;
            self.pendingVerificationUID = nil;
            [self.tableView reloadData];
            [self pp_requestVerifiedProfileEmail:email authUser:user];
        } tertiaryBlock:nil];
}

- (void)pp_checkVerifiedProfileEmail:(NSString *)email uid:(NSString *)uid
{
    FIRUser *authUser = [FIRAuth auth].currentUser;
    if (!uid.length || ![uid isEqualToString:authUser.uid] || self.isSavingProfile) return;
    [self pp_setProfileSaving:YES];
    [PPHUD showLoading:kLang(@"profile_email_check")];
    __weak typeof(self) weakSelf = self;
    __block BOOL didFinishCheck = NO;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (didFinishCheck) return;
        didFinishCheck = YES;
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self pp_setProfileSaving:NO];
        [PPHUD dismiss];
        [PPAlertHelper showErrorIn:self
                             title:kLang(@"auth_profile_email_unavailable")
                          subtitle:kLang(@"profile_email_check_timeout")];
    });

    [authUser reloadWithCompletion:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || didFinishCheck) return;
            FIRUser *currentAfterReload = [FIRAuth auth].currentUser;
            BOOL sessionRevoked = ([error.domain isEqualToString:FIRAuthErrorDomain] &&
                                   (error.code == FIRAuthErrorCodeUserTokenExpired ||
                                    error.code == FIRAuthErrorCodeInvalidUserToken));
            if (![uid isEqualToString:currentAfterReload.uid]) {
                didFinishCheck = YES;
                [self pp_setProfileSaving:NO];
                [PPHUD dismiss];
                if (!currentAfterReload.uid.length || sessionRevoked) {
                    [PPAlertHelper showErrorIn:self
                                         title:kLang(@"profile_email_relogin_title")
                                      subtitle:kLang(@"profile_email_relogin_message")];
                }
                return;
            }
            if (error) {
                didFinishCheck = YES;
                [self pp_setProfileSaving:NO];
                [PPHUD dismiss];
                [PPAlertHelper showErrorIn:self
                                     title:kLang(sessionRevoked ? @"profile_email_relogin_title" : @"auth_profile_email_unavailable")
                                  subtitle:sessionRevoked ? kLang(@"profile_email_relogin_message") : (error.localizedDescription ?: kLang(@"SomethingWentWrong"))];
                return;
            }

            FIRUser *current = currentAfterReload;
            if (!current.emailVerified ||
                [current.email caseInsensitiveCompare:email] != NSOrderedSame) {
                didFinishCheck = YES;
                [self pp_setProfileSaving:NO];
                [PPHUD dismiss];
                [self pp_presentEmailVerificationPending:email uid:uid];
                return;
            }

            [current getIDTokenForcingRefresh:YES completion:^(__unused NSString *token, NSError *tokenError) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) self = weakSelf;
                    if (!self || didFinishCheck) return;
                    FIRUser *refreshedCurrent = [FIRAuth auth].currentUser;
                    BOOL tokenRevoked = ([tokenError.domain isEqualToString:FIRAuthErrorDomain] &&
                                         (tokenError.code == FIRAuthErrorCodeUserTokenExpired ||
                                          tokenError.code == FIRAuthErrorCodeInvalidUserToken));
                    if (![uid isEqualToString:refreshedCurrent.uid]) {
                        didFinishCheck = YES;
                        [self pp_setProfileSaving:NO];
                        [PPHUD dismiss];
                        if (!refreshedCurrent.uid.length || tokenRevoked) {
                            [PPAlertHelper showErrorIn:self
                                                 title:kLang(@"profile_email_relogin_title")
                                              subtitle:kLang(@"profile_email_relogin_message")];
                        }
                        return;
                    }
                    if (tokenError) {
                        didFinishCheck = YES;
                        [self pp_setProfileSaving:NO];
                        [PPHUD dismiss];
                        [PPAlertHelper showErrorIn:self
                                             title:kLang(tokenRevoked ? @"profile_email_relogin_title" : @"auth_profile_email_unavailable")
                                          subtitle:tokenRevoked ? kLang(@"profile_email_relogin_message") : (tokenError.localizedDescription ?: kLang(@"SomethingWentWrong"))];
                        return;
                    }

                    [UsrMgr reloadCurrentUserWithCompletion:^(UserModel *user, NSError *loadError) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            __strong typeof(weakSelf) self = weakSelf;
                            if (!self || didFinishCheck) return;
                            didFinishCheck = YES;
                            [self pp_setProfileSaving:NO];
                            [PPHUD dismiss];
                            if (![uid isEqualToString:[FIRAuth auth].currentUser.uid]) return;
                            if (loadError || !user) {
                                [PPAlertHelper showErrorIn:self
                                                     title:kLang(@"auth_profile_email_unavailable")
                                                  subtitle:loadError.localizedDescription ?: kLang(@"SomethingWentWrong")];
                                return;
                            }
                            self.pendingVerificationEmail = nil;
                            self.pendingVerificationUID = nil;
                            self.draftUserEmail = current.email ?: @"";
                            NSMutableDictionary *baseline = [self.profileDraftBaseline mutableCopy];
                            baseline[@"userEmail"] = self.draftUserEmail.lowercaseString;
                            self.profileDraftBaseline = baseline;
                            [self.formDataArray removeObjectForKey:@"UserEmail"];
                            [self pp_rebuildFormEngineFields];
                            [self.tableView reloadData];
                            [self pp_refreshProfileHeaderContent];
                            [self pp_refreshDraftBar];
                            [PPHUD showSuccess:kLang(@"profile_email_verified")];
                        });
                    }];
                });
            }];
        });
    }];
}

- (void)pp_showValidationErrorForField:(PPProfileFieldKind)fieldKind subtitle:(NSString *)subtitle
{
    NSString *key;
    NSString *message = kLang(@"PleaseFillFields");
    switch (fieldKind) {
        case PPProfileFieldKindUserName: key = @"userName"; message = kLang(@"profile_portrait_invalid_name"); break;
        case PPProfileFieldKindFirstName: key = @"firstName"; break;
        case PPProfileFieldKindLastName: key = @"lastName"; break;
        case PPProfileFieldKindMobile: key = @"mobileLocal"; message = kLang(@"profile_portrait_invalid_phone"); break;
        case PPProfileFieldKindEmail: key = @"userEmail"; message = kLang(@"profile_portrait_invalid_email"); break;
        case PPProfileFieldKindAbout: key = @"userAbout"; break;
        default: [PPAlertHelper showInfoIn:self title:message subtitle:subtitle]; return;
    }
    [self pp_editField:key error:message];
}

- (void)pp_showCountryValidationError
{
    [self pp_scrollToProfileSection:PPProfileSectionDetails];
    [self pp_presentCountryPicker];
}

#pragma mark - Phone Verification / Upload

- (void)uploadAvatar:(UIImage *)image
           forUserID:(NSString *)userID
          completion:(void (^)(NSURL * _Nullable url, NSError * _Nullable error))completion
{
    if (!image || userID.length == 0) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"app.profile" code:-1 userInfo:@{NSLocalizedDescriptionKey: @"Missing image or user id"}]);
        }
        return;
    }

    // Match the Storage rule's 10 MB ceiling before starting the upload.
    UIImage *uploadImage = image;
    CGFloat maxPixel = 1200.0;
    CGFloat sourcePixelWidth = image.size.width * image.scale;
    CGFloat sourcePixelHeight = image.size.height * image.scale;
    CGFloat maxDimension = MAX(sourcePixelWidth, sourcePixelHeight);
    if (maxDimension > maxPixel) {
        CGFloat scale = maxPixel / maxDimension;
        CGSize targetSize = CGSizeMake(
            MAX(1.0, round(sourcePixelWidth * scale)),
            MAX(1.0, round(sourcePixelHeight * scale))
        );
        UIGraphicsBeginImageContextWithOptions(targetSize, NO, 1.0);
        [image drawInRect:CGRectMake(0.0, 0.0, targetSize.width, targetSize.height)];
        UIImage *resizedImage = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        if (resizedImage) uploadImage = resizedImage;
    }

    NSUInteger maxUploadBytes = 9 * 1024 * 1024;
    CGFloat compression = 0.82;
    NSData *jpeg = UIImageJPEGRepresentation(uploadImage, compression);
    while (jpeg.length > maxUploadBytes && compression > 0.35) {
        compression = MAX(0.35, compression - 0.08);
        jpeg = UIImageJPEGRepresentation(uploadImage, compression);
    }
    if (jpeg.length == 0 || jpeg.length > maxUploadBytes) {
        NSError *encodingError = [NSError errorWithDomain:@"app.profile"
                                                     code:-2
                                                 userInfo:@{NSLocalizedDescriptionKey: kLang(@"profile_photo_upload_failed")}];
        if (completion) completion(nil, encodingError);
        return;
    }

    // User profile images must live under UsersImages/{uid}; this is the
    // owner-scoped path explicitly allowed by the deployed Storage rules.
    NSString *fileName = [NSString stringWithFormat:@"avatar_%@.jpg", [[NSUUID UUID] UUIDString]];
    NSString *path = [NSString stringWithFormat:@"UsersImages/%@/%@", userID, fileName];

    FIRStorage *storage = [FIRStorage storage];
    FIRStorageReference *ref = [[storage reference] child:path];

    FIRStorageMetadata *meta = [FIRStorageMetadata new];
    meta.contentType = @"image/jpeg";

    [ref putData:jpeg metadata:meta completion:^(FIRStorageMetadata * _Nullable metadata, NSError * _Nullable error) {
        if (error) {
            if (completion) {
                completion(nil, error);
            }
            return;
        }
        [ref downloadURLWithCompletion:^(NSURL * _Nullable URL, NSError * _Nullable error2) {
            if (completion) {
                completion(URL, error2);
            }
        }];
    }];
}

- (void)pp_presentPhoneVerificationForProfileMobileChange:(NSString *)newMobile
                                              completion:(void (^)(NSError * _Nullable error))completion
{
    NSString *safePhone = [self pp_trimmedString:newMobile];
    if (safePhone.length == 0) {
        if (completion) {
            NSError *invalidPhoneError = [NSError errorWithDomain:@"ProfileVC.PhoneUpdate"
                                                             code:1001
                                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_phone_required_message")}];
            completion(invalidPhoneError);
        }
        return;
    }

    // Lock the draft while the first code is requested. Once presented the
    // verification sheet owns interaction, including swipe-to-cancel.
    [self pp_setProfileSaving:YES];
    [PPHUD showLoading:kLang(@"auth_sending_code_title")];

    __weak typeof(self) weakSelf = self;
    NSString *owner = self.profileOwnerID;
    __block BOOL initialRequestFinished = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (initialRequestFinished || !weakSelf) return;
        initialRequestFinished = YES;
        [weakSelf pp_setProfileSaving:NO];
        [PPHUD dismiss];
        [PPAlertHelper showErrorIn:weakSelf title:kLang(@"auth_sending_code_failed_title") subtitle:kLang(@"save_timeout_message")];
    });
    __block NSString *currentVerificationID = @"";
    void (^sendCodeToPhone)(PPVerificationResendCompletion resendCompletion) = ^(PPVerificationResendCompletion resendCompletion) {
        [[FIRPhoneAuthProvider provider] verifyPhoneNumber:safePhone UIDelegate:nil completion:^(NSString * _Nullable verificationID, NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error || verificationID.length == 0) {
                    if (resendCompletion) {
                        NSError *resolvedError = error ?: [NSError errorWithDomain:@"ProfileVC.PhoneUpdate"
                                                                              code:1002
                                                                          userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_sending_code_failed_title")}];
                        resendCompletion(NO, resolvedError);
                    }
                    return;
                }

                currentVerificationID = verificationID ?: @"";

                if (resendCompletion) {
                    resendCompletion(YES, nil);
                }
            });
        }];
    };

    sendCodeToPhone(^(BOOL success, NSError * _Nullable error) {
        if (initialRequestFinished) return;
        initialRequestFinished = YES;
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            if (completion) {
                NSError *deallocatedError = [NSError errorWithDomain:@"ProfileVC.PhoneUpdate"
                                                                code:1003
                                                            userInfo:@{NSLocalizedDescriptionKey: kLang(@"error_session_expired")}];
                completion(deallocatedError);
            }
            return;
        }

        [self pp_setProfileSaving:NO];
        [PPHUD dismiss];
        if (![owner isEqualToString:PPCurrentUser.ID] || ![owner isEqualToString:[FIRAuth auth].currentUser.uid]) return;
        if (!success) {
            if (completion) {
                completion(error);
            }
            return;
        }

        DLog(@"[Auth][OTP] Presenting phone update verification | phoneLength=%lu", (unsigned long)safePhone.length);
        PPVerificationCodeViewController *vc = [[PPVerificationCodeViewController alloc] initWithPhone:safePhone];
        vc.verificationID = currentVerificationID;
        __weak PPVerificationCodeViewController *weakVerificationVC = vc;
        vc.onCodeVerificationRequested = ^(NSString *code, PPVerificationCodeCheckCompletion codeCompletion) {
            DLog(@"[Auth][OTP] Phone update verification submitted | codeLength=%lu", (unsigned long)code.length);
            NSString *verificationID = currentVerificationID ?: @"";
            if (verificationID.length == 0) {
                DLog(@"[Auth][OTP] Missing in-memory phone-update verification binding");
                NSError *missingVerificationError = [NSError errorWithDomain:@"ProfileVC.PhoneUpdate"
                                                                        code:1004
                                                                    userInfo:@{NSLocalizedDescriptionKey: kLang(@"invalid_code_message")}];
                if (codeCompletion) {
                    codeCompletion(NO, missingVerificationError);
                }
                return;
            }

            FIRUser *currentAuthUser = [FIRAuth auth].currentUser;
            if (!currentAuthUser || ![owner isEqualToString:currentAuthUser.uid] || ![owner isEqualToString:PPCurrentUser.ID]) {
                DLog(@"[Auth][OTP] The profile session changed during verification");
                NSError *authMissingError = [NSError errorWithDomain:@"ProfileVC.PhoneUpdate"
                                                                code:1005
                                                            userInfo:@{NSLocalizedDescriptionKey: kLang(@"PleaseRegister")}];
                if (codeCompletion) {
                    codeCompletion(NO, authMissingError);
                }
                return;
            }

            DLog(@"[Auth][OTP] Updating phone credential | hasUser=%d", currentAuthUser.uid.length > 0);
            FIRPhoneAuthCredential *credential = [[FIRPhoneAuthProvider provider] credentialWithVerificationID:verificationID verificationCode:code ?: @""];
            [currentAuthUser updatePhoneNumberCredential:credential completion:^(NSError * _Nullable updateError) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (updateError) {
                        DLog(@"[Auth][OTP] Phone credential update failed | domain=%@ code=%ld", updateError.domain ?: @"", (long)updateError.code);
                        if (codeCompletion) {
                            codeCompletion(NO, updateError);
                        }
                        return;
                    }

                    DLog(@"[Auth][OTP] Phone credential update succeeded");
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
        vc.onResendRequested = ^(PPVerificationResendCompletion resendCompletion) {
            sendCodeToPhone(resendCompletion);
        };

        [PPFunc presentSheetFrom:self sheetVC:vc detentStyle:PPSheetDetentStyleMediumOnly];
    });
}

#pragma mark - Logout / Language

- (void)logoutTapped
{
    // LeaveFeedbackViewController is the single confirmation surface for every logout entry point.
    [self pp_proceedWithLogout];
}

- (void)pp_proceedWithLogout
{
    NSString *lastSelectedLanguage = Language.currentLanguageCode;
    LeaveFeedbackViewController *feedbackVC = [[LeaveFeedbackViewController alloc] init];
    feedbackVC.onLogout = ^{
        [Language userSelectedLanguage:lastSelectedLanguage];
        [self applyLanguageChangeAndReloadUIFrom:self];
        [AppData stopAllListeners];
    };
    [feedbackVC pp_presentFrom:self];
}

- (void)applyLanguageChangeAndReloadUIFrom:(UIViewController *)sourceVC
{
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = [self keyWindow];
        if (!window) {
            return;
        }

        window.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];

        UIViewController *newRoot = [self buildRootController];
        if (!newRoot) {
            return;
        }

        [UIView transitionWithView:window
                          duration:0.35
                           options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{
            BOOL old = [UIView areAnimationsEnabled];
            [UIView setAnimationsEnabled:NO];
            window.rootViewController = newRoot;
            [window makeKeyAndVisible];
            [UIView setAnimationsEnabled:old];
        } completion:nil];
    });
}

- (UIWindow *)keyWindow
{
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (window.isKeyWindow) {
            return window;
        }
    }
    return UIApplication.sharedApplication.windows.firstObject;
}

- (UIViewController *)buildRootController
{
    return [[PPRootTabBarController alloc] init];
}

#pragma mark - Navigation Guard

- (BOOL)navigationShouldPopOnBackButton
{
    if (self.isSavingProfile) return NO;
    if (!self.showingSave) {
        return YES;
    }

    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showConfirmationIn:self
                                title:kLang(@"unsaved_changes_title")
                             subtitle:kLang(@"unsaved_changes_message")
                        confirmButton:kLang(@"leave_button")
                         cancelButton:kLang(@"stay_button")
                                 icon:nil
                         confirmBlock:^(NSString * _Nullable text, BOOL didConfirm) {
        if (!didConfirm) {
            return;
        }
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.showingSave = NO;
        [self.navigationController popViewControllerAnimated:YES];
    } cancelBlock:nil];
    return NO;
}

- (void)onBack
{
    if (self.isSavingProfile) return;
    if (self.showingSave) {
        [PPAlertHelper showConfirmationIn:self
                                    title:kLang(@"unsaved_changes_title")
                                 subtitle:kLang(@"unsaved_changes_message")
                            confirmButton:kLang(@"leave_button")
                             cancelButton:kLang(@"stay_button")
                                     icon:nil
                              confirmBlock:^(NSString * _Nullable text, BOOL didConfirm) {
            if (!didConfirm) {
                return;
            }
            [super onBack];
        } cancelBlock:nil];
        return;
    }

    [super onBack];
}

#pragma mark - Helpers

- (NSString *)pp_trimmedString:(id)value
{
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }
    return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (BOOL)pp_isValidEmail:(NSString *)email
{
    if (email.length == 0) {
        return YES;
    }
    NSString *pattern = @"^[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}$";
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"SELF MATCHES[c] %@", pattern];
    return [predicate evaluateWithObject:email];
}

- (NSString *)pp_digitsOnlyString:(NSString *)value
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

- (CountryCodeModel *)pp_countryFromStoredMobileNumber:(NSString *)mobile
{
    NSString *trimmed = [self pp_trimmedString:mobile];
    if (trimmed.length == 0 || ![trimmed hasPrefix:@"+"]) {
        return nil;
    }

    CountryCodeModel *best = nil;
    NSUInteger bestLength = 0;
    for (CountryCodeModel *candidate in self.contriesArray ?: @[]) {
        NSString *dial = [self pp_trimmedString:candidate.phoneCode];
        if (dial.length == 0 || ![dial hasPrefix:@"+"]) {
            continue;
        }
        if ([trimmed hasPrefix:dial] && dial.length > bestLength) {
            best = candidate;
            bestLength = dial.length;
        }
    }
    return best;
}

- (CountryCodeModel *)pp_countryWithISOCode:(NSString *)isoCode
{
    NSString *trimmedISO = [[self pp_trimmedString:isoCode] uppercaseString];
    if (trimmedISO.length != 2) {
        return nil;
    }

    for (CountryCodeModel *candidate in self.contriesArray ?: @[]) {
        NSString *candidateISO = [[self pp_trimmedString:candidate.isoCountryCode] uppercaseString];
        if ([candidateISO isEqualToString:trimmedISO]) {
            return candidate;
        }
    }
    return nil;
}

- (CountryCodeModel *)pp_qatarCountry
{
    CountryCodeModel *qatar = [self pp_countryWithISOCode:@"QA"];
    return qatar ?: self.contriesArray.firstObject;
}

- (NSString *)pp_localPhonePartFromE164:(NSString *)mobile dialCode:(NSString *)dialCode
{
    NSString *trimmedMobile = [self pp_trimmedString:mobile];
    NSString *trimmedDialCode = [self pp_trimmedString:dialCode];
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

    NSString *dialDigits = [[self pp_trimmedString:dialCode] stringByReplacingOccurrencesOfString:@"+" withString:@""];
    if (dialDigits.length > 0) {
        if ([digits hasPrefix:dialDigits] || [raw hasPrefix:@"+"]) {
            return [NSString stringWithFormat:@"+%@", digits];
        }
        return [NSString stringWithFormat:@"+%@%@", dialDigits, digits];
    }
    return [NSString stringWithFormat:@"+%@", digits];
}

- (BOOL)pp_authUser:(FIRUser *)authUser hasProviderID:(NSString *)providerID
{
    NSString *targetProviderID = [[self pp_trimmedString:providerID] lowercaseString];
    if (!authUser || targetProviderID.length == 0) {
        return NO;
    }

    for (id<FIRUserInfo>provider in authUser.providerData) {
        NSString *candidate = [[self pp_trimmedString:provider.providerID] lowercaseString];
        if ([candidate isEqualToString:targetProviderID]) {
            return YES;
        }
    }
    return NO;
}

@end
