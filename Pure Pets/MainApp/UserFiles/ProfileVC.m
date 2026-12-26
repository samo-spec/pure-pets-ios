//
//  ProfileVC.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 06/08/2024.
//

#import "ProfileVC.h"
#import "PPAuthScaffoldView.h"
#import "PPPermissionHelper.h"
#import "PPVerificationCodeViewController.h"
#import "PPSelectOptionViewController.h"
#import "SettingVC.h"
#import "PPPetProfilesViewController.h"
#import "PPModernAvatarRenderer.h"
#import "UIImageView+YYWebImage.h"
#import "PPRootTabBarController.h"
#import "PPFirebaseSessionBridge.h"
#import <Pure_Pets-Swift.h>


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
    formEngineView.backgroundColor = UIColor.clearColor;
    formEngineView.layer.cornerRadius = 0;
    formEngineView.layer.borderWidth = 0;
    [formEngineView pp_setBorderColor:UIColor.clearColor];
    formEngineView.layer.cornerCurve = kCACornerCurveContinuous;
    [self.contentView addSubview:formEngineView];

    [NSLayoutConstraint activateConstraints:@[
        [formEngineView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
        [formEngineView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-10.0],
        [formEngineView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20.0],
        [formEngineView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20.0]
    ]];
}

@end

@interface ProfileVC ()<UITableViewDelegate, UITableViewDataSource, UITextFieldDelegate, UITextViewDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate, AddressFormVCDelegate, TOCropViewControllerDelegate, PHPickerViewControllerDelegate>
- (void)pp_scrollToProfileSection:(NSInteger)section;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) PPFormEngineView *detailsFormView;
@property (nonatomic, strong) PPFormEngineView *contactFormView;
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
@property (nonatomic, strong) UIButton *profileAddressesShortcut;
@property (nonatomic, strong) UIButton *profilePetsShortcut;
@property (nonatomic, assign) BOOL didLoadPetCount;
@property (nonatomic, strong) UIButton *profileSaveAction;
@property (nonatomic, strong) RoundedImageViewWithShadow *avatarIMV;
@property (nonatomic, weak) PPPeekabooAvatarView *loadingAvatar;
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
    // Identity belongs to the canvas, not a decorative hero card.
    self.headerCardView.backgroundColor = UIColor.clearColor;
    self.headerCardView.layer.borderWidth = 0;
    self.headerCardView.layer.shadowOpacity = 0;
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
            if (!error) {
                weakSelf.petProfilesCount = pets.count;
                weakSelf.didLoadPetCount = YES;
            }
            if (weakSelf.isViewLoaded) {
                [weakSelf pp_refreshProfileWorkspaceShortcuts];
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
    style.errorFont = [GM MidFontWithSize:PPFontFootnote];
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

    NSString *countryName = self.profileCountryConfirmed ? [self pp_trimmedString:self.selectedCountry.country] : @"";
    PPFormFieldConfig *country = [PPFormFieldConfig fieldWithIdentifier:@"country"
                                                                  title:(kLang(@"profile_overview_country") ?: @"Country")
                                                            placeholder:(kLang(@"TapToSelect") ?: @"Tap to Select")
                                                              inputType:PPFormInputTypePicker];
    country.value = countryName;
    country.pickerTapBlock = ^(PPFormFieldConfig *config, PPFormFieldRowView *row) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self pp_presentCountryPicker];
    };

    [self.detailsFormView setFields:@[username, firstname, lastname, country]];

    // --- Contact Details Form ---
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

    [self.contactFormView setFields:@[mobile, email, about]];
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
    self.suppressEditTracking = NO;
    [self pp_refreshAvatarImageView];
    [self.tableView reloadData];
    [self pp_refreshProfileHeaderContent];
    [self pp_refreshRightNavSaveState];
}

- (void)pp_refreshAvatarImageView
{
    [self.loadingAvatar removeFromSuperview];
    [self.avatarIMV.imageView cancelCurrentImageRequest];
    if (self.pendingAvatarImage) {
        self.avatarIMV.imageView.image = self.pendingAvatarImage;
        return;
    }
    NSURL *avatarURL = PPCurrentUser.UserImageUrl;
    if (avatarURL.absoluteString.length > 0) {
        UIImage *placeholder = [PPModernAvatarRenderer avatarImageForName:PPCurrentUser.UserName size:72];
        // Keep the temporary artwork out of the image read by the photo action sheet.
        PPPeekabooAvatarView *loading = [[PPPeekabooAvatarView alloc] initWithName:PPCurrentUser.UserName];
        loading.frame = self.avatarIMV.imageView.bounds;
        loading.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.avatarIMV.imageView addSubview:loading];
        self.loadingAvatar = loading;
        [self.avatarIMV.imageView setImageWithURL:avatarURL
                                    placeholder:placeholder
                                        options:(UIAccessibilityIsReduceMotionEnabled() ? 0 : YYWebImageOptionSetImageWithFadeAnimation)
                                       progress:nil
                                      transform:nil
                                     completion:^(UIImage *image, NSURL *url, YYWebImageFromType from,
                                                  YYWebImageStage stage, NSError *error) {
            if (stage != YYWebImageStageProgress) [loading removeFromSuperview];
        }];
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
        @"countryID": @((long)(self.profileCountryConfirmed && country ? country.ID : 0))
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
    self.headerDraftStatusLabel.text = kLang(self.isSavingProfile ? @"Saving" :
        (hasChanges ? @"profile_workspace_unsaved" : @"profile_workspace_no_changes"));
    self.headerDraftStatusLabel.textColor = hasChanges ? [UIColor ppAccentText] : UIColor.secondaryLabelColor;
    if (hasChanges && !self.isSavingProfile) {
        if (!self.profileSaveAction) [self pp_showSaveButton];
        else [self pp_navBarHideButtonForKey:@"saveOrLogout" hidden:NO animated:NO];
    } else {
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

    UIButton *saveButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [saveButton setImage:[UIImage systemImageNamed:@"checkmark"] forState:UIControlStateNormal];
    [saveButton addTarget:self action:@selector(updateUserData) forControlEvents:UIControlEventTouchUpInside];
    saveButton.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:saveButton];
    [saveButton setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIImageSymbolWeightSemibold] forImageInState:UIControlStateNormal];
    saveButton.accessibilityLabel = kLang(@"Save");
    [self pp_navBarRemoveButtonForKey:@"saveOrLogout"];
    [self pp_navBarAddActionButton:saveButton key:@"saveOrLogout"];
    self.profileSaveAction = saveButton;
}

- (void)pp_showLogoutButton
{
    self.navigationItem.rightBarButtonItem = nil;

    UIButton *logoutButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [logoutButton setImage:[UIImage systemImageNamed:@"power"] forState:UIControlStateNormal];
    [logoutButton addTarget:self action:@selector(logoutTapped) forControlEvents:UIControlEventTouchUpInside];
    logoutButton.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:logoutButton];
    [logoutButton setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIImageSymbolWeightSemibold] forImageInState:UIControlStateNormal];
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

    [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto button:nil title:kLang(@"UserProfile") showBack:NO];
    self.profileSaveAction = nil;
    UIButton *backButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [backButton setImage:[UIImage systemImageNamed:([Language isRTL] ? @"chevron.right" : @"chevron.left")] forState:UIControlStateNormal];
    [backButton addTarget:self action:@selector(onBack) forControlEvents:UIControlEventTouchUpInside];
    backButton.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:backButton];
    backButton.accessibilityLabel = kLang(@"Back");
    [self pp_navBarAddLeftButton:backButton key:kPPKeyBaseBack];
    [self pp_refreshRightNavSaveState];
}

- (void)pp_setProfileSaving:(BOOL)isSaving
{
    self.isSavingProfile = isSaving;
    self.navigationItem.rightBarButtonItem = nil;
    self.navigationItem.leftBarButtonItem = nil;
    [self pp_navBarHideButtonForKey:@"saveOrLogout" hidden:isSaving animated:NO];
    self.tableView.userInteractionEnabled = !isSaving;
    [self pp_refreshRightNavSaveState];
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
    configuration.imagePadding = 12;
    configuration.titleLineBreakMode = NSLineBreakByWordWrapping;
    configuration.baseForegroundColor = [UIColor ppTextPrimary];
    configuration.background.backgroundColor = [UIColor ppSurface];
    configuration.background.strokeColor = [UIColor ppSurfaceBorder];
    configuration.background.strokeWidth = 1.0 / UIScreen.mainScreen.scale;
    configuration.background.cornerRadius = 12;
    configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(10, 14, 10, 14);
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.tag = section;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    button.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    button.configurationUpdateHandler = ^(UIButton *control) {
        UIButtonConfiguration *updated = [control.configuration copy];
        UIFont *base = [GM boldFontWithSize:16] ?: [UIFont boldSystemFontOfSize:16];
        UIFont *scaled = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:base compatibleWithTraitCollection:control.traitCollection];
        updated.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
            NSMutableDictionary *result = [attributes mutableCopy];
            result[NSFontAttributeName] = scaled;
            return result;
        };
        updated.baseForegroundColor = control.highlighted ? [UIColor ppAccentText] : [UIColor ppTextPrimary];
        control.configuration = updated;
    };
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;
    [button addTarget:self action:@selector(pp_jumpToProfileSection:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_refreshProfileWorkspaceShortcuts
{
    UIButtonConfiguration *addresses = [self.profileAddressesShortcut.configuration copy];
    addresses.title = [NSString stringWithFormat:@"%@ · %@", kLang(@"profile_workspace_addresses"),
        [NSNumberFormatter localizedStringFromNumber:@(self.addresses.count) numberStyle:NSNumberFormatterDecimalStyle]];
    if (![self.profileAddressesShortcut.configuration.title isEqualToString:addresses.title])
        self.profileAddressesShortcut.configuration = addresses;
    UIButtonConfiguration *pets = [self.profilePetsShortcut.configuration copy];
    pets.title = self.didLoadPetCount ? [NSString stringWithFormat:@"%@ · %@", kLang(@"profile_workspace_pets"),
        [NSNumberFormatter localizedStringFromNumber:@(self.petProfilesCount) numberStyle:NSNumberFormatterDecimalStyle]] : kLang(@"profile_workspace_pets");
    if (![self.profilePetsShortcut.configuration.title isEqualToString:pets.title])
        self.profilePetsShortcut.configuration = pets;
}

- (void)pp_jumpToProfileSection:(UIButton *)sender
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

- (void)setupHeaderUI
{
    self.headerRoot = [UIView new];
    self.headerRoot.backgroundColor = UIColor.clearColor;
    self.headerRoot.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UIView *canvas = [UIView new];
    canvas.translatesAutoresizingMaskIntoConstraints = NO;
    canvas.accessibilityIdentifier = @"profile_edit_hero_card";
    [self.headerRoot addSubview:canvas];
    self.headerCardView = canvas;

    UILabel *(^label)(UIFont *, UIColor *) = ^UILabel *(UIFont *font, UIColor *color) {
        UILabel *value = [UILabel new];
        value.font = font;
        value.textColor = color;
        value.textAlignment = Language.alignmentForCurrentLanguage;
        value.numberOfLines = 0;
        value.adjustsFontForContentSizeCategory = YES;
        return value;
    };
    self.headerNameLabel = label([[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle1]
        scaledFontForFont:[GM boldFontWithSize:28] ?: [UIFont boldSystemFontOfSize:28]], [UIColor ppTextPrimary]);
    self.headerNameLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    self.headerHandleLabel = label([[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
        scaledFontForFont:[GM MidFontWithSize:16] ?: [UIFont systemFontOfSize:16]], UIColor.secondaryLabelColor);
    self.headerDraftStatusLabel = label([[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote]
        scaledFontForFont:[GM MidFontWithSize:14] ?: [UIFont systemFontOfSize:14]], UIColor.secondaryLabelColor);
    self.headerDraftStatusLabel.accessibilityIdentifier = @"profile_workspace_draft_status";

    UIView *portrait = [UIView new];
    portrait.translatesAutoresizingMaskIntoConstraints = NO;
    RoundedImageViewWithShadow *avatar = [[RoundedImageViewWithShadow alloc] initWithImage:
        [PPModernAvatarRenderer avatarImageForName:PPCurrentUser.UserName size:88]];
    avatar.translatesAutoresizingMaskIntoConstraints = NO;
    avatar.layer.cornerRadius = 20;
    avatar.layer.cornerCurve = kCACornerCurveContinuous;
    avatar.layer.masksToBounds = YES;
    avatar.userInteractionEnabled = YES;
    avatar.isAccessibilityElement = NO;
    [avatar addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(didTapAddPhoto)]];
    [portrait addSubview:avatar];
    self.avatarIMV = avatar;
    UIButton *photo = [UIButton buttonWithType:UIButtonTypeSystem];
    photo.translatesAutoresizingMaskIntoConstraints = NO;
    photo.accessibilityLabel = kLang(@"profile_photo_actions_title");
    photo.accessibilityIdentifier = @"profile.photo";
    [photo setImage:[UIImage systemImageNamed:@"camera" withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    photo.tintColor = [UIColor ppAccentText];
    photo.backgroundColor = [UIColor ppSurface];
    photo.layer.cornerRadius = 12;
    photo.layer.cornerCurve = kCACornerCurveContinuous;
    photo.layer.borderWidth = 1;
    [photo addTarget:self action:@selector(didTapAddPhoto) forControlEvents:UIControlEventTouchUpInside];
    [portrait addSubview:photo];
    self.addPhotoBtn = photo;

    UIStackView *identity = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.headerNameLabel, self.headerHandleLabel, self.headerDraftStatusLabel]];
    identity.axis = UILayoutConstraintAxisVertical;
    identity.spacing = 4;
    identity.alignment = UIStackViewAlignmentFill;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[portrait, identity]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 16;
    row.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.headerIdentityRow = row;
    self.headerIdentityFullWidth = [identity.widthAnchor constraintEqualToAnchor:row.widthAnchor];

    self.profileAddressesShortcut = [self pp_profileWorkspaceShortcut:kLang(@"profile_workspace_addresses")
        symbol:@"mappin.and.ellipse" section:PPProfileSectionAddresses];
    self.profileAddressesShortcut.accessibilityIdentifier = @"profile.savedAddresses";
    self.profilePetsShortcut = [self pp_profileWorkspaceShortcut:kLang(@"profile_workspace_pets")
        symbol:@"pawprint" section:PPProfileSectionPets];
    self.profilePetsShortcut.accessibilityIdentifier = @"profile.myPets";
    UIStackView *shortcuts = [[UIStackView alloc] initWithArrangedSubviews:@[self.profileAddressesShortcut, self.profilePetsShortcut]];
    shortcuts.axis = UILayoutConstraintAxisVertical;
    shortcuts.distribution = UIStackViewDistributionFill;
    shortcuts.spacing = 8;
    self.profileWorkspaceShortcuts = shortcuts;

    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[row, shortcuts]];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 18;
    [canvas addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [canvas.topAnchor constraintEqualToAnchor:self.headerRoot.topAnchor],
        [canvas.leadingAnchor constraintEqualToAnchor:self.headerRoot.leadingAnchor constant:20],
        [canvas.trailingAnchor constraintEqualToAnchor:self.headerRoot.trailingAnchor constant:-20],
        [canvas.bottomAnchor constraintEqualToAnchor:self.headerRoot.bottomAnchor constant:-10],
        [content.topAnchor constraintEqualToAnchor:canvas.topAnchor constant:10],
        [content.leadingAnchor constraintEqualToAnchor:canvas.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:canvas.trailingAnchor],
        [content.bottomAnchor constraintEqualToAnchor:canvas.bottomAnchor],
        [portrait.widthAnchor constraintEqualToConstant:96],
        [portrait.heightAnchor constraintEqualToConstant:96],
        [avatar.topAnchor constraintEqualToAnchor:portrait.topAnchor],
        [avatar.leadingAnchor constraintEqualToAnchor:portrait.leadingAnchor],
        [avatar.widthAnchor constraintEqualToConstant:84],
        [avatar.heightAnchor constraintEqualToConstant:84],
        [photo.widthAnchor constraintEqualToConstant:44],
        [photo.heightAnchor constraintEqualToConstant:44],
        [photo.trailingAnchor constraintEqualToAnchor:portrait.trailingAnchor],
        [photo.bottomAnchor constraintEqualToAnchor:portrait.bottomAnchor]
    ]];
    [identity setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [self pp_refreshAvatarImageView];
    [self pp_refreshProfileWorkspaceShortcuts];
    self.headerRoot.frame = CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 226);
    self.tableView.tableHeaderView = self.headerRoot;
}

- (void)pp_refreshProfileHeaderContent
{
    NSString *firstName = [self pp_trimmedString:self.draftFirstName];
    NSString *lastName = [self pp_trimmedString:self.draftLastName];
    NSArray *parts = [@[firstName ?: @"", lastName ?: @""] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    NSString *fullName = [parts componentsJoinedByString:@" "];
    NSString *handle = [self pp_trimmedString:self.draftUserName];
    if (fullName.length == 0) fullName = handle;
    if (fullName.length == 0) fullName = kLang(@"UserProfile");
    if (![self.headerNameLabel.text isEqualToString:fullName]) self.headerNameLabel.text = fullName;
    NSString *displayHandle = handle.length > 0 && ![handle hasPrefix:@"@"] ? [@"@" stringByAppendingString:handle] : handle;
    if (![self.headerHandleLabel.text isEqualToString:displayHandle]) self.headerHandleLabel.text = displayHandle;
    self.headerHandleLabel.hidden = handle.length == 0 || [handle caseInsensitiveCompare:fullName] == NSOrderedSame;
    [self pp_refreshProfileWorkspaceShortcuts];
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
    cell.contentView.layer.cornerRadius = 12;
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
    cell.contentView.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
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
    if (indexPath.section == PPProfileSectionDetails || indexPath.section == PPProfileSectionContact) return NO;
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
    (void)symbol;
    UIView *container = [UIView new];
    UIView *rule = [UIView new];
    rule.translatesAutoresizingMaskIntoConstraints = NO;
    rule.backgroundColor = [UIColor ppSurfaceBorder];
    rule.accessibilityElementsHidden = YES;
    UILabel *heading = [UILabel new];
    heading.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle3] scaledFontForFont:[GM boldFontWithSize:21] ?: [UIFont boldSystemFontOfSize:21]];
    heading.adjustsFontForContentSizeCategory = YES;
    heading.textColor = [UIColor ppTextPrimary];
    heading.numberOfLines = 0;
    heading.text = title;
    heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    heading.textAlignment = Language.alignmentForCurrentLanguage;
    UILabel *hint = [UILabel new];
    hint.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[GM MidFontWithSize:15] ?: [UIFont systemFontOfSize:15]];
    hint.adjustsFontForContentSizeCategory = YES;
    hint.textColor = UIColor.secondaryLabelColor;
    hint.numberOfLines = 0;
    hint.text = subtitle;
    hint.textAlignment = Language.alignmentForCurrentLanguage;
    hint.hidden = subtitle.length == 0;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[rule, heading, hint]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 4;
    [stack setCustomSpacing:14 afterView:rule];
    [container addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [rule.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale],
        [stack.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-20],
        [stack.topAnchor constraintEqualToAnchor:container.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-12]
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
    self.addresses = addresses ?: @[];
    [self pp_refreshProfileWorkspaceShortcuts];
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

- (UIButton *)pp_avatarActionButtonWithTitle:(NSString *)title
                                       symbol:(NSString *)symbol
                                         tint:(UIColor *)tint
                                         tile:(BOOL)tile
                                      handler:(dispatch_block_t)handler
{
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.title = title;
    config.image = [UIImage systemImageNamed:symbol withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:(tile ? 27 : 19) weight:UIImageSymbolWeightMedium]];
    config.imagePlacement = tile ? NSDirectionalRectEdgeTop : NSDirectionalRectEdgeLeading;
    config.titleAlignment = tile ? UIButtonConfigurationTitleAlignmentCenter : UIButtonConfigurationTitleAlignmentLeading;
    config.imagePadding = tile ? 10 : 12;
    config.baseForegroundColor = tint;
    config.contentInsets = tile ? NSDirectionalEdgeInsetsMake(16, 10, 16, 10) : NSDirectionalEdgeInsetsMake(12, 14, 12, 14);
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *attributes) {
        NSMutableDictionary *result = [attributes mutableCopy];
        result[NSFontAttributeName] = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
            scaledFontForFont:([GM boldFontWithSize:17] ?: [UIFont boldSystemFontOfSize:17])];
        return result;
    };
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    config.background.backgroundColor = tile ? [tint colorWithAlphaComponent:0.08] : UIColor.clearColor;
    config.background.cornerRadius = 18;
    if (tile) {
        config.background.strokeColor = UIColor.ppSurfaceBorder;
        config.background.strokeWidth = 1.0 / UIScreen.mainScreen.scale;
    }
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:
        [UIAction actionWithHandler:^(__unused UIAction *action) { if (handler) handler(); }]];
    button.contentHorizontalAlignment = tile ? UIControlContentHorizontalAlignmentCenter : UIControlContentHorizontalAlignmentLeading;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:(tile ? 100 : 48)].active = YES;
    return button;
}

- (void)didTapAddPhoto
{
    if (self.isSavingProfile || self.presentedViewController) return;
    [self.view endEditing:YES];

    UIViewController *sheet = [UIViewController new];
    sheet.modalPresentationStyle = UIModalPresentationPageSheet;
    sheet.view.backgroundColor = [UIColor ppSurface];
    sheet.view.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    sheet.view.accessibilityIdentifier = @"profile.photo.actions.sheet";
    sheet.view.accessibilityViewIsModal = YES;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = NO;
    [sheet.view addSubview:scroll];

    UIStackView *content = [UIStackView new];
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 16;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:sheet.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:sheet.view.safeAreaLayoutGuide.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:sheet.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:sheet.view.trailingAnchor],
        [content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:22],
        [content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-20],
        [content.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:20],
        [content.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-20],
        [content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-40]
    ]];

    UILabel *title = [UILabel new];
    title.text = kLang(@"profile_photo_actions_title");
    title.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:([GM boldFontWithSize:24] ?: [UIFont boldSystemFontOfSize:24])];
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = UIColor.labelColor;
    title.numberOfLines = 0;
    title.textAlignment = Language.alignmentForCurrentLanguage;
    title.accessibilityTraits = UIAccessibilityTraitHeader;


    UILabel *subtitle = [UILabel new];
    subtitle.text = kLang(@"profile_photo_actions_subtitle");
    subtitle.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:([GM MidFontWithSize:15] ?: [UIFont systemFontOfSize:15])];
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.numberOfLines = 0;
    subtitle.textAlignment = Language.alignmentForCurrentLanguage;


    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakSheet = sheet;
    BOOL accessibility = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    BOOL stacked = accessibility || CGRectGetWidth(self.view.bounds) < 340.0;
    UIStackView *identity = [[UIStackView alloc] initWithArrangedSubviews:@[title, subtitle]];
    identity.axis = UILayoutConstraintAxisVertical;
    identity.spacing = 3;
    [identity setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIButtonConfiguration *closeConfig = [UIButtonConfiguration plainButtonConfiguration];
    closeConfig.image = [UIImage systemImageNamed:@"xmark" withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]];
    closeConfig.baseForegroundColor = UIColor.ppTextSecondary;
    closeConfig.background.backgroundColor = UIColor.ppBackground;
    closeConfig.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    closeConfig.background.cornerRadius = 22;
    UIButton *close = [UIButton buttonWithConfiguration:closeConfig primaryAction:
        [UIAction actionWithHandler:^(__unused UIAction *action) {
            [weakSheet dismissViewControllerAnimated:YES completion:nil];
        }]];
    close.accessibilityLabel = kLang(@"Cancel");
    close.accessibilityIdentifier = @"profile.photo.actions.close";
    [close.widthAnchor constraintEqualToConstant:44].active = YES;
    [close.heightAnchor constraintEqualToConstant:44].active = YES;

    UIStackView *header = [UIStackView new];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 12;
    if (!stacked) {
        UIImage *current = self.pendingAvatarImage ?: self.avatarIMV.imageView.image;
        UIImageView *preview = [[UIImageView alloc] initWithImage:current ?:
            [PPModernAvatarRenderer avatarImageForName:PPCurrentUser.UserName size:56]];
        preview.contentMode = UIViewContentModeScaleAspectFill;
        preview.clipsToBounds = YES;
        preview.layer.cornerRadius = 28;
        preview.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
        [preview pp_setBorderColor:UIColor.ppSurfaceBorder];
        preview.isAccessibilityElement = NO;
        [preview.widthAnchor constraintEqualToConstant:56].active = YES;
        [preview.heightAnchor constraintEqualToConstant:56].active = YES;
        [header addArrangedSubview:preview];
    }
    [header addArrangedSubview:identity];
    [header addArrangedSubview:close];
    [content addArrangedSubview:header];

    UIStackView *sources = [UIStackView new];
    sources.axis = stacked ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    sources.distribution = UIStackViewDistributionFillEqually;
    sources.alignment = UIStackViewAlignmentFill;
    sources.spacing = 10;
    sources.accessibilityIdentifier = @"profile.photo.actions.sources";
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        UIButton *camera = [self pp_avatarActionButtonWithTitle:kLang(@"Camera") symbol:@"camera" tint:UIColor.ppAccentText tile:!stacked handler:^{
            [weakSheet dismissViewControllerAnimated:YES completion:^{ [weakSelf openCamera]; }];
        }];
        camera.accessibilityIdentifier = @"profile.photo.actions.camera";
        [sources addArrangedSubview:camera];
    }
    UIButton *album = [self pp_avatarActionButtonWithTitle:kLang(@"Photo_Library") symbol:@"photo.on.rectangle" tint:UIColor.ppInfo tile:!stacked handler:^{
        [weakSheet dismissViewControllerAnimated:YES completion:^{ [weakSelf openPhotoPicker]; }];
    }];
    album.accessibilityIdentifier = @"profile.photo.actions.album";
    [sources addArrangedSubview:album];
    [content addArrangedSubview:sources];

    BOOL hasPhoto = self.pendingAvatarImage != nil || PPCurrentUser.UserImageUrl.absoluteString.length > 0 ||
        [FIRAuth auth].currentUser.photoURL.absoluteString.length > 0;
    if (hasPhoto) {
        UIView *separator = [UIView new];
        separator.backgroundColor = UIColor.ppSurfaceBorder;
        separator.isAccessibilityElement = NO;
        [separator.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale].active = YES;
        [content addArrangedSubview:separator];
        [content setCustomSpacing:6 afterView:separator];
        UIButton *remove = [self pp_avatarActionButtonWithTitle:kLang(@"profile_photo_remove") symbol:@"trash" tint:UIColor.systemRedColor tile:NO handler:^{
            [weakSheet dismissViewControllerAnimated:YES completion:^{ [weakSelf pp_confirmAvatarRemoval]; }];
        }];
        remove.accessibilityIdentifier = @"profile.photo.actions.remove";
        [content addArrangedSubview:remove];
    }

    UISheetPresentationController *presentation = sheet.sheetPresentationController;
    if (presentation) {
        if (accessibility) {
            presentation.detents = @[[UISheetPresentationControllerDetent largeDetent]];
        } else if (@available(iOS 16.0, *)) {
            CGFloat width = MAX(280, MIN(CGRectGetWidth(self.view.bounds), 540) - 40);
            CGFloat measured = [content systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                withHorizontalFittingPriority:UILayoutPriorityRequired
                verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height + 46;
            CGFloat desired = MAX(hasPhoto ? 300.0 : 232.0, measured);
            presentation.detents = @[
                [UISheetPresentationControllerDetent customDetentWithIdentifier:@"pp.profile.photo.content"
                    resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
                        return MIN(desired, context.maximumDetentValue * 0.90);
                    }],
                [UISheetPresentationControllerDetent largeDetent]
            ];
            presentation.selectedDetentIdentifier = @"pp.profile.photo.content";
        } else {
            presentation.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
        }
        presentation.prefersScrollingExpandsWhenScrolledToEdge = YES;
        presentation.prefersGrabberVisible = YES;
        presentation.preferredCornerRadius = 28;
    }
    [self presentViewController:sheet animated:YES completion:nil];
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
    if (!auth.uid.length || ![PPCurrentUser.ID isEqualToString:auth.uid]) {
        [PPAlertHelper showErrorIn:self title:kLang(@"StatusSaveFailed") subtitle:kLang(@"PleaseRegister")];
        return;
    }
    BOOL hasStoredPhoto = PPCurrentUser.UserImageUrl.absoluteString.length > 0 || auth.photoURL.absoluteString.length > 0;
    if (!hasStoredPhoto) {
        self.pendingAvatarImage = nil;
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
            self.pendingAvatarImage = nil;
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
        [self.loadingAvatar removeFromSuperview];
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
        [UsrMgr updateCurrentUserProfileWithValues:updates completion:^(NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || didCompleteSave) {
                    return;
                }
                didCompleteSave = YES;

                [self pp_setProfileSaving:NO];
                [PPHUD dismiss];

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

        if (self.pendingAvatarImage) {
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
        [self pp_refreshRightNavSaveState];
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
        [self pp_refreshRightNavSaveState];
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
                            [self pp_refreshRightNavSaveState];
                            [PPAlertHelper showErrorIn:self
                                                 title:kLang(@"auth_profile_email_unavailable")
                                              subtitle:kLang(@"profile_email_reauth_failed")];
                        } else {
                            self.draftUserEmail = email;
                            [self pp_rebuildFormEngineFields];
                            [self.tableView reloadData];
                            [self pp_refreshRightNavSaveState];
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
                [self pp_refreshRightNavSaveState];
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
                            [self pp_refreshRightNavSaveState];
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
    [self.detailsFormView setErrorText:kLang(@"SelectCountry") forIdentifier:@"country"];
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:0 inSection:PPProfileSectionDetails];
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
