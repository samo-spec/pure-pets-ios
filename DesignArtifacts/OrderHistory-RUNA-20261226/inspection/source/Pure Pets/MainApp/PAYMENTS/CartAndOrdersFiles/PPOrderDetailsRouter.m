//
//  PPOrderDetailsRouter.m
//  Pure Pets
//

#import "PPOrderDetailsRouter.h"

@protocol PPOrderDetailsMissionControlRouting <NSObject>
- (instancetype)initWithOrder:(PPOrder *)order;
@optional
- (void)configureFulfillmentFocus:(NSString *)identifier;
- (void)configureEntryPresentationState:(NSInteger)state message:(nullable NSString *)message;
@end

#pragma mark - Order confirmation

typedef NS_ENUM(NSInteger, PPOrderSuccessAction) {
    PPOrderSuccessActionViewOrder,
    PPOrderSuccessActionContinueShopping,
    PPOrderSuccessActionHome
};

static NSString * _Nullable PPOrderSuccessFormattedTotal(PPOrder *order)
{
    if (!order) return nil;
    double total = MAX(0.0, order.totalAmount);
    if (total <= 0.0) {
        total = MAX(0.0, order.amount) + MAX(0.0, order.shippingFee);
    }
    if (total <= 0.0) return nil;
    NSString *currency = order.currency.length > 0 ? order.currency : @"QAR";
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.numberStyle = NSNumberFormatterDecimalStyle;
    formatter.minimumFractionDigits = 2;
    formatter.maximumFractionDigits = 2;
    formatter.usesGroupingSeparator = YES;
    NSString *number = [formatter stringFromNumber:@(total)] ?: [NSString stringWithFormat:@"%.2f", total];
    return [NSString stringWithFormat:@"%@ %@", number, currency];
}

static NSInteger PPOrderSuccessItemCount(PPOrder *order)
{
    if (![order.items isKindOfClass:NSArray.class] || order.items.count == 0) return 0;
    NSInteger totalCount = 0;
    for (id entry in order.items) {
        if ([entry isKindOfClass:NSDictionary.class]) {
            NSDictionary *dict = (NSDictionary *)entry;
            id qty = dict[@"quantity"] ?: dict[@"qty"];
            NSInteger parsed = [qty respondsToSelector:@selector(integerValue)] ? [qty integerValue] : 0;
            totalCount += (parsed > 0 ? parsed : 1);
        } else {
            totalCount += 1;
        }
    }
    return totalCount;
}

// GM adds one point to Beiruti. These sizes describe the rendered design at Large.
static UIFont *PPReceiptFont(CGFloat size, UIFontWeight weight, UIFontTextStyle style, UITraitCollection *traits)
{
    UIFont *font;
    if (weight == UIFontWeightBlack) {
        font = [GM BlackFontWithSize:size - 1.0];
    } else if (weight == UIFontWeightBold) {
        font = [GM boldFontWithSize:size - 1.0];
    } else {
        font = [GM MidFontWithSize:size - 1.0];
    }
    return [[UIFontMetrics metricsForTextStyle:style]
            scaledFontForFont:font ?: [UIFont systemFontOfSize:size weight:weight]
            compatibleWithTraitCollection:traits];
}

static UIColor *PPReceiptSuccessInk(void)
{
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        if (traits.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:142/255.0 green:223/255.0 blue:183/255.0 alpha:1];
        }
        return [UIColor colorWithRed:25/255.0 green:112/255.0 blue:78/255.0 alpha:1];
    }];
}

// A stack view can assign the final width after the controller's layout pass.
// Keep the stroke in the image view's own coordinate system, including in RTL.
@interface PPOrderSuccessCollarView : UIImageView
- (void)pp_finishCheck;
- (void)pp_animateCheckWithDuration:(NSTimeInterval)duration;
@end

@implementation PPOrderSuccessCollarView {
    CAShapeLayer *_checkLayer;
}

- (instancetype)initWithImage:(UIImage *)image
{
    self = [super initWithImage:image];
    if (!self) return nil;
    self.contentMode = UIViewContentModeScaleAspectFit;
    self.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    self.isAccessibilityElement = NO;

    // Both catalog appearances share the 130 x 144 drawing. Only the check is animated.
    _checkLayer = [CAShapeLayer layer];
    _checkLayer.fillColor = UIColor.clearColor.CGColor;
    _checkLayer.strokeColor = [UIColor colorWithRed:18/255.0 green:100/255.0 blue:71/255.0 alpha:1].CGColor;
    _checkLayer.strokeEnd = UIAccessibilityIsReduceMotionEnabled() ? 1.0 : 0.0;
    _checkLayer.lineCap = kCALineCapRound;
    _checkLayer.lineJoin = kCALineJoinRound;
    [self.layer addSublayer:_checkLayer];
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self pp_updateEmblemPaths];
}

- (void)pp_updateEmblemPaths
{
    CGRect bounds = self.bounds;
    if (!_checkLayer || CGRectIsEmpty(bounds) || CGRectEqualToRect(_checkLayer.frame, bounds)) return;

    // The SVG ring is at (65, 86.3) rotated -11 degrees about (65, 80).
    // Its pivot sits 8 units below the midpoint of the 130 x 144 viewBox.
    CGFloat width = CGRectGetWidth(bounds);
    CGFloat height = CGRectGetHeight(bounds);
    CGFloat scale = MIN(width / 130.0, height / 144.0);
    CGFloat angle = -11.0 * M_PI / 180.0;
    CGPoint ringCenter = CGPointMake(width * 0.5 - 6.3 * sin(angle) * scale,
                                     height * 0.5 + (8.0 + 6.3 * cos(angle)) * scale);

    // Center the full stroke, including both round caps, on the ring.
    UIBezierPath *tick = [UIBezierPath bezierPath];
    [tick moveToPoint:CGPointMake(-18.0, 0.55)];
    [tick addLineToPoint:CGPointMake(-6.3, 12.05)];
    [tick addLineToPoint:CGPointMake(18.0, -12.05)];
    [tick applyTransform:CGAffineTransformMake(scale, 0, 0, scale, ringCenter.x, ringCenter.y)];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _checkLayer.frame = bounds;
    _checkLayer.path = tick.CGPath;
    _checkLayer.lineWidth = 8.0 * scale;
    [CATransaction commit];
}

- (void)pp_finishCheck
{
    [_checkLayer removeAllAnimations];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _checkLayer.strokeEnd = 1.0;
    [CATransaction commit];
}

- (void)pp_animateCheckWithDuration:(NSTimeInterval)duration
{
    CABasicAnimation *check = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    check.fromValue = @0.0;
    check.toValue = @1.0;
    check.duration = duration;
    check.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_checkLayer addAnimation:check forKey:@"pp.receipt.check"];
}

@end

@interface PPOrderSuccessViewController : UIViewController
- (instancetype)initWithOrder:(PPOrder *)order
                      message:(nullable NSString *)message
                       finish:(void (^)(PPOrderSuccessAction action))finish;
@end

@implementation PPOrderSuccessViewController {
    NSString *_reference;
    NSString *_paymentCopy;
    NSString *_formattedTotal;
    NSString *_itemsCountText;
    BOOL _isCashOnDelivery;
    BOOL _hasCapturedPayment;
    void (^_finish)(PPOrderSuccessAction);

    UIScrollView *_scrollView;
    UIStackView *_contentStack;
    UIStackView *_actions;
    UIStackView *_secondaryRow;
    UIStackView *_secondaryContainer;
    UIView *_actionSeparator;
    UIButton *_homeButton;
    NSArray<NSLayoutConstraint *> *_pinnedConstraints;
    NSLayoutConstraint *_scrollToBottom;
    NSLayoutConstraint *_preferredWidth;
    NSLayoutConstraint *_maximumWidth;

    UILabel *_heading;
    PPOrderSuccessCollarView *_emblem;
    NSLayoutConstraint *_tagHeight;
    UILabel *_amountLabel;
    UIStackView *_orderRow;
    UIStackView *_referenceLine;
    UIControl *_referenceControl;
    UILabel *_referenceLabel;
    UILabel *_countLabel;
    UILabel *_copyLabel;
    UIImageView *_copyIcon;

    NSUInteger _copyResetToken;
    CGSize _layoutSize;
    BOOL _isActionsInScroll;
    BOOL _played;
    BOOL _finishing;
}

- (instancetype)initWithOrder:(PPOrder *)order
                      message:(NSString *)message
                       finish:(void (^)(PPOrderSuccessAction action))finish
{
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _reference = [[order displayOrderReference] copy];
        _isCashOnDelivery = [order isCashOnDelivery];
        _hasCapturedPayment = [order hasCapturedPayment];

        // A selected payment method alone does not establish capture.
        if (_hasCapturedPayment) {
            _paymentCopy = kLang(@"order_success_payment_badge_paid");
        } else if (_isCashOnDelivery) {
            _paymentCopy = kLang(@"order_success_payment_badge_cod");
        } else {
            _paymentCopy = kLang(@"order_success_payment_unknown");
        }

        _formattedTotal = [PPOrderSuccessFormattedTotal(order) copy];
        NSInteger itemCount = PPOrderSuccessItemCount(order);
        if (itemCount == 1) {
            _itemsCountText = [kLang(@"order_success_items_single") copy];
        } else if (itemCount > 1) {
            _itemsCountText = [[NSString stringWithFormat:kLang(@"order_success_items_count"), (long)itemCount] copy];
        }

        (void)message;
        _finish = [finish copy];
        self.modalPresentationStyle = UIModalPresentationFullScreen;
        self.modalInPresentation = YES;
    }
    return self;
}

#pragma mark - Receipt typography and layout

- (UILabel *)pp_label:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight
                style:(UIFontTextStyle)style color:(UIColor *)color
{
    UILabel *label = [[UILabel alloc] init];
    label.font = PPReceiptFont(size, weight, style, self.traitCollection);
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = color;
    label.text = text;
    label.numberOfLines = 0;
    label.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    label.textAlignment = Language.alignmentForCurrentLanguage;
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    return label;
}

- (UIStackView *)pp_stack:(NSArray<UIView *> *)items spacing:(CGFloat)spacing
{
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:items];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = spacing;
    return stack;
}

- (UIView *)pp_rule
{
    UIView *rule = [[UIView alloc] init];
    rule.backgroundColor = [UIColor ppSurfaceBorder];
    [rule.heightAnchor constraintEqualToConstant:1.0].active = YES;
    return rule;
}

#pragma mark - Collar tag

- (UIStackView *)pp_confirmation
{
    _emblem = [[PPOrderSuccessCollarView alloc] initWithImage:[UIImage imageNamed:@"OrderSuccessCollar"]];
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        _emblem.alpha = 0.4;
        _emblem.transform = CGAffineTransformMakeTranslation(0, 5);
    }
    _tagHeight = [_emblem.heightAnchor constraintEqualToConstant:147.0];
    _tagHeight.active = YES;
    [_emblem setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];

    _heading = [self pp_label:kLang(@"order_success_title") size:42.0 weight:UIFontWeightBlack
                       style:UIFontTextStyleLargeTitle color:AppPrimaryTextClr];
    _heading.textAlignment = NSTextAlignmentCenter;
    _heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *thanks = [self pp_label:kLang(@"order_success_subtitle") size:20.0 weight:UIFontWeightMedium
                               style:UIFontTextStyleBody color:AppSecondaryTextClr];
    thanks.textAlignment = NSTextAlignmentCenter;

    UIStackView *hero = [self pp_stack:@[_emblem, _heading, thanks] spacing:PPSpaceMDHalf];
    [hero setCustomSpacing:PPSpaceMD afterView:_emblem];
    return hero;
}

#pragma mark - Amount and payment

- (void)pp_updateAmountForWidth:(CGFloat)width
{
    if (!_amountLabel) return;
    // POSIX number and currency share one baseline, including in an Arabic receipt.
    NSRange separator = [_formattedTotal rangeOfString:@" "];
    UIFont *amount = PPReceiptFont(48.0, UIFontWeightBlack, UIFontTextStyleLargeTitle, self.traitCollection);
    UIFont *currency = PPReceiptFont(24.0, UIFontWeightBold, UIFontTextStyleTitle2, self.traitCollection);
    NSMutableParagraphStyle *paragraph = [[NSMutableParagraphStyle alloc] init];
    paragraph.baseWritingDirection = NSWritingDirectionLeftToRight;
    paragraph.alignment = NSTextAlignmentCenter;
    paragraph.lineBreakMode = NSLineBreakByWordWrapping;
    NSMutableAttributedString *value = [[NSMutableAttributedString alloc] initWithString:_formattedTotal
        attributes:@{NSFontAttributeName:amount, NSParagraphStyleAttributeName:paragraph}];
    if (separator.location != NSNotFound) {
        NSString *number = [_formattedTotal substringToIndex:separator.location];
        NSString *unit = [_formattedTotal substringFromIndex:NSMaxRange(separator)];
        CGFloat numberWidth = [number sizeWithAttributes:@{NSFontAttributeName:amount}].width;
        CGFloat unitWidth = [unit sizeWithAttributes:@{NSFontAttributeName:currency}].width;
        if (ceil(numberWidth + unitWidth + PPSpaceSM) > width) {
            [value replaceCharactersInRange:separator withString:@"\n"];
        }
        [value addAttribute:NSFontAttributeName value:currency
                      range:NSMakeRange(separator.location, value.length - separator.location)];
    }
    _amountLabel.attributedText = value;
}

- (UIView *)pp_payment
{
    UIStackView *payment = [self pp_stack:@[] spacing:PPSpaceMDHalf];
    if (_formattedTotal.length > 0) {
        if (!_hasCapturedPayment && !_isCashOnDelivery) {
            UILabel *caption = [self pp_label:kLang(@"Total") size:17.0 weight:UIFontWeightMedium
                                       style:UIFontTextStyleSubheadline color:AppSecondaryTextClr];
            caption.textAlignment = NSTextAlignmentCenter;
            [payment addArrangedSubview:caption];
        }
        _amountLabel = [[UILabel alloc] init];
        _amountLabel.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
        _amountLabel.textAlignment = NSTextAlignmentCenter;
        _amountLabel.textColor = AppPrimaryTextClr;
        _amountLabel.numberOfLines = 0;
        _amountLabel.accessibilityLabel = _formattedTotal;
        [_amountLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [payment addArrangedSubview:_amountLabel];
    }
    UILabel *paymentText = [self pp_label:_paymentCopy size:21.0 weight:UIFontWeightBold
                                     style:UIFontTextStyleHeadline
                                     color:_hasCapturedPayment ? PPReceiptSuccessInk() : AppPrimaryTextClr];
    paymentText.textAlignment = NSTextAlignmentCenter;
    [payment addArrangedSubview:paymentText];
    return payment;
}

#pragma mark - Reference and item count

- (void)pp_showCopied:(BOOL)copied
{
    UIColor *ink = copied ? PPReceiptSuccessInk() : [UIColor ppAccentText];
    _copyIcon.image = [UIImage systemImageNamed:copied ? @"checkmark" : @"doc.on.doc"];
    _copyIcon.tintColor = ink;
    _copyLabel.text = copied ? kLang(@"order_success_copied_short") : kLang(@"order_success_copy_short");
    _copyLabel.textColor = ink;
}

- (void)pp_referencePressed
{
    _referenceControl.alpha = 0.55;
}

- (void)pp_referenceReleased
{
    _referenceControl.alpha = 1.0;
}

- (UIView *)pp_reference
{
    UILabel *caption = [self pp_label:kLang(@"order_success_reference") size:17.0 weight:UIFontWeightMedium
                                style:UIFontTextStyleSubheadline color:AppSecondaryTextClr];
    _referenceLabel = [self pp_label:_reference size:20.5 weight:UIFontWeightBold
                               style:UIFontTextStyleHeadline color:AppPrimaryTextClr];
    _referenceLabel.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    _referenceLabel.textAlignment = Language.alignmentForCurrentLanguage;
    _referenceLabel.lineBreakMode = NSLineBreakByCharWrapping;
    [_referenceLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_referenceLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];

    _copyIcon = [[UIImageView alloc] init];
    _copyIcon.contentMode = UIViewContentModeScaleAspectFit;
    [_copyIcon.widthAnchor constraintEqualToConstant:PPSpaceLG].active = YES;
    [_copyIcon.heightAnchor constraintEqualToConstant:PPSpaceLG].active = YES;
    [_copyIcon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_copyIcon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _copyLabel = [self pp_label:@"" size:17.5 weight:UIFontWeightBold
                          style:UIFontTextStyleSubheadline color:[UIColor ppAccentText]];
    _copyLabel.numberOfLines = 1;
    _copyLabel.lineBreakMode = NSLineBreakByClipping;
    [_copyLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_copyLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self pp_showCopied:NO];

    UIStackView *copyAction = [self pp_stack:@[_copyIcon, _copyLabel] spacing:PPSpaceXS];
    copyAction.axis = UILayoutConstraintAxisHorizontal;
    copyAction.alignment = UIStackViewAlignmentCenter;
    [copyAction setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [copyAction setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _referenceLine = [self pp_stack:@[_referenceLabel, copyAction] spacing:PPSpaceMD];
    _referenceLine.axis = UILayoutConstraintAxisHorizontal;
    _referenceLine.alignment = UIStackViewAlignmentCenter;

    // The number and the copy affordance share one touch target and one VoiceOver stop.
    UIStackView *content = [self pp_stack:@[caption, _referenceLine] spacing:PPSpaceMDHalf];
    content.alignment = UIStackViewAlignmentLeading;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.userInteractionEnabled = NO;
    _referenceControl = [[UIControl alloc] init];
    _referenceControl.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    _referenceControl.isAccessibilityElement = YES;
    _referenceControl.accessibilityIdentifier = @"pp.order.success.copy-reference";
    _referenceControl.accessibilityTraits = UIAccessibilityTraitButton;
    _referenceControl.accessibilityLabel = kLang(@"order_success_copy_reference");
    _referenceControl.accessibilityValue = _reference;
    _referenceControl.accessibilityHint = kLang(@"order_success_copy_reference_hint");
    [_referenceControl setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [_referenceControl setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
    [_referenceControl addTarget:self action:@selector(pp_referencePressed)
                forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [_referenceControl addTarget:self action:@selector(pp_referenceReleased)
                forControlEvents:UIControlEventTouchDragExit | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_referenceControl addTarget:self action:@selector(pp_copyReference) forControlEvents:UIControlEventTouchUpInside];
    [_referenceControl addSubview:content];
    NSLayoutConstraint *contentTrailingFit = [content.trailingAnchor constraintLessThanOrEqualToAnchor:_referenceControl.trailingAnchor];
    NSLayoutConstraint *controlHugTrailing = [content.trailingAnchor constraintEqualToAnchor:_referenceControl.trailingAnchor];
    controlHugTrailing.priority = UILayoutPriorityDefaultLow;
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:_referenceControl.topAnchor constant:PPSpaceSM],
        [content.bottomAnchor constraintEqualToAnchor:_referenceControl.bottomAnchor constant:-PPSpaceSM],
        [content.leadingAnchor constraintEqualToAnchor:_referenceControl.leadingAnchor],
        contentTrailingFit,
        controlHugTrailing,
        [_referenceControl.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin]
    ]];
    return _referenceControl;
}

- (UIView *)pp_orderSummary
{
    _orderRow = [self pp_stack:@[] spacing:PPSpaceBase];
    if (_reference.length > 0) {
        [_orderRow addArrangedSubview:[self pp_reference]];
    }
    if (_itemsCountText.length > 0) {
        _countLabel = [self pp_label:_itemsCountText size:19.0 weight:UIFontWeightBold
                               style:UIFontTextStyleHeadline color:AppPrimaryTextClr];
        _countLabel.numberOfLines = 1;
        [_countLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_countLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_orderRow addArrangedSubview:_countLabel];
    }
    _orderRow.axis = UILayoutConstraintAxisHorizontal;
    _orderRow.alignment = UIStackViewAlignmentCenter;
    _orderRow.distribution = UIStackViewDistributionFill;
    _orderRow.layoutMarginsRelativeArrangement = YES;
    CGFloat padding = _referenceControl ? PPSpaceMD : PPSpaceLG;
    _orderRow.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(padding, 0, padding, 0);
    return [self pp_stack:@[[self pp_rule], _orderRow, [self pp_rule]] spacing:0];
}

- (UIView *)pp_nextStep
{
    UIImageView *symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"shippingbox"]];
    symbol.contentMode = UIViewContentModeScaleAspectFit;
    symbol.tintColor = AppSecondaryTextClr;
    symbol.isAccessibilityElement = NO;
    [symbol.widthAnchor constraintEqualToConstant:29.0].active = YES;
    [symbol.heightAnchor constraintEqualToAnchor:symbol.widthAnchor].active = YES;
    UILabel *title = [self pp_label:kLang(@"order_success_next_steps") size:21.0 weight:UIFontWeightBold
                              style:UIFontTextStyleHeadline color:AppPrimaryTextClr];
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *detail = [self pp_label:kLang(@"order_success_next_detail") size:18.5 weight:UIFontWeightMedium
                               style:UIFontTextStyleBody color:AppSecondaryTextClr];
    UIStackView *text = [self pp_stack:@[title, detail] spacing:PPSpaceMDHalf];
    UIStackView *row = [self pp_stack:@[symbol, text] spacing:PPSpaceBase];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentTop;
    return row;
}

#pragma mark - Actions

- (UIButton *)pp_button:(NSString *)title action:(SEL)action primary:(BOOL)primary color:(UIColor *)ink
{
    UIButtonConfiguration *configuration = primary ? [UIButtonConfiguration filledButtonConfiguration]
                                                  : [UIButtonConfiguration plainButtonConfiguration];
    configuration.title = title;
    configuration.titleLineBreakMode = NSLineBreakByWordWrapping;
    configuration.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    configuration.baseForegroundColor = ink;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceSM, PPSpaceBase, PPSpaceSM, PPSpaceBase);
    if (primary) {
        configuration.baseBackgroundColor = AppPrimaryClr;
        configuration.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    }
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    button.titleLabel.numberOfLines = 0;
    button.configurationUpdateHandler = ^(UIButton *control) {
        UIButtonConfiguration *updated = [control.configuration copy];
        UIFont *font = PPReceiptFont(primary ? 21.5 : 18.5, UIFontWeightBold, UIFontTextStyleBody, control.traitCollection);
        updated.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
            NSMutableDictionary *result = [attributes mutableCopy];
            result[NSFontAttributeName] = font;
            return result;
        };
        if (primary) {
            updated.baseBackgroundColor = control.isHighlighted ? [UIColor ppPressedAction] : AppPrimaryClr;
        }
        control.configuration = updated;
    };
    [button setNeedsUpdateConfiguration];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:(primary ? 58.0 : 50.0)].active = YES;
    [button setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_makeActions
{
    UIButton *viewOrder = [self pp_button:kLang(@"order_success_view_order") action:@selector(pp_viewOrder)
                                  primary:YES color:UIColor.whiteColor];
    UIButton *shop = [self pp_button:kLang(@"order_success_continue_shopping") action:@selector(pp_continueShopping)
                             primary:NO color:AppPrimaryTextClr];
    BOOL isAX = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    NSString *homeTitle = isAX ? kLang(@"order_success_home") : kLang(@"order_success_home_short");
    _homeButton = [self pp_button:homeTitle action:@selector(pp_home)
                          primary:NO color:AppSecondaryTextClr];
    _homeButton.accessibilityLabel = kLang(@"order_success_home");

    _actionSeparator = [[UIView alloc] init];
    _actionSeparator.backgroundColor = [UIColor ppSurfaceBorder];
    [_actionSeparator.widthAnchor constraintEqualToConstant:1.0].active = YES;
    NSLayoutConstraint *height = [_actionSeparator.heightAnchor constraintEqualToConstant:18.0];
    height.priority = UILayoutPriorityDefaultHigh;
    height.active = YES;
    _secondaryRow = [self pp_stack:@[shop, _actionSeparator, _homeButton] spacing:PPSpaceMD];
    _secondaryRow.axis = UILayoutConstraintAxisHorizontal;
    _secondaryRow.alignment = UIStackViewAlignmentCenter;
    _secondaryContainer = [self pp_stack:@[_secondaryRow] spacing:0];
    _secondaryContainer.alignment = UIStackViewAlignmentCenter;
    _actions = [self pp_stack:@[viewOrder, _secondaryContainer] spacing:10.0];
    _actions.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_actions];
}

#pragma mark - Layout

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor ppSurface];
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.view.accessibilityViewIsModal = YES;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(pp_reduceMotionChanged:)
                   name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(pp_applicationWillResignActive:)
                   name:UIApplicationWillResignActiveNotification object:nil];

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _scrollView.semanticContentAttribute = self.view.semanticContentAttribute;
    _scrollView.backgroundColor = [UIColor ppSurface];
    [self.view addSubview:_scrollView];

    // Equal outer and inner gaps use spare space. If text grows, only the gaps compress.
    UIView *start = [[UIView alloc] init];
    UIView *end = [[UIView alloc] init];
    [start.heightAnchor constraintEqualToConstant:0].active = YES;
    [end.heightAnchor constraintEqualToConstant:0].active = YES;
    _contentStack = [self pp_stack:@[start, [self pp_confirmation], [self pp_payment]] spacing:PPSpaceBase];
    if (_reference.length || _itemsCountText.length) {
        [_contentStack addArrangedSubview:[self pp_orderSummary]];
    }
    [_contentStack addArrangedSubview:[self pp_nextStep]];
    [_contentStack addArrangedSubview:end];
    _contentStack.distribution = UIStackViewDistributionEqualSpacing;
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_scrollView addSubview:_contentStack];
    [self pp_makeActions];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    UILayoutGuide *frame = _scrollView.frameLayoutGuide;
    UILayoutGuide *content = _scrollView.contentLayoutGuide;
    _preferredWidth = [_contentStack.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-2 * PPScreenMargin];
    _preferredWidth.priority = UILayoutPriorityRequired - 1;
    _maximumWidth = [_contentStack.widthAnchor constraintLessThanOrEqualToAnchor:frame.widthAnchor constant:-2 * PPScreenMargin];
    NSLayoutConstraint *preferredHeight = [_contentStack.heightAnchor constraintEqualToAnchor:frame.heightAnchor constant:-PPSpaceMD];
    preferredHeight.priority = UILayoutPriorityDefaultLow - 1;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [content.widthAnchor constraintEqualToAnchor:frame.widthAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:content.topAnchor],
        [_contentStack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-PPSpaceMD],
        [_contentStack.centerXAnchor constraintEqualToAnchor:frame.centerXAnchor],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
        _maximumWidth, _preferredWidth, preferredHeight
    ]];
    _scrollToBottom = [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor];
    _pinnedConstraints = @[
        [_scrollView.bottomAnchor constraintEqualToAnchor:_actions.topAnchor],
        [_actions.widthAnchor constraintEqualToAnchor:_contentStack.widthAnchor],
        [_actions.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [_actions.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-PPSpaceSM]
    ];
    [NSLayoutConstraint activateConstraints:_pinnedConstraints];
    [self pp_updateAdaptiveLayout];
}

- (void)pp_updateAdaptiveLayout
{
    if (!_actions) return;
    UITraitCollection *traits = self.traitCollection;
    BOOL accessible = UIContentSizeCategoryIsAccessibilityCategory(traits.preferredContentSizeCategory);
    CGFloat width = CGRectGetWidth(self.view.safeAreaLayoutGuide.layoutFrame);
    CGFloat height = CGRectGetHeight(self.view.safeAreaLayoutGuide.layoutFrame);
    if (width <= 0 || height <= 0 || CGSizeEqualToSize(_layoutSize, CGSizeMake(width, height))) return;
    _layoutSize = CGSizeMake(width, height);
    CGFloat margin = width >= 390.0 ? PPScreenMargin + PPSpaceSM : PPScreenMargin;
    CGFloat available = MIN(560.0, width - 2.0 * margin);
    [self pp_updateAmountForWidth:available];
    _preferredWidth.constant = -2.0 * margin;
    _maximumWidth.constant = -2.0 * margin;
    _tagHeight.constant = accessible || height < 570.0 ? 88.0 : (height < 760.0 ? 112.0 : 147.0);

    if (_referenceControl) {
        // Reserve for both copy states to keep the order number steady on repeated taps.
        NSDictionary *attributes = @{NSFontAttributeName:_copyLabel.font};
        CGFloat copyWidth = MAX([kLang(@"order_success_copy_short") sizeWithAttributes:attributes].width,
                                [kLang(@"order_success_copied_short") sizeWithAttributes:attributes].width);
        CGFloat numberWidth = [_reference sizeWithAttributes:@{NSFontAttributeName:_referenceLabel.font}].width;
        CGFloat lineWidth = ceil(numberWidth) + PPSpaceMD + PPSpaceLG + PPSpaceXS + ceil(copyWidth);
        CGFloat countWidth = _countLabel
            ? ceil([_itemsCountText sizeWithAttributes:@{NSFontAttributeName:_countLabel.font}].width) + PPSpaceBase
            : 0;
        BOOL stackCount = accessible || lineWidth + countWidth > available;
        BOOL stackCopy = accessible || lineWidth > available;
        _countLabel.numberOfLines = accessible ? 0 : 1;
        _copyLabel.numberOfLines = accessible ? 0 : 1;
        _orderRow.axis = stackCount ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
        _orderRow.alignment = stackCount ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
        _orderRow.spacing = stackCount ? PPSpaceXS : PPSpaceBase;
        _referenceLine.axis = stackCopy ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
        _referenceLine.alignment = stackCopy ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
        _referenceLine.spacing = stackCopy ? PPSpaceXS : PPSpaceMD;
    }

    UIFont *buttonFont = PPReceiptFont(18.5, UIFontWeightBold, UIFontTextStyleBody, traits);
    NSDictionary *titleAttributes = @{NSFontAttributeName:buttonFont};
    CGFloat titleWidth = [kLang(@"order_success_continue_shopping") sizeWithAttributes:titleAttributes].width
                       + [kLang(@"order_success_home_short") sizeWithAttributes:titleAttributes].width;
    BOOL stacked = accessible || ceil(titleWidth) + 4 * PPSpaceBase + 2 * PPSpaceMD + 1 > available;
    if (stacked != (_secondaryRow.axis == UILayoutConstraintAxisVertical)) {
        _secondaryRow.axis = stacked ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
        _actionSeparator.hidden = stacked;
        _secondaryRow.spacing = stacked ? PPSpaceXS : PPSpaceMD;
        _secondaryContainer.alignment = stacked ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
    }

    BOOL inlineActions = accessible || height < 500.0;
    if (inlineActions == _isActionsInScroll) return;
    _isActionsInScroll = inlineActions;
    if (inlineActions) {
        [NSLayoutConstraint deactivateConstraints:_pinnedConstraints];
        [_actions removeFromSuperview];
        [_contentStack insertArrangedSubview:_actions atIndex:_contentStack.arrangedSubviews.count - 1];
        _scrollToBottom.active = YES;
    } else {
        [_contentStack removeArrangedSubview:_actions];
        [_actions removeFromSuperview];
        _scrollToBottom.active = NO;
        [self.view addSubview:_actions];
        [NSLayoutConstraint activateConstraints:_pinnedConstraints];
    }
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self pp_updateAdaptiveLayout];
}

#pragma mark - Feedback

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_played) return;
    _played = YES;
    [self.view layoutIfNeeded];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _heading);
    UINotificationFeedbackGenerator *feedback = [[UINotificationFeedbackGenerator alloc] init];
    [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];

    [self pp_stopEmblemMotion];
    if (UIAccessibilityIsReduceMotionEnabled() || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    NSTimeInterval duration = 0.32;
    [_emblem pp_animateCheckWithDuration:duration];

    _emblem.transform = CGAffineTransformMakeTranslation(0, 5);
    _emblem.alpha = 0.4;
    [UIView animateWithDuration:duration delay:0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self->_emblem.transform = CGAffineTransformIdentity;
        self->_emblem.alpha = 1;
    } completion:nil];
}

- (void)pp_copyReference
{
    [self pp_referenceReleased];
    if (!_reference.length || _finishing) return;
    UIPasteboard.generalPasteboard.string = _reference;
    UINotificationFeedbackGenerator *feedback = [[UINotificationFeedbackGenerator alloc] init];
    [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self pp_showCopied:YES];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, kLang(@"order_success_reference_copied"));

    NSUInteger token = ++_copyResetToken;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.50 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PPOrderSuccessViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf->_copyResetToken != token || strongSelf->_finishing) return;
        [strongSelf pp_showCopied:NO];
    });
}

- (void)pp_reduceMotionChanged:(NSNotification *)notification
{
    if (UIAccessibilityIsReduceMotionEnabled()) [self pp_stopEmblemMotion];
}

- (void)pp_applicationWillResignActive:(NSNotification *)notification
{
    [self pp_stopEmblemMotion];
    ++_copyResetToken;
    [self pp_referenceReleased];
    if (_referenceControl) [self pp_showCopied:NO];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self pp_stopEmblemMotion];
}

- (void)pp_stopEmblemMotion
{
    [_emblem.layer removeAllAnimations];
    [_emblem pp_finishCheck];
    _emblem.transform = CGAffineTransformIdentity;
    _emblem.alpha = 1;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    if (!self.isViewLoaded) return;
    if (![previousTraitCollection.preferredContentSizeCategory isEqualToString:self.traitCollection.preferredContentSizeCategory]) {
        _layoutSize = CGSizeZero;
        UIButtonConfiguration *home = [_homeButton.configuration copy];
        home.title = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)
            ? kLang(@"order_success_home") : kLang(@"order_success_home_short");
        _homeButton.configuration = home;
        for (UIView *view in _secondaryRow.arrangedSubviews) {
            if ([view isKindOfClass:UIButton.class]) [(UIButton *)view setNeedsUpdateConfiguration];
        }
        [(UIButton *)_actions.arrangedSubviews.firstObject setNeedsUpdateConfiguration];
        [self.view setNeedsLayout];
    }
}

- (void)pp_viewOrder { [self pp_finishWithAction:PPOrderSuccessActionViewOrder]; }
- (void)pp_continueShopping { [self pp_finishWithAction:PPOrderSuccessActionContinueShopping]; }
- (void)pp_home { [self pp_finishWithAction:PPOrderSuccessActionHome]; }

- (void)pp_finishWithAction:(PPOrderSuccessAction)action
{
    if (_finishing) return;
    _finishing = YES;
    [self pp_stopEmblemMotion];
    void (^finish)(PPOrderSuccessAction) = _finish;
    _finish = nil;
    [self dismissViewControllerAnimated:!UIAccessibilityIsReduceMotionEnabled() completion:^{
        if (finish) finish(action);
    }];
}

@end

static void PPOrderSuccessGoHome(UIViewController *presenter)
{
    UINavigationController *navigation = presenter.navigationController;
    if (navigation.presentingViewController) {
        UIViewController *underlying = navigation.presentingViewController;
        [navigation dismissViewControllerAnimated:YES completion:^{
            PPOrderSuccessGoHome(underlying);
        }];
        return;
    }
    UITabBarController *tabs = presenter.tabBarController;
    if ([presenter isKindOfClass:UITabBarController.class]) tabs = (UITabBarController *)presenter;
    UIViewController *home = tabs.viewControllers.firstObject;
    if (home) {
        if ([home isKindOfClass:UINavigationController.class]) {
            [(UINavigationController *)home popToRootViewControllerAnimated:NO];
        }
        tabs.selectedIndex = 0;
        return;
    }
    if (navigation) [navigation popToRootViewControllerAnimated:YES];
    else if ([presenter isKindOfClass:UINavigationController.class]) [(UINavigationController *)presenter popToRootViewControllerAnimated:YES];
    else if (presenter.presentingViewController) [presenter dismissViewControllerAnimated:YES completion:nil];
}

static void PPOrderSuccessResumeShopping(UIViewController *presenter)
{
    UINavigationController *navigation = presenter.navigationController;
    NSArray<UIViewController *> *stack = navigation.viewControllers;
    NSUInteger index = stack ? [stack indexOfObject:presenter] : NSNotFound;
    if (index != NSNotFound) {
        while (index > 0) {
            UIViewController *previous = stack[--index];
            if ([previous isKindOfClass:NSClassFromString(@"CartViewController")] ||
                [previous isKindOfClass:NSClassFromString(@"PPSelectPaymentVC")]) continue;
            [navigation popToViewController:previous animated:YES];
            return;
        }
    }
    if (navigation.presentingViewController) {
        [navigation dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    PPOrderSuccessGoHome(presenter);
}

@implementation PPOrderDetailsRouter

+ (nullable NSString *)notificationRecipientForPayload:(NSDictionary<NSString *, id> *)payload
                                           inboxOwner:(nullable NSString *)owner
{
    NSArray *sources = @[payload, payload[@"meta"] ?: @{}, payload[@"data"] ?: @{}];
    NSString *recipient = owner;
    BOOL hasTargetUID = NO;
    for (NSDictionary *source in sources) {
        if (![source isKindOfClass:NSDictionary.class]) continue;
        for (NSString *key in @[@"targetUid", @"targetUserID", @"recipientUid"]) {
            NSString *value = source[key];
            if (!value) continue;
            if (![value isKindOfClass:NSString.class] || !value.length ||
                (recipient && ![recipient isEqualToString:value])) return nil;
            recipient = value;
            if ([key isEqualToString:@"targetUid"]) hasTargetUID = YES;
        }
    }
    if (!recipient.length || (!owner && !hasTargetUID)) return nil;
    NSString *actor = [@"user:" stringByAppendingString:recipient];
    for (NSDictionary *source in sources) {
        if (![source isKindOfClass:NSDictionary.class]) continue;
        NSString *key = source[@"targetActorKey"];
        if (key && (![key isKindOfClass:NSString.class] || (key.length && ![key isEqualToString:actor]))) return nil;
    }
    return [recipient copy];
}

+ (void)configureFulfillmentFocus:(NSString *)fulfillmentID onController:(UIViewController *)controller
{
    if (!fulfillmentID.length || [fulfillmentID containsString:@"/"]) return;
    if ([controller respondsToSelector:@selector(configureFulfillmentFocus:)]) {
        [(id<PPOrderDetailsMissionControlRouting>)controller configureFulfillmentFocus:fulfillmentID];
    }
}

+ (UIViewController *)controllerWithOrder:(PPOrder *)order
{
    return [self controllerWithOrder:order
              entryPresentationState:PPOrderDetailsEntryPresentationStateNone
                               message:nil];
}

+ (UIViewController *)controllerWithOrder:(PPOrder *)order
                   entryPresentationState:(PPOrderDetailsEntryPresentationState)state
                                    message:(NSString *)message
{
    Class missionControlClass = NSClassFromString(@"PPOrderDetailsMissionControlViewController");
    if (missionControlClass &&
        [missionControlClass isSubclassOfClass:UIViewController.class] &&
        [missionControlClass instancesRespondToSelector:@selector(initWithOrder:)]) {
        id<PPOrderDetailsMissionControlRouting> allocated = (id<PPOrderDetailsMissionControlRouting>)[missionControlClass alloc];
        UIViewController<PPOrderDetailsMissionControlRouting> *controller =
            (UIViewController<PPOrderDetailsMissionControlRouting> *)[allocated initWithOrder:order];
        if (controller) {
            if ([controller respondsToSelector:@selector(configureEntryPresentationState:message:)]) {
                [controller configureEntryPresentationState:state message:message];
            }
            return controller;
        }
    }

    NSLog(@"[PPOrderMission] SwiftUI route unavailable; using preserved legacy fallback (class=%@).",
          missionControlClass ? NSStringFromClass(missionControlClass) : @"missing");
    OrderDetailsViewController *legacyController =
        [[OrderDetailsViewController alloc] initWithOrder:order];
    legacyController.order = order;
    legacyController.entryPresentationState = state;
    legacyController.entryPresentationMessage = message;
    return legacyController;
}

+ (BOOL)presentCheckoutSuccessFrom:(UIViewController *)presenter
                             order:(PPOrder *)order
                           message:(NSString *)message
{
    if (!order || order.orderId.length == 0 || !presenter.viewIfLoaded.window || presenter.presentedViewController) return NO;
    if (presenter.navigationController && presenter.navigationController.topViewController != presenter) return NO;
    __weak UIViewController *weakPresenter = presenter;
    PPOrderSuccessViewController *receipt = [[PPOrderSuccessViewController alloc] initWithOrder:order message:message finish:^(PPOrderSuccessAction action) {
        UIViewController *source = weakPresenter;
        if (!source) return;
        if (action == PPOrderSuccessActionHome) PPOrderSuccessGoHome(source);
        else if (action == PPOrderSuccessActionContinueShopping) PPOrderSuccessResumeShopping(source);
        // View order simply reveals the already-authoritative details screen.
    }];
    [presenter presentViewController:receipt animated:!UIAccessibilityIsReduceMotionEnabled() completion:nil];
    return YES;
}

@end
