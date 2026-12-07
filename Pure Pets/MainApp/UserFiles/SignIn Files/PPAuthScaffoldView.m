//
//  PPAuthScaffoldView.m
//  Pure Pets
//

#import "PPAuthScaffoldView.h"
#import "Language.h"

@interface PPAuthScaffoldView ()
@property (nonatomic, strong, readwrite) UIView *topAccentView;
@property (nonatomic, strong, readwrite) UIView *bottomAccentView;
@property (nonatomic, assign) BOOL didStartAmbientMotion;
@end

@implementation PPAuthScaffoldView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [PPAuthScaffoldView identityCanvasColor];
        self.userInteractionEnabled = NO;

        _topAccentView = [[UIView alloc] initWithFrame:CGRectZero];
        _topAccentView.alpha = 0.34;
        _topAccentView.backgroundColor = [AppPrimaryClr colorWithAlphaComponent:0.16];
        [_topAccentView pp_setShadowColor:[AppPrimaryClr colorWithAlphaComponent:0.50]];
        _topAccentView.layer.shadowOpacity = 0.22;
        _topAccentView.layer.shadowRadius = 58.0;
        _topAccentView.layer.shadowOffset = CGSizeZero;
        [self addSubview:_topAccentView];

        _bottomAccentView = [[UIView alloc] initWithFrame:CGRectZero];
        _bottomAccentView.alpha = 0.28;
        _bottomAccentView.backgroundColor = [[UIColor systemBlueColor] colorWithAlphaComponent:0.09];
        [_bottomAccentView pp_setShadowColor:[[UIColor systemBlueColor] colorWithAlphaComponent:0.28]];
        _bottomAccentView.layer.shadowOpacity = 0.18;
        _bottomAccentView.layer.shadowRadius = 64.0;
        _bottomAccentView.layer.shadowOffset = CGSizeZero;
        [self addSubview:_bottomAccentView];
        // Pure Identity uses a quiet, opaque canvas instead of ambient artwork.
        _topAccentView.hidden = YES;
        _bottomAccentView.hidden = YES;
    }
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [self pp_startAmbientMotionIfNeeded];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    CGFloat topSize = MIN(340.0, MAX(220.0, width * 0.72));
    CGFloat bottomSize = MIN(310.0, MAX(190.0, width * 0.62));
    self.topAccentView.frame = CGRectMake(width - topSize * 0.48, -topSize * 0.28, topSize, topSize);
    self.bottomAccentView.frame = CGRectMake(-bottomSize * 0.50, MAX(height * 0.58, 320.0), bottomSize, bottomSize);
    self.topAccentView.layer.cornerRadius = topSize * 0.5;
    self.bottomAccentView.layer.cornerRadius = bottomSize * 0.5;
}

- (void)pp_startAmbientMotionIfNeeded {
    if (self.didStartAmbientMotion) {
        return;
    }
    self.didStartAmbientMotion = YES;

    self.topAccentView.transform = CGAffineTransformIdentity;
    self.bottomAccentView.transform = CGAffineTransformIdentity;
    self.topAccentView.alpha = 0.34;
    self.bottomAccentView.alpha = 0.28;
}

+ (UIFont *)titleFontWithSize:(CGFloat)size textStyle:(UIFontTextStyle)textStyle {
    UIFont *baseFont = [GM boldFontWithSize:size];
    if (!baseFont) {
        baseFont = [UIFont systemFontOfSize:size weight:UIFontWeightBold];
    }
    return [[UIFontMetrics metricsForTextStyle:textStyle] scaledFontForFont:baseFont];
}

+ (void)applyNavigationTitleTypographyToBar:(UINavigationBar *)navigationBar {
    if (!navigationBar) {
        return;
    }

    UIColor *titleColor = AppPrimaryTextClr ?: UIColor.labelColor;
    UIFont *titleFont = [self titleFontWithSize:17.0 textStyle:UIFontTextStyleHeadline];
    UIFont *largeTitleFont = [self titleFontWithSize:30.0 textStyle:UIFontTextStyleLargeTitle];

    UINavigationBarAppearance *(^appearanceWithAuthTypography)(UINavigationBarAppearance *) =
    ^UINavigationBarAppearance *(UINavigationBarAppearance *source) {
        UINavigationBarAppearance *appearance = source
            ? [source copy]
            : [[UINavigationBarAppearance alloc] init];

        NSMutableDictionary *titleAttributes = [appearance.titleTextAttributes mutableCopy]
            ?: [NSMutableDictionary dictionary];
        titleAttributes[NSFontAttributeName] = titleFont;
        titleAttributes[NSForegroundColorAttributeName] = titleColor;
        appearance.titleTextAttributes = titleAttributes;

        NSMutableDictionary *largeTitleAttributes = [appearance.largeTitleTextAttributes mutableCopy]
            ?: [NSMutableDictionary dictionary];
        largeTitleAttributes[NSFontAttributeName] = largeTitleFont;
        largeTitleAttributes[NSForegroundColorAttributeName] = titleColor;
        appearance.largeTitleTextAttributes = largeTitleAttributes;
        return appearance;
    };

    UINavigationBarAppearance *baseAppearance = navigationBar.standardAppearance
        ?: [[UINavigationBarAppearance alloc] init];
    navigationBar.standardAppearance = appearanceWithAuthTypography(baseAppearance);
    navigationBar.scrollEdgeAppearance = appearanceWithAuthTypography(
        navigationBar.scrollEdgeAppearance ?: baseAppearance);
    navigationBar.compactAppearance = appearanceWithAuthTypography(
        navigationBar.compactAppearance ?: baseAppearance);
    if (@available(iOS 15.0, *)) {
        navigationBar.compactScrollEdgeAppearance = appearanceWithAuthTypography(
            navigationBar.compactScrollEdgeAppearance ?: baseAppearance);
    }
}

+ (UIColor *)identityCanvasColor {
    return UIColor.ppBackground;
}

+ (NSArray<NSString *> *)defaultStepTitles {
    return @[
        kLang(@"auth_step_mobile_number"),
        kLang(@"auth_step_verification_code"),
        kLang(@"auth_step_complete_profile")
    ];
}

+ (UIStackView *)headerStackWithTitle:(NSString *)title
                              subtitle:(NSString *)subtitle
                               eyebrow:(NSString *)eyebrow {
    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8.0;
    stack.alignment = UIStackViewAlignmentFill;
    stack.semanticContentAttribute = [Language semanticAttributeForCurrentLanguage];

    if (eyebrow.length > 0) {
        UILabel *eyebrowLabel = [[UILabel alloc] init];
        eyebrowLabel.text = eyebrow;
        eyebrowLabel.font = [GM boldFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
        eyebrowLabel.textColor = [AppPrimaryClr colorWithAlphaComponent:0.92];
        eyebrowLabel.textAlignment = [Language alignmentForCurrentLanguage];
        [stack addArrangedSubview:eyebrowLabel];
    }

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = title ?: @"";
    titleLabel.font = [self titleFontWithSize:30.0 textStyle:UIFontTextStyleLargeTitle];
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    titleLabel.textColor = AppPrimaryTextClr ?: UIColor.labelColor;
    titleLabel.textAlignment = [Language alignmentForCurrentLanguage];
    titleLabel.numberOfLines = 0;
    [stack addArrangedSubview:titleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.text = subtitle ?: @"";
    UIFont *subtitleFont = [GM MidFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
    subtitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:subtitleFont];
    subtitleLabel.adjustsFontForContentSizeCategory = YES;
    subtitleLabel.textColor = UIColor.secondaryLabelColor;
    subtitleLabel.textAlignment = [Language alignmentForCurrentLanguage];
    subtitleLabel.numberOfLines = 0;
    [stack addArrangedSubview:subtitleLabel];

    return stack;
}

+ (void)applyPremiumCardStyleToView:(UIView *)view {
    view.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithWhite:0.15 alpha:0.94];
        }
        return [UIColor colorWithWhite:1.0 alpha:0.96];
    }];
    view.layer.cornerRadius = 20.0;
    view.layer.masksToBounds = NO;
    view.layer.borderWidth = 1.0;
    [view pp_setBorderColor:[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:1.0 alpha:0.08]
            : [UIColor colorWithWhite:0.0 alpha:0.05];
    }]];
    [view pp_setShadowColor:UIColor.blackColor];
    view.layer.shadowOpacity = 0.0;
    view.layer.shadowRadius = 0.0;
    view.layer.shadowOffset = CGSizeZero;
    if (@available(iOS 13.0, *)) {
        view.layer.cornerCurve = kCACornerCurveContinuous;
    }
}

+ (void)applyPrimaryButtonStyleToButton:(UIButton *)button enabled:(BOOL)enabled loading:(BOOL)loading {
    CGFloat buttonCorner = 14.0;
    button.layer.cornerRadius = buttonCorner;
    if (@available(iOS 13.0, *)) {
        button.layer.cornerCurve = kCACornerCurveContinuous;
    }
    button.layer.masksToBounds = NO;
    button.clipsToBounds = NO;
    button.enabled = enabled && !loading;
    button.alpha = 1.0;
    UIColor *backgroundColor = enabled && !loading
        ? (AppPrimaryClr ?: UIColor.systemPinkColor)
        : UIColor.tertiarySystemFillColor;
    UIColor *titleColor = enabled && !loading
        ? UIColor.whiteColor
        : UIColor.secondaryLabelColor;
    button.backgroundColor = backgroundColor;
    [button setTitleColor:titleColor forState:UIControlStateNormal];
    [button setTitleColor:titleColor forState:UIControlStateDisabled];
    button.titleLabel.font = [GM boldFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
    [button pp_setShadowColor:UIColor.blackColor];
    button.layer.shadowOpacity = 0.0;
    button.layer.shadowRadius = 0.0;
    button.layer.shadowOffset = CGSizeZero;
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = button.configuration ?: [UIButtonConfiguration filledButtonConfiguration];
        config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
        config.background.backgroundColor = backgroundColor;
        config.background.cornerRadius = buttonCorner;
        config.background.strokeWidth = 0.0;
        config.background.strokeColor = UIColor.clearColor;
        config.baseForegroundColor = titleColor;
        config.showsActivityIndicator = loading;
        config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
        NSString *title = config.attributedTitle.string ?: config.title ?: button.currentTitle ?: @"";
        if (title.length > 0) {
            config.attributedTitle = [[NSAttributedString alloc] initWithString:title
                                                                     attributes:@{
                NSFontAttributeName: [GM boldFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold],
                NSForegroundColorAttributeName: titleColor
            }];
        }
        button.configuration = config;
    }
}

+ (void)applySecondaryButtonStyleToButton:(UIButton *)button {
    button.backgroundColor = UIColor.clearColor;
    button.layer.cornerRadius = 16.0;
    if (@available(iOS 13.0, *)) {
        button.layer.cornerCurve = kCACornerCurveContinuous;
    }
    button.titleLabel.font = [GM MidFontWithSize:14.0] ?: [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    [button setTitleColor:AppPrimaryClr ?: UIColor.systemPinkColor forState:UIControlStateNormal];
    button.contentEdgeInsets = UIEdgeInsetsMake(8.0, 12.0, 8.0, 12.0);
}

// UIKit counterpart of PPOrderDetailsMissionControlViews.navigationHeaderButton.
+ (void)applyNavigationButtonStyleToButton:(UIButton *)button {
    if (!button) return;

    const CGFloat controlSize = 44.0;
    const CGFloat cornerRadius = 13.0;
    const BOOL iconOnly = button.currentImage != nil && button.currentTitle.length == 0;
    UIColor *foreground = UIColor.ppTextPrimary;

    // Use a single opaque surface, not the iOS 26 glass configuration.
    if (@available(iOS 15.0, *)) {
        button.configuration = nil;
    }
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.tintColor = foreground;
    [button setTitleColor:foreground forState:UIControlStateNormal];
    button.backgroundColor = UIColor.ppSurfaceElevated;
    button.layer.cornerRadius = cornerRadius;
    if (@available(iOS 13.0, *)) {
        button.layer.cornerCurve = kCACornerCurveContinuous;
    }
    button.layer.borderWidth = 1.0;
    [button pp_setBorderColor:UIColor.ppSurfaceBorder];
    button.layer.shadowOpacity = 0.0;
    button.layer.shadowRadius = 0.0;
    button.layer.shadowOffset = CGSizeZero;
    button.layer.masksToBounds = YES;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    button.contentEdgeInsets = iconOnly ? UIEdgeInsetsZero : UIEdgeInsetsMake(6.0, 12.0, 6.0, 12.0);

    if (iconOnly) {
        UIImageSymbolConfiguration *symbol = [UIImageSymbolConfiguration configurationWithPointSize:17.0
                                                                                              weight:UIImageSymbolWeightBold];
        [button setPreferredSymbolConfiguration:symbol forImageInState:UIControlStateNormal];
        [NSLayoutConstraint activateConstraints:@[
            [button.widthAnchor constraintEqualToConstant:controlSize],
            [button.heightAnchor constraintEqualToConstant:controlSize]
        ]];
    } else {
        UIFont *font = [GM boldFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
        button.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:font];
        button.titleLabel.adjustsFontForContentSizeCategory = YES;
        [NSLayoutConstraint activateConstraints:@[
            [button.widthAnchor constraintGreaterThanOrEqualToConstant:controlSize],
            [button.heightAnchor constraintGreaterThanOrEqualToConstant:controlSize]
        ]];
    }
}

+ (UIBarButtonItem *)standaloneNavigationItemWithButton:(UIButton *)button {
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithCustomView:button];
    if (@available(iOS 26.0, *)) {
        // Avoid the system-provided second glass capsule around the squircle.
        if ([item respondsToSelector:@selector(setHidesSharedBackground:)]) {
            item.hidesSharedBackground = YES;
        }
        if ([item respondsToSelector:@selector(setSharesBackground:)]) {
            item.sharesBackground = NO;
        }
    }
    return item;
}

+ (void)applyInputStyleToView:(UIView *)view {
    view.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        if (tc.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithWhite:1.0 alpha:0.07];
        }
        return [UIColor colorWithWhite:0.97 alpha:1.0];
    }];
    view.layer.cornerRadius = 12.0;
    if (@available(iOS 13.0, *)) {
        view.layer.cornerCurve = kCACornerCurveContinuous;
    }
    view.layer.masksToBounds = YES;
    view.layer.borderWidth = 1.0;
    [view pp_setBorderColor:[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:1.0 alpha:0.08]
            : [UIColor colorWithWhite:0.0 alpha:0.14];
    }]];
}

+ (void)applyFocusStyleToInputView:(UIView *)view focused:(BOOL)focused {
    [self applyValidationStyleToInputView:view focused:focused isError:NO];
}

+ (void)applyValidationStyleToInputView:(UIView *)view focused:(BOOL)focused isError:(BOOL)isError {
    if (!view) return;

    UIColor *restingBorder = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:1.0 alpha:0.08]
            : [UIColor colorWithWhite:0.0 alpha:0.14];
    }];
    UIColor *focusedBorder = [(AppPrimaryClr ?: UIColor.systemPinkColor) colorWithAlphaComponent:0.62];
    UIColor *errorBorder = [UIColor.systemRedColor colorWithAlphaComponent:0.78];
    UIColor *focusedBackground = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:1.0 alpha:0.10]
            : [UIColor colorWithWhite:1.0 alpha:0.99];
    }];
    UIColor *errorBackground = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor.systemRedColor colorWithAlphaComponent:0.12]
            : [UIColor.systemRedColor colorWithAlphaComponent:0.05];
    }];

    UIColor *targetBorder = isError ? errorBorder : (focused ? focusedBorder : restingBorder);

    void (^changes)(void) = ^{
        view.layer.borderWidth = (focused || isError) ? 1.5 : 1.0;
        [view pp_setBorderColor:targetBorder];
        if (isError) {
            view.backgroundColor = errorBackground;
        } else if (focused) {
            view.backgroundColor = focusedBackground;
        } else {
            [self applyInputStyleToView:view];
        }
    };

    if (UIAccessibilityIsReduceMotionEnabled()) {
        changes();
        return;
    }

    [UIView animateWithDuration:0.18
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionAllowUserInteraction |
                                UIViewAnimationOptionCurveEaseOut
                     animations:changes
                     completion:nil];
}

+ (void)animateEntranceForViews:(NSArray<UIView *> *)views
                    inContainer:(UIView *)container {
    if (views.count == 0 || !container) return;

    NSMutableArray<UIView *> *visibleViews = [NSMutableArray arrayWithCapacity:views.count];
    for (UIView *view in views) {
        if (view && view.superview && !view.hidden) {
            [visibleViews addObject:view];
        }
    }
    if (visibleViews.count == 0) return;

    [container layoutIfNeeded];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        for (UIView *view in visibleViews) {
            view.alpha = 1.0;
            view.transform = CGAffineTransformIdentity;
        }
        return;
    }

    for (UIView *view in visibleViews) {
        view.transform = CGAffineTransformIdentity;
        view.alpha = 0.0;
    }
    [UIView animateWithDuration:0.18 delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                     animations:^{
        for (UIView *view in visibleViews) view.alpha = 1.0;
    } completion:nil];
}

+ (void)addPressMotionToControl:(UIControl *)control {
    [control addTarget:self action:@selector(pp_authPressDown:) forControlEvents:UIControlEventTouchDown];
    [control addTarget:self action:@selector(pp_authPressUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
}

+ (void)pp_authPressDown:(UIControl *)control {
    if (UIAccessibilityIsReduceMotionEnabled()) {
        control.alpha = 0.82;
        return;
    }
    [UIView animateWithDuration:0.12 delay:0.0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        control.transform = CGAffineTransformMakeScale(0.985, 0.985);
    } completion:nil];
}

+ (void)pp_authPressUp:(UIControl *)control {
    if (UIAccessibilityIsReduceMotionEnabled()) {
        control.alpha = 1.0;
        control.transform = CGAffineTransformIdentity;
        return;
    }
    [UIView animateWithDuration:0.24 delay:0.0 usingSpringWithDamping:0.88 initialSpringVelocity:0.12 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
        control.transform = CGAffineTransformIdentity;
    } completion:nil];
}

@end
