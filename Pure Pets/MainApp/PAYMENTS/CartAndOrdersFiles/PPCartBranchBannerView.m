//
//  PPCartBranchBannerView.m
//  Pure Pets
//
//  Apple-grade, real-time fulfillment branch change notice banner for CartViewController.
//

#import "PPCartBranchBannerView.h"
#import "Language.h"

#import "PPDesignTokens.h"
#import "AppClasses.h"
#import <Pure_Pets-Swift.h>

@interface PPCartBranchBannerView ()
@property (nonatomic, strong) UIView *containerView;
@property (nonatomic, strong) UILabel *storeBadgeLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *adjustmentLabel;
@property (nonatomic, strong) UIImageView *statusIcon;
@property (nonatomic, strong) UIView *statusPlate;
@property (nonatomic, strong) UIStackView *actionStackView;
@property (nonatomic, strong) UIButton *removeUnavailableButton;
@property (nonatomic, strong) UIButton *saveUnavailableButton;
@property (nonatomic, strong) UIButton *dismissButton;
@end

@implementation PPCartBranchBannerView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self pp_setupUI];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) [self pp_setupUI];
    return self;
}

- (UILabel *)pp_label:(CGFloat)size style:(UIFontTextStyle)style bold:(BOOL)bold color:(UIColor *)color {
    UILabel *label = [UILabel new];
    UIFont *font = bold ? [GM boldFontWithSize:size] : [GM MidFontWithSize:size];
    label.font = [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:font];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = color;
    label.numberOfLines = 0;
    label.textAlignment = [Language alignmentForCurrentLanguage];
    return label;
}

- (UIStackView *)pp_stack:(NSArray<UIView *> *)views axis:(UILayoutConstraintAxis)axis spacing:(CGFloat)spacing {
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:views];
    stack.axis = axis;
    stack.spacing = spacing;
    stack.alignment = UIStackViewAlignmentFill;
    stack.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    return stack;
}

- (UIButton *)pp_actionWithTitle:(NSString *)title symbol:(NSString *)symbol destructive:(BOOL)destructive selector:(SEL)selector {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    UIColor *ink = destructive ? UIColor.ppError : UIColor.ppAccentText;
    config.baseForegroundColor = ink;
    config.background.backgroundColor = destructive ? UIColor.ppSurface : [UIColor.ppPrimary colorWithAlphaComponent:0.10];
    config.background.strokeColor = destructive ? [ink colorWithAlphaComponent:0.35] : UIColor.clearColor;
    config.background.strokeWidth = destructive ? 1 : 0;
    config.background.cornerRadius = PPCornerSmall;
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceSM, PPSpaceSM, PPSpaceSM, PPSpaceSM);
    config.image = [UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightMedium]];
    config.imagePadding = PPSpaceXS;
    config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    config.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName:[[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[GM boldFontWithSize:14]]
    }];
    button.configuration = config;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin].active = YES;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_setupUI {
    self.backgroundColor = UIColor.clearColor;
    self.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.accessibilityIdentifier = @"cart.branch.recovery";
    _containerView = [UIView new];
    _containerView.translatesAutoresizingMaskIntoConstraints = NO;
    _containerView.backgroundColor = UIColor.ppSurface;
    _containerView.layer.cornerRadius = PPCornerCard;
    _containerView.layer.cornerCurve = kCACornerCurveContinuous;
    _containerView.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    _containerView.layer.borderColor = [UIColor.ppSurfaceBorder resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    [self addSubview:_containerView];

    _statusPlate = [UIView new];
    _statusPlate.layer.cornerRadius = PPCornerSmall;
    _statusPlate.layer.cornerCurve = kCACornerCurveContinuous;
    _statusIcon = [UIImageView new];
    _statusIcon.translatesAutoresizingMaskIntoConstraints = NO;
    _statusIcon.contentMode = UIViewContentModeScaleAspectFit;
    _statusIcon.isAccessibilityElement = NO;
    [_statusPlate addSubview:_statusIcon];
    [NSLayoutConstraint activateConstraints:@[
        [_statusPlate.widthAnchor constraintEqualToConstant:40],
        [_statusPlate.heightAnchor constraintEqualToConstant:40],
        [_statusIcon.centerXAnchor constraintEqualToAnchor:_statusPlate.centerXAnchor],
        [_statusIcon.centerYAnchor constraintEqualToAnchor:_statusPlate.centerYAnchor],
        [_statusIcon.widthAnchor constraintEqualToConstant:22],
        [_statusIcon.heightAnchor constraintEqualToConstant:22]
    ]];
    _titleLabel = [self pp_label:17 style:UIFontTextStyleHeadline bold:YES color:UIColor.ppTextPrimary];
    _titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    _storeBadgeLabel = [self pp_label:12 style:UIFontTextStyleFootnote bold:NO color:UIColor.ppTextSecondary];
    UIStackView *identity = [self pp_stack:@[_titleLabel, _storeBadgeLabel] axis:UILayoutConstraintAxisVertical spacing:2];

    _dismissButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_dismissButton setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    _dismissButton.tintColor = UIColor.ppTextSecondary;
    _dismissButton.accessibilityLabel = kLang(@"Close");
    _dismissButton.accessibilityIdentifier = @"cart.branch.dismiss";
    [_dismissButton addTarget:self action:@selector(pp_dismissTapped) forControlEvents:UIControlEventTouchUpInside];
    [_dismissButton.widthAnchor constraintEqualToConstant:PPTouchTargetMin].active = YES;
    [_dismissButton.heightAnchor constraintEqualToConstant:PPTouchTargetMin].active = YES;

    UIStackView *header = [self pp_stack:@[_statusPlate, identity, _dismissButton] axis:UILayoutConstraintAxisHorizontal spacing:PPSpaceSM];
    header.alignment = UIStackViewAlignmentTop;
    _subtitleLabel = [self pp_label:14 style:UIFontTextStyleSubheadline bold:NO color:UIColor.ppTextPrimary];
    _adjustmentLabel = [self pp_label:12 style:UIFontTextStyleFootnote bold:NO color:UIColor.ppTextSecondary];
    _adjustmentLabel.hidden = YES;
    _saveUnavailableButton = [self pp_actionWithTitle:kLang(@"cart_branch_orion_save") symbol:@"bookmark" destructive:NO selector:@selector(pp_saveUnavailableTapped)];
    _saveUnavailableButton.accessibilityIdentifier = @"cart.branch.save";
    _removeUnavailableButton = [self pp_actionWithTitle:kLang(@"cart_branch_orion_remove") symbol:@"trash" destructive:YES selector:@selector(pp_removeUnavailableTapped)];
    _removeUnavailableButton.accessibilityIdentifier = @"cart.branch.remove";
    _actionStackView = [self pp_stack:@[_saveUnavailableButton, _removeUnavailableButton] axis:UILayoutConstraintAxisHorizontal spacing:PPSpaceSM];
    _actionStackView.distribution = UIStackViewDistributionFillEqually;
    UIStackView *body = [self pp_stack:@[header, _subtitleLabel, _adjustmentLabel, _actionStackView] axis:UILayoutConstraintAxisVertical spacing:PPSpaceSM];
    [body setCustomSpacing:PPSpaceMD afterView:_subtitleLabel];
    [_containerView addSubview:body];
    [NSLayoutConstraint activateConstraints:@[
        [_containerView.topAnchor constraintEqualToAnchor:self.topAnchor constant:PPSpaceXS],
        [_containerView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:PPSpaceBase],
        [_containerView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-PPSpaceBase],
        [_containerView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-PPSpaceSM],
        [body.topAnchor constraintEqualToAnchor:_containerView.topAnchor constant:PPSpaceMD],
        [body.leadingAnchor constraintEqualToAnchor:_containerView.leadingAnchor constant:PPSpaceMD],
        [body.trailingAnchor constraintEqualToAnchor:_containerView.trailingAnchor constant:-PPSpaceMD],
        [body.bottomAnchor constraintEqualToAnchor:_containerView.bottomAnchor constant:-PPSpaceMD]
    ]];
    _actionStackView.hidden = YES;
}

- (void)prepareForAvailableWidth:(CGFloat)width {
    BOOL stack = width < 360 || UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    _actionStackView.axis = stack ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _actionStackView.distribution = stack ? UIStackViewDistributionFill : UIStackViewDistributionFillEqually;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (!_saveUnavailableButton || !_removeUnavailableButton) return;
    _containerView.layer.borderColor = [UIColor.ppSurfaceBorder resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    [self prepareForAvailableWidth:CGRectGetWidth(self.bounds)];
    for (UIButton *button in @[_saveUnavailableButton, _removeUnavailableButton]) {
        UIButtonConfiguration *config = button.configuration;
        NSString *title = config.attributedTitle.string ?: @"";
        config.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
            NSFontAttributeName:[[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:[GM boldFontWithSize:14]]
        }];
        button.configuration = config;
    }
}

- (void)configureWithBranchName:(NSString *)branchName
                outOfStockCount:(NSInteger)outOfStockCount
                   clampedCount:(NSInteger)clampedCount {
    NSString *cleanName = branchName.length ? branchName : kLang(@"Default Branch");
    _storeBadgeLabel.text = [NSString stringWithFormat:kLang(@"cart_branch_changed_title"), cleanName];
    BOOL blocked = outOfStockCount > 0;
    UIColor *status = blocked ? UIColor.ppError : (clampedCount > 0 ? UIColor.ppWarning : UIColor.ppSuccess);
    _statusIcon.image = [UIImage systemImageNamed:blocked ? @"exclamationmark.triangle.fill" : (clampedCount > 0 ? @"arrow.triangle.2.circlepath" : @"checkmark.circle.fill")];
    _statusIcon.tintColor = status;
    _statusPlate.backgroundColor = [status colorWithAlphaComponent:0.10];
    _titleLabel.text = kLang(blocked ? @"cart_branch_unavailable_checkout_blocked_title" : @"cart_branch_changed_title_notice");
    if (blocked) {
        _subtitleLabel.text = [NSString stringWithFormat:kLang(@"cart_branch_orion_blocked_detail"), (long)outOfStockCount];
    } else if (clampedCount > 0) {
        _subtitleLabel.text = [NSString stringWithFormat:kLang(@"cart_branch_clamped_notice"), (long)clampedCount];
    } else {
        _subtitleLabel.text = [NSString stringWithFormat:kLang(@"cart_branch_all_available"), cleanName];
    }
    _adjustmentLabel.hidden = !blocked || clampedCount <= 0;
    _adjustmentLabel.text = _adjustmentLabel.hidden ? nil : [NSString stringWithFormat:kLang(@"cart_branch_clamped_notice"), (long)clampedCount];
    _actionStackView.hidden = !blocked;
    _saveUnavailableButton.accessibilityHint = kLang(@"cart_branch_orion_save_hint");
    _removeUnavailableButton.accessibilityHint = kLang(@"cart_branch_orion_remove_hint");
}

- (void)pp_removeUnavailableTapped { if (self.onRemoveUnavailable) self.onRemoveUnavailable(); }
- (void)pp_saveUnavailableTapped { if (self.onSaveUnavailableToSavedForLater) self.onSaveUnavailableToSavedForLater(); }
- (void)pp_dismissTapped { if (self.onDismiss) self.onDismiss(); }

@end
