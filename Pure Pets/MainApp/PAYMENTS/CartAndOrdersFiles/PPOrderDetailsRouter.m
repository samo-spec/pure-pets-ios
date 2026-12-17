//
//  PPOrderDetailsRouter.m
//  Pure Pets
//

#import "PPOrderDetailsRouter.h"

@protocol PPOrderDetailsMissionControlRouting <NSObject>
- (instancetype)initWithOrder:(PPOrder *)order;
@optional
- (void)configureEntryPresentationState:(NSInteger)state message:(nullable NSString *)message;
@end


#pragma mark - AXIOM confirmed order sanctuary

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

@interface PPOrderSuccessViewController : UIViewController
- (instancetype)initWithOrder:(PPOrder *)order
                      message:(nullable NSString *)message
                       finish:(void (^)(PPOrderSuccessAction action))finish;
@end

@implementation PPOrderSuccessViewController {
    NSString *_reference;
    NSString *_paymentCopy;
    NSString *_paymentBadgeCopy;
    NSString *_formattedTotal;
    NSString *_itemsCountText;
    BOOL _isCashOnDelivery;
    BOOL _hasCapturedPayment;
    void (^_finish)(PPOrderSuccessAction);

    UIScrollView *_scrollView;
    UIStackView *_contentStack;
    UIView *_actionDock;
    UIStackView *_dockInnerStack;
    UIStackView *_secondaryRowStack;
    UIStackView *_ledgerRowStack;
    UIStackView *_referenceHeaderStack;
    UIControl *_referenceTapControl;

    UILabel *_heading;
    UIView *_emblem;
    UIView *_emblemHolder;
    CAShapeLayer *_checkLayer;
    UIButton *_copyButton;
    UIButton *_primaryButton;
    UIButton *_continueButton;
    UIButton *_homeButton;

    NSLayoutConstraint *_scrollBottomToDockConstraint;
    NSLayoutConstraint *_scrollBottomToSafeAreaConstraint;
    NSLayoutConstraint *_continueWidthRatioConstraint;
    NSLayoutConstraint *_emblemWidthConstraint;
    NSLayoutConstraint *_emblemHeightConstraint;
    NSLayoutConstraint *_emblemHolderHeightConstraint;

    NSUInteger _copyResetToken;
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

        // Payment language is strictly model-derived. A selected method is not proof of capture.
        if (_isCashOnDelivery) {
            _paymentCopy = _hasCapturedPayment
                ? kLang(@"order_paid_success_subtitle")
                : kLang(@"checkout_cod_success_subtitle");
        } else if (_hasCapturedPayment) {
            _paymentCopy = kLang(@"order_paid_success_subtitle");
        } else {
            _paymentCopy = kLang(@"order_success_payment_unknown");
        }

        if (_hasCapturedPayment) {
            _paymentBadgeCopy = kLang(@"order_success_payment_badge_paid");
        } else if (_isCashOnDelivery) {
            _paymentBadgeCopy = kLang(@"order_success_payment_badge_cod");
        } else {
            _paymentBadgeCopy = kLang(@"order_success_payment_badge_pending");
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

#pragma mark - Typography & Surface Primitives

- (UIColor *)pp_accentInkColor
{
    return [UIColor ppAccentText] ?: AppPrimaryClr;
}

- (UILabel *)pp_label:(NSString *)text size:(CGFloat)size bold:(BOOL)bold
                 style:(UIFontTextStyle)style color:(UIColor *)color
{
    UILabel *label = [[UILabel alloc] init];
    UIFont *base = bold ? [GM boldFontWithSize:size] : [GM MidFontWithSize:size];
    UIFont *fallback = [UIFont systemFontOfSize:size weight:bold ? UIFontWeightBold : UIFontWeightRegular];
    label.font = [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:base ?: fallback];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = color ?: UIColor.labelColor;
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

- (UIView *)pp_card:(UIView *)content insets:(NSDirectionalEdgeInsets)insets
{
    UIView *card = [[UIView alloc] init];
    card.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    card.backgroundColor = AppCardColor ?: UIColor.secondarySystemBackgroundColor;
    card.layer.cornerRadius = PPCornerCard;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1.0;
    [card pp_setBorderColor:[[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.95]];
    [card pp_setShadowColor:UIColor.blackColor];
    card.layer.shadowOpacity = 0.04;
    card.layer.shadowRadius = 16.0;
    card.layer.shadowOffset = CGSizeMake(0, 6);

    content.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:card.topAnchor constant:insets.top],
        [content.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-insets.bottom],
        [content.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:insets.leading],
        [content.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-insets.trailing]
    ]];
    return card;
}

- (UIView *)pp_iconPlate:(NSString *)symbol
                    tint:(UIColor *)tint
              background:(UIColor *)background
                  border:(UIColor *)border
             borderWidth:(CGFloat)borderWidth
                    size:(CGFloat)size
                  radius:(CGFloat)radius
{
    UIView *plate = [[UIView alloc] init];
    plate.translatesAutoresizingMaskIntoConstraints = NO;
    plate.backgroundColor = background ?: [(tint ?: AppPrimaryClr) colorWithAlphaComponent:0.10];
    plate.layer.cornerRadius = radius;
    plate.layer.cornerCurve = kCACornerCurveContinuous;
    plate.layer.borderWidth = borderWidth;
    [plate pp_setBorderColor:border ?: [(tint ?: AppPrimaryClr) colorWithAlphaComponent:0.16]];

    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:size * 0.44
                                                                                         weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:symCfg]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = tint ?: AppPrimaryClr;
    icon.isAccessibilityElement = NO;
    [plate addSubview:icon];

    [NSLayoutConstraint activateConstraints:@[
        [plate.widthAnchor constraintEqualToConstant:size],
        [plate.heightAnchor constraintEqualToConstant:size],
        [icon.centerXAnchor constraintEqualToAnchor:plate.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor]
    ]];
    return plate;
}

- (UIView *)pp_statusPill:(NSString *)text tint:(UIColor *)tint background:(UIColor *)background
{
    UIView *pill = [[UIView alloc] init];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.backgroundColor = background;
    pill.layer.cornerRadius = 11.0;
    pill.layer.cornerCurve = kCACornerCurveContinuous;

    UILabel *label = [self pp_label:text size:PPFontCaption1 bold:YES style:UIFontTextStyleCaption1 color:tint];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.numberOfLines = 1;
    [label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [pill addSubview:label];

    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:pill.topAnchor constant:3.0],
        [label.bottomAnchor constraintEqualToAnchor:pill.bottomAnchor constant:-3.0],
        [label.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:9.0],
        [label.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-9.0]
    ]];
    return pill;
}

#pragma mark - Pixel-Locked Architectural Journey Row

- (UIView *)pp_journeyRow:(NSString *)title
                   symbol:(NSString *)symbol
                confirmed:(BOOL)confirmed
                     last:(BOOL)last
{
    // Middle row is the next expected milestone without overstating provider acceptance.
    BOOL isNext = !confirmed && !last;
    UIColor *accentInk = [self pp_accentInkColor];
    UIColor *plateTint = confirmed ? AppSuccessClr : (isNext ? accentInk : AppSecondaryTextClr);
    UIColor *plateBg = confirmed
        ? [AppSuccessClr colorWithAlphaComponent:0.12]
        : (isNext ? (AppCardColor ?: UIColor.secondarySystemBackgroundColor)
                  : ([UIColor ppWarmPorcelain] ?: UIColor.secondarySystemBackgroundColor));
    UIColor *plateBorder = confirmed
        ? [AppSuccessClr colorWithAlphaComponent:0.28]
        : (isNext ? [AppPrimaryClr colorWithAlphaComponent:0.85]
                  : [[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.95]);
    CGFloat plateBorderWidth = isNext ? 1.5 : 1.0;

    UIView *row = [[UIView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    if (isNext) {
        row.backgroundColor = [[UIColor ppSoftRose] colorWithAlphaComponent:0.32];
        row.layer.cornerRadius = 15.0;
        row.layer.cornerCurve = kCACornerCurveContinuous;
        row.layer.borderWidth = 1.0;
        [row pp_setBorderColor:[AppPrimaryClr colorWithAlphaComponent:0.22]];
    }

    // Fixed 36pt leading rail guarantees pixel-locked vertical alignment across all 3 rows in RTL, LTR, and AX5.
    UIView *rail = [[UIView alloc] init];
    rail.translatesAutoresizingMaskIntoConstraints = NO;
    rail.isAccessibilityElement = NO;
    [row addSubview:rail];

    UIView *iconPlate = [self pp_iconPlate:symbol
                                      tint:plateTint
                                background:plateBg
                                    border:plateBorder
                               borderWidth:plateBorderWidth
                                      size:34.0
                                    radius:11.0];
    [rail addSubview:iconPlate];

    if (!confirmed) {
        UIView *topConnector = [[UIView alloc] init];
        topConnector.translatesAutoresizingMaskIntoConstraints = NO;
        topConnector.backgroundColor = isNext
            ? [AppPrimaryClr colorWithAlphaComponent:0.24]
            : [[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.95];
        [rail insertSubview:topConnector belowSubview:iconPlate];
        [NSLayoutConstraint activateConstraints:@[
            [topConnector.topAnchor constraintEqualToAnchor:rail.topAnchor],
            [topConnector.bottomAnchor constraintEqualToAnchor:iconPlate.topAnchor],
            [topConnector.centerXAnchor constraintEqualToAnchor:rail.centerXAnchor],
            [topConnector.widthAnchor constraintEqualToConstant:2.0]
        ]];
    }

    if (!last) {
        UIView *bottomConnector = [[UIView alloc] init];
        bottomConnector.translatesAutoresizingMaskIntoConstraints = NO;
        bottomConnector.backgroundColor = confirmed
            ? [AppPrimaryClr colorWithAlphaComponent:0.24]
            : [[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.95];
        [rail insertSubview:bottomConnector belowSubview:iconPlate];
        [NSLayoutConstraint activateConstraints:@[
            [bottomConnector.topAnchor constraintEqualToAnchor:iconPlate.bottomAnchor],
            [bottomConnector.bottomAnchor constraintEqualToAnchor:rail.bottomAnchor],
            [bottomConnector.centerXAnchor constraintEqualToAnchor:rail.centerXAnchor],
            [bottomConnector.widthAnchor constraintEqualToConstant:2.0]
        ]];
    }

    UILabel *label = [self pp_label:title
                               size:PPFontCallout
                               bold:(confirmed || isNext)
                              style:UIFontTextStyleBody
                              color:(confirmed || isNext) ? AppPrimaryTextClr : AppSecondaryTextClr];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [label setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [row addSubview:label];

    CGFloat verticalPad = isNext ? 10.0 : 8.0;
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:isNext ? 54.0 : 48.0],

        [rail.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:10.0],
        [rail.topAnchor constraintEqualToAnchor:row.topAnchor],
        [rail.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
        [rail.widthAnchor constraintEqualToConstant:36.0],

        [iconPlate.centerXAnchor constraintEqualToAnchor:rail.centerXAnchor],
        [iconPlate.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],

        [label.leadingAnchor constraintEqualToAnchor:rail.trailingAnchor constant:PPSpaceMD],
        [label.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-PPSpaceMD],
        [label.topAnchor constraintGreaterThanOrEqualToAnchor:row.topAnchor constant:verticalPad],
        [label.bottomAnchor constraintLessThanOrEqualToAnchor:row.bottomAnchor constant:-verticalPad],
        [label.centerYAnchor constraintEqualToAnchor:row.centerYAnchor]
    ]];

    return row;
}

#pragma mark - Buttons

- (UIButton *)pp_button:(NSString *)title
                 symbol:(NSString *)symbol
                 action:(SEL)action
                  style:(NSInteger)style
{
    BOOL primary = style == 0;
    BOOL tertiary = style == 2;
    UIButtonConfiguration *configuration = [UIButtonConfiguration filledButtonConfiguration];
    configuration.title = title;
    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:primary ? 16.0 : 15.0
                                                                                         weight:UIImageSymbolWeightSemibold];
    configuration.image = [UIImage systemImageNamed:symbol withConfiguration:symCfg];
    configuration.imagePlacement = NSDirectionalRectEdgeLeading;
    configuration.imagePadding = PPSpaceSM;
    configuration.titleLineBreakMode = NSLineBreakByWordWrapping;
    configuration.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    configuration.baseForegroundColor = primary
        ? UIColor.whiteColor
        : (tertiary ? AppSecondaryTextClr : AppPrimaryTextClr);
    configuration.baseBackgroundColor = primary
        ? AppPrimaryClr
        : (tertiary
           ? ([UIColor ppWarmPorcelain] ?: UIColor.secondarySystemBackgroundColor)
           : (AppCardColor ?: UIColor.secondarySystemBackgroundColor));
    configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    configuration.background.cornerRadius = primary ? PPCornerMedium : 16.0;
    if (!primary) {
        configuration.background.strokeWidth = 1.0;
        configuration.background.strokeColor = [UIColor ppSurfaceBorder];
    }
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 14.0, 10.0, 14.0);

    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    button.configurationUpdateHandler = ^(UIButton *control) {
        UIButtonConfiguration *updated = [control.configuration copy];
        UIFont *base = [GM boldFontWithSize:primary ? PPFontBody : PPFontCallout]
            ?: [UIFont systemFontOfSize:primary ? 17.0 : 15.0 weight:UIFontWeightSemibold];
        UIFont *scaled = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
                          scaledFontForFont:base
                          compatibleWithTraitCollection:control.traitCollection];
        updated.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
            NSMutableDictionary *result = [attributes mutableCopy];
            result[NSFontAttributeName] = scaled;
            return result;
        };
        if (control.isHighlighted) {
            updated.baseBackgroundColor = primary
                ? ([UIColor ppPressedAction] ?: AppPrimaryClr)
                : [[UIColor ppSoftRose] colorWithAlphaComponent:0.55];
        } else {
            updated.baseBackgroundColor = primary
                ? AppPrimaryClr
                : (tertiary
                   ? ([UIColor ppWarmPorcelain] ?: UIColor.secondarySystemBackgroundColor)
                   : (AppCardColor ?: UIColor.secondarySystemBackgroundColor));
        }
        control.configuration = updated;
    };
    [button setNeedsUpdateConfiguration];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:primary ? 54.0 : 46.0].active = YES;
    if (primary) {
        [button pp_setShadowColor:AppPrimaryClr];
        button.layer.shadowOpacity = 0.22;
        button.layer.shadowRadius = 14.0;
        button.layer.shadowOffset = CGSizeMake(0, 6);
    }
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIButton *)pp_copyButton
{
    UIButtonConfiguration *configuration = [UIButtonConfiguration filledButtonConfiguration];
    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:13.0
                                                                                         weight:UIImageSymbolWeightSemibold];
    configuration.title = kLang(@"order_success_copy_short");
    configuration.image = [UIImage systemImageNamed:@"doc.on.doc" withConfiguration:symCfg];
    configuration.imagePlacement = NSDirectionalRectEdgeLeading;
    configuration.imagePadding = 5.0;
    configuration.baseForegroundColor = [self pp_accentInkColor];
    configuration.baseBackgroundColor = [AppPrimaryClr colorWithAlphaComponent:0.09];
    configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    configuration.background.cornerRadius = 13.0;
    configuration.background.strokeWidth = 1.0;
    configuration.background.strokeColor = [AppPrimaryClr colorWithAlphaComponent:0.22];
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(8.0, 12.0, 8.0, 12.0);

    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    button.accessibilityLabel = kLang(@"order_success_copy_reference");
    button.accessibilityHint = kLang(@"order_success_copy_reference_hint");
    button.accessibilityIdentifier = @"pp.order.success.copy-reference";
    button.configurationUpdateHandler = ^(UIButton *control) {
        UIButtonConfiguration *updated = [control.configuration copy];
        UIFont *base = [GM boldFontWithSize:PPFontSubheadline]
            ?: [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        UIFont *scaled = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
                          scaledFontForFont:base
                          compatibleWithTraitCollection:control.traitCollection];
        updated.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
            NSMutableDictionary *result = [attributes mutableCopy];
            result[NSFontAttributeName] = scaled;
            return result;
        };
        control.configuration = updated;
    };
    [button setNeedsUpdateConfiguration];
    [button setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [button setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [button addTarget:self action:@selector(pp_copyReference) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

#pragma mark - Minimal Success Emblem (C5 Pattern)

- (UIView *)pp_makeEmblem
{
    UIView *holder = [[UIView alloc] init];
    holder.isAccessibilityElement = NO;
    holder.accessibilityElementsHidden = YES;
    holder.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    _emblemHolder = holder;
    _emblemHolderHeightConstraint = [holder.heightAnchor constraintEqualToConstant:68.0];
    _emblemHolderHeightConstraint.active = YES;

    _emblem = [[UIView alloc] initWithFrame:CGRectZero];
    _emblem.translatesAutoresizingMaskIntoConstraints = NO;
    BOOL isDark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    _emblem.backgroundColor = [AppSuccessClr colorWithAlphaComponent:isDark ? 0.18 : 0.13];
    _emblem.layer.cornerRadius = 32.0;
    _emblem.layer.cornerCurve = kCACornerCurveContinuous;
    [holder addSubview:_emblem];

    _emblemWidthConstraint = [_emblem.widthAnchor constraintEqualToConstant:64.0];
    _emblemHeightConstraint = [_emblem.heightAnchor constraintEqualToConstant:64.0];

    [NSLayoutConstraint activateConstraints:@[
        [_emblem.centerXAnchor constraintEqualToAnchor:holder.centerXAnchor],
        [_emblem.centerYAnchor constraintEqualToAnchor:holder.centerYAnchor],
        _emblemWidthConstraint,
        _emblemHeightConstraint
    ]];

    _checkLayer = [CAShapeLayer layer];
    _checkLayer.fillColor = UIColor.clearColor.CGColor;
    _checkLayer.strokeColor = [AppSuccessClr resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _checkLayer.lineWidth = 3.8;
    _checkLayer.lineCap = kCALineCapRound;
    _checkLayer.lineJoin = kCALineJoinRound;
    [_emblem.layer addSublayer:_checkLayer];

    if (!UIAccessibilityIsReduceMotionEnabled()) {
        _checkLayer.strokeEnd = 0.0;
        _emblem.transform = CGAffineTransformMakeScale(0.90, 0.90);
    } else {
        _checkLayer.strokeEnd = 1.0;
    }
    return holder;
}

- (void)pp_updateEmblemPaths
{
    CGFloat side = CGRectGetWidth(_emblem.bounds);
    if (side <= 0.0) return;
    _emblem.layer.cornerRadius = side * 0.5;

    UIBezierPath *check = [UIBezierPath bezierPath];
    [check moveToPoint:CGPointMake(side * 0.31, side * 0.52)];
    [check addLineToPoint:CGPointMake(side * 0.44, side * 0.65)];
    [check addLineToPoint:CGPointMake(side * 0.70, side * 0.37)];
    _checkLayer.frame = _emblem.bounds;
    _checkLayer.path = check.CGPath;
}

#pragma mark - View Lifecycle

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = AppBackgroundClr ?: UIColor.systemBackgroundColor;
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.view.accessibilityViewIsModal = YES;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_reduceMotionChanged)
                                                 name:UIAccessibilityReduceMotionStatusDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_applicationWillResignActive)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.backgroundColor = AppBackgroundClr ?: UIColor.systemBackgroundColor;
    [self.view addSubview:_scrollView];

    // 1. Minimal C5 Top Success Emblem + Centered Title & Subtitle
    UIView *emblem = [self pp_makeEmblem];
    _heading = [self pp_label:kLang(@"order_success_title")
                         size:PPFontTitle1
                         bold:YES
                        style:UIFontTextStyleTitle1
                        color:AppPrimaryTextClr];
    _heading.textAlignment = NSTextAlignmentCenter;
    _heading.accessibilityTraits |= UIAccessibilityTraitHeader;

    UILabel *subheading = [self pp_label:kLang(@"order_success_subtitle")
                                    size:PPFontCallout
                                    bold:NO
                                   style:UIFontTextStyleBody
                                   color:AppSecondaryTextClr];
    subheading.textAlignment = NSTextAlignmentCenter;

    UIStackView *hero = [self pp_stack:@[emblem, _heading, subheading] spacing:4.0];
    [hero setCustomSpacing:10.0 afterView:emblem];
    hero.layoutMarginsRelativeArrangement = YES;
    hero.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(10.0, 0.0, 4.0, 0.0);

    // 2. Unified Authoritative Order Receipt Card
    NSMutableArray<UIView *> *receiptSections = [NSMutableArray array];

    if (_reference.length > 0) {
        UILabel *caption = [self pp_label:kLang(@"order_success_reference")
                                     size:PPFontFootnote
                                     bold:YES
                                    style:UIFontTextStyleFootnote
                                    color:AppSecondaryTextClr];

        UILabel *reference = [self pp_label:_reference
                                       size:PPFontTitle3
                                       bold:YES
                                      style:UIFontTextStyleTitle3
                                      color:AppPrimaryTextClr];
        reference.numberOfLines = 0;
        reference.lineBreakMode = NSLineBreakByCharWrapping;
        // Isolate LTR code characters while aligning flush-leading under the localized label.
        reference.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
        reference.textAlignment = Language.alignmentForCurrentLanguage;

        _copyButton = [self pp_copyButton];

        UIStackView *referenceText = [self pp_stack:@[caption, reference] spacing:2.0];
        referenceText.translatesAutoresizingMaskIntoConstraints = NO;
        referenceText.userInteractionEnabled = NO;

        _referenceTapControl = [[UIControl alloc] init];
        _referenceTapControl.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
        _referenceTapControl.isAccessibilityElement = NO;
        [_referenceTapControl setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [_referenceTapControl addTarget:self action:@selector(pp_copyReference) forControlEvents:UIControlEventTouchUpInside];
        [_referenceTapControl addSubview:referenceText];
        [NSLayoutConstraint activateConstraints:@[
            [referenceText.topAnchor constraintEqualToAnchor:_referenceTapControl.topAnchor],
            [referenceText.bottomAnchor constraintEqualToAnchor:_referenceTapControl.bottomAnchor],
            [referenceText.leadingAnchor constraintEqualToAnchor:_referenceTapControl.leadingAnchor],
            [referenceText.trailingAnchor constraintEqualToAnchor:_referenceTapControl.trailingAnchor]
        ]];

        _referenceHeaderStack = [[UIStackView alloc] initWithArrangedSubviews:@[_referenceTapControl, _copyButton]];
        _referenceHeaderStack.axis = UILayoutConstraintAxisHorizontal;
        _referenceHeaderStack.alignment = UIStackViewAlignmentCenter;
        _referenceHeaderStack.spacing = PPSpaceMD;
        _referenceHeaderStack.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];

        [receiptSections addObject:_referenceHeaderStack];
    }

    // Conditional confirmed ledger snapshot (strictly omitted if total/items are absent).
    if (_formattedTotal.length > 0 || _itemsCountText.length > 0) {
        UIView *ledgerBar = [[UIView alloc] init];
        ledgerBar.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
        ledgerBar.backgroundColor = [UIColor ppWarmPorcelain] ?: UIColor.secondarySystemBackgroundColor;
        ledgerBar.layer.cornerRadius = 13.0;
        ledgerBar.layer.cornerCurve = kCACornerCurveContinuous;

        NSString *leadingText = kLang(@"order_success_confirmed_total");
        if (_itemsCountText.length > 0) {
            leadingText = [NSString stringWithFormat:@"%@ · %@", leadingText, _itemsCountText];
        }
        UILabel *ledgerMeta = [self pp_label:leadingText
                                        size:PPFontFootnote
                                        bold:YES
                                       style:UIFontTextStyleFootnote
                                       color:AppSecondaryTextClr];
        [ledgerMeta setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

        NSMutableArray<UIView *> *ledgerItems = [NSMutableArray arrayWithObject:ledgerMeta];
        if (_formattedTotal.length > 0) {
            UILabel *amountLabel = [self pp_label:_formattedTotal
                                             size:PPFontBody
                                             bold:YES
                                            style:UIFontTextStyleHeadline
                                            color:AppPrimaryTextClr];
            amountLabel.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
            amountLabel.numberOfLines = 1;
            [amountLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [amountLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [ledgerItems addObject:amountLabel];
        }

        _ledgerRowStack = [[UIStackView alloc] initWithArrangedSubviews:ledgerItems];
        _ledgerRowStack.axis = UILayoutConstraintAxisHorizontal;
        _ledgerRowStack.alignment = UIStackViewAlignmentCenter;
        _ledgerRowStack.spacing = PPSpaceSM;
        _ledgerRowStack.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
        _ledgerRowStack.translatesAutoresizingMaskIntoConstraints = NO;
        [ledgerBar addSubview:_ledgerRowStack];

        [NSLayoutConstraint activateConstraints:@[
            [_ledgerRowStack.topAnchor constraintEqualToAnchor:ledgerBar.topAnchor constant:9.0],
            [_ledgerRowStack.bottomAnchor constraintEqualToAnchor:ledgerBar.bottomAnchor constant:-9.0],
            [_ledgerRowStack.leadingAnchor constraintEqualToAnchor:ledgerBar.leadingAnchor constant:12.0],
            [_ledgerRowStack.trailingAnchor constraintEqualToAnchor:ledgerBar.trailingAnchor constant:-12.0]
        ]];
        [receiptSections addObject:ledgerBar];
    } else if (receiptSections.count > 0) {
        UIView *divider = [[UIView alloc] init];
        divider.translatesAutoresizingMaskIntoConstraints = NO;
        divider.backgroundColor = [[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.80];
        [divider.heightAnchor constraintEqualToConstant:1.0].active = YES;
        [receiptSections addObject:divider];
    }

    // Payment truth row with semantic pill.
    UIColor *payTint = _hasCapturedPayment
        ? AppSuccessClr
        : (_isCashOnDelivery ? [self pp_accentInkColor] : AppSecondaryTextClr);
    UIColor *paySoft = _hasCapturedPayment
        ? [AppSuccessClr colorWithAlphaComponent:0.12]
        : (_isCashOnDelivery ? [AppPrimaryClr colorWithAlphaComponent:0.09]
                             : ([UIColor ppWarmPorcelain] ?: UIColor.secondarySystemBackgroundColor));
    NSString *paySymbol = _hasCapturedPayment
        ? @"checkmark.seal.fill"
        : (_isCashOnDelivery ? @"banknote" : @"creditcard");

    UIView *paymentIcon = [self pp_iconPlate:paySymbol
                                        tint:payTint
                                  background:paySoft
                                      border:[[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.90]
                                 borderWidth:1.0
                                        size:40.0
                                      radius:13.0];

    UILabel *paymentCaption = [self pp_label:kLang(@"order_success_payment_label")
                                        size:PPFontFootnote
                                        bold:YES
                                       style:UIFontTextStyleFootnote
                                       color:AppSecondaryTextClr];
    [paymentCaption setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIView *paymentBadge = [self pp_statusPill:_paymentBadgeCopy tint:payTint background:paySoft];

    UIStackView *paymentHeader = [[UIStackView alloc] initWithArrangedSubviews:@[paymentCaption, paymentBadge]];
    paymentHeader.axis = UILayoutConstraintAxisHorizontal;
    paymentHeader.alignment = UIStackViewAlignmentCenter;
    paymentHeader.spacing = PPSpaceSM;
    paymentHeader.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];

    UILabel *paymentValue = [self pp_label:_paymentCopy
                                      size:PPFontSubheadline
                                      bold:NO
                                     style:UIFontTextStyleBody
                                     color:AppPrimaryTextClr];

    UIStackView *paymentText = [self pp_stack:@[paymentHeader, paymentValue] spacing:3.0];
    UIStackView *paymentRow = [[UIStackView alloc] initWithArrangedSubviews:@[paymentIcon, paymentText]];
    paymentRow.axis = UILayoutConstraintAxisHorizontal;
    paymentRow.alignment = UIStackViewAlignmentCenter;
    paymentRow.spacing = PPSpaceMD;
    paymentRow.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [receiptSections addObject:paymentRow];

    UIView *receiptCard = [self pp_card:[self pp_stack:receiptSections spacing:PPSpaceMD]
                                 insets:NSDirectionalEdgeInsetsMake(14.0, 16.0, 14.0, 16.0)];

    // 3. Pixel-Locked Architectural Journey Card
    UILabel *journeyTitle = [self pp_label:kLang(@"order_success_next_steps")
                                      size:PPFontTitle3
                                      bold:YES
                                     style:UIFontTextStyleTitle3
                                     color:AppPrimaryTextClr];
    journeyTitle.accessibilityTraits |= UIAccessibilityTraitHeader;

    UILabel *journeySubtitle = [self pp_label:kLang(@"order_success_journey_subtitle")
                                         size:PPFontFootnote
                                         bold:NO
                                        style:UIFontTextStyleFootnote
                                        color:AppSecondaryTextClr];

    UIStackView *journeyHeading = [self pp_stack:@[journeyTitle, journeySubtitle] spacing:2.0];
    journeyHeading.layoutMarginsRelativeArrangement = YES;
    journeyHeading.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 4.0, 0, 4.0);

    UIStackView *journeyRows = [self pp_stack:@[
        [self pp_journeyRow:kLang(@"order_success_received") symbol:@"checkmark" confirmed:YES last:NO],
        [self pp_journeyRow:kLang(@"order_success_preparation") symbol:@"shippingbox" confirmed:NO last:NO],
        [self pp_journeyRow:kLang(@"order_success_delivery") symbol:@"car" confirmed:NO last:YES]
    ] spacing:0.0];

    UIImageView *hintIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"info.circle"]];
    hintIcon.translatesAutoresizingMaskIntoConstraints = NO;
    hintIcon.contentMode = UIViewContentModeScaleAspectFit;
    hintIcon.tintColor = AppSecondaryTextClr;
    hintIcon.isAccessibilityElement = NO;
    [hintIcon.widthAnchor constraintEqualToConstant:15.0].active = YES;
    [hintIcon.heightAnchor constraintEqualToConstant:15.0].active = YES;

    UILabel *hintLabel = [self pp_label:kLang(@"order_success_tracking_hint")
                                   size:PPFontFootnote
                                   bold:NO
                                  style:UIFontTextStyleFootnote
                                  color:AppSecondaryTextClr];

    UIStackView *hintRow = [[UIStackView alloc] initWithArrangedSubviews:@[hintIcon, hintLabel]];
    hintRow.axis = UILayoutConstraintAxisHorizontal;
    hintRow.alignment = UIStackViewAlignmentCenter;
    hintRow.spacing = PPSpaceSM;
    hintRow.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    hintRow.layoutMarginsRelativeArrangement = YES;
    hintRow.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(8.0, 11.0, 8.0, 11.0);
    hintRow.backgroundColor = [UIColor ppWarmPorcelain] ?: UIColor.secondarySystemBackgroundColor;
    hintRow.layer.cornerRadius = 12.0;
    hintRow.layer.cornerCurve = kCACornerCurveContinuous;

    UIView *journeyCard = [self pp_card:[self pp_stack:@[journeyHeading, journeyRows, hintRow] spacing:10.0]
                                 insets:NSDirectionalEdgeInsetsMake(14.0, 14.0, 12.0, 14.0)];

    // 4. Adaptive Action Dock (Pinned above bottom safe area at standard sizes; joins scroll stack at AX1-AX5)
    _primaryButton = [self pp_button:kLang(@"view_order_status")
                              symbol:@"shippingbox.fill"
                              action:@selector(pp_viewOrder)
                               style:0];
    _continueButton = [self pp_button:kLang(@"continue_shopping")
                               symbol:@"cart"
                               action:@selector(pp_continueShopping)
                                style:1];
    _homeButton = [self pp_button:kLang(@"order_success_home_short")
                           symbol:@"house"
                           action:@selector(pp_home)
                            style:2];
    _homeButton.accessibilityLabel = kLang(@"order_success_home");

    _secondaryRowStack = [[UIStackView alloc] initWithArrangedSubviews:@[_continueButton, _homeButton]];
    _secondaryRowStack.axis = UILayoutConstraintAxisHorizontal;
    _secondaryRowStack.alignment = UIStackViewAlignmentFill;
    _secondaryRowStack.spacing = PPSpaceSM;
    _secondaryRowStack.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    _continueWidthRatioConstraint = [_continueButton.widthAnchor constraintEqualToAnchor:_homeButton.widthAnchor multiplier:1.45];
    _continueWidthRatioConstraint.priority = UILayoutPriorityDefaultHigh;
    _continueWidthRatioConstraint.active = YES;

    _dockInnerStack = [self pp_stack:@[_primaryButton, _secondaryRowStack] spacing:PPSpaceSM];
    _dockInnerStack.translatesAutoresizingMaskIntoConstraints = NO;

    _actionDock = [[UIView alloc] init];
    _actionDock.translatesAutoresizingMaskIntoConstraints = NO;
    _actionDock.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    _actionDock.backgroundColor = [(AppBackgroundClr ?: UIColor.systemBackgroundColor) colorWithAlphaComponent:0.96];
    [self.view addSubview:_actionDock];

    UIView *dockHairline = [[UIView alloc] init];
    dockHairline.translatesAutoresizingMaskIntoConstraints = NO;
    dockHairline.backgroundColor = [[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.85];
    [_actionDock addSubview:dockHairline];
    [_actionDock addSubview:_dockInnerStack];

    _contentStack = [self pp_stack:@[hero, receiptCard, journeyCard] spacing:12.0];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_scrollView addSubview:_contentStack];

    NSLayoutConstraint *preferredContentWidth = [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-2.0 * PPScreenMargin];
    preferredContentWidth.priority = UILayoutPriorityDefaultHigh;

    NSLayoutConstraint *preferredDockWidth = [_dockInnerStack.widthAnchor constraintEqualToAnchor:_actionDock.widthAnchor constant:-2.0 * PPScreenMargin];
    preferredDockWidth.priority = UILayoutPriorityDefaultHigh;

    _scrollBottomToDockConstraint = [_scrollView.bottomAnchor constraintEqualToAnchor:_actionDock.topAnchor];
    _scrollBottomToSafeAreaConstraint = [_scrollView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor];

    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        _scrollBottomToDockConstraint,

        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:6.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-PPSpaceBase],
        [_contentStack.centerXAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.centerXAnchor],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
        [_contentStack.widthAnchor constraintLessThanOrEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-2.0 * PPScreenMargin],
        preferredContentWidth,
        [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor],

        [_actionDock.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_actionDock.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_actionDock.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [dockHairline.topAnchor constraintEqualToAnchor:_actionDock.topAnchor],
        [dockHairline.leadingAnchor constraintEqualToAnchor:_actionDock.leadingAnchor],
        [dockHairline.trailingAnchor constraintEqualToAnchor:_actionDock.trailingAnchor],
        [dockHairline.heightAnchor constraintEqualToConstant:1.0],

        [_dockInnerStack.topAnchor constraintEqualToAnchor:_actionDock.topAnchor constant:12.0],
        [_dockInnerStack.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10.0],
        [_dockInnerStack.centerXAnchor constraintEqualToAnchor:_actionDock.centerXAnchor],
        [_dockInnerStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
        [_dockInnerStack.widthAnchor constraintLessThanOrEqualToAnchor:_actionDock.widthAnchor constant:-2.0 * PPScreenMargin],
        preferredDockWidth
    ]];

    [self pp_updateAdaptiveLayoutForTraitCollection:self.traitCollection];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    [self pp_updateEmblemPaths];
}

- (void)pp_updateAdaptiveLayoutForTraitCollection:(UITraitCollection *)traits
{
    BOOL isAX = UIContentSizeCategoryIsAccessibilityCategory(traits.preferredContentSizeCategory);

    // Compact minimal circle at AX sizes so giant text gets immediate breathing room.
    CGFloat emblemSize = isAX ? 54.0 : 64.0;
    _emblemWidthConstraint.constant = emblemSize;
    _emblemHeightConstraint.constant = emblemSize;
    _emblemHolderHeightConstraint.constant = emblemSize + 4.0;

    // Stack ledger & reference header vertically at AX sizes so nothing truncates.
    _ledgerRowStack.axis = isAX ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _ledgerRowStack.alignment = isAX ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    _referenceHeaderStack.axis = isAX ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _referenceHeaderStack.alignment = isAX ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;

    // Secondary actions stack full-width at AX sizes with full localized Home title.
    _secondaryRowStack.axis = isAX ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _continueWidthRatioConstraint.active = !isAX;
    UIButtonConfiguration *homeCfg = [_homeButton.configuration copy];
    homeCfg.title = isAX ? kLang(@"order_success_home") : kLang(@"order_success_home_short");
    _homeButton.configuration = homeCfg;

    if (isAX && !_isActionsInScroll) {
        _isActionsInScroll = YES;
        [_dockInnerStack removeFromSuperview];
        _actionDock.hidden = YES;
        _scrollBottomToDockConstraint.active = NO;
        _scrollBottomToSafeAreaConstraint.active = YES;
        [_contentStack addArrangedSubview:_dockInnerStack];
    } else if (!isAX && _isActionsInScroll) {
        _isActionsInScroll = NO;
        [_contentStack removeArrangedSubview:_dockInnerStack];
        [_dockInnerStack removeFromSuperview];
        _actionDock.hidden = NO;
        _scrollBottomToSafeAreaConstraint.active = NO;
        _scrollBottomToDockConstraint.active = YES;
        [_actionDock addSubview:_dockInnerStack];
        NSLayoutConstraint *preferredDockWidth = [_dockInnerStack.widthAnchor constraintEqualToAnchor:_actionDock.widthAnchor constant:-2.0 * PPScreenMargin];
        preferredDockWidth.priority = UILayoutPriorityDefaultHigh;
        [NSLayoutConstraint activateConstraints:@[
            [_dockInnerStack.topAnchor constraintEqualToAnchor:_actionDock.topAnchor constant:12.0],
            [_dockInnerStack.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10.0],
            [_dockInnerStack.centerXAnchor constraintEqualToAnchor:_actionDock.centerXAnchor],
            [_dockInnerStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
            [_dockInnerStack.widthAnchor constraintLessThanOrEqualToAnchor:_actionDock.widthAnchor constant:-2.0 * PPScreenMargin],
            preferredDockWidth
        ]];
    }
}

#pragma mark - Bounded Causal Motion

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_played) return;
    _played = YES;
    [self.view layoutIfNeeded];
    [self pp_updateEmblemPaths];

    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _heading);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _checkLayer.strokeEnd = 1.0;
    [CATransaction commit];

    UINotificationFeedbackGenerator *feedback = [[UINotificationFeedbackGenerator alloc] init];
    [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];

    if (UIAccessibilityIsReduceMotionEnabled()) {
        _emblem.transform = CGAffineTransformIdentity;
        return;
    }

    CABasicAnimation *check = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    check.fromValue = @0.0;
    check.toValue = @1.0;
    check.duration = 0.26;
    check.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_checkLayer addAnimation:check forKey:@"axiom.receipt.check"];

    [UIView animateWithDuration:0.24
                          delay:0.0
         usingSpringWithDamping:0.80
          initialSpringVelocity:0.55
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self->_emblem.transform = CGAffineTransformIdentity;
    } completion:nil];
}

#pragma mark - Copy Reference (Cancellable Token + Haptic + VoiceOver)

- (void)pp_copyReference
{
    if (_reference.length == 0) return;
    UIPasteboard.generalPasteboard.string = _reference;

    UINotificationFeedbackGenerator *feedback = [[UINotificationFeedbackGenerator alloc] init];
    [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];

    NSUInteger token = ++_copyResetToken;
    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:13.0
                                                                                         weight:UIImageSymbolWeightBold];
    UIButtonConfiguration *copied = [_copyButton.configuration copy];
    copied.title = kLang(@"order_success_copied_short");
    copied.image = [UIImage systemImageNamed:@"checkmark" withConfiguration:symCfg];
    copied.baseForegroundColor = AppSuccessClr;
    copied.baseBackgroundColor = [AppSuccessClr colorWithAlphaComponent:0.13];
    copied.background.strokeColor = [AppSuccessClr colorWithAlphaComponent:0.32];
    [_copyButton setConfiguration:copied];
    _copyButton.accessibilityLabel = kLang(@"order_success_reference_copied");

    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    kLang(@"order_success_reference_copied"));

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.50 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PPOrderSuccessViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf->_copyResetToken != token || !strongSelf->_copyButton || !strongSelf->_copyButton.window) return;
        UIImageSymbolConfiguration *restoreCfg = [UIImageSymbolConfiguration configurationWithPointSize:13.0
                                                                                                 weight:UIImageSymbolWeightSemibold];
        UIButtonConfiguration *restored = [strongSelf->_copyButton.configuration copy];
        restored.title = kLang(@"order_success_copy_short");
        restored.image = [UIImage systemImageNamed:@"doc.on.doc" withConfiguration:restoreCfg];
        restored.baseForegroundColor = [strongSelf pp_accentInkColor];
        restored.baseBackgroundColor = [AppPrimaryClr colorWithAlphaComponent:0.09];
        restored.background.strokeColor = [AppPrimaryClr colorWithAlphaComponent:0.22];
        [strongSelf->_copyButton setConfiguration:restored];
        strongSelf->_copyButton.accessibilityLabel = kLang(@"order_success_copy_reference");
    });
}

#pragma mark - Interruption, Appearance & Dismissal

- (void)pp_reduceMotionChanged
{
    if (UIAccessibilityIsReduceMotionEnabled()) [self pp_stopEmblemMotion];
}

- (void)pp_applicationWillResignActive
{
    [self pp_stopEmblemMotion];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self pp_stopEmblemMotion];
}

- (void)pp_stopEmblemMotion
{
    [_checkLayer removeAllAnimations];
    [_emblem.layer removeAllAnimations];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _checkLayer.strokeEnd = 1.0;
    [CATransaction commit];
    _emblem.transform = CGAffineTransformIdentity;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    [self.view pp_resolveLayerColorsRecursively];
    BOOL isDark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    _emblem.backgroundColor = [AppSuccessClr colorWithAlphaComponent:isDark ? 0.18 : 0.13];
    _checkLayer.strokeColor = [AppSuccessClr resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _actionDock.backgroundColor = [(AppBackgroundClr ?: UIColor.systemBackgroundColor) colorWithAlphaComponent:0.96];
    if (previousTraitCollection.preferredContentSizeCategory != self.traitCollection.preferredContentSizeCategory) {
        [self pp_updateAdaptiveLayoutForTraitCollection:self.traitCollection];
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
