//
//  PPPaymentMethodCell.m
//  Pure Pets
//

#import "PPPaymentMethodCell.h"
#import "PaymentMethod.h"
#import "UserPaymentInstrument.h"

// A single choice row for the two quick methods, the disclosure and the complete list.
// Selection and model writes belong to the controller, including VoiceOver activation.
@interface PPPaymentMethodCell ()
@property (nonatomic, strong) UIView *iconContainerView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UIImageView *indicator;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIView *separator;
@property (nonatomic, assign) BOOL currentSelectionState;
@property (nonatomic, assign) BOOL disclosure;
@end

@implementation PPPaymentMethodCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.isAccessibilityElement = YES;
    self.contentView.backgroundColor = AppSurfColor;
    PPApplyContinuousCorners(self.contentView, PPCornerCard);
    self.contentView.clipsToBounds = YES;

    self.iconContainerView = [UIView new];
    self.iconView = [UIImageView new];
    self.iconView.contentMode = UIViewContentModeScaleAspectFit;
    self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.iconContainerView addSubview:self.iconView];
    self.titleLabel = [UILabel new];
    self.subtitleLabel = [UILabel new];
    self.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    for (UILabel *label in @[self.titleLabel, self.subtitleLabel]) {
        label.adjustsFontForContentSizeCategory = YES;
        label.numberOfLines = 0;
        [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    }
    self.subtitleLabel.textColor = AppSecondaryTextClr;
    self.indicator = [UIImageView new];
    self.indicator.contentMode = UIViewContentModeScaleAspectFit;
    UIStackView *copy = [[UIStackView alloc] initWithArrangedSubviews:@[self.titleLabel, self.subtitleLabel]];
    copy.axis = UILayoutConstraintAxisVertical;
    copy.spacing = PPSpaceXXS;
    UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[self.iconContainerView, copy, self.indicator]];
    line.alignment = UIStackViewAlignmentCenter;
    line.spacing = PPSpaceSM;
    [line setCustomSpacing:0 afterView:self.iconContainerView];
    line.semanticContentAttribute = self.semanticContentAttribute;
    line.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:line];
    self.separator = [UIView new];
    self.separator.translatesAutoresizingMaskIntoConstraints = NO;
    self.separator.backgroundColor = [UIColor ppSurfaceBorder];
    [self.contentView addSubview:self.separator];
    [NSLayoutConstraint activateConstraints:@[
        [self.iconContainerView.widthAnchor constraintEqualToConstant:52.0],
        [self.iconContainerView.heightAnchor constraintEqualToConstant:44.0],
        [self.iconView.centerXAnchor constraintEqualToAnchor:self.iconContainerView.centerXAnchor],
        [self.iconView.centerYAnchor constraintEqualToAnchor:self.iconContainerView.centerYAnchor],
        [self.iconView.widthAnchor constraintEqualToConstant:PPSpaceXL],
        [self.iconView.heightAnchor constraintEqualToConstant:PPSpaceXL],
        [self.indicator.heightAnchor constraintEqualToConstant:PPSpaceXL],
        [self.indicator.widthAnchor constraintEqualToConstant:PPSpaceXL],
        [line.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
        [line.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-PPSpaceBase],
        [line.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [line.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.topAnchor constant:PPSpaceXXS],
        [copy.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.topAnchor constant:PPSpaceSM],
        [self.separator.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale],
        [self.separator.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
        [self.separator.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:PPSpaceBase],
        [self.separator.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-PPSpaceBase]
    ]];
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.instrument = nil;
    self.method = nil;
    self.indexPath = nil;
    self.delegate = nil;
    self.showsMethodDetails = NO;
    self.disclosure = NO;
    self.currentSelectionState = NO;
    self.titleLabel.text = nil;
    self.subtitleLabel.text = nil;
    self.iconView.image = nil;
    self.indicator.image = nil;
    [self.indicator.layer removeAllAnimations];
    self.accessibilityLabel = nil;
    self.accessibilityValue = nil;
    self.accessibilityHint = nil;
    self.accessibilityIdentifier = nil;
}

- (void)groupFirst:(BOOL)first last:(BOOL)last {
    self.contentView.layer.maskedCorners = (first ? kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner : 0)
        | (last ? kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner : 0);
    self.separator.hidden = last;
}

- (void)pp_applyFonts:(UITraitCollection *)traits {
    self.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline]
        scaledFontForFont:[GM boldFontWithSize:PPFontTitle3] compatibleWithTraitCollection:traits];
    self.subtitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
        scaledFontForFont:[GM MidFontWithSize:PPFontCallout] compatibleWithTraitCollection:traits];
}

- (NSString *)pp_maskedSummary:(UserPaymentInstrument *)instrument {
    NSString *digits = [[instrument.displaySummary componentsSeparatedByCharactersInSet:
        NSCharacterSet.decimalDigitCharacterSet.invertedSet] componentsJoinedByString:@""];
    if (digits.length < 4) return @"";
    return [NSString stringWithFormat:@"\u2066•••• %@\u2069", [digits substringFromIndex:digits.length - 4]];
}

- (void)pp_bindInstrument:(UserPaymentInstrument *)instrument
                   method:(PaymentMethod *)method
                     list:(BOOL)list {
    self.instrument = instrument;
    self.method = method;
    self.disclosure = !instrument;
    NSString *identifier = instrument.methodID.lowercaseString ?: @"";
    BOOL cash = method.type == PaymentMethodTypeCash || [identifier isEqualToString:@"cash"] ||
                [identifier isEqualToString:@"cod"] || [identifier isEqualToString:@"cash_on_delivery"];
    BOOL saved = instrument && ![instrument.instrumentID hasPrefix:@"builtin_"] &&
                              ![instrument.instrumentID hasPrefix:@"built_in_"];
    NSString *symbol = @"creditcard";
    NSString *title = kLang(list ? @"payment_method_name_card" : @"checkout_user_card");
    if (!instrument) {
        title = kLang(@"checkout_user_other");
        symbol = @"ellipsis";
    } else if (cash) {
        title = kLang(@"payment_method_name_cash");
        symbol = @"banknote";
    } else if ([identifier isEqualToString:@"applepay"]) {
        title = kLang(@"checkout_user_name_apple");
        symbol = @"wallet.pass";
    } else if ([identifier isEqualToString:@"ooredoo"]) {
        title = kLang(@"payment_method_name_ooredoo");
        symbol = @"iphone";
    } else if ([identifier isEqualToString:@"naps"]) {
        title = kLang(@"checkout_user_name_naps");
    } else if (saved) {
        title = kLang(@"checkout_user_saved_method");
    }
    NSString *details = list && instrument ? (cash ? kLang(@"payment_cash_delivery_desc") : kLang(@"checkout_user_bank")) : nil;
    if (saved) {
        NSString *mask = [self pp_maskedSummary:instrument];
        details = instrument.isDefault ? nil : kLang(@"checkout_user_default");
        if (mask.length) title = [NSString stringWithFormat:@"%@ · %@", title, mask];
    }
    self.titleLabel.text = title;
    self.subtitleLabel.text = details;
    self.subtitleLabel.hidden = details.length == 0;
    self.iconView.image = [UIImage systemImageNamed:symbol withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:PPFontTitle2 weight:UIImageSymbolWeightRegular]];
    self.accessibilityIdentifier = !instrument ? @"checkout.otherMethods" :
        [@"checkout.method." stringByAppendingString:(saved ? @"saved" : identifier)];
}

- (void)configureWithInstrument:(UserPaymentInstrument *)instrument
                         method:(PaymentMethod *)method
                      indexPath:(NSIndexPath *)indexPath {
    self.indexPath = indexPath;
    [self pp_applyFonts:self.traitCollection];
    [self pp_bindInstrument:instrument method:method list:self.showsMethodDetails];
    [self updateSelectionState:NO animated:NO];
}

- (CGFloat)heightForInstrument:(UserPaymentInstrument *)instrument
                       method:(PaymentMethod *)method
                        width:(CGFloat)width
              traitCollection:(UITraitCollection *)traits {
    [self pp_applyFonts:traits];
    [self pp_bindInstrument:instrument method:method list:self.showsMethodDetails];
    CGFloat textWidth = MAX(1, width - PPButtonHeightLG - PPSpaceSM - PPSpaceXL - PPSpaceBase);
    CGSize size = CGSizeMake(textWidth, CGFLOAT_MAX);
    CGFloat textHeight = [self.titleLabel sizeThatFits:size].height;
    if (!self.subtitleLabel.hidden) textHeight += PPSpaceXXS + [self.subtitleLabel sizeThatFits:size].height;
    return MAX(PPButtonHeightMD, ceil(textHeight) + PPSpaceBase);
}

- (void)updateSelectionState:(BOOL)isSelected animated:(BOOL)animated {
    self.currentSelectionState = isSelected && !self.disclosure;
    UIColor *ink = self.currentSelectionState ? AppPrimaryClr : AppPrimaryTextClr;
    self.titleLabel.textColor = ink;
    self.iconView.tintColor = self.disclosure ? AppSecondaryTextClr : ink;
    void (^refresh)(void) = ^{
        self.indicator.image = self.disclosure ? [UIImage systemImageNamed:@"chevron.forward"] :
            [UIImage systemImageNamed:self.currentSelectionState ? @"checkmark.circle.fill" : @"circle"
                   withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:PPSpaceXL weight:UIImageSymbolWeightRegular]];
        self.indicator.tintColor = self.currentSelectionState ? AppPrimaryClr : AppSecondaryTextClr;
    };
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView transitionWithView:self.indicator duration:PPAnimDurationFast
                           options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionBeginFromCurrentState
                        animations:refresh completion:nil];
    } else {
        refresh();
    }
    [self pp_updateAccessibilityText];
}

- (void)pp_updateAccessibilityText {
    NSString *label = self.titleLabel.text ?: @"";
    self.accessibilityLabel = self.subtitleLabel.hidden ? label :
        [NSString stringWithFormat:@"%@, %@", label, self.subtitleLabel.text];
    self.accessibilityHint = self.currentSelectionState || self.disclosure ? nil : kLang(@"payment_method_tap_to_choose");
    self.accessibilityTraits = UIAccessibilityTraitButton | (self.currentSelectionState ? UIAccessibilityTraitSelected : 0);
}

+ (UIColor *)accentColorForMethod:(PaymentMethod *)method {
    return AppPrimaryClr;
}

@end
