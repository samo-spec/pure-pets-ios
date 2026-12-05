//
//  PPProfileAddressCell.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 4/9/26.
//



#import "PPProfileAddressCell.h"

@interface PPProfileAddressCell ()
@property (nonatomic, assign) BOOL pp_didSetupViews;
@property (nonatomic, strong) UIView *locationPlate;
@property (nonatomic, strong) UIImageView *locationIcon;
- (void)pp_commonInit;
@end

@implementation PPProfileAddressCell

- (instancetype)init
{
    return [self initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) {
        return nil;
    }

    [self pp_commonInit];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (!self) {
        return nil;
    }

    [self pp_commonInit];
    return self;
}

- (void)pp_commonInit
{
    if (self.pp_didSetupViews) {
        return;
    }
    self.pp_didSetupViews = YES;

    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    self.contentView.semanticContentAttribute = PPProfileCurrentSemanticAttribute();

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [GM boldFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    titleLabel.numberOfLines = 0;
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:titleLabel.font];
    [self.contentView addSubview:titleLabel];
    self.titleLabel = titleLabel;

    UILabel *badgeLabel = [[UILabel alloc] init];
    badgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    badgeLabel.font = [GM boldFontWithSize:11.0] ?: [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
    badgeLabel.textColor = [UIColor ppAccentText];
    badgeLabel.backgroundColor = [(AppPrimaryClr ?: UIColor.labelColor) colorWithAlphaComponent:0.12];
    badgeLabel.textAlignment = NSTextAlignmentCenter;
    badgeLabel.adjustsFontForContentSizeCategory = YES;
    badgeLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2] scaledFontForFont:badgeLabel.font];
    [badgeLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [badgeLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    badgeLabel.layer.cornerRadius = 10.0;
    badgeLabel.layer.masksToBounds = YES;
    badgeLabel.text = kLang(@"Default");
    [self.contentView addSubview:badgeLabel];
    self.badgeLabel = badgeLabel;

    UILabel *detailLabel = [[UILabel alloc] init];
    detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
    detailLabel.font = [GM MidFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    detailLabel.textColor = [UIColor secondaryLabelColor];
    detailLabel.numberOfLines = 0;
    detailLabel.adjustsFontForContentSizeCategory = YES;
    detailLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:detailLabel.font];
    [self.contentView addSubview:detailLabel];
    self.detailLabel = detailLabel;

    UIImageView *chevronView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:PPProfileForwardChevronSymbolName()]];
    chevronView.translatesAutoresizingMaskIntoConstraints = NO;
    chevronView.tintColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.75];
    chevronView.contentMode = UIViewContentModeScaleAspectFit;
    [self.contentView addSubview:chevronView];
    self.chevronView = chevronView;

    UIView *locationPlate = [UIView new];
    locationPlate.translatesAutoresizingMaskIntoConstraints = NO;
    locationPlate.backgroundColor = [(AppPrimaryClr ?: UIColor.labelColor) colorWithAlphaComponent:0.09];
    locationPlate.layer.cornerRadius = PPCornerSmall;
    locationPlate.layer.cornerCurve = kCACornerCurveContinuous;
    locationPlate.accessibilityElementsHidden = YES;
    UIImageView *location = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"mappin.and.ellipse"]];
    location.translatesAutoresizingMaskIntoConstraints = NO;
    location.tintColor = AppPrimaryClr;
    location.contentMode = UIViewContentModeScaleAspectFit;
    [locationPlate addSubview:location];
    [self.contentView addSubview:locationPlate];
    self.locationPlate = locationPlate;
    self.locationIcon = location;
    UIView *badgeSpacer = [UIView new];
    [badgeSpacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *badgeRow = [[UIStackView alloc] initWithArrangedSubviews:@[badgeLabel, badgeSpacer]];
    badgeRow.axis = UILayoutConstraintAxisHorizontal;
    badgeRow.alignment = UIStackViewAlignmentCenter;
    badgeRow.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    badgeRow.distribution = UIStackViewDistributionFill;
    UIStackView *addressIdentityStack = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, detailLabel, badgeRow]];
    addressIdentityStack.translatesAutoresizingMaskIntoConstraints = NO;
    addressIdentityStack.axis = UILayoutConstraintAxisVertical;
    addressIdentityStack.spacing = PPSpaceXS;
    [self.contentView addSubview:addressIdentityStack];
    [NSLayoutConstraint activateConstraints:@[
        [locationPlate.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:14],
        [locationPlate.topAnchor constraintEqualToAnchor:addressIdentityStack.topAnchor],
        [locationPlate.widthAnchor constraintEqualToConstant:36],
        [locationPlate.heightAnchor constraintEqualToConstant:36],
        [location.centerXAnchor constraintEqualToAnchor:locationPlate.centerXAnchor],
        [location.centerYAnchor constraintEqualToAnchor:locationPlate.centerYAnchor],
        [location.widthAnchor constraintEqualToConstant:20],
        [location.heightAnchor constraintEqualToConstant:20],
        [addressIdentityStack.leadingAnchor constraintEqualToAnchor:locationPlate.trailingAnchor constant:10],
        [addressIdentityStack.trailingAnchor constraintEqualToAnchor:chevronView.leadingAnchor constant:-10],
        [addressIdentityStack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:14],
        [addressIdentityStack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-14],
        [locationPlate.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentView.bottomAnchor constant:-14],
        [badgeLabel.widthAnchor constraintGreaterThanOrEqualToConstant:64],
        [badgeLabel.heightAnchor constraintGreaterThanOrEqualToConstant:20],
        [chevronView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [chevronView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-14],
        [chevronView.widthAnchor constraintEqualToConstant:14],
        [chevronView.heightAnchor constraintEqualToConstant:14]
    ]];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
}

- (void)configureWithAddress:(PPAddressModel *)address
{
    self.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    self.contentView.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    NSString *title = address.fullName.length > 0 ? address.fullName : (address.locatioName.length > 0 ? address.locatioName : kLang(@"Shipping Addresses"));
    self.titleLabel.text = title ?: @"";
    self.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.detailLabel.text = address.displayName ?: @"";
    self.detailLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.locationPlate.backgroundColor = address.isDefault ? [UIColor ppSoftRose] : [UIColor ppSecondarySurface];
    self.locationIcon.tintColor = address.isDefault ? [UIColor ppAccentText] : AppSecondaryTextClr;
    self.locationIcon.image = [UIImage systemImageNamed:address.isDefault ? @"house.fill" : @"mappin.and.ellipse"];
    self.badgeLabel.hidden = !address.isDefault;
    self.badgeLabel.superview.hidden = !address.isDefault;
    self.accessibilityLabel = [@[self.titleLabel.text ?: @"", self.detailLabel.text ?: @"", address.isDefault ? (kLang(@"Default") ?: @"") : @""] componentsJoinedByString:@", "];
    self.titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    self.chevronView.image = [UIImage systemImageNamed:PPProfileForwardChevronSymbolName()];
}

@end
