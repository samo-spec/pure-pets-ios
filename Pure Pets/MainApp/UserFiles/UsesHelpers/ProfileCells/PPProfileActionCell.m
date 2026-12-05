//
//  PPProfileActionCell.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 4/9/26.
//


#import "PPProfileActionCell.h"

@interface PPProfileActionCell ()
@property (nonatomic, assign) BOOL pp_didSetupViews;
@property (nonatomic, strong) UIView *actionIconPlate;
@property (nonatomic, strong) UIImageView *actionChevron;
@end

@implementation PPProfileActionCell

#pragma mark - Initializers

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        [self pp_commonInit];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) {
        [self pp_commonInit];
    }
    return self;
}

#pragma mark - Setup

- (void)pp_commonInit
{
    if (self.pp_didSetupViews) {
        return;
    }
    self.pp_didSetupViews = YES;

    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.preservesSuperviewLayoutMargins = NO;
    self.contentView.preservesSuperviewLayoutMargins = NO;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    self.contentView.semanticContentAttribute = PPProfileCurrentSemanticAttribute();

    UIImageView *iconView = [[UIImageView alloc] init];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = AppPrimaryClr ?: UIColor.systemOrangeColor;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    UIView *plate = [UIView new];
    plate.translatesAutoresizingMaskIntoConstraints = NO;
    plate.layer.cornerRadius = PPCornerSmall;
    plate.layer.cornerCurve = kCACornerCurveContinuous;
    plate.accessibilityElementsHidden = YES;
    [plate addSubview:iconView];
    [self.contentView addSubview:plate];
    self.actionIconPlate = plate;
    self.iconView = iconView;

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:[GM boldFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold]];
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.textColor = AppPrimaryClr ?: UIColor.systemOrangeColor;
    titleLabel.numberOfLines = 0;
    [self.contentView addSubview:titleLabel];
    self.titleLabel = titleLabel;

    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:PPProfileForwardChevronSymbolName()]];
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    chevron.contentMode = UIViewContentModeScaleAspectFit;
    chevron.tintColor = UIColor.secondaryLabelColor;
    chevron.accessibilityElementsHidden = YES;
    [self.contentView addSubview:chevron];
    self.actionChevron = chevron;
    [NSLayoutConstraint activateConstraints:@[
        [plate.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:PPSpaceMD],
        [plate.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [plate.widthAnchor constraintEqualToConstant:32.0],
        [plate.heightAnchor constraintEqualToConstant:32.0],
        [iconView.centerXAnchor constraintEqualToAnchor:plate.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:18.0],
        [iconView.heightAnchor constraintEqualToConstant:18.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:plate.trailingAnchor constant:10.0],
        [titleLabel.trailingAnchor constraintEqualToAnchor:chevron.leadingAnchor constant:-8.0],
        [titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:PPSpaceMD],
        [titleLabel.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-PPSpaceMD],
        [chevron.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-PPSpaceMD],
        [chevron.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor],
        [chevron.widthAnchor constraintEqualToConstant:12.0],
        [chevron.heightAnchor constraintEqualToConstant:12.0],
        [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:56.0],
    ]];
}

#pragma mark - Reuse

- (void)prepareForReuse
{
    [super prepareForReuse];
    self.iconView.image = nil;
    self.titleLabel.text = nil;
    self.accessibilityIdentifier = nil;
    self.accessibilityLabel = nil;
    self.actionChevron.hidden = NO;
}

#pragma mark - Public

- (void)configureWithTitle:(NSString *)title iconName:(NSString *)iconName
{
    self.semanticContentAttribute = GM.setSemantic;
    self.contentView.semanticContentAttribute =GM.setSemantic;
    self.titleLabel.text = title ?: @"";
    BOOL destructive = [iconName isEqualToString:@"rectangle.portrait.and.arrow.right"];
    UIColor *ink = destructive ? AppErrorClr : [UIColor ppAccentText];
    self.titleLabel.textColor = destructive ? ink : (AppPrimaryTextClr ?: UIColor.labelColor);
    self.iconView.tintColor = ink;
    self.actionIconPlate.backgroundColor = destructive ? UIColor.clearColor : [UIColor ppSecondarySurface];
    self.actionChevron.hidden = destructive;
    self.actionChevron.image = [UIImage systemImageNamed:PPProfileForwardChevronSymbolName()];
    self.accessibilityLabel = title;
    self.isAccessibilityElement = YES;
    self.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.iconView.image = [UIImage systemImageNamed:iconName ?: @"plus"];
}

@end
