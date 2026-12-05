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
    CAShapeLayer *_ringLayer;
    CAShapeLayer *_checkLayer;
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
        // Do not describe an order as paid based on the choice of payment method alone.
        if ([order isCashOnDelivery]) {
            _paymentCopy = [order hasCapturedPayment] ? kLang(@"order_paid_success_subtitle") : kLang(@"checkout_cod_success_subtitle");
        } else if ([order hasCapturedPayment]) {
            _paymentCopy = kLang(@"order_paid_success_subtitle");
        } else {
            _paymentCopy = kLang(@"order_success_payment_unknown");
        }
        // The incoming message belongs to the legacy alert. Use only the verified model for payment wording.
        (void)message;
        _finish = [finish copy];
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
    label.font = [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:base ?: [UIFont systemFontOfSize:size weight:bold ? UIFontWeightBold : UIFontWeightRegular]];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = color;
    label.text = text;
    label.numberOfLines = 0;
    label.textAlignment = Language.alignmentForCurrentLanguage;
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    return label;
}

- (UIStackView *)pp_stack:(NSArray<UIView *> *)items spacing:(CGFloat)spacing
{
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:items];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = spacing;
    return stack;
}

- (UIView *)pp_card:(UIStackView *)content
{
    UIView *card = [[UIView alloc] init];
    card.backgroundColor = AppCardColor;
    card.layer.cornerRadius = PPCornerCard;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1;
    [card pp_setBorderColor:[UIColor ppSurfaceBorder]];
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

- (UIView *)pp_journeyRow:(NSString *)title symbol:(NSString *)symbol confirmed:(BOOL)confirmed
{
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    icon.tintColor = confirmed ? AppSuccessClr : AppSecondaryTextClr;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.isAccessibilityElement = NO;
    [icon.widthAnchor constraintEqualToConstant:24].active = YES;
    [icon.heightAnchor constraintEqualToConstant:24].active = YES;
    UILabel *label = [self pp_label:title size:PPFontBody bold:confirmed style:UIFontTextStyleBody color:AppPrimaryTextClr];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = PPSpaceMD;
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:32].active = YES;
    return row;
}

- (UIButton *)pp_button:(NSString *)title action:(SEL)action primary:(BOOL)primary
{
    UIButtonConfiguration *configuration = [UIButtonConfiguration filledButtonConfiguration];
    configuration.title = title;
    configuration.titleLineBreakMode = NSLineBreakByWordWrapping;
    configuration.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    configuration.baseForegroundColor = primary ? UIColor.whiteColor : AppPrimaryTextClr;
    configuration.baseBackgroundColor = primary ? AppPrimaryClr : AppCardColor;
    configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    configuration.background.cornerRadius = PPCornerMedium;
    if (!primary) {
        configuration.background.strokeWidth = 1;
        configuration.background.strokeColor = [UIColor ppSurfaceBorder];
    }
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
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
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIView *)pp_makeEmblem
{
    UIView *holder = [[UIView alloc] init];
    holder.isAccessibilityElement = NO;
    holder.accessibilityElementsHidden = YES;
    [holder.heightAnchor constraintEqualToConstant:128].active = YES;
    _emblem = [[UIView alloc] initWithFrame:CGRectZero];
    _emblem.translatesAutoresizingMaskIntoConstraints = NO;
    _emblem.backgroundColor = [UIColor ppSoftRose];
    _emblem.layer.cornerRadius = 56;
    [holder addSubview:_emblem];
    [NSLayoutConstraint activateConstraints:@[
        [_emblem.centerXAnchor constraintEqualToAnchor:holder.centerXAnchor],
        [_emblem.centerYAnchor constraintEqualToAnchor:holder.centerYAnchor],
        [_emblem.widthAnchor constraintEqualToConstant:112],
        [_emblem.heightAnchor constraintEqualToConstant:112]
    ]];
    _ringLayer = [CAShapeLayer layer];
    _ringLayer.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(7, 7, 98, 98)].CGPath;
    _ringLayer.fillColor = UIColor.clearColor.CGColor;
    _ringLayer.strokeColor = AppPrimaryClr.CGColor;
    _ringLayer.lineWidth = 2;
    _ringLayer.lineCap = kCALineCapRound;
    [_emblem.layer addSublayer:_ringLayer];

    UIBezierPath *check = [UIBezierPath bezierPath];
    [check moveToPoint:CGPointMake(30, 57)];
    [check addLineToPoint:CGPointMake(49, 74)];
    [check addLineToPoint:CGPointMake(82, 39)];
    _checkLayer = [CAShapeLayer layer];
    _checkLayer.path = check.CGPath;
    _checkLayer.fillColor = UIColor.clearColor.CGColor;
    _checkLayer.strokeColor = AppPrimaryClr.CGColor;
    _checkLayer.lineWidth = 7;
    _checkLayer.lineCap = kCALineCapRound;
    _checkLayer.lineJoin = kCALineJoinRound;
    [_emblem.layer addSublayer:_checkLayer];
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        _ringLayer.strokeEnd = 0;
        _checkLayer.strokeEnd = 0;
    }
    return holder;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = AppBackgroundClr;
    self.view.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];
    self.view.accessibilityViewIsModal = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pp_reduceMotionChanged) name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.view addSubview:scroll];

    _heading = [self pp_label:kLang(@"order_success_title") size:PPFontLargeTitle bold:YES style:UIFontTextStyleLargeTitle color:AppPrimaryTextClr];
    _heading.textAlignment = NSTextAlignmentCenter;
    _heading.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *subheading = [self pp_label:kLang(@"order_success_subtitle") size:PPFontBody bold:NO style:UIFontTextStyleBody color:AppSecondaryTextClr];
    subheading.textAlignment = NSTextAlignmentCenter;
    UIStackView *hero = [self pp_stack:@[[self pp_makeEmblem], _heading, subheading] spacing:PPSpaceSM];

    NSMutableArray<UIView *> *receiptItems = [NSMutableArray array];
    if (_reference.length > 0) {
        UILabel *caption = [self pp_label:kLang(@"order_success_reference") size:PPFontFootnote bold:YES style:UIFontTextStyleFootnote color:AppSecondaryTextClr];
        UILabel *reference = [self pp_label:_reference size:PPFontTitle2 bold:YES style:UIFontTextStyleTitle2 color:AppPrimaryTextClr];
        reference.lineBreakMode = NSLineBreakByCharWrapping;
        reference.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
        [receiptItems addObjectsFromArray:@[caption, reference]];
    }
    [receiptItems addObject:[self pp_label:kLang(@"order_success_payment_label") size:PPFontFootnote bold:YES style:UIFontTextStyleFootnote color:AppSecondaryTextClr]];
    [receiptItems addObject:[self pp_label:_paymentCopy size:PPFontBody bold:NO style:UIFontTextStyleBody color:AppPrimaryTextClr]];
    UIView *receipt = [self pp_card:[self pp_stack:receiptItems spacing:PPSpaceSM]];

    UILabel *journeyTitle = [self pp_label:kLang(@"order_success_next_steps") size:PPFontTitle2 bold:YES style:UIFontTextStyleTitle2 color:AppPrimaryTextClr];
    journeyTitle.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIView *journey = [self pp_card:[self pp_stack:@[
        journeyTitle,
        [self pp_journeyRow:kLang(@"order_success_received") symbol:@"checkmark.circle.fill" confirmed:YES],
        [self pp_journeyRow:kLang(@"order_success_preparation") symbol:@"shippingbox" confirmed:NO],
        [self pp_journeyRow:kLang(@"order_success_delivery") symbol:@"car" confirmed:NO],
        [self pp_label:kLang(@"order_success_tracking_hint") size:PPFontFootnote bold:NO style:UIFontTextStyleFootnote color:AppSecondaryTextClr]
    ] spacing:PPSpaceMD]];

    UIStackView *actions = [self pp_stack:@[
        [self pp_button:kLang(@"view_order_status") action:@selector(pp_viewOrder) primary:YES],
        [self pp_button:kLang(@"continue_shopping") action:@selector(pp_continueShopping) primary:NO],
        [self pp_button:kLang(@"order_success_home") action:@selector(pp_home) primary:NO]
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
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:PPSpaceLG],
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
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _heading);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _ringLayer.strokeEnd = 1;
    _checkLayer.strokeEnd = 1;
    [CATransaction commit];
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    CABasicAnimation *ring = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    ring.fromValue = @0; ring.toValue = @1; ring.duration = 0.28;
    ring.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_ringLayer addAnimation:ring forKey:@"orion.receipt.ring"];
    CABasicAnimation *check = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    check.fromValue = @0; check.toValue = @1; check.duration = 0.28;
    check.beginTime = [_checkLayer convertTime:CACurrentMediaTime() fromLayer:nil] + 0.10;
    check.fillMode = kCAFillModeBackwards;
    check.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_checkLayer addAnimation:check forKey:@"orion.receipt.check"];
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
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _ringLayer.strokeEnd = 1;
    _checkLayer.strokeEnd = 1;
    [CATransaction commit];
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
