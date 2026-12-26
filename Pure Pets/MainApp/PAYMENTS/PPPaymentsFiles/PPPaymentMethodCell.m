//
//  PPPaymentMethodCell.m
//  Pure Pets
//

#import "PPPaymentMethodCell.h"

typedef NS_ENUM(NSInteger, PPPaymentCellLayoutMode) {
    PPPaymentCellLayoutModeNone = 0,
    PPPaymentCellLayoutModeGridPocket,
    PPPaymentCellLayoutModeSingleRowStandard,
    PPPaymentCellLayoutModeSingleRowAccessibility
};

// The lip separates the payment mark or pass ribbon from the instrument details, like the opening of a wallet pocket.
@interface PPPaymentPocketLip : UIView
@end

@implementation PPPaymentPocketLip
- (void)layoutSubviews
{
    [super layoutSubviews];
    [self setNeedsDisplay];
}

- (void)tintColorDidChange
{
    [super tintColorDidChange];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect
{
    (void)rect;
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    if (width <= 0.0 || height <= PPSpaceMDHalf) return;
    CGFloat mid = CGRectGetMidX(self.bounds);
    CGFloat lip = height - PPSpaceMDHalf;
    UIBezierPath *band = [UIBezierPath bezierPath];
    [band moveToPoint:CGPointZero];
    [band addLineToPoint:CGPointMake(width, 0)];
    [band addLineToPoint:CGPointMake(width, lip)];
    [band addLineToPoint:CGPointMake(mid + PPSpaceXL, lip)];
    [band addCurveToPoint:CGPointMake(mid, lip + PPSpaceMDHalf)
            controlPoint1:CGPointMake(mid + PPSpaceMD, lip) controlPoint2:CGPointMake(mid + PPSpaceMD, lip + PPSpaceMDHalf)];
    [band addCurveToPoint:CGPointMake(mid - PPSpaceXL, lip)
            controlPoint1:CGPointMake(mid - PPSpaceMD, lip + PPSpaceMDHalf) controlPoint2:CGPointMake(mid - PPSpaceMD, lip)];
    [band addLineToPoint:CGPointMake(0, lip)];
    [band closePath];
    [self.tintColor setFill];
    [band fill];
}
@end

@interface PPPaymentMethodCell ()
@property (nonatomic, strong) UIView *surfaceView;
@property (nonatomic, strong) PPPaymentPocketLip *pocketLip;
@property (nonatomic, strong) UIView *iconContainerView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIStackView *textStack;
@property (nonatomic, strong) UIView *selectionView;
@property (nonatomic, strong) UIImageView *selectionImageView;
@property (nonatomic, strong) UIImageView *disclosureView;

// Single-row Wallet Pass upper ribbon & lower trailing cue views
@property (nonatomic, strong) UIStackView *singleRowRibbonStack;
@property (nonatomic, strong) UIStackView *singleRowEyebrowStack;
@property (nonatomic, strong) UIImageView *singleRowEyebrowIconView;
@property (nonatomic, strong) UILabel *singleRowEyebrowLabel;
@property (nonatomic, strong) UIView *singleRowStatusPill;
@property (nonatomic, strong) UIStackView *singleRowStatusStack;
@property (nonatomic, strong) UIView *singleRowStatusIndicatorWrap;
@property (nonatomic, strong) UIView *singleRowStatusRingView;
@property (nonatomic, strong) UIImageView *singleRowStatusCheckView;
@property (nonatomic, strong) UILabel *singleRowStatusLabel;

@property (nonatomic, strong) UILayoutGuide *singleRowBodyGuide;
@property (nonatomic, strong) UIStackView *singleRowTrailingStack;
@property (nonatomic, strong) UIView *singleRowCueChip;
@property (nonatomic, strong) UIStackView *singleRowCueStack;
@property (nonatomic, strong) UIView *singleRowCueDotsContainer;
@property (nonatomic, strong) UIView *singleRowCuePrimaryDot;
@property (nonatomic, strong) UIView *singleRowCueSecondaryDot;
@property (nonatomic, strong) NSLayoutConstraint *singleRowCueDotsWidthConstraint;
@property (nonatomic, strong) UILabel *singleRowCueLabel;

@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *gridPocketConstraints;
@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *singleRowStandardConstraints;
@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *singleRowAccessibilityConstraints;
@property (nonatomic, assign) PPPaymentCellLayoutMode activeLayoutMode;
@property (nonatomic, assign) BOOL addNewStyle;
@property (nonatomic, assign) BOOL currentSelectionState;
@end

@implementation PPPaymentMethodCell

#pragma mark - Lifecycle

- (instancetype)initWithFrame:(CGRect)frame
{
    if (self = [super initWithFrame:frame]) {
        [self pp_buildUI];
    }
    return self;
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    self.indexPath = nil;
    self.instrument = nil;
    self.method = nil;
    self.addNewStyle = NO;
    self.currentSelectionState = NO;
    self.usesPocketLayout = NO;
    self.titleLabel.text = nil;
    self.subtitleLabel.text = nil;
    self.singleRowEyebrowLabel.text = nil;
    self.singleRowCueLabel.text = nil;
    self.iconView.image = nil;
    self.disclosureView.hidden = YES;
    self.accessibilityLabel = nil;
    self.accessibilityValue = nil;
    self.accessibilityHint = nil;
    self.accessibilityIdentifier = nil;
    [self pp_applyTypographyForTraits:self.traitCollection];
    [self updateSelectionState:NO animated:NO];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    [self pp_applyTypographyForTraits:self.traitCollection];
    [self updateSelectionState:self.currentSelectionState animated:NO];
}

#pragma mark - Layout

- (void)pp_buildUI
{
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;

    self.surfaceView = [UIView new];
    self.surfaceView.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(self.surfaceView, PPCornerCard);
    self.surfaceView.clipsToBounds = YES;
    [self.contentView addSubview:self.surfaceView];

    self.pocketLip = [PPPaymentPocketLip new];
    self.pocketLip.translatesAutoresizingMaskIntoConstraints = NO;
    self.pocketLip.userInteractionEnabled = NO;
    self.pocketLip.opaque = NO;
    self.pocketLip.backgroundColor = UIColor.clearColor;
    self.pocketLip.contentMode = UIViewContentModeRedraw;
    [self.surfaceView addSubview:self.pocketLip];

    // Upper ribbon for single-row Wallet Pass mode (shares the exact grid pocketLip background)
    self.singleRowEyebrowIconView = [UIImageView new];
    self.singleRowEyebrowIconView.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowEyebrowIconView.contentMode = UIViewContentModeScaleAspectFit;
    [self.singleRowEyebrowIconView setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.singleRowEyebrowIconView setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    self.singleRowEyebrowLabel = [UILabel new];
    self.singleRowEyebrowLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowEyebrowLabel.numberOfLines = 2;
    self.singleRowEyebrowLabel.lineBreakMode = NSLineBreakByWordWrapping;
    self.singleRowEyebrowLabel.adjustsFontForContentSizeCategory = YES;
    [self.singleRowEyebrowLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [self.singleRowEyebrowLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];

    self.singleRowEyebrowStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.singleRowEyebrowIconView,
        self.singleRowEyebrowLabel
    ]];
    self.singleRowEyebrowStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowEyebrowStack.axis = UILayoutConstraintAxisHorizontal;
    self.singleRowEyebrowStack.alignment = UIStackViewAlignmentCenter;
    self.singleRowEyebrowStack.spacing = PPSpaceMDHalf;

    self.singleRowStatusIndicatorWrap = [UIView new];
    self.singleRowStatusIndicatorWrap.translatesAutoresizingMaskIntoConstraints = NO;

    self.singleRowStatusRingView = [UIView new];
    self.singleRowStatusRingView.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(self.singleRowStatusRingView, 6.5);
    [self.singleRowStatusIndicatorWrap addSubview:self.singleRowStatusRingView];

    UIImageSymbolConfiguration *pillCheckConfig =
        [UIImageSymbolConfiguration configurationWithPointSize:10.5 weight:UIImageSymbolWeightBold];
    self.singleRowStatusCheckView = [[UIImageView alloc] initWithImage:
        [[UIImage systemImageNamed:@"checkmark"] imageByApplyingSymbolConfiguration:pillCheckConfig]];
    self.singleRowStatusCheckView.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowStatusCheckView.contentMode = UIViewContentModeCenter;
    [self.singleRowStatusIndicatorWrap addSubview:self.singleRowStatusCheckView];

    self.singleRowStatusLabel = [UILabel new];
    self.singleRowStatusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowStatusLabel.numberOfLines = 1;
    self.singleRowStatusLabel.adjustsFontForContentSizeCategory = YES;
    [self.singleRowStatusLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.singleRowStatusLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.singleRowStatusLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];

    self.singleRowStatusStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.singleRowStatusIndicatorWrap,
        self.singleRowStatusLabel
    ]];
    self.singleRowStatusStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowStatusStack.axis = UILayoutConstraintAxisHorizontal;
    self.singleRowStatusStack.alignment = UIStackViewAlignmentCenter;
    self.singleRowStatusStack.spacing = 5.0;

    self.singleRowStatusPill = [UIView new];
    self.singleRowStatusPill.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(self.singleRowStatusPill, 13.0);
    [self.singleRowStatusPill addSubview:self.singleRowStatusStack];
    [self.singleRowStatusPill setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.singleRowStatusPill setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIView *ribbonSpacer = [UIView new];
    ribbonSpacer.translatesAutoresizingMaskIntoConstraints = NO;
    [ribbonSpacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    self.singleRowRibbonStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.singleRowEyebrowStack,
        ribbonSpacer,
        self.singleRowStatusPill
    ]];
    self.singleRowRibbonStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowRibbonStack.axis = UILayoutConstraintAxisHorizontal;
    self.singleRowRibbonStack.alignment = UIStackViewAlignmentCenter;
    self.singleRowRibbonStack.spacing = PPSpaceSM;
    self.singleRowRibbonStack.userInteractionEnabled = NO;
    [self.surfaceView addSubview:self.singleRowRibbonStack];

    // Payment marks keep their own colors on a quiet, neutral plate.
    self.iconContainerView = [UIView new];
    self.iconContainerView.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(self.iconContainerView, PPCornerSmall);
    [self.surfaceView addSubview:self.iconContainerView];

    self.iconView = [UIImageView new];
    self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
    self.iconView.contentMode = UIViewContentModeScaleAspectFit;
    [self.iconContainerView addSubview:self.iconView];

    self.selectionView = [UIView new];
    self.selectionView.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(self.selectionView, 12.0);
    [self.surfaceView addSubview:self.selectionView];
    UIImageSymbolConfiguration *checkConfiguration =
        [UIImageSymbolConfiguration configurationWithPointSize:11.0 weight:UIImageSymbolWeightBold];
    self.selectionImageView = [[UIImageView alloc] initWithImage:
        [[UIImage systemImageNamed:@"checkmark"] imageByApplyingSymbolConfiguration:checkConfiguration]];
    self.selectionImageView.translatesAutoresizingMaskIntoConstraints = NO;
    self.selectionImageView.contentMode = UIViewContentModeCenter;
    [self.selectionView addSubview:self.selectionImageView];

    self.disclosureView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.forward"]];
    self.disclosureView.translatesAutoresizingMaskIntoConstraints = NO;
    self.disclosureView.contentMode = UIViewContentModeCenter;
    self.disclosureView.tintColor = AppSecondaryTextClr;
    self.disclosureView.hidden = YES;
    [self.disclosureView setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.disclosureView setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    // Single-row lower trailing settlement/network cue chip
    self.singleRowCueDotsContainer = [UIView new];
    self.singleRowCueDotsContainer.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowCueDotsContainer.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;

    self.singleRowCuePrimaryDot = [UIView new];
    self.singleRowCuePrimaryDot.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(self.singleRowCuePrimaryDot, 3.5);
    [self.singleRowCueDotsContainer addSubview:self.singleRowCuePrimaryDot];

    self.singleRowCueSecondaryDot = [UIView new];
    self.singleRowCueSecondaryDot.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(self.singleRowCueSecondaryDot, 3.5);
    [self.singleRowCueDotsContainer addSubview:self.singleRowCueSecondaryDot];

    self.singleRowCueLabel = [UILabel new];
    self.singleRowCueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowCueLabel.numberOfLines = 1;
    self.singleRowCueLabel.adjustsFontForContentSizeCategory = YES;
    [self.singleRowCueLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.singleRowCueLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.singleRowCueLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];

    self.singleRowCueStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.singleRowCueDotsContainer,
        self.singleRowCueLabel
    ]];
    self.singleRowCueStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowCueStack.axis = UILayoutConstraintAxisHorizontal;
    self.singleRowCueStack.alignment = UIStackViewAlignmentCenter;
    self.singleRowCueStack.spacing = 5.0;

    self.singleRowCueChip = [UIView new];
    self.singleRowCueChip.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(self.singleRowCueChip, 10.0);
    self.singleRowCueChip.userInteractionEnabled = NO;
    [self.singleRowCueChip addSubview:self.singleRowCueStack];
    [self.singleRowCueChip setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.singleRowCueChip setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    self.singleRowTrailingStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.singleRowCueChip,
        self.disclosureView
    ]];
    self.singleRowTrailingStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.singleRowTrailingStack.axis = UILayoutConstraintAxisHorizontal;
    self.singleRowTrailingStack.alignment = UIStackViewAlignmentCenter;
    self.singleRowTrailingStack.spacing = PPSpaceXS;
    self.singleRowTrailingStack.userInteractionEnabled = NO;
    [self.singleRowTrailingStack setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.singleRowTrailingStack setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.surfaceView addSubview:self.singleRowTrailingStack];

    self.titleLabel = [UILabel new];
    self.titleLabel.textColor = AppPrimaryTextClr;
    self.subtitleLabel = [UILabel new];
    self.subtitleLabel.textColor = AppSecondaryTextClr;
    for (UILabel *label in @[self.titleLabel, self.subtitleLabel]) {
        label.translatesAutoresizingMaskIntoConstraints = NO;
        label.numberOfLines = 0;
        label.lineBreakMode = NSLineBreakByWordWrapping;
        label.adjustsFontForContentSizeCategory = YES;
        label.adjustsFontSizeToFitWidth = NO;
        [label setContentCompressionResistancePriority:UILayoutPriorityRequired
                                              forAxis:UILayoutConstraintAxisVertical];
    }
    self.textStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.titleLabel, self.subtitleLabel]];
    self.textStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.textStack.axis = UILayoutConstraintAxisVertical;
    self.textStack.alignment = UIStackViewAlignmentFill;
    self.textStack.spacing = PPSpaceXS;
    [self.surfaceView addSubview:self.textStack];

    self.singleRowBodyGuide = [UILayoutGuide new];
    [self.surfaceView addLayoutGuide:self.singleRowBodyGuide];

    [self.surfaceView addGestureRecognizer:[[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(pp_didTapCard)]];

    self.singleRowCueDotsWidthConstraint = [self.singleRowCueDotsContainer.widthAnchor constraintEqualToConstant:11.5];

    [NSLayoutConstraint activateConstraints:@[
        [self.surfaceView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
        [self.surfaceView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
        [self.surfaceView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
        [self.surfaceView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
        [self.surfaceView.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin + PPSpaceXXL],
        [self.pocketLip.leadingAnchor constraintEqualToAnchor:self.surfaceView.leadingAnchor],
        [self.pocketLip.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor],
        [self.pocketLip.topAnchor constraintEqualToAnchor:self.surfaceView.topAnchor],
        [self.iconContainerView.leadingAnchor constraintEqualToAnchor:self.surfaceView.leadingAnchor constant:PPSpaceBase],
        [self.iconContainerView.widthAnchor constraintEqualToConstant:52.0],
        [self.iconContainerView.heightAnchor constraintEqualToConstant:44.0],
        [self.iconView.leadingAnchor constraintEqualToAnchor:self.iconContainerView.leadingAnchor constant:PPSpaceXS],
        [self.iconView.trailingAnchor constraintEqualToAnchor:self.iconContainerView.trailingAnchor constant:-PPSpaceXS],
        [self.iconView.topAnchor constraintEqualToAnchor:self.iconContainerView.topAnchor constant:PPSpaceXS],
        [self.iconView.bottomAnchor constraintEqualToAnchor:self.iconContainerView.bottomAnchor constant:-PPSpaceXS],
        [self.selectionView.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor constant:-PPSpaceBase],
        [self.selectionView.centerYAnchor constraintEqualToAnchor:self.iconContainerView.centerYAnchor],
        [self.selectionView.widthAnchor constraintEqualToConstant:24.0],
        [self.selectionView.heightAnchor constraintEqualToConstant:24.0],
        [self.selectionImageView.centerXAnchor constraintEqualToAnchor:self.selectionView.centerXAnchor],
        [self.selectionImageView.centerYAnchor constraintEqualToAnchor:self.selectionView.centerYAnchor],

        // Single-row ribbon internal geometry
        [self.singleRowEyebrowIconView.widthAnchor constraintEqualToConstant:14.0],
        [self.singleRowEyebrowIconView.heightAnchor constraintEqualToConstant:14.0],
        [self.singleRowStatusIndicatorWrap.widthAnchor constraintEqualToConstant:13.0],
        [self.singleRowStatusIndicatorWrap.heightAnchor constraintEqualToConstant:13.0],
        [self.singleRowStatusRingView.centerXAnchor constraintEqualToAnchor:self.singleRowStatusIndicatorWrap.centerXAnchor],
        [self.singleRowStatusRingView.centerYAnchor constraintEqualToAnchor:self.singleRowStatusIndicatorWrap.centerYAnchor],
        [self.singleRowStatusRingView.widthAnchor constraintEqualToConstant:13.0],
        [self.singleRowStatusRingView.heightAnchor constraintEqualToConstant:13.0],
        [self.singleRowStatusCheckView.centerXAnchor constraintEqualToAnchor:self.singleRowStatusIndicatorWrap.centerXAnchor],
        [self.singleRowStatusCheckView.centerYAnchor constraintEqualToAnchor:self.singleRowStatusIndicatorWrap.centerYAnchor],
        [self.singleRowStatusPill.heightAnchor constraintGreaterThanOrEqualToConstant:26.0],
        [self.singleRowStatusStack.leadingAnchor constraintEqualToAnchor:self.singleRowStatusPill.leadingAnchor constant:10.0],
        [self.singleRowStatusStack.trailingAnchor constraintEqualToAnchor:self.singleRowStatusPill.trailingAnchor constant:-10.0],
        [self.singleRowStatusStack.topAnchor constraintEqualToAnchor:self.singleRowStatusPill.topAnchor constant:PPSpaceXS],
        [self.singleRowStatusStack.bottomAnchor constraintEqualToAnchor:self.singleRowStatusPill.bottomAnchor constant:-PPSpaceXS],

        // Single-row trailing cue internal geometry
        self.singleRowCueDotsWidthConstraint,
        [self.singleRowCueDotsContainer.heightAnchor constraintEqualToConstant:7.0],
        [self.singleRowCuePrimaryDot.leadingAnchor constraintEqualToAnchor:self.singleRowCueDotsContainer.leadingAnchor],
        [self.singleRowCuePrimaryDot.centerYAnchor constraintEqualToAnchor:self.singleRowCueDotsContainer.centerYAnchor],
        [self.singleRowCuePrimaryDot.widthAnchor constraintEqualToConstant:7.0],
        [self.singleRowCuePrimaryDot.heightAnchor constraintEqualToConstant:7.0],
        [self.singleRowCueSecondaryDot.leadingAnchor constraintEqualToAnchor:self.singleRowCueDotsContainer.leadingAnchor constant:4.5],
        [self.singleRowCueSecondaryDot.centerYAnchor constraintEqualToAnchor:self.singleRowCueDotsContainer.centerYAnchor],
        [self.singleRowCueSecondaryDot.widthAnchor constraintEqualToConstant:7.0],
        [self.singleRowCueSecondaryDot.heightAnchor constraintEqualToConstant:7.0],
        [self.singleRowCueChip.heightAnchor constraintGreaterThanOrEqualToConstant:26.0],
        [self.singleRowCueStack.leadingAnchor constraintEqualToAnchor:self.singleRowCueChip.leadingAnchor constant:9.0],
        [self.singleRowCueStack.trailingAnchor constraintEqualToAnchor:self.singleRowCueChip.trailingAnchor constant:-9.0],
        [self.singleRowCueStack.topAnchor constraintEqualToAnchor:self.singleRowCueChip.topAnchor constant:5.0],
        [self.singleRowCueStack.bottomAnchor constraintEqualToAnchor:self.singleRowCueChip.bottomAnchor constant:-5.0],

        // Lower body guide between pocketLip and card bottom
        [self.singleRowBodyGuide.topAnchor constraintEqualToAnchor:self.pocketLip.bottomAnchor constant:PPSpaceMD],
        [self.singleRowBodyGuide.bottomAnchor constraintEqualToAnchor:self.surfaceView.bottomAnchor constant:-PPSpaceBase],
        [self.singleRowBodyGuide.leadingAnchor constraintEqualToAnchor:self.surfaceView.leadingAnchor constant:PPSpaceBase],
        [self.singleRowBodyGuide.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor constant:-PPSpaceBase],
    ]];

    // Mode 1: 2-Column Paired Pocket Grid (untouched original composition)
    self.gridPocketConstraints = @[
        [self.pocketLip.heightAnchor constraintEqualToConstant:PPSpaceMD + PPTouchTargetMin + PPSpaceMD],
        [self.iconContainerView.topAnchor constraintEqualToAnchor:self.surfaceView.topAnchor constant:PPSpaceMD],
        [self.singleRowTrailingStack.centerXAnchor constraintEqualToAnchor:self.selectionView.centerXAnchor],
        [self.singleRowTrailingStack.centerYAnchor constraintEqualToAnchor:self.selectionView.centerYAnchor],
        [self.textStack.leadingAnchor constraintEqualToAnchor:self.surfaceView.leadingAnchor constant:PPSpaceBase],
        [self.textStack.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor constant:-PPSpaceBase],
        [self.textStack.topAnchor constraintEqualToAnchor:self.pocketLip.bottomAnchor constant:PPSpaceMD],
        [self.textStack.bottomAnchor constraintLessThanOrEqualToAnchor:self.surfaceView.bottomAnchor constant:-PPSpaceBase],
    ];

    // Mode 2: Full-Width Single-Row Wallet Pass (same two-tone grid pocketLip bg + wide-row content experience)
    self.singleRowStandardConstraints = @[
        [self.singleRowRibbonStack.topAnchor constraintEqualToAnchor:self.surfaceView.topAnchor constant:10.0],
        [self.singleRowRibbonStack.leadingAnchor constraintEqualToAnchor:self.surfaceView.leadingAnchor constant:PPSpaceBase],
        [self.singleRowRibbonStack.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor constant:-PPSpaceBase],
        [self.pocketLip.bottomAnchor constraintEqualToAnchor:self.singleRowRibbonStack.bottomAnchor constant:PPSpaceSM + PPSpaceMDHalf],

        [self.iconContainerView.topAnchor constraintGreaterThanOrEqualToAnchor:self.singleRowBodyGuide.topAnchor],
        [self.iconContainerView.bottomAnchor constraintLessThanOrEqualToAnchor:self.singleRowBodyGuide.bottomAnchor],
        [self.iconContainerView.centerYAnchor constraintEqualToAnchor:self.singleRowBodyGuide.centerYAnchor],

        [self.textStack.leadingAnchor constraintEqualToAnchor:self.iconContainerView.trailingAnchor constant:PPSpaceMD],
        [self.textStack.trailingAnchor constraintEqualToAnchor:self.singleRowTrailingStack.leadingAnchor constant:-PPSpaceMD],
        [self.textStack.topAnchor constraintGreaterThanOrEqualToAnchor:self.singleRowBodyGuide.topAnchor],
        [self.textStack.bottomAnchor constraintLessThanOrEqualToAnchor:self.singleRowBodyGuide.bottomAnchor],
        [self.textStack.centerYAnchor constraintEqualToAnchor:self.singleRowBodyGuide.centerYAnchor],

        [self.singleRowTrailingStack.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor constant:-PPSpaceBase],
        [self.singleRowTrailingStack.topAnchor constraintGreaterThanOrEqualToAnchor:self.singleRowBodyGuide.topAnchor],
        [self.singleRowTrailingStack.bottomAnchor constraintLessThanOrEqualToAnchor:self.singleRowBodyGuide.bottomAnchor],
        [self.singleRowTrailingStack.centerYAnchor constraintEqualToAnchor:self.singleRowBodyGuide.centerYAnchor],
    ];

    // Mode 3: Single-Row Accessibility Reflow (AX1–AX5)
    self.singleRowAccessibilityConstraints = @[
        [self.singleRowRibbonStack.topAnchor constraintEqualToAnchor:self.surfaceView.topAnchor constant:PPSpaceMD],
        [self.singleRowRibbonStack.leadingAnchor constraintEqualToAnchor:self.surfaceView.leadingAnchor constant:PPSpaceBase],
        [self.singleRowRibbonStack.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor constant:-PPSpaceBase],
        [self.pocketLip.bottomAnchor constraintEqualToAnchor:self.singleRowRibbonStack.bottomAnchor constant:PPSpaceSM + PPSpaceMDHalf],

        [self.iconContainerView.topAnchor constraintEqualToAnchor:self.singleRowBodyGuide.topAnchor],
        [self.singleRowTrailingStack.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor constant:-PPSpaceBase],
        [self.singleRowTrailingStack.centerYAnchor constraintEqualToAnchor:self.iconContainerView.centerYAnchor],

        [self.textStack.topAnchor constraintEqualToAnchor:self.iconContainerView.bottomAnchor constant:PPSpaceSM],
        [self.textStack.leadingAnchor constraintEqualToAnchor:self.surfaceView.leadingAnchor constant:PPSpaceBase],
        [self.textStack.trailingAnchor constraintEqualToAnchor:self.surfaceView.trailingAnchor constant:-PPSpaceBase],
        [self.textStack.bottomAnchor constraintLessThanOrEqualToAnchor:self.singleRowBodyGuide.bottomAnchor],
    ];

    [self pp_applyTypographyForTraits:self.traitCollection];
    [self updateSelectionState:NO animated:NO];
}

- (void)setUsesPocketLayout:(BOOL)usesPocketLayout
{
    if (_usesPocketLayout == usesPocketLayout) return;
    _usesPocketLayout = usesPocketLayout;
    [self pp_applyTypographyForTraits:self.traitCollection];
    [self updateSelectionState:self.currentSelectionState animated:NO];
}

- (NSArray<NSLayoutConstraint *> *)pp_constraintsForLayoutMode:(PPPaymentCellLayoutMode)mode
{
    switch (mode) {
        case PPPaymentCellLayoutModeGridPocket:
            return self.gridPocketConstraints;
        case PPPaymentCellLayoutModeSingleRowStandard:
            return self.singleRowStandardConstraints;
        case PPPaymentCellLayoutModeSingleRowAccessibility:
            return self.singleRowAccessibilityConstraints;
        case PPPaymentCellLayoutModeNone:
            return @[];
    }
}

- (void)pp_applyTypographyForTraits:(UITraitCollection *)traits
{
    UIFont *titleFont = [GM boldFontWithSize:PPFontTitle3] ?: [UIFont systemFontOfSize:PPFontTitle3 weight:UIFontWeightSemibold];
    UIFont *subtitleFont = [GM MidFontWithSize:PPFontSubheadline] ?: [UIFont systemFontOfSize:PPFontSubheadline weight:UIFontWeightRegular];
    UIFont *eyebrowFont = [GM boldFontWithSize:PPFontCaption1] ?: [UIFont systemFontOfSize:PPFontCaption1 weight:UIFontWeightSemibold];
    UIFont *pillFont = [GM boldFontWithSize:PPFontCaption1] ?: [UIFont systemFontOfSize:PPFontCaption1 weight:UIFontWeightSemibold];
    UIFont *cueFont = [GM MidFontWithSize:PPFontCaption1] ?: [UIFont systemFontOfSize:PPFontCaption1 weight:UIFontWeightMedium];

    self.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline]
        scaledFontForFont:titleFont compatibleWithTraitCollection:traits];
    self.subtitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
        scaledFontForFont:subtitleFont compatibleWithTraitCollection:traits];
    self.singleRowEyebrowLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1]
        scaledFontForFont:eyebrowFont compatibleWithTraitCollection:traits];
    self.singleRowStatusLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1]
        scaledFontForFont:pillFont compatibleWithTraitCollection:traits];
    self.singleRowCueLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2]
        scaledFontForFont:cueFont compatibleWithTraitCollection:traits];

    self.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    UISemanticContentAttribute semantic = self.semanticContentAttribute;
    self.contentView.semanticContentAttribute = semantic;
    self.surfaceView.semanticContentAttribute = semantic;
    self.singleRowRibbonStack.semanticContentAttribute = semantic;
    self.singleRowEyebrowStack.semanticContentAttribute = semantic;
    self.singleRowStatusPill.semanticContentAttribute = semantic;
    self.singleRowStatusStack.semanticContentAttribute = semantic;
    self.singleRowTrailingStack.semanticContentAttribute = semantic;
    self.singleRowCueChip.semanticContentAttribute = semantic;
    self.singleRowCueStack.semanticContentAttribute = semantic;
    self.textStack.semanticContentAttribute = semantic;
    self.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.singleRowEyebrowLabel.textAlignment = Language.alignmentForCurrentLanguage;

    BOOL isAccessibilitySize = UIContentSizeCategoryIsAccessibilityCategory(traits.preferredContentSizeCategory);
    PPPaymentCellLayoutMode nextMode = self.usesPocketLayout
        ? PPPaymentCellLayoutModeGridPocket
        : (isAccessibilitySize ? PPPaymentCellLayoutModeSingleRowAccessibility : PPPaymentCellLayoutModeSingleRowStandard);

    // Both grid pocket mode and single-row mode share the sculpted two-tone pocketLip background.
    self.pocketLip.hidden = NO;
    BOOL isSingleRow = !self.usesPocketLayout;
    self.singleRowRibbonStack.hidden = !isSingleRow;
    self.singleRowRibbonStack.axis = isAccessibilitySize ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    self.singleRowRibbonStack.alignment = isAccessibilitySize ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    self.singleRowStatusPill.hidden = !isSingleRow || self.addNewStyle;
    self.selectionView.hidden = isSingleRow || self.addNewStyle;
    self.disclosureView.hidden = !self.addNewStyle;
    self.singleRowCueChip.hidden = !isSingleRow || isAccessibilitySize || self.addNewStyle || self.singleRowCueLabel.text.length == 0;

    if (nextMode != self.activeLayoutMode) {
        if (self.activeLayoutMode != PPPaymentCellLayoutModeNone) {
            [NSLayoutConstraint deactivateConstraints:[self pp_constraintsForLayoutMode:self.activeLayoutMode]];
        }
        self.activeLayoutMode = nextMode;
        [NSLayoutConstraint activateConstraints:[self pp_constraintsForLayoutMode:nextMode]];
    }
    [self.pocketLip setNeedsDisplay];
}

- (void)pp_bindSingleRowMetadataForInstrument:(nullable UserPaymentInstrument *)instrument
                                       method:(nullable PaymentMethod *)method
{
    if (self.addNewStyle || !method) {
        UIImageSymbolConfiguration *sparkleConfig =
            [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold];
        self.singleRowEyebrowIconView.image = [[UIImage systemImageNamed:@"sparkles"]
            imageByApplyingSymbolConfiguration:sparkleConfig];
        self.singleRowEyebrowLabel.text = kLang(@"payment_add_method_badge");
        self.singleRowCueLabel.text = nil;
        self.singleRowCueChip.hidden = YES;
        return;
    }

    NSString *methodID = method.methodID.lowercaseString ?: @"";
    BOOL isCash = method.type == PaymentMethodTypeCash || [methodID isEqualToString:@"cash"];
    BOOL isQIBOrCard = method.type == PaymentMethodTypeQIB ||
        method.type == PaymentMethodTypeCard ||
        [methodID isEqualToString:@"qib"] ||
        [methodID isEqualToString:@"card"];
    BOOL isSavedInstrument = instrument.instrumentID.length > 0 &&
        ![instrument.instrumentID hasPrefix:@"builtin_"] &&
        ![instrument.instrumentID hasPrefix:@"built_in_"];

    NSString *eyebrowSymbol = @"checkmark.shield.fill";
    NSString *eyebrowText = kLang(@"payment_single_row_digital_eyebrow");
    NSString *cueText = method.displayName.length > 0 ? kLang(method.displayName) : @"";

    if (isCash) {
        eyebrowSymbol = @"shippingbox.fill";
        eyebrowText = kLang(@"payment_single_row_cod_eyebrow");
        cueText = kLang(@"payment_single_row_cod_cue");
        self.singleRowCuePrimaryDot.backgroundColor = [UIColor colorWithRed:0.278 green:0.800 blue:0.533 alpha:1.0];
        self.singleRowCueSecondaryDot.hidden = YES;
        self.singleRowCueDotsWidthConstraint.constant = 7.0;
    } else if (isQIBOrCard) {
        eyebrowSymbol = @"lock.shield.fill";
        eyebrowText = kLang(isSavedInstrument ? @"payment_single_row_saved_card_eyebrow" : @"payment_single_row_card_eyebrow");
        cueText = kLang(@"payment_single_row_card_cue");
        self.singleRowCuePrimaryDot.backgroundColor = [UIColor colorWithRed:0.922 green:0.000 blue:0.106 alpha:1.0];
        self.singleRowCueSecondaryDot.backgroundColor = [UIColor colorWithRed:0.969 green:0.620 blue:0.106 alpha:0.92];
        self.singleRowCueSecondaryDot.hidden = NO;
        self.singleRowCueDotsWidthConstraint.constant = 11.5;
    } else {
        self.singleRowCuePrimaryDot.backgroundColor = AppPrimaryClr;
        self.singleRowCueSecondaryDot.hidden = YES;
        self.singleRowCueDotsWidthConstraint.constant = 7.0;
        if ([methodID isEqualToString:@"applepay"] || method.type == PaymentMethodTypeApplePay) {
            cueText = @"Apple Pay";
        } else if ([methodID isEqualToString:@"ooredoo"] || method.type == PaymentMethodTypeOoredoo) {
            cueText = @"Ooredoo";
        } else if ([methodID isEqualToString:@"naps"] || method.type == PaymentMethodTypeQNB) {
            cueText = @"NAPS";
        }
    }

    UIImageSymbolConfiguration *eyebrowIconConfig =
        [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold];
    self.singleRowEyebrowIconView.image = [[UIImage systemImageNamed:eyebrowSymbol]
        imageByApplyingSymbolConfiguration:eyebrowIconConfig];
    self.singleRowEyebrowLabel.text = eyebrowText;
    self.singleRowCueLabel.text = cueText;
}

- (void)pp_bindTextForInstrument:(UserPaymentInstrument *)instrument method:(PaymentMethod *)method
{
    self.titleLabel.text = kLang(method.displayName);
    self.subtitleLabel.text = [self pp_subtitleForInstrument:instrument method:method];
    self.subtitleLabel.hidden = self.subtitleLabel.text.length == 0;
    [self pp_bindSingleRowMetadataForInstrument:instrument method:method];
    self.singleRowStatusLabel.text = kLang(self.currentSelectionState ? @"payment_method_selected_badge" : @"payment_single_row_select_pill");
}

- (CGFloat)heightForInstrument:(UserPaymentInstrument *)instrument
                       method:(PaymentMethod *)method
                        width:(CGFloat)width
             usesPocketLayout:(BOOL)usesPocketLayout
              traitCollection:(UITraitCollection *)traitCollection
{
    // The controller reuses one offscreen cell. Only text and geometry participate in measurement.
    self.addNewStyle = NO;
    self.instrument = instrument;
    self.method = method;
    self.usesPocketLayout = usesPocketLayout;
    [self pp_bindTextForInstrument:instrument method:method];
    [self pp_applyTypographyForTraits:traitCollection];
    CGSize size = [self.contentView systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                                     withHorizontalFittingPriority:UILayoutPriorityRequired
                                           verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    return ceil(size.height);
}

#pragma mark - Configuration

- (void)configureWithInstrument:(UserPaymentInstrument *)instrument
                         method:(PaymentMethod *)method
                      indexPath:(NSIndexPath *)indexPath
{
    self.indexPath = indexPath;
    self.instrument = instrument;
    self.method = method;
    self.addNewStyle = NO;
    [self pp_bindTextForInstrument:instrument method:method];
    [self pp_applyTypographyForTraits:self.traitCollection];
    self.iconView.image = [self pp_iconForMethod:method];
    self.iconView.tintColor = AppPrimaryTextClr;
    NSString *identity = instrument.instrumentID.length > 0 ? instrument.instrumentID : (method.methodID ?: @"unknown");
    self.accessibilityIdentifier = [NSString stringWithFormat:@"payment.instrument.%@", identity];
    [self updateSelectionState:instrument.isDefault animated:NO];
}

- (void)configureAsAddNewIndexPath:(NSIndexPath *)indexPath
{
    self.indexPath = indexPath;
    self.instrument = nil;
    self.method = nil;
    self.addNewStyle = YES;
    self.titleLabel.text = kLang(@"payment_add_method");
    self.subtitleLabel.text = kLang(@"payment_add_method_subtitle");
    self.subtitleLabel.hidden = NO;
    [self pp_bindSingleRowMetadataForInstrument:nil method:nil];
    [self pp_applyTypographyForTraits:self.traitCollection];
    self.iconView.image = [UIImage systemImageNamed:@"plus"];
    self.iconView.tintColor = AppPrimaryClr;
    self.accessibilityIdentifier = @"payment.method.add";
    [self updateSelectionState:NO animated:NO];
}

- (void)updateSelectionState:(BOOL)isSelected animated:(BOOL)animated
{
    self.currentSelectionState = !self.addNewStyle && isSelected;
    self.singleRowStatusLabel.text = kLang(self.currentSelectionState ? @"payment_method_selected_badge" : @"payment_single_row_select_pill");
    UIColor *paper = AppForgroundColr;
    UIColor *ink = AppPrimaryTextClr;
    BOOL isSingleRow = !self.usesPocketLayout;
    void (^changes)(void) = ^{
        BOOL chosen = self.currentSelectionState;
        self.surfaceView.backgroundColor = chosen ? ink : paper;
        self.pocketLip.tintColor = [AppPrimaryClr colorWithAlphaComponent:chosen ? 0.32 : 0.08];
        if (isSingleRow && !chosen) {
            self.iconContainerView.backgroundColor = [AppPrimaryClr colorWithAlphaComponent:0.055];
            [self.iconContainerView pp_setBorderColor:[UIColor ppSurfaceBorder]];
            self.iconContainerView.layer.borderWidth = 1.0;
        } else {
            self.iconContainerView.backgroundColor = paper;
            self.iconContainerView.layer.borderWidth = 0.0;
        }
        self.titleLabel.textColor = chosen ? paper : ink;
        self.subtitleLabel.textColor = chosen ? [paper colorWithAlphaComponent:0.88] : AppSecondaryTextClr;
        [self.surfaceView pp_setBorderColor:chosen ? ink : [UIColor ppSurfaceBorder]];
        self.surfaceView.layer.borderWidth = UIAccessibilityDarkerSystemColorsEnabled() ? 1.5 : 1.0;

        // Grid pocket selection indicator
        self.selectionView.backgroundColor = chosen ? paper : UIColor.clearColor;
        [self.selectionView pp_setBorderColor:chosen ? paper : AppSecondaryTextClr];
        self.selectionView.layer.borderWidth = chosen ? 0.0 : 1.5;
        self.selectionImageView.tintColor = ink;
        self.selectionImageView.alpha = chosen ? 1.0 : 0.0;

        // Single-row Wallet Pass upper ribbon & lower cue chip
        UIColor *eyebrowColor = chosen ? [paper colorWithAlphaComponent:0.92] : AppPrimaryClr;
        self.singleRowEyebrowIconView.tintColor = eyebrowColor;
        self.singleRowEyebrowLabel.textColor = eyebrowColor;

        self.singleRowStatusPill.backgroundColor = chosen ? paper : [paper colorWithAlphaComponent:0.74];
        [self.singleRowStatusPill pp_setBorderColor:chosen ? paper : [AppSecondaryTextClr colorWithAlphaComponent:0.40]];
        self.singleRowStatusPill.layer.borderWidth = chosen ? 0.0 : 1.25;
        self.singleRowStatusLabel.textColor = chosen ? ink : AppSecondaryTextClr;
        self.singleRowStatusRingView.backgroundColor = UIColor.clearColor;
        [self.singleRowStatusRingView pp_setBorderColor:[AppSecondaryTextClr colorWithAlphaComponent:0.72]];
        self.singleRowStatusRingView.layer.borderWidth = chosen ? 0.0 : 1.5;
        self.singleRowStatusRingView.alpha = chosen ? 0.0 : 1.0;
        self.singleRowStatusCheckView.tintColor = ink;
        self.singleRowStatusCheckView.alpha = chosen ? 1.0 : 0.0;

        self.singleRowCueChip.backgroundColor = chosen
            ? [paper colorWithAlphaComponent:0.11]
            : [AppPrimaryClr colorWithAlphaComponent:0.055];
        [self.singleRowCueChip pp_setBorderColor:chosen
            ? [paper colorWithAlphaComponent:0.18]
            : [UIColor ppSurfaceBorder]];
        self.singleRowCueChip.layer.borderWidth = 1.0;
        self.singleRowCueLabel.textColor = chosen ? [paper colorWithAlphaComponent:0.92] : AppSecondaryTextClr;
    };
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.18 delay:0.0
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:changes completion:nil];
    } else {
        [self.surfaceView.layer removeAllAnimations];
        [self.selectionView.layer removeAllAnimations];
        [self.selectionImageView.layer removeAllAnimations];
        [self.singleRowStatusPill.layer removeAllAnimations];
        [self.singleRowCueChip.layer removeAllAnimations];
        changes();
    }
    [self pp_updateAccessibilityText];
}

#pragma mark - Actions

- (void)pp_didTapCard
{
    if (self.addNewStyle || !self.instrument || !self.method) {
        if ([self.delegate respondsToSelector:@selector(showPaymentSheetFull:)]) {
            [self.delegate showPaymentSheetFull:NO];
        }
        return;
    }
    if ([self.delegate respondsToSelector:@selector(paymentMethodCellDidRequestDefault:instrument:method:)]) {
        [self.delegate paymentMethodCellDidRequestDefault:self instrument:self.instrument method:self.method];
    }
}

- (BOOL)accessibilityActivate
{
    [self pp_didTapCard];
    return YES;
}

#pragma mark - Content

- (NSString *)pp_subtitleForInstrument:(UserPaymentInstrument *)instrument method:(PaymentMethod *)method
{
    NSString *details = method.type == PaymentMethodTypeCash || instrument.maskedDetails.length == 0
        ? kLang(method.methodDescription) : instrument.maskedDetails;
    if (details.length == 0) { return @""; }
    // Isolate only technical mask/number runs; surrounding Arabic keeps its reading direction.
    static NSRegularExpression *maskExpression;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        maskExpression = [NSRegularExpression regularExpressionWithPattern:@"[\\d*•●][\\d*•● \\-]{2,}[\\d*•●]"
                                                                   options:0 error:nil];
    });
    NSMutableString *result = [details mutableCopy];
    NSArray<NSTextCheckingResult *> *matches = [maskExpression matchesInString:details options:0 range:NSMakeRange(0, details.length)];
    for (NSTextCheckingResult *match in matches.reverseObjectEnumerator) {
        NSString *run = [details substringWithRange:match.range];
        [result replaceCharactersInRange:match.range withString:[NSString stringWithFormat:@"\u2066%@\u2069", run]];
    }
    return result;
}

- (UIImage *)pp_iconForMethod:(PaymentMethod *)method
{
    UIImage *asset = method.iconName.length > 0 ? [UIImage imageNamed:method.iconName] : nil;
    if (asset) { return [asset imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal]; }
    NSString *methodID = method.methodID.lowercaseString ?: @"";
    if ([methodID isEqualToString:@"applepay"] || method.type == PaymentMethodTypeApplePay) {
        UIImage *appleLogo = [UIImage imageNamed:@"appleLogo"];
        if (appleLogo) { return [appleLogo imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]; }
    }
    NSString *symbol = method.type == PaymentMethodTypeCash || [methodID isEqualToString:@"cash"]
        ? @"banknote" : @"creditcard";
    return [[UIImage systemImageNamed:symbol] imageByApplyingSymbolConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:22.0 weight:UIImageSymbolWeightMedium]];
}

+ (UIColor *)accentColorForMethod:(PaymentMethod *)method
{
    NSString *methodID = method.methodID.lowercaseString ?: @"";
    if ([methodID isEqualToString:@"cash"] || method.type == PaymentMethodTypeCash) {
        return AppSuccessClr;
    }
    return AppPrimaryClr ?: UIColor.systemBlueColor;
}

- (void)pp_updateAccessibilityText
{
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (self.titleLabel.text.length > 0) { [parts addObject:self.titleLabel.text]; }
    if (self.subtitleLabel.text.length > 0) { [parts addObject:self.subtitleLabel.text]; }
    if (!self.usesPocketLayout && self.singleRowEyebrowLabel.text.length > 0) {
        [parts addObject:self.singleRowEyebrowLabel.text];
    }
    self.accessibilityLabel = [parts componentsJoinedByString:@", "];
    self.accessibilityValue = nil;
    self.accessibilityHint = self.currentSelectionState || self.addNewStyle ? nil : kLang(@"payment_method_tap_to_choose");
    self.accessibilityTraits = UIAccessibilityTraitButton | (self.currentSelectionState ? UIAccessibilityTraitSelected : 0);
}

@end
