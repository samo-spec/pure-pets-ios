
//  CartViewController.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 29/06/2025.

#import "CartViewController.h"
#import "PPAuthScaffoldView.h"
#import "PPSavedCartAppearance.h"
#import "PPDesignTokens.h"

#import "CartManager.h"
#import "PPSaveForLaterManager.h"
#import "PPCartCalculator.h"
#import "PPOrderManager.h"
#import "PPSPinnerView.h"
#import "PetAccessoryManager.h"
#import "ChManager.h"
#import "AppClasses.h"
#import "UIViewController+PPBottomSurface.h"
#import "PPBottomSurfaceCoordinator.h"
#import "PPCommerceFeedbackManager.h"
#import "PPChatsFunc.h"
#import "PPHUD.h"
#import <Pure_Pets-Swift.h>
#import "PPBackgroundView.h"
#import "PPStoreBranchManager.h"
#import "PPStoreBranchInventoryManager.h"
@import FirebaseFirestore;
@import FirebaseAuth;
#import "PPCartBranchBannerView.h"
#import "PPUniversalCell.h"
#import "PPUniversalCellViewModel.h"
#import <QuartzCore/QuartzCore.h>
#import <os/signpost.h>
@import FirebaseFunctions;

static BOOL PPSavedStockFlag(NSDictionary *data, NSString *key)
{
    id value = data[key];
    return [value respondsToSelector:@selector(boolValue)] && [value boolValue];
}

// Keep unavailable (0) separate from unverified (NSNotFound), including
// disagreement between the fresh product and active branch projection.
static NSInteger PPSavedEffectiveStock(NSInteger rawStock, BOOL noStock, BOOL branchManaged,
                                       BOOL branchMatches, BOOL projectionReady, NSInteger projected)
{
    NSInteger available = noStock ? 0 : rawStock;
    if (!branchManaged) return available;
    if (!branchMatches) return 0;
    if (!projectionReady || projected != available) return NSNotFound;
    return available;
}

static NSString *const kCartSupportPhoneNumber = @"+97459997720";
static NSString *const kPPCartTableCellIdentifier = @"PPCartTableCell";
static NSString *const kPPCartSavedDockCellIdentifier = @"PPCartSavedDockCell";
static NSString *const kPPCartSavedGridCellIdentifier = @"PPCartSavedGridCell";
static CGFloat const kCartScreenHorizontalInset = 16.0;
static CGFloat const kCartFloatingSummaryBottomInset = 12.0;
static CGFloat const kCartHeaderExpandedHeight = 232.0;
static CGFloat const kCartHeaderCollapsedHeight = 76.0;
static CGFloat const kCartHeaderTopInset = 8.0;
static CGFloat const kCartHeaderTableSpacing = 18.0;
static CGFloat const kCartTableBottomInset = 16.0;
static CGFloat const kCartHeaderStretchLimit = 34.0;
static NSTimeInterval const kPPSavedDockMorphDuration = 0.30;
static NSTimeInterval const kPPSavedRowRevealDuration = 0.28;
static NSTimeInterval const kPPSavedTransferAnticipationDuration = 0.0;
static NSTimeInterval const kPPSavedTransferDuration = 0.32;
static NSTimeInterval const kPPSavedTableReflowDuration = 0.24;

static os_log_t PPCartCheckoutInteractionLog(void)
{
    static os_log_t log;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        log = os_log_create("com.purepets", "CheckoutPresentation");
    });
    return log;
}

static UIColor *PPCartScreenBackgroundColor(void)
{
    // Keep Cart on the same semantic canvas as the Home screen in both themes.
    return UIColor.ppBackground;
}

static UIColor *PPSavedForLaterDeferredAccentColor(void) { return PPSavedCartAccent(); }

static UIFont *PPCartScaledFont(NSString *fontName,
                                CGFloat size,
                                UIFontWeight fallbackWeight,
                                UIFontTextStyle textStyle)
{
    UIFont *baseFont = [UIFont fontWithName:fontName size:size];
    if (!baseFont) {
        baseFont = [UIFont systemFontOfSize:size weight:fallbackWeight];
    }
    return [[UIFontMetrics metricsForTextStyle:textStyle] scaledFontForFont:baseFont];
}

@interface CustomTextViewCell : XLFormTextViewCell @end

@implementation CustomTextViewCell
- (void)configure {
    [super configure];
    self.textView.layer.cornerRadius = 12;
    self.textView.layer.masksToBounds = YES;
    self.textView.backgroundColor = AppBackgroundClr;
}

@end

@interface PPSavedForLaterDockTableCell : UITableViewCell
@property (nonatomic, strong) UIView *dockContainerView;
@property (nonatomic, strong) UIView *boundaryLineView;
@property (nonatomic, strong) UIView *boundaryAccentView;
@property (nonatomic, strong) NSLayoutConstraint *dockTopConstraint;
@property (nonatomic, strong) NSLayoutConstraint *dockBottomConstraint;
@property (nonatomic, strong) NSLayoutConstraint *boundaryTopConstraint;
@property (nonatomic, strong) UIVisualEffectView *materialView;
@property (nonatomic, strong) UIView *tintView;
@property (nonatomic, strong) UIView *accentLineView;
@property (nonatomic, strong) UIView *iconContainerView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) NSLayoutConstraint *titleCollapsedHeightConstraint;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) NSLayoutConstraint *subtitleTopToTitleConstraint;
@property (nonatomic, strong) NSLayoutConstraint *subtitleTopToMaterialConstraint;
@property (nonatomic, strong) UILabel *countBadgeLabel;
@property (nonatomic, strong) NSLayoutConstraint *countCenterToTitleConstraint;
@property (nonatomic, strong) NSLayoutConstraint *countCenterToMaterialConstraint;
@property (nonatomic, strong) UIView *chevronContainerView;
@property (nonatomic, strong) UIImageView *chevronView;
@property (nonatomic, assign) BOOL hasPlayedEntry;
- (void)configureWithSavedCount:(NSInteger)count expanded:(BOOL)expanded;
- (void)playExpansionEntryIfNeeded;
@end

@implementation PPSavedForLaterDockTableCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (self) {
        [self pp_setupDockCell];
    }
    return self;
}

- (void)pp_setupDockCell
{
    self.accessibilityIdentifier = @"cart.savedForLater.header";
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.contentView.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;

    UIColor *accentColor = PPSavedForLaterDeferredAccentColor();
    UIColor *primaryTextColor = AppPrimaryTextClr ?: UIColor.labelColor;

    UIView *boundaryLineView = [[UIView alloc] init];
    boundaryLineView.translatesAutoresizingMaskIntoConstraints = NO;
    boundaryLineView.userInteractionEnabled = NO;
    boundaryLineView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithWhite:1.0 alpha:0.22]
            : [UIColor colorWithWhite:0.0 alpha:0.16];
    }];
    [self.contentView addSubview:boundaryLineView];
    self.boundaryLineView = boundaryLineView;

    UIView *boundaryAccentView = [[UIView alloc] init];
    boundaryAccentView.translatesAutoresizingMaskIntoConstraints = NO;
    boundaryAccentView.userInteractionEnabled = NO;
    boundaryAccentView.backgroundColor = [accentColor colorWithAlphaComponent:0.85];
    boundaryAccentView.layer.cornerRadius = 1.25;
    [self.contentView addSubview:boundaryAccentView];
    self.boundaryAccentView = boundaryAccentView;

    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.backgroundColor = UIColor.clearColor;
    static CGFloat const kPPSavedForLaterDockCornerRadius = 18.0;
    container.layer.cornerRadius = kPPSavedForLaterDockCornerRadius;
    [container pp_setShadowColor:UIColor.blackColor];
    container.layer.shadowOpacity = 0.0;
    container.layer.shadowRadius = 0.0;
    container.layer.shadowOffset = CGSizeZero;
    if (@available(iOS 13.0, *)) {
        container.layer.cornerCurve = kCACornerCurveContinuous;
    }
    [self.contentView addSubview:container];
    self.dockContainerView = container;

    UIVisualEffectView *materialView =
    [[UIVisualEffectView alloc] initWithEffect:nil];
    materialView.translatesAutoresizingMaskIntoConstraints = NO;
    materialView.clipsToBounds = YES;
    materialView.layer.cornerRadius = kPPSavedForLaterDockCornerRadius;
    materialView.backgroundColor = AppForgroundColr;
    materialView.layer.borderWidth = 1.0 / MAX(self.traitCollection.displayScale, 1.0);
    UIColor *borderColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return [accentColor colorWithAlphaComponent:0.25];
    }];
    [materialView pp_setBorderColor:[borderColor resolvedColorWithTraitCollection:self.traitCollection]];
    if (@available(iOS 13.0, *)) {
        materialView.layer.cornerCurve = kCACornerCurveContinuous;
    }
    [container addSubview:materialView];
    self.materialView = materialView;

    UIView *tintView = [[UIView alloc] init];
    tintView.translatesAutoresizingMaskIntoConstraints = NO;
    tintView.userInteractionEnabled = NO;
    tintView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [accentColor colorWithAlphaComponent:0.07];
        }
        return [accentColor colorWithAlphaComponent:0.045];
    }];
    [materialView.contentView addSubview:tintView];
    self.tintView = tintView;

    // Brand artwork already shipped with Pure Pets; deliberately non-interactive.
    UIImageView *savedCollectionArt = [[UIImageView alloc] initWithImage:[[UIImage imageNamed:@"peeking_pets"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    savedCollectionArt.translatesAutoresizingMaskIntoConstraints = NO;
    savedCollectionArt.contentMode = UIViewContentModeScaleAspectFit;
    savedCollectionArt.tintColor = accentColor;
    savedCollectionArt.alpha = 0.0;
    savedCollectionArt.userInteractionEnabled = NO;
    savedCollectionArt.accessibilityElementsHidden = YES;
    [materialView.contentView addSubview:savedCollectionArt];
    [NSLayoutConstraint activateConstraints:@[
        [savedCollectionArt.trailingAnchor constraintEqualToAnchor:materialView.contentView.trailingAnchor constant:-4],
        [savedCollectionArt.bottomAnchor constraintEqualToAnchor:materialView.contentView.bottomAnchor constant:9],
        [savedCollectionArt.widthAnchor constraintEqualToConstant:94],
        [savedCollectionArt.heightAnchor constraintEqualToConstant:66]
    ]];

    UIView *accentLine = [[UIView alloc] init];
    accentLine.translatesAutoresizingMaskIntoConstraints = NO;
    accentLine.backgroundColor = [accentColor colorWithAlphaComponent:0.92];
    accentLine.layer.cornerRadius = 2.0;
    [materialView.contentView addSubview:accentLine];
    self.accentLineView = accentLine;

    UIView *iconContainer = [[UIView alloc] init];
    iconContainer.translatesAutoresizingMaskIntoConstraints = NO;
    iconContainer.backgroundColor = [accentColor colorWithAlphaComponent:0.13];
    iconContainer.layer.cornerRadius = 12.0;
    iconContainer.layer.borderWidth = 0;
    [iconContainer pp_setBorderColor:[accentColor colorWithAlphaComponent:0.20]];
    [materialView.contentView addSubview:iconContainer];
    self.iconContainerView = iconContainer;

    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage pp_symbolNamed:@"bookmark.fill"
                                                                              pointSize:18
                                                                                 weight:UIImageSymbolWeightSemibold
                                                                                  scale:UIImageSymbolScaleMedium
                                                                                palette:@[accentColor, accentColor]
                                                                           makeTemplate:YES]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = accentColor;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconContainer addSubview:iconView];
    self.iconView = iconView;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.text = kLang(@"saved_for_later");
    titleLabel.font = PPCartScaledFont(@"Beiruti-Bold", 19.0, UIFontWeightBold, UIFontTextStyleHeadline);
    titleLabel.textColor = primaryTextColor;
    titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    titleLabel.numberOfLines = 1;
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.adjustsFontSizeToFitWidth = YES;
    titleLabel.minimumScaleFactor = 0.82;
    [titleLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [titleLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [materialView.contentView addSubview:titleLabel];
    self.titleLabel = titleLabel;

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.text = kLang(@"choose_items_to_move");
    subtitleLabel.font = PPCartScaledFont(@"Beiruti-Medium", 12.0, UIFontWeightMedium, UIFontTextStyleFootnote);
    subtitleLabel.textColor = UIColor.secondaryLabelColor;
    subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    subtitleLabel.numberOfLines = 2;
    subtitleLabel.adjustsFontForContentSizeCategory = YES;
    subtitleLabel.adjustsFontSizeToFitWidth = NO;
    subtitleLabel.minimumScaleFactor = 0.78;
    [subtitleLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [subtitleLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [materialView.contentView addSubview:subtitleLabel];
    self.subtitleLabel = subtitleLabel;

    PPInsetLabel *countBadge = [[PPInsetLabel alloc] init];
    countBadge.translatesAutoresizingMaskIntoConstraints = NO;
    countBadge.textInsets = UIEdgeInsetsMake(4.0, 10.0, 4.0, 10.0);
    countBadge.font = PPCartScaledFont(@"Beiruti-Bold", 12.2, UIFontWeightSemibold, UIFontTextStyleCaption1);
    countBadge.textColor = accentColor;
    countBadge.textAlignment = NSTextAlignmentCenter;
    countBadge.numberOfLines = 1;
    countBadge.adjustsFontForContentSizeCategory = YES;
    countBadge.adjustsFontSizeToFitWidth = YES;
    countBadge.minimumScaleFactor = 0.76;
    countBadge.backgroundColor = [accentColor colorWithAlphaComponent:0.11];
    countBadge.layer.cornerRadius = 9.0;
    countBadge.layer.masksToBounds = YES;
    countBadge.layer.borderWidth = 0;
    [countBadge pp_setBorderColor:[accentColor colorWithAlphaComponent:0.18]];
    [countBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [countBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [countBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [countBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [materialView.contentView addSubview:countBadge];
    self.countBadgeLabel = countBadge;

    UIView *chevronContainer = [[UIView alloc] init];
    chevronContainer.translatesAutoresizingMaskIntoConstraints = NO;
    chevronContainer.backgroundColor = UIColor.clearColor;
    chevronContainer.layer.cornerRadius = 17.0;
    [materialView.contentView addSubview:chevronContainer];
    self.chevronContainerView = chevronContainer;

    UIImageView *chevronView = [[UIImageView alloc] init];
    chevronView.translatesAutoresizingMaskIntoConstraints = NO;
    chevronView.tintColor = [primaryTextColor colorWithAlphaComponent:0.76];
    chevronView.contentMode = UIViewContentModeScaleAspectFit;
    [chevronContainer addSubview:chevronView];
    self.chevronView = chevronView;

    self.boundaryTopConstraint = [boundaryLineView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:18.0];
    self.dockTopConstraint = [container.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:34.0];
    self.dockBottomConstraint = [container.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8.0];
    self.subtitleTopToTitleConstraint = [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:2.0];
    self.subtitleTopToMaterialConstraint = [subtitleLabel.topAnchor constraintEqualToAnchor:materialView.contentView.topAnchor constant:12.0];
    self.titleCollapsedHeightConstraint = [titleLabel.heightAnchor constraintEqualToConstant:0.0];
    self.countCenterToTitleConstraint = [countBadge.centerYAnchor constraintEqualToAnchor:titleLabel.centerYAnchor];
    self.countCenterToMaterialConstraint = [countBadge.centerYAnchor constraintEqualToAnchor:materialView.contentView.centerYAnchor];
    NSLayoutConstraint *subtitleBottomExact = [subtitleLabel.bottomAnchor constraintEqualToAnchor:materialView.contentView.bottomAnchor constant:-12.0];
    subtitleBottomExact.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [boundaryLineView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:34.0],
        [boundaryLineView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-34.0],
        self.boundaryTopConstraint,
        [boundaryLineView.heightAnchor constraintEqualToConstant:1.0],

        [boundaryAccentView.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
        [boundaryAccentView.centerYAnchor constraintEqualToAnchor:boundaryLineView.centerYAnchor],
        [boundaryAccentView.widthAnchor constraintEqualToConstant:36.0],
        [boundaryAccentView.heightAnchor constraintEqualToConstant:2.5],

        self.dockTopConstraint,
        self.dockBottomConstraint,
        [container.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16.0],
        [container.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16.0],

        [materialView.topAnchor constraintEqualToAnchor:container.topAnchor],
        [materialView.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [materialView.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [materialView.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],

        [tintView.topAnchor constraintEqualToAnchor:materialView.contentView.topAnchor],
        [tintView.bottomAnchor constraintEqualToAnchor:materialView.contentView.bottomAnchor],
        [tintView.leadingAnchor constraintEqualToAnchor:materialView.contentView.leadingAnchor],
        [tintView.trailingAnchor constraintEqualToAnchor:materialView.contentView.trailingAnchor],

        [accentLine.leadingAnchor constraintEqualToAnchor:materialView.contentView.leadingAnchor constant:12.0],
        [accentLine.centerYAnchor constraintEqualToAnchor:materialView.contentView.centerYAnchor],
        [accentLine.widthAnchor constraintEqualToConstant:2.5],
        [accentLine.heightAnchor constraintEqualToConstant:24.0],

        [iconContainer.leadingAnchor constraintEqualToAnchor:accentLine.trailingAnchor constant:10.0],
        [iconContainer.centerYAnchor constraintEqualToAnchor:materialView.contentView.centerYAnchor],
        [iconContainer.topAnchor constraintGreaterThanOrEqualToAnchor:materialView.contentView.topAnchor constant:12.0],
        [iconContainer.bottomAnchor constraintLessThanOrEqualToAnchor:materialView.contentView.bottomAnchor constant:-12.0],
        [iconContainer.widthAnchor constraintEqualToConstant:36.0],
        [iconContainer.heightAnchor constraintEqualToConstant:36.0],

        [iconView.centerXAnchor constraintEqualToAnchor:iconContainer.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconContainer.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:18.0],
        [iconView.heightAnchor constraintEqualToConstant:18.0],

        [titleLabel.leadingAnchor constraintEqualToAnchor:iconContainer.trailingAnchor constant:10.0],
        [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:countBadge.leadingAnchor constant:-10.0],
        [titleLabel.topAnchor constraintEqualToAnchor:materialView.contentView.topAnchor constant:12.0],

        [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [subtitleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:countBadge.leadingAnchor constant:-8.0],
        self.subtitleTopToTitleConstraint,
        [subtitleLabel.bottomAnchor constraintLessThanOrEqualToAnchor:materialView.contentView.bottomAnchor constant:-12.0],
        subtitleBottomExact,

        self.countCenterToTitleConstraint,
        [countBadge.topAnchor constraintGreaterThanOrEqualToAnchor:materialView.contentView.topAnchor constant:12.0],
        [countBadge.bottomAnchor constraintLessThanOrEqualToAnchor:materialView.contentView.bottomAnchor constant:-12.0],
        [countBadge.widthAnchor constraintLessThanOrEqualToConstant:110.0],

        [chevronContainer.leadingAnchor constraintEqualToAnchor:countBadge.trailingAnchor constant:8.0],
        [chevronContainer.trailingAnchor constraintEqualToAnchor:materialView.contentView.trailingAnchor constant:-12.0],
        [chevronContainer.centerYAnchor constraintEqualToAnchor:materialView.contentView.centerYAnchor],
        [chevronContainer.widthAnchor constraintEqualToConstant:28.0],
        [chevronContainer.heightAnchor constraintEqualToConstant:28.0],

        [chevronView.centerXAnchor constraintEqualToAnchor:chevronContainer.centerXAnchor],
        [chevronView.centerYAnchor constraintEqualToAnchor:chevronContainer.centerYAnchor],
        [chevronView.widthAnchor constraintEqualToConstant:12.0],
        [chevronView.heightAnchor constraintEqualToConstant:12.0],
    ]];

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (!CGRectIsEmpty(self.dockContainerView.bounds)) {
        self.dockContainerView.layer.shadowPath =
        [UIBezierPath bezierPathWithRoundedRect:self.dockContainerView.bounds
                                  cornerRadius:self.dockContainerView.layer.cornerRadius].CGPath;
    }
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    self.hasPlayedEntry = NO;
    self.dockContainerView.alpha = 1.0;
    self.dockContainerView.transform = CGAffineTransformIdentity;
    self.accentLineView.transform = CGAffineTransformIdentity;
    self.iconContainerView.transform = CGAffineTransformIdentity;
    self.countBadgeLabel.transform = CGAffineTransformIdentity;
    self.chevronContainerView.transform = CGAffineTransformIdentity;
    self.boundaryAccentView.transform = CGAffineTransformIdentity;
    self.boundaryAccentView.alpha = 1.0;
}

- (void)configureWithSavedCount:(NSInteger)count expanded:(BOOL)expanded
{
    NSString *countText = [NSString stringWithFormat:kLang(@"saved_for_later_count_format"), (long)MAX(count, 0)];
    self.titleLabel.text = kLang(@"saved_for_later");
    self.subtitleLabel.text = expanded ? kLang(@"choose_items_to_move") : kLang(@"saved_for_later_open_hint");
    self.titleLabel.hidden = NO;
    self.titleLabel.alpha = 1.0;
    self.titleCollapsedHeightConstraint.active = NO;
    self.subtitleTopToMaterialConstraint.active = NO;
    self.subtitleTopToTitleConstraint.active = YES;
    self.countCenterToTitleConstraint.active = NO;
    self.countCenterToMaterialConstraint.active = YES;
    self.countBadgeLabel.text = countText;
    self.chevronView.image = [UIImage pp_symbolNamed:expanded ? @"chevron.up" : @"chevron.down"
                                           pointSize:12
                                              weight:UIImageSymbolWeightBold
                                               scale:UIImageSymbolScaleSmall
                                             palette:@[self.chevronView.tintColor ?: UIColor.labelColor,
                                                       self.chevronView.tintColor ?: UIColor.labelColor]
                                        makeTemplate:YES];
    self.accessibilityLabel = kLang(@"saved_for_later");
    self.accessibilityValue = countText;
    self.accessibilityHint = kLang(expanded ? @"saved_for_later_close_accessibility" : @"saved_for_later_open_hint");
    self.accessibilityTraits = UIAccessibilityTraitButton | (expanded ? UIAccessibilityTraitSelected : 0);
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated
{
    [super setHighlighted:highlighted animated:animated];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.dockContainerView.alpha = highlighted ? 0.95 : 1.0;
        return;
    }
    void (^changes)(void) = ^{
        self.dockContainerView.transform = highlighted ? CGAffineTransformMakeScale(0.985, 0.985) : CGAffineTransformIdentity;
        self.dockContainerView.alpha = highlighted ? 0.96 : 1.0;
    };
    if (!animated) {
        changes();
        return;
    }
    [UIView animateWithDuration:highlighted ? 0.10 : 0.30
                          delay:0.0
         usingSpringWithDamping:highlighted ? 1.0 : 0.74
          initialSpringVelocity:0.18
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:changes
                     completion:nil];
}

- (void)playExpansionEntryIfNeeded
{
    if (self.hasPlayedEntry || UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }
    self.hasPlayedEntry = YES;
    self.dockContainerView.alpha = 1.0;
    self.dockContainerView.transform = CGAffineTransformIdentity;
    self.accentLineView.transform = CGAffineTransformMakeScale(1.0, 0.34);
    self.iconContainerView.transform = CGAffineTransformMakeScale(0.88, 0.88);
    self.countBadgeLabel.transform = CGAffineTransformMakeScale(0.94, 0.94);
    self.chevronContainerView.transform = CGAffineTransformMakeScale(0.92, 0.92);
    self.boundaryAccentView.alpha = 0.24;
    self.boundaryAccentView.transform = CGAffineTransformMakeScale(0.34, 1.0);

    [UIView animateWithDuration:0.28
                          delay:0.0
         usingSpringWithDamping:0.86
          initialSpringVelocity:0.28
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.accentLineView.transform = CGAffineTransformIdentity;
        self.iconContainerView.transform = CGAffineTransformIdentity;
        self.countBadgeLabel.transform = CGAffineTransformIdentity;
        self.chevronContainerView.transform = CGAffineTransformIdentity;
        self.boundaryAccentView.alpha = 1.0;
        self.boundaryAccentView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

@end

// One model, one universal card renderer, and one geometry policy own the
// saved-products grid. The measured height includes real title/price/status/CTA.
static CGFloat const kPPSavedGridColumnSpacing = PPSpaceSM + PPSpaceXS;
static CGFloat const kPPSavedGridRowSpacing = PPSpaceMD;
static NSInteger const kPPSavedGridColumns = 2;

static PPUniversalCellViewModel *PPSavedForLaterViewModelForItem(CartItem *item,
                                                                  NSIndexPath * _Nullable indexPath)
{
    if (!item) return nil;
    PPUniversalCellViewModel *viewModel = [[PPUniversalCellViewModel alloc] initWithModel:item
                                                                                   context:PPCellForSavedForLater];
    viewModel.ModelID = item.itemID ?: @"";
    viewModel.title = item.name ?: @"";
    viewModel.subtitle = @"";
    viewModel.imageURL = item.imageURL ?: @"";
    viewModel.imageSize = CGSizeMake(1.0, 1.0);
    viewModel.price = @(item.price);
    viewModel.finalPrice = @(item.price);
    viewModel.priceText = [PPChatsFunc formattedCurrency:item.price] ?: @"";
    viewModel.currencyCode = @"QAR";
    viewModel.itemQuantitiy = item.stockQuantity;
    viewModel.availabilityText = item.stockQuantity == NSNotFound ? kLang(@"cart_quantity_availability_unknown") :
        (item.stockQuantity <= 0 ? kLang(@"Out of stock") : kLang(@"Available"));
    viewModel.placeholder = [UIImage imageNamed:@"placeholder"];
    viewModel.indexPath = indexPath;
    viewModel.publiclyVisible = YES;
    return viewModel;
}

static CGSize PPSavedGridCardSize(CGFloat width, BOOL accessibility)
{
    CGFloat available = MAX(0.0, width - 2.0 * kCartScreenHorizontalInset);
    CGFloat cardWidth = MAX(1.0, floor((available - kPPSavedGridColumnSpacing) / kPPSavedGridColumns));
    // iOS 16+ can measure its SwiftUI card content and remove the oversized
    // blank area. Keep the older UIKit renderer's taller fallback on iOS 15.
    BOOL supportsMeasuredHeight = NO;
    if (@available(iOS 16.0, *)) {
        supportsMeasuredHeight = YES;
    }
    CGFloat compactHeight = accessibility ? MAX(390.0, cardWidth + 220.0) : MAX(296.0, cardWidth + 128.0);
    CGFloat legacyHeight = accessibility ? MAX(420.0, cardWidth + 232.0) : MAX(356.0, cardWidth + 163.0);
    CGFloat cardHeight = supportsMeasuredHeight ? compactHeight : legacyHeight;
    return CGSizeMake(cardWidth, ceil(cardHeight));
}

static CGSize PPSavedGridCardSizeForItem(CartItem *item, CGFloat width, BOOL accessibility)
{
    CGSize fallback = PPSavedGridCardSize(width, accessibility);
    if (!item) return fallback;
    if (@available(iOS 16.0, *)) {
        PPUniversalCellViewModel *viewModel = PPSavedForLaterViewModelForItem(item, nil);
        NSString *category = UIApplication.sharedApplication.preferredContentSizeCategory ?: UIContentSizeCategoryLarge;
        CGFloat measured = [PPUniversalCardHostingCell discoveryFittingHeightForViewModel:viewModel
                                                                                     width:fallback.width
                                                                       contentSizeCategory:category
                                                                       dataViewPresentation:YES];
        if (isfinite(measured) && measured > 0.0) {
            // The measured card contains its media, full product facts and CTA.
            // Preserve a small safe floor for short titles without imposing
            // the larger legacy minimum on every saved product.
            fallback.height = MAX(accessibility ? 336.0 : 276.0, ceil(measured));
        }
    }
    return fallback;
}

@interface PPSavedForLaterFlowLayout : UICollectionViewFlowLayout
@end

@implementation PPSavedForLaterFlowLayout
- (BOOL)flipsHorizontallyInOppositeLayoutDirection { return YES; }
@end

@interface PPSavedForLaterGridTableCell : UITableViewCell <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, PPUniversalCellDelegate>
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, copy) NSArray<CartItem *> *items;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *itemSignatures;
@property (nonatomic, copy, nullable) NSString *pendingItemID;
@property (nonatomic, copy, nullable) NSString *pendingOperation;
@property (nonatomic, copy, nullable) void (^onMoveToCart)(CartItem *item);
@property (nonatomic, copy, nullable) void (^onRemove)(CartItem *item);
- (void)configureWithItems:(NSArray<CartItem *> *)items;
- (void)configureWithItems:(NSArray<CartItem *> *)items completion:(dispatch_block_t _Nullable)completion;
- (void)setPendingItemID:(NSString * _Nullable)itemID operation:(NSString * _Nullable)operation;
- (UICollectionViewCell * _Nullable)cellForItemID:(NSString *)itemID;
+ (CGFloat)heightForWidth:(CGFloat)width items:(NSArray<CartItem *> *)items accessibility:(BOOL)accessibility;
@end

@implementation PPSavedForLaterGridTableCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (!self) return nil;

    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.contentView.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.items = @[];
    self.itemSignatures = @{};

    UICollectionViewFlowLayout *layout = [[PPSavedForLaterFlowLayout alloc] init];
    layout.scrollDirection = UICollectionViewScrollDirectionVertical;
    layout.minimumInteritemSpacing = kPPSavedGridColumnSpacing;
    layout.minimumLineSpacing = kPPSavedGridRowSpacing;
    layout.sectionInset = UIEdgeInsetsMake(0.0, kCartScreenHorizontalInset, PPSpaceSM, kCartScreenHorizontalInset);

    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    _collectionView.accessibilityIdentifier = @"cart.savedForLater.grid";
    _collectionView.backgroundColor = UIColor.clearColor;
    _collectionView.scrollEnabled = NO;
    _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _collectionView.alwaysBounceVertical = NO;
    _collectionView.showsVerticalScrollIndicator = NO;
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    [PPUniversalCell pp_registerInCollectionView:_collectionView];
    [self.contentView addSubview:_collectionView];

    [NSLayoutConstraint activateConstraints:@[
        [_collectionView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
        [_collectionView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
        [_collectionView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
        [_collectionView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor]
    ]];
    return self;
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    self.items = @[];
    self.itemSignatures = @{};
    self.pendingItemID = nil;
    self.pendingOperation = nil;
    self.onMoveToCart = nil;
    self.onRemove = nil;
    [self.collectionView reloadData];
}

- (NSString *)pp_signatureForItem:(CartItem *)item
{
    return [NSString stringWithFormat:@"%@|%@|%@|%.6f|%.6f|%ld|%ld",
            item.itemID ?: @"", item.name ?: @"", item.imageURL ?: @"",
            item.price, item.originalPrice, (long)item.stockQuantity, (long)item.quantity];
}

- (void)configureWithItems:(NSArray<CartItem *> *)items
{
    [self configureWithItems:items completion:nil];
}

- (void)configureWithItems:(NSArray<CartItem *> *)items completion:(dispatch_block_t)completion
{
    NSArray<CartItem *> *nextItems = [items copy] ?: @[];
    NSArray<CartItem *> *previousItems = self.items ?: @[];
    NSMutableArray<NSString *> *previousIDs = [NSMutableArray arrayWithCapacity:previousItems.count];
    NSMutableArray<NSString *> *nextIDs = [NSMutableArray arrayWithCapacity:nextItems.count];
    NSMutableDictionary<NSString *, NSString *> *previousSignatures = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSString *> *nextSignatures = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *previousIDSet = [NSMutableSet set];
    NSMutableSet<NSString *> *nextIDSet = [NSMutableSet set];

    for (CartItem *item in previousItems) {
        NSString *itemID = item.itemID ?: @"";
        [previousIDs addObject:itemID];
        [previousIDSet addObject:itemID];
        previousSignatures[itemID] = self.itemSignatures[itemID] ?: [self pp_signatureForItem:item];
    }
    for (CartItem *item in nextItems) {
        NSString *itemID = item.itemID ?: @"";
        [nextIDs addObject:itemID];
        [nextIDSet addObject:itemID];
        nextSignatures[itemID] = [self pp_signatureForItem:item];
    }

    NSMutableArray<NSIndexPath *> *deletedPaths = [NSMutableArray array];
    NSMutableArray<NSIndexPath *> *insertedPaths = [NSMutableArray array];
    NSMutableArray<NSString *> *changedIDs = [NSMutableArray array];
    NSMutableArray<NSString *> *previousCommonOrder = [NSMutableArray array];
    NSMutableArray<NSString *> *nextCommonOrder = [NSMutableArray array];

    for (NSInteger index = 0; index < (NSInteger)previousIDs.count; index += 1) {
        NSString *itemID = previousIDs[index];
        if (![nextIDSet containsObject:itemID]) {
            [deletedPaths addObject:[NSIndexPath indexPathForItem:index inSection:0]];
        } else {
            [previousCommonOrder addObject:itemID];
        }
    }
    for (NSInteger index = 0; index < (NSInteger)nextIDs.count; index += 1) {
        NSString *itemID = nextIDs[index];
        if (![previousIDSet containsObject:itemID]) {
            [insertedPaths addObject:[NSIndexPath indexPathForItem:index inSection:0]];
        } else {
            [nextCommonOrder addObject:itemID];
            if (![previousSignatures[itemID] isEqualToString:nextSignatures[itemID]]) {
                [changedIDs addObject:itemID];
            }
        }
    }

    BOOL stableCommonOrder = [previousCommonOrder isEqualToArray:nextCommonOrder];
    BOOL uniqueIDs = (previousIDSet.count == previousIDs.count) &&
        (nextIDSet.count == nextIDs.count) &&
        ![previousIDSet containsObject:@""] &&
        ![nextIDSet containsObject:@""];
    NSInteger currentCollectionItems = [self.collectionView numberOfSections] > 0
        ? [self.collectionView numberOfItemsInSection:0]
        : 0;
    BOOL deletedInBounds = YES;
    for (NSIndexPath *path in deletedPaths) {
        if (path.item < 0 || path.item >= currentCollectionItems) {
            deletedInBounds = NO;
            break;
        }
    }
    BOOL insertedInBounds = YES;
    for (NSIndexPath *path in insertedPaths) {
        if (path.item < 0 || path.item >= (NSInteger)nextItems.count) {
            insertedInBounds = NO;
            break;
        }
    }
    BOOL canBatchUpdate = (deletedPaths.count > 0 || insertedPaths.count > 0) &&
        stableCommonOrder &&
        uniqueIDs &&
        deletedInBounds &&
        insertedInBounds &&
        self.collectionView.dataSource == self &&
        self.collectionView.window != nil &&
        CGRectGetWidth(self.collectionView.bounds) > 1.0 &&
        !self.collectionView.hasUncommittedUpdates &&
        [self.collectionView numberOfSections] > 0 &&
        currentCollectionItems == (NSInteger)previousItems.count &&
        ((NSInteger)previousItems.count - (NSInteger)deletedPaths.count + (NSInteger)insertedPaths.count) == (NSInteger)nextItems.count;

    __weak typeof(self) weakSelf = self;
    void (^finish)(void) = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            if (completion) completion();
            return;
        }
        [strongSelf.collectionView.collectionViewLayout invalidateLayout];
        if (strongSelf.collectionView.window != nil) {
            [strongSelf.collectionView layoutIfNeeded];
        }
        [strongSelf pp_refreshVisibleActionStates];
        if (completion) completion();
    };

    if (canBatchUpdate) {
        // Pre-warm SwiftUI card height measurements outside performBatchUpdates so UIKit
        // never instantiates a UIHostingController re-entrantly inside a batch transaction.
        BOOL accessibility = UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
        CGFloat collectionWidth = CGRectGetWidth(self.collectionView.bounds);
        for (CartItem *candidate in nextItems) {
            PPSavedGridCardSizeForItem(candidate, collectionWidth, accessibility);
        }
        [self.collectionView performBatchUpdates:^{
            // UIKit must capture the old item count before this data-source snapshot changes.
            self.items = nextItems;
            self.itemSignatures = nextSignatures;
            if (deletedPaths.count > 0) [self.collectionView deleteItemsAtIndexPaths:deletedPaths];
            if (insertedPaths.count > 0) [self.collectionView insertItemsAtIndexPaths:insertedPaths];
        } completion:^(__unused BOOL finished) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) {
                if (completion) completion();
                return;
            }
            if (changedIDs.count > 0) {
                BOOL canReloadItems = strongSelf.collectionView.window != nil &&
                    !strongSelf.collectionView.hasUncommittedUpdates &&
                    [strongSelf.collectionView numberOfSections] > 0 &&
                    [strongSelf.collectionView numberOfItemsInSection:0] == (NSInteger)strongSelf.items.count;
                if (canReloadItems) {
                    NSMutableArray<NSIndexPath *> *reloadPaths = [NSMutableArray array];
                    for (NSInteger index = 0; index < (NSInteger)strongSelf.items.count; index += 1) {
                        if ([changedIDs containsObject:strongSelf.items[index].itemID ?: @""]) {
                            [reloadPaths addObject:[NSIndexPath indexPathForItem:index inSection:0]];
                        }
                    }
                    if (reloadPaths.count > 0) [strongSelf.collectionView reloadItemsAtIndexPaths:reloadPaths];
                } else {
                    [strongSelf.collectionView reloadData];
                }
            }
            finish();
        }];
        return;
    }

    // Non-batched paths still replace the snapshot before reloadData/reloadItems.
    self.items = nextItems;
    self.itemSignatures = nextSignatures;

    BOOL collectionMatchesCount = self.collectionView.window != nil &&
        !self.collectionView.hasUncommittedUpdates &&
        [self.collectionView numberOfSections] > 0 &&
        [self.collectionView numberOfItemsInSection:0] == (NSInteger)self.items.count;

    if (deletedPaths.count > 0 || insertedPaths.count > 0 || !collectionMatchesCount) {
        [self.collectionView reloadData];
        finish();
        return;
    }

    if (changedIDs.count > 0) {
        NSMutableArray<NSIndexPath *> *reloadPaths = [NSMutableArray array];
        for (NSInteger index = 0; index < (NSInteger)self.items.count; index += 1) {
            if ([changedIDs containsObject:self.items[index].itemID ?: @""]) {
                [reloadPaths addObject:[NSIndexPath indexPathForItem:index inSection:0]];
            }
        }
        if (reloadPaths.count > 0) [self.collectionView reloadItemsAtIndexPaths:reloadPaths];
    }
    finish();
}

- (void)setPendingItemID:(NSString *)itemID operation:(NSString *)operation
{
    self.pendingItemID = itemID.length > 0 ? itemID : nil;
    self.pendingOperation = self.pendingItemID ? operation : nil;
    [self pp_refreshVisibleActionStates];
}

- (void)pp_refreshVisibleActionStates
{
    for (NSIndexPath *indexPath in self.collectionView.indexPathsForVisibleItems) {
        if (indexPath.item >= (NSInteger)self.items.count) continue;
        UICollectionViewCell *cell = [self.collectionView cellForItemAtIndexPath:indexPath];
        [self pp_updateActionStateForCell:cell item:self.items[indexPath.item]];
    }
}

- (void)pp_updateActionStateForCell:(UICollectionViewCell *)cell item:(CartItem *)item
{
    if (!cell || !item) return;
    BOOL isPendingItem = self.pendingItemID.length > 0 && [item.itemID isEqualToString:self.pendingItemID];
    NSString *operation = isPendingItem ? self.pendingOperation : nil;
    BOOL blocked = self.pendingItemID.length > 0;
    if ([cell conformsToProtocol:@protocol(PPUniversalMoveToCartHandling)]) {
        [(id<PPUniversalMoveToCartHandling>)cell setSavedForLaterActionState:operation blocked:blocked];
    }
    UIButton *removeButton = (UIButton *)[cell viewWithTag:9741];
    UIActivityIndicatorView *indicator = (UIActivityIndicatorView *)[cell viewWithTag:9742];
    if (![removeButton isKindOfClass:UIButton.class]) return;
    BOOL removing = isPendingItem && [operation isEqualToString:@"remove"];
    removeButton.enabled = !blocked;
    removeButton.accessibilityLabel = removing ? kLang(@"saved_for_later_unsaving") : kLang(@"saved_for_later_unsave_action");
    removeButton.accessibilityHint = kLang(@"saved_for_later_unsave_hint");
    if (removing) {
        [removeButton setImage:nil forState:UIControlStateNormal];
        [indicator startAnimating];
    } else {
        [indicator stopAnimating];
        [removeButton setImage:[UIImage systemImageNamed:@"bookmark.slash"] forState:UIControlStateNormal];
    }
}

+ (CGFloat)heightForWidth:(CGFloat)width items:(NSArray<CartItem *> *)items accessibility:(BOOL)accessibility
{
    if (items.count == 0 || width <= 0.0) return 0.0;
    NSInteger rowCount = (items.count + kPPSavedGridColumns - 1) / kPPSavedGridColumns;
    CGFloat totalHeight = PPSpaceSM;
    for (NSInteger row = 0; row < rowCount; row += 1) {
        CGFloat rowHeight = 0.0;
        for (NSInteger column = 0; column < kPPSavedGridColumns; column += 1) {
            NSInteger itemIndex = row * kPPSavedGridColumns + column;
            if (itemIndex >= (NSInteger)items.count) break;
            CGSize cardSize = PPSavedGridCardSizeForItem(items[itemIndex], width, accessibility);
            rowHeight = MAX(rowHeight, cardSize.height);
        }
        totalHeight += rowHeight;
        if (row + 1 < rowCount) totalHeight += kPPSavedGridRowSpacing;
    }
    return ceil(totalHeight);
}

- (PPUniversalCellViewModel *)pp_viewModelForItem:(CartItem *)item indexPath:(NSIndexPath *)indexPath
{
    return PPSavedForLaterViewModelForItem(item, indexPath);
}

- (void)pp_removeButtonTapped:(UIButton *)button
{
    UIView *ancestor = button.superview;
    while (ancestor && ![ancestor isKindOfClass:UICollectionViewCell.class]) {
        ancestor = ancestor.superview;
    }
    if (!ancestor) return;
    NSIndexPath *indexPath = [self.collectionView indexPathForCell:(UICollectionViewCell *)ancestor];
    if (!indexPath || indexPath.item >= (NSInteger)self.items.count || !self.onRemove || self.pendingItemID.length > 0) return;
    self.onRemove(self.items[indexPath.item]);
}

- (void)pp_addRemoveButtonToCell:(UICollectionViewCell *)cell
{
    UIButton *button = (UIButton *)[cell viewWithTag:9741];
    if (![button isKindOfClass:UIButton.class]) {
        button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        button.tag = 9741;
        button.accessibilityLabel = kLang(@"saved_for_later_unsave_action");
        button.accessibilityHint = kLang(@"saved_for_later_unsave_hint");
        button.tintColor = PPSavedCartAccent();
        button.backgroundColor = [UIColor systemBackgroundColor];
        PPApplyContinuousCorners(button, PPCornerSmall);
        button.layer.masksToBounds = YES;
        [button setImage:[UIImage systemImageNamed:@"bookmark.slash"] forState:UIControlStateNormal];
        [cell addSubview:button];
        [NSLayoutConstraint activateConstraints:@[
            [button.topAnchor constraintEqualToAnchor:cell.topAnchor constant:PPSpaceMD],
            [button.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-PPSpaceMD],
            [button.widthAnchor constraintEqualToConstant:PPTouchTargetMin],
            [button.heightAnchor constraintEqualToConstant:PPTouchTargetMin]
        ]];
    }
    [button removeTarget:nil action:NULL forControlEvents:UIControlEventTouchUpInside];
    [button addTarget:self action:@selector(pp_removeButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
    [button.superview bringSubviewToFront:button];

    UIActivityIndicatorView *indicator = (UIActivityIndicatorView *)[cell viewWithTag:9742];
    if (![indicator isKindOfClass:UIActivityIndicatorView.class]) {
        indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        indicator.translatesAutoresizingMaskIntoConstraints = NO;
        indicator.tag = 9742;
        indicator.hidesWhenStopped = YES;
        indicator.userInteractionEnabled = NO;
        [button addSubview:indicator];
        [NSLayoutConstraint activateConstraints:@[
            [indicator.centerXAnchor constraintEqualToAnchor:button.centerXAnchor],
            [indicator.centerYAnchor constraintEqualToAnchor:button.centerYAnchor]
        ]];
    }
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    PPUniversalCell *cell = (PPUniversalCell *)[PPUniversalCell pp_dequeueFromCollectionView:collectionView indexPath:indexPath];
    if (indexPath.item >= (NSInteger)self.items.count) return cell;

    CartItem *item = self.items[indexPath.item];
    PPUniversalCellViewModel *viewModel = [self pp_viewModelForItem:item indexPath:indexPath];
    cell.delegate = self;
    cell.indexPath = indexPath;
    cell.context = PPCellForSavedForLater;
    cell.layoutMode = PPCellLayoutModePinterest;
    cell.discountStyle = PPDiscountStylePlain;
    cell.hideTopBadge = YES;
    cell.showsSubtitle = NO;
    cell.forceShowsOwnerMenuButton = NO;
    cell.dataViewPresentation = YES;
    cell.userBordersV2 = YES;
    cell.onTap = nil;
    [cell applyViewModel:viewModel
                 context:PPCellForSavedForLater
              layoutMode:PPCellLayoutModePinterest
            discountMode:PPDiscountStylePlain
              imageLoader:^(UIImageView *imageView, NSString *url, UIImage *placeholder, UIView *card) {
        (void)card;
        [GM setImageFromUrlString:url imageView:imageView phImage:@"placeholder"];
    }];

    if ([cell conformsToProtocol:@protocol(PPUniversalMoveToCartHandling)]) {
        __weak typeof(self) weakSelf = self;
        [(id<PPUniversalMoveToCartHandling>)cell setMoveToCartHandler:^(PPUniversalCellViewModel *universalModel) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            NSString *modelID = universalModel.ModelID ?: @"";
            if (!strongSelf || modelID.length == 0) return;
            for (CartItem *savedItem in strongSelf.items) {
                if ([savedItem.itemID isEqualToString:modelID]) {
                    void (^moveHandler)(CartItem *) = strongSelf.onMoveToCart;
                    if (moveHandler) {
                        // Defer out of SwiftUI's synchronous Button action pass before
                        // snapshotting or mutating UIHostingConfiguration state.
                        dispatch_async(dispatch_get_main_queue(), ^{
                            moveHandler(savedItem);
                        });
                    }
                    return;
                }
            }
        }];
    }
    [self pp_addRemoveButtonToCell:cell];
    [self pp_updateActionStateForCell:cell item:item];
    return cell;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section
{
    (void)collectionView;
    (void)section;
    return self.items.count;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath
{
    (void)layout;
    BOOL accessibility = UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
    if (indexPath.item >= (NSInteger)self.items.count) {
        return PPSavedGridCardSize(CGRectGetWidth(collectionView.bounds), accessibility);
    }
    return PPSavedGridCardSizeForItem(self.items[indexPath.item], CGRectGetWidth(collectionView.bounds), accessibility);
}

- (UICollectionViewCell *)cellForItemID:(NSString *)itemID
{
    if (itemID.length == 0) return nil;
    for (NSInteger index = 0; index < (NSInteger)self.items.count; index += 1) {
        if ([self.items[index].itemID isEqualToString:itemID]) {
            return [self.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:index inSection:0]];
        }
    }
    return nil;
}

- (void)PPUniversalCell_tapMoveToCart:(PPUniversalCellViewModel *)universalModel
{
    for (CartItem *item in self.items) {
        if ([item.itemID isEqualToString:universalModel.ModelID]) {
            void (^moveHandler)(CartItem *) = self.onMoveToCart;
            if (moveHandler) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    moveHandler(item);
                });
            }
            return;
        }
    }
}

@end

@interface CartViewController ()
@property (nonatomic, strong, nullable) PPCartBranchBannerView *branchBannerView;
@property (nonatomic, strong) PPSPinnerView *spinner;

@property (nonatomic, strong) UITableView *cartTableView;
@property (nonatomic, strong) PPContextAwareCheckoutView *summaryView;
@property (nonatomic, strong) PPBackgroundView *premiumBackgroundView;
@property (nonatomic, strong) UIView *headerChromeContainerView;
@property (nonatomic, strong) UIVisualEffectView *headerChromeView;
@property (nonatomic, strong) UIView *headerTintOverlayView;
@property (nonatomic, strong) UIView *headerPrimaryOrbView;
@property (nonatomic, strong) UIView *headerSecondaryOrbView;
@property (nonatomic, strong) UIView *headerIconContainerView;
@property (nonatomic, strong) UIImageView *headerIconView;
@property (nonatomic, strong) UILabel *headerBadgeLabel;
@property (nonatomic, strong) UILabel *headerTitleLabel;
@property (nonatomic, strong) UILabel *headerSubtitleLabel;
@property (nonatomic, strong) UILabel *headerCompactSummaryLabel;
@property (nonatomic, strong) UIButton *headerEditButton;
@property (nonatomic, strong) UIStackView *headerMetricsStack;
@property (nonatomic, strong) UILabel *itemsMetricLabel;
@property (nonatomic, strong) UILabel *subtotalMetricLabel;
@property (nonatomic, strong) UILabel *shippingMetricLabel;
@property (nonatomic, strong) UIView *headerAccentBarView;
@property (nonatomic, strong, nullable) NSLayoutConstraint *headerHeightConstraint;
@property (nonatomic, strong) UIView *undoContainerView;
@property (nonatomic, strong) UILabel *undoLabel;
@property (nonatomic, strong) UIButton *undoButton;
@property (nonatomic, strong) CartItem *lastRemovedCartItem;
@property (nonatomic, assign) NSInteger lastRemovedCartIndex;
@property (nonatomic, assign) NSUInteger undoPresentationToken;

@property (nonatomic,
           strong,
           nullable) NSLayoutConstraint *tableBottomConstraint;
@property (nonatomic, strong, readonly) PPEmptyStateConfig *config;
@property (nonatomic, assign) BOOL isPerformingTableMutation;
@property (nonatomic, assign) NSUInteger pendingQuantitySyncReloadSkips;
@property (nonatomic, assign) BOOL cartEditingModeActive;
@property (nonatomic, assign) BOOL didRunEntranceAnimation;
@property (nonatomic, assign) BOOL didPrimeInitialCartScrollPosition;
@property (nonatomic, assign) BOOL didPrimeInitialCartLayout;
@property (nonatomic, assign) CGFloat lastCartTableLayoutWidth;
@property (nonatomic, assign) CGFloat headerCollapseProgress;
@property (nonatomic, assign) BOOL savedForLaterExpanded;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *savedAvailability;
@property (nonatomic, strong) NSMutableSet<NSString *> *savedAvailabilityRequests;
@property (nonatomic, copy) NSString *savedAvailabilityBranch;
@property (nonatomic, assign) NSUInteger savedAvailabilityGeneration;
@property (nonatomic, copy, nullable) NSString *pendingSavedForLaterItemID;
@property (nonatomic, copy, nullable) NSString *pendingSavedForLaterOperation;
@property (nonatomic, copy, nullable) NSString *completedSavedForLaterItemID;
@property (nonatomic, copy, nullable) NSArray<CartItem *> *frozenCartItemsDuringSavedMove;
@property (nonatomic, copy, nullable) NSArray<CartItem *> *frozenSavedItemsDuringSavedMove;
@property (nonatomic, assign) NSUInteger savedForLaterAnimationToken;
@property (nonatomic, assign) BOOL savedForLaterRevealInProgress;
@property (nonatomic, assign) BOOL savedForLaterRetainsEmptyDockDuringTransition;
@property (nonatomic, weak, nullable) UIButton *savedForLaterFooterPillButton;
@property (nonatomic, strong, nullable) UINotificationFeedbackGenerator *savedMoveFeedbackGenerator;

- (void)pp_updateSavedForLaterFooter;
- (void)pp_refreshSavedAvailability;
- (BOOL)pp_isSavedForLaterMoveInProgress;
- (NSArray<CartItem *> *)pp_displayedCartItems;
- (void)pp_clearFrozenSavedMoveSnapshots;
- (BOOL)pp_cartTableRowCountMatchesDataSource;
- (void)pp_reconcileCartTableWithoutBatchWithCompletion:(dispatch_block_t _Nullable)completion;
- (void)pp_remeasureCartRows;
- (void)pp_savedInventoryDidUpdate:(NSNotification *)notification;
- (void)pp_fetchSavedAccessory:(CartItem *)item completion:(void (^)(PetAccessory * _Nullable, NSInteger, NSInteger))completion;
- (void)pp_handleSavedPrimaryAction:(CartItem *)item;
- (void)pp_submitSavedStockNotification:(CartItem *)item;
- (CartItem *)pp_copySavedCartItem:(CartItem *)item;
- (NSArray<CartItem *> *)pp_savedForLaterItems;
- (BOOL)pp_savedForLaterGridMode;
- (NSInteger)pp_savedForLaterInlineRowCount;
- (BOOL)pp_isSavedForLaterDockIndexPath:(NSIndexPath *)indexPath;
- (BOOL)pp_isSavedForLaterGridIndexPath:(NSIndexPath *)indexPath;
- (CartItem *)pp_savedForLaterItemAtIndexPath:(NSIndexPath *)indexPath;
- (void)pp_scrollToSavedForLaterDockAnimated:(BOOL)animated;
- (void)pp_scrollToLastSavedForLaterRowAnimated:(BOOL)animated;
- (void)pp_setSavedForLaterExpanded:(BOOL)expanded
                            animated:(BOOL)animated
                          sourceView:(UIView * _Nullable)sourceView;
- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item;
- (void)pp_moveCartItemToSavedForLater:(CartItem *)item;
- (NSInteger)pp_cartRowForItem:(CartItem *)targetItem;
- (void)pp_confirmRemoveSavedForLaterItem:(CartItem *)item;
- (void)pp_registerStockNotificationForSavedItem:(CartItem *)item;
- (void)pp_configureActiveCartCell:(PPCartTableCell *)cell item:(CartItem *)item;
- (void)pp_configureSavedCartCell:(PPCartTableCell *)cell item:(CartItem *)item;
- (PPSavedForLaterGridTableCell *)pp_savedForLaterGridCell;
- (void)pp_configureSavedForLaterGridCell:(PPSavedForLaterGridTableCell *)cell;
- (void)pp_configureSavedForLaterGridCell:(PPSavedForLaterGridTableCell *)cell completion:(dispatch_block_t _Nullable)completion;
- (UIView *)pp_savedForLaterSourceViewForItem:(CartItem *)item;
- (void)pp_refreshVisibleSavedItemID:(NSString * _Nullable)itemID;
- (void)pp_animateTransferSnapshot:(UIView * _Nullable)snapshot
                     toTargetFrame:(CGRect)targetFrame
                        completion:(void (^ _Nullable)(void))completion;
- (void)pp_presentGridSavedMoveForItem:(CartItem *)item
                       sourceSnapshot:(UIView * _Nullable)sourceSnapshot
                               partial:(BOOL)partial
                         oldCartCount:(NSInteger)oldCartCount
                           oldCartRow:(NSInteger)oldCartRow;
- (void)pp_performSavedTransferTableUpdates:(dispatch_block_t)updates
                                  completion:(void (^ _Nullable)(BOOL finished))completion;

@end

@implementation CartViewController

- (PPBottomSurfaceKind)pp_preferredBottomSurfaceKind
{
    return CartManager.sharedManager.cartItems.count > 0
        ? PPBottomSurfaceKindSummaryBottomBar
        : PPBottomSurfaceKindNone;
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

- (void)viewDidLoad {
    [super viewDidLoad];
    self.hidesBottomBarWhenPushed = YES;

    [self pp_applyCartScreenBackgroundColor];
    [self pp_installPremiumCartBackgroundViewIfNeeded];
    [self pp_updatePremiumCartBackgroundAppearance];

    CGFloat initialTableWidth = CGRectGetWidth(UIScreen.mainScreen.bounds);
    CGFloat initialTableHeight = CGRectGetHeight(UIScreen.mainScreen.bounds);
    self.cartTableView = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, initialTableWidth, initialTableHeight) style:UITableViewStylePlain];
    self.cartTableView.dataSource = self;
    self.cartTableView.delegate = self;
    self.cartTableView.backgroundColor = UIColor.clearColor;
    self.cartTableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.cartTableView.separatorColor = UIColor.clearColor;
    self.cartTableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.cartTableView.showsHorizontalScrollIndicator = NO;
    self.cartTableView.showsVerticalScrollIndicator = NO;
    self.cartTableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.cartTableView.contentInset = UIEdgeInsetsMake(28.0, 0.0, kCartTableBottomInset + 24.0, 0.0);
    self.cartTableView.scrollIndicatorInsets = UIEdgeInsetsMake(28.0, 0.0, kCartTableBottomInset + 12.0, 0.0);
    self.cartTableView.rowHeight = UITableViewAutomaticDimension;
    self.cartTableView.estimatedRowHeight = 220.0;
    if (@available(iOS 15.0, *)) {
        self.cartTableView.sectionHeaderTopPadding = 0.0;
    }

    [self.cartTableView registerClass:[PPCartTableCell class] forCellReuseIdentifier:kPPCartTableCellIdentifier];
    [self.cartTableView registerClass:[PPSavedForLaterDockTableCell class] forCellReuseIdentifier:kPPCartSavedDockCellIdentifier];
    [self.cartTableView registerClass:[PPSavedForLaterGridTableCell class] forCellReuseIdentifier:kPPCartSavedGridCellIdentifier];

    // Start hidden — pp_runEntranceAnimationIfNeeded reveals with spring animation.
    self.cartTableView.alpha = 0.0;
    [self.view addSubview:self.cartTableView];

    [self setSummuryViewAtBottom];
    [self pp_setupUndoBarIfNeeded];

    [NSLayoutConstraint activateConstraints:@[
        [self.cartTableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.cartTableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.cartTableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor]
    ]];
    self.tableBottomConstraint =
    [self.cartTableView.bottomAnchor constraintEqualToAnchor:self.summaryView.topAnchor
                                                    constant:0.0];
    self.tableBottomConstraint.active = YES;

    [self.view bringSubviewToFront:self.summaryView];
    if (self.undoContainerView) {
        [self.view bringSubviewToFront:self.undoContainerView];
    }

    // Empty state config (reused)
    [self emptyViewConfiger];

    // Notifications
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(updateViewFromSync)
                                                 name:kCartUpdatedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_updateSavedForLaterFooter)
                                                 name:@"PPSaveForLaterUpdatedNotification"
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_savedInventoryDidUpdate:)
                                                 name:PPStoreBranchInventoryDidUpdateNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_cartContentSizeCategoryDidChange:)
                                                 name:UIContentSizeCategoryDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleCartStoreBranchChangedNotification:)
                                                 name:kCartStoreBranchChangedNotification
                                               object:nil];
    
    // Initial UI
    [self setupFormFooterFrom:@"LOAD"];
    [self updateTotalLabel];
    [self pp_updateSavedForLaterFooter];
    [self pp_applyEmptyStateIfNeeded];
}

- (void)pp_cartContentSizeCategoryDidChange:(NSNotification *)notification
{
    (void)notification;
    // Let scaled labels update before asking the table for its new row heights.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded || self.isPerformingTableMutation ||
            [self pp_isSavedForLaterMoveInProgress] ||
            self.cartTableView.hasUncommittedUpdates ||
            ![self pp_cartTableRowCountMatchesDataSource]) return;
        [self pp_sizeBranchBannerForWidth:CGRectGetWidth(self.cartTableView.bounds)];
        [UIView performWithoutAnimation:^{
            [self.cartTableView beginUpdates];
            [self.cartTableView endUpdates];
        }];
    });
}

- (void)setSummuryViewAtBottom
{
    self.summaryView = [[PPContextAwareCheckoutView alloc] init];
    self.summaryView.presentationMode = PPContextAwareCheckoutModeCart;
    [self.summaryView setCollapsible:YES initiallyCollapsed:YES];
    
    [self.view addSubview:self.summaryView];
    [self.summaryView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:0.0].active = YES;
    [self.summaryView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor].active = YES;
    [self.summaryView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor].active = YES;

    // Suppress the internal cardView entrance animation; this VC uses
    // its own entrance in pp_runEntranceAnimationIfNeeded instead.
    [self.summaryView skipCardEntranceAnimation];

    __weak typeof(self) weakSelf = self;
    self.summaryView.onTapCheckOut = ^{
        NSLog(@"🛒 Checkout tapped on CART      +Helper");
        [weakSelf checkoutTapped];
    };

    PPCartSummary *initSummary = [PPCartCalculator currentSummary];

    [UIView performWithoutAnimation:^{
        [self.summaryView updateTotalsWithItems:initSummary.subtotal shipping:initSummary.shippingFee showTitle:NO];
        self.summaryView.showDetails = YES;
        [self.summaryView updatePreviewItems:CartManager.sharedManager.cartItems];
        self.summaryView.showsItemsPreview = NO;
        [self.summaryView setCheckoutBTNTitle:kLang(@"Checkout")
                                        image:[UIImage pp_symbolNamed:Language.isRTL ? @"arrow.left" : @"arrow.right"
                                                            pointSize:18
                                                               weight:UIImageSymbolWeightSemibold
                                                                scale:UIImageSymbolScaleLarge
                                                              palette:@[AppForgroundColr, AppForgroundColr]
                                                         makeTemplate:NO]];
        [self.summaryView invalidateIntrinsicContentSize];
        [self.summaryView setNeedsLayout];
    }];

    if ([CartManager sharedManager].cartItems.count > 0) {
        [self.summaryView pp_startTrustBannerShimmer];
    }

    self.summaryView.alpha = initSummary.uniqueItems > 0 ? 1.0 : 0.0;
    self.summaryView.transform = CGAffineTransformIdentity;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    // UIKit has just laid out this hierarchy. Forcing the self-sizing summary
    // through another synchronous layout here re-enters transition layout
    // (seen in the cart-to-payment scene-update watchdog report).

    if (self.undoContainerView && !CGRectIsEmpty(self.undoContainerView.bounds)) {
        self.undoContainerView.layer.shadowPath =
            [UIBezierPath bezierPathWithRoundedRect:self.undoContainerView.bounds
                                      cornerRadius:self.undoContainerView.layer.cornerRadius].CGPath;
    }

    if (!self.didPrimeInitialCartScrollPosition && self.cartTableView) {
        CGFloat restingOffsetY = -self.cartTableView.adjustedContentInset.top;
        self.cartTableView.contentOffset = CGPointMake(0.0, restingOffsetY);
        self.didPrimeInitialCartScrollPosition = YES;
    }

    CGFloat tableWidth = CGRectGetWidth(self.cartTableView.bounds);
    if (self.branchBannerView && !self.isPerformingTableMutation && !self.cartTableView.hasUncommittedUpdates &&
        fabs(CGRectGetWidth(self.branchBannerView.bounds) - tableWidth) > 0.5) {
        [self pp_sizeBranchBannerForWidth:tableWidth];
    }
    if (!self.didPrimeInitialCartLayout && self.cartTableView && tableWidth > 0) {
        self.didPrimeInitialCartLayout = YES;
        if (fabs(self.lastCartTableLayoutWidth - tableWidth) > 0.5) {
            self.lastCartTableLayoutWidth = tableWidth;
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self || !self.isViewLoaded || self.isPerformingTableMutation ||
                    [self pp_isSavedForLaterMoveInProgress] ||
                    self.cartTableView.hasUncommittedUpdates ||
                    ![self pp_cartTableRowCountMatchesDataSource]) return;
                [UIView performWithoutAnimation:^{
                    [self.cartTableView beginUpdates];
                    [self.cartTableView endUpdates];
                }];
            });
        }
    }
}

- (void)reloadFormData {
    // All pricing now flows through PPCartCalculator — no local math needed.
    // updateTotalLabel and pp_cartDidUpdate handle the UI refresh path.
}
- (void)setupFormFooterFrom:(NSString *)setupFrom {
    
  // // [self pp_applyEmptyStateIfNeeded];
}


-(void)startEditingCartItems
{
    UIAlertController *menu = [UIAlertController
                               alertControllerWithTitle:kLang(@"cart_support_menu_title")
                               message:nil
                               preferredStyle:UIAlertControllerStyleActionSheet];

    UIAlertAction *callAction = [UIAlertAction actionWithTitle:kLang(@"Call")
                                                         style:UIAlertActionStyleDefault
                                                       handler:^(__unused UIAlertAction * _Nonnull action) {
        [AppClasses callPhoneNumber:kCartSupportPhoneNumber fromViewController:self];
    }];
    [menu addAction:callAction];

    UIAlertAction *chatAction = [UIAlertAction actionWithTitle:kLang(@"cart_support_chat")
                                                         style:UIAlertActionStyleDefault
                                                       handler:^(__unused UIAlertAction * _Nonnull action) {
        if (!UserManager.sharedManager.isUserLoggedIn) {
            [UserManager showPromptOnTopController];
            return;
        }
        [[ChManager sharedManager] openSupportChatFromController:self];
    }];
    [menu addAction:chatAction];

    UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:kLang(@"cancel")
                                                           style:UIAlertActionStyleCancel
                                                         handler:nil];
    [menu addAction:cancelAction];

    UIPopoverPresentationController *popover = menu.popoverPresentationController;
    if (popover) {
        UIBarButtonItem *sourceButton = self.navigationItem.rightBarButtonItem;
        if (sourceButton) {
            popover.barButtonItem = sourceButton;
        } else {
            popover.sourceView = self.view;
            popover.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds),
                                            CGRectGetMinY(self.view.bounds) + 44.0,
                                            1.0,
                                            1.0);
        }
        popover.permittedArrowDirections = UIPopoverArrowDirectionAny;
    }

    [self presentViewController:menu animated:YES completion:nil];
}

- (BOOL)pp_hasEditableCartItems
{
    return [CartManager sharedManager].cartItems.count > 0;
}

- (void)pp_toggleCartEditMode
{
    [self pp_setCartEditing:!self.cartTableView.isEditing animated:YES];
}

- (void)pp_setCartEditing:(BOOL)editing animated:(BOOL)animated
{
    if (editing && (self.isPerformingTableMutation || [self pp_isSavedForLaterMoveInProgress])) {
        return;
    }
    BOOL shouldEdit = editing && [self pp_hasEditableCartItems];
    self.cartEditingModeActive = shouldEdit;
    [self.cartTableView setEditing:shouldEdit animated:animated];
    [self pp_refreshCartEditControls];
}

- (UIButton *)pp_cartTrailingEditButtonWithTitle:(NSString *)title isEditing:(BOOL)isEditing
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title ?: @"" forState:UIControlStateNormal];
    button.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:button];
    [button addTarget:self action:@selector(pp_toggleCartEditMode) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_refreshCartEditControls
{
    BOOL isEditing = self.cartTableView.isEditing || self.cartEditingModeActive;
    BOOL hasItems = [self pp_hasEditableCartItems];
    NSString *title = isEditing ? kLang(@"Done") : kLang(@"Edit");
    UIButton *editButton = [self pp_cartTrailingEditButtonWithTitle:title isEditing:isEditing];
    editButton.enabled = hasItems || isEditing;
    editButton.alpha = editButton.enabled ? 1.0 : 0.46;
    editButton.accessibilityLabel = title;
    editButton.accessibilityHint = kLang(@"editing_mode");
    editButton.accessibilityIdentifier = @"cart.editButton";

    UIBarButtonItem *editItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:editButton];
    editItem.enabled = hasItems || isEditing;
    editItem.accessibilityLabel = title;
    editItem.accessibilityHint = kLang(@"editing_mode");
    self.navigationItem.rightBarButtonItem = editItem;

    [self pp_styleHeaderEditButton:self.headerEditButton];
}

-(void)viewWillAppear:(BOOL)animated
{
    self.didPrimeInitialCartLayout = NO;
    self.savedAvailabilityBranch = nil;
    self.savedAvailabilityGeneration++;
    if (![self pp_isSavedForLaterMoveInProgress]) {
        [self pp_clearFrozenSavedMoveSnapshots];
        self.isPerformingTableMutation = NO;
        self.cartTableView.userInteractionEnabled = YES;
    }
    self.savedForLaterRevealInProgress = NO;
    [CartManager.sharedManager refreshPricingConfiguration];
    [super viewWillAppear:animated];

    [self pp_navBarApplyBase:PPNavBarBaseLayoutAuto button:nil title:kLang(@"cartTitle") showBack:NO];
    [self pp_applyCartScreenBackgroundColor];
    [self pp_updatePremiumCartBackgroundAppearance];

    NSString *leadingSymbol = [self pp_cartCanNavigateBackInStack] ? ([Language isRTL] ? @"chevron.right" : @"chevron.left") : @"house.fill";
    UIButton *leadingBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [leadingBtn setImage:[UIImage systemImageNamed:leadingSymbol] forState:UIControlStateNormal];
    [leadingBtn addTarget:self action:@selector(pp_handleLeadingCartNavigation) forControlEvents:UIControlEventTouchUpInside];
    leadingBtn.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [PPAuthScaffoldView applyNavigationButtonStyleToButton:leadingBtn];
    UIBarButtonItem *leadingItem = [PPAuthScaffoldView standaloneNavigationItemWithButton:leadingBtn];
    leadingItem.accessibilityLabel =
    [self pp_cartCanNavigateBackInStack]
    ? NSLocalizedString(@"Back", @"Navigate back")
    : NSLocalizedString(@"Home", @"Navigate home");
    self.navigationItem.leftBarButtonItem = leadingItem;

    [self pp_refreshCartEditControls];

    [self.summaryView setCheckoutLoading:NO];
    [self pp_updateTotalLabelUpdatingBottomSurface:NO];
    [self.summaryView invalidateIntrinsicContentSize];
    [self.summaryView setNeedsLayout];
    [self.view setNeedsLayout];
    [self.premiumBackgroundView startAnimations];
    [self pp_updateSavedForLaterFooter];
    [self pp_applyBottomSurfaceAnimated:animated];

    // Hydrate live petAccessories availability so restored cart lines reflect current
    // stock instead of showing "يلزم التحقق من التوفر".
    [CartManager.sharedManager refreshCartStockAvailabilityForced:YES completion:nil];

    // Check if any cart items are unavailable in the active store branch
    NSMutableArray<CartItem *> *initialOutOfStock = [NSMutableArray array];
    for (CartItem *item in CartManager.sharedManager.cartItems) {
        if ([CartManager.sharedManager availableQuantityForItem:item] == 0) {
            [initialOutOfStock addObject:item];
        }
    }
    if (initialOutOfStock.count > 0) {
        NSString *branchName = [[PPStoreBranchManager sharedManager] localizedCurrentBranchName] ?: @"";
        [self pp_showBranchNoticeWithBranchName:branchName outOfStockItems:initialOutOfStock clampedItems:@[]];
    }
}

- (void)pp_applyCartScreenBackgroundColor
{
    UIColor *canvas = PPCartScreenBackgroundColor();
    self.view.backgroundColor = canvas;
    self.navigationController.view.backgroundColor = canvas;
    self.cartTableView.backgroundColor = UIColor.clearColor;
    self.cartTableView.backgroundView.backgroundColor = UIColor.clearColor;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self pp_runEntranceAnimationIfNeeded];
}

- (BOOL)pp_cartCanNavigateBackInStack
{
    UINavigationController *navigationController = self.navigationController;
    if (![navigationController isKindOfClass:UINavigationController.class]) {
        return NO;
    }
    return navigationController.viewControllers.count > 1 &&
    navigationController.viewControllers.lastObject == self;
}

- (void)pp_handleLeadingCartNavigation
{
    if ([self pp_cartCanNavigateBackInStack]) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }

    UITabBarController *tabBarController = self.tabBarController;
    if (tabBarController.viewControllers.count > 0) {
        UIViewController *homeController = tabBarController.viewControllers.firstObject;
        if ([homeController isKindOfClass:UINavigationController.class]) {
            UINavigationController *homeNavigationController = (UINavigationController *)homeController;
            BOOL isCurrentNavigation = (homeNavigationController == self.navigationController);
            [homeNavigationController popToRootViewControllerAnimated:isCurrentNavigation];
            tabBarController.selectedIndex = 0;
            return;
        }
        tabBarController.selectedIndex = 0;
        return;
    }

    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
        return;
    }

    [self.navigationController popToRootViewControllerAnimated:YES];
}

-(void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    self.isPerformingTableMutation = NO;
    self.savedForLaterRevealInProgress = NO;
    self.cartTableView.userInteractionEnabled = YES;
    //[[NSNotificationCenter defaultCenter]   postNotificationName:PPExpandSystemTabBarNotification  object:nil];
    [_summaryView pp_stopTrustBannerShimmer];
    [self.premiumBackgroundView stopAnimations];
    [self pp_hideUndoBarAnimated:NO clearPayload:NO];
}

- (void)continueShopping
{
    [self pp_handleLeadingCartNavigation];
}

- (void)pp_installPremiumCartBackgroundViewIfNeeded
{
    // The Cart screen now shares Home's semantic canvas; remove the former
    // cart-only animated backdrop instead of layering a second color system.
    [self.premiumBackgroundView stopAnimations];
    [self.premiumBackgroundView removeFromSuperview];
    self.premiumBackgroundView = nil;
}

- (void)pp_updatePremiumCartBackgroundAppearance
{
    [self pp_installPremiumCartBackgroundViewIfNeeded];
    UIColor *canvas = PPCartScreenBackgroundColor();
    self.view.backgroundColor = canvas;
    self.navigationController.view.backgroundColor = canvas;
    self.cartTableView.backgroundColor = UIColor.clearColor;
    self.cartTableView.backgroundView.backgroundColor = UIColor.clearColor;
}

- (UILabel *)pp_buildMetricLabel
{
    PPInsetLabel *label = [[PPInsetLabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.textInsets = UIEdgeInsetsMake(14.0, 14.0, 14.0, 14.0);
    label.numberOfLines = 0;
    label.textAlignment = Language.alignmentForCurrentLanguage;
    label.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    label.layer.cornerRadius = 24.0;
    label.layer.masksToBounds = YES;
    label.layer.borderWidth = 0.8;
    [label pp_setBorderColor:[UIColor colorWithWhite:1.0 alpha:0.10]];
    label.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.11];
    return label;
}

- (void)pp_applyMetricLabel:(UILabel *)label
                      title:(NSString *)title
                      value:(NSString *)value
                 valueColor:(UIColor *)valueColor
{
    if (!label) return;

    NSMutableParagraphStyle *paragraphStyle = [[NSMutableParagraphStyle alloc] init];
    paragraphStyle.alignment = Language.alignmentForCurrentLanguage;
    paragraphStyle.lineSpacing = 2.0;

    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:title ?: @""
                                                                             attributes:@{
        NSFontAttributeName: [GM MidFontWithSize:10.5],
        NSForegroundColorAttributeName: [UIColor.labelColor colorWithAlphaComponent:0.56],
        NSParagraphStyleAttributeName: paragraphStyle
    }];

    NSString *valueLine = value.length > 0 ? [NSString stringWithFormat:@"\n%@", value] : @"";
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:valueLine
                                                                  attributes:@{
        NSFontAttributeName: [GM boldFontWithSize:17],
        NSForegroundColorAttributeName: valueColor ?: UIColor.labelColor,
        NSParagraphStyleAttributeName: paragraphStyle
    }]];

    label.attributedText = text;
}

- (void)pp_styleHeaderSupportButton:(UIButton *)button
{
    if (!button) return;

    UIImage *supportImage = [UIImage pp_symbolNamed:@"headphones.dots"
                                          pointSize:14
                                             weight:UIImageSymbolWeightSemibold
                                              scale:UIImageSymbolScaleMedium
                                            palette:@[AppPrimaryTextClr ?: UIColor.labelColor,
                                                      AppPrimaryTextClr ?: UIColor.labelColor]
                                       makeTemplate:YES];

    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.image = supportImage;
        config.imagePlacement = NSDirectionalRectEdgeLeading;
        config.imagePadding = 6.0;
        config.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 14.0, 10.0, 14.0);
        config.baseForegroundColor = AppPrimaryTextClr ?: UIColor.labelColor;
        config.background.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
        config.background.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.10];
        config.background.strokeWidth = 0.8;
        config.attributedTitle = [[NSAttributedString alloc] initWithString:kLang(@"Support")
                                                                  attributes:@{
            NSFontAttributeName: [GM boldFontWithSize:13],
            NSForegroundColorAttributeName: AppPrimaryTextClr ?: UIColor.labelColor
        }];
        button.configuration = config;
    } else {
        [button setTitle:kLang(@"Support") forState:UIControlStateNormal];
        [button setImage:supportImage forState:UIControlStateNormal];
        [button setTitleColor:AppPrimaryTextClr ?: UIColor.labelColor forState:UIControlStateNormal];
        button.tintColor = AppPrimaryTextClr ?: UIColor.labelColor;
        button.titleLabel.font = [GM boldFontWithSize:13];
        button.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
        button.layer.cornerRadius = 19.0;
        button.layer.borderWidth = 0.8;
        [button pp_setBorderColor:[UIColor colorWithWhite:1.0 alpha:0.10]];
        button.contentEdgeInsets = UIEdgeInsetsMake(10.0, 14.0, 10.0, 14.0);
    }

    button.accessibilityLabel = NSLocalizedString(@"a11y_btn_cart_support", @"Contact support");
    button.accessibilityHint = NSLocalizedString(@"a11y_btn_cart_support_hint", @"Double-tap to contact customer support");
}

- (void)pp_styleHeaderEditButton:(UIButton *)button
{
    if (!button) return;

    BOOL isEditing = self.cartTableView.isEditing || self.cartEditingModeActive;
    BOOL hasItems = [CartManager sharedManager].cartItems.count > 0;
    NSString *title = isEditing ? kLang(@"Done") : kLang(@"Edit");
    NSString *symbolName = isEditing ? @"checkmark" : @"pencil";
    UIColor *foregroundColor = AppPrimaryTextClr ?: UIColor.labelColor;
    UIColor *backgroundColor = [UIColor colorWithWhite:1.0 alpha:(hasItems || isEditing) ? 0.14 : 0.07];
    UIColor *borderColor = [UIColor colorWithWhite:1.0 alpha:(hasItems || isEditing) ? 0.10 : 0.06];
    UIImage *editImage = [UIImage pp_symbolNamed:symbolName
                                       pointSize:14
                                          weight:UIImageSymbolWeightSemibold
                                           scale:UIImageSymbolScaleMedium
                                         palette:@[foregroundColor, foregroundColor]
                                    makeTemplate:YES];

    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.image = editImage;
        config.imagePlacement = NSDirectionalRectEdgeLeading;
        config.imagePadding = 6.0;
        config.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 14.0, 10.0, 14.0);
        config.baseForegroundColor = foregroundColor;
        config.background.backgroundColor = backgroundColor;
        config.background.strokeColor = borderColor;
        config.background.strokeWidth = 0.8;
        config.attributedTitle = [[NSAttributedString alloc] initWithString:title
                                                                  attributes:@{
            NSFontAttributeName: [GM boldFontWithSize:13],
            NSForegroundColorAttributeName: foregroundColor
        }];
        button.configuration = config;
    } else {
        [button setTitle:title forState:UIControlStateNormal];
        [button setImage:editImage forState:UIControlStateNormal];
        [button setTitleColor:foregroundColor forState:UIControlStateNormal];
        button.tintColor = foregroundColor;
        button.titleLabel.font = [GM boldFontWithSize:13];
        button.backgroundColor = backgroundColor;
        button.layer.cornerRadius = 19.0;
        button.layer.borderWidth = 0.8;
        [button pp_setBorderColor:borderColor];
        button.contentEdgeInsets = UIEdgeInsetsMake(10.0, 14.0, 10.0, 14.0);
    }

    button.enabled = hasItems || isEditing;
    button.alpha = button.enabled ? 1.0 : 0.46;
    button.accessibilityLabel = title;
    button.accessibilityHint = kLang(@"editing_mode");
}

- (void)pp_setUndoButtonTitle:(NSString *)title
{
    NSString *resolvedTitle = title ?: kLang(@"cart_undo_action");
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = self.undoButton.configuration;
        config.attributedTitle = [[NSAttributedString alloc] initWithString:resolvedTitle
                                                                  attributes:@{
            NSFontAttributeName: [GM boldFontWithSize:14],
            NSForegroundColorAttributeName: UIColor.whiteColor
        }];
        self.undoButton.configuration = config;
    } else {
        [self.undoButton setTitle:resolvedTitle forState:UIControlStateNormal];
    }
}

- (void)pp_buildHeaderChrome
{
    if (self.headerChromeContainerView || self.headerChromeView) return;

    UIView *containerView = [[UIView alloc] init];
    containerView.translatesAutoresizingMaskIntoConstraints = NO;
    containerView.backgroundColor = UIColor.clearColor;
    containerView.layer.cornerRadius = 34.0;
    [containerView pp_setShadowColor:UIColor.blackColor];
    containerView.layer.shadowOpacity = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.03 : 0.08;
    containerView.layer.shadowOffset = CGSizeMake(0.0, 14.0);
    containerView.layer.shadowRadius = 24.0;
    containerView.layer.masksToBounds = NO;
    if (@available(iOS 13.0, *)) {
        containerView.layer.cornerCurve = kCACornerCurveContinuous;
    }

    UIBlurEffect *effect = nil;
    if (@available(iOS 13.0, *)) {
        effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
    }

    UIVisualEffectView *chromeView = [[UIVisualEffectView alloc] initWithEffect:effect];
    chromeView.translatesAutoresizingMaskIntoConstraints = NO;
    chromeView.layer.cornerRadius = 34.0;
    chromeView.clipsToBounds = YES;
    chromeView.layer.masksToBounds = YES;
    chromeView.layer.borderWidth = 1.0;
    UIColor *chromeBorderDynamic = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat a = (tc.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.68 * 0.18 : 0.68;
        return [[UIColor whiteColor] colorWithAlphaComponent:a];
    }];
    [chromeView pp_setBorderColor:[chromeBorderDynamic resolvedColorWithTraitCollection:self.traitCollection]];
    UIColor *chromeSurfaceColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.17 green:0.17 blue:0.19 alpha:0.92];
        }
        return [[UIColor whiteColor] colorWithAlphaComponent:0.82];
    }];
    chromeView.backgroundColor = chromeSurfaceColor;
    chromeView.contentView.layer.cornerRadius = 34.0;
    chromeView.contentView.clipsToBounds = YES;
    if (@available(iOS 13.0, *)) {
        chromeView.layer.cornerCurve = kCACornerCurveContinuous;
        chromeView.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    }

    UIView *tintOverlay = [[UIView alloc] init];
    tintOverlay.translatesAutoresizingMaskIntoConstraints = NO;
    tintOverlay.userInteractionEnabled = NO;
    tintOverlay.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.22 green:0.19 blue:0.17 alpha:0.50];
        }
        return [[UIColor colorWithRed:0.99 green:0.96 blue:0.93 alpha:1.0] colorWithAlphaComponent:0.72];
    }];
    tintOverlay.layer.cornerRadius = 34.0;
    tintOverlay.clipsToBounds = YES;
    if (@available(iOS 13.0, *)) {
        tintOverlay.layer.cornerCurve = kCACornerCurveContinuous;
    }

    UIColor *brandColor = AppPrimaryClr ?: UIColor.systemOrangeColor;

    UIView *primaryOrb = [[UIView alloc] init];
    primaryOrb.translatesAutoresizingMaskIntoConstraints = NO;
    primaryOrb.userInteractionEnabled = NO;
    primaryOrb.backgroundColor = [brandColor colorWithAlphaComponent:0.16];
    primaryOrb.layer.cornerRadius = 94.0;
    [primaryOrb pp_setShadowColor:[brandColor colorWithAlphaComponent:0.50]];
    primaryOrb.layer.shadowOpacity = 0.16;
    primaryOrb.layer.shadowRadius = 42.0;
    primaryOrb.layer.shadowOffset = CGSizeZero;

    UIView *secondaryOrb = [[UIView alloc] init];
    secondaryOrb.translatesAutoresizingMaskIntoConstraints = NO;
    secondaryOrb.userInteractionEnabled = NO;
    secondaryOrb.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat a = (tc.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.40 * 0.18 : 0.40;
        return [[UIColor whiteColor] colorWithAlphaComponent:a];
    }];
    secondaryOrb.layer.cornerRadius = 58.0;
    UIColor *secGlowShadowColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat a = (tc.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.45 * 0.18 : 0.45;
        return [[UIColor whiteColor] colorWithAlphaComponent:a];
    }];
    [secondaryOrb pp_setShadowColor:[secGlowShadowColor resolvedColorWithTraitCollection:self.traitCollection]];
    secondaryOrb.layer.shadowOpacity = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.04 : 0.20;
    secondaryOrb.layer.shadowRadius = 22.0;
    secondaryOrb.layer.shadowOffset = CGSizeZero;

    UIView *accentBar = [[UIView alloc] init];
    accentBar.translatesAutoresizingMaskIntoConstraints = NO;
    accentBar.backgroundColor = brandColor;
    accentBar.layer.cornerRadius = 3.0;

    UIView *iconContainer = [[UIView alloc] init];
    iconContainer.translatesAutoresizingMaskIntoConstraints = NO;
    iconContainer.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    iconContainer.layer.cornerRadius = 30.0;
    iconContainer.layer.borderWidth = 0.8;
    [iconContainer pp_setBorderColor:[UIColor colorWithWhite:1.0 alpha:0.12]];

    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage pp_symbolNamed:@"bag.fill"
                                                                              pointSize:24
                                                                                 weight:UIImageSymbolWeightSemibold
                                                                                  scale:UIImageSymbolScaleLarge
                                                                                palette:@[AppPrimaryClr ?: UIColor.labelColor,
                                                                                          AppPrimaryClr ?: UIColor.labelColor]
                                                                           makeTemplate:YES]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = AppPrimaryClr ?: UIColor.labelColor;
    iconView.contentMode = UIViewContentModeScaleAspectFit;

    PPInsetLabel *badgeLabel = [[PPInsetLabel alloc] init];
    badgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    badgeLabel.textInsets = UIEdgeInsetsMake(6.0, 10.0, 6.0, 10.0);
    badgeLabel.text = @"PURE PETS";
    badgeLabel.font = [GM boldFontWithSize:11];
    badgeLabel.textColor = AppPrimaryClr;
    badgeLabel.textAlignment = NSTextAlignmentCenter;
    badgeLabel.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.13];
    badgeLabel.layer.cornerRadius = 14.0;
    badgeLabel.layer.masksToBounds = YES;
    badgeLabel.layer.borderWidth = 0.8;
    [badgeLabel pp_setBorderColor:[UIColor colorWithWhite:1.0 alpha:0.12]];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [GM boldFontWithSize:30];
    titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    titleLabel.numberOfLines = 1;
    titleLabel.adjustsFontSizeToFitWidth = YES;
    titleLabel.minimumScaleFactor = 0.82;
    titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    titleLabel.text = kLang(@"cartTitle");
    [titleLabel setContentCompressionResistancePriority:UILayoutPriorityRequired
                                                forAxis:UILayoutConstraintAxisVertical];
    [titleLabel setContentCompressionResistancePriority:UILayoutPriorityRequired
                                                forAxis:UILayoutConstraintAxisHorizontal];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.numberOfLines = 1;
    subtitleLabel.font = [GM MidFontWithSize:14];
    subtitleLabel.textColor = [UIColor.labelColor colorWithAlphaComponent:0.60];
    subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [subtitleLabel setContentCompressionResistancePriority:UILayoutPriorityRequired
                                                   forAxis:UILayoutConstraintAxisVertical];

    PPInsetLabel *compactSummaryLabel = [[PPInsetLabel alloc] init];
    compactSummaryLabel.translatesAutoresizingMaskIntoConstraints = NO;
    compactSummaryLabel.textInsets = UIEdgeInsetsMake(6.0, 10.0, 6.0, 10.0);
    compactSummaryLabel.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    compactSummaryLabel.layer.cornerRadius = 14.0;
    compactSummaryLabel.layer.masksToBounds = YES;
    compactSummaryLabel.layer.borderWidth = 0.8;
    [compactSummaryLabel pp_setBorderColor:[UIColor colorWithWhite:1.0 alpha:0.10]];
    compactSummaryLabel.numberOfLines = 1;
    compactSummaryLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    compactSummaryLabel.textAlignment = NSTextAlignmentCenter;
    compactSummaryLabel.adjustsFontSizeToFitWidth = YES;
    compactSummaryLabel.minimumScaleFactor = 0.84;
    compactSummaryLabel.alpha = 0.0;
    [compactSummaryLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow
                                                         forAxis:UILayoutConstraintAxisHorizontal];
    [compactSummaryLabel setContentHuggingPriority:UILayoutPriorityDefaultLow
                                           forAxis:UILayoutConstraintAxisHorizontal];

    UIButton *editButton = [UIButton buttonWithType:UIButtonTypeSystem];
    editButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self pp_styleHeaderEditButton:editButton];
    [editButton addTarget:self action:@selector(pp_toggleCartEditMode) forControlEvents:UIControlEventTouchUpInside];

    UILabel *itemsMetricLabel = [self pp_buildMetricLabel];
    UILabel *subtotalMetricLabel = [self pp_buildMetricLabel];
    UILabel *shippingMetricLabel = [self pp_buildMetricLabel];

    UIStackView *metricsStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        itemsMetricLabel,
        subtotalMetricLabel,
        shippingMetricLabel
    ]];
    metricsStack.translatesAutoresizingMaskIntoConstraints = NO;
    metricsStack.axis = UILayoutConstraintAxisHorizontal;
    metricsStack.alignment = UIStackViewAlignmentFill;
    metricsStack.distribution = UIStackViewDistributionFillEqually;
    metricsStack.spacing = 12.0;

    UIView *spacer = [[UIView alloc] init];
    spacer.translatesAutoresizingMaskIntoConstraints = NO;
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [spacer setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView *topRow = [[UIStackView alloc] initWithArrangedSubviews:@[
        badgeLabel,
        spacer,
        editButton
    ]];
    topRow.translatesAutoresizingMaskIntoConstraints = NO;
    topRow.axis = UILayoutConstraintAxisHorizontal;
    topRow.alignment = UIStackViewAlignmentCenter;
    topRow.spacing = 12.0;

    UIView *titleCluster = [[UIView alloc] init];
    titleCluster.translatesAutoresizingMaskIntoConstraints = NO;

    [titleCluster addSubview:titleLabel];
    [titleCluster addSubview:subtitleLabel];

    [NSLayoutConstraint activateConstraints:@[
        [titleLabel.topAnchor constraintEqualToAnchor:titleCluster.topAnchor],
        [titleLabel.leadingAnchor constraintEqualToAnchor:titleCluster.leadingAnchor],
        [titleLabel.trailingAnchor constraintEqualToAnchor:titleCluster.trailingAnchor],

        [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:6.0],
        [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleCluster.leadingAnchor],
        [subtitleLabel.trailingAnchor constraintEqualToAnchor:titleCluster.trailingAnchor],
        [subtitleLabel.bottomAnchor constraintEqualToAnchor:titleCluster.bottomAnchor]
    ]];

    UIStackView *heroRow = [[UIStackView alloc] initWithArrangedSubviews:@[
        iconContainer,
        titleCluster
    ]];
    heroRow.translatesAutoresizingMaskIntoConstraints = NO;
    heroRow.axis = UILayoutConstraintAxisHorizontal;
    heroRow.alignment = UIStackViewAlignmentTop;
    heroRow.spacing = 14.0;

    [self.view addSubview:containerView];
    [containerView addSubview:chromeView];
    [chromeView.contentView addSubview:tintOverlay];
    [chromeView.contentView addSubview:primaryOrb];
    [chromeView.contentView addSubview:secondaryOrb];
    [chromeView.contentView addSubview:accentBar];
    [chromeView.contentView addSubview:topRow];
    [chromeView.contentView addSubview:compactSummaryLabel];
    [chromeView.contentView addSubview:heroRow];
    [chromeView.contentView addSubview:metricsStack];
    [iconContainer addSubview:iconView];

    NSLayoutConstraint *heightConstraint = [containerView.heightAnchor constraintEqualToConstant:kCartHeaderExpandedHeight];
    [NSLayoutConstraint activateConstraints:@[
        [containerView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:kCartHeaderTopInset],
        [containerView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:kCartScreenHorizontalInset],
        [containerView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-kCartScreenHorizontalInset],
        heightConstraint,

        [chromeView.topAnchor constraintEqualToAnchor:containerView.topAnchor],
        [chromeView.leadingAnchor constraintEqualToAnchor:containerView.leadingAnchor],
        [chromeView.trailingAnchor constraintEqualToAnchor:containerView.trailingAnchor],
        [chromeView.bottomAnchor constraintEqualToAnchor:containerView.bottomAnchor],

        [tintOverlay.topAnchor constraintEqualToAnchor:chromeView.contentView.topAnchor],
        [tintOverlay.leadingAnchor constraintEqualToAnchor:chromeView.contentView.leadingAnchor],
        [tintOverlay.trailingAnchor constraintEqualToAnchor:chromeView.contentView.trailingAnchor],
        [tintOverlay.bottomAnchor constraintEqualToAnchor:chromeView.contentView.bottomAnchor],

        [primaryOrb.widthAnchor constraintEqualToConstant:188.0],
        [primaryOrb.heightAnchor constraintEqualToConstant:188.0],
        [primaryOrb.topAnchor constraintEqualToAnchor:chromeView.contentView.topAnchor constant:-82.0],
        [primaryOrb.trailingAnchor constraintEqualToAnchor:chromeView.contentView.trailingAnchor constant:82.0],

        [secondaryOrb.widthAnchor constraintEqualToConstant:116.0],
        [secondaryOrb.heightAnchor constraintEqualToConstant:116.0],
        [secondaryOrb.bottomAnchor constraintEqualToAnchor:chromeView.contentView.bottomAnchor constant:42.0],
        [secondaryOrb.leadingAnchor constraintEqualToAnchor:chromeView.contentView.leadingAnchor constant:-34.0],

        [accentBar.topAnchor constraintEqualToAnchor:chromeView.contentView.topAnchor constant:14.0],
        [accentBar.leadingAnchor constraintEqualToAnchor:chromeView.contentView.leadingAnchor constant:18.0],
        [accentBar.widthAnchor constraintEqualToConstant:72.0],
        [accentBar.heightAnchor constraintEqualToConstant:6.0],

        [topRow.topAnchor constraintEqualToAnchor:chromeView.contentView.topAnchor constant:18.0],
        [topRow.leadingAnchor constraintEqualToAnchor:chromeView.contentView.leadingAnchor constant:18.0],
        [topRow.trailingAnchor constraintEqualToAnchor:chromeView.contentView.trailingAnchor constant:-18.0],

        [compactSummaryLabel.centerXAnchor constraintEqualToAnchor:chromeView.contentView.centerXAnchor],
        [compactSummaryLabel.centerYAnchor constraintEqualToAnchor:editButton.centerYAnchor],
        [compactSummaryLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:badgeLabel.trailingAnchor constant:10.0],
        [compactSummaryLabel.trailingAnchor constraintLessThanOrEqualToAnchor:editButton.leadingAnchor constant:-10.0],
        [compactSummaryLabel.widthAnchor constraintLessThanOrEqualToAnchor:chromeView.contentView.widthAnchor multiplier:0.42],
        [compactSummaryLabel.heightAnchor constraintEqualToConstant:30.0],

        [iconContainer.widthAnchor constraintEqualToConstant:60.0],
        [iconContainer.heightAnchor constraintEqualToConstant:60.0],
        [iconView.centerXAnchor constraintEqualToAnchor:iconContainer.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconContainer.centerYAnchor],

        [editButton.heightAnchor constraintEqualToConstant:40.0],

        [heroRow.topAnchor constraintEqualToAnchor:topRow.bottomAnchor constant:18.0],
        [heroRow.leadingAnchor constraintEqualToAnchor:chromeView.contentView.leadingAnchor constant:18.0],
        [heroRow.trailingAnchor constraintEqualToAnchor:chromeView.contentView.trailingAnchor constant:-18.0],

        [metricsStack.topAnchor constraintEqualToAnchor:heroRow.bottomAnchor constant:8.0],
        [metricsStack.leadingAnchor constraintEqualToAnchor:heroRow.leadingAnchor],
        [metricsStack.trailingAnchor constraintEqualToAnchor:heroRow.trailingAnchor],
        [metricsStack.heightAnchor constraintEqualToConstant:68.0],

        [itemsMetricLabel.heightAnchor constraintGreaterThanOrEqualToConstant:68.0]
    ]];

    self.headerChromeContainerView = containerView;
    self.headerChromeView = chromeView;
    self.headerTintOverlayView = tintOverlay;
    self.headerAccentBarView = accentBar;
    self.headerPrimaryOrbView = primaryOrb;
    self.headerSecondaryOrbView = secondaryOrb;
    self.headerIconContainerView = iconContainer;
    self.headerIconView = iconView;
    self.headerBadgeLabel = badgeLabel;
    self.headerTitleLabel = titleLabel;
    self.headerSubtitleLabel = subtitleLabel;
    self.headerCompactSummaryLabel = compactSummaryLabel;
    self.headerEditButton = editButton;
    self.headerMetricsStack = metricsStack;
    self.itemsMetricLabel = itemsMetricLabel;
    self.subtotalMetricLabel = subtotalMetricLabel;
    self.shippingMetricLabel = shippingMetricLabel;
    self.headerHeightConstraint = heightConstraint;
}

- (NSString *)pp_shippingMetricValueForSummary:(PPCartSummary *)summary
{
    if (!summary || summary.shippingFee <= 0.009) {
        return kLang(@"Free");
    }
    return [PPChatsFunc formattedCurrency:summary.shippingFee];
}

- (NSAttributedString *)pp_compactHeaderSummaryTextForSummary:(PPCartSummary *)summary
{
    PPCartSummary *resolvedSummary = summary ?: [PPCartCalculator currentSummary];
    NSString *valueText = [PPChatsFunc formattedCurrency:resolvedSummary.subtotal];
    NSString *titleText = resolvedSummary.totalQuantity > 0 ? kLang(@"Subtotal") : kLang(@"empty_cart_title");

    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"%@  ", titleText]
                                                                             attributes:@{
        NSFontAttributeName: [GM MidFontWithSize:11.0],
        NSForegroundColorAttributeName: [UIColor.labelColor colorWithAlphaComponent:0.60]
    }];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:valueText
                                                                  attributes:@{
        NSFontAttributeName: [GM boldFontWithSize:13.0],
        NSForegroundColorAttributeName: AppPrimaryTextClr ?: UIColor.labelColor
    }]];
    return text;
}

- (void)pp_updateHeaderChromeForScrollOffset:(CGFloat)offsetY
{
    if (!self.headerHeightConstraint || !(self.headerChromeContainerView ?: self.headerChromeView)) {
        return;
    }

    CGFloat restingOffsetY = -self.cartTableView.adjustedContentInset.top;
    CGFloat normalizedOffset = offsetY - restingOffsetY;
    CGFloat collapseRange = MAX(1.0, kCartHeaderExpandedHeight - kCartHeaderCollapsedHeight);
    CGFloat collapseProgress = MIN(1.0, MAX(0.0, normalizedOffset) / collapseRange);
    CGFloat stretchAmount = 0.0;
    CGFloat headerHeight = kCartHeaderExpandedHeight - (collapseRange * collapseProgress);

    if (normalizedOffset < 0.0) {
        stretchAmount = MIN(kCartHeaderStretchLimit, fabs(normalizedOffset) * 0.35);
        headerHeight = kCartHeaderExpandedHeight + stretchAmount;
    }

    self.headerHeightConstraint.constant = headerHeight;
    [self pp_applyHeaderCollapseProgress:collapseProgress stretchAmount:stretchAmount];

    self.cartTableView.scrollIndicatorInsets = UIEdgeInsetsMake(headerHeight + 10.0,
                                                                0.0,
                                                                kCartTableBottomInset,
                                                                0.0);
}

- (void)pp_applyHeaderCollapseProgress:(CGFloat)progress stretchAmount:(CGFloat)stretchAmount
{
    progress = MIN(1.0, MAX(0.0, progress));
    self.headerCollapseProgress = progress;

    CGFloat cornerRadius = 34.0 - (6.0 * progress) + (stretchAmount * 0.12);
    self.headerChromeContainerView.layer.cornerRadius = cornerRadius;
    self.headerChromeView.layer.cornerRadius = cornerRadius;
    self.headerChromeView.contentView.layer.cornerRadius = cornerRadius;
    self.headerTintOverlayView.layer.cornerRadius = cornerRadius;
    self.headerChromeContainerView.layer.shadowOpacity = 0.08 - (0.03 * progress);
    if (self.headerChromeContainerView && !CGRectIsEmpty(self.headerChromeContainerView.bounds)) {
        self.headerChromeContainerView.layer.shadowPath =
            [UIBezierPath bezierPathWithRoundedRect:self.headerChromeContainerView.bounds
                                      cornerRadius:cornerRadius].CGPath;
    }

    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.headerBadgeLabel.alpha = 1.0;
        self.headerIconContainerView.alpha = progress >= 0.40 ? 0.0 : 1.0;
        self.headerTitleLabel.alpha = progress >= 0.40 ? 0.0 : 1.0;
        self.headerSubtitleLabel.alpha = progress >= 0.35 ? 0.0 : 1.0;
        self.headerCompactSummaryLabel.alpha = progress >= 0.40 ? 1.0 : 0.0;
        self.headerMetricsStack.alpha = progress >= 0.35 ? 0.0 : 1.0;
        self.headerTitleLabel.transform = CGAffineTransformIdentity;
        self.headerSubtitleLabel.transform = CGAffineTransformIdentity;
        self.headerCompactSummaryLabel.transform = CGAffineTransformIdentity;
        self.headerIconContainerView.transform = CGAffineTransformIdentity;
        self.headerEditButton.transform = CGAffineTransformIdentity;
        self.headerBadgeLabel.transform = CGAffineTransformIdentity;
        self.headerPrimaryOrbView.transform = CGAffineTransformIdentity;
        self.headerSecondaryOrbView.transform = CGAffineTransformIdentity;
        self.headerTintOverlayView.alpha = 1.0;
        self.headerAccentBarView.alpha = 1.0;
        return;
    }

    CGFloat iconScale = (1.0 - (0.28 * progress)) + (stretchAmount / 220.0);
    CGFloat iconAlpha = MAX(0.0, 1.0 - (2.8 * progress));
    CGFloat titleScale = (1.0 - (0.10 * progress)) + (stretchAmount / 300.0);
    CGFloat titleAlpha = MAX(0.0, 1.0 - (2.8 * progress));
    CGFloat subtitleAlpha = MAX(0.0, 1.0 - (3.2 * progress));
    CGFloat compactAlpha = MIN(1.0, MAX(0.0, (progress - 0.30) / 0.28));
    CGFloat metricsAlpha = MAX(0.0, 1.0 - (3.4 * progress));

    self.headerIconContainerView.alpha = iconAlpha;
    self.headerIconContainerView.transform =
        CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, -10.0 * progress),
                                CGAffineTransformMakeScale(iconScale, iconScale));

    self.headerTitleLabel.alpha = titleAlpha;
    self.headerTitleLabel.transform =
        CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, -12.0 * progress),
                                CGAffineTransformMakeScale(titleScale, titleScale));

    self.headerSubtitleLabel.alpha = subtitleAlpha;
    self.headerSubtitleLabel.transform = CGAffineTransformMakeTranslation(0.0, -10.0 * progress);

    self.headerCompactSummaryLabel.alpha = compactAlpha;
    self.headerCompactSummaryLabel.transform = CGAffineTransformMakeTranslation(0.0, 6.0 * (1.0 - compactAlpha));

    self.headerMetricsStack.alpha = metricsAlpha;
    self.headerMetricsStack.transform =
        CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, -14.0 * progress),
                                CGAffineTransformMakeScale(1.0 - (0.10 * progress),
                                                           1.0 - (0.10 * progress)));

    self.headerEditButton.transform = CGAffineTransformMakeScale(1.0 - (0.05 * progress),
                                                                 1.0 - (0.05 * progress));
    self.headerBadgeLabel.transform = CGAffineTransformMakeTranslation(0.0, -4.0 * progress);
    self.headerBadgeLabel.alpha = 1.0 - (0.18 * progress);

    self.headerPrimaryOrbView.transform =
        CGAffineTransformConcat(CGAffineTransformMakeTranslation(20.0 * progress, -14.0 * progress),
                                CGAffineTransformMakeScale(1.0 + (stretchAmount / 180.0),
                                                           1.0 + (stretchAmount / 180.0)));
    self.headerSecondaryOrbView.transform =
        CGAffineTransformConcat(CGAffineTransformMakeTranslation(-18.0 * progress, 12.0 * progress),
                                CGAffineTransformMakeScale(1.0 + (stretchAmount / 220.0),
                                                           1.0 + (stretchAmount / 220.0)));

    self.headerTintOverlayView.alpha = 1.0 - (0.06 * progress);
    self.headerAccentBarView.alpha = 1.0 - (0.50 * progress);
}

- (void)pp_refreshHeaderChromeWithSummary:(PPCartSummary *)summary
{
    NSInteger itemsCount = summary.totalQuantity;
    UIColor *accentColor = AppPrimaryClr ?: UIColor.labelColor;

    self.headerTitleLabel.text = kLang(@"cartTitle");
    self.headerSubtitleLabel.text = itemsCount > 0 ? kLang(@"Securecheckout") : kLang(@"empty_cart_subtitle");
    self.headerCompactSummaryLabel.attributedText = [self pp_compactHeaderSummaryTextForSummary:summary];
    self.headerIconContainerView.backgroundColor =
        [UIColor colorWithWhite:1.0 alpha:itemsCount > 0 ? 0.13 : 0.10];
    self.headerBadgeLabel.text = @"PURE PETS";

    [self pp_applyMetricLabel:self.itemsMetricLabel
                        title:kLang(@"Selected Items")
                        value:[NSString stringWithFormat:@"%ld", (long)itemsCount]
                   valueColor:AppPrimaryTextClr ?: UIColor.labelColor];

    [self pp_applyMetricLabel:self.subtotalMetricLabel
                        title:kLang(@"Subtotal")
                        value:[PPChatsFunc formattedCurrency:summary.subtotal]
                   valueColor:AppPrimaryTextClr ?: UIColor.labelColor];

    [self pp_applyMetricLabel:self.shippingMetricLabel
                        title:kLang(@"Shipping Fee")
                        value:[self pp_shippingMetricValueForSummary:summary]
                   valueColor:summary.shippingFee <= 0.009 ? accentColor : (AppPrimaryTextClr ?: UIColor.labelColor)];

    [self pp_updateHeaderChromeForScrollOffset:self.cartTableView.contentOffset.y];
}

- (void)pp_runEntranceAnimationIfNeeded
{
    if (self.didRunEntranceAnimation) return;
    self.didRunEntranceAnimation = YES;

    BOOL shouldShowSummary = ([CartManager sharedManager].cartItems.count > 0);
    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.cartTableView.alpha = 1.0;
        self.cartTableView.transform = CGAffineTransformIdentity;
        self.summaryView.alpha = shouldShowSummary ? 1.0 : 0.0;
        return;
    }

    self.cartTableView.alpha = 0.0;
    self.cartTableView.transform = CGAffineTransformMakeTranslation(0.0, 32.0);

    [UIView animateWithDuration:0.62
                          delay:0.0
         usingSpringWithDamping:0.90
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.cartTableView.alpha = 1.0;
        self.cartTableView.transform = CGAffineTransformIdentity;
    } completion:nil];
    self.summaryView.alpha = shouldShowSummary ? 1.0 : 0.0;
}


- (void)emptyViewConfiger {

    _config = [PPEmptyStateConfig new];
    _config.animationName = @"Shopping Cart Empty.json";
    _config.title =  kLang(@"empty_cart_title");
    _config.subTitle = kLang(@"empty_cart_subtitle");
    _config.buttonTitle = kLang(@"continue_shopping");
    _config.target = self;
    _config.action = @selector(continueShopping);
    _config.isNetworkFile = YES;
    
    if ([CartManager sharedManager].cartItems.count == 0) {
        // self.checkoutButton.alpha = 0;
    } else {
        // self.checkoutButton.alpha = 1;
    }
}

#pragma mark - Empty State (Reusable Block)

- (void)pp_applyEmptyStateIfNeeded
{
    if (!self.cartTableView) return;

    NSInteger itemsCount = [CartManager sharedManager].cartItems.count;
    BOOL hasExpandedSavedItems = self.savedForLaterExpanded && [self pp_savedForLaterItems].count > 0;
    if (itemsCount > 0 || hasExpandedSavedItems) {
        self.cartTableView.backgroundView = nil;
        return;
    }

    UIView *container = [[UIView alloc] initWithFrame:self.cartTableView.bounds];
    container.backgroundColor = UIColor.clearColor;
    container.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UIView *orbView = [[UIView alloc] init];
    orbView.translatesAutoresizingMaskIntoConstraints = NO;
    orbView.backgroundColor = [AppPrimaryClr colorWithAlphaComponent:0.10];
    orbView.layer.cornerRadius = 42.0;

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage pp_symbolNamed:@"bag"
                                                                         pointSize:34
                                                                            weight:UIImageSymbolWeightMedium
                                                                             scale:UIImageSymbolScaleLarge
                                                                           palette:@[AppPrimaryClr ?: UIColor.labelColor,
                                                                                     AppPrimaryClr ?: UIColor.labelColor]
                                                                      makeTemplate:YES]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = AppPrimaryClr ?: UIColor.labelColor;
    icon.contentMode = UIViewContentModeScaleAspectFit;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 14;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = kLang(@"empty_cart_title");
    titleLabel.font = [GM boldFontWithSize:24];
    titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    titleLabel.textAlignment = NSTextAlignmentCenter;

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.text = kLang(@"empty_cart_subtitle");
    subtitleLabel.font = [GM MidFontWithSize:15];
    subtitleLabel.textColor = [UIColor.labelColor colorWithAlphaComponent:0.62];
    subtitleLabel.textAlignment = NSTextAlignmentCenter;
    subtitleLabel.numberOfLines = 0;

    UIButton *actionButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self pp_styleHeaderSupportButton:actionButton];
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = actionButton.configuration;
        config.image = [UIImage pp_symbolNamed:Language.isRTL ? @"arrow.left" : @"arrow.right"
                                     pointSize:14
                                        weight:UIImageSymbolWeightSemibold
                                         scale:UIImageSymbolScaleMedium
                                       palette:@[AppForgroundColr ?: UIColor.whiteColor,
                                                 AppForgroundColr ?: UIColor.whiteColor]
                                  makeTemplate:YES];
        config.baseForegroundColor = AppForgroundColr ?: UIColor.whiteColor;
        config.background.backgroundColor = AppPrimaryClr ?: UIColor.labelColor;
        config.background.strokeWidth = 0.0;
        config.imagePlacement = NSDirectionalRectEdgeTrailing;
        config.attributedTitle = [[NSAttributedString alloc] initWithString:kLang(@"continue_shopping")
                                                                  attributes:@{
            NSFontAttributeName: [GM boldFontWithSize:15],
            NSForegroundColorAttributeName: AppForgroundColr ?: UIColor.whiteColor
        }];
        actionButton.configuration = config;
    } else {
        [actionButton setTitle:kLang(@"continue_shopping") forState:UIControlStateNormal];
        [actionButton setTitleColor:AppForgroundColr ?: UIColor.whiteColor forState:UIControlStateNormal];
        actionButton.backgroundColor = AppPrimaryClr ?: UIColor.labelColor;
        actionButton.layer.borderWidth = 0.0;
    }
    [actionButton addTarget:self
                     action:@selector(continueShopping)
           forControlEvents:UIControlEventTouchUpInside];
    actionButton.accessibilityLabel = kLang(@"continue_shopping");
    actionButton.accessibilityHint = nil;

    [orbView addSubview:icon];
    [stack addArrangedSubview:titleLabel];
    [stack addArrangedSubview:subtitleLabel];
    [stack addArrangedSubview:actionButton];

    [container addSubview:stack];
    [container addSubview:orbView];

    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:container.centerYAnchor constant:120.0],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:24],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-24],

        [orbView.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [orbView.bottomAnchor constraintEqualToAnchor:stack.topAnchor constant:-18.0],
        [orbView.widthAnchor constraintEqualToConstant:84.0],
        [orbView.heightAnchor constraintEqualToConstant:84.0],

        [icon.centerXAnchor constraintEqualToAnchor:orbView.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:orbView.centerYAnchor]
    ]];

    self.cartTableView.backgroundView = container;
}

 
- (void)showOders {
    OrderHistoryViewController *vc = [[OrderHistoryViewController alloc] init];
    vc.pp_transitionStyle = PPTransitionStyleNone;
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)updateTotalLabel {
    [self pp_updateTotalLabelUpdatingBottomSurface:YES];
}

- (void)pp_updateTotalLabelUpdatingBottomSurface:(BOOL)updateBottomSurface {
    PPCartSummary *summary = [PPCartCalculator currentSummary];

    self.summaryView.showDetails = YES;
    [self.summaryView updateTotalsWithItems:summary.subtotal shipping:summary.shippingFee showTitle:NO];
    [self.summaryView updatePreviewItems:CartManager.sharedManager.cartItems];

    // Button: "Continue to Checkout" (localized) with navigation arrow
    [self.summaryView setCheckoutBTNTitle:kLang(@"Checkout")
                                    image:[UIImage pp_symbolNamed:Language.isRTL ? @"arrow.left" : @"arrow.right"
                                                        pointSize:18
                                                           weight:UIImageSymbolWeightSemibold
                                                            scale:UIImageSymbolScaleLarge
                                                          palette:@[AppForgroundColr, AppForgroundColr]
                                                     makeTemplate:NO]];

    if (summary.uniqueItems > 0) {
        [self.summaryView clearCheckoutSurfaceState];
    } else {
        [self.summaryView setCheckoutSurfaceState:@"empty"
                                            title:kLang(@"checkout_summary_empty_title")
                                         subtitle:kLang(@"checkout_summary_empty_subtitle")];
    }

    self.summaryView.alpha = (summary.uniqueItems > 0) ? 1.0 : 0.0;
    self.tableBottomConstraint.constant = 0.0;
    if (summary.uniqueItems > 0) {
        [self.summaryView pp_startTrustBannerShimmer];
    } else {
        [self.summaryView pp_stopTrustBannerShimmer];
    }

    if (summary.uniqueItems == 0 && (self.cartTableView.isEditing || self.cartEditingModeActive)) {
        [self pp_setCartEditing:NO animated:YES];
    } else {
        [self pp_refreshCartEditControls];
    }

    [self pp_applyEmptyStateIfNeeded];
    if (updateBottomSurface) {
        PPBottomSurfaceCoordinator *surfaceCoordinator = [PPBottomSurfaceCoordinator sharedCoordinator];
        if (surfaceCoordinator.activeController != self ||
            surfaceCoordinator.activeSurfaceKind != [self pp_preferredBottomSurfaceKind]) {
            [self pp_applyBottomSurfaceAnimated:YES];
        }
    }
}

- (void)pp_updateSummaryPresentationHeightIfNeeded
{
    if (!self.summaryView) return;
    [self.summaryView invalidateIntrinsicContentSize];
    [self.summaryView setNeedsLayout];
    [self.view setNeedsLayout];
}

// Guard: avoid structural table reloads during local quantity taps or row mutations.
- (void)updateViewFromSync
{
    if ([self.pendingSavedForLaterOperation isEqualToString:@"move"]) {
        if (self.pendingQuantitySyncReloadSkips > 0) {
            self.pendingQuantitySyncReloadSkips -= 1;
        }
        // The move completion performs one authoritative, targeted update.
        // Reconfiguring rows here would reload product artwork mid-transition.
        return;
    }

    if (self.pendingQuantitySyncReloadSkips > 0) {
        NSInteger currentRows = CartManager.sharedManager.cartItems.count;
        NSInteger displayedRows = 0;
        if ([self.cartTableView numberOfSections] > 0) {
            NSInteger totalDisplayedRows = [self.cartTableView numberOfRowsInSection:0];
            NSInteger savedChromeRows = [self pp_savedForLaterInlineRowCount];
            displayedRows = MAX(0, totalDisplayedRows - savedChromeRows);
        }
        if (displayedRows == currentRows) {
            self.pendingQuantitySyncReloadSkips -= 1;
            if ([self pp_refreshVisibleActiveCartRows]) {
                [self updateTotalLabel];
                return;
            }
        }
        self.pendingQuantitySyncReloadSkips = 0;
    }

    if (self.isPerformingTableMutation) {
        NSLog(@"[CART] 🔁 Skipping reload during table mutation");
        return;
    }

    if (![self pp_refreshVisibleActiveCartRows]) {
        [self.cartTableView reloadData];
    }
    [self updateTotalLabel];
    [self pp_updateSavedForLaterFooter];
}

// Preserve focus and scroll position while quantities/status change. Only skip
// a structural reload when each visible row still represents the same exact line.
- (BOOL)pp_refreshVisibleActiveCartRows
{
    NSArray<CartItem *> *items = CartManager.sharedManager.cartItems;
    if (self.cartTableView.numberOfSections == 0 ||
        [self.cartTableView numberOfRowsInSection:0] != (NSInteger)items.count + [self pp_savedForLaterInlineRowCount]) return NO;
    for (NSIndexPath *path in self.cartTableView.indexPathsForVisibleRows) {
        if (path.section != 0 || path.row >= (NSInteger)items.count) continue;
        PPCartTableCell *cell = (PPCartTableCell *)[self.cartTableView cellForRowAtIndexPath:path];
        if (![cell isKindOfClass:PPCartTableCell.class] || ![cell representsCartItem:items[path.row]]) return NO;
    }
    for (NSIndexPath *path in self.cartTableView.indexPathsForVisibleRows) {
        if (path.section != 0 || path.row >= (NSInteger)items.count) continue;
        [self pp_configureActiveCartCell:(PPCartTableCell *)[self.cartTableView cellForRowAtIndexPath:path]
                                  item:items[path.row]];
    }
    if (!self.isPerformingTableMutation) [self pp_remeasureCartRows];
    return YES;
}

- (void)pp_notifyCartBadgeAndCollections
{
    if ([self.delegate respondsToSelector:@selector(loadItemsCountInBadge)]) {
        [self.delegate loadItemsCountInBadge];
    }
    if ([self.delegate respondsToSelector:@selector(updateCartAndReloadCollection)]) {
        [self.delegate updateCartAndReloadCollection];
    }
}

- (CartItem *)pp_cloneCartItem:(CartItem *)item
{
    if (!item) return nil;
    CartItem *copy = [[CartItem alloc] init];
    copy.itemID = item.itemID ?: @"";
    copy.name = item.name ?: @"";
    copy.quantity = item.quantity;
    copy.price = item.price;
    copy.originalPrice = item.originalPrice;
    copy.size = item.size ?: @"";
    copy.sellableUnitId = item.sellableUnitId ?: @"";
    copy.variantId = item.variantId ?: @"";
    copy.variantCombinationKey = item.variantCombinationKey ?: @"";
    copy.productFamilyId = item.productFamilyId ?: @"";
    copy.sku = item.sku ?: @"";
    copy.barcode = item.barcode ?: @"";
    copy.isVariant = item.isVariant;
    copy.selectedOptions = item.selectedOptions.copy;
    copy.selectedOptionsSnapshot = item.selectedOptionsSnapshot.copy;
    copy.optionsSummary = item.optionsSummary ?: @"";
    copy.imageURL = item.imageURL ?: @"";
    copy.type = item.type ?: @"";
    copy.providerID = item.providerID ?: @"";
    copy.stockQuantity = item.stockQuantity;
    return copy;
}

- (void)pp_setupUndoBarIfNeeded
{
    if (self.undoContainerView) return;

    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.backgroundColor = [AppPrimaryClr colorWithAlphaComponent:0.94];
    container.layer.cornerRadius = 20.0;
    container.layer.borderWidth = 0.0;
    [container pp_setBorderColor:[UIColor.labelColor colorWithAlphaComponent:0.06]];
    [container pp_setShadowColor:UIColor.blackColor];
    container.layer.shadowOpacity = 0.10;
    container.layer.shadowOffset = CGSizeMake(0, 10);
    container.layer.shadowRadius = 18;
    container.layer.masksToBounds = NO;
    container.alpha = 0.0;
    container.hidden = YES;

    UILabel *label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.font = [GM MidFontWithSize:15];
    label.textColor = UIColor.whiteColor;
    label.numberOfLines = 2;
    label.text = kLang(@"cart_undo_message");
    label.textAlignment = Language.alignmentForCurrentLanguage;

    UIButton *undoButton = [UIButton buttonWithType:UIButtonTypeSystem];
    undoButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self pp_styleHeaderSupportButton:undoButton];
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = undoButton.configuration;
        config.baseForegroundColor = UIColor.whiteColor;
        config.background.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.22];
        config.background.strokeWidth = 0.0;
        config.image = nil;
        config.attributedTitle = [[NSAttributedString alloc] initWithString:kLang(@"cart_undo_action")
                                                                  attributes:@{
            NSFontAttributeName: [GM boldFontWithSize:14],
            NSForegroundColorAttributeName: UIColor.whiteColor
        }];
        undoButton.configuration = config;
    } else {
        undoButton.titleLabel.font = [GM boldFontWithSize:14];
        [undoButton setTitle:kLang(@"cart_undo_action") forState:UIControlStateNormal];
        [undoButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        undoButton.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.22];
        undoButton.layer.borderWidth = 0.0;
    }
    [undoButton addTarget:self action:@selector(pp_undoLastRemovalTapped) forControlEvents:UIControlEventTouchUpInside];
    undoButton.accessibilityLabel = NSLocalizedString(@"a11y_btn_undo_remove", @"Undo remove");
    undoButton.accessibilityHint  = NSLocalizedString(@"a11y_btn_undo_remove_hint", @"Double-tap to restore the removed item");

    [container addSubview:label];
    [container addSubview:undoButton];
    [self.view addSubview:container];

    [NSLayoutConstraint activateConstraints:@[
        [container.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [container.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [container.bottomAnchor constraintEqualToAnchor:self.summaryView.topAnchor constant:-14],
        [container.heightAnchor constraintGreaterThanOrEqualToConstant:58],

        [label.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16],
        [label.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [label.trailingAnchor constraintLessThanOrEqualToAnchor:undoButton.leadingAnchor constant:-12],

        [undoButton.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-14],
        [undoButton.centerYAnchor constraintEqualToAnchor:container.centerYAnchor]
    ]];

    self.undoContainerView = container;
    self.undoLabel = label;
    self.undoButton = undoButton;
    self.lastRemovedCartIndex = NSNotFound;
    [self pp_setUndoButtonTitle:kLang(@"cart_undo_action")];
}

- (void)pp_presentUndoForItem:(CartItem *)item originalIndex:(NSInteger)index
{
    self.lastRemovedCartItem = [self pp_cloneCartItem:item];
    self.lastRemovedCartIndex = index;
    self.undoLabel.text = kLang(@"cart_undo_message");
    [self pp_setUndoButtonTitle:kLang(@"cart_undo_action")];

    self.undoPresentationToken += 1;
    NSUInteger token = self.undoPresentationToken;

    self.undoContainerView.hidden = NO;
    [UIView animateWithDuration:0.22 animations:^{
        self.undoContainerView.alpha = 1.0;
    }];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (token != self.undoPresentationToken) return;
        [self pp_hideUndoBarAnimated:YES clearPayload:YES];
    });
}

- (void)pp_hideUndoBarAnimated:(BOOL)animated clearPayload:(BOOL)clearPayload
{
    self.undoPresentationToken += 1;
    NSUInteger token = self.undoPresentationToken;
    if (clearPayload) {
        self.lastRemovedCartItem = nil;
        self.lastRemovedCartIndex = NSNotFound;
    }

    if (!animated) {
        self.undoContainerView.alpha = 0.0;
        self.undoContainerView.hidden = YES;
        return;
    }

    __weak typeof(self) weakSelf = self;
    [UIView animateWithDuration:0.2 animations:^{
        weakSelf.undoContainerView.alpha = 0.0;
    } completion:^(__unused BOOL finished) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.undoPresentationToken != token) return;
        strongSelf.undoContainerView.hidden = YES;
    }];
}

- (void)pp_undoLastRemovalTapped
{
    if (!self.lastRemovedCartItem) return;
    if (![CartManager.sharedManager undoLastRemoval]) {
        [PPHUD showInfo:kLang(@"cart_quantity_syncing")];
        return;
    }
    [self pp_hideUndoBarAnimated:YES clearPayload:YES];

    [self pp_notifyCartBadgeAndCollections];
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventCartUndo];
}

- (void)pp_removeItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (!indexPath || indexPath.section != 0 || indexPath.row < 0) return;
    NSArray<CartItem *> *itemsBefore = CartManager.sharedManager.cartItems;
    if (indexPath.row >= (NSInteger)itemsBefore.count) return;
    if (self.isPerformingTableMutation || [self pp_isSavedForLaterMoveInProgress]) return;

    CartItem *item = itemsBefore[indexPath.row];
    if (CartManager.sharedManager.isLocked || [CartManager.sharedManager isSyncPendingForItem:item]) {
        [PPHUD showInfo:kLang(@"cart_quantity_syncing")];
        return;
    }
    self.isPerformingTableMutation = YES;
    CartItem *removedSnapshot = [self pp_cloneCartItem:item];
    NSInteger removedIndex = indexPath.row;
    NSInteger oldCartCount = itemsBefore.count;

    // Offer undo only after deletion settles, so a late delete cannot erase it.
    [self pp_hideUndoBarAnimated:NO clearPayload:YES];
    NSUInteger removalToken = self.undoPresentationToken;
    __block BOOL removalSettled = NO;
    __block BOOL removalSucceeded = NO;
    __block BOOL animationFinished = NO;
    __weak typeof(self) weakSelf = self;
    void (^presentUndoIfReady)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !removalSettled || !removalSucceeded || !animationFinished ||
            self.undoPresentationToken != removalToken) return;
        [self pp_presentUndoForItem:removedSnapshot originalIndex:removedIndex];
    };
    [[CartManager sharedManager] removeItem:item completion:^(BOOL success) {
        removalSettled = YES;
        removalSucceeded = success;
        presentUndoIfReady();
    }];
    [[CartManager sharedManager] saveCart];
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventCartItemRemoved];

    NSInteger newCartCount = CartManager.sharedManager.cartItems.count;
    NSInteger expectedOldRows = newCartCount + [self pp_savedForLaterInlineRowCount] + 1;
    BOOL canAnimateRowDelete = (oldCartCount - newCartCount == 1) &&
        [self.cartTableView numberOfSections] > 0 &&
        [self.cartTableView numberOfRowsInSection:0] == expectedOldRows &&
        indexPath.row < expectedOldRows;

    void (^finishRemoval)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.isPerformingTableMutation = NO;
        [self updateTotalLabel];
        [self pp_notifyCartBadgeAndCollections];
        animationFinished = YES;
        presentUndoIfReady();
    };

    if (canAnimateRowDelete) {
        [self.cartTableView performBatchUpdates:^{
            [self.cartTableView deleteRowsAtIndexPaths:@[indexPath]
                                      withRowAnimation:UITableViewRowAnimationFade];
        } completion:^(__unused BOOL finished) {
            finishRemoval();
        }];
    } else {
        [self.cartTableView reloadData];
        finishRemoval();
    }
}

- (void)checkoutTapped {
    if (self.navigationController.transitionCoordinator != nil) {
        return;
    }
    // Handler time includes validation, summary feedback, init and push scheduling;
    // the payment controller separately traces presentation through viewDidAppear.
    os_log_t log = PPCartCheckoutInteractionLog();
    os_signpost_id_t trace = os_signpost_id_generate(log);
    os_signpost_interval_begin(log, trace, "CartCheckoutTap");
    @try {
        if (!UserManager.sharedManager.isUserLoggedIn) {
            [self.summaryView setCheckoutLoading:NO];
            [self.summaryView setCheckoutSurfaceState:@"restricted"
                                                title:kLang(@"checkout_summary_restricted_title")
                                             subtitle:kLang(@"checkout_summary_restricted_subtitle")];
            [UserManager showPromptOnTopController];
            [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
            return;
        }

        if ([CartManager sharedManager].cartItems.count == 0) {
            [self.summaryView setCheckoutLoading:NO];
            [self.summaryView setCheckoutSurfaceState:@"empty"
                                                title:kLang(@"checkout_summary_empty_title")
                                             subtitle:kLang(@"checkout_summary_empty_subtitle")];
            [PPAlertHelper showWarningIn:self
                                   title:kLang(@"checkout_cart_empty")
                                subtitle:kLang(@"checkout_cart_empty_message")];
            [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
            return;
        }

        // Branch live inventory check: block checkout if any item is out of stock in active branch
        NSMutableArray<CartItem *> *outOfStock = [NSMutableArray array];
        for (CartItem *item in CartManager.sharedManager.cartItems) {
            if ([CartManager.sharedManager availableQuantityForItem:item] == 0) {
                [outOfStock addObject:item];
            }
        }
        if (outOfStock.count > 0) {
            [self.summaryView setCheckoutLoading:NO];
            NSString *bName = [[PPStoreBranchManager sharedManager] localizedCurrentBranchName] ?: @"";
            [self.summaryView setCheckoutSurfaceState:@"error"
                                                title:kLang(@"cart_branch_unavailable_checkout_blocked_title") ?: @"Unavailable Items in Cart"
                                             subtitle:[NSString stringWithFormat:kLang(@"cart_branch_orion_checkout_detail") ?: @"%ld items are unavailable at %@.", (long)outOfStock.count, bName]];
            [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
            [self pp_presentUnavailableItemsAlertForItems:outOfStock];
            return;
        }

        [self.summaryView clearCheckoutSurfaceState];
        [self.summaryView setCheckoutLoading:YES];
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];

        // Order is created in PPCheckoutCoordinator from payment screen.
        if (![PPSelectPaymentVC pushFromViewController:self]) {
            [self.summaryView setCheckoutLoading:NO];
            [self.summaryView setCheckoutSurfaceState:@"error"
                                                title:kLang(@"checkout_summary_error_title")
                                             subtitle:kLang(@"checkout_summary_error_subtitle")];
            [[PPCommerceFeedbackManager shared]
             playEvent:PPCommerceFeedbackEventPaymentFailure];
            [PPAlertHelper showWarningIn:self
                                   title:kLang(@"checkout_failed_title")
                                subtitle:kLang(@"checkout_generic_error")];
        }
    } @finally {
        os_signpost_interval_end(log, trace, "CartCheckoutTap");
    }
}

#pragma mark - Store Branch & Live Inventory Notifications

- (void)pp_handleCartStoreBranchChangedNotification:(NSNotification *)notification
{
    NSDictionary *userInfo = notification.userInfo;
    NSString *branchName = userInfo[@"branchName"] ?: [[PPStoreBranchManager sharedManager] localizedCurrentBranchName] ?: @"";
    NSArray<CartItem *> *clamped = userInfo[@"clampedItems"] ?: @[];
    NSArray<CartItem *> *outOfStock = userInfo[@"outOfStockItems"] ?: @[];

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !self.isViewLoaded || [self pp_isSavedForLaterMoveInProgress]) return;
        BOOL bannerAlreadyShowsReload = (outOfStock.count > 0 || clamped.count > 0);
        [self pp_showBranchNoticeWithBranchName:branchName outOfStockItems:outOfStock clampedItems:clamped];
        if (!bannerAlreadyShowsReload && !self.isPerformingTableMutation) {
            [self.cartTableView reloadData];
        }
        [self updateTotalLabel];
    });
}

- (void)pp_showBranchNoticeWithBranchName:(NSString *)branchName
                          outOfStockItems:(NSArray<CartItem *> *)outOfStock
                             clampedItems:(NSArray<CartItem *> *)clamped
{
    if (outOfStock.count == 0 && clamped.count == 0) {
        if (self.branchBannerView) {
            [self pp_dismissBranchBanner];
        }
        return;
    }

    if (!self.branchBannerView) {
        CGFloat tableWidth = CGRectGetWidth(self.cartTableView.bounds) > 0 ? CGRectGetWidth(self.cartTableView.bounds) : CGRectGetWidth(self.view.bounds);
        if (tableWidth <= 0) tableWidth = 375.0;
        self.branchBannerView = [[PPCartBranchBannerView alloc] initWithFrame:CGRectMake(0, 0, tableWidth, 160)];
        __weak typeof(self) weakSelf = self;
        self.branchBannerView.onRemoveUnavailable = ^{
            [weakSelf pp_confirmBranchUnavailableRemoval];
        };
        self.branchBannerView.onSaveUnavailableToSavedForLater = ^{
            [weakSelf pp_saveUnavailableItemsToSavedForLater];
        };
        self.branchBannerView.onDismiss = ^{
            [weakSelf pp_dismissBranchBanner];
        };
    }
    
    [self.branchBannerView configureWithBranchName:branchName
                                   outOfStockCount:outOfStock.count
                                      clampedCount:clamped.count];
    
    CGFloat tableWidth = CGRectGetWidth(self.cartTableView.bounds) > 0 ? CGRectGetWidth(self.cartTableView.bounds) : CGRectGetWidth(self.view.bounds);
    if (tableWidth <= 0) tableWidth = 375.0;
    [self pp_sizeBranchBannerForWidth:tableWidth];
    if (!self.isPerformingTableMutation && ![self pp_isSavedForLaterMoveInProgress]) {
        [self.cartTableView reloadData];
    }
}

- (void)pp_sizeBranchBannerForWidth:(CGFloat)tableWidth
{
    if (!self.branchBannerView || tableWidth <= 0) return;
    [self.branchBannerView prepareForAvailableWidth:tableWidth];
    CGSize fittingSize = [self.branchBannerView systemLayoutSizeFittingSize:CGSizeMake(tableWidth, UILayoutFittingCompressedSize.height)
                                              withHorizontalFittingPriority:UILayoutPriorityRequired
                                                    verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGRect frame = self.branchBannerView.frame;
    frame.size.width = tableWidth;
    frame.size.height = ceil(fittingSize.height);
    if (!CGRectEqualToRect(self.branchBannerView.frame, frame) || self.cartTableView.tableHeaderView != self.branchBannerView) {
        self.branchBannerView.frame = frame;
        self.cartTableView.tableHeaderView = self.branchBannerView;
    }
}

- (void)pp_confirmBranchUnavailableRemoval
{
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showActionSheetIn:self title:kLang(@"cart_branch_orion_remove_confirm_title")
        subtitle:kLang(@"cart_branch_orion_remove_confirm_detail")
        actions:@[kLang(@"cart_branch_orion_remove")]
        actionStyles:@[@(PPAlertActionStyleDestructive)] cancelTitle:kLang(@"Cancel")
        completion:^(NSInteger choice) {
            if (choice == 0) [weakSelf pp_removeUnavailableItemsFromCart];
        }];
}

- (BOOL)pp_canResolveBranchItems:(NSArray<CartItem *> *)items
{
    BOOL blocked = self.isPerformingTableMutation || CartManager.sharedManager.isLocked;
    for (CartItem *item in items) {
        if ([CartManager.sharedManager isSyncPendingForItem:item]) { blocked = YES; break; }
    }
    if (blocked) [PPAlertHelper showInfoIn:self title:kLang(@"cart_quantity_syncing") subtitle:nil];
    return !blocked;
}

- (void)pp_removeUnavailableItemsFromCart
{
    NSMutableArray<CartItem *> *itemsToRemove = [NSMutableArray array];
    for (CartItem *item in CartManager.sharedManager.cartItems) {
        if ([CartManager.sharedManager availableQuantityForItem:item] == 0) {
            [itemsToRemove addObject:item];
        }
    }
    if (itemsToRemove.count == 0 || ![self pp_canResolveBranchItems:itemsToRemove]) return;

    for (CartItem *item in itemsToRemove) {
        [[CartManager sharedManager] removeItem:item];
    }
    [[CartManager sharedManager] saveCart];
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventCartItemRemoved];
    
    NSMutableArray<CartItem *> *remaining = [NSMutableArray array];
    for (CartItem *item in CartManager.sharedManager.cartItems) {
        if ([CartManager.sharedManager availableQuantityForItem:item] == 0) [remaining addObject:item];
    }
    if (remaining.count == 0) {
        [self pp_dismissBranchBanner];
    } else {
        [self pp_showBranchNoticeWithBranchName:[[PPStoreBranchManager sharedManager] localizedCurrentBranchName] ?: @""
            outOfStockItems:remaining clampedItems:@[]];
    }
    [self.cartTableView reloadData];
    [self updateTotalLabel];
    [self pp_notifyCartBadgeAndCollections];
    [self pp_applyEmptyStateIfNeeded];
    if (remaining.count == 0) {
        [PPHUD showSuccess:kLang(@"ItemDeleted") ?: @"Removed"];
    } else {
        [PPAlertHelper showWarningIn:self title:kLang(@"cart_branch_unavailable_checkout_blocked_title")
            subtitle:kLang(@"cart_branch_orion_remaining")];
    }
}

- (void)pp_saveUnavailableItemsToSavedForLater
{
    NSMutableArray<CartItem *> *itemsToMove = [NSMutableArray array];
    for (CartItem *item in CartManager.sharedManager.cartItems) {
        if ([CartManager.sharedManager availableQuantityForItem:item] == 0) {
            [itemsToMove addObject:item];
        }
    }
    if (itemsToMove.count == 0 || ![self pp_canResolveBranchItems:itemsToMove]) return;
    if (!UserManager.sharedManager.isUserLoggedIn) {
        [PPAlertHelper showWarningIn:self title:kLang(@"cart_branch_orion_signin") subtitle:nil];
        return;
    }

    for (CartItem *item in itemsToMove) {
        [[PPSaveForLaterManager sharedManager] saveItemForLater:item];
        if ([[PPSaveForLaterManager sharedManager] isItemSaved:item.itemID]) {
            [[CartManager sharedManager] removeItem:item];
        }
    }
    [[CartManager sharedManager] saveCart];
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventCartItemRemoved];

    NSMutableArray<CartItem *> *remaining = [NSMutableArray array];
    for (CartItem *item in CartManager.sharedManager.cartItems) {
        if ([CartManager.sharedManager availableQuantityForItem:item] == 0) [remaining addObject:item];
    }
    if (remaining.count == 0) {
        [self pp_dismissBranchBanner];
    } else {
        [self pp_showBranchNoticeWithBranchName:[[PPStoreBranchManager sharedManager] localizedCurrentBranchName] ?: @""
            outOfStockItems:remaining clampedItems:@[]];
    }
    [self.cartTableView reloadData];
    [self updateTotalLabel];
    [self pp_notifyCartBadgeAndCollections];
    [self pp_updateSavedForLaterFooter];
    [self pp_applyEmptyStateIfNeeded];
    if (remaining.count == 0) {
        [PPHUD showSuccess:kLang(@"saved_for_later_added_toast") ?: @"Saved for later"];
    } else {
        [PPAlertHelper showWarningIn:self title:kLang(@"cart_branch_unavailable_checkout_blocked_title")
            subtitle:kLang(@"cart_branch_orion_remaining")];
    }
}

- (void)pp_dismissBranchBanner
{
    if (!self.branchBannerView) return;
    self.cartTableView.tableHeaderView = nil;
    self.branchBannerView = nil;
    if (!self.isPerformingTableMutation && ![self pp_isSavedForLaterMoveInProgress]) [self.cartTableView reloadData];
}

- (void)pp_presentUnavailableItemsAlertForItems:(NSArray<CartItem *> *)items
{
    NSString *branchName = [[PPStoreBranchManager sharedManager] localizedCurrentBranchName] ?: @"";
    NSString *title = kLang(@"cart_branch_unavailable_checkout_blocked_title");
    NSString *message = [NSString stringWithFormat:kLang(@"cart_branch_orion_checkout_detail"), (long)items.count, branchName];
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showActionSheetIn:self title:title subtitle:message
        actions:@[kLang(@"cart_branch_orion_save"), kLang(@"cart_branch_orion_remove")]
        actionStyles:@[@(PPAlertActionStylePrimary), @(PPAlertActionStyleDestructive)]
        cancelTitle:kLang(@"Cancel") completion:^(NSInteger choice) {
            if (choice == 0) [weakSelf pp_saveUnavailableItemsToSavedForLater];
            else if (choice == 1) [weakSelf pp_removeUnavailableItemsFromCart];
        }];
}

#pragma mark - Saved For Later Inline Rows

- (NSArray<CartItem *> *)pp_displayedCartItems
{
    if (self.frozenCartItemsDuringSavedMove != nil) {
        return self.frozenCartItemsDuringSavedMove;
    }
    return [CartManager sharedManager].cartItems ?: @[];
}

- (void)pp_clearFrozenSavedMoveSnapshots
{
    self.frozenCartItemsDuringSavedMove = nil;
    self.frozenSavedItemsDuringSavedMove = nil;
}

- (NSArray<CartItem *> *)pp_savedForLaterItems
{
    if (self.frozenSavedItemsDuringSavedMove != nil) {
        return self.frozenSavedItemsDuringSavedMove;
    }
    NSArray<CartItem *> *saved = [[PPSaveForLaterManager sharedManager] savedItems] ?: @[];
    NSString *branch = [PPStoreBranchManager sharedManager].currentBranchId ?: @"";
    BOOL sameBranch = [self.savedAvailabilityBranch isEqualToString:branch];
    NSMutableArray<CartItem *> *displayItems = [NSMutableArray arrayWithCapacity:saved.count];
    for (CartItem *item in saved) {
        CartItem *display = [self pp_copySavedCartItem:item];
        NSNumber *confirmed = sameBranch ? self.savedAvailability[item.itemID] : nil;
        PPStoreBranchInventoryRecord *record = [[PPStoreBranchInventoryManager sharedManager] inventoryRecordForProductId:item.itemID];
        // Never present a quantity saved days ago as current availability.
        display.stockQuantity = confirmed ? confirmed.integerValue :
            (record ? (record.noStock ? 0 : MAX(0, record.availableQuantity)) : NSNotFound);
        [displayItems addObject:display];
    }
    return displayItems;
}

- (NSInteger)pp_cartItemsCount
{
    return [self pp_displayedCartItems].count;
}

- (BOOL)pp_savedForLaterGridMode
{
    // Saved for Later is a two-column collection, independently of legacy row preferences.
    return YES;
}

- (NSInteger)pp_savedForLaterInlineRowCount
{
    if (![self pp_shouldShowSavedForLaterInlineRows]) {
        return 0;
    }
    return [self pp_savedForLaterGridMode]
        ? 2
        : 1 + [self pp_savedForLaterItems].count;
}

- (NSInteger)pp_savedForLaterDockRowIndex
{
    return [self pp_cartItemsCount];
}

- (BOOL)pp_shouldShowSavedForLaterInlineRows
{
    return self.savedForLaterExpanded &&
    ([self pp_savedForLaterItems].count > 0 || self.savedForLaterRetainsEmptyDockDuringTransition);
}

- (BOOL)pp_isCartItemIndexPath:(NSIndexPath *)indexPath
{
    return indexPath && indexPath.section == 0 && indexPath.row < [self pp_cartItemsCount];
}

- (BOOL)pp_isSavedForLaterDockIndexPath:(NSIndexPath *)indexPath
{
    return indexPath &&
    indexPath.section == 0 &&
    [self pp_shouldShowSavedForLaterInlineRows] &&
    indexPath.row == [self pp_savedForLaterDockRowIndex];
}

- (BOOL)pp_isSavedForLaterGridIndexPath:(NSIndexPath *)indexPath
{
    return [self pp_savedForLaterGridMode] &&
    indexPath &&
    indexPath.section == 0 &&
    [self pp_shouldShowSavedForLaterInlineRows] &&
    indexPath.row == [self pp_savedForLaterDockRowIndex] + 1;
}

- (CartItem *)pp_savedForLaterItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (!indexPath || [self pp_savedForLaterGridMode] || ![self pp_shouldShowSavedForLaterInlineRows]) {
        return nil;
    }
    NSInteger savedIndex = indexPath.row - [self pp_savedForLaterDockRowIndex] - 1;
    NSArray<CartItem *> *savedItems = [self pp_savedForLaterItems];
    if (savedIndex < 0 || savedIndex >= (NSInteger)savedItems.count) {
        return nil;
    }
    return savedItems[savedIndex];
}

- (NSArray<NSIndexPath *> *)pp_savedForLaterExpandedIndexPathsForSavedCount:(NSInteger)savedCount
{
    if (savedCount <= 0) {
        return @[];
    }
    NSInteger dockRow = [self pp_savedForLaterDockRowIndex];
    if ([self pp_savedForLaterGridMode]) {
        return @[
            [NSIndexPath indexPathForRow:dockRow inSection:0],
            [NSIndexPath indexPathForRow:dockRow + 1 inSection:0]
        ];
    }

    NSMutableArray<NSIndexPath *> *indexPaths = [NSMutableArray arrayWithCapacity:(NSUInteger)savedCount + 1];
    [indexPaths addObject:[NSIndexPath indexPathForRow:dockRow inSection:0]];
    for (NSInteger index = 0; index < savedCount; index += 1) {
        [indexPaths addObject:[NSIndexPath indexPathForRow:dockRow + 1 + index inSection:0]];
    }
    return [indexPaths copy];
}

- (void)pp_scrollToSavedForLaterDockAnimated:(BOOL)animated
{
    if (![self pp_shouldShowSavedForLaterInlineRows]) {
        return;
    }

    if ([self.cartTableView numberOfSections] == 0) {
        return;
    }

    NSInteger dockRow = [self pp_savedForLaterDockRowIndex];
    if (dockRow < 0 || dockRow >= [self.cartTableView numberOfRowsInSection:0]) {
        return;
    }

    [self.cartTableView layoutIfNeeded];
    NSIndexPath *targetIndexPath = [NSIndexPath indexPathForRow:dockRow inSection:0];
    [self.cartTableView scrollToRowAtIndexPath:targetIndexPath
                              atScrollPosition:UITableViewScrollPositionTop
                                      animated:animated && !UIAccessibilityIsReduceMotionEnabled()];
}

- (void)pp_scrollToLastSavedForLaterRowAnimated:(BOOL)animated
{
    [self pp_scrollToSavedForLaterDockAnimated:animated];
}

- (UIView *)pp_snapshotForSourceView:(UIView *)sourceView
{
    if (!sourceView || !sourceView.window || !sourceView.superview || CGRectIsEmpty(sourceView.bounds)) {
        return nil;
    }

    CGSize boundsSize = sourceView.bounds.size;
    if (!isfinite(boundsSize.width) || !isfinite(boundsSize.height) ||
        boundsSize.width < 1.0 || boundsSize.height < 1.0) {
        return nil;
    }

    // Avoid forcing re-entrant layout on SwiftUI UIHostingConfiguration collection cells.
    if (![sourceView isKindOfClass:UICollectionViewCell.class]) {
        [sourceView layoutIfNeeded];
    }
    UIView *snapshot = [sourceView snapshotViewAfterScreenUpdates:NO];
    if (!snapshot) {
        // SwiftUI-hosted collection cells can occasionally return nil while
        // their hosting surface is transitioning. Render the resting card as
        // a bitmap so a successful move never silently loses its flight.
        UIGraphicsImageRendererFormat *format = [[UIGraphicsImageRendererFormat alloc] init];
        format.scale = UIScreen.mainScreen.scale;
        format.opaque = NO;
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:boundsSize
                                                                                   format:format];
        UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            BOOL rendered = [sourceView drawViewHierarchyInRect:sourceView.bounds afterScreenUpdates:NO];
            if (!rendered) {
                [sourceView.layer renderInContext:context.CGContext];
            }
        }];
        if (image) {
            UIImageView *imageSnapshot = [[UIImageView alloc] initWithImage:image];
            imageSnapshot.contentMode = UIViewContentModeScaleToFill;
            imageSnapshot.clipsToBounds = YES;
            snapshot = imageSnapshot;
        }
    }

    if (!snapshot || !sourceView.superview) {
        return nil;
    }

    snapshot.frame = [sourceView.superview convertRect:sourceView.frame toView:self.view];
    snapshot.layer.cornerRadius = sourceView.layer.cornerRadius;
    snapshot.layer.masksToBounds = YES;
    snapshot.accessibilityElementsHidden = YES;
    snapshot.userInteractionEnabled = NO;
    if (@available(iOS 13.0, *)) {
        snapshot.layer.cornerCurve = kCACornerCurveContinuous;
    }
    return snapshot;
}

- (void)pp_runSavedDockMorphFromSnapshot:(UIView *)sourceSnapshot
                               toTargetView:(UIView *)targetView
                                  expanding:(BOOL)expanding
                                  completion:(void (^)(void))completion
{
    if (!targetView || !targetView.superview) {
        [sourceSnapshot removeFromSuperview];
        if (completion) completion();
        return;
    }

    [targetView.superview layoutIfNeeded];
    CGRect targetFrame = [targetView.superview convertRect:targetView.frame toView:self.view];
    UIView *targetSnapshot = [targetView snapshotViewAfterScreenUpdates:YES];
    if (!targetSnapshot) {
        [sourceSnapshot removeFromSuperview];
        targetView.alpha = 1.0;
        if (completion) completion();
        return;
    }
    targetSnapshot.frame = targetFrame;
    targetSnapshot.userInteractionEnabled = NO;
    targetView.alpha = 0.0;

    if (!sourceSnapshot || UIAccessibilityIsReduceMotionEnabled()) {
        [sourceSnapshot removeFromSuperview];
        if (targetSnapshot) {
            targetSnapshot.alpha = 0.0;
            [self.view addSubview:targetSnapshot];
            [UIView animateWithDuration:0.18 animations:^{
                targetSnapshot.alpha = 1.0;
            } completion:^(__unused BOOL finished) {
                targetView.alpha = 1.0;
                [targetSnapshot removeFromSuperview];
                if (completion) completion();
            }];
        } else if (completion) {
            targetView.alpha = 1.0;
            completion();
        }
        return;
    }

    self.savedForLaterAnimationToken += 1;
    NSUInteger token = self.savedForLaterAnimationToken;

    CGFloat sourceWidth = MAX(CGRectGetWidth(sourceSnapshot.bounds), 1.0);
    CGFloat targetWidth = MAX(CGRectGetWidth(targetFrame), 1.0);
    CGFloat sourceToTargetScale = targetWidth / sourceWidth;
    CGFloat targetFromSourceScale = sourceWidth / targetWidth;

    UIView *accentBloom = [[UIView alloc] initWithFrame:CGRectInset(targetFrame, -8.0, -6.0)];
    accentBloom.userInteractionEnabled = NO;
    accentBloom.backgroundColor = [PPSavedForLaterDeferredAccentColor() colorWithAlphaComponent:0.12];
    accentBloom.layer.cornerRadius = CGRectGetHeight(accentBloom.bounds) * 0.42;
    accentBloom.alpha = 0.0;
    accentBloom.transform = CGAffineTransformMakeScale(0.94, 0.94);

    targetSnapshot.alpha = 0.0;
    targetSnapshot.transform = CGAffineTransformMakeScale(targetFromSourceScale, targetFromSourceScale);
    [self.view addSubview:accentBloom];
    [self.view addSubview:sourceSnapshot];
    [self.view addSubview:targetSnapshot];

    [UIView animateKeyframesWithDuration:kPPSavedDockMorphDuration
                                   delay:0.0
                                 options:UIViewKeyframeAnimationOptionCalculationModeCubic | UIViewKeyframeAnimationOptionAllowUserInteraction
                              animations:^{
        [UIView addKeyframeWithRelativeStartTime:0.00 relativeDuration:0.76 animations:^{
            sourceSnapshot.center = CGPointMake(CGRectGetMidX(targetFrame), CGRectGetMidY(targetFrame));
            sourceSnapshot.transform = CGAffineTransformMakeScale(sourceToTargetScale, sourceToTargetScale);
            sourceSnapshot.alpha = 0.94;
            accentBloom.alpha = 0.16;
            accentBloom.transform = CGAffineTransformMakeScale(1.02, 1.02);
        }];
        [UIView addKeyframeWithRelativeStartTime:0.42 relativeDuration:0.48 animations:^{
            sourceSnapshot.alpha = 0.0;
            targetSnapshot.alpha = 1.0;
            targetSnapshot.transform = CGAffineTransformIdentity;
        }];
        [UIView addKeyframeWithRelativeStartTime:0.70 relativeDuration:0.30 animations:^{
            accentBloom.alpha = 0.0;
            accentBloom.transform = CGAffineTransformMakeScale(1.06, 1.06);
        }];
    } completion:^(__unused BOOL finished) {
        [sourceSnapshot removeFromSuperview];
        [targetSnapshot removeFromSuperview];
        [accentBloom removeFromSuperview];
        targetView.alpha = 1.0;

        if (token == self.savedForLaterAnimationToken && expanding &&
            [targetView.superview.superview isKindOfClass:PPSavedForLaterDockTableCell.class]) {
            [(PPSavedForLaterDockTableCell *)targetView.superview.superview playExpansionEntryIfNeeded];
        }
        if (UIAccessibilityIsVoiceOverRunning()) {
            id focusTarget = expanding && [targetView.superview.superview isKindOfClass:PPSavedForLaterDockTableCell.class]
                ? targetView.superview.superview
                : targetView;
            UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, focusTarget);
        }
        if (completion) completion();
    }];
}

- (void)pp_revealSavedForLaterRowsFromDock
{
    NSArray<NSIndexPath *> *visiblePaths = [[self.cartTableView indexPathsForVisibleRows]
        sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray<NSIndexPath *> *savedPaths = [NSMutableArray array];
    for (NSIndexPath *indexPath in visiblePaths) {
        if ([self pp_savedForLaterItemAtIndexPath:indexPath] || [self pp_isSavedForLaterGridIndexPath:indexPath]) {
            [savedPaths addObject:indexPath];
        }
    }

    if (savedPaths.count == 0 || UIAccessibilityIsReduceMotionEnabled()) {
        for (NSIndexPath *indexPath in savedPaths) {
            UITableViewCell *cell = [self.cartTableView cellForRowAtIndexPath:indexPath];
            cell.alpha = 1.0;
            cell.transform = CGAffineTransformIdentity;
        }
        self.savedForLaterRevealInProgress = NO;
        return;
    }

    for (NSInteger index = 0; index < (NSInteger)savedPaths.count; index += 1) {
        UITableViewCell *cell = [self.cartTableView cellForRowAtIndexPath:savedPaths[index]];
        if (!cell) continue;

        if ([self pp_isSavedForLaterGridIndexPath:savedPaths[index]]) {
            cell.alpha = 0.0;
            cell.transform = CGAffineTransformMakeTranslation(0.0, -18.0);
            [UIView animateWithDuration:kPPSavedRowRevealDuration
                                  delay:0.04
                                options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                             animations:^{
                cell.alpha = 1.0;
                cell.transform = CGAffineTransformIdentity;
            } completion:nil];
            continue;
        }

        CGFloat offset = MIN(34.0, 18.0 + (index * 4.0));
        cell.alpha = 0.0;
        cell.transform = CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, -offset),
                                                 CGAffineTransformMakeScale(0.974, 0.974));
        NSTimeInterval delay = 0.055 + MIN(0.034 * index, 0.14);
        [UIView animateWithDuration:kPPSavedRowRevealDuration
                              delay:delay
             usingSpringWithDamping:0.90
              initialSpringVelocity:0.20
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            cell.alpha = 1.0;
            cell.transform = CGAffineTransformIdentity;
        } completion:nil];
    }

    NSTimeInterval finalDelay = 0.055 + MIN(0.034 * MAX((NSInteger)savedPaths.count - 1, 0), 0.14);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)((finalDelay + kPPSavedRowRevealDuration) * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        self.savedForLaterRevealInProgress = NO;
    });
}

- (void)pp_setSavedForLaterExpanded:(BOOL)expanded
                            animated:(BOOL)animated
                          sourceView:(UIView *)sourceView
{
    NSArray<CartItem *> *savedItems = [self pp_savedForLaterItems];
    if (expanded && savedItems.count == 0) {
        return;
    }
    if (self.savedForLaterExpanded == expanded ||
        self.isPerformingTableMutation ||
        self.pendingSavedForLaterItemID.length > 0) {
        return;
    }

    NSInteger savedCount = savedItems.count;
    NSArray<NSIndexPath *> *indexPaths = [self pp_savedForLaterExpandedIndexPathsForSavedCount:savedCount];
    if (indexPaths.count == 0) {
        return;
    }

    UISelectionFeedbackGenerator *selection = [[UISelectionFeedbackGenerator alloc] init];
    [selection prepare];
    [selection selectionChanged];

    self.isPerformingTableMutation = YES;
    self.cartTableView.userInteractionEnabled = NO;
    if (expanded) {
        self.savedAvailabilityBranch = nil;
        self.savedAvailabilityGeneration++;
        self.savedForLaterExpanded = YES;
        self.savedForLaterRevealInProgress = animated && !UIAccessibilityIsReduceMotionEnabled();
        self.savedForLaterRetainsEmptyDockDuringTransition = NO;
        UIView *source = sourceView ?: self.cartTableView.tableFooterView;
        UIView *sourceSnapshot = [self pp_snapshotForSourceView:source];
        self.savedForLaterFooterPillButton = nil;
        self.cartTableView.tableFooterView = nil;
        NSInteger displayedRows = [self.cartTableView numberOfSections] > 0
            ? [self.cartTableView numberOfRowsInSection:0]
            : 0;
        NSInteger expectedRows = [self tableView:self.cartTableView numberOfRowsInSection:0];
        BOOL canBatchInsert = self.cartTableView.window != nil &&
            !self.cartTableView.hasUncommittedUpdates &&
            [self.cartTableView numberOfSections] > 0 &&
            (displayedRows + (NSInteger)indexPaths.count == expectedRows);
        [UIView performWithoutAnimation:^{
            if (canBatchInsert) {
                [self.cartTableView performBatchUpdates:^{
                    [self.cartTableView insertRowsAtIndexPaths:indexPaths
                                              withRowAnimation:UITableViewRowAnimationNone];
                } completion:nil];
            } else {
                [self.cartTableView reloadData];
            }
            [self.cartTableView layoutIfNeeded];
        }];

        PPSavedForLaterDockTableCell *dockCell =
        (PPSavedForLaterDockTableCell *)[self.cartTableView cellForRowAtIndexPath:indexPaths.firstObject];
        [self pp_revealSavedForLaterRowsFromDock];
        [self pp_runSavedDockMorphFromSnapshot:animated ? sourceSnapshot : nil
                                  toTargetView:dockCell.dockContainerView
                                     expanding:YES
                                     completion:^{
            self.isPerformingTableMutation = NO;
            self.cartTableView.userInteractionEnabled = YES;
            [self pp_scrollToSavedForLaterDockAnimated:animated];
            [self pp_applyEmptyStateIfNeeded];
            [self pp_refreshSavedAvailability];
        }];
        return;
    }

    NSIndexPath *dockIndexPath = indexPaths.firstObject;
    PPSavedForLaterDockTableCell *dockCell =
    (PPSavedForLaterDockTableCell *)[self.cartTableView cellForRowAtIndexPath:dockIndexPath];
    UIView *sourceSnapshot = [self pp_snapshotForSourceView:dockCell.dockContainerView ?: dockCell];
    self.savedForLaterExpanded = NO;
    self.savedForLaterRevealInProgress = NO;
    self.savedForLaterRetainsEmptyDockDuringTransition = NO;
    self.pendingSavedForLaterItemID = nil;
    self.pendingSavedForLaterOperation = nil;
    self.completedSavedForLaterItemID = nil;
    NSInteger displayedRows = [self.cartTableView numberOfSections] > 0
        ? [self.cartTableView numberOfRowsInSection:0]
        : 0;
    NSInteger expectedRows = [self tableView:self.cartTableView numberOfRowsInSection:0];
    BOOL deletePathsInBounds = YES;
    for (NSIndexPath *path in indexPaths) {
        if (path.row < 0 || path.row >= displayedRows) {
            deletePathsInBounds = NO;
            break;
        }
    }
    BOOL canBatchDelete = self.cartTableView.window != nil &&
        !self.cartTableView.hasUncommittedUpdates &&
        [self.cartTableView numberOfSections] > 0 &&
        deletePathsInBounds &&
        (displayedRows - (NSInteger)indexPaths.count == expectedRows);
    [UIView performWithoutAnimation:^{
        if (canBatchDelete) {
            [self.cartTableView performBatchUpdates:^{
                [self.cartTableView deleteRowsAtIndexPaths:indexPaths
                                          withRowAnimation:UITableViewRowAnimationNone];
            } completion:nil];
        } else {
            [self.cartTableView reloadData];
        }
        [self pp_updateSavedForLaterFooter];
        [self.cartTableView layoutIfNeeded];
    }];

    [self pp_runSavedDockMorphFromSnapshot:animated ? sourceSnapshot : nil
                              toTargetView:self.savedForLaterFooterPillButton
                                 expanding:NO
                                 completion:^{
        self.isPerformingTableMutation = NO;
        self.cartTableView.userInteractionEnabled = YES;
        [self pp_applyEmptyStateIfNeeded];
    }];
}

- (NSIndexPath *)pp_indexPathForSavedForLaterItemID:(NSString *)itemID
{
    if (itemID.length == 0 || ![self pp_shouldShowSavedForLaterInlineRows]) {
        return nil;
    }

    if ([self pp_savedForLaterGridMode]) {
        for (CartItem *item in [self pp_savedForLaterItems]) {
            if ([item.itemID isEqualToString:itemID]) {
                return [NSIndexPath indexPathForRow:[self pp_savedForLaterDockRowIndex] + 1 inSection:0];
            }
        }
        return nil;
    }

    NSArray<CartItem *> *savedItems = [self pp_savedForLaterItems];
    NSInteger dockRow = [self pp_savedForLaterDockRowIndex];
    for (NSInteger index = 0; index < (NSInteger)savedItems.count; index += 1) {
        CartItem *item = savedItems[index];
        if ([item.itemID isEqualToString:itemID]) {
            return [NSIndexPath indexPathForRow:dockRow + 1 + index inSection:0];
        }
    }
    return nil;
}

- (UIView *)pp_savedForLaterSourceViewForItem:(CartItem *)item
{
    if ([self pp_savedForLaterGridMode]) {
        PPSavedForLaterGridTableCell *gridCell = [self pp_savedForLaterGridCell];
        return [gridCell cellForItemID:item.itemID];
    }
    NSIndexPath *indexPath = [self pp_indexPathForSavedForLaterItemID:item.itemID];
    return indexPath ? [self.cartTableView cellForRowAtIndexPath:indexPath] : nil;
}

- (CartItem *)pp_copySavedCartItem:(CartItem *)item
{
    CartItem *copy = [[CartItem alloc] init];
    copy.itemID = item.itemID ?: @"";
    copy.name = item.name ?: @"";
    copy.quantity = MAX(1, item.quantity);
    copy.stockQuantity = item.stockQuantity;
    copy.price = item.price;
    copy.originalPrice = item.originalPrice;
    copy.imageURL = item.imageURL ?: @"";
    copy.providerID = item.providerID ?: @"";
    copy.type = item.type ?: @"";
    return copy;
}

- (CartItem *)pp_cartItemFromSavedItem:(CartItem *)savedItem
                             accessory:(PetAccessory *)accessory
{
    CartItem *resolvedItem = [[CartItem alloc] initWithAccessory:accessory
                                                        quantity:MAX(1, savedItem.quantity)];
    if (savedItem.type.length > 0) {
        resolvedItem.type = savedItem.type;
    }
    return resolvedItem;
}

// The public product document is the same quantity/noStock projection consumed
// by the existing catalogue and cart. Server-only reads never accept offline cache.
- (void)pp_fetchSavedAccessory:(CartItem *)item completion:(void (^)(PetAccessory *, NSInteger, NSInteger))completion
{
    NSString *itemID = item.itemID;
    NSString *branch = [PPStoreBranchManager sharedManager].currentBranchId ?: @"";
    NSString *uid = FIRAuth.auth.currentUser.uid ?: @"";
    if (!uid.length || !itemID.length || [itemID containsString:@"/"] || [itemID isEqualToString:@"."] || [itemID isEqualToString:@".."]) {
        completion(nil, NSNotFound, NSNotFound);
        return;
    }
    [[[FIRFirestore.firestore collectionWithPath:@"petAccessories"] documentWithPath:itemID]
     getDocumentWithSource:FIRFirestoreSourceServer completion:^(FIRDocumentSnapshot *doc, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || !doc.exists || !doc.data || doc.metadata.isFromCache || doc.metadata.hasPendingWrites ||
                ![uid isEqualToString:(FIRAuth.auth.currentUser.uid ?: @"")] ||
                ![branch isEqualToString:([PPStoreBranchManager sharedManager].currentBranchId ?: @"")]) {
                completion(nil, NSNotFound, NSNotFound);
                return;
            }
            NSDictionary *data = doc.data;
            id raw = data[@"quantity"];
            double quantity = [raw isKindOfClass:NSNumber.class] ? [raw doubleValue] : -1.0;
            if (!isfinite(quantity) || quantity < 0 || quantity > 9007199254740991.0 || floor(quantity) != quantity ||
                PPSavedStockFlag(data, @"isDeleted") || PPSavedStockFlag(data, @"isBlocked") ||
                PPSavedStockFlag(data, @"isDisabled") || PPSavedStockFlag(data, @"isArchived") ||
                PPSavedStockFlag(data, @"variantIsArchived")) {
                completion(nil, NSNotFound, NSNotFound);
                return;
            }
            PetAccessory *accessory = [[PetAccessory alloc] initWithDictionary:data documentID:doc.documentID];
            accessory.accessoryID = doc.documentID;
            NSInteger rawStock = (NSInteger)quantity;
            PPStoreBranchInventoryManager *inventory = [PPStoreBranchInventoryManager sharedManager];
            PPStoreBranchInventoryRecord *record = [inventory inventoryRecordForProductId:itemID];
            BOOL projectionReady = inventory.isListening && inventory.isServerConfirmed &&
                [inventory.activeBranchId isEqualToString:branch];
            NSInteger projected = record ? (record.noStock ? 0 : record.availableQuantity) : 0;
            NSInteger available = PPSavedEffectiveStock(rawStock, accessory.serverMarkedNoStock,
                accessory.storeBranchId.length > 0, [accessory.storeBranchId isEqualToString:branch],
                projectionReady, projected);
            [[PetAccessoryManager sharedManager] cacheAccessory:accessory];
            completion(accessory, available, rawStock);
        });
    }];
}

- (void)pp_refreshSavedAvailability
{
    if (!self.savedForLaterExpanded || self.isPerformingTableMutation || self.pendingSavedForLaterItemID.length > 0) return;
    NSString *branch = [PPStoreBranchManager sharedManager].currentBranchId ?: @"";
    if (![self.savedAvailabilityBranch isEqualToString:branch]) {
        self.savedAvailabilityBranch = branch;
        self.savedAvailability = [NSMutableDictionary dictionary];
        self.savedAvailabilityRequests = [NSMutableSet set];
        self.savedAvailabilityGeneration++;
    }
    NSUInteger generation = self.savedAvailabilityGeneration;
    for (CartItem *item in [[PPSaveForLaterManager sharedManager] savedItems]) {
        NSString *itemID = item.itemID;
        if (!itemID.length || self.savedAvailability[itemID] ||
            [self.savedAvailabilityRequests containsObject:itemID] ||
            [[PPStoreBranchInventoryManager sharedManager] inventoryRecordForProductId:itemID]) continue;
        [self.savedAvailabilityRequests addObject:itemID];
        __weak typeof(self) weakSelf = self;
        [self pp_fetchSavedAccessory:item completion:^(PetAccessory *accessory, NSInteger available, NSInteger rawStock) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || generation != self.savedAvailabilityGeneration) return;
            [self.savedAvailabilityRequests removeObject:itemID];
            self.savedAvailability[itemID] = @(available);
            if (self.savedForLaterExpanded && !self.isPerformingTableMutation && !self.pendingSavedForLaterItemID.length) {
                [self pp_configureSavedForLaterGridCell:[self pp_savedForLaterGridCell] completion:^{
                    if (!self.isPerformingTableMutation) [self pp_remeasureCartRows];
                }];
            }
        }];
    }
}

- (void)pp_savedInventoryDidUpdate:(NSNotification *)notification
{
    if (!self.isViewLoaded || !self.savedForLaterExpanded) return;
    // Invalidate only presentation snapshots; the persistent saved list is untouched.
    self.savedAvailabilityBranch = nil;
    self.savedAvailabilityGeneration++;
    if (!self.isPerformingTableMutation && !self.pendingSavedForLaterItemID.length) {
        [self pp_updateSavedForLaterFooter];
        [self pp_refreshSavedAvailability];
    }
}

- (void)pp_resolveCartItemForMoveToCart:(CartItem *)savedItem
                              completion:(void (^)(CartItem * _Nullable resolvedItem, BOOL isOutOfStock))completion
{
    if (!savedItem || savedItem.itemID.length == 0) {
        if (completion) completion(nil, NO);
        return;
    }
    __weak typeof(self) weakSelf = self;
    [self pp_fetchSavedAccessory:savedItem completion:^(PetAccessory *accessory, NSInteger available, NSInteger rawStock) {
        (void)rawStock;
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            if (completion) completion(nil, NO);
            return;
        }
        NSString *branch = [PPStoreBranchManager sharedManager].currentBranchId ?: @"";
        if (![self.savedAvailabilityBranch isEqualToString:branch] || !self.savedAvailability) {
            self.savedAvailabilityBranch = branch;
            self.savedAvailability = [NSMutableDictionary dictionary];
            self.savedAvailabilityRequests = [NSMutableSet set];
            self.savedAvailabilityGeneration++;
        }
        if (savedItem.itemID.length > 0) {
            self.savedAvailability[savedItem.itemID] = @(available);
        }
        if (!accessory || available == NSNotFound || available <= 0) {
            if (completion) completion(nil, available == 0);
            return;
        }
        CartItem *resolved = [self pp_cartItemFromSavedItem:savedItem accessory:accessory];
        resolved.stockQuantity = available;
        if (completion) completion(resolved, NO);
    }];
}

- (void)pp_handleSavedPrimaryAction:(CartItem *)item
{
    if (!item || item.itemID.length == 0 ||
        self.isPerformingTableMutation || self.pendingSavedForLaterItemID.length > 0) return;
    if (item.stockQuantity == 0) {
        [self pp_registerStockNotificationForSavedItem:item];
    } else if (item.stockQuantity == NSNotFound) {
        [self pp_setSavedForLaterPendingItemID:item.itemID operation:@"check"];
        __weak typeof(self) weakSelf = self;
        [self pp_resolveCartItemForMoveToCart:item completion:^(CartItem *resolved, BOOL unavailable) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self pp_clearSavedForLaterPendingStateAndReload];
            [self pp_updateSavedForLaterFooter];
            if (!resolved && !unavailable) [PPHUD showError:kLang(@"checkout_store_stock_refresh_required")];
        }];
    } else {
        [self pp_moveSavedForLaterItemToCart:item];
    }
}

- (void)pp_setSavedForLaterPendingItemID:(NSString *)itemID operation:(NSString *)operation
{
    self.pendingSavedForLaterItemID = itemID.length > 0 ? itemID : nil;
    self.pendingSavedForLaterOperation = self.pendingSavedForLaterItemID ? operation : nil;
    if (self.pendingSavedForLaterItemID) {
        self.completedSavedForLaterItemID = nil;
        // An earlier background read must never overwrite the explicit action's
        // freshly resolved availability after the user taps a card.
        self.savedAvailabilityGeneration++;
        [self.savedAvailabilityRequests removeAllObjects];
    }
    [self pp_refreshVisibleSavedItemID:self.pendingSavedForLaterItemID];
}

- (void)pp_clearSavedForLaterPendingStateAndReload
{
    NSString *previousItemID = self.pendingSavedForLaterItemID;
    [self pp_clearFrozenSavedMoveSnapshots];
    self.pendingSavedForLaterItemID = nil;
    self.pendingSavedForLaterOperation = nil;
    self.completedSavedForLaterItemID = nil;
    [self pp_refreshVisibleSavedItemID:previousItemID];
}

- (NSInteger)pp_cartRowForItemID:(NSString *)itemID
{
    if (itemID.length == 0) return NSNotFound;
    NSArray<CartItem *> *cartItems = [CartManager sharedManager].cartItems;
    for (NSInteger index = 0; index < (NSInteger)cartItems.count; index += 1) {
        CartItem *item = cartItems[index];
        if ([item.itemID isEqualToString:itemID]) {
            return index;
        }
    }
    return NSNotFound;
}

- (NSInteger)pp_cartRowForItem:(CartItem *)targetItem
{
    if (!targetItem || targetItem.itemID.length == 0) return NSNotFound;
    NSArray<CartItem *> *cartItems = [CartManager sharedManager].cartItems;
    for (NSInteger index = 0; index < (NSInteger)cartItems.count; index += 1) {
        CartItem *item = cartItems[index];
        if ([item.itemID isEqualToString:targetItem.itemID]) {
            if (targetItem.variantCombinationKey.length > 0 && item.variantCombinationKey.length > 0) {
                if ([item.variantCombinationKey isEqualToString:targetItem.variantCombinationKey]) {
                    return index;
                }
            } else if (targetItem.variantId.length > 0 && item.variantId.length > 0) {
                if ([item.variantId isEqualToString:targetItem.variantId]) {
                    return index;
                }
            } else {
                return index;
            }
        }
    }
    return NSNotFound;
}

- (void)pp_configureActiveCartCell:(PPCartTableCell *)cell item:(CartItem *)item
{
    if (![cell isKindOfClass:PPCartTableCell.class] || !item) {
        return;
    }

    [cell configureWithItem:item];
    CartManager *manager = CartManager.sharedManager;
    BOOL pending = [manager isSyncPendingForItem:item];
    [cell updateCartStateWithAvailableQuantity:[manager availableQuantityForItem:item]
                                  syncPending:pending
                                       locked:manager.isLocked
                       quantityChangesEnabled:!manager.isLocked && (!pending || [manager isQuantityUpdatePendingForItem:item])];
    __weak typeof(self) weakSelf = self;
    cell.onAction = ^(CartItem *actionItem, NSString *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        if ([action isEqualToString:@"plus"] || [action isEqualToString:@"minus"]) {
            NSInteger row = [strongSelf pp_cartRowForItem:actionItem];
            if (row == NSNotFound || strongSelf.isPerformingTableMutation ||
                [strongSelf pp_isSavedForLaterMoveInProgress]) return;
            CartManager *manager = CartManager.sharedManager;
            CartItem *current = manager.cartItems[row];
            BOOL increasing = [action isEqualToString:@"plus"];
            if (increasing && current.quantity == NSIntegerMax) return;
            NSInteger prevQuantity = current.quantity;
            NSInteger requested = increasing ? current.quantity + 1 : MAX(1, current.quantity - 1);
            [manager updateQuantity:requested forItem:current completion:^(__unused BOOL success) {
                // Completion also covers rollback/rejection; never leave the cell
                // displaying a quantity that the manager did not accept.
                [weakSelf updateViewFromSync];
            }];
            if (current.quantity == prevQuantity) {
                [strongSelf updateTotalLabel];
            }
        } else if ([action isEqualToString:@"moveToSavedForLater"]) {
            [strongSelf pp_moveCartItemToSavedForLater:actionItem];
        }
    };
}

- (void)pp_configureSavedCartCell:(PPCartTableCell *)cell item:(CartItem *)item
{
    if (![cell isKindOfClass:PPCartTableCell.class] || !item) {
        return;
    }

    NSString *pendingOperation = [item.itemID isEqualToString:self.pendingSavedForLaterItemID]
        ? self.pendingSavedForLaterOperation
        : nil;
    BOOL completed = [item.itemID isEqualToString:self.completedSavedForLaterItemID];
    [cell configureWithSavedForLaterItem:item
                        pendingOperation:pendingOperation
                               completed:completed];

    __weak typeof(self) weakSelf = self;
    cell.onAction = ^(CartItem *actionItem, NSString *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        if ([action isEqualToString:@"moveSavedToCart"]) {
            [strongSelf pp_moveSavedForLaterItemToCart:actionItem];
        } else if ([action isEqualToString:@"removeSavedForLater"]) {
            [strongSelf pp_confirmRemoveSavedForLaterItem:actionItem];
        } else if ([action isEqualToString:@"notifySavedWhenAvailable"]) {
            [strongSelf pp_registerStockNotificationForSavedItem:actionItem];
        }
    };
}

- (PPSavedForLaterGridTableCell *)pp_savedForLaterGridCell
{
    NSInteger gridRow = [self pp_savedForLaterDockRowIndex] + 1;
    if (self.cartTableView &&
        [self.cartTableView numberOfSections] > 0 &&
        gridRow >= 0 &&
        gridRow < [self.cartTableView numberOfRowsInSection:0]) {
        NSIndexPath *indexPath = [NSIndexPath indexPathForRow:gridRow inSection:0];
        UITableViewCell *cell = [self.cartTableView cellForRowAtIndexPath:indexPath];
        if ([cell isKindOfClass:PPSavedForLaterGridTableCell.class]) {
            return (PPSavedForLaterGridTableCell *)cell;
        }
    }
    for (UITableViewCell *visibleCell in self.cartTableView.visibleCells) {
        if ([visibleCell isKindOfClass:PPSavedForLaterGridTableCell.class]) {
            return (PPSavedForLaterGridTableCell *)visibleCell;
        }
    }
    return nil;
}

- (void)pp_configureSavedForLaterGridCell:(PPSavedForLaterGridTableCell *)cell
{
    [self pp_configureSavedForLaterGridCell:cell completion:nil];
}

- (void)pp_configureSavedForLaterGridCell:(PPSavedForLaterGridTableCell *)cell completion:(dispatch_block_t)completion
{
    if (![cell isKindOfClass:PPSavedForLaterGridTableCell.class]) {
        if (completion) completion();
        return;
    }
    [cell setPendingItemID:self.pendingSavedForLaterItemID operation:self.pendingSavedForLaterOperation];
    [cell configureWithItems:[self pp_savedForLaterItems] completion:completion];
    __weak typeof(self) weakSelf = self;
    cell.onMoveToCart = ^(CartItem *item) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) [strongSelf pp_handleSavedPrimaryAction:item];
    };
    cell.onRemove = ^(CartItem *item) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) [strongSelf pp_confirmRemoveSavedForLaterItem:item];
    };
}

- (void)pp_refreshVisibleSavedItemID:(NSString *)itemID
{
    if (itemID.length == 0) return;
    if ([self pp_savedForLaterGridMode]) {
        PPSavedForLaterGridTableCell *gridCell = [self pp_savedForLaterGridCell];
        [gridCell setPendingItemID:self.pendingSavedForLaterItemID operation:self.pendingSavedForLaterOperation];
        return;
    }
    NSIndexPath *indexPath = [self pp_indexPathForSavedForLaterItemID:itemID];
    if (!indexPath) return;
    PPCartTableCell *cell = (PPCartTableCell *)[self.cartTableView cellForRowAtIndexPath:indexPath];
    CartItem *item = [self pp_savedForLaterItemAtIndexPath:indexPath];
    if ([cell isKindOfClass:PPCartTableCell.class] && item) {
        [self pp_configureSavedCartCell:cell item:item];
        if (!self.isPerformingTableMutation) [self pp_remeasureCartRows];
    }
}

- (void)pp_animateTransferSnapshot:(UIView *)snapshot
                     toTargetFrame:(CGRect)targetFrame
                        completion:(void (^)(void))completion
{
    if (!snapshot || !self.view.window ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        [snapshot removeFromSuperview];
        if (completion) completion();
        return;
    }
    BOOL spatial = !UIAccessibilityIsReduceMotionEnabled() && !CGRectIsEmpty(targetFrame);
    if (!snapshot.superview) [self.view addSubview:snapshot];
    [self.view bringSubviewToFront:snapshot];
    snapshot.userInteractionEnabled = NO;
    snapshot.accessibilityElementsHidden = YES;
    void (^finish)(BOOL) = ^(__unused BOOL finished) {
        [snapshot removeFromSuperview];
        if (completion) completion();
    };
    if (spatial) {
        CGFloat sourceWidth = MAX(snapshot.bounds.size.width, 1.0);
        CGFloat sourceHeight = MAX(snapshot.bounds.size.height, 1.0);
        CGFloat scaleX = targetFrame.size.width / sourceWidth;
        CGFloat scaleY = targetFrame.size.height / sourceHeight;
        CGFloat targetScale = MIN(scaleX, scaleY);
        targetScale = MIN(MAX(targetScale, 0.18), 0.52);
        CGRect landingFrame = CGRectInset(targetFrame, 2.0, 2.0);

        [UIView animateWithDuration:kPPSavedTransferDuration
                              delay:0.0
             usingSpringWithDamping:0.91
              initialSpringVelocity:0.22
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            snapshot.center = CGPointMake(CGRectGetMidX(landingFrame), CGRectGetMidY(landingFrame));
            snapshot.transform = CGAffineTransformMakeScale(targetScale, targetScale);
            snapshot.layer.cornerRadius = 16.0;
            snapshot.alpha = 0.18;
        } completion:finish];
    } else {
        [UIView animateWithDuration:0.14
                              delay:0.0
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ snapshot.alpha = 0.0; }
                         completion:finish];
    }
}

- (CGRect)pp_controllerFrameForCartRow:(NSInteger)row
{
    if (row == NSNotFound || row < 0) {
        return CGRectZero;
    }

    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:row inSection:0];
    UITableViewCell *visibleCell = [self.cartTableView cellForRowAtIndexPath:indexPath];
    CGRect frame = CGRectZero;
    if ([visibleCell isKindOfClass:PPCartTableCell.class]) {
        PPCartTableCell *cartCell = (PPCartTableCell *)visibleCell;
        [cartCell layoutIfNeeded];
        UIImageView *imageView = cartCell.itemImageView;
        if (imageView.superview && !CGRectIsEmpty(imageView.bounds)) {
            frame = [imageView.superview convertRect:imageView.frame toView:self.view];
            frame = CGRectInset(frame, 2.0, 2.0);
        }
    }

    if (CGRectIsEmpty(frame)) {
        if ([self.cartTableView numberOfSections] == 0 ||
            row >= [self.cartTableView numberOfRowsInSection:0]) {
            return CGRectZero;
        }
        CGRect rowRect = [self.cartTableView rectForRowAtIndexPath:indexPath];
        CGRect rowFrame = [self.cartTableView convertRect:rowRect toView:self.view];
        if (CGRectIsEmpty(rowFrame)) return CGRectZero;
        CGFloat imageSize = 64.0;
        UIUserInterfaceLayoutDirection direction =
            [UIView userInterfaceLayoutDirectionForSemanticContentAttribute:Language.semanticAttributeForCurrentLanguage];
        CGFloat x = direction == UIUserInterfaceLayoutDirectionRightToLeft
            ? CGRectGetMaxX(rowFrame) - 16.0 - imageSize
            : CGRectGetMinX(rowFrame) + 16.0;
        frame = CGRectMake(x, CGRectGetMinY(rowFrame) + 12.0, imageSize, imageSize);
    }

    CGRect visibleTableFrame = [self.cartTableView convertRect:self.cartTableView.bounds toView:self.view];
    if (CGRectIsEmpty(frame) || CGRectIsEmpty(visibleTableFrame)) return CGRectZero;
    if (!CGRectIntersectsRect(frame, visibleTableFrame)) {
        // When the real row is offscreen, preserve its direction of travel and
        // land at the nearest visible edge using a thumbnail-sized target.
        CGFloat edgeY = CGRectGetMidY(frame) < CGRectGetMinY(visibleTableFrame)
            ? CGRectGetMinY(visibleTableFrame) + 18.0
            : CGRectGetMaxY(visibleTableFrame) - 18.0;
        frame.size = CGSizeMake(56.0, 56.0);
        frame.origin.y = edgeY - CGRectGetHeight(frame) * 0.5;
        CGFloat minX = CGRectGetMinX(visibleTableFrame) + 8.0;
        CGFloat maxX = CGRectGetMaxX(visibleTableFrame) - CGRectGetWidth(frame) - 8.0;
        frame.origin.x = MIN(MAX(CGRectGetMidX(frame) - CGRectGetWidth(frame) * 0.5, minX), MAX(minX, maxX));
    }
    return frame;
}

// Cross-mode rows have different intrinsic heights. Delete/insert asks UIKit
// to configure and measure the new presentation rather than retaining the moved row.
- (void)pp_replaceSavedRowAtIndexPath:(NSIndexPath *)sourcePath withCartRowAtIndexPath:(NSIndexPath *)targetPath
{
    [self.cartTableView deleteRowsAtIndexPaths:@[sourcePath] withRowAnimation:UITableViewRowAnimationNone];
    [self.cartTableView insertRowsAtIndexPaths:@[targetPath] withRowAnimation:UITableViewRowAnimationNone];
}

- (BOOL)pp_isSavedForLaterMoveInProgress
{
    return [self.pendingSavedForLaterOperation isEqualToString:@"move"];
}

- (BOOL)pp_cartTableRowCountMatchesDataSource
{
    if (!self.cartTableView || [self.cartTableView numberOfSections] == 0) {
        return NO;
    }
    NSInteger displayedRows = [self.cartTableView numberOfRowsInSection:0];
    NSInteger expectedRows = [self tableView:self.cartTableView numberOfRowsInSection:0];
    return displayedRows == expectedRows;
}

- (void)pp_reconcileCartTableWithoutBatchWithCompletion:(dispatch_block_t)completion
{
    [UIView performWithoutAnimation:^{
        [self.cartTableView reloadData];
        [self.cartTableView layoutIfNeeded];
    }];
    if (completion) completion();
}

- (void)pp_remeasureCartRows
{
    if (!self.cartTableView || !self.cartTableView.window ||
        self.cartTableView.hasUncommittedUpdates ||
        ![self pp_cartTableRowCountMatchesDataSource]) return;
    [UIView performWithoutAnimation:^{
        [self.cartTableView beginUpdates];
        [self.cartTableView endUpdates];
        [self.cartTableView layoutIfNeeded];
    }];
}

- (void)pp_performSavedTransferTableUpdates:(dispatch_block_t)updates
                                  completion:(void (^)(BOOL finished))completion
{
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(kPPSavedTransferAnticipationDuration * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [CATransaction begin];
        [CATransaction setAnimationDuration:kPPSavedTableReflowDuration];
        [CATransaction setAnimationTimingFunction:
         [CAMediaTimingFunction functionWithControlPoints:0.40 :0.0 :0.20 :1.0]];
        [self.cartTableView performBatchUpdates:^{
            if (updates) updates();
        } completion:^(BOOL finished) {
            if (completion) completion(finished);
        }];
        [CATransaction commit];
    });
}

- (void)pp_finishSavedForLaterMoveFeedback
{
    [self pp_clearSavedForLaterPendingStateAndReload];
    self.isPerformingTableMutation = NO;
    self.cartTableView.scrollEnabled = YES;
    self.cartTableView.userInteractionEnabled = YES;
    [self updateTotalLabel];
    [self pp_notifyCartBadgeAndCollections];
    [self pp_updateSavedForLaterFooter];
    [self pp_applyEmptyStateIfNeeded];

    UINotificationFeedbackGenerator *notification = self.savedMoveFeedbackGenerator;
    if (!notification) {
        notification = [[UINotificationFeedbackGenerator alloc] init];
        [notification prepare];
    }
    [notification notificationOccurred:UINotificationFeedbackTypeSuccess];
    self.savedMoveFeedbackGenerator = nil;
    [PPAddToCartSuccessToast showWithTitle:kLang(@"moved_to_cart_success")];
}

- (void)pp_finishSavedForLaterArrivalAtRow:(NSInteger)targetRow
                              savedCount:(NSInteger)savedCount
                               completion:(void (^)(void))completion
{
    [self.savedMoveFeedbackGenerator prepare];
    dispatch_group_t choreographyGroup = dispatch_group_create();
    NSInteger displayedRowCount = (self.cartTableView && [self.cartTableView numberOfSections] > 0)
        ? [self.cartTableView numberOfRowsInSection:0]
        : 0;
    NSIndexPath *targetIndexPath = (targetRow != NSNotFound && targetRow >= 0 && targetRow < displayedRowCount)
        ? [NSIndexPath indexPathForRow:targetRow inSection:0]
        : nil;
    PPCartTableCell *targetCell = targetIndexPath
        ? (PPCartTableCell *)[self.cartTableView cellForRowAtIndexPath:targetIndexPath]
        : nil;
    if ([targetCell isKindOfClass:PPCartTableCell.class]) {
        NSArray<CartItem *> *cartItems = [CartManager sharedManager].cartItems;
        if (targetRow >= 0 && targetRow < (NSInteger)cartItems.count) {
            [self pp_configureActiveCartCell:targetCell item:cartItems[targetRow]];
        }
        [self pp_remeasureCartRows];
        NSInteger refreshedRowCount = (self.cartTableView && [self.cartTableView numberOfSections] > 0)
            ? [self.cartTableView numberOfRowsInSection:0]
            : 0;
        targetCell = (targetIndexPath && targetIndexPath.row < refreshedRowCount)
            ? (PPCartTableCell *)[self.cartTableView cellForRowAtIndexPath:targetIndexPath]
            : nil;
        targetCell.alpha = 1.0;
        targetCell.transform = CGAffineTransformIdentity;
        if ([targetCell isKindOfClass:PPCartTableCell.class]) {
            dispatch_group_enter(choreographyGroup);
            [targetCell playSavedForLaterArrivalAnimationWithCompletion:^{
                if (UIAccessibilityIsVoiceOverRunning()) {
                    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, targetCell);
                }
                dispatch_group_leave(choreographyGroup);
            }];
        }
    }

    if (savedCount > 0) {
        NSInteger dockRow = [self pp_cartItemsCount];
        NSInteger currentRows = (self.cartTableView && [self.cartTableView numberOfSections] > 0)
            ? [self.cartTableView numberOfRowsInSection:0]
            : 0;
        NSIndexPath *dockIndexPath = (dockRow >= 0 && dockRow < currentRows)
            ? [NSIndexPath indexPathForRow:dockRow inSection:0]
            : nil;
        PPSavedForLaterDockTableCell *dockCell = dockIndexPath
            ? (PPSavedForLaterDockTableCell *)[self.cartTableView cellForRowAtIndexPath:dockIndexPath]
            : nil;
        if ([dockCell isKindOfClass:PPSavedForLaterDockTableCell.class]) {
            if (UIAccessibilityIsReduceMotionEnabled()) {
                dockCell.countBadgeLabel.transform = CGAffineTransformIdentity;
                [dockCell configureWithSavedCount:savedCount expanded:YES];
            } else {
                dispatch_group_enter(choreographyGroup);
                [UIView transitionWithView:dockCell.countBadgeLabel
                                  duration:0.20
                                   options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                                animations:^{
                    [dockCell configureWithSavedCount:savedCount expanded:YES];
                    dockCell.countBadgeLabel.transform = CGAffineTransformMakeScale(1.035, 1.035);
                } completion:^(__unused BOOL finished) {
                    [UIView animateWithDuration:0.18
                                          delay:0.0
                         usingSpringWithDamping:0.92
                          initialSpringVelocity:0.16
                                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                                     animations:^{
                        dockCell.countBadgeLabel.transform = CGAffineTransformIdentity;
                    } completion:^(__unused BOOL settled) {
                        dispatch_group_leave(choreographyGroup);
                    }];
                }];
            }
        }
    } else if (self.savedForLaterRetainsEmptyDockDuringTransition) {
        NSIndexPath *emptyDockIndexPath = [NSIndexPath indexPathForRow:[self pp_cartItemsCount] inSection:0];
        PPSavedForLaterDockTableCell *emptyDockCell =
        (PPSavedForLaterDockTableCell *)[self.cartTableView cellForRowAtIndexPath:emptyDockIndexPath];
        dispatch_group_enter(choreographyGroup);

        void (^deleteEmptyDock)(void) = ^{
            self.savedForLaterRetainsEmptyDockDuringTransition = NO;
            self.savedForLaterExpanded = NO;
            NSInteger displayedRows = [self.cartTableView numberOfSections] > 0
                ? [self.cartTableView numberOfRowsInSection:0]
                : 0;
            NSInteger expectedRows = [self tableView:self.cartTableView numberOfRowsInSection:0];
            BOOL canDeleteDock = self.cartTableView.window != nil &&
                !self.cartTableView.hasUncommittedUpdates &&
                [self.cartTableView numberOfSections] > 0 &&
                emptyDockIndexPath.row >= 0 &&
                emptyDockIndexPath.row < displayedRows &&
                (displayedRows - 1 == expectedRows);
            [UIView performWithoutAnimation:^{
                if (canDeleteDock) {
                    [self.cartTableView performBatchUpdates:^{
                        [self.cartTableView deleteRowsAtIndexPaths:@[emptyDockIndexPath]
                                                  withRowAnimation:UITableViewRowAnimationNone];
                    } completion:^(__unused BOOL finished) {
                        dispatch_group_leave(choreographyGroup);
                    }];
                } else {
                    [self pp_reconcileCartTableWithoutBatchWithCompletion:^{
                        dispatch_group_leave(choreographyGroup);
                    }];
                }
            }];
        };

        if (!emptyDockCell || UIAccessibilityIsReduceMotionEnabled()) {
            deleteEmptyDock();
        } else {
            [UIView animateWithDuration:0.22
                                  delay:0.04
                                options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionAllowUserInteraction
                             animations:^{
                emptyDockCell.dockContainerView.alpha = 0.0;
                emptyDockCell.dockContainerView.transform =
                CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, -8.0),
                                        CGAffineTransformMakeScale(0.982, 0.982));
            } completion:^(__unused BOOL finished) {
                deleteEmptyDock();
            }];
        }
    }

    dispatch_group_notify(choreographyGroup, dispatch_get_main_queue(), ^{
        if (completion) completion();
    });
}

- (void)pp_presentGridSavedMoveForItem:(CartItem *)item
                       sourceSnapshot:(UIView *)sourceSnapshot
                               partial:(BOOL)partial
                         oldCartCount:(NSInteger)oldCartCount
                           oldCartRow:(NSInteger)oldCartRow
{
    [self pp_clearFrozenSavedMoveSnapshots];
    NSInteger newCartCount = [self pp_cartItemsCount];
    NSArray<CartItem *> *remainingSavedItems = [self pp_savedForLaterItems];
    NSInteger savedCount = remainingSavedItems.count;
    NSInteger targetRow = [self pp_cartRowForItem:item];
    BOOL insertedNewCartRow = oldCartRow == NSNotFound &&
        targetRow != NSNotFound && newCartCount == oldCartCount + 1;
    BOOL mergedIntoCartRow = oldCartRow != NSNotFound &&
        targetRow != NSNotFound && newCartCount == oldCartCount;

    self.completedSavedForLaterItemID = nil;
    self.savedForLaterRetainsEmptyDockDuringTransition = NO;
    self.savedForLaterExpanded = savedCount > 0;

    if (targetRow == NSNotFound) {
        [sourceSnapshot removeFromSuperview];
        [self pp_clearSavedForLaterPendingStateAndReload];
        self.isPerformingTableMutation = NO;
        self.cartTableView.scrollEnabled = YES;
        self.cartTableView.userInteractionEnabled = YES;
        [self.cartTableView reloadData];
        [self updateTotalLabel];
        [self pp_notifyCartBadgeAndCollections];
        [self pp_updateSavedForLaterFooter];
        [self pp_applyEmptyStateIfNeeded];
        [PPHUD showError:partial ? kLang(@"saved_for_later_move_partial_error") : kLang(@"SomethingWentWrong")];
        UINotificationFeedbackGenerator *notification = [[UINotificationFeedbackGenerator alloc] init];
        [notification prepare];
        [notification notificationOccurred:UINotificationFeedbackTypeError];
        return;
    }

    NSMutableArray<NSIndexPath *> *deletePaths = [NSMutableArray array];
    if (savedCount == 0) {
        [deletePaths addObject:[NSIndexPath indexPathForRow:oldCartCount inSection:0]];
        [deletePaths addObject:[NSIndexPath indexPathForRow:oldCartCount + 1 inSection:0]];
    }
    NSIndexPath *targetIndexPath = [NSIndexPath indexPathForRow:targetRow inSection:0];

    void (^finishAfterTableUpdate)(void) = ^{
        [self.cartTableView layoutIfNeeded];

        void (^animateArrival)(void) = ^{
            [self pp_remeasureCartRows];
            CGRect targetFrame = [self pp_controllerFrameForCartRow:targetRow];
            [self pp_animateTransferSnapshot:sourceSnapshot toTargetFrame:targetFrame completion:^{
                [self pp_finishSavedForLaterArrivalAtRow:targetRow savedCount:savedCount completion:^{
                    if (partial) {
                        [self pp_clearSavedForLaterPendingStateAndReload];
                        self.isPerformingTableMutation = NO;
                        self.cartTableView.scrollEnabled = YES;
                        self.cartTableView.userInteractionEnabled = YES;
                        [self updateTotalLabel];
                        [self pp_notifyCartBadgeAndCollections];
                        [self pp_updateSavedForLaterFooter];
                        [self pp_applyEmptyStateIfNeeded];
                        UINotificationFeedbackGenerator *notification = [[UINotificationFeedbackGenerator alloc] init];
                        [notification prepare];
                        [notification notificationOccurred:UINotificationFeedbackTypeError];
                        [PPHUD showError:kLang(@"saved_for_later_move_partial_error")];
                    } else {
                        [self pp_finishSavedForLaterMoveFeedback];
                    }
                }];
            }];
        };

        if (savedCount > 0) {
            [self pp_configureSavedForLaterGridCell:[self pp_savedForLaterGridCell] completion:^{
                animateArrival();
            }];
        } else {
            animateArrival();
        }
    };

    NSInteger displayedRows = [self.cartTableView numberOfSections] > 0
        ? [self.cartTableView numberOfRowsInSection:0]
        : 0;
    NSInteger expectedNewRows = [self tableView:self.cartTableView numberOfRowsInSection:0];
    BOOL deletePathsInBounds = YES;
    for (NSIndexPath *path in deletePaths) {
        if (path.row < 0 || path.row >= displayedRows) {
            deletePathsInBounds = NO;
            break;
        }
    }
    BOOL targetPathValid = insertedNewCartRow
        ? (targetRow >= 0 && targetRow < expectedNewRows)
        : (mergedIntoCartRow && targetRow >= 0 && targetRow < displayedRows);
    NSInteger expectedDelta = (insertedNewCartRow ? 1 : 0) - (NSInteger)deletePaths.count;
    BOOL canBatchTableUpdate = (insertedNewCartRow || mergedIntoCartRow) &&
        self.cartTableView.window != nil &&
        !self.cartTableView.hasUncommittedUpdates &&
        [self.cartTableView numberOfSections] > 0 &&
        deletePathsInBounds &&
        targetPathValid &&
        (displayedRows + expectedDelta == expectedNewRows);

    if (savedCount > 0) {
        // Pre-warm SwiftUI card heights before performBatchUpdates so UIKit never
        // allocates a UIHostingController re-entrantly inside a UITableView batch update.
        BOOL isAccessibilitySize =
            UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
        CGFloat tableWidth = CGRectGetWidth(self.cartTableView.bounds);
        if (tableWidth <= 0.0) {
            tableWidth = CGRectGetWidth(UIScreen.mainScreen.bounds);
        }
        [PPSavedForLaterGridTableCell heightForWidth:tableWidth
                                               items:remainingSavedItems
                                       accessibility:isAccessibilitySize];
    }

    if (canBatchTableUpdate) {
        [self.cartTableView performBatchUpdates:^{
            if (deletePaths.count > 0) {
                [self.cartTableView deleteRowsAtIndexPaths:deletePaths withRowAnimation:UITableViewRowAnimationNone];
            }
            if (insertedNewCartRow) {
                [self.cartTableView insertRowsAtIndexPaths:@[targetIndexPath] withRowAnimation:UITableViewRowAnimationNone];
            } else if (mergedIntoCartRow) {
                [self.cartTableView reloadRowsAtIndexPaths:@[targetIndexPath] withRowAnimation:UITableViewRowAnimationNone];
            }
        } completion:^(__unused BOOL finished) {
            finishAfterTableUpdate();
        }];
    } else {
        [self pp_reconcileCartTableWithoutBatchWithCompletion:finishAfterTableUpdate];
    }
}

- (void)pp_presentSuccessfulSavedMoveForItem:(CartItem *)item
                              sourceIndexPath:(NSIndexPath *)sourceIndexPath
                               sourceSnapshot:(UIView *)sourceSnapshot
                                  oldCartCount:(NSInteger)oldCartCount
                                    oldCartRow:(NSInteger)oldCartRow
{
    [self pp_clearFrozenSavedMoveSnapshots];
    NSInteger newCartCount = [self pp_cartItemsCount];
    NSInteger newSavedCount = [self pp_savedForLaterItems].count;
    NSInteger targetRow = [self pp_cartRowForItem:item];
    BOOL insertedNewCartRow = oldCartRow == NSNotFound &&
        targetRow != NSNotFound && newCartCount == oldCartCount + 1;
    BOOL mergedIntoCartRow = oldCartRow != NSNotFound &&
        targetRow != NSNotFound && newCartCount == oldCartCount;

    self.completedSavedForLaterItemID = nil;
    self.isPerformingTableMutation = YES;
    self.cartTableView.scrollEnabled = NO;

    if ([self pp_savedForLaterGridMode]) {
        [self pp_presentGridSavedMoveForItem:item sourceSnapshot:sourceSnapshot partial:NO oldCartCount:oldCartCount oldCartRow:oldCartRow];
        return;
    }

    if (UIAccessibilityIsReduceMotionEnabled()) {
        [sourceSnapshot removeFromSuperview];
        void (^finishReducedMotionUpdate)(void) = ^{
            [self pp_finishSavedForLaterArrivalAtRow:targetRow
                                         savedCount:newSavedCount
                                          completion:^{
                [self pp_finishSavedForLaterMoveFeedback];
            }];
        };

        if (insertedNewCartRow && sourceIndexPath) {
            self.savedForLaterRetainsEmptyDockDuringTransition = newSavedCount == 0;
            self.savedForLaterExpanded = YES;
            NSIndexPath *targetIndexPath = [NSIndexPath indexPathForRow:targetRow inSection:0];
            [UIView performWithoutAnimation:^{
                [self.cartTableView performBatchUpdates:^{
                    [self pp_replaceSavedRowAtIndexPath:sourceIndexPath withCartRowAtIndexPath:targetIndexPath];
                } completion:^(__unused BOOL finished) {
                    finishReducedMotionUpdate();
                }];
            }];
            return;
        }

        if (mergedIntoCartRow && sourceIndexPath) {
            NSMutableArray<NSIndexPath *> *deletePaths = [NSMutableArray arrayWithObject:sourceIndexPath];
            if (newSavedCount == 0) {
                [deletePaths addObject:[NSIndexPath indexPathForRow:oldCartCount inSection:0]];
            }
            self.savedForLaterRetainsEmptyDockDuringTransition = NO;
            self.savedForLaterExpanded = newSavedCount > 0;
            [UIView performWithoutAnimation:^{
                [self.cartTableView performBatchUpdates:^{
                    [self.cartTableView deleteRowsAtIndexPaths:deletePaths
                                              withRowAnimation:UITableViewRowAnimationNone];
                } completion:^(__unused BOOL finished) {
                    finishReducedMotionUpdate();
                }];
            }];
            return;
        }

        self.savedForLaterRetainsEmptyDockDuringTransition = NO;
        self.savedForLaterExpanded = newSavedCount > 0;
        [UIView performWithoutAnimation:^{
            [self.cartTableView reloadData];
            [self.cartTableView layoutIfNeeded];
        }];
        finishReducedMotionUpdate();
        return;
    }

    if (insertedNewCartRow && sourceIndexPath) {
        self.savedForLaterRetainsEmptyDockDuringTransition = newSavedCount == 0;
        self.savedForLaterExpanded = YES;

        NSIndexPath *targetIndexPath = [NSIndexPath indexPathForRow:targetRow inSection:0];
        CGRect targetFrame = [self pp_controllerFrameForCartRow:targetRow];
        UITableViewCell *sourceCell = [self.cartTableView cellForRowAtIndexPath:sourceIndexPath];
        if (sourceSnapshot && sourceCell.window) {
            sourceSnapshot.frame = [sourceCell.superview convertRect:sourceCell.frame toView:self.view];
        } else if (sourceSnapshot) {
            [sourceSnapshot removeFromSuperview];
            sourceSnapshot = nil;
        }
        if (sourceSnapshot) sourceCell.alpha = 0.0;

        __block BOOL tableFinished = NO;
        __block BOOL visualFinished = sourceSnapshot == nil;
        __block BOOL didFinish = NO;
        void (^finishWhenReady)(void) = ^{
            if (didFinish || !tableFinished || !visualFinished) return;
            didFinish = YES;
            [self pp_finishSavedForLaterArrivalAtRow:targetRow
                                         savedCount:newSavedCount
                                          completion:^{
                [self pp_finishSavedForLaterMoveFeedback];
            }];
        };

        [self pp_animateTransferSnapshot:sourceSnapshot
                           toTargetFrame:targetFrame
                              completion:^{
            visualFinished = YES;
            finishWhenReady();
        }];

        [self pp_performSavedTransferTableUpdates:^{
            [self pp_replaceSavedRowAtIndexPath:sourceIndexPath withCartRowAtIndexPath:targetIndexPath];
        } completion:^(__unused BOOL finished) {
            tableFinished = YES;
            finishWhenReady();
        }];
        return;
    }

    if (mergedIntoCartRow && sourceIndexPath) {
        CGRect targetFrame = [self pp_controllerFrameForCartRow:targetRow];
        UITableViewCell *sourceCell = [self.cartTableView cellForRowAtIndexPath:sourceIndexPath];
        if (sourceSnapshot && sourceCell.window) {
            sourceSnapshot.frame = [sourceCell.superview convertRect:sourceCell.frame toView:self.view];
        } else if (sourceSnapshot) {
            [sourceSnapshot removeFromSuperview];
            sourceSnapshot = nil;
        }
        if (sourceSnapshot) sourceCell.alpha = 0.0;

        NSMutableArray<NSIndexPath *> *deletePaths = [NSMutableArray arrayWithObject:sourceIndexPath];
        if (newSavedCount == 0) {
            [deletePaths addObject:[NSIndexPath indexPathForRow:oldCartCount inSection:0]];
        }
        self.savedForLaterRetainsEmptyDockDuringTransition = NO;
        self.savedForLaterExpanded = newSavedCount > 0;

        __block BOOL tableFinished = NO;
        __block BOOL visualFinished = sourceSnapshot == nil;
        __block BOOL didFinish = NO;
        void (^finishWhenReady)(void) = ^{
            if (didFinish || !tableFinished || !visualFinished) return;
            didFinish = YES;
            [self pp_finishSavedForLaterArrivalAtRow:targetRow
                                         savedCount:newSavedCount
                                          completion:^{
                [self pp_finishSavedForLaterMoveFeedback];
            }];
        };

        [self pp_animateTransferSnapshot:sourceSnapshot
                           toTargetFrame:targetFrame
                              completion:^{
            visualFinished = YES;
            finishWhenReady();
        }];

        [self pp_performSavedTransferTableUpdates:^{
            [self.cartTableView deleteRowsAtIndexPaths:deletePaths
                                      withRowAnimation:UITableViewRowAnimationTop];
        } completion:^(__unused BOOL finished) {
            tableFinished = YES;
            finishWhenReady();
        }];
        return;
    }

    self.savedForLaterRetainsEmptyDockDuringTransition = NO;
    self.savedForLaterExpanded = newSavedCount > 0;
    UIView *continuitySnapshot = [self.cartTableView snapshotViewAfterScreenUpdates:NO];
    if (continuitySnapshot) {
        continuitySnapshot.frame = [self.cartTableView.superview convertRect:self.cartTableView.frame toView:self.view];
        continuitySnapshot.userInteractionEnabled = NO;
        [self.view insertSubview:continuitySnapshot aboveSubview:self.cartTableView];
    }
    [UIView performWithoutAnimation:^{
        [self.cartTableView reloadData];
        [self.cartTableView layoutIfNeeded];
    }];

    void (^continueTransfer)(void) = ^{
        CGRect targetFrame = [self pp_controllerFrameForCartRow:targetRow];
        [self pp_animateTransferSnapshot:sourceSnapshot
                           toTargetFrame:targetFrame
                              completion:^{
            [self pp_finishSavedForLaterArrivalAtRow:targetRow
                                         savedCount:newSavedCount
                                          completion:^{
                [self pp_finishSavedForLaterMoveFeedback];
            }];
        }];
    };

    if (!continuitySnapshot) {
        continueTransfer();
        return;
    }
    [UIView animateWithDuration:0.22
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        continuitySnapshot.alpha = 0.0;
        continuitySnapshot.transform =
        CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, -6.0),
                                CGAffineTransformMakeScale(0.995, 0.995));
    } completion:^(__unused BOOL finished) {
        [continuitySnapshot removeFromSuperview];
        continueTransfer();
    }];
}

- (void)pp_presentPartialSavedMoveForItem:(CartItem *)item
                          sourceIndexPath:(NSIndexPath *)sourceIndexPath
                           sourceSnapshot:(UIView *)sourceSnapshot
                              oldCartCount:(NSInteger)oldCartCount
                                oldCartRow:(NSInteger)oldCartRow
{
    [self pp_clearFrozenSavedMoveSnapshots];
    self.savedMoveFeedbackGenerator = nil;
    NSInteger newCartCount = [self pp_cartItemsCount];
    NSInteger targetRow = [self pp_cartRowForItem:item];
    BOOL insertedNewCartRow = oldCartRow == NSNotFound &&
        targetRow != NSNotFound && newCartCount == oldCartCount + 1;
    BOOL mergedIntoCartRow = oldCartRow != NSNotFound &&
        targetRow != NSNotFound && newCartCount == oldCartCount;

    self.completedSavedForLaterItemID = nil;
    self.isPerformingTableMutation = YES;
    self.cartTableView.scrollEnabled = NO;

    if ([self pp_savedForLaterGridMode]) {
        [self pp_presentGridSavedMoveForItem:item sourceSnapshot:sourceSnapshot partial:YES oldCartCount:oldCartCount oldCartRow:oldCartRow];
        return;
    }

    if (targetRow == NSNotFound) {
        [sourceSnapshot removeFromSuperview];
        [self pp_clearSavedForLaterPendingStateAndReload];
        [self.cartTableView reloadData];
        self.isPerformingTableMutation = NO;
        self.cartTableView.scrollEnabled = YES;
        self.cartTableView.userInteractionEnabled = YES;
        [self updateTotalLabel];
        [self pp_notifyCartBadgeAndCollections];
        [self pp_updateSavedForLaterFooter];
        [self pp_applyEmptyStateIfNeeded];
        [PPHUD showError:kLang(@"saved_for_later_move_partial_error")];

        UINotificationFeedbackGenerator *notification = [[UINotificationFeedbackGenerator alloc] init];
        [notification prepare];
        [notification notificationOccurred:UINotificationFeedbackTypeError];
        return;
    }

    UITableViewCell *sourceCell = sourceIndexPath
        ? [self.cartTableView cellForRowAtIndexPath:sourceIndexPath]
        : nil;
    if (sourceSnapshot && sourceCell.window) {
        sourceSnapshot.frame = [sourceCell.superview convertRect:sourceCell.frame toView:self.view];
    } else if (sourceSnapshot) {
        [sourceSnapshot removeFromSuperview];
        sourceSnapshot = nil;
    }

    void (^startTransfer)(void) = ^{
        [self.cartTableView layoutIfNeeded];
        CGRect targetFrame = [self pp_controllerFrameForCartRow:targetRow];
        [self pp_animateTransferSnapshot:sourceSnapshot
                           toTargetFrame:targetFrame
                              completion:^{
            PPCartTableCell *targetCell = (PPCartTableCell *)[self.cartTableView cellForRowAtIndexPath:
                [NSIndexPath indexPathForRow:targetRow inSection:0]];
            if ([targetCell isKindOfClass:PPCartTableCell.class]) {
                NSArray<CartItem *> *cartItems = [CartManager sharedManager].cartItems;
                if (targetRow >= 0 && targetRow < (NSInteger)cartItems.count) {
                    [self pp_configureActiveCartCell:targetCell item:cartItems[targetRow]];
                }
            }

            [self pp_remeasureCartRows];
            targetCell = (PPCartTableCell *)[self.cartTableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:targetRow inSection:0]];

            void (^finishPartialFeedback)(void) = ^{
                [self pp_clearSavedForLaterPendingStateAndReload];
                self.isPerformingTableMutation = NO;
                self.cartTableView.scrollEnabled = YES;
                self.cartTableView.userInteractionEnabled = YES;
                [self updateTotalLabel];
                [self pp_notifyCartBadgeAndCollections];
                [self pp_updateSavedForLaterFooter];
                [self pp_applyEmptyStateIfNeeded];

                UINotificationFeedbackGenerator *notification = [[UINotificationFeedbackGenerator alloc] init];
                [notification prepare];
                [notification notificationOccurred:UINotificationFeedbackTypeError];
                [PPHUD showError:kLang(@"saved_for_later_move_partial_error")];
            };

            if ([targetCell isKindOfClass:PPCartTableCell.class]) {
                [targetCell playSavedForLaterArrivalAnimationWithCompletion:finishPartialFeedback];
            } else {
                finishPartialFeedback();
            }
        }];
    };

    if (insertedNewCartRow) {
        [self.cartTableView performBatchUpdates:^{
            [self.cartTableView insertRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:targetRow inSection:0]]
                                      withRowAnimation:UITableViewRowAnimationTop];
        } completion:^(__unused BOOL finished) {
            startTransfer();
        }];
        return;
    }

    if (mergedIntoCartRow) {
        PPCartTableCell *targetCell = (PPCartTableCell *)[self.cartTableView cellForRowAtIndexPath:
            [NSIndexPath indexPathForRow:targetRow inSection:0]];
        NSArray<CartItem *> *cartItems = [CartManager sharedManager].cartItems;
        if ([targetCell isKindOfClass:PPCartTableCell.class] &&
            targetRow >= 0 && targetRow < (NSInteger)cartItems.count) {
            [self pp_configureActiveCartCell:targetCell item:cartItems[targetRow]];
        }
        startTransfer();
        return;
    }

    UIView *continuitySnapshot = [self.cartTableView snapshotViewAfterScreenUpdates:NO];
    if (continuitySnapshot) {
        continuitySnapshot.frame = [self.cartTableView.superview convertRect:self.cartTableView.frame toView:self.view];
        continuitySnapshot.userInteractionEnabled = NO;
        [self.view insertSubview:continuitySnapshot aboveSubview:self.cartTableView];
    }
    [UIView performWithoutAnimation:^{
        [self.cartTableView reloadData];
        [self.cartTableView layoutIfNeeded];
    }];
    if (!continuitySnapshot) {
        startTransfer();
        return;
    }
    [UIView animateWithDuration:0.18
                     animations:^{
        continuitySnapshot.alpha = 0.0;
        continuitySnapshot.transform = CGAffineTransformMakeTranslation(0.0, -4.0);
    } completion:^(__unused BOOL finished) {
        [continuitySnapshot removeFromSuperview];
        startTransfer();
    }];
}

- (void)pp_finishSuccessfulSavedForLaterRemovalForItemID:(NSString *)itemID
                                            oldIndexPath:(NSIndexPath *)oldIndexPath
                                           oldSavedCount:(NSInteger)oldSavedCount
{
    NSInteger newSavedCount = [self pp_savedForLaterItems].count;

    if ([self pp_savedForLaterGridMode] && self.savedForLaterExpanded) {
        self.pendingSavedForLaterItemID = nil;
        self.pendingSavedForLaterOperation = nil;
        self.completedSavedForLaterItemID = nil;
        self.savedForLaterExpanded = newSavedCount > 0;
        if (newSavedCount > 0) {
            [self pp_configureSavedForLaterGridCell:[self pp_savedForLaterGridCell] completion:^{
                [self pp_remeasureCartRows];
                self.isPerformingTableMutation = NO;
                [self pp_updateSavedForLaterFooter];
                [self pp_applyEmptyStateIfNeeded];
            }];
        } else {
            NSIndexPath *dockPath = [NSIndexPath indexPathForRow:[self pp_savedForLaterDockRowIndex] inSection:0];
            NSIndexPath *gridPath = [NSIndexPath indexPathForRow:[self pp_savedForLaterDockRowIndex] + 1 inSection:0];
            NSInteger displayedRows = [self.cartTableView numberOfSections] > 0
                ? [self.cartTableView numberOfRowsInSection:0]
                : 0;
            NSInteger expectedRows = [self tableView:self.cartTableView numberOfRowsInSection:0];
            BOOL canBatchDelete = self.cartTableView.window != nil &&
                !self.cartTableView.hasUncommittedUpdates &&
                [self.cartTableView numberOfSections] > 0 &&
                dockPath.row >= 0 &&
                gridPath.row < displayedRows &&
                (displayedRows - 2 == expectedRows);
            void (^finishRemoval)(void) = ^{
                self.isPerformingTableMutation = NO;
                [self pp_updateSavedForLaterFooter];
                [self pp_applyEmptyStateIfNeeded];
            };
            if (canBatchDelete) {
                [self.cartTableView performBatchUpdates:^{
                    [self.cartTableView deleteRowsAtIndexPaths:@[dockPath, gridPath] withRowAnimation:UITableViewRowAnimationNone];
                } completion:^(__unused BOOL finished) {
                    finishRemoval();
                }];
            } else {
                [self pp_reconcileCartTableWithoutBatchWithCompletion:finishRemoval];
            }
        }
        return;
    }

    NSMutableArray<NSIndexPath *> *deleteIndexPaths = [NSMutableArray array];
    NSIndexPath *dockIndexPath = [NSIndexPath indexPathForRow:[self pp_savedForLaterDockRowIndex] inSection:0];
    if (oldIndexPath) {
        [deleteIndexPaths addObject:oldIndexPath];
    }
    if (newSavedCount == 0 && oldSavedCount > 0) {
        [deleteIndexPaths insertObject:dockIndexPath atIndex:0];
    }

    self.pendingSavedForLaterItemID = nil;
    self.pendingSavedForLaterOperation = nil;
    self.completedSavedForLaterItemID = nil;

    if (deleteIndexPaths.count == 0 || !self.savedForLaterExpanded) {
        self.isPerformingTableMutation = NO;
        self.savedForLaterExpanded = newSavedCount > 0 ? self.savedForLaterExpanded : NO;
        [self.cartTableView reloadData];
        [self pp_updateSavedForLaterFooter];
        [self pp_applyEmptyStateIfNeeded];
        return;
    }

    [self.cartTableView performBatchUpdates:^{
        if (newSavedCount == 0) {
            self.savedForLaterExpanded = NO;
        }
        [self.cartTableView deleteRowsAtIndexPaths:deleteIndexPaths
                                  withRowAnimation:UITableViewRowAnimationTop];
    } completion:^(__unused BOOL finished) {
        self.isPerformingTableMutation = NO;
        [self pp_updateSavedForLaterFooter];
        [self pp_applyEmptyStateIfNeeded];
    }];
}

- (void)pp_removeSavedForLaterItem:(CartItem *)item showLoading:(BOOL)showLoading
{
    if (!item || item.itemID.length == 0) {
        [PPHUD showError:kLang(@"SomethingWentWrong")];
        return;
    }

    NSIndexPath *oldIndexPath = [self pp_indexPathForSavedForLaterItemID:item.itemID];
    NSInteger oldSavedCount = [self pp_savedForLaterItems].count;
    if (showLoading && (![self.pendingSavedForLaterItemID isEqualToString:item.itemID] ||
                        ![self.pendingSavedForLaterOperation isEqualToString:@"remove"])) {
        [self pp_setSavedForLaterPendingItemID:item.itemID operation:@"confirmRemove"];
    }

    self.isPerformingTableMutation = YES;
    __weak typeof(self) weakSelf = self;
    [[PPSaveForLaterManager sharedManager] removeItem:item completion:^(NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { return; }

        if (error) {
            strongSelf.isPerformingTableMutation = NO;
            [strongSelf pp_clearSavedForLaterPendingStateAndReload];
            [PPHUD showError:showLoading ? kLang(@"saved_for_later_unsave_failed") : kLang(@"saved_for_later_move_partial_error")];
            return;
        }

        if (showLoading) {
            [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventCartItemRemoved];
        }
        if (showLoading) {
            [PPHUD showSuccess:kLang(@"saved_for_later_unsave_success")];
        }
        [strongSelf pp_finishSuccessfulSavedForLaterRemovalForItemID:item.itemID
                                                        oldIndexPath:oldIndexPath
                                                       oldSavedCount:oldSavedCount];
    }];
}

- (void)pp_confirmRemoveSavedForLaterItem:(CartItem *)item
{
    if (self.isPerformingTableMutation || self.pendingSavedForLaterItemID.length > 0) {
        return;
    }
    if (!item || item.itemID.length == 0) {
        [PPHUD showError:kLang(@"SomethingWentWrong")];
        return;
    }

    [self pp_setSavedForLaterPendingItemID:item.itemID operation:@"remove"];
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showConfirmationIn:self
                                title:kLang(@"saved_for_later_unsave_confirm_title")
                             subtitle:kLang(@"saved_for_later_unsave_confirm_message")
                        confirmButton:kLang(@"saved_for_later_unsave_confirm_action")
                         cancelButton:kLang(@"cancel")
                                 icon:[UIImage systemImageNamed:@"bookmark.slash"]
                         confirmBlock:^(NSString * _Nullable text, BOOL didConfirm) {
        (void)text;
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { return; }
        if (!didConfirm) {
            [strongSelf pp_clearSavedForLaterPendingStateAndReload];
            return;
        }
        [strongSelf pp_removeSavedForLaterItem:item showLoading:YES];
    } cancelBlock:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) {
            [strongSelf pp_clearSavedForLaterPendingStateAndReload];
        }
    }];
}

- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item
{
    if (!item || item.itemID.length == 0 ||
        self.isPerformingTableMutation || self.pendingSavedForLaterItemID.length > 0) {
        return;
    }

    [PPHUD dismiss];

    // Capture the resting card before its CTA changes to a progress indicator.
    // The snapshot is not presented yet; its frame is re-anchored after sync so
    // scrolling during the network wait cannot produce a stale flight origin.
    UIView *sourceView = [self pp_savedForLaterSourceViewForItem:item];
    __block UIView *transferSnapshot = [self pp_snapshotForSourceView:sourceView];
    [self pp_setSavedForLaterPendingItemID:item.itemID operation:@"move"];
    self.savedMoveFeedbackGenerator = [[UINotificationFeedbackGenerator alloc] init];
    [self.savedMoveFeedbackGenerator prepare];

    __weak typeof(self) weakSelf = self;
    [self pp_resolveCartItemForMoveToCart:item
                                completion:^(CartItem * _Nullable resolvedItem,
                                             BOOL isOutOfStock) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) { return; }

            if (!resolvedItem) {
                strongSelf.savedMoveFeedbackGenerator = nil;
                [strongSelf pp_clearSavedForLaterPendingStateAndReload];
                [strongSelf pp_updateSavedForLaterFooter];
                [PPHUD showError:kLang(isOutOfStock ? @"Out of stock" : @"checkout_store_stock_refresh_required")];
                [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
                return;
            }

            // Resolve the pre-add line identity immediately before CartManager's
            // confirmed add, preserving variant/quantity merge semantics. Freeze the
            // table's data-source snapshots so scrolling/layout during async sync never
            // observes a half-mutated cart/saved row count before reconciliation.
            NSInteger oldCartCount = [strongSelf pp_cartItemsCount];
            NSInteger oldCartRow = [strongSelf pp_cartRowForItem:resolvedItem];
            strongSelf.frozenCartItemsDuringSavedMove = [[CartManager sharedManager].cartItems copy] ?: @[];
            strongSelf.frozenSavedItemsDuringSavedMove = [[strongSelf pp_savedForLaterItems] copy] ?: @[];
            NSUInteger previousSkipCount = strongSelf.pendingQuantitySyncReloadSkips;
            strongSelf.pendingQuantitySyncReloadSkips = MIN(previousSkipCount + 2, 8);

            [[CartManager sharedManager] addItemAndWaitForSync:resolvedItem
                                       presentingViewController:strongSelf
                                                    completion:^(BOOL success, BOOL didCancel) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) operationSelf = weakSelf;
                    if (!success) {
                        if (!operationSelf) { return; }
                        [operationSelf pp_clearFrozenSavedMoveSnapshots];
                        operationSelf.pendingQuantitySyncReloadSkips = previousSkipCount;
                        operationSelf.savedMoveFeedbackGenerator = nil;
                        [operationSelf pp_clearSavedForLaterPendingStateAndReload];
                        [operationSelf pp_updateSavedForLaterFooter];
                        if (![operationSelf pp_cartTableRowCountMatchesDataSource]) {
                            [operationSelf.cartTableView reloadData];
                        }
                        if (!didCancel) {
                            [PPHUD showError:kLang(@"SomethingWentWrong")];
                            [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
                        }
                        return;
                    }

                    if (!operationSelf) {
                        // The cart write is confirmed. Finish the saved-library
                        // half even if the user dismissed this cart controller.
                        [[PPSaveForLaterManager sharedManager] removeItem:item completion:nil];
                        return;
                    }

                    operationSelf.pendingQuantitySyncReloadSkips = previousSkipCount;
                    NSIndexPath *sourceIndexPath =
                        [operationSelf pp_indexPathForSavedForLaterItemID:item.itemID];
                    UIView *currentSourceView =
                        [operationSelf pp_savedForLaterSourceViewForItem:item];
                    if (transferSnapshot && currentSourceView.window && currentSourceView.superview) {
                        transferSnapshot.frame =
                            [currentSourceView.superview convertRect:currentSourceView.frame
                                                              toView:operationSelf.view];
                    } else if (transferSnapshot) {
                        // The user may scroll the source cell out of view while
                        // Firestore is syncing. Keep the original tap-time frame
                        // so the confirmed transfer still has a truthful origin.
                        NSLog(@"[SavedForLater] Source cell reused during sync; preserving captured flight origin");
                    }

                    [[PPSaveForLaterManager sharedManager] removeItem:item
                                                            completion:^(NSError * _Nullable error) {
                        __strong typeof(weakSelf) innerSelf = weakSelf;
                        if (!innerSelf) { return; }

                        if (error) {
                            [innerSelf pp_presentPartialSavedMoveForItem:resolvedItem
                                                        sourceIndexPath:sourceIndexPath
                                                         sourceSnapshot:transferSnapshot
                                                            oldCartCount:oldCartCount
                                                              oldCartRow:oldCartRow];
                            return;
                        }

                        [innerSelf pp_presentSuccessfulSavedMoveForItem:resolvedItem
                                                        sourceIndexPath:sourceIndexPath
                                                         sourceSnapshot:transferSnapshot
                                                            oldCartCount:oldCartCount
                                                              oldCartRow:oldCartRow];
                    }];
                });
            }];
        });
    }];
}

- (void)pp_moveCartItemToSavedForLater:(CartItem *)item
{
    if (!item || item.itemID.length == 0) {
        return;
    }
    if (self.isPerformingTableMutation || self.pendingSavedForLaterItemID.length > 0) {
        return;
    }
    if (CartManager.sharedManager.isLocked || [CartManager.sharedManager isSyncPendingForItem:item]) {
        [PPHUD showInfo:kLang(@"cart_quantity_syncing")];
        return;
    }

    NSInteger targetRow = [self pp_cartRowForItem:item];
    if (targetRow == NSNotFound) {
        targetRow = [self pp_cartRowForItemID:item.itemID];
    }
    NSInteger oldCartCount = [CartManager sharedManager].cartItems.count;
    if (targetRow == NSNotFound || targetRow >= oldCartCount) {
        return;
    }

    self.isPerformingTableMutation = YES;
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:targetRow inSection:0];
    UIView *transferSnapshot = [self pp_snapshotForSourceView:[self.cartTableView cellForRowAtIndexPath:indexPath]];

    // 1. Remove item from Cart first so a blocked/stale removal never duplicates into Saved for Later
    [[CartManager sharedManager] removeItem:item];
    NSInteger newCartCount = [CartManager sharedManager].cartItems.count;
    if (oldCartCount - newCartCount != 1) {
        [transferSnapshot removeFromSuperview];
        self.isPerformingTableMutation = NO;
        [self.cartTableView reloadData];
        [self updateTotalLabel];
        [self pp_updateSavedForLaterFooter];
        [self pp_applyEmptyStateIfNeeded];
        return;
    }

    // 2. Save item to Saved for Later and persist
    [[PPSaveForLaterManager sharedManager] saveItemForLater:item];
    [[CartManager sharedManager] saveCart];

    // 3. Tactile haptic & sound feedback
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventCartItemRemoved];
    UINotificationFeedbackGenerator *feedback = [[UINotificationFeedbackGenerator alloc] init];
    [feedback prepare];
    [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];

    // 4. Update UI with animated transition (fall back safely if row counts drifted)
    __weak typeof(self) weakSelf = self;
    void (^finishMove)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.isPerformingTableMutation = NO;
        [self updateTotalLabel];
        [self pp_notifyCartBadgeAndCollections];
        [self pp_updateSavedForLaterFooter];
        [self pp_applyEmptyStateIfNeeded];
        [PPHUD showSuccess:kLang(@"saved_for_later_added_toast")];
    };

    // Model membership is authoritative; animate only after reconciliation.
    self.cartTableView.userInteractionEnabled = NO;
    [UIView performWithoutAnimation:^{
        [self.cartTableView reloadData];
        [self pp_updateSavedForLaterFooter];
        [self.cartTableView layoutIfNeeded];
    }];
    UIView *destination = self.savedForLaterExpanded ? [self pp_savedForLaterSourceViewForItem:item] : self.savedForLaterFooterPillButton;
    CGRect destinationFrame = destination.window ? [destination convertRect:destination.bounds toView:self.view] : CGRectZero;
    [self pp_animateTransferSnapshot:transferSnapshot toTargetFrame:destinationFrame completion:^{
        self.cartTableView.userInteractionEnabled = YES;
        finishMove();
    }];
}

- (void)pp_registerStockNotificationForSavedItem:(CartItem *)item
{
    if (!item || item.itemID.length == 0) {
        [self pp_clearSavedForLaterPendingStateAndReload];
        [PPHUD showError:kLang(@"SomethingWentWrong")];
        return;
    }

    if (self.pendingSavedForLaterItemID.length > 0) return;
    [self pp_setSavedForLaterPendingItemID:item.itemID operation:@"notify"];
    __weak typeof(self) weakSelf = self;
    [self pp_resolveCartItemForMoveToCart:item completion:^(CartItem *resolved, BOOL unavailable) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (!unavailable) {
            [self pp_clearSavedForLaterPendingStateAndReload];
            [self pp_updateSavedForLaterFooter];
            if (resolved) [PPHUD showSuccess:kLang(@"stock_notify_already_available")];
            else [PPHUD showError:kLang(@"checkout_store_stock_refresh_required")];
            return;
        }
        [self pp_submitSavedStockNotification:item];
    }];
}

- (void)pp_submitSavedStockNotification:(CartItem *)item
{
    FIRHTTPSCallable *callable = [[FIRFunctions functionsForRegion:@"us-central1"]
                                  HTTPSCallableWithName:@"registerStockNotificationRequest"];
    callable.timeoutInterval = 30.0;

    NSDictionary *payload = @{
        @"itemId": item.itemID ?: @"",
        @"source": @"ios_saved_for_later_inline_cart",
        @"locale": [Language isRTL] ? @"ar" : @"en"
    };

    __weak typeof(self) weakSelf = self;
    [callable callWithObject:payload completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) { return; }

            if (error) {
                [strongSelf pp_clearSavedForLaterPendingStateAndReload];
                [strongSelf pp_updateSavedForLaterFooter];
                [PPHUD showError:kLang(@"stock_notify_failed")];
                [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
                UINotificationFeedbackGenerator *notification = [[UINotificationFeedbackGenerator alloc] init];
                [notification notificationOccurred:UINotificationFeedbackTypeError];
                return;
            }

            NSDictionary *response = [result.data isKindOfClass:NSDictionary.class] ? result.data : @{};
            NSString *status = [response[@"status"] isKindOfClass:NSString.class] ? response[@"status"] : @"";
            if ([status isEqualToString:@"already_available"]) {
                // The notification endpoint checks raw catalogue quantity, not the
                // selected store's effective availability. Reconcile before feedback.
                [strongSelf pp_resolveCartItemForMoveToCart:item completion:^(CartItem *resolved, BOOL unavailable) {
                    [strongSelf pp_clearSavedForLaterPendingStateAndReload];
                    [strongSelf pp_updateSavedForLaterFooter];
                    if (resolved) [PPHUD showSuccess:kLang(@"stock_notify_already_available")];
                    else [PPHUD showError:kLang(unavailable ? @"saved_stock_alert_not_available_here" : @"checkout_store_stock_refresh_required")];
                }];
                return;
            }
            [strongSelf pp_clearSavedForLaterPendingStateAndReload];
            if (![status isEqualToString:@"registered"] && ![status isEqualToString:@"already_registered"]) {
                [PPHUD showError:kLang(@"stock_notify_failed")];
                return;
            }
            [strongSelf pp_updateSavedForLaterFooter];
            [PPHUD showSuccess:kLang(@"stock_notify_success")];
            UINotificationFeedbackGenerator *notification = [[UINotificationFeedbackGenerator alloc] init];
            [notification notificationOccurred:UINotificationFeedbackTypeSuccess];
        });
    }];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    (void)section;
    NSInteger rows = [self pp_cartItemsCount];
    if ([self pp_shouldShowSavedForLaterInlineRows]) {
        rows += [self pp_savedForLaterInlineRowCount];
    }
    return rows;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {

    if ([self pp_isSavedForLaterDockIndexPath:indexPath]) {
        PPSavedForLaterDockTableCell *dockCell =
        [tableView dequeueReusableCellWithIdentifier:kPPCartSavedDockCellIdentifier
                                        forIndexPath:indexPath];
        [dockCell configureWithSavedCount:[self pp_savedForLaterItems].count
                                  expanded:self.savedForLaterExpanded];
        BOOL hasActiveCartBoundary = [self pp_cartItemsCount] > 0;
        dockCell.boundaryLineView.hidden = !hasActiveCartBoundary;
        dockCell.boundaryAccentView.hidden = !hasActiveCartBoundary;
        dockCell.boundaryTopConstraint.constant = hasActiveCartBoundary ? 8.0 : 4.0;
        dockCell.dockTopConstraint.constant = hasActiveCartBoundary ? 20.0 : 4.0;
        dockCell.dockBottomConstraint.constant = -4.0;
        dockCell.layer.masksToBounds = NO;
        dockCell.clipsToBounds = NO;
        return dockCell;
    }

    if ([self pp_isSavedForLaterGridIndexPath:indexPath]) {
        PPSavedForLaterGridTableCell *gridCell =
        [tableView dequeueReusableCellWithIdentifier:kPPCartSavedGridCellIdentifier
                                        forIndexPath:indexPath];
        [self pp_configureSavedForLaterGridCell:gridCell];
        gridCell.layer.masksToBounds = NO;
        gridCell.clipsToBounds = NO;
        return gridCell;
    }

    PPCartTableCell *cell = [tableView dequeueReusableCellWithIdentifier:kPPCartTableCellIdentifier];
    if (!cell) {
        cell = [[PPCartTableCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:kPPCartTableCellIdentifier];
    }

    CartItem *savedItem = [self pp_savedForLaterItemAtIndexPath:indexPath];
    if (savedItem) {
        [self pp_configureSavedCartCell:cell item:savedItem];
        cell.layer.masksToBounds = NO;
        cell.clipsToBounds = NO;
        return cell;
    }

    NSArray<CartItem *> *items = [self pp_displayedCartItems];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)items.count) {
        return cell;
    }
    CartItem *item = items[indexPath.row];
    [self pp_configureActiveCartCell:cell item:item];

    cell.layer.masksToBounds = NO;
    cell.clipsToBounds = NO;
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    (void)tableView;
    if ([self pp_isSavedForLaterDockIndexPath:indexPath]) {
        BOOL isAccessibilitySize =
        UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
        BOOL hasActiveCartBoundary = [self pp_cartItemsCount] > 0;
        if (!hasActiveCartBoundary) {
            return isAccessibilitySize ? 92.0 : 72.0;
        }
        return isAccessibilitySize ? 108.0 : 88.0;
    }

    if ([self pp_isSavedForLaterGridIndexPath:indexPath]) {
        BOOL isAccessibilitySize =
        UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
        CGFloat tableWidth = CGRectGetWidth(tableView.bounds);
        if (tableWidth <= 0.0) {
            tableWidth = CGRectGetWidth(UIScreen.mainScreen.bounds);
        }
        return [PPSavedForLaterGridTableCell heightForWidth:tableWidth
                                                    items:[self pp_savedForLaterItems]
                                            accessibility:isAccessibilitySize];
    }

    if ([self pp_savedForLaterItemAtIndexPath:indexPath]) {
        BOOL isAccessibilitySize =
        UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
        return isAccessibilitySize ? 220.0 : 146.0;
    }

    BOOL isAccessibilitySize =
    UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
    return isAccessibilitySize ? 260.0 : 220.0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    (void)tableView;
    if ([self pp_isSavedForLaterDockIndexPath:indexPath]) {
        return UITableViewAutomaticDimension;
    }

    if ([self pp_isSavedForLaterGridIndexPath:indexPath]) {
        BOOL isAccessibilitySize =
        UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
        CGFloat tableWidth = CGRectGetWidth(tableView.bounds);
        if (tableWidth <= 0.0) {
            tableWidth = CGRectGetWidth(UIScreen.mainScreen.bounds);
        }
        return [PPSavedForLaterGridTableCell heightForWidth:tableWidth
                                                    items:[self pp_savedForLaterItems]
                                            accessibility:isAccessibilitySize];
    }

    return UITableViewAutomaticDimension;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self pp_isSavedForLaterDockIndexPath:indexPath]) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        [self pp_setSavedForLaterExpanded:!self.savedForLaterExpanded
                                  animated:YES
                                sourceView:cell];
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    (void)scrollView;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath
{
    (void)tableView;
    if (self.isPerformingTableMutation || [self pp_isSavedForLaterMoveInProgress]) return NO;
    if (![self pp_isCartItemIndexPath:indexPath]) return NO;
    CartManager *manager = CartManager.sharedManager;
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)manager.cartItems.count) return NO;
    return !manager.isLocked && ![manager isSyncPendingForItem:manager.cartItems[indexPath.row]];
}

// Enable swipe-to-delete (SAFE)
- (void)tableView:(UITableView *)tableView
commitEditingStyle:(UITableViewCellEditingStyle)style
forRowAtIndexPath:(NSIndexPath *)indexPath {

    if (style != UITableViewCellEditingStyleDelete) return;
    if (![self pp_isCartItemIndexPath:indexPath]) return;
    [self pp_removeItemAtIndexPath:indexPath];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView
trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (![self tableView:tableView canEditRowAtIndexPath:indexPath]) return nil;
    NSArray<CartItem *> *snapshotItems = [CartManager sharedManager].cartItems;
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)snapshotItems.count) return nil;
    CartItem *targetItem = snapshotItems[indexPath.row];

    __weak typeof(self) weakSelf = self;
    UIContextualAction *removeAction =
    [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                            title:kLang(@"cart_swipe_remove")
                                          handler:^(__unused UIContextualAction * _Nonnull action,
                                                    __unused UIView * _Nonnull sourceView,
                                                    void (^ _Nonnull completionHandler)(BOOL)) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { completionHandler(NO); return; }
        NSInteger liveRow = [strongSelf pp_cartRowForItem:targetItem];
        if (liveRow != NSNotFound && liveRow < (NSInteger)CartManager.sharedManager.cartItems.count) {
            [strongSelf pp_removeItemAtIndexPath:[NSIndexPath indexPathForRow:liveRow inSection:0]];
            completionHandler(YES);
        } else {
            completionHandler(NO);
        }
    }];

    if (@available(iOS 13.0, *)) {
        removeAction.image = [UIImage systemImageNamed:@"trash.fill"];
    }
    removeAction.backgroundColor = [UIColor systemRedColor];

    UIContextualAction *saveAction =
    [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                            title:kLang(@"cart_cell_save_for_later")
                                          handler:^(__unused UIContextualAction * _Nonnull action,
                                                    __unused UIView * _Nonnull sourceView,
                                                    void (^ _Nonnull completionHandler)(BOOL)) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { completionHandler(NO); return; }
        NSInteger liveRow = [strongSelf pp_cartRowForItem:targetItem];
        NSArray<CartItem *> *items = [CartManager sharedManager].cartItems;
        if (liveRow != NSNotFound && liveRow < (NSInteger)items.count) {
            [strongSelf pp_moveCartItemToSavedForLater:items[liveRow]];
            completionHandler(YES);
        } else {
            completionHandler(NO);
        }
    }];

    if (@available(iOS 13.0, *)) {
        saveAction.image = [UIImage systemImageNamed:@"bookmark.fill"];
    }
    saveAction.backgroundColor = AppPrimaryClr ?: [UIColor systemOrangeColor];

    UISwipeActionsConfiguration *config =
    [UISwipeActionsConfiguration configurationWithActions:@[removeAction, saveAction]];
    config.performsFirstActionWithFullSwipe = NO;
    return config;
}

- (NSString *)tableView:(UITableView *)tableView
titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath
{
    (void)tableView;
    if (![self pp_isCartItemIndexPath:indexPath]) {
        return nil;
    }
    return kLang(@"cart_swipe_remove");
}
- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell
forRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;

    cell.layer.mask = nil;
    cell.contentView.layer.mask = nil;

    if (self.savedForLaterRevealInProgress &&
        !UIAccessibilityIsReduceMotionEnabled() &&
        [self pp_savedForLaterItemAtIndexPath:indexPath]) {
        NSInteger savedOffset = MAX(0, indexPath.row - [self pp_savedForLaterDockRowIndex] - 1);
        CGFloat offset = MIN(34.0, 18.0 + (savedOffset * 4.0));
        cell.alpha = 0.0;
        cell.transform = CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, -offset),
                                                 CGAffineTransformMakeScale(0.974, 0.974));
        return;
    }

    cell.alpha = 1.0;
    cell.transform = CGAffineTransformIdentity;
}

- (void)pp_updateSavedForLaterFooter
{
    if ([self.pendingSavedForLaterOperation isEqualToString:@"move"]) {
        // PPSaveForLaterManager posts this notification as soon as the remote
        // removal commits. The move coordinator owns the matching table/grid
        // batch; reloading here would apply the same cart delta twice and can
        // recycle product-image cells before the transfer animation lands.
        return;
    }

    NSArray *saved = [self pp_savedForLaterItems];
    if (saved.count == 0) {
        self.savedForLaterFooterPillButton = nil;
        if (self.isPerformingTableMutation) {
            self.cartTableView.tableFooterView = nil;
            return;
        }
        BOOL wasExpanded = self.savedForLaterExpanded;
        self.savedForLaterExpanded = NO;
        self.savedForLaterRetainsEmptyDockDuringTransition = NO;
        self.savedForLaterRevealInProgress = NO;
        self.pendingSavedForLaterItemID = nil;
        self.pendingSavedForLaterOperation = nil;
        self.completedSavedForLaterItemID = nil;
        self.cartTableView.tableFooterView = nil;
        if (wasExpanded && !self.isPerformingTableMutation) {
            [self.cartTableView reloadData];
        }
        return;
    }

    if (self.savedForLaterExpanded) {
        self.savedForLaterFooterPillButton = nil;
        self.cartTableView.tableFooterView = nil;
        if (!self.isPerformingTableMutation) {
            NSInteger expectedRows = [self pp_cartItemsCount] + [self pp_savedForLaterInlineRowCount];
            NSInteger displayedRows = [self.cartTableView numberOfSections] > 0
                ? [self.cartTableView numberOfRowsInSection:0]
                : 0;
            if (displayedRows != expectedRows) {
                [UIView performWithoutAnimation:^{
                    [self.cartTableView reloadData];
                    [self.cartTableView layoutIfNeeded];
                }];
            } else {
                NSIndexPath *dockIndexPath =
                [NSIndexPath indexPathForRow:[self pp_savedForLaterDockRowIndex] inSection:0];
                PPSavedForLaterDockTableCell *dockCell =
                (PPSavedForLaterDockTableCell *)[self.cartTableView cellForRowAtIndexPath:dockIndexPath];
                if ([dockCell isKindOfClass:PPSavedForLaterDockTableCell.class]) {
                    [dockCell configureWithSavedCount:saved.count expanded:YES];
                }
                if ([self pp_savedForLaterGridMode]) {
                    [self pp_configureSavedForLaterGridCell:[self pp_savedForLaterGridCell]];
                }
                [self pp_refreshSavedAvailability];
            }
        }
        return;
    }

    BOOL hadFooter = self.cartTableView.tableFooterView != nil;
    BOOL isAccessibilitySize = UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
    CGFloat tableWidth = CGRectGetWidth(self.cartTableView.bounds);
    if (tableWidth < 1.0) {
        tableWidth = CGRectGetWidth(self.view.bounds);
    }
    if (tableWidth < 1.0) {
        tableWidth = CGRectGetWidth(UIScreen.mainScreen.bounds);
    }
    BOOL hasActiveCartBoundary = [self pp_cartItemsCount] > 0;
    CGFloat iconSize = isAccessibilitySize ? 40.0 : 36.0;
    CGFloat chevronSize = isAccessibilitySize ? 30.0 : 28.0;
    CGFloat cornerRadius = 18.0;
    UIColor *accentColor = PPSavedForLaterDeferredAccentColor();
    UIColor *primaryTextColor = AppPrimaryTextClr ?: UIColor.labelColor;
    NSString *countText = [NSString stringWithFormat:kLang(@"saved_for_later_count_format"), (long)saved.count];

    UIView *footerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableWidth, 0)];
    footerView.backgroundColor = UIColor.clearColor;
    footerView.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;

    UIView *boundaryLineView = [[UIView alloc] init];
    boundaryLineView.translatesAutoresizingMaskIntoConstraints = NO;
    boundaryLineView.userInteractionEnabled = NO;
    boundaryLineView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark)
            ? [UIColor colorWithWhite:1.0 alpha:0.22]
            : [UIColor colorWithWhite:0.0 alpha:0.16];
    }];
    boundaryLineView.hidden = !hasActiveCartBoundary;
    [footerView addSubview:boundaryLineView];

    UIView *boundaryAccentView = [[UIView alloc] init];
    boundaryAccentView.translatesAutoresizingMaskIntoConstraints = NO;
    boundaryAccentView.userInteractionEnabled = NO;
    boundaryAccentView.backgroundColor = [accentColor colorWithAlphaComponent:0.85];
    boundaryAccentView.layer.cornerRadius = 1.25;
    boundaryAccentView.hidden = !hasActiveCartBoundary;
    [footerView addSubview:boundaryAccentView];

    UIButton *pillButton = [UIButton buttonWithType:UIButtonTypeCustom];
    pillButton.translatesAutoresizingMaskIntoConstraints = NO;
    pillButton.backgroundColor = UIColor.clearColor;
    pillButton.layer.cornerRadius = cornerRadius;
    pillButton.layer.masksToBounds = NO;
    pillButton.exclusiveTouch = YES;
    pillButton.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    pillButton.accessibilityLabel = kLang(@"saved_for_later");
    pillButton.accessibilityValue = countText;
    pillButton.accessibilityHint = kLang(@"saved_for_later_open_hint");
    pillButton.accessibilityTraits = UIAccessibilityTraitButton;
    [pillButton pp_setShadowColor:UIColor.blackColor];
    pillButton.layer.shadowOpacity = 0.0;
    pillButton.layer.shadowRadius = 0.0;
    pillButton.layer.shadowOffset = CGSizeZero;
    if (@available(iOS 13.0, *)) {
        pillButton.layer.cornerCurve = kCACornerCurveContinuous;
    }
    if (@available(iOS 13.4, *)) {
        pillButton.pointerInteractionEnabled = YES;
    }

    UIVisualEffectView *materialView = [[UIVisualEffectView alloc] initWithEffect:nil];
    materialView.backgroundColor = AppForgroundColr;
    materialView.translatesAutoresizingMaskIntoConstraints = NO;
    materialView.userInteractionEnabled = NO;
    materialView.clipsToBounds = YES;
    materialView.layer.cornerRadius = cornerRadius;
    materialView.layer.borderWidth = 1.0 / MAX(self.traitCollection.displayScale, 1.0);
    UIColor *borderColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return [accentColor colorWithAlphaComponent:0.25];
    }];
    [materialView pp_setBorderColor:[borderColor resolvedColorWithTraitCollection:self.traitCollection]];
    if (@available(iOS 13.0, *)) {
        materialView.layer.cornerCurve = kCACornerCurveContinuous;
    }
    [pillButton addSubview:materialView];

    UIView *tintView = [[UIView alloc] init];
    tintView.translatesAutoresizingMaskIntoConstraints = NO;
    tintView.userInteractionEnabled = NO;
    tintView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [accentColor colorWithAlphaComponent:0.08];
        }
        return [accentColor colorWithAlphaComponent:0.045];
    }];
    [materialView.contentView addSubview:tintView];

    UIView *accentLine = [[UIView alloc] init];
    accentLine.translatesAutoresizingMaskIntoConstraints = NO;
    accentLine.userInteractionEnabled = NO;
    accentLine.backgroundColor = [accentColor colorWithAlphaComponent:0.92];
    accentLine.layer.cornerRadius = 1.5;
    [materialView.contentView addSubview:accentLine];

    UIView *iconContainer = [[UIView alloc] init];
    iconContainer.translatesAutoresizingMaskIntoConstraints = NO;
    iconContainer.userInteractionEnabled = NO;
    iconContainer.backgroundColor = [accentColor colorWithAlphaComponent:(self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.20 : 0.12];
    iconContainer.layer.cornerRadius = 12.0;
    iconContainer.layer.borderWidth = 0;
    [iconContainer pp_setBorderColor:[accentColor colorWithAlphaComponent:0.18]];
    [materialView.contentView addSubview:iconContainer];

    UIImage *bookmarkIcon = [UIImage pp_symbolNamed:@"bookmark.fill"
                                          pointSize:17
                                             weight:UIImageSymbolWeightSemibold
                                              scale:UIImageSymbolScaleMedium
                                            palette:@[accentColor, accentColor]
                                       makeTemplate:YES];
    UIImageView *iconView = [[UIImageView alloc] initWithImage:bookmarkIcon];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = accentColor;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconContainer addSubview:iconView];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.textColor = primaryTextColor;
    titleLabel.font = PPCartScaledFont(@"Beiruti-Bold", isAccessibilitySize ? 17.0 : 19.0, UIFontWeightBold, UIFontTextStyleSubheadline);
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.adjustsFontSizeToFitWidth = YES;
    titleLabel.minimumScaleFactor = 0.82;
    titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    titleLabel.numberOfLines = 1;
    titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    titleLabel.text = kLang(@"saved_for_later");
    [titleLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh
                                                forAxis:UILayoutConstraintAxisHorizontal];
    [titleLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [titleLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [materialView.contentView addSubview:titleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.text = kLang(@"saved_for_later_open_hint");
    subtitleLabel.textColor = UIColor.secondaryLabelColor;
    subtitleLabel.font = PPCartScaledFont(@"Beiruti-Medium", isAccessibilitySize ? 12.6 : 12.0, UIFontWeightMedium, UIFontTextStyleFootnote);
    subtitleLabel.adjustsFontForContentSizeCategory = YES;
    subtitleLabel.adjustsFontSizeToFitWidth = YES;
    subtitleLabel.minimumScaleFactor = 0.78;
    subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    subtitleLabel.numberOfLines = 2;
    subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [subtitleLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [subtitleLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [materialView.contentView addSubview:subtitleLabel];

    PPInsetLabel *countBadge = [[PPInsetLabel alloc] init];
    countBadge.translatesAutoresizingMaskIntoConstraints = NO;
    countBadge.text = countText;
    countBadge.textInsets = UIEdgeInsetsMake(4.0, 10.0, 4.0, 10.0);
    countBadge.font = PPCartScaledFont(@"Beiruti-Bold", 12.2, UIFontWeightSemibold, UIFontTextStyleCaption1);
    countBadge.adjustsFontForContentSizeCategory = YES;
    countBadge.textColor = accentColor;
    countBadge.textAlignment = NSTextAlignmentCenter;
    countBadge.numberOfLines = 1;
    countBadge.adjustsFontSizeToFitWidth = YES;
    countBadge.minimumScaleFactor = 0.76;
    countBadge.backgroundColor = [accentColor colorWithAlphaComponent:(self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.18 : 0.10];
    countBadge.layer.cornerRadius = 9.0;
    countBadge.layer.masksToBounds = YES;
    countBadge.layer.borderWidth = 0;
    [countBadge pp_setBorderColor:[accentColor colorWithAlphaComponent:0.18]];
    [countBadge setContentHuggingPriority:UILayoutPriorityRequired
                                  forAxis:UILayoutConstraintAxisHorizontal];
    [countBadge setContentCompressionResistancePriority:UILayoutPriorityRequired
                                                forAxis:UILayoutConstraintAxisHorizontal];
    [countBadge setContentHuggingPriority:UILayoutPriorityRequired
                                  forAxis:UILayoutConstraintAxisVertical];
    [countBadge setContentCompressionResistancePriority:UILayoutPriorityRequired
                                                forAxis:UILayoutConstraintAxisVertical];
    [materialView.contentView addSubview:countBadge];

    UIView *chevronContainer = [[UIView alloc] init];
    chevronContainer.translatesAutoresizingMaskIntoConstraints = NO;
    chevronContainer.userInteractionEnabled = NO;
    chevronContainer.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:(self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) ? 0.12 : 0.055];
    chevronContainer.layer.cornerRadius = chevronSize * 0.5;
    [materialView.contentView addSubview:chevronContainer];

    NSString *chevronName = Language.isRTL ? @"chevron.left" : @"chevron.right";
    UIImageView *chevronView = [[UIImageView alloc] initWithImage:[UIImage pp_symbolNamed:chevronName
                                                                                pointSize:12
                                                                                   weight:UIImageSymbolWeightBold
                                                                                    scale:UIImageSymbolScaleSmall
                                                                                  palette:@[primaryTextColor, primaryTextColor]
                                                                             makeTemplate:YES]];
    chevronView.translatesAutoresizingMaskIntoConstraints = NO;
    chevronView.tintColor = [primaryTextColor colorWithAlphaComponent:0.78];
    chevronView.contentMode = UIViewContentModeScaleAspectFit;
    [chevronContainer addSubview:chevronView];

    [pillButton addTarget:self action:@selector(pp_didTapSavedForLaterPill:) forControlEvents:UIControlEventTouchUpInside];
    [pillButton addTarget:self action:@selector(pp_savedForLaterPillTouchDown:) forControlEvents:UIControlEventTouchDown];
    [pillButton addTarget:self
                   action:@selector(pp_savedForLaterPillTouchCancel:)
         forControlEvents:(UIControlEventTouchCancel | UIControlEventTouchUpOutside | UIControlEventTouchDragExit | UIControlEventTouchUpInside)];

    [footerView addSubview:pillButton];

    CGFloat horizontalInset = 16.0;
    CGFloat internalInset = isAccessibilitySize ? 14.0 : 12.0;
    NSLayoutConstraint *pillTopConstraint = hasActiveCartBoundary
        ? [pillButton.topAnchor constraintEqualToAnchor:boundaryLineView.bottomAnchor constant:11.0]
        : [pillButton.topAnchor constraintEqualToAnchor:footerView.topAnchor constant:4.0];
    NSLayoutConstraint *subtitleBottomExact = [subtitleLabel.bottomAnchor constraintEqualToAnchor:materialView.contentView.bottomAnchor constant:-12.0];
    subtitleBottomExact.priority = UILayoutPriorityDefaultHigh;

    [NSLayoutConstraint activateConstraints:@[
        [materialView.leadingAnchor constraintEqualToAnchor:pillButton.leadingAnchor],
        [materialView.trailingAnchor constraintEqualToAnchor:pillButton.trailingAnchor],
        [materialView.topAnchor constraintEqualToAnchor:pillButton.topAnchor],
        [materialView.bottomAnchor constraintEqualToAnchor:pillButton.bottomAnchor],

        [tintView.leadingAnchor constraintEqualToAnchor:materialView.contentView.leadingAnchor],
        [tintView.trailingAnchor constraintEqualToAnchor:materialView.contentView.trailingAnchor],
        [tintView.topAnchor constraintEqualToAnchor:materialView.contentView.topAnchor],
        [tintView.bottomAnchor constraintEqualToAnchor:materialView.contentView.bottomAnchor],

        [boundaryLineView.leadingAnchor constraintEqualToAnchor:footerView.leadingAnchor constant:34.0],
        [boundaryLineView.trailingAnchor constraintEqualToAnchor:footerView.trailingAnchor constant:-34.0],
        [boundaryLineView.topAnchor constraintEqualToAnchor:footerView.topAnchor constant:8.0],
        [boundaryLineView.heightAnchor constraintEqualToConstant:1.0],

        [boundaryAccentView.centerXAnchor constraintEqualToAnchor:footerView.centerXAnchor],
        [boundaryAccentView.centerYAnchor constraintEqualToAnchor:boundaryLineView.centerYAnchor],
        [boundaryAccentView.widthAnchor constraintEqualToConstant:36.0],
        [boundaryAccentView.heightAnchor constraintEqualToConstant:2.5],

        pillTopConstraint,
        [pillButton.bottomAnchor constraintEqualToAnchor:footerView.bottomAnchor constant:-8.0],
        [pillButton.leadingAnchor constraintEqualToAnchor:footerView.leadingAnchor constant:horizontalInset],
        [pillButton.trailingAnchor constraintEqualToAnchor:footerView.trailingAnchor constant:-horizontalInset],

        [accentLine.leadingAnchor constraintEqualToAnchor:materialView.contentView.leadingAnchor constant:internalInset],
        [accentLine.centerYAnchor constraintEqualToAnchor:materialView.contentView.centerYAnchor],
        [accentLine.widthAnchor constraintEqualToConstant:2.5],
        [accentLine.heightAnchor constraintEqualToConstant:24.0],

        [iconContainer.leadingAnchor constraintEqualToAnchor:accentLine.trailingAnchor constant:10.0],
        [iconContainer.centerYAnchor constraintEqualToAnchor:materialView.contentView.centerYAnchor],
        [iconContainer.topAnchor constraintGreaterThanOrEqualToAnchor:materialView.contentView.topAnchor constant:12.0],
        [iconContainer.bottomAnchor constraintLessThanOrEqualToAnchor:materialView.contentView.bottomAnchor constant:-12.0],
        [iconContainer.widthAnchor constraintEqualToConstant:iconSize],
        [iconContainer.heightAnchor constraintEqualToConstant:iconSize],

        [iconView.centerXAnchor constraintEqualToAnchor:iconContainer.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconContainer.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:18.0],
        [iconView.heightAnchor constraintEqualToConstant:18.0],

        [titleLabel.leadingAnchor constraintEqualToAnchor:iconContainer.trailingAnchor constant:10.0],
        [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:countBadge.leadingAnchor constant:-10.0],
        [titleLabel.topAnchor constraintEqualToAnchor:materialView.contentView.topAnchor constant:12.0],

        [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [subtitleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:countBadge.leadingAnchor constant:-8.0],
        [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:2.0],
        [subtitleLabel.bottomAnchor constraintLessThanOrEqualToAnchor:materialView.contentView.bottomAnchor constant:-12.0],
        subtitleBottomExact,

        [countBadge.centerYAnchor constraintEqualToAnchor:materialView.contentView.centerYAnchor],
        [countBadge.topAnchor constraintGreaterThanOrEqualToAnchor:materialView.contentView.topAnchor constant:12.0],
        [countBadge.bottomAnchor constraintLessThanOrEqualToAnchor:materialView.contentView.bottomAnchor constant:-12.0],
        [countBadge.widthAnchor constraintLessThanOrEqualToConstant:110.0],

        [chevronContainer.leadingAnchor constraintEqualToAnchor:countBadge.trailingAnchor constant:8.0],
        [chevronContainer.trailingAnchor constraintEqualToAnchor:materialView.contentView.trailingAnchor constant:-internalInset],
        [chevronContainer.centerYAnchor constraintEqualToAnchor:materialView.contentView.centerYAnchor],
        [chevronContainer.widthAnchor constraintEqualToConstant:chevronSize],
        [chevronContainer.heightAnchor constraintEqualToConstant:chevronSize],

        [chevronView.centerXAnchor constraintEqualToAnchor:chevronContainer.centerXAnchor],
        [chevronView.centerYAnchor constraintEqualToAnchor:chevronContainer.centerYAnchor],
        [chevronView.widthAnchor constraintEqualToConstant:12.0],
        [chevronView.heightAnchor constraintEqualToConstant:12.0]
    ]];

    footerView.translatesAutoresizingMaskIntoConstraints = NO;
    NSLayoutConstraint *footerWidthConstraint = [footerView.widthAnchor constraintEqualToConstant:tableWidth];
    footerWidthConstraint.active = YES;
    [footerView setNeedsLayout];
    [footerView layoutIfNeeded];
    CGSize fittingSize = [footerView systemLayoutSizeFittingSize:CGSizeMake(tableWidth, UILayoutFittingCompressedSize.height)
                                   withHorizontalFittingPriority:UILayoutPriorityRequired
                                         verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    footerWidthConstraint.active = NO;
    footerView.translatesAutoresizingMaskIntoConstraints = YES;
    footerView.frame = CGRectMake(0.0, 0.0, tableWidth, ceil(fittingSize.height));

    self.cartTableView.tableFooterView = footerView;
    self.savedForLaterFooterPillButton = pillButton;

    if (!hadFooter && !UIAccessibilityIsReduceMotionEnabled()) {
        footerView.alpha = 0.0;
        footerView.transform = CGAffineTransformMakeTranslation(0.0, 10.0);
        [UIView animateWithDuration:0.42
                              delay:0.04
             usingSpringWithDamping:0.86
              initialSpringVelocity:0.24
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            footerView.alpha = 1.0;
            footerView.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
}

- (void)pp_didTapSavedForLaterPill:(UIButton *)sender
{
    [self.summaryView setSummaryCollapsed:YES animated:YES];
    [self pp_setSavedForLaterExpanded:YES
                              animated:YES
                            sourceView:sender ?: self.cartTableView.tableFooterView];
}

- (void)pp_savedForLaterPillTouchDown:(UIButton *)button
{
    if (!button) return;

    [UIView animateWithDuration:0.10
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        button.transform = CGAffineTransformMakeScale(0.982, 0.982);
        button.alpha = 0.96;
    } completion:nil];
}

- (void)pp_savedForLaterPillTouchCancel:(UIButton *)button
{
    if (!button) return;

    [UIView animateWithDuration:0.28
                          delay:0.0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.32
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        button.transform = CGAffineTransformIdentity;
        button.alpha = 1.0;
    } completion:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end























//
//  PPPaymentSheettHelper.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 02/11/2025.
//

@implementation PPPaymentSheettHelper

#pragma mark - Public API

+ (void)showPaymentSheetIn:(UIViewController *)vc
             selectedMethod:(NSString *)methodName
                  onConfirm:(dispatch_block_t)confirm
                   onCancel:(dispatch_block_t)cancel {

    if (@available(iOS 15.0, *)) {
        // 🧊 Modern iOS Action Sheet
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:kLang(@"payment_confirm_title")
                                                                       message:[NSString stringWithFormat:kLang(@"payment_pay_using_format"), methodName ?: @""]
                                                                preferredStyle:UIAlertControllerStyleActionSheet];

        UIAlertAction *confirmAction = [UIAlertAction actionWithTitle:kLang(@"payment_confirm_action")
                                                                style:UIAlertActionStyleDefault
                                                              handler:^(UIAlertAction * _Nonnull action) {
            [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
            if (confirm) confirm();
        }];

        UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:kLang(@"payment_cancel_action")
                                                               style:UIAlertActionStyleCancel
                                                             handler:^(UIAlertAction * _Nonnull action) {
            [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
            if (cancel) cancel();
        }];

        [alert addAction:confirmAction];
        [alert addAction:cancelAction];

        // 🧭 Customize sheet appearance (iOS 15+)
        if (@available(iOS 15.0, *)) {
            alert.sheetPresentationController.detents = @[
                [UISheetPresentationControllerDetent mediumDetent],
                [UISheetPresentationControllerDetent largeDetent]
            ];
            alert.sheetPresentationController.prefersGrabberVisible = YES;
            alert.sheetPresentationController.preferredCornerRadius = 22;
        }

        // iPad: actionSheet requires sourceView to avoid crash
        if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
            alert.popoverPresentationController.sourceView = vc.view;
            alert.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(vc.view.bounds), CGRectGetMidY(vc.view.bounds), 0, 0);
        }
        [vc presentViewController:alert animated:YES completion:nil];
    }
    else {
        // 🌫️ Fallback custom blur alert
        [self showLegacyBlurSheetIn:vc methodName:methodName onConfirm:confirm onCancel:cancel];
    }
}

#pragma mark - Legacy Blur Implementation

+ (void)showLegacyBlurSheetIn:(UIViewController *)vc
                   methodName:(NSString *)methodName
                    onConfirm:(dispatch_block_t)confirm
                     onCancel:(dispatch_block_t)cancel {

    UIView *container = [[UIView alloc] initWithFrame:vc.view.bounds];
    container.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.4];
    container.alpha = 0;
    [vc.view addSubview:container];

    // Blur background card
    UIBlurEffect *effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:effect];
    blurView.layer.cornerRadius = 18;
    blurView.layer.masksToBounds = YES;
    blurView.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *title = [[UILabel alloc] init];
    title.text = kLang(@"payment_confirm_title");
    title.font = [GM boldFontWithSize:20];
    title.textAlignment = NSTextAlignmentCenter;
    title.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *message = [[UILabel alloc] init];
    message.text = [NSString stringWithFormat:kLang(@"payment_pay_using_format"), methodName ?: @""];
    message.textAlignment = NSTextAlignmentCenter;
    message.textColor = UIColor.secondaryLabelColor;
    message.numberOfLines = 0;
    message.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *confirmBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [confirmBtn setTitle:kLang(@"payment_confirm_action") forState:UIControlStateNormal];
    confirmBtn.titleLabel.font = [GM boldFontWithSize:17];
    confirmBtn.translatesAutoresizingMaskIntoConstraints = NO;
    confirmBtn.backgroundColor = AppPrimaryClr;
    confirmBtn.tintColor = UIColor.whiteColor;
    confirmBtn.layer.cornerRadius = 10;
    [confirmBtn addTarget:self action:@selector(_confirmTap:) forControlEvents:UIControlEventTouchUpInside];
    confirmBtn.tag = 1; // tag to identify action

    UIButton *cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [cancelBtn setTitle:kLang(@"payment_cancel_action") forState:UIControlStateNormal];
    cancelBtn.titleLabel.font = [GM MidFontWithSize:16];
    cancelBtn.translatesAutoresizingMaskIntoConstraints = NO;
    cancelBtn.backgroundColor = [UIColor.systemGray5Color colorWithAlphaComponent:0.6];
    cancelBtn.tintColor = UIColor.labelColor;
    cancelBtn.layer.cornerRadius = 10;
    [cancelBtn addTarget:self action:@selector(_confirmTap:) forControlEvents:UIControlEventTouchUpInside];
    cancelBtn.tag = 2;

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:container];
    [container addSubview:blurView];
    [blurView.contentView addSubview:title];
    [blurView.contentView addSubview:message];
    [blurView.contentView addSubview:confirmBtn];
    [blurView.contentView addSubview:cancelBtn];

    [NSLayoutConstraint activateConstraints:@[
        [blurView.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [blurView.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [blurView.widthAnchor constraintEqualToAnchor:container.widthAnchor multiplier:0.85],
        [title.topAnchor constraintEqualToAnchor:blurView.topAnchor constant:24],
        [title.leadingAnchor constraintEqualToAnchor:blurView.leadingAnchor constant:16],
        [title.trailingAnchor constraintEqualToAnchor:blurView.trailingAnchor constant:-16],
        [message.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:12],
        [message.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [message.trailingAnchor constraintEqualToAnchor:title.trailingAnchor],
        [confirmBtn.topAnchor constraintEqualToAnchor:message.bottomAnchor constant:20],
        [confirmBtn.leadingAnchor constraintEqualToAnchor:blurView.leadingAnchor constant:20],
        [confirmBtn.trailingAnchor constraintEqualToAnchor:blurView.trailingAnchor constant:-20],
        [confirmBtn.heightAnchor constraintEqualToConstant:44],
        [cancelBtn.topAnchor constraintEqualToAnchor:confirmBtn.bottomAnchor constant:12],
        [cancelBtn.leadingAnchor constraintEqualToAnchor:confirmBtn.leadingAnchor],
        [cancelBtn.trailingAnchor constraintEqualToAnchor:confirmBtn.trailingAnchor],
        [cancelBtn.heightAnchor constraintEqualToConstant:42],
        [cancelBtn.bottomAnchor constraintEqualToAnchor:blurView.bottomAnchor constant:-24]
    ]];

    // Fade-in animation
    [UIView animateWithDuration:0.25 animations:^{
        container.alpha = 1.0;
    }];

    // Store actions in associated objects
    objc_setAssociatedObject(confirmBtn, @"confirmBlock", confirm, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(cancelBtn, @"cancelBlock", cancel, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(container, @"containerView", container, OBJC_ASSOCIATION_ASSIGN);
}

#pragma mark - Button Actions

+ (void)_confirmTap:(UIButton *)sender {
    dispatch_block_t confirmBlock = objc_getAssociatedObject(sender, @"confirmBlock");
    dispatch_block_t cancelBlock = objc_getAssociatedObject(sender, @"cancelBlock");
    UIView *container = objc_getAssociatedObject(sender, @"containerView");

    [UIView animateWithDuration:0.25 animations:^{
        container.alpha = 0.0;
    } completion:^(BOOL finished) {
        [container removeFromSuperview];
        if (sender.tag == 1 && confirmBlock) confirmBlock();
        else if (sender.tag == 2 && cancelBlock) cancelBlock();
    }];
}

@end



























//
//  PPBottomAlertSheet.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 02/11/2025.
//

 #import "Styling.h"
#import "Language.h"

@interface PPBottomAlertSheet ()
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *messageLabel;
@property (nonatomic, strong) UIButton *confirmButton;
@property (nonatomic, strong) UIButton *cancelButton;
@end

@implementation PPBottomAlertSheet

- (void)viewDidLoad {
    [super viewDidLoad];
    [self setupUI];
}

#pragma mark - UI Setup

- (void)setupUI {
   
    
    self.view.backgroundColor = PPBackgroundColorForIOS26([UIColor systemBackgroundColor]);
    self.view.layer.cornerRadius = 24;
    self.view.layer.masksToBounds = YES;

    // 📄 Title
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.text = self.sheetTitle ?: kLang(@"payment_confirm_title");
    _titleLabel.font = [UIFont boldSystemFontOfSize:20];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    // 📜 Message
    _messageLabel = [[UILabel alloc] init];
    _messageLabel.text = self.message ?: @"";
    _messageLabel.font = [UIFont systemFontOfSize:16];
    _messageLabel.textAlignment = NSTextAlignmentCenter;
    _messageLabel.textColor = UIColor.secondaryLabelColor;
    _messageLabel.numberOfLines = 0;
    _messageLabel.translatesAutoresizingMaskIntoConstraints = NO;

    // ✅ Confirm button
    if (@available(iOS 26.0, *)) {
        UIButtonConfiguration *cfg = [UIButtonConfiguration tintedButtonConfiguration];
        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.baseBackgroundColor = AppPrimaryClr;
        cfg.baseForegroundColor = UIColor.whiteColor;
        cfg.attributedTitle = [[NSAttributedString alloc] initWithString:kLang(@"payment_confirm_action")
                                                              attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:17]}];
        _confirmButton = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    } else {
        _confirmButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_confirmButton setTitle:kLang(@"payment_confirm_action") forState:UIControlStateNormal];
        _confirmButton.backgroundColor = AppPrimaryClr;
        _confirmButton.tintColor = UIColor.whiteColor;
        _confirmButton.layer.cornerRadius = 12;
    }
    _confirmButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_confirmButton addTarget:self action:@selector(confirmTapped) forControlEvents:UIControlEventTouchUpInside];

    // ❌ Cancel button
    if (@available(iOS 26.0, *)) {
        UIButtonConfiguration *cfg = [UIButtonConfiguration grayButtonConfiguration];
        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.baseForegroundColor = UIColor.labelColor;
        cfg.attributedTitle = [[NSAttributedString alloc] initWithString:kLang(@"payment_cancel_action")
                                                              attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:17]}];
        _cancelButton = [UIButton buttonWithConfiguration:cfg primaryAction:nil];
    } else {
        _cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_cancelButton setTitle:kLang(@"payment_cancel_action") forState:UIControlStateNormal];
        _cancelButton.backgroundColor = [UIColor systemGray5Color];
        _cancelButton.layer.cornerRadius = 12;
    }
    _cancelButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_cancelButton addTarget:self action:@selector(cancelTapped) forControlEvents:UIControlEventTouchUpInside];

    [self.view addSubview:_titleLabel];
    [self.view addSubview:_messageLabel];
    [self.view addSubview:_confirmButton];
    [self.view addSubview:_cancelButton];

    // 📐 Constraints
    [NSLayoutConstraint activateConstraints:@[
        [_titleLabel.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:28],
        [_titleLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [_titleLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],

        [_messageLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:8],
        [_messageLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [_messageLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],

        [_confirmButton.topAnchor constraintEqualToAnchor:_messageLabel.bottomAnchor constant:24],
        [_confirmButton.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:30],
        [_confirmButton.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-30],
        [_confirmButton.heightAnchor constraintEqualToConstant:48],

        [_cancelButton.topAnchor constraintEqualToAnchor:_confirmButton.bottomAnchor constant:12],
        [_cancelButton.leadingAnchor constraintEqualToAnchor:_confirmButton.leadingAnchor],
        [_cancelButton.trailingAnchor constraintEqualToAnchor:_confirmButton.trailingAnchor],
        [_cancelButton.heightAnchor constraintEqualToConstant:46],
        [_cancelButton.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-20]
    ]];
}

#pragma mark - Presentation

- (void)presentIn:(UIViewController *)parentVC {
    if (@available(iOS 15.0, *)) {
        self.modalPresentationStyle = UIModalPresentationPageSheet;
        UISheetPresentationController *sheet = self.sheetPresentationController;
        sheet.detents = @[
            [UISheetPresentationControllerDetent mediumDetent],
            [UISheetPresentationControllerDetent largeDetent]
        ];
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 24;
        [parentVC presentViewController:self animated:YES completion:nil];
    } else {
        // Legacy fallback — fade from bottom
        self.modalPresentationStyle = UIModalPresentationOverCurrentContext;
        self.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
        [parentVC presentViewController:self animated:YES completion:nil];
    }
}

#pragma mark - Actions

- (void)confirmTapped {
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onConfirm) self.onConfirm();
    }];
}

- (void)cancelTapped {
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onCancel) self.onCancel();
    }];
}

@end
