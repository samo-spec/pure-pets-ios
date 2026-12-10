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


#pragma mark - ORION confirmed order experience

typedef NS_ENUM(NSInteger, PPOrderSuccessAction) {
    PPOrderSuccessActionViewOrder,
    PPOrderSuccessActionContinueShopping,
    PPOrderSuccessActionHome
};

@interface PPOrderSuccessViewController : UIViewController
- (instancetype)initWithOrder:(PPOrder *)order
                      message:(nullable NSString *)message
                       finish:(void (^)(PPOrderSuccessAction action))finish;
@end

@implementation PPOrderSuccessViewController {
    NSString *_reference;
    NSString *_paymentCopy;
    void (^_finish)(PPOrderSuccessAction);
    UILabel *_heading;
    UIView *_emblem;
    UIView *_emblemHolder;
    UIView *_auraView;
    UIView *_heroSurface;
    CAShapeLayer *_ringLayer;
    CAShapeLayer *_checkLayer;
    UIButton *_copyButton;
    NSMutableArray<CALayer *> *_celebrationLayers;
    BOOL _played;
    BOOL _finishing;
}

- (instancetype)initWithOrder:(PPOrder *)order
                      message:(NSString *)message
                       finish:(void (^)(PPOrderSuccessAction))finish
{
    
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _reference = [[order displayOrderReference] copy];
        // Payment language is model-derived. A selected method is not proof of capture.
        if ([order isCashOnDelivery]) {
            _paymentCopy = [order hasCapturedPayment] ? kLang(@"order_paid_success_subtitle") : kLang(@"checkout_cod_success_subtitle");
        } else if ([order hasCapturedPayment]) {
            _paymentCopy = kLang(@"order_paid_success_subtitle");
        } else {
            _paymentCopy = kLang(@"order_success_payment_unknown");
        }
        (void)message;
        _finish = [finish copy];
        _celebrationLayers = [NSMutableArray array];
        self.modalPresentationStyle = UIModalPresentationFullScreen;
        self.modalInPresentation = YES;
    }
    return self;
    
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

- (UIView *)pp_card:(UIStackView *)content
{
    UIView *card = [[UIView alloc] init];
    card.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    card.backgroundColor = AppCardColor ?: UIColor.secondarySystemBackgroundColor;
    card.layer.cornerRadius = PPCornerCard;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1;
    [card pp_setBorderColor:[[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.9]];
    card.layer.shadowColor = UIColor.blackColor.CGColor;
    card.layer.shadowOpacity = 0.025;
    card.layer.shadowRadius = 12;
    card.layer.shadowOffset = CGSizeMake(0, 4);
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:card.topAnchor constant:PPSpaceBase],
        [content.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-PPSpaceBase],
        [content.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:PPSpaceBase],
        [content.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-PPSpaceBase]
    ]];
    return card;
}

- (UIView *)pp_iconPlate:(NSString *)symbol tint:(UIColor *)tint size:(CGFloat)size
{
    UIView *plate = [[UIView alloc] init];
    plate.translatesAutoresizingMaskIntoConstraints = NO;
    plate.backgroundColor = [(tint ?: AppPrimaryClr) colorWithAlphaComponent:0.09];
    plate.layer.cornerRadius = 14;
    plate.layer.cornerCurve = kCACornerCurveContinuous;
    plate.layer.borderWidth = 1;
    [plate pp_setBorderColor:[(tint ?: AppPrimaryClr) colorWithAlphaComponent:0.10]];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = tint ?: AppPrimaryClr;
    icon.isAccessibilityElement = NO;
    [plate addSubview:icon];
    [NSLayoutConstraint activateConstraints:@[
        [plate.widthAnchor constraintEqualToConstant:size],
        [plate.heightAnchor constraintEqualToConstant:size],
        [icon.centerXAnchor constraintEqualToAnchor:plate.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:size * 0.46],
        [icon.heightAnchor constraintEqualToConstant:size * 0.46]
    ]];
    return plate;
}

- (UIView *)pp_journeyRow:(NSString *)title symbol:(NSString *)symbol confirmed:(BOOL)confirmed last:(BOOL)last
{
    // The middle row is the next expected milestone; it is highlighted without
    // claiming that provider preparation has already started.
    BOOL isNext = !confirmed && !last;
    UIColor *tint = confirmed ? AppSuccessClr : (isNext ? AppPrimaryClr : AppSecondaryTextClr);

    UIView *iconPlate = [self pp_iconPlate:symbol tint:tint size:40];
    if (isNext) {
        iconPlate.layer.borderWidth = 1.2;
        [iconPlate pp_setBorderColor:[AppPrimaryClr colorWithAlphaComponent:0.24]];
    }

    UIView *connector = [[UIView alloc] init];
    connector.translatesAutoresizingMaskIntoConstraints = NO;
    connector.backgroundColor = [AppPrimaryClr colorWithAlphaComponent:0.16];
    [connector.widthAnchor constraintEqualToConstant:2].active = YES;
    [connector.heightAnchor constraintEqualToConstant:18].active = YES;
    connector.hidden = last;

    UIStackView *iconColumn = [[UIStackView alloc] initWithArrangedSubviews:@[iconPlate, connector]];
    iconColumn.axis = UILayoutConstraintAxisVertical;
    iconColumn.alignment = UIStackViewAlignmentCenter;
    iconColumn.spacing = 0;

    UILabel *label = [self pp_label:title
                                size:PPFontBody
                                bold:(confirmed || isNext)
                               style:UIFontTextStyleBody
                               color:(confirmed || isNext) ? AppPrimaryTextClr : AppSecondaryTextClr];
    label.textAlignment = Language.alignmentForCurrentLanguage;
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired
                                            forAxis:UILayoutConstraintAxisVertical];

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[iconColumn, label]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentTop;
    row.spacing = PPSpaceMD;
    row.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    row.layoutMarginsRelativeArrangement = YES;
    row.layoutMargins = UIEdgeInsetsMake(0, PPSpaceSM, 0, PPSpaceSM);
    row.backgroundColor = isNext
        ? [[UIColor ppSoftRose] colorWithAlphaComponent:0.24]
        : UIColor.clearColor;
    if (isNext) {
        row.layer.cornerRadius = 16;
        row.layer.cornerCurve = kCACornerCurveContinuous;
        row.layer.borderWidth = 1;
        [row pp_setBorderColor:[[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.95]];
    }
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:58].active = YES;
    return row;
}

- (UIButton *)pp_button:(NSString *)title symbol:(NSString *)symbol action:(SEL)action style:(NSInteger)style
{
    BOOL primary = style == 0;
    BOOL tertiary = style == 2;
    UIButtonConfiguration *configuration = tertiary
        ? [UIButtonConfiguration plainButtonConfiguration]
        : [UIButtonConfiguration filledButtonConfiguration];
    configuration.title = title;
    configuration.image = [UIImage systemImageNamed:symbol];
    configuration.imagePlacement = NSDirectionalRectEdgeLeading;
    configuration.imagePadding = PPSpaceSM;
    configuration.titleLineBreakMode = NSLineBreakByWordWrapping;
    configuration.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    configuration.baseForegroundColor = primary ? UIColor.whiteColor : (tertiary ? AppSecondaryTextClr : AppPrimaryTextClr);
    configuration.baseBackgroundColor = primary ? AppPrimaryClr : (tertiary ? UIColor.clearColor : (AppCardColor ?: UIColor.secondarySystemBackgroundColor));
    configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    configuration.background.cornerRadius = primary ? PPCornerMedium : PPCornerCard;
    if (!primary && !tertiary) {
        configuration.background.strokeWidth = 1;
        configuration.background.strokeColor = [UIColor ppSurfaceBorder];
    }
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    button.configurationUpdateHandler = ^(UIButton *control) {
        UIButtonConfiguration *updated = [control.configuration copy];
        UIFont *base = [GM boldFontWithSize:PPFontBody] ?: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        UIFont *scaled = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:base compatibleWithTraitCollection:control.traitCollection];
        updated.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
            NSMutableDictionary *result = [attributes mutableCopy];
            result[NSFontAttributeName] = scaled;
            return result;
        };
        control.configuration = updated;
    };
    [button setNeedsUpdateConfiguration];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:primary ? 58 : (tertiary ? 46 : 52)].active = YES;
    if (primary) {
        button.layer.shadowColor = AppPrimaryClr.CGColor;
        button.layer.shadowOpacity = 0.18;
        button.layer.shadowRadius = 14;
        button.layer.shadowOffset = CGSizeMake(0, 6);
    }
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIButton *)pp_copyButton
{
    UIButtonConfiguration *configuration = [UIButtonConfiguration plainButtonConfiguration];
    configuration.image = [UIImage systemImageNamed:@"doc.on.doc"];
    configuration.baseForegroundColor = AppPrimaryClr;
    configuration.baseBackgroundColor = [[UIColor ppSoftRose] colorWithAlphaComponent:0.45];
    configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    configuration.background.cornerRadius = 13;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(0, 0, 0, 0);
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.accessibilityLabel = kLang(@"order_success_copy_reference");
    button.accessibilityHint = kLang(@"order_success_copy_reference_hint");
    button.accessibilityIdentifier = @"pp.order.success.copy-reference";
    [button.widthAnchor constraintEqualToConstant:44].active = YES;
    [button.heightAnchor constraintEqualToConstant:44].active = YES;
    [button addTarget:self action:@selector(pp_copyReference) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIView *)pp_makeEmblem
{
    UIView *holder = [[UIView alloc] init];
    holder.isAccessibilityElement = NO;
    holder.accessibilityElementsHidden = YES;
    _emblemHolder = holder;
    [holder.heightAnchor constraintEqualToConstant:152].active = YES;

    _auraView = [[UIView alloc] initWithFrame:CGRectZero];
    _auraView.translatesAutoresizingMaskIntoConstraints = NO;
    _auraView.backgroundColor = [[UIColor ppSoftRose] colorWithAlphaComponent:0.72];
    _auraView.layer.cornerRadius = 70;
    _auraView.layer.cornerCurve = kCACornerCurveContinuous;
    [holder addSubview:_auraView];

    _emblem = [[UIView alloc] initWithFrame:CGRectZero];
    _emblem.translatesAutoresizingMaskIntoConstraints = NO;
    _emblem.backgroundColor = AppCardColor ?: UIColor.secondarySystemBackgroundColor;
    _emblem.layer.cornerRadius = 58;
    _emblem.layer.cornerCurve = kCACornerCurveContinuous;
    _emblem.layer.borderWidth = 2;
    [_emblem pp_setBorderColor:[UIColor ppSurfaceBorder]];
    _emblem.layer.shadowColor = AppPrimaryClr.CGColor;
    _emblem.layer.shadowOpacity = 0.16;
    _emblem.layer.shadowRadius = 18;
    _emblem.layer.shadowOffset = CGSizeMake(0, 7);
    [holder addSubview:_emblem];

    [NSLayoutConstraint activateConstraints:@[
        [_auraView.centerXAnchor constraintEqualToAnchor:holder.centerXAnchor],
        [_auraView.centerYAnchor constraintEqualToAnchor:holder.centerYAnchor],
        [_auraView.widthAnchor constraintEqualToConstant:140],
        [_auraView.heightAnchor constraintEqualToConstant:140],
        [_emblem.centerXAnchor constraintEqualToAnchor:holder.centerXAnchor],
        [_emblem.centerYAnchor constraintEqualToAnchor:holder.centerYAnchor],
        [_emblem.widthAnchor constraintEqualToConstant:116],
        [_emblem.heightAnchor constraintEqualToConstant:116]
    ]];

    _ringLayer = [CAShapeLayer layer];
    _ringLayer.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(7, 7, 102, 102)].CGPath;
    _ringLayer.fillColor = UIColor.clearColor.CGColor;
    _ringLayer.strokeColor = AppPrimaryClr.CGColor;
    _ringLayer.lineWidth = 2.5;
    _ringLayer.lineCap = kCALineCapRound;
    [_emblem.layer addSublayer:_ringLayer];

    UIBezierPath *check = [UIBezierPath bezierPath];
    [check moveToPoint:CGPointMake(31, 59)];
    [check addLineToPoint:CGPointMake(49, 76)];
    [check addLineToPoint:CGPointMake(85, 39)];
    _checkLayer = [CAShapeLayer layer];
    _checkLayer.path = check.CGPath;
    _checkLayer.fillColor = UIColor.clearColor.CGColor;
    _checkLayer.strokeColor = AppPrimaryClr.CGColor;
    _checkLayer.lineWidth = 7.5;
    _checkLayer.lineCap = kCALineCapRound;
    _checkLayer.lineJoin = kCALineJoinRound;
    [_emblem.layer addSublayer:_checkLayer];

    UIImageView *paw = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"pawprint.fill"]];
    paw.translatesAutoresizingMaskIntoConstraints = NO;
    paw.tintColor = AppPrimaryClr;
    paw.contentMode = UIViewContentModeScaleAspectFit;
    paw.alpha = 0.88;
    [holder addSubview:paw];
    [NSLayoutConstraint activateConstraints:@[
        [paw.widthAnchor constraintEqualToConstant:24],
        [paw.heightAnchor constraintEqualToConstant:24],
        [paw.trailingAnchor constraintEqualToAnchor:_emblem.trailingAnchor constant:5],
        [paw.topAnchor constraintEqualToAnchor:_emblem.topAnchor constant:3]
    ]];

    if (!UIAccessibilityIsReduceMotionEnabled()) {
        _ringLayer.strokeEnd = 0;
        _checkLayer.strokeEnd = 0;
        _emblem.transform = CGAffineTransformMakeScale(0.88, 0.88);
    } else {
        _ringLayer.strokeEnd = 1;
        _checkLayer.strokeEnd = 1;
    }
    return holder;
}

- (UIView *)pp_makeHeroSurface
{
    UIView *surface = [[UIView alloc] init];
    surface.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    surface.backgroundColor = [[UIColor ppSoftRose] colorWithAlphaComponent:0.24];
    surface.layer.cornerRadius = PPCornerHero;
    surface.layer.cornerCurve = kCACornerCurveContinuous;
    surface.layer.borderWidth = 1;
    [surface pp_setBorderColor:[[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.9]];
    _heroSurface = surface;

    UIView *emblem = [self pp_makeEmblem];
    emblem.translatesAutoresizingMaskIntoConstraints = NO;
    [surface addSubview:emblem];

    UIImageView *sparkleLeading = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles"]];
    sparkleLeading.translatesAutoresizingMaskIntoConstraints = NO;
    sparkleLeading.tintColor = AppPrimaryClrShiner ?: AppPrimaryClr;
    sparkleLeading.contentMode = UIViewContentModeScaleAspectFit;
    sparkleLeading.alpha = 0.72;
    [surface addSubview:sparkleLeading];

    UIImageView *sparkleTrailing = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles"]];
    sparkleTrailing.translatesAutoresizingMaskIntoConstraints = NO;
    sparkleTrailing.tintColor = AppPrimaryClr;
    sparkleTrailing.contentMode = UIViewContentModeScaleAspectFit;
    sparkleTrailing.alpha = 0.58;
    [surface addSubview:sparkleTrailing];

    [NSLayoutConstraint activateConstraints:@[
        [emblem.topAnchor constraintEqualToAnchor:surface.topAnchor constant:4],
        [emblem.bottomAnchor constraintEqualToAnchor:surface.bottomAnchor constant:-4],
        [emblem.centerXAnchor constraintEqualToAnchor:surface.centerXAnchor],
        [emblem.widthAnchor constraintEqualToAnchor:surface.widthAnchor],
        [sparkleLeading.widthAnchor constraintEqualToConstant:22],
        [sparkleLeading.heightAnchor constraintEqualToConstant:22],
        [sparkleLeading.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor constant:PPSpaceXL],
        [sparkleLeading.centerYAnchor constraintEqualToAnchor:surface.centerYAnchor constant:-12],
        [sparkleTrailing.widthAnchor constraintEqualToConstant:16],
        [sparkleTrailing.heightAnchor constraintEqualToConstant:16],
        [sparkleTrailing.trailingAnchor constraintEqualToAnchor:surface.trailingAnchor constant:-PPSpaceXL],
        [sparkleTrailing.centerYAnchor constraintEqualToAnchor:surface.centerYAnchor constant:18]
    ]];
    return surface;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = AppBackgroundClr ?: UIColor.systemBackgroundColor;
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.view.accessibilityViewIsModal = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_reduceMotionChanged) name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    scroll.alwaysBounceVertical = YES;
    scroll.showsVerticalScrollIndicator = NO;
    [self.view addSubview:scroll];

    _heading = [self pp_label:kLang(@"order_success_title") size:PPFontTitle1 bold:YES style:UIFontTextStyleLargeTitle color:AppPrimaryTextClr];
    _heading.textAlignment = NSTextAlignmentCenter;
    _heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *subheading = [self pp_label:kLang(@"order_success_subtitle") size:PPFontBody bold:NO style:UIFontTextStyleBody color:AppSecondaryTextClr];
    subheading.textAlignment = NSTextAlignmentCenter;

    UIView *heroSurface = [self pp_makeHeroSurface];
    UIStackView *hero = [self pp_stack:@[heroSurface, _heading, subheading] spacing:PPSpaceSM];

    NSMutableArray<UIView *> *receiptItems = [NSMutableArray array];
    if (_reference.length > 0) {
        UILabel *caption = [self pp_label:kLang(@"order_success_reference")
                                     size:PPFontFootnote
                                    bold:YES
                                   style:UIFontTextStyleFootnote
                                   color:AppSecondaryTextClr];
        UILabel *reference = [self pp_label:_reference
                                      size:PPFontTitle2
                                     bold:YES
                                    style:UIFontTextStyleTitle2
                                    color:AppPrimaryTextClr];
        reference.numberOfLines = 0;
        reference.lineBreakMode = NSLineBreakByCharWrapping;
        reference.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
        reference.textAlignment = NSTextAlignmentLeft;
        _copyButton = [self pp_copyButton];

        UIStackView *referenceText = [self pp_stack:@[caption, reference] spacing:4];
        UIStackView *referenceRow = [[UIStackView alloc] initWithArrangedSubviews:@[
            referenceText, _copyButton
        ]];
        referenceRow.axis = UILayoutConstraintAxisHorizontal;
        referenceRow.alignment = UIStackViewAlignmentCenter;
        referenceRow.spacing = PPSpaceMD;
        referenceRow.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
        [receiptItems addObject:referenceRow];
    }

    if (receiptItems.count > 0) {
        UIView *divider = [[UIView alloc] init];
        divider.translatesAutoresizingMaskIntoConstraints = NO;
        divider.backgroundColor = [[UIColor ppSurfaceBorder] colorWithAlphaComponent:0.78];
        [divider.heightAnchor constraintEqualToConstant:1].active = YES;
        [receiptItems addObject:divider];
    }

    BOOL cashOnDelivery = [_paymentCopy isEqualToString:kLang(@"checkout_cod_success_subtitle")];
    UIView *paymentIcon = [self pp_iconPlate:cashOnDelivery ? @"banknote" : @"creditcard.fill"
                                        tint:AppPrimaryClr
                                        size:44];
    UILabel *paymentCaption = [self pp_label:kLang(@"order_success_payment_label")
                                        size:PPFontFootnote
                                       bold:YES
                                      style:UIFontTextStyleFootnote
                                      color:AppSecondaryTextClr];
    UILabel *paymentValue = [self pp_label:_paymentCopy
                                      size:PPFontBody
                                     bold:NO
                                    style:UIFontTextStyleBody
                                    color:AppPrimaryTextClr];
    UIStackView *paymentText = [self pp_stack:@[paymentCaption, paymentValue] spacing:3];
    UIStackView *paymentRow = [[UIStackView alloc] initWithArrangedSubviews:@[paymentIcon, paymentText]];
    paymentRow.axis = UILayoutConstraintAxisHorizontal;
    paymentRow.alignment = UIStackViewAlignmentCenter;
    paymentRow.spacing = PPSpaceMD;
    paymentRow.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    [receiptItems addObject:paymentRow];

    UIView *receipt = [self pp_card:[self pp_stack:receiptItems spacing:PPSpaceMD]];

    UILabel *journeyTitle = [self pp_label:kLang(@"order_success_next_steps")
                                      size:PPFontTitle2
                                     bold:YES
                                    style:UIFontTextStyleTitle2
                                    color:AppPrimaryTextClr];
    journeyTitle.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *journeySubtitle = [self pp_label:kLang(@"order_success_journey_subtitle")
                                         size:PPFontFootnote
                                        bold:NO
                                       style:UIFontTextStyleFootnote
                                       color:AppSecondaryTextClr];
    UIStackView *journeyHeading = [self pp_stack:@[journeyTitle, journeySubtitle] spacing:3];

    UIStackView *journeyRows = [self pp_stack:@[
        [self pp_journeyRow:kLang(@"order_success_received") symbol:@"checkmark" confirmed:YES last:NO],
        [self pp_journeyRow:kLang(@"order_success_preparation") symbol:@"shippingbox" confirmed:NO last:NO],
        [self pp_journeyRow:kLang(@"order_success_delivery") symbol:@"car" confirmed:NO last:YES]
    ] spacing:0];

    UIImageView *hintIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"info.circle"]];
    hintIcon.translatesAutoresizingMaskIntoConstraints = NO;
    hintIcon.contentMode = UIViewContentModeScaleAspectFit;
    hintIcon.tintColor = AppSecondaryTextClr;
    [hintIcon.widthAnchor constraintEqualToConstant:16].active = YES;
    [hintIcon.heightAnchor constraintEqualToConstant:16].active = YES;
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
    hintRow.layoutMargins = UIEdgeInsetsMake(PPSpaceSM, PPSpaceMD, PPSpaceSM, PPSpaceMD);
    hintRow.backgroundColor = [UIColor secondarySystemBackgroundColor];
    hintRow.layer.cornerRadius = 14;
    hintRow.layer.cornerCurve = kCACornerCurveContinuous;

    UIView *journey = [self pp_card:[self pp_stack:@[
        journeyHeading, journeyRows, hintRow
    ] spacing:PPSpaceMD]];

    UIStackView *actions = [self pp_stack:@[
        [self pp_button:kLang(@"view_order_status") symbol:@"shippingbox.fill" action:@selector(pp_viewOrder) style:0],
        [self pp_button:kLang(@"continue_shopping") symbol:@"cart" action:@selector(pp_continueShopping) style:1],
        [self pp_button:kLang(@"order_success_home") symbol:@"house" action:@selector(pp_home) style:2]
    ] spacing:PPSpaceSM];

    UIStackView *stack = [self pp_stack:@[hero, receipt, journey, actions] spacing:PPSpaceLG];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    NSLayoutConstraint *preferredWidth = [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-2 * PPScreenMargin];
    preferredWidth.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:PPSpaceMD],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-PPSpaceLG],
        [stack.centerXAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.centerXAnchor],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:560],
        [stack.widthAnchor constraintLessThanOrEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-2 * PPScreenMargin],
        preferredWidth,
        [scroll.contentLayoutGuide.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor]
    ]];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_played) return;
    _played = YES;
    [self.view layoutIfNeeded];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _heading);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _ringLayer.strokeEnd = 1;
    _checkLayer.strokeEnd = 1;
    [CATransaction commit];
    UINotificationFeedbackGenerator *feedback = [[UINotificationFeedbackGenerator alloc] init];
    [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];
    if (UIAccessibilityIsReduceMotionEnabled()) return;

    CABasicAnimation *ring = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    ring.fromValue = @0; ring.toValue = @1; ring.duration = 0.34;
    ring.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_ringLayer addAnimation:ring forKey:@"orion.receipt.ring"];

    CABasicAnimation *check = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    check.fromValue = @0; check.toValue = @1; check.duration = 0.30;
    check.beginTime = [_checkLayer convertTime:CACurrentMediaTime() fromLayer:nil] + 0.10;
    check.fillMode = kCAFillModeBackwards;
    check.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_checkLayer addAnimation:check forKey:@"orion.receipt.check"];

    [UIView animateWithDuration:0.58 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.65 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_emblem.transform = CGAffineTransformIdentity;
    } completion:nil];

    CABasicAnimation *aura = [CABasicAnimation animationWithKeyPath:@"opacity"];
    aura.fromValue = @0.72; aura.toValue = @1.0; aura.duration = 0.72;
    aura.autoreverses = YES; aura.repeatCount = 2;
    aura.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_auraView.layer addAnimation:aura forKey:@"orion.receipt.aura"];
    [self pp_playConfetti];
}

- (void)pp_playConfetti
{
    if (!_emblemHolder || UIAccessibilityIsReduceMotionEnabled()) return;
    CGPoint origin = CGPointMake(CGRectGetMidX(_emblemHolder.bounds), CGRectGetMidY(_emblemHolder.bounds));
    NSArray<NSValue *> *offsets = @[
        [NSValue valueWithCGPoint:CGPointMake(-62, -28)],
        [NSValue valueWithCGPoint:CGPointMake(-44, 48)],
        [NSValue valueWithCGPoint:CGPointMake(-8, -66)],
        [NSValue valueWithCGPoint:CGPointMake(38, -52)],
        [NSValue valueWithCGPoint:CGPointMake(64, 22)],
        [NSValue valueWithCGPoint:CGPointMake(24, 62)]
    ];
    NSArray<UIColor *> *colors = @[AppPrimaryClr, AppPrimaryClrShiner ?: AppPrimaryClr, AppSuccessClr, AppPrimaryClr];
    for (NSUInteger index = 0; index < offsets.count; index++) {
        CGPoint offset = offsets[index].CGPointValue;
        CAShapeLayer *particle = [CAShapeLayer layer];
        CGRect shape = CGRectMake(-3, -4, index % 2 == 0 ? 6 : 5, index % 2 == 0 ? 8 : 5);
        UIBezierPath *path = index % 2 == 0
            ? [UIBezierPath bezierPathWithRoundedRect:shape cornerRadius:2.5]
            : [UIBezierPath bezierPathWithOvalInRect:shape];
        particle.path = path.CGPath;
        particle.fillColor = colors[index % colors.count].CGColor;
        particle.position = origin;
        [_emblemHolder.layer addSublayer:particle];
        [_celebrationLayers addObject:particle];

        CGMutablePathRef travel = CGPathCreateMutable();
        CGPathMoveToPoint(travel, NULL, origin.x, origin.y);
        CGPathAddQuadCurveToPoint(travel, NULL, origin.x + offset.x * 0.42, origin.y + offset.y * 0.12, origin.x + offset.x, origin.y + offset.y);
        CAKeyframeAnimation *position = [CAKeyframeAnimation animationWithKeyPath:@"position"];
        position.path = travel;
        CGPathRelease(travel);
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @0.95; fade.toValue = @0;
        CABasicAnimation *rotation = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        rotation.fromValue = @0; rotation.toValue = @(index % 2 == 0 ? 2.0 : -2.0);
        CAAnimationGroup *group = [CAAnimationGroup animation];
        group.animations = @[position, fade, rotation];
        group.duration = 0.72 + (index % 3) * 0.06;
        group.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        group.removedOnCompletion = YES;
        [particle addAnimation:group forKey:@"orion.receipt.confetti"];
    }
}

- (void)pp_copyReference
{
    if (_reference.length == 0) return;
    UIPasteboard.generalPasteboard.string = _reference;
    UINotificationFeedbackGenerator *feedback = [[UINotificationFeedbackGenerator alloc] init];
    [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];
    UIButtonConfiguration *copied = [_copyButton.configuration copy];
    copied.image = [UIImage systemImageNamed:@"checkmark"];
    copied.baseForegroundColor = AppSuccessClr;
    copied.baseBackgroundColor = [AppSuccessClr colorWithAlphaComponent:0.12];
    [_copyButton setConfiguration:copied];
    _copyButton.accessibilityLabel = kLang(@"order_success_reference_copied");
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                     kLang(@"order_success_reference_copied"));
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PPOrderSuccessViewController *strongSelf = weakSelf;
        if (!strongSelf || !strongSelf->_copyButton || !strongSelf->_copyButton.window) return;
        UIButtonConfiguration *restored = [strongSelf->_copyButton.configuration copy];
        restored.image = [UIImage systemImageNamed:@"doc.on.doc"];
        restored.baseForegroundColor = AppPrimaryClr;
        restored.baseBackgroundColor = [[UIColor ppSoftRose] colorWithAlphaComponent:0.45];
        [strongSelf->_copyButton setConfiguration:restored];
        strongSelf->_copyButton.accessibilityLabel = kLang(@"order_success_copy_reference");
    });
}

- (void)pp_reduceMotionChanged
{
    if (UIAccessibilityIsReduceMotionEnabled()) [self pp_stopEmblemMotion];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self pp_stopEmblemMotion];
}

- (void)pp_stopEmblemMotion
{
    [_ringLayer removeAllAnimations];
    [_checkLayer removeAllAnimations];
    [_auraView.layer removeAllAnimations];
    for (CALayer *layer in _celebrationLayers) [layer removeAllAnimations];
    [_celebrationLayers makeObjectsPerformSelector:@selector(removeFromSuperlayer)];
    [_celebrationLayers removeAllObjects];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _ringLayer.strokeEnd = 1;
    _checkLayer.strokeEnd = 1;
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
    _ringLayer.strokeColor = [AppPrimaryClr resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _checkLayer.strokeColor = [AppPrimaryClr resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _emblem.layer.shadowColor = [AppPrimaryClr resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _heroSurface.backgroundColor = [[UIColor ppSoftRose] colorWithAlphaComponent:0.24];
}

- (void)pp_viewOrder { [self pp_finishWithAction:PPOrderSuccessActionViewOrder]; }
- (void)pp_continueShopping { [self pp_finishWithAction:PPOrderSuccessActionContinueShopping]; }
- (void)pp_home { [self pp_finishWithAction:PPOrderSuccessActionHome]; }

- (void)pp_finishWithAction:(PPOrderSuccessAction)action
{
    if (_finishing) return;
    _finishing = YES;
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
