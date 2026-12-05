//
//  ProfileVC.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 06/08/2024.
//

#import "ProfileVC.h"
#import "PPPermissionHelper.h"
#import "PPVerificationCodeViewController.h"
#import "PPSelectOptionViewController.h"
#import "SettingVC.h"
#import "PPPetProfilesViewController.h"
#import "PPModernAvatarRenderer.h"
#import "PPRootTabBarController.h"


#import "PPProfileTextFieldCell.h"
#import "PPProfilePhoneCell.h"
#import "PPProfileTextViewCell.h"
#import "PPProfileSelectorCell.h"
#import "PPProfileAddressCell.h"
#import "PPProfileActionCell.h"
#import "PPFormEngine.h"



// ...


#define PPDispatchMain(block) dispatch_async(dispatch_get_main_queue(), block)

@import FirebaseAuth;
@import FirebaseStorage;
@import PhotosUI;

// The profile hides the root dock and is pinned to the safe area.
static CGFloat PPProfileBottomBarClearance(void) {
    return 16.0;
}







@interface PPProfileFormEngineCell : UITableViewCell
- (void)attachFormEngineView:(PPFormEngineView *)formEngineView;
@end

@implementation PPProfileFormEngineCell {
    __weak PPFormEngineView *_currentFormEngineView;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.preservesSuperviewLayoutMargins = NO;
        self.contentView.preservesSuperviewLayoutMargins = NO;
    }
    return self;
}

- (void)attachFormEngineView:(PPFormEngineView *)formEngineView
{
    if (!formEngineView) return;
    if (_currentFormEngineView == formEngineView && formEngineView.superview == self.contentView) return;

    if (_currentFormEngineView && _currentFormEngineView.superview == self.contentView) {
        [_currentFormEngineView removeFromSuperview];
    }
    _currentFormEngineView = formEngineView;

    formEngineView.translatesAutoresizingMaskIntoConstraints = NO;
    formEngineView.backgroundColor = AppForgroundColr;
    formEngineView.layer.cornerRadius = PPCornerCard;
    formEngineView.layer.borderWidth = 0.5;
    [formEngineView pp_setBorderColor:[UIColor.separatorColor colorWithAlphaComponent:0.13]];
    formEngineView.layer.cornerCurve = kCACornerCurveContinuous;
    [self.contentView addSubview:formEngineView];

    [NSLayoutConstraint activateConstraints:@[
        [formEngineView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:4.0],
        [formEngineView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8.0],
        [formEngineView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16.0],
        [formEngineView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16.0]
    ]];
}

@end

@interface ProfileVC ()<UITableViewDelegate, UITableViewDataSource, UITextFieldDelegate, UITextViewDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate, AddressFormVCDelegate, TOCropViewControllerDelegate, PHPickerViewControllerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) PPFormEngineView *detailsFormView;
@property (nonatomic, strong) PPFormEngineView *contactFormView;
@property (nonatomic, assign) NSInteger petProfilesCount;
@property (nonatomic, strong) NSArray<PPAddressModel *> *addresses;
@property (nonatomic, strong) id<FIRListenerRegistration> addressListener;
@property (nonatomic, strong) NSMutableArray<CountryCodeModel *> *contriesArray;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *formDataArray;
@property (nonatomic, strong) CountryCodeModel *selectedCountry;

@property (nonatomic, copy) NSString *draftUserName;
@property (nonatomic, copy) NSString *draftFirstName;
@property (nonatomic, copy) NSString *draftLastName;
@property (nonatomic, copy) NSString *draftUserEmail;
@property (nonatomic, copy) NSString *draftUserAbout;
@property (nonatomic, copy) NSString *draftMobileLocal;

@property (nonatomic, assign) BOOL showingSave;
@property (nonatomic, assign) BOOL isSavingProfile;
@property (nonatomic, assign) BOOL suppressEditTracking;
@property (nonatomic, copy) NSDictionary<NSString *, id> *profileDraftBaseline;

@property (nonatomic, strong) UIView *headerRoot;
@property (nonatomic, strong) UIStackView *headerIdentityRow;
@property (nonatomic, strong) NSLayoutConstraint *headerIdentityFullWidth;
@property (nonatomic, strong) UIView *headerCardView;
@property (nonatomic, strong) CAGradientLayer *profileIdentityAtmosphere;
@property (nonatomic, strong) UILabel *headerEyebrowLabel;
@property (nonatomic, strong) UILabel *headerNameLabel;
@property (nonatomic, strong) UILabel *headerHandleLabel;
@property (nonatomic, strong) UILabel *headerMetaLabel;
@property (nonatomic, strong) UILabel *headerDraftStatusLabel;
@property (nonatomic, strong) UIStackView *profileWorkspaceShortcuts;
@property (nonatomic, strong) RoundedImageViewWithShadow *avatarIMV;
@property (nonatomic, strong) UIButton *addPhotoBtn;
@property (nonatomic, strong, nullable) UIImage *pendingAvatarImage;
@property (nonatomic, strong) NSMutableSet<NSString *> *animatedCellKeys;
@property (nonatomic, assign) BOOL needsProfileEntranceAnimation;
@property (nonatomic, assign) BOOL isRunningProfileEntranceAnimation;
@property (nonatomic, assign) BOOL allowsCellDisplayAnimation;
@property (nonatomic, assign) NSUInteger profileEntranceAnimationToken;
@end

@implementation ProfileVC

#pragma mark - Appearance

- (UIColor *)pp_profileCanvasColor
{
    return AppBackgroundClr;
}

- (UIColor *)pp_profileSurfaceColor
{
    return AppForgroundColr;
}

- (UIColor *)pp_profileSurfaceBorderColor
{
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat alpha = tc.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.12 : 0.055;
        return [UIColor colorWithWhite:tc.userInterfaceStyle == UIUserInterfaceStyleDark ? 1.0 : 0.0
                                  alpha:alpha];
    }];
}

- (UIColor *)pp_profileDestructiveSurfaceColor
{
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return [UIColor.systemRedColor colorWithAlphaComponent:tc.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.24 : 0.10];
    }];
}

- (UIColor *)pp_profileHeroAccentColor
{
    return AppPrimaryClr ?: UIColor.systemOrangeColor;
}

- (void)pp_applyProfileHeroBackgroundPalette
{
    self.headerCardView.backgroundColor = AppForgroundColr;
    self.headerCardView.layer.borderWidth = 0.5;
    [self.headerCardView pp_setBorderColor:[self pp_profileSurfaceBorderColor]];
    self.headerCardView.layer.shadowOpacity = 0;
    UIColor *accent = [[self pp_profileHeroAccentColor] resolvedColorWithTraitCollection:self.traitCollection];
    CGFloat strength = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.10 : 0.035;
    self.profileIdentityAtmosphere.colors = @[(id)[accent colorWithAlphaComponent:strength].CGColor,
                                              (id)[accent colorWithAlphaComponent:0.025].CGColor,
                                              (id)UIColor.clearColor.CGColor];
}

- (void)pp_applyProfileCanvasBackground
{
    UIColor *canvasColor = [self pp_profileCanvasColor];
    self.view.backgroundColor = canvasColor;
    self.view.opaque = YES;
    self.navigationController.view.backgroundColor = AppClearClr;

    if (!self.tableView) {
        return;
    }

    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.opaque = NO;
    self.tableView.alwaysBounceVertical = YES;

    UIView *backgroundView = self.tableView.backgroundView;
    if (!backgroundView) {
        backgroundView = [[UIView alloc] initWithFrame:self.tableView.bounds];
        backgroundView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.tableView.backgroundView = backgroundView;
    }
    backgroundView.backgroundColor = canvasColor;
}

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
    self.animatedCellKeys = [NSMutableSet set];
    self.addresses = PPCurrentUser.Addresses ?: @[];
    self.suppressEditTracking = YES;

    [self pp_prepareDraftState];
    [self pp_initFormEngineViews];
    [self pp_buildTableView];
    [self setupHeaderUI];
    [self pp_applyProfileCanvasBackground];
    [self pp_refreshProfileHeaderContent];
    [self listenToAddresses];
    [self pp_captureProfileDraftBaseline];
    self.showingSave = NO;
    self.suppressEditTracking = NO;
    [self pp_refreshRightNavSaveState];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    if ([self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(PPRootTabBarController *)self.tabBarController setPremiumTabDockViewHidden:YES animation:animated];
    }
    self.view.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    self.tableView.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    [self.animatedCellKeys removeAllObjects];
    self.profileEntranceAnimationToken += 1;
    self.needsProfileEntranceAnimation = YES;
    self.isRunningProfileEntranceAnimation = NO;
    self.allowsCellDisplayAnimation = NO;

    if (!UserManager.sharedManager.isUserLoggedIn) {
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
    [self pp_applyProfileCanvasBackground];
    [self pp_applyProfileHeroBackgroundPalette];
    [self pp_refreshAvatarImageView];
    [self.tableView reloadData];

    __weak typeof(self) weakSelf = self;
    [[UserManager sharedManager] fetchPetProfilesForCurrentUserWithCompletion:^(NSArray<PPPetProfile *> * _Nullable pets, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.petProfilesCount = pets.count;
            if (weakSelf.isViewLoaded) {
                // Use reloadData to avoid NSInternalInconsistencyException when the
                // address listener has already mutated self.addresses (section 2 row
                // count) between the prior reloadData and this callback.
                [weakSelf.tableView reloadData];
            }
        });
    }];

}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    self.tableView.contentInset = UIEdgeInsetsMake(6.0, 0.0, PPProfileBottomBarClearance(), 0.0);
    self.tableView.scrollIndicatorInsets = UIEdgeInsetsMake(6.0, 0.0, PPProfileBottomBarClearance(), 0.0);
    // Native navigation provides the entrance; never hide or replay editable rows.
    self.needsProfileEntranceAnimation = NO;
    self.isRunningProfileEntranceAnimation = NO;
    self.allowsCellDisplayAnimation = YES;
    for (UITableViewCell *cell in self.tableView.visibleCells) {
        [self pp_finishDisplayAnimationStateForCell:cell];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    self.isRunningProfileEntranceAnimation = NO;
    self.allowsCellDisplayAnimation = NO;
    [PPHUD dismiss];
    if ((self.isMovingFromParentViewController || self.isBeingDismissed) &&
        [self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(PPRootTabBarController *)self.tabBarController setPremiumTabDockViewHidden:NO animation:animated];
    }
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self pp_refreshProfileHeaderContent];
    CGFloat headerWidth = CGRectGetWidth(self.tableView.bounds);
    if (headerWidth <= 0.0) {
        headerWidth = CGRectGetWidth(self.view.bounds);
    }
    BOOL stackVertically = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) || headerWidth < 330.0;
    UILayoutConstraintAxis nextAxis = stackVertically ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    if (self.headerIdentityRow.axis != nextAxis) {
        self.headerIdentityFullWidth.active = NO;
        self.headerIdentityRow.axis = nextAxis;
        self.headerIdentityRow.alignment = stackVertically ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
        self.headerIdentityFullWidth.active = stackVertically;
    }
    CGRect headerBounds = self.headerRoot.bounds;
    BOOL headerWidthChanged = fabs(headerBounds.size.width - headerWidth) > 0.5;
    if (headerWidthChanged) {
        headerBounds.size.width = headerWidth;
        self.headerRoot.bounds = headerBounds;
    }
    self.profileWorkspaceShortcuts.axis = stackVertically ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    [self.headerRoot setNeedsLayout];
    [self.headerRoot layoutIfNeeded];
    CGFloat headerHeight = [self.headerRoot systemLayoutSizeFittingSize:CGSizeMake(headerWidth, UILayoutFittingCompressedSize.height)
                                        withHorizontalFittingPriority:UILayoutPriorityRequired
                                              verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
    CGRect frame = self.headerRoot.frame;
    frame.size.width = headerWidth;
    frame.size.height = headerHeight;
    if (fabs(self.headerRoot.frame.size.height - headerHeight) > 0.5 ||
        headerWidthChanged) {
        self.headerRoot.frame = frame;
        self.tableView.tableHeaderView = self.headerRoot;
    }

    
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.profileIdentityAtmosphere.frame = self.headerCardView.bounds;
    [CATransaction commit];

    self.avatarIMV.layer.borderWidth = 0.5;
    UIColor *avatarBorderDynamic = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat a = (tc.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.86 * 0.18 : 0.86;
        return [[UIColor whiteColor] colorWithAlphaComponent:a];
    }];
    [self.avatarIMV pp_setBorderColor:avatarBorderDynamic];

    UIColor *editBadgeBorderDynamic = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return AppBackgroundClrDarker;
        }
        return UIColor.whiteColor;
    }];
    [self.addPhotoBtn pp_setBorderColor:editBadgeBorderDynamic];
    [self.addPhotoBtn pp_setShadowColor:[UIColor colorWithWhite:0.0 alpha:1.0]];
    self.addPhotoBtn.layer.shadowOpacity = 0.0;
    self.addPhotoBtn.layer.shadowRadius = 6.0;
    self.addPhotoBtn.layer.shadowOffset = CGSizeMake(0.0, 2.0);

    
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

- (NSString *)pp_animationKeyForIndexPath:(NSIndexPath *)indexPath
{
    if (!indexPath) {
        return @"";
    }
    return [NSString stringWithFormat:@"%ld-%ld", (long)indexPath.section, (long)indexPath.row];
}

- (NSArray<UITableViewCell *> *)pp_sortedVisibleProfileCells
{
    NSArray<UITableViewCell *> *visibleCells = self.tableView.visibleCells ?: @[];
    return [visibleCells sortedArrayUsingComparator:^NSComparisonResult(UITableViewCell *cell1, UITableViewCell *cell2) {
        CGFloat y1 = CGRectGetMinY(cell1.frame);
        CGFloat y2 = CGRectGetMinY(cell2.frame);
        if (fabs(y1 - y2) < 0.5) {
            NSIndexPath *indexPath1 = [self.tableView indexPathForCell:cell1];
            NSIndexPath *indexPath2 = [self.tableView indexPathForCell:cell2];
            if (indexPath1.section == indexPath2.section) {
                if (indexPath1.row == indexPath2.row) {
                    return NSOrderedSame;
                }
                return indexPath1.row < indexPath2.row ? NSOrderedAscending : NSOrderedDescending;
            }
            return indexPath1.section < indexPath2.section ? NSOrderedAscending : NSOrderedDescending;
        }
        return y1 < y2 ? NSOrderedAscending : NSOrderedDescending;
    }];
}

- (void)pp_finishDisplayAnimationStateForCell:(UITableViewCell *)cell
{
    if (!cell) {
        return;
    }

    cell.alpha = 1.0;
    cell.transform = CGAffineTransformIdentity;
}

- (void)pp_prepareDisplayAnimationStateForCell:(UITableViewCell *)cell
{
    if (!cell) {
        return;
    }

    cell.alpha = 0.0;
    cell.transform = CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, 18.0),
                                             CGAffineTransformMakeScale(0.985, 0.985));
}

- (void)pp_animateProfileDisplayCell:(UITableViewCell *)cell
                         atIndexPath:(NSIndexPath *)indexPath
                               delay:(NSTimeInterval)delay
{
    if (!cell || !indexPath) {
        return;
    }

    NSString *animationKey = [self pp_animationKeyForIndexPath:indexPath];
    if (animationKey.length == 0) {
        [self pp_finishDisplayAnimationStateForCell:cell];
        return;
    }

    if ([self.animatedCellKeys containsObject:animationKey]) {
        [self pp_finishDisplayAnimationStateForCell:cell];
        return;
    }

    [self.animatedCellKeys addObject:animationKey];

    if ([self pp_profileReduceMotionEnabled]) {
        [self pp_finishDisplayAnimationStateForCell:cell];
        return;
    }

    [self pp_prepareDisplayAnimationStateForCell:cell];
    [UIView animateWithDuration:0.40
                          delay:delay
         usingSpringWithDamping:0.92
          initialSpringVelocity:0.08
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                     animations:^{
        [self pp_finishDisplayAnimationStateForCell:cell];
    } completion:nil];
}

- (void)pp_runProfileEntranceAnimationIfNeeded
{
    if (!self.needsProfileEntranceAnimation || !self.isViewLoaded || !self.view.window) {
        return;
    }

    self.needsProfileEntranceAnimation = NO;
    self.isRunningProfileEntranceAnimation = YES;
    self.allowsCellDisplayAnimation = NO;

    NSArray<UITableViewCell *> *visibleCells = [self pp_sortedVisibleProfileCells];
    NSUInteger animationToken = self.profileEntranceAnimationToken;

    if ([self pp_profileReduceMotionEnabled]) {
        for (UITableViewCell *cell in visibleCells) {
            NSIndexPath *indexPath = [self.tableView indexPathForCell:cell];
            NSString *animationKey = [self pp_animationKeyForIndexPath:indexPath];
            if (animationKey.length > 0) {
                [self.animatedCellKeys addObject:animationKey];
            }
            [self pp_finishDisplayAnimationStateForCell:cell];
        }
        self.isRunningProfileEntranceAnimation = NO;
        self.allowsCellDisplayAnimation = YES;
        return;
    }

    [visibleCells enumerateObjectsUsingBlock:^(UITableViewCell *cell, NSUInteger idx, BOOL *stop) {
        NSIndexPath *indexPath = [self.tableView indexPathForCell:cell];
        [self pp_animateProfileDisplayCell:cell atIndexPath:indexPath delay:(0.04 + (idx * 0.045))];
    }];

    NSTimeInterval completionDelay = MAX(0.40, 0.04 + (MAX((NSInteger)visibleCells.count - 1, 0) * 0.045) + 0.40);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(completionDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.profileEntranceAnimationToken != animationToken) {
            return;
        }
        self.isRunningProfileEntranceAnimation = NO;
        self.allowsCellDisplayAnimation = YES;
    });
}

#pragma mark - Setup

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
    tableView.contentInset = UIEdgeInsetsMake(6.0, 0.0, PPProfileBottomBarClearance(), 0.0);
    tableView.scrollIndicatorInsets = UIEdgeInsetsMake(6.0, 0.0, PPProfileBottomBarClearance(), 0.0);
    if (@available(iOS 15.0, *)) {
        tableView.sectionHeaderTopPadding = 0.0;
    }

    [tableView registerClass:PPProfileFormEngineCell.class forCellReuseIdentifier:@"PPProfileDetailsFormCell"];
    [tableView registerClass:PPProfileFormEngineCell.class forCellReuseIdentifier:@"PPProfileContactFormCell"];
    [tableView registerClass:PPProfileTextFieldCell.class forCellReuseIdentifier:@"PPProfileTextFieldCell"];
    [tableView registerClass:PPProfilePhoneCell.class forCellReuseIdentifier:@"PPProfilePhoneCell"];
    [tableView registerClass:PPProfileTextViewCell.class forCellReuseIdentifier:@"PPProfileTextViewCell"];
    [tableView registerClass:PPProfileSelectorCell.class forCellReuseIdentifier:@"PPProfileSelectorCell"];
    [tableView registerClass:PPProfileAddressCell.class forCellReuseIdentifier:@"PPProfileAddressCell"];
    [tableView registerClass:PPProfileActionCell.class forCellReuseIdentifier:@"PPProfileActionCell"];

    [self.view addSubview:tableView];
    [NSLayoutConstraint activateConstraints:@[
        [tableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [tableView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [tableView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [tableView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor]
    ]];
    self.tableView = tableView;
}

// SOV11 Identity Passport: calm, legible editing surfaces scoped to this screen.
- (UIColor *)pp_profileFieldSurfaceColor
{
    return [UIColor ppSecondarySurface];
}

- (PPFormStyle *)pp_profileFormStyle
{
    PPFormStyle *style = [PPFormStyle defaultStyle];
    // Keep standard error sizing; the host supplies a single section surface.
    style.groupedMode = NO;
    style.hideAccentStrip = YES;
    style.cardBackgroundColor = UIColor.clearColor;
    style.cardBorderColor = UIColor.clearColor;
    style.cardBorderWidth = 0.0;
    style.fieldBackgroundColor = [self pp_profileFieldSurfaceColor];
    style.fieldBorderColor = [self pp_profileSurfaceBorderColor];
    style.fieldBorderWidth = 0.5;
    style.accentColor = AppPrimaryClr;
    style.primaryTextColor = AppPrimaryTextClr ?: UIColor.labelColor;
    style.secondaryTextColor = UIColor.secondaryLabelColor;
    style.titleFont = [GM boldFontWithSize:PPFontSubheadline];
    style.inputFont = [GM MidFontWithSize:PPFontBody];
    style.placeholderFont = [GM MidFontWithSize:PPFontBody];
    style.errorFont = [GM MidFontWithSize:PPFontFootnote];
    style.fieldCornerRadius = PPCornerSmall;
    style.fieldLeading = PPSpaceMD;
    style.fieldTrailing = PPSpaceMD;
    style.accentTop = PPSpaceSM;
    style.titleToFieldSpacing = PPSpaceXS;
    style.fieldHorizontalInset = PPSpaceMD;
    style.fieldTopInset = PPSpaceSM;
    style.fieldBottomInset = PPSpaceSM;
    style.rowBottomInset = 3.0;
    style.errorTopSpacing = 4.0;
    style.stackSpacing = 4.0;
    style.minimumSingleLineFieldHeight = PPTouchTargetMin;
    style.minimumTextViewFieldHeight = 84.0;
    style.shadowOpacity = 0.0;
    style.shadowRadius = 0.0;
    style.shadowOffset = CGSizeZero;
    return style;
}

- (void)pp_initFormEngineViews
{
    PPFormStyle *style = [self pp_profileFormStyle];

    self.detailsFormView = [[PPFormEngineView alloc] initWithStyle:style];
    self.detailsFormView.translatesAutoresizingMaskIntoConstraints = NO;

    self.contactFormView = [[PPFormEngineView alloc] initWithStyle:style];
    self.contactFormView.translatesAutoresizingMaskIntoConstraints = NO;

    [self pp_rebuildFormEngineFields];
}

- (void)pp_rebuildFormEngineFields
{
    __weak typeof(self) weakSelf = self;

    // --- User Details Form ---
    PPFormFieldConfig *username = [PPFormFieldConfig fieldWithIdentifier:@"username"
                                                                   title:(kLang(@"UserName_Palce") ?: @"Username")
                                                             placeholder:(kLang(@"UserName_Palce") ?: @"Username")
                                                               inputType:PPFormInputTypeText];
    username.value = self.draftUserName ?: @"";
    username.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftUserName = value ?: @"";
        [self setformDataArray:value forKey:@"UserName"];
        [self.detailsFormView setErrorText:nil forIdentifier:@"username"];
        [self pp_refreshProfileHeaderContent];
        [self markFormAsEdited];
    };

    PPFormFieldConfig *firstname = [PPFormFieldConfig fieldWithIdentifier:@"firstname"
                                                                    title:(kLang(@"firstName_Palce") ?: @"First Name")
                                                              placeholder:(kLang(@"Enter_First_Name") ?: @"Enter First Name")
                                                                inputType:PPFormInputTypeText];
    firstname.value = self.draftFirstName ?: @"";
    firstname.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftFirstName = value ?: @"";
        [self setformDataArray:value forKey:@"firstName"];
        [self.detailsFormView setErrorText:nil forIdentifier:@"firstname"];
        [self pp_refreshProfileHeaderContent];
        [self markFormAsEdited];
    };

    PPFormFieldConfig *lastname = [PPFormFieldConfig fieldWithIdentifier:@"lastname"
                                                                   title:(kLang(@"LastName_Palce") ?: @"Last Name")
                                                             placeholder:(kLang(@"Enter_Last_Name") ?: @"Enter Last Name")
                                                               inputType:PPFormInputTypeText];
    lastname.value = self.draftLastName ?: @"";
    lastname.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftLastName = value ?: @"";
        [self setformDataArray:value forKey:@"LastName"];
        [self.detailsFormView setErrorText:nil forIdentifier:@"lastname"];
        [self pp_refreshProfileHeaderContent];
        [self markFormAsEdited];
    };

    [self.detailsFormView setFields:@[username, firstname, lastname]];

    // --- Contact Details Form ---
    NSString *countryName = [self pp_trimmedString:self.selectedCountry.country];
    if (countryName.length == 0) {
        countryName = kLang(@"TapToSelect") ?: @"Tap to Select";
    }

    PPFormFieldConfig *country = [PPFormFieldConfig fieldWithIdentifier:@"country"
                                                                  title:(kLang(@"code_Palce") ?: @"Country Code")
                                                            placeholder:(kLang(@"TapToSelect") ?: @"Tap to Select")
                                                              inputType:PPFormInputTypePicker];
    country.value = countryName;
    country.pickerTapBlock = ^(PPFormFieldConfig *config, PPFormFieldRowView *row) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self pp_presentCountryPicker];
    };

    PPFormFieldConfig *mobile = [PPFormFieldConfig fieldWithIdentifier:@"mobile"
                                                                 title:(kLang(@"MobileNo_Palce") ?: @"Mobile Number")
                                                           placeholder:(kLang(@"MobileNo_Palce") ?: @"Mobile Number")
                                                             inputType:PPFormInputTypePhone];
    mobile.value = self.draftMobileLocal ?: @"";
    mobile.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftMobileLocal = value ?: @"";
        NSString *countryCode = [self pp_trimmedString:self.selectedCountry.phoneCode];
        NSString *localNumber = [self pp_trimmedString:value];
        NSString *combined = localNumber.length > 0 ? [NSString stringWithFormat:@"%@%@", countryCode ?: @"", localNumber] : @"";
        [self setformDataArray:combined forKey:@"MobileNo"];
        [self setformDataArray:localNumber forKey:kMobileNoRow];
        [self.contactFormView setErrorText:nil forIdentifier:@"mobile"];
        [self pp_refreshProfileHeaderContent];
        [self markFormAsEdited];
    };

    PPFormFieldConfig *email = [PPFormFieldConfig fieldWithIdentifier:@"email"
                                                                title:(kLang(@"UserEmail_Palce") ?: @"Email Address")
                                                          placeholder:(kLang(@"UserEmail_Palce") ?: @"Email Address")
                                                            inputType:PPFormInputTypeText];
    email.keyboardType = UIKeyboardTypeEmailAddress;
    email.value = self.draftUserEmail ?: @"";
    email.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftUserEmail = value ?: @"";
        [self setformDataArray:value forKey:@"UserEmail"];
        [self.contactFormView setErrorText:nil forIdentifier:@"email"];
        [self pp_refreshProfileHeaderContent];
        [self markFormAsEdited];
    };

    PPFormFieldConfig *about = [PPFormFieldConfig fieldWithIdentifier:@"about"
                                                                title:(kLang(@"UserAbout_Palce") ?: @"About / Bio")
                                                          placeholder:(kLang(@"UserAbout_Palce") ?: @"Tell us about yourself...")
                                                            inputType:PPFormInputTypeTextView];
    about.value = self.draftUserAbout ?: @"";
    about.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.draftUserAbout = value ?: @"";
        [self setformDataArray:value forKey:@"UserAbout"];
        [self.contactFormView setErrorText:nil forIdentifier:@"about"];
        [self markFormAsEdited];
    };

    [self.contactFormView setFields:@[country, mobile, email, about]];
    [self pp_applyProfileFieldAccessibility];
}

- (void)pp_applyProfileFieldAccessibility
{
    for (PPFormEngineView *form in @[self.detailsFormView, self.contactFormView]) {
        for (PPFormFieldConfig *field in form.fields) {
            PPFormFieldRowView *row = [form rowForIdentifier:field.identifier];
            row.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[GM boldFontWithSize:PPFontSubheadline]];
            row.titleLabel.adjustsFontForContentSizeCategory = YES;
            row.titleLabel.numberOfLines = 0;
            row.titleLabel.adjustsFontSizeToFitWidth = NO;
            row.textField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM MidFontWithSize:PPFontBody]];
            row.textField.adjustsFontForContentSizeCategory = YES;
            row.textField.accessibilityLabel = field.title;
            row.textView.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[GM MidFontWithSize:PPFontBody]];
            row.textView.adjustsFontForContentSizeCategory = YES;
            row.textView.textAlignment = Language.alignmentForCurrentLanguage;
            row.textView.accessibilityLabel = field.title;
            row.pickerButton.accessibilityLabel = field.title;
            row.pickerButton.accessibilityValue = field.value;
            if (row.pickerButton) row.textField.isAccessibilityElement = NO;
        }
    }
}

- (void)pp_prepareDraftState
{
    self.contriesArray = [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]];
    self.selectedCountry = [self pp_resolvedSelectedCountry];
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
    if (countryByID && countryByMobile && ![[self pp_trimmedString:countryByID.phoneCode] isEqualToString:[self pp_trimmedString:countryByMobile.phoneCode]]) {
        NSString *storedMobile = [self pp_trimmedString:PPCurrentUser.MobileNo];
        if ([storedMobile hasPrefix:[self pp_trimmedString:countryByMobile.phoneCode]]) {
            resolved = countryByMobile;
        }
    }
    return resolved ?: [self pp_qatarCountry];
}

- (void)pp_loadDraftValuesFromUser:(UserModel *)user
{
    self.draftUserName = [self pp_trimmedString:user.UserName];
    self.draftFirstName = [self pp_trimmedString:user.FirstName];
    self.draftLastName = [self pp_trimmedString:user.LastName];
    self.draftUserEmail = [self pp_trimmedString:user.UserEmail];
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
    [self pp_loadDraftValuesFromUser:PPCurrentUser];
    [self pp_rebuildFormEngineFields];
    [self.formDataArray removeAllObjects];
    [self setformDataArray:@(self.selectedCountry.ID) forKey:@"CountryID"];
    [self pp_captureProfileDraftBaseline];
    self.pendingAvatarImage = nil;
    self.suppressEditTracking = NO;
    [self pp_refreshAvatarImageView];
    [self.tableView reloadData];
    [self pp_refreshProfileHeaderContent];
    [self pp_refreshRightNavSaveState];
}

- (void)pp_refreshAvatarImageView
{
    if (self.pendingAvatarImage) {
        self.avatarIMV.imageView.image = self.pendingAvatarImage;
        return;
    }
    NSURL *avatarURL = PPCurrentUser.UserImageUrl;
    if (avatarURL.absoluteString.length > 0) {
        [GM setImageFromUrlString:PPSafeString(avatarURL.absoluteString)
                        imageView:self.avatarIMV.imageView
                          phImage:@"person.crop.circle.fill"];
    } else {
        self.avatarIMV.imageView.image =
            [PPModernAvatarRenderer avatarImageForName:PPCurrentUser.UserName size:72];
    }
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
        @"countryID": @((long)(country ? country.ID : 0))
    };
}

- (void)pp_captureProfileDraftBaseline
{
    self.profileDraftBaseline = [self pp_profileDraftSnapshot];
}

- (BOOL)pp_hasPendingProfileChanges
{
    if (self.pendingAvatarImage != nil) {
        return YES;
    }

    NSDictionary<NSString *, id> *currentSnapshot = [self pp_profileDraftSnapshot];
    if (!self.profileDraftBaseline) {
        return currentSnapshot.count > 0;
    }
    return ![self.profileDraftBaseline isEqualToDictionary:currentSnapshot];
}

- (void)pp_refreshRightNavSaveState
{
    BOOL hasChanges = [self pp_hasPendingProfileChanges];
    self.showingSave = hasChanges;
    self.headerDraftStatusLabel.text = kLang((hasChanges ? @"profile_workspace_unsaved" : @"profile_workspace_no_changes"));
    self.headerDraftStatusLabel.textColor = hasChanges ? [UIColor ppAccentText] : AppSecondaryTextClr;
    self.navigationItem.rightBarButtonItem = nil;
    if (hasChanges) {
        [self pp_showSaveButton];
    } else {
        [self pp_navBarRemoveButtonForKey:@"saveOrLogout"];
        [self pp_navBarHideButtonForKey:@"saveOrLogout" hidden:YES animated:NO];
    }
}

- (void)markFormAsEdited
{
    if (self.suppressEditTracking) {
        return;
    }
    [self pp_refreshRightNavSaveState];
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

- (void)pp_showSaveButton
{
    self.navigationItem.rightBarButtonItem = nil;

    UIButton *saveButton = [self pp_ButtonWithSystemName:@"checkmark" action:@selector(updateUserData)];
    saveButton.accessibilityLabel = kLang(@"Save");
    [self pp_navBarRemoveButtonForKey:@"saveOrLogout"];
    [self pp_navBarAddActionButton:saveButton key:@"saveOrLogout"];
}

- (void)pp_showLogoutButton
{
    self.navigationItem.rightBarButtonItem = nil;

    UIButton *logoutButton = [self pp_ButtonWithSystemName:@"power" action:@selector(logoutTapped)];
    logoutButton.accessibilityLabel = kLang(@"logout");
    [self pp_navBarRemoveButtonForKey:@"saveOrLogout"];
    [self pp_navBarAddActionButton:logoutButton key:@"saveOrLogout"];
}

- (void)BellowIos26Buttons
{
    self.navigationItem.hidesBackButton = YES;
    self.navigationItem.leftBarButtonItem = nil;
    self.navigationItem.rightBarButtonItem = nil;
    self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"" style:UIBarButtonItemStylePlain target:nil action:nil];
    if (@available(iOS 14.0, *)) {
        self.navigationItem.backButtonTitle = @"";
    }

    [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto button:nil title:kLang(@"UserProfile") showBack:YES];
    [self pp_refreshRightNavSaveState];
}

- (void)pp_setProfileSaving:(BOOL)isSaving
{
    self.isSavingProfile = isSaving;
    self.navigationItem.rightBarButtonItem = nil;
    self.navigationItem.leftBarButtonItem = nil;
    [self pp_navBarHideButtonForKey:@"saveOrLogout" hidden:isSaving animated:NO];
    self.tableView.userInteractionEnabled = !isSaving;
}

#pragma mark - Header

- (NSString *)pp_localizedProfileStringForKey:(NSString *)key fallback:(NSString *)fallback
{
    NSString *value = key.length ? kLang(key) : nil;
    if (![value isKindOfClass:NSString.class] || value.length == 0 || [value isEqualToString:key]) {
        return fallback ?: @"";
    }
    return value;
}

- (UIButton *)pp_profileWorkspaceShortcut:(NSString *)title symbol:(NSString *)symbol section:(NSInteger)section
{
    UIButtonConfiguration *configuration = [UIButtonConfiguration plainButtonConfiguration];
    configuration.title = title;
    configuration.image = [UIImage systemImageNamed:symbol];
    configuration.imagePlacement = NSDirectionalRectEdgeLeading;
    configuration.imagePadding = PPSpaceSM;
    configuration.titleLineBreakMode = NSLineBreakByWordWrapping;
    configuration.baseForegroundColor = [UIColor ppAccentText];
    configuration.background.backgroundColor = [UIColor ppSecondarySurface];
    configuration.background.cornerRadius = PPCornerSmall;
    configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceSM, PPSpaceMD, PPSpaceSM, PPSpaceMD);
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.tag = section;
    button.configurationUpdateHandler = ^(UIButton *control) {
        UIButtonConfiguration *updated = [control.configuration copy];
        UIFont *base = [GM boldFontWithSize:PPFontSubheadline];
        UIFont *scaled = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:base compatibleWithTraitCollection:control.traitCollection];
        updated.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
            NSMutableDictionary *result = [attributes mutableCopy];
            result[NSFontAttributeName] = scaled;
            return result;
        };
        control.configuration = updated;
    };
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin].active = YES;
    [button addTarget:self action:@selector(pp_jumpToProfileSection:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_jumpToProfileSection:(UIButton *)sender
{
    NSInteger section = sender.tag;
    if (self.isSavingProfile || section < 0 || section >= self.tableView.numberOfSections ||
        [self.tableView numberOfRowsInSection:section] == 0) return;
    [self.view endEditing:YES];
    NSIndexPath *target = [NSIndexPath indexPathForRow:0 inSection:section];
    [self.tableView scrollToRowAtIndexPath:target atScrollPosition:UITableViewScrollPositionTop animated:![self pp_profileReduceMotionEnabled]];
    if (UIAccessibilityIsVoiceOverRunning()) {
        UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, [self.tableView cellForRowAtIndexPath:target]);
    }
}

- (void)setupHeaderUI
{
    self.headerRoot = [[UIView alloc] init];
    self.headerRoot.backgroundColor = UIColor.clearColor;
    UIColor *brandColor = AppPrimaryClr;

    UIView *cardView = [[UIView alloc] init];
    cardView.translatesAutoresizingMaskIntoConstraints = NO;
    cardView.layer.cornerRadius = PPCornerHero;
    cardView.layer.cornerCurve = kCACornerCurveContinuous;
    cardView.accessibilityIdentifier = @"profile_edit_hero_card";
    [self.headerRoot addSubview:cardView];
    // SOV11: an architectural identity surface with a static, clipped brand wash.
    cardView.layer.masksToBounds = YES;
    CAGradientLayer *atmosphere = [CAGradientLayer layer];
    atmosphere.startPoint = CGPointMake(0.15, 0.95);
    atmosphere.endPoint = CGPointMake(0.85, 0.05);
    atmosphere.locations = @[@0, @0.48, @1];
    [cardView.layer insertSublayer:atmosphere atIndex:0];
    self.profileIdentityAtmosphere = atmosphere;

    UILabel *(^makeLabel)(UIFont *, UIColor *, NSTextAlignment) = ^UILabel *(UIFont *font, UIColor *color, NSTextAlignment alignment) {
        UILabel *label = [[UILabel alloc] init];
        label.font = font;
        label.textColor = color;
        label.textAlignment = alignment;
        label.numberOfLines = 0;
        label.adjustsFontForContentSizeCategory = YES;
        return label;
    };
    UILabel *eyebrowLabel = makeLabel([[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[GM MidFontWithSize:PPFontFootnote]], brandColor, Language.alignmentForCurrentLanguage);
    UILabel *nameLabel = makeLabel([[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:[GM boldFontWithSize:PPFontTitle2]], AppPrimaryTextClr ?: UIColor.labelColor, Language.alignmentForCurrentLanguage);
    nameLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *handleLabel = makeLabel([[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[GM MidFontWithSize:PPFontSubheadline]], UIColor.secondaryLabelColor, Language.alignmentForCurrentLanguage);
    UILabel *metaLabel = makeLabel([[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[GM MidFontWithSize:PPFontFootnote]], UIColor.secondaryLabelColor, Language.alignmentForCurrentLanguage);
    metaLabel.lineBreakMode = NSLineBreakByCharWrapping;

    UIView *avatarContainer = [[UIView alloc] init];
    avatarContainer.translatesAutoresizingMaskIntoConstraints = NO;
    RoundedImageViewWithShadow *avatarView = [[RoundedImageViewWithShadow alloc] initWithImage:[PPModernAvatarRenderer avatarImageForName:PPCurrentUser.UserName size:72]];
    avatarView.translatesAutoresizingMaskIntoConstraints = NO;
    avatarView.layer.cornerRadius = PPCornerMedium;
    avatarView.layer.cornerCurve = kCACornerCurveContinuous;
    avatarView.layer.masksToBounds = YES;
    avatarView.userInteractionEnabled = YES;
    avatarView.isAccessibilityElement = NO; // The adjacent button owns the equivalent accessible action.
    [avatarView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(didTapAddPhoto)]];
    [avatarContainer addSubview:avatarView];
    if (PPCurrentUser.UserImageUrl) {
        [GM setImageFromUrlString:PPSafeString(PPCurrentUser.UserImageUrl.absoluteString)
                        imageView:avatarView.imageView phImage:@"person.crop.circle.fill"];
    }
    self.avatarIMV = avatarView;

    UIButton *editBadge = [UIButton buttonWithType:UIButtonTypeSystem];
    editBadge.translatesAutoresizingMaskIntoConstraints = NO;
    editBadge.accessibilityLabel = kLang(@"Add profile photo");
    [editBadge setImage:[UIImage systemImageNamed:@"camera.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    editBadge.tintColor = brandColor;
    editBadge.backgroundColor = AppForgroundColr;
    editBadge.layer.cornerRadius = PPCornerSmall;
    editBadge.layer.cornerCurve = kCACornerCurveContinuous;
    editBadge.layer.borderWidth = 0.5;
    [editBadge addTarget:self action:@selector(didTapAddPhoto) forControlEvents:UIControlEventTouchUpInside];
    [avatarContainer addSubview:editBadge];
    self.addPhotoBtn = editBadge;

    UIStackView *identity = [[UIStackView alloc] initWithArrangedSubviews:@[eyebrowLabel, nameLabel, handleLabel]];
    identity.axis = UILayoutConstraintAxisVertical;
    identity.spacing = PPSpaceXS;
    identity.alignment = UIStackViewAlignmentFill;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[avatarContainer, identity]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = PPSpaceBase;
    row.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.headerIdentityRow = row;
    self.headerIdentityFullWidth = [identity.widthAnchor constraintEqualToAnchor:row.widthAnchor];

    // Contact information is a single inset ribbon, not a second competing header.
    UIView *contactRibbon = [UIView new];
    contactRibbon.accessibilityIdentifier = @"profile_contact_ribbon";
    contactRibbon.backgroundColor = [UIColor ppSecondarySurface];
    contactRibbon.layer.cornerRadius = PPCornerSmall;
    contactRibbon.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView *contactIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"person.text.rectangle"]];
    contactIcon.tintColor = brandColor;
    contactIcon.contentMode = UIViewContentModeScaleAspectFit;
    contactIcon.isAccessibilityElement = NO;
    UIStackView *contactStack = [[UIStackView alloc] initWithArrangedSubviews:@[contactIcon, metaLabel]];
    contactStack.translatesAutoresizingMaskIntoConstraints = NO;
    contactStack.alignment = UIStackViewAlignmentCenter;
    contactStack.spacing = PPSpaceSM;
    [contactRibbon addSubview:contactStack];
    [NSLayoutConstraint activateConstraints:@[
        [contactIcon.widthAnchor constraintEqualToConstant:18],
        [contactIcon.heightAnchor constraintEqualToConstant:18],
        [contactStack.leadingAnchor constraintEqualToAnchor:contactRibbon.leadingAnchor constant:PPSpaceMD],
        [contactStack.trailingAnchor constraintEqualToAnchor:contactRibbon.trailingAnchor constant:-PPSpaceMD],
        [contactStack.topAnchor constraintEqualToAnchor:contactRibbon.topAnchor constant:PPSpaceSM],
        [contactStack.bottomAnchor constraintEqualToAnchor:contactRibbon.bottomAnchor constant:-PPSpaceSM]
    ]];
    // A restrained brand signature, aligned with the identity in either writing direction.
    UIView *profileIdentitySignature = [UIView new];
    profileIdentitySignature.backgroundColor = brandColor;
    profileIdentitySignature.layer.cornerRadius = 1.5;
    profileIdentitySignature.accessibilityElementsHidden = YES;
    UIView *signatureTrack = [UIView new];
    profileIdentitySignature.translatesAutoresizingMaskIntoConstraints = NO;
    [signatureTrack addSubview:profileIdentitySignature];
    [NSLayoutConstraint activateConstraints:@[
        [signatureTrack.heightAnchor constraintEqualToConstant:3.0],
        [profileIdentitySignature.leadingAnchor constraintEqualToAnchor:signatureTrack.leadingAnchor],
        [profileIdentitySignature.centerYAnchor constraintEqualToAnchor:signatureTrack.centerYAnchor],
        [profileIdentitySignature.widthAnchor constraintEqualToConstant:28.0],
        [profileIdentitySignature.heightAnchor constraintEqualToConstant:3.0]
    ]];
    UILabel *draftStatus = makeLabel([[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[GM MidFontWithSize:PPFontFootnote]], AppSecondaryTextClr, Language.alignmentForCurrentLanguage);
    draftStatus.accessibilityIdentifier = @"profile_workspace_draft_status";
    self.headerDraftStatusLabel = draftStatus;
    UIButton *addresses = [self pp_profileWorkspaceShortcut:kLang(@"profile_workspace_addresses") symbol:@"mappin.and.ellipse" section:PPProfileSectionAddresses];
    UIButton *pets = [self pp_profileWorkspaceShortcut:kLang(@"profile_workspace_pets") symbol:@"pawprint" section:PPProfileSectionPets];
    UIStackView *shortcuts = [[UIStackView alloc] initWithArrangedSubviews:@[addresses, pets]];
    shortcuts.axis = UILayoutConstraintAxisHorizontal;
    shortcuts.distribution = UIStackViewDistributionFillEqually;
    shortcuts.spacing = PPSpaceSM;
    self.profileWorkspaceShortcuts = shortcuts;
    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[signatureTrack, row, contactRibbon, draftStatus, shortcuts]];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = PPSpaceMD;
    [cardView addSubview:content];

    [NSLayoutConstraint activateConstraints:@[
        [cardView.topAnchor constraintEqualToAnchor:self.headerRoot.topAnchor constant:PPSpaceXS],
        [cardView.leadingAnchor constraintEqualToAnchor:self.headerRoot.leadingAnchor constant:PPSpaceBase],
        [cardView.trailingAnchor constraintEqualToAnchor:self.headerRoot.trailingAnchor constant:-PPSpaceBase],
        [cardView.bottomAnchor constraintEqualToAnchor:self.headerRoot.bottomAnchor constant:-PPSpaceSM],
        [content.topAnchor constraintEqualToAnchor:cardView.topAnchor constant:PPSpaceBase],
        [content.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:PPSpaceBase],
        [content.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:-PPSpaceBase],
        [content.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor constant:-PPSpaceBase],
        [avatarContainer.widthAnchor constraintEqualToConstant:78.0],
        [avatarContainer.heightAnchor constraintEqualToConstant:80.0],
        [avatarView.topAnchor constraintEqualToAnchor:avatarContainer.topAnchor],
        [avatarView.leadingAnchor constraintEqualToAnchor:avatarContainer.leadingAnchor],
        [avatarView.widthAnchor constraintEqualToConstant:70.0],
        [avatarView.heightAnchor constraintEqualToConstant:70.0],
        [editBadge.widthAnchor constraintEqualToConstant:PPTouchTargetMin],
        [editBadge.heightAnchor constraintEqualToConstant:PPTouchTargetMin],
        [editBadge.trailingAnchor constraintEqualToAnchor:avatarContainer.trailingAnchor],
        [editBadge.bottomAnchor constraintEqualToAnchor:avatarContainer.bottomAnchor]
    ]];
    [identity setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    self.headerCardView = cardView;
    self.headerEyebrowLabel = eyebrowLabel;
    self.headerNameLabel = nameLabel;
    self.headerHandleLabel = handleLabel;
    self.headerMetaLabel = metaLabel;
    [self pp_applyProfileHeroBackgroundPalette];
    self.headerRoot.frame = CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 240);
    self.tableView.tableHeaderView = self.headerRoot;
}

- (void)pp_refreshProfileHeaderContent
{
    NSString *firstName = [self pp_trimmedString:self.draftFirstName];
    if (firstName.length == 0) {
        firstName = [self pp_trimmedString:PPCurrentUser.FirstName];
    }
    NSString *lastName = [self pp_trimmedString:self.draftLastName];
    if (lastName.length == 0) {
        lastName = [self pp_trimmedString:PPCurrentUser.LastName];
    }
    NSArray<NSString *> *nameParts = [@[firstName ?: @"", lastName ?: @""]
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    NSString *fullName = [nameParts componentsJoinedByString:@" "];
    NSString *draftHandle = [self pp_trimmedString:self.draftUserName];
    if (fullName.length == 0) {
        fullName = draftHandle.length > 0 ? draftHandle : [self pp_trimmedString:PPCurrentUser.UserName];
    }
    if (fullName.length == 0) {
        fullName = [self pp_localizedProfileStringForKey:@"UserProfile" fallback:@"Profile"];
    }

    NSString *handle = draftHandle.length > 0 ? draftHandle : [self pp_trimmedString:PPCurrentUser.UserName];
    if (handle.length > 0 && ![handle hasPrefix:@"@"]) {
        handle = [@"@" stringByAppendingString:handle];
    }
    if (handle.length == 0) {
        handle = [self pp_localizedProfileStringForKey:@"profile_identity_hint"
                                              fallback:@"Account details and saved places"];
    }

    NSString *email = [self pp_trimmedString:self.draftUserEmail];
    if (email.length == 0) {
        email = [self pp_trimmedString:PPCurrentUser.UserEmail];
    }

    NSString *phone = @"";
    NSString *draftLocalMobile = [self pp_trimmedString:self.draftMobileLocal];
    NSString *dialCode = [self pp_trimmedString:self.selectedCountry.phoneCode];
    if (draftLocalMobile.length > 0 && dialCode.length > 0) {
        phone = [NSString stringWithFormat:@"%@%@", dialCode, draftLocalMobile];
    } else {
        phone = [self pp_trimmedString:PPCurrentUser.MobileNo];
    }

    NSString *meta = nil;
    if (email.length > 0 && phone.length > 0) {
        meta = [NSString stringWithFormat:@"%@  •  %@", email, phone];
    } else {
        meta = email.length > 0 ? email : phone;
    }
    if (meta.length == 0) {
        meta = [self pp_localizedProfileStringForKey:@"member_since"
                                            fallback:@"Keep your identity and delivery details up to date."];
    }

    self.headerEyebrowLabel.text = [self pp_localizedProfileStringForKey:@"account" fallback:@"Account"];
    self.headerNameLabel.text = fullName;
    self.headerHandleLabel.text = handle;
    self.headerMetaLabel.text = meta;
}

#pragma mark - Table Data

- (NSIndexPath *)pp_indexPathForFieldKind:(PPProfileFieldKind)fieldKind
{
    switch (fieldKind) {
        case PPProfileFieldKindUserName:
            return [NSIndexPath indexPathForRow:PPProfileDetailRowUserName inSection:PPProfileSectionDetails];
        case PPProfileFieldKindFirstName:
            return [NSIndexPath indexPathForRow:PPProfileDetailRowFirstName inSection:PPProfileSectionDetails];
        case PPProfileFieldKindLastName:
            return [NSIndexPath indexPathForRow:PPProfileDetailRowLastName inSection:PPProfileSectionDetails];
        case PPProfileFieldKindMobile:
            return [NSIndexPath indexPathForRow:PPProfileContactRowMobile inSection:PPProfileSectionContact];
        case PPProfileFieldKindEmail:
            return [NSIndexPath indexPathForRow:PPProfileContactRowEmail inSection:PPProfileSectionContact];
        case PPProfileFieldKindAbout:
            return [NSIndexPath indexPathForRow:PPProfileContactRowAbout inSection:PPProfileSectionContact];
        default:
            break;
    }
    return nil;
}

- (BOOL)pp_isAddressActionRow:(NSIndexPath *)indexPath
{
    return indexPath.section == PPProfileSectionAddresses && indexPath.row == self.addresses.count;
}

- (BOOL)pp_isAddressRow:(NSIndexPath *)indexPath
{
    return indexPath.section == PPProfileSectionAddresses && indexPath.row < self.addresses.count;
}

- (void)pp_reloadRowsAtIndexPaths:(NSArray<NSIndexPath *> *)indexPaths
{
    if (!self.isViewLoaded || !self.tableView) {
        return;
    }
    NSArray<NSIndexPath *> *visibleSafeRows = [indexPaths filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSIndexPath *evaluatedObject, NSDictionary<NSString *,id> * _Nullable bindings) {
        return [self.tableView numberOfSections] > evaluatedObject.section &&
        [self.tableView numberOfRowsInSection:evaluatedObject.section] > evaluatedObject.row;
    }]];
    if (visibleSafeRows.count == 0) {
        [self.tableView reloadData];
        return;
    }
    [self.tableView reloadRowsAtIndexPaths:visibleSafeRows withRowAnimation:UITableViewRowAnimationNone];
}

#pragma mark - UITableView

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return PPProfileSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    switch (section) {
        case PPProfileSectionDetails:
            return 1;
        case PPProfileSectionContact:
            return 1;
        case PPProfileSectionAddresses:
            return self.addresses.count + 1;
        case PPProfileSectionPets:
            return 1;
        case PPProfileSectionLogout:
            return 1;
        default:
            return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == PPProfileSectionDetails) {
        PPProfileFormEngineCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileDetailsFormCell" forIndexPath:indexPath];
        [cell attachFormEngineView:self.detailsFormView];
        return cell;
    }

    if (indexPath.section == PPProfileSectionContact) {
        PPProfileFormEngineCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileContactFormCell" forIndexPath:indexPath];
        [cell attachFormEngineView:self.contactFormView];
        return cell;
    }

    if (indexPath.section == PPProfileSectionPets) {
        PPProfileActionCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileActionCell" forIndexPath:indexPath];
        NSString *title = self.petProfilesCount > 0
            ? [NSString stringWithFormat:@"%@ (%ld)",
               (kLang(@"pet_profiles_manage") ?: @"Manage pets"),
               (long)self.petProfilesCount]
            : (kLang(@"pet_profiles_add_first") ?: @"Add your first pet");
        [cell configureWithTitle:title iconName:@"pawprint.circle.fill"];
        cell.accessibilityIdentifier = @"profile_pet_profiles_card";
        cell.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
        return cell;
    }

    if (indexPath.section == PPProfileSectionLogout) {
        PPProfileActionCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileActionCell" forIndexPath:indexPath];
        [cell configureWithTitle:(kLang(@"logout") ?: @"Log Out") iconName:@"rectangle.portrait.and.arrow.right"];
        cell.titleLabel.textColor = AppErrorClr;
        cell.iconView.tintColor = AppErrorClr;
        cell.accessibilityIdentifier = @"profile_logout_button";
        cell.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
        return cell;
    }

    if ([self pp_isAddressActionRow:indexPath]) {
        PPProfileActionCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileActionCell" forIndexPath:indexPath];
        [cell configureWithTitle:kLang(@"Add New Address") iconName:@"plus"];
        return cell;
    }

    PPProfileAddressCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PPProfileAddressCell" forIndexPath:indexPath];
    if (indexPath.row < self.addresses.count) {
        [cell configureWithAddress:self.addresses[indexPath.row]];
    }
    return cell;
}

- (BOOL)pp_isFirstRowAtIndexPath:(NSIndexPath *)indexPath
{
    return indexPath.row == 0;
}

- (BOOL)pp_isLastRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (!indexPath) {
        return YES;
    }
    NSInteger rowCount = [self tableView:self.tableView numberOfRowsInSection:indexPath.section];
    return indexPath.row >= MAX(rowCount - 1, 0);
}

- (void)pp_applyProfileSurfaceToCell:(UITableViewCell *)cell atIndexPath:(NSIndexPath *)indexPath
{
    if (!cell || !indexPath) {
        return;
    }

    if ([cell isKindOfClass:PPProfileFormEngineCell.class]) {
        cell.backgroundColor = UIColor.clearColor;
        cell.contentView.backgroundColor = UIColor.clearColor;
        cell.contentView.layer.borderWidth = 0.0;
        [cell.contentView pp_setBorderColor:UIColor.clearColor];
        cell.layer.shadowOpacity = 0.0f;
        cell.layer.shadowRadius = 0.0f;
        cell.layer.shadowOffset = CGSizeZero;
        return;
    }

    BOOL isFirst = [self pp_isFirstRowAtIndexPath:indexPath];
    BOOL isLast = [self pp_isLastRowAtIndexPath:indexPath];
    BOOL isDestructive = indexPath.section == PPProfileSectionLogout;
    BOOL isAddressAction = [self pp_isAddressActionRow:indexPath];
    UIColor *accent = [self pp_profileHeroAccentColor];
    UIColor *surfaceColor = isDestructive
        ? [self pp_profileDestructiveSurfaceColor]
        : (isAddressAction
           ? [accent colorWithAlphaComponent:self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.18 : 0.075]
           : [self pp_profileSurfaceColor]);
    UIColor *borderColor = isDestructive
        ? [UIColor.systemRedColor colorWithAlphaComponent:self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.34 : 0.18]
        : [self pp_profileSurfaceBorderColor];

    cell.backgroundColor = UIColor.clearColor;
    cell.clipsToBounds = NO;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.contentView.backgroundColor = surfaceColor;
    cell.contentView.transform = CGAffineTransformIdentity;
    cell.contentView.alpha = 1.0;
    cell.contentView.layer.cornerRadius = PPCornerMedium;
    if (@available(iOS 13.0, *)) {
        cell.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    }
    if (@available(iOS 11.0, *)) {
        CACornerMask corners = 0;
        if (isFirst) {
            corners |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
        }
        if (isLast) {
            corners |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        }
        cell.contentView.layer.maskedCorners = corners;
    }
    cell.contentView.layer.masksToBounds = YES;
    cell.contentView.layer.borderWidth = 0.5;
    [cell.contentView pp_setBorderColor:borderColor];

    [cell pp_setShadowColor:UIColor.blackColor];
    cell.layer.shadowOpacity = 0.0f;
    cell.layer.shadowRadius = isLast ? 14.0f : 0.0f;
    cell.layer.shadowOffset = isLast ? CGSizeMake(0.0, 7.0) : CGSizeZero;
    cell.layer.masksToBounds = NO;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (!PPIOS26()) {
       // [Styling applyBackgroundStyleForTableView:tableView cell:cell indexPath:indexPath useRowCardMode:NO];
    }

    [self pp_applyProfileSurfaceToCell:cell atIndexPath:indexPath];

    if (self.isRunningProfileEntranceAnimation) {
        return;
    }

    if (!self.allowsCellDisplayAnimation) {
        [self pp_finishDisplayAnimationStateForCell:cell];
        return;
    }

    // Scroll reuse should never replay decorative entrance transitions.
    [self pp_finishDisplayAnimationStateForCell:cell];
}

- (void)pp_setProfileCell:(UITableViewCell *)cell pressed:(BOOL)pressed
{
    if (!cell || [self pp_profileReduceMotionEnabled]) {
        return;
    }

    [UIView animateWithDuration:pressed ? 0.10 : 0.18
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                     animations:^{
        cell.contentView.transform = pressed
            ? CGAffineTransformMakeScale(0.985, 0.985)
            : CGAffineTransformIdentity;
        cell.contentView.alpha = pressed ? 0.92 : 1.0;
    } completion:nil];
}

- (void)tableView:(UITableView *)tableView didHighlightRowAtIndexPath:(NSIndexPath *)indexPath
{
    [self pp_setProfileCell:[tableView cellForRowAtIndexPath:indexPath] pressed:YES];
}

- (void)tableView:(UITableView *)tableView didUnhighlightRowAtIndexPath:(NSIndexPath *)indexPath
{
    [self pp_setProfileCell:[tableView cellForRowAtIndexPath:indexPath] pressed:NO];
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == PPProfileSectionContact && indexPath.row == PPProfileContactRowCountry) {
        return YES;
    }
    if (indexPath.section == PPProfileSectionPets) {
        return YES;
    }
    if (indexPath.section == PPProfileSectionLogout) {
        return YES;
    }
    return [self pp_isAddressRow:indexPath] || [self pp_isAddressActionRow:indexPath];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == PPProfileSectionContact && indexPath.row == PPProfileContactRowCountry) {
        [self pp_presentCountryPicker];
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

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section
{
    switch (section) {
        case PPProfileSectionDetails:
        case PPProfileSectionContact:
        case PPProfileSectionAddresses:
        case PPProfileSectionPets:
            return UITableViewAutomaticDimension;
        case PPProfileSectionLogout:
            return 24.0;
        default:
            return 0.000001;
    }
}

// Leave heightForFooterInSection unchanged.
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section
{
    return 0.000001;
}

/*
    - (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
    {
        if (indexPath.section == PPProfileSectionPets) {
            return 60.0;
        }
        return UITableViewAutomaticDimension;
    }*/
// All action rows now self-size with Dynamic Type.
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    return UITableViewAutomaticDimension;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section
{
    return [UIView new];
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForFooterInSection:(NSInteger)section
{
    return 0.000001;
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForHeaderInSection:(NSInteger)section
{
    return section == PPProfileSectionLogout ? 24.0 : 60.0;
}



- (NSArray<NSString *> *)pp_sectionHeaderContentForSection:(NSInteger)section
{
    switch (section) {
        case PPProfileSectionDetails:
            return @[
                kLang(@"profile_details"),
                kLang(@"profile_details_hint")
            ];
        case PPProfileSectionContact:
            return @[
                kLang(@"contact_and_bio"),
                kLang(@"contact_and_bio_hint")
            ];
        case PPProfileSectionAddresses:
            return @[
                kLang(@"saved_addresses"),
                kLang(@"saved_addresses_hint")
            ];
        case PPProfileSectionPets:
            return @[
                (kLang(@"pet_profiles_title") ?: @"Pet Profiles"),
                (kLang(@"pet_profiles_subtitle") ?: @"Manage your pets, vaccines, and default pet")
            ];
        default:
            return @[@"", @""];
    }
}

- (NSString *)pp_profileSectionSymbolForSection:(NSInteger)section
{
    switch (section) {
        case PPProfileSectionDetails: return @"person.text.rectangle";
        case PPProfileSectionContact: return @"envelope";
        case PPProfileSectionAddresses: return @"mappin.and.ellipse";
        case PPProfileSectionPets: return @"pawprint";
        default: return @"person.crop.circle";
    }
}

- (UIView *)pp_profileSectionHeaderViewWithTitle:(NSString *)title subtitle:(NSString *)subtitle symbol:(NSString *)symbol
{
    UIView *container = [[UIView alloc] init];
    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:[GM boldFontWithSize:PPFontHeadline]];
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    titleLabel.text = title ?: @"";
    titleLabel.numberOfLines = 0;
    titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    titleLabel.textAlignment = Language.alignmentForCurrentLanguage;

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[GM MidFontWithSize:PPFontFootnote]];
    subtitleLabel.adjustsFontForContentSizeCategory = YES;
    subtitleLabel.textColor = UIColor.secondaryLabelColor;
    subtitleLabel.text = subtitle ?: @"";
    subtitleLabel.numberOfLines = 0;
    subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, subtitleLabel]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = PPSpaceXS;
    UIView *plate = [UIView new];
    plate.backgroundColor = UIColor.clearColor;
    plate.layer.cornerRadius = PPCornerSmall;
    plate.layer.cornerCurve = kCACornerCurveContinuous;
    plate.accessibilityElementsHidden = YES;
    UIImageView *glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    glyph.translatesAutoresizingMaskIntoConstraints = NO;
    glyph.contentMode = UIViewContentModeScaleAspectFit;
    glyph.tintColor = [self pp_profileHeroAccentColor];
    [plate addSubview:glyph];
    UIStackView *heading = [[UIStackView alloc] initWithArrangedSubviews:@[plate, stack]];
    heading.translatesAutoresizingMaskIntoConstraints = NO;
    heading.alignment = UIStackViewAlignmentCenter;
    heading.spacing = PPSpaceMD;
    [container addSubview:heading];
    [NSLayoutConstraint activateConstraints:@[
        [plate.widthAnchor constraintEqualToConstant:28.0],
        [plate.heightAnchor constraintEqualToConstant:28.0],
        [glyph.centerXAnchor constraintEqualToAnchor:plate.centerXAnchor],
        [glyph.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor],
        [glyph.widthAnchor constraintEqualToConstant:19.0],
        [glyph.heightAnchor constraintEqualToConstant:19.0],
        [heading.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:PPSpaceLG],
        [heading.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-PPSpaceLG],
        [heading.topAnchor constraintEqualToAnchor:container.topAnchor constant:PPSpaceMD],
        [heading.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-PPSpaceSM]
    ]];
    return container;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section
{
    if (section == PPProfileSectionLogout || section >= PPProfileSectionCount) {
        return [UIView new];
    }
    NSArray<NSString *> *content = [self pp_sectionHeaderContentForSection:section];
    return [self pp_profileSectionHeaderViewWithTitle:content.firstObject subtitle:content.lastObject symbol:[self pp_profileSectionSymbolForSection:section]];
}

#pragma mark - Editing

- (void)pp_textFieldEditingChanged:(UITextField *)textField
{
    NSString *value = textField.text ?: @"";
    switch ((PPProfileFieldKind)textField.tag) {
        case PPProfileFieldKindUserName:
            self.draftUserName = value;
            [self setformDataArray:value forKey:@"UserName"];
            break;
        case PPProfileFieldKindFirstName:
            self.draftFirstName = value;
            [self setformDataArray:value forKey:@"firstName"];
            break;
        case PPProfileFieldKindLastName:
            self.draftLastName = value;
            [self setformDataArray:value forKey:@"LastName"];
            break;
        case PPProfileFieldKindMobile: {
            self.draftMobileLocal = value;
            NSString *countryCode = [self pp_trimmedString:self.selectedCountry.phoneCode];
            NSString *localNumber = [self pp_trimmedString:value];
            NSString *combined = localNumber.length > 0 ? [NSString stringWithFormat:@"%@%@", countryCode ?: @"", localNumber] : @"";
            [self setformDataArray:combined forKey:@"MobileNo"];
            [self setformDataArray:localNumber forKey:kMobileNoRow];
            break;
        }
        case PPProfileFieldKindEmail:
            self.draftUserEmail = value;
            [self setformDataArray:value forKey:@"UserEmail"];
            break;
        default:
            break;
    }

    [self pp_refreshProfileHeaderContent];
    [self markFormAsEdited];
}

- (void)textViewDidChange:(UITextView *)textView
{
    if ((PPProfileFieldKind)textView.tag == PPProfileFieldKindAbout) {
        self.draftUserAbout = textView.text ?: @"";
        [self setformDataArray:textView.text forKey:@"UserAbout"];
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
    [self markFormAsEdited];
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
            [self pp_focusFieldKind:PPProfileFieldKindEmail];
            return NO;
        case PPProfileFieldKindEmail:
            [self pp_focusFieldKind:PPProfileFieldKindAbout];
            return NO;
        default:
            [textField resignFirstResponder];
            return YES;
    }
}

- (void)pp_focusFieldKind:(PPProfileFieldKind)fieldKind
{
    NSString *identifier = nil;
    PPFormEngineView *targetForm = nil;

    switch (fieldKind) {
        case PPProfileFieldKindUserName:
            identifier = @"username";
            targetForm = self.detailsFormView;
            break;
        case PPProfileFieldKindFirstName:
            identifier = @"firstname";
            targetForm = self.detailsFormView;
            break;
        case PPProfileFieldKindLastName:
            identifier = @"lastname";
            targetForm = self.detailsFormView;
            break;
        case PPProfileFieldKindMobile:
            identifier = @"mobile";
            targetForm = self.contactFormView;
            break;
        case PPProfileFieldKindEmail:
            identifier = @"email";
            targetForm = self.contactFormView;
            break;
        case PPProfileFieldKindAbout:
            identifier = @"about";
            targetForm = self.contactFormView;
            break;
        default:
            break;
    }

    if (targetForm && identifier) {
        PPFormFieldRowView *row = [targetForm rowForIdentifier:identifier];
        if (row) {
            if (row.textField) {
                [row.textField becomeFirstResponder];
            } else if (row.textView) {
                [row.textView becomeFirstResponder];
            }
        }
    }
}

- (void)pp_presentCountryPicker
{
    NSMutableArray<CountryCodeModel *> *countries = [GM getMiddleEastCountriesForLanguage:[Language currentLanguageCode]];
    if (countries.count == 0) {
        return;
    }

    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:countries
                  title:kLang(@"code_Palce")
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

    self.selectedCountry = country;
    [self setformDataArray:@(country.ID) forKey:@"CountryID"];
    [self pp_refreshProfileHeaderContent];
    [self pp_rebuildFormEngineFields];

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
    self.addresses = addresses ?: @[];
    UserModel *currentUser = UserManager.sharedManager.currentUser;
    if (currentUser) {
        currentUser.Addresses = self.addresses.mutableCopy;
        [UserManager.sharedManager cacheUser:currentUser];
    }
    [self pp_refreshProfileHeaderContent];
    [self debouncedReloadAddresses];
}

- (void)debouncedReloadAddresses
{
    static BOOL isScheduled = NO;
    if (isScheduled) {
        return;
    }
    isScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self reloadAddressesSection];
        isScheduled = NO;
    });
}

- (void)reloadAddressesSection
{
    dispatch_async(dispatch_get_main_queue(), ^{
        NSIndexSet *indexSet = [NSIndexSet indexSetWithIndex:PPProfileSectionAddresses];
        if (self.tableView.window) {
            [self.tableView reloadSections:indexSet withRowAnimation:UITableViewRowAnimationNone];
        } else {
            [self.tableView reloadData];
        }
    });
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

- (void)didTapAddPhoto
{
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.view.semanticContentAttribute = PPProfileCurrentSemanticAttribute();

    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        [sheet addAction:[UIAlertAction actionWithTitle:kLang(@"Camera")
                                                  style:UIAlertActionStyleDefault
                                                handler:^(__unused UIAlertAction *action) {
            [self openCamera];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:kLang(@"Photo_Library")
                                              style:UIAlertActionStyleDefault
                                            handler:^(__unused UIAlertAction *action) {
        [self openPhotoPicker];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:kLang(@"Cancel")
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];

    sheet.popoverPresentationController.sourceView = self.addPhotoBtn;
    sheet.popoverPresentationController.sourceRect = self.addPhotoBtn.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (BOOL)pp_isRenderableAvatarImage:(UIImage *)image
{
    return [image isKindOfClass:UIImage.class] &&
           image.size.width > 0.0 &&
           image.size.height > 0.0;
}

- (void)pp_processPickedAvatarImage:(UIImage *)image error:(NSError *)error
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
        [self handlePickedImage:image];
    });
}

- (void)pp_loadAvatarImageFromItemProvider:(NSItemProvider *)itemProvider
{
    if (!itemProvider) {
        return;
    }

    __weak typeof(self) weakSelf = self;
    if ([itemProvider canLoadObjectOfClass:UIImage.class]) {
        [itemProvider loadObjectOfClass:UIImage.class completionHandler:^(id<NSItemProviderReading>  _Nullable object, NSError * _Nullable error) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) {
                return;
            }
            UIImage *image = [object isKindOfClass:UIImage.class] ? (UIImage *)object : nil;
            [self pp_processPickedAvatarImage:image error:error];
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
            [self pp_processPickedAvatarImage:image error:error];
        }];
    }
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
    } else {
        [self openLegacyPicker];
    }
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
    [self pp_loadAvatarImageFromItemProvider:result.itemProvider];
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
    [UIView transitionWithView:self.avatarIMV
                      duration:0.3
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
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
    if (self.isSavingProfile) {
        return;
    }

    FIRUser *authUser = [FIRAuth auth].currentUser;
    if (!authUser.uid.length) {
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

    NSString *rawMobileInput = [self pp_trimmedString:self.draftMobileLocal];
    NSString *normalizedMobile = [self pp_normalizedE164FromInput:rawMobileInput dialCode:countryDialCode];
    NSString *existingMobile = [self pp_trimmedString:PPCurrentUser.MobileNo];
    if (rawMobileInput.length == 0 && existingMobile.length > 0) {
        NSString *fallbackDialCode = [existingMobile hasPrefix:@"+"] ? @"" : countryDialCode;
        normalizedMobile = [self pp_normalizedE164FromInput:existingMobile dialCode:fallbackDialCode];
    }
    if (rawMobileInput.length > 0 && normalizedMobile.length == 0) {
        [self pp_showValidationErrorForField:PPProfileFieldKindMobile subtitle:kLang(@"MobileNo_Palce")];
        return;
    }
    NSInteger mobileDigitsCount = [[normalizedMobile stringByReplacingOccurrencesOfString:@"+" withString:@""] length];
    if (normalizedMobile.length > 0 && (mobileDigitsCount < 8 || mobileDigitsCount > 15)) {
        [self pp_showValidationErrorForField:PPProfileFieldKindMobile subtitle:kLang(@"MobileNo_Palce")];
        return;
    }
    if (normalizedMobile.length > 0 && countryDialCode.length > 0 && ![normalizedMobile hasPrefix:countryDialCode]) {
        CountryCodeModel *mobileCountry = [self pp_countryFromStoredMobileNumber:normalizedMobile];
        if (!mobileCountry) {
            [self pp_showCountryValidationError];
            return;
        }
        self.selectedCountry = mobileCountry;
        country = mobileCountry;
        countryDialCode = [self pp_trimmedString:mobileCountry.phoneCode];
        if (countryDialCode.length > 0 && ![countryDialCode hasPrefix:@"+"]) {
            countryDialCode = [@"+" stringByAppendingString:countryDialCode];
        }
        countryISOCode = [[self pp_trimmedString:mobileCountry.isoCountryCode] uppercaseString];
        if (countryDialCode.length == 0 || countryISOCode.length != 2) {
            [self pp_showCountryValidationError];
            return;
        }
        [self setformDataArray:@(mobileCountry.ID) forKey:@"CountryID"];
        [self pp_reloadRowsAtIndexPaths:@[
            [NSIndexPath indexPathForRow:PPProfileContactRowCountry inSection:PPProfileSectionContact],
            [NSIndexPath indexPathForRow:PPProfileContactRowMobile inSection:PPProfileSectionContact]
        ]];
    }

    NSString *currentEmail = [[self pp_trimmedString:authUser.email] lowercaseString];
    NSString *baselineEmail = @"";
    id baselineEmailValue = self.profileDraftBaseline[@"userEmail"];
    if ([baselineEmailValue isKindOfClass:NSString.class]) {
        baselineEmail = [[self pp_trimmedString:baselineEmailValue] lowercaseString];
    }
    BOOL emailFieldEdited = ![userEmail isEqualToString:baselineEmail];
    if (userEmail.length == 0) {
        userEmail = currentEmail;
    }
    BOOL emailChanged = emailFieldEdited && ![userEmail isEqualToString:currentEmail];
    if (emailChanged) {
        NSString *authProviderID = @"";
        for (id<FIRUserInfo> provider in authUser.providerData) {
            NSString *providerID = [[self pp_trimmedString:provider.providerID] lowercaseString];
            if (providerID.length == 0 || [providerID isEqualToString:@"firebase"]) {
                continue;
            }
            authProviderID = providerID;
            break;
        }

        if ([authProviderID isEqualToString:@"google.com"] || [authProviderID isEqualToString:@"apple.com"]) {
            [PPAlertHelper showWarningIn:self title:kLang(@"UserEmail_Palce") subtitle:kLang(@"profile_email_managed_by_provider")];
            return;
        }

        if ([authProviderID isEqualToString:@"password"]) {
            [PPAlertHelper showWarningIn:self title:kLang(@"UserEmail_Palce") subtitle:kLang(@"profile_email_reauth_required")];
            return;
        }
    }

    NSString *existingAuthMobile = [self pp_trimmedString:authUser.phoneNumber];
    NSString *baselineMobileForCompare = existingAuthMobile.length > 0 ? existingAuthMobile : existingMobile;
    NSString *baselineDialHint = [baselineMobileForCompare hasPrefix:@"+"] ? @"" : countryDialCode;
    NSString *baselineNormalizedMobile = [self pp_normalizedE164FromInput:baselineMobileForCompare dialCode:baselineDialHint];

    NSString *draftBaselineLocalMobile = @"";
    id draftBaselineMobileValue = self.profileDraftBaseline[@"mobileLocal"];
    if ([draftBaselineMobileValue isKindOfClass:NSString.class]) {
        draftBaselineLocalMobile = [self pp_trimmedString:draftBaselineMobileValue];
    }
    NSString *draftBaselineRawMobile = draftBaselineLocalMobile.length > 0 ? draftBaselineLocalMobile : existingMobile;
    NSString *draftBaselineDialHint = draftBaselineRawMobile.length > 0 && ![draftBaselineRawMobile hasPrefix:@"+"] ? countryDialCode : @"";
    NSString *draftBaselineNormalizedMobile = [self pp_normalizedE164FromInput:draftBaselineRawMobile dialCode:draftBaselineDialHint];
    BOOL mobileFieldEdited = ![normalizedMobile isEqualToString:draftBaselineNormalizedMobile];
    BOOL editedDataIncludesMobileNumber = (self.formDataArray[@"MobileNo"] != nil) || (self.formDataArray[kMobileNoRow] != nil);
    BOOL mobileChanged = mobileFieldEdited && normalizedMobile.length > 0 && ![normalizedMobile isEqualToString:baselineNormalizedMobile];
    BOOL authUsesPhoneProvider = [self pp_authUser:authUser hasProviderID:@"phone"];

    NSMutableDictionary<NSString *, id> *updates = [NSMutableDictionary dictionary];
    updates[@"FirstName"] = firstName ?: @"";
    updates[@"LastName"] = lastName ?: @"";
    updates[@"UserName"] = userName;
    updates[@"UserAbout"] = about ?: @"";
    updates[@"CountryID"] = @(country.ID);
    updates[@"CountryName"] = country.country ?: @"";
    updates[@"CountryDialCode"] = countryDialCode;
    updates[@"CountryIsoCode"] = countryISOCode;
    if (normalizedMobile.length > 0) {
        updates[@"MobileNo"] = normalizedMobile;
    }
    if (emailChanged) {
        updates[@"UserEmail"] = userEmail ?: @"";
        updates[@"email"] = userEmail ?: @"";
    }
    updates[FUUpdateKeyDisplayName] = userName;

    __weak typeof(self) weakSelf = self;
    void (^commitUpdates)(void) = ^{
        [UsrMgr updateCurrentUserProfileWithValues:updates completion:^(NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) {
                    return;
                }

                [self pp_setProfileSaving:NO];
                [PPHUD dismiss];

                if (error) {
                    NSLog(@"Profile update failed: %@", error.localizedDescription);
                    [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:error.localizedDescription ?: @""];
                    return;
                }

                [UsrMgr reloadCurrentUserWithCompletion:^(UserModel * _Nullable user, NSError * _Nullable loadError) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (user && !loadError) {
                            [UsrMgr cacheUser:user];
                        }
                        [self pp_syncDraftStateFromCurrentUser];
                        [PPHUD showSuccess:kLang(@"Saved")];
                        if ([self.delegate respondsToSelector:@selector(refereshAvatar)]) {
                            [self.delegate refereshAvatar];
                        }
                    });
                }];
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

        if (self.pendingAvatarImage) {
            [self uploadAvatar:self.pendingAvatarImage forUserID:authUser.uid completion:^(NSURL * _Nullable url, NSError * _Nullable err) {
                if (url.absoluteString.length > 0) {
                    updates[FUUpdateKeyPhotoURL] = url.absoluteString;
                    updates[@"UserImageUrl"] = url.absoluteString;
                    updates[@"photoURL"] = url.absoluteString;
                } else if (err) {
                    NSLog(@"Avatar upload failed, continuing without new avatar: %@", err.localizedDescription);
                }
                commitUpdates();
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

                if (PPCurrentUser) {
                    PPCurrentUser.MobileNo = normalizedMobile;
                }
                performSavePipeline();
            });
        }];
        return;
    }

    performSavePipeline();
}

- (void)pp_showValidationErrorForField:(PPProfileFieldKind)fieldKind subtitle:(NSString *)subtitle
{
    NSString *identifier = nil;
    PPFormEngineView *targetForm = nil;

    switch (fieldKind) {
        case PPProfileFieldKindUserName:
            identifier = @"username";
            targetForm = self.detailsFormView;
            break;
        case PPProfileFieldKindFirstName:
            identifier = @"firstname";
            targetForm = self.detailsFormView;
            break;
        case PPProfileFieldKindLastName:
            identifier = @"lastname";
            targetForm = self.detailsFormView;
            break;
        case PPProfileFieldKindMobile:
            identifier = @"mobile";
            targetForm = self.contactFormView;
            break;
        case PPProfileFieldKindEmail:
            identifier = @"email";
            targetForm = self.contactFormView;
            break;
        case PPProfileFieldKindAbout:
            identifier = @"about";
            targetForm = self.contactFormView;
            break;
        default:
            break;
    }

    if (targetForm && identifier) {
        [targetForm setErrorText:subtitle forIdentifier:identifier];
    }

    NSIndexPath *indexPath = [self pp_indexPathForFieldKind:fieldKind];
    if (indexPath) {
        [self.tableView scrollToRowAtIndexPath:indexPath atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UITableViewCell *badCell = [self.tableView cellForRowAtIndexPath:indexPath];
            [self animateCell:badCell];
        });
    }
    [PPAlertHelper showInfoIn:self title:kLang(@"PleaseFillFields") subtitle:subtitle ?: @""];
}

- (void)pp_showCountryValidationError
{
    [self.contactFormView setErrorText:kLang(@"SelectCountry") forIdentifier:@"country"];
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:0 inSection:PPProfileSectionContact];
    [self.tableView scrollToRowAtIndexPath:indexPath atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UITableViewCell *badCell = [self.tableView cellForRowAtIndexPath:indexPath];
        [self animateCell:badCell];
    });
    [PPAlertHelper showInfoIn:self title:kLang(@"PleaseFillFields") subtitle:kLang(@"SelectCountry")];
}

- (void)animateCell:(UITableViewCell *)cell
{
    if (!cell) {
        return;
    }
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animation];
    animation.keyPath = @"position.x";
    animation.values = @[@0, @20, @-20, @10, @0];
    animation.keyTimes = @[@0, @(1 / 6.0), @(3 / 6.0), @(5 / 6.0), @1];
    animation.duration = 0.3;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    animation.additive = YES;
    [cell.layer addAnimation:animation forKey:@"shake"];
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

    NSData *jpeg = UIImageJPEGRepresentation(image, 0.82);
    if (!jpeg) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"app.profile" code:-2 userInfo:@{NSLocalizedDescriptionKey: kLang(@"error_could_not_encode_image")}]);
        }
        return;
    }

    NSString *fileName = [NSString stringWithFormat:@"avatar_%@", @((long long)(NSDate.date.timeIntervalSince1970 * 1000))];
    NSString *path = [NSString stringWithFormat:@"users/%@/%@.jpg", userID, fileName];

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

    [PPHUD showLoading:kLang(@"auth_sending_code_title")];

    __weak typeof(self) weakSelf = self;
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

        [PPHUD dismiss];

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
            if (!currentAuthUser) {
                NSLog(@"[PPVerticationOTP] [ProfileVC] ERROR: [FIRAuth auth].currentUser is nil!");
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
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:nil
                                                                  message:nil
                                                           preferredStyle:UIAlertControllerStyleActionSheet];
    menu.view.semanticContentAttribute = PPProfileCurrentSemanticAttribute();

    UIAlertAction *logoutAction = [UIAlertAction actionWithTitle:(kLang(@"logout") ?: @"Log Out")
                                                           style:UIAlertActionStyleDestructive
                                                         handler:^(UIAlertAction * _Nonnull action) {
        [self pp_proceedWithLogout];
    }];
    [menu addAction:logoutAction];

    UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:(kLang(@"Cancel") ?: @"Cancel")
                                                           style:UIAlertActionStyleCancel
                                                         handler:nil];
    [menu addAction:cancelAction];

    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        menu.popoverPresentationController.sourceView = self.view;
        menu.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds),
                                                                     CGRectGetMaxY(self.view.bounds) - 80,
                                                                     1, 1);
        menu.popoverPresentationController.permittedArrowDirections = 0;
    }

    [self presentViewController:menu animated:YES completion:nil];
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
    [PPFunc presentSheetFrom:self sheetVC:feedbackVC detentStyle:PPSheetDetentStyle70];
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

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (![self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        return;
    }

    [self pp_applyProfileCanvasBackground];

    // Avatar border
    UIColor *avatarBorderDyn = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        CGFloat a = (t.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.86 * 0.18 : 0.86;
        return [[UIColor whiteColor] colorWithAlphaComponent:a];
    }];
    [self.avatarIMV pp_setBorderColor:avatarBorderDyn];

    [self pp_applyProfileHeroBackgroundPalette];

    // Add-photo button
    UIColor *photoBorderDyn = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        CGFloat a = (t.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.18 : 1.0;
        return [[UIColor whiteColor] colorWithAlphaComponent:a];
    }];
    [self.addPhotoBtn pp_setBorderColor:photoBorderDyn];

    for (UITableViewCell *cell in self.tableView.visibleCells) {
        NSIndexPath *indexPath = [self.tableView indexPathForCell:cell];
        [self pp_applyProfileSurfaceToCell:cell atIndexPath:indexPath];
    }
}

@end
/*
 .05;
     }
 }

 @end

 */
