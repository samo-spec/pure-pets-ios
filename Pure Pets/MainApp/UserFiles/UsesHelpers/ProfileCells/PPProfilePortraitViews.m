#import "PPProfilePortraitViews.h"
#import <Pure_Pets-Swift.h>

UIColor *PPPortraitInk(void)
{
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        UIColor *color = traits.userInterfaceStyle == UIUserInterfaceStyleDark
            ? UIColor.ppQuickActionShopping : UIColor.ppAccentText;
        return [color resolvedColorWithTraitCollection:traits];
    }];
}

UILabel *PPPortraitLabel(CGFloat size, BOOL bold, UIFontTextStyle style)
{
    UILabel *label = [UILabel new];
    UIFont *font = bold ? [GM boldFontWithSize:size] : [GM MidFontWithSize:size];
    label.font = [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:font];
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    label.textAlignment = Language.alignmentForCurrentLanguage;
    label.textColor = bold ? UIColor.ppTextPrimary : UIColor.ppTextSecondary;
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    return label;
}

UIStackView *PPPortraitStack(NSArray<UIView *> *items, UILayoutConstraintAxis axis, CGFloat spacing)
{
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:items];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = axis;
    stack.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    stack.spacing = spacing;
    stack.alignment = axis == UILayoutConstraintAxisVertical ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
    return stack;
}

UIButton *PPPortraitPrimaryButton(NSString *title)
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = PPPortraitInk();
    button.layer.cornerRadius = 16;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    [button setTitleColor:[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? UIColor.blackColor : UIColor.whiteColor;
    }] forState:UIControlStateNormal];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline]
        scaledFontForFont:[GM boldFontWithSize:18]];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:50].active = YES;
    button.contentEdgeInsets = UIEdgeInsetsMake(8, 12, 8, 12);
    return button;
}

UIImageView *PPPortraitSymbol(NSString *name, CGFloat size, UIColor *tint)
{
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:name withConfiguration:config]];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = tint;
    icon.isAccessibilityElement = NO;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [icon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return icon;
}

static UIView *PortraitBadge(NSString *symbol, UIColor *tint)
{
    UIView *badge = [UIView new];
    badge.backgroundColor = [tint colorWithAlphaComponent:0.09];
    badge.layer.cornerRadius = 19;
    UIImageView *image = PPPortraitSymbol(symbol, 18, tint);
    image.translatesAutoresizingMaskIntoConstraints = NO;
    [badge addSubview:image];
    [NSLayoutConstraint activateConstraints:@[
        [badge.widthAnchor constraintEqualToConstant:38], [badge.heightAnchor constraintEqualToConstant:38],
        [image.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
        [image.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor]
    ]];
    return badge;
}

@implementation PPProfilePortraitArt

- (instancetype)initWithFrame:(CGRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.accessibilityElementsHidden = YES;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect
{
    CGFloat x = CGRectGetMidX(self.bounds), y = CGRectGetMidY(self.bounds);
    UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 53, y - 53, 106, 106)];
    [ring setLineDash:(CGFloat[]){3, 2.5} count:2 phase:0];
    [[PPPortraitInk() colorWithAlphaComponent:0.65] setStroke];
    [ring stroke];
    [UIColor.ppElevatedSurface setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 46, y - 46, 92, 92)] fill];

    CGFloat side = x - 60;
    if (side < 74) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    if (self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight) {
        CGContextTranslateCTM(context, 2 * x, 0);
        CGContextScaleCTM(context, -1, 1);
    }
    UIBezierPath *thread = [UIBezierPath bezierPath];
    // Pick up the loop at the upper corner of the shared compact fabric.
    [thread moveToPoint:CGPointMake(68, 32)];
    [thread addCurveToPoint:CGPointMake(side, y + 6)
              controlPoint1:CGPointMake(70, 35)
              controlPoint2:CGPointMake(side * 0.78, y - 20)];
    [thread moveToPoint:CGPointMake(x + 60, y + 7)];
    CGFloat loop = 2 * x - side * 0.38;
    [thread addCurveToPoint:CGPointMake(loop, y + 21)
              controlPoint1:CGPointMake(x + 60 + side * 0.23, y + 23)
              controlPoint2:CGPointMake(loop - 14, y + 31)];
    [thread addCurveToPoint:CGPointMake(loop, y + 21)
              controlPoint1:CGPointMake(loop + 21, y + 6)
              controlPoint2:CGPointMake(loop - 24, y - 27)];
    [thread addCurveToPoint:CGPointMake(2*x + 1, y - 12)
              controlPoint1:CGPointMake(loop + 10, y + 25)
              controlPoint2:CGPointMake(2*x - 6, y + 25)];
    thread.lineCapStyle = kCGLineCapRound;
    thread.lineWidth = 1.4;
    [thread setLineDash:(CGFloat[]){4, 5} count:2 phase:0];
    [[UIColor.ppMenuPetsAccent colorWithAlphaComponent:0.42] setStroke];
    [thread stroke];
    void (^mark)(NSString *, UIColor *, CGFloat, CGFloat, CGFloat, CGFloat) =
        ^(NSString *name, UIColor *color, CGFloat cx, CGFloat cy, CGFloat size, CGFloat angle) {
            CGContextSaveGState(context);
            CGContextTranslateCTM(context, cx, cy);
            CGContextRotateCTM(context, angle);
            UIImage *image = [[UIImage systemImageNamed:name] imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
            [image drawInRect:CGRectMake(-size/2, -size/2, size, size)];
            CGContextRestoreGState(context);
        };
    mark(@"heart.fill", PPPortraitInk(), side * 0.57, y + 26, 19, -0.32);
    mark(@"pawprint.fill", UIColor.ppMenuPetsAccent, x + 60 + side * 0.36, y - 18, 21, 0.30);
    mark(@"sparkle", UIColor.ppMenuPetsAccent, side * 0.79, y - 38, 12, 0);
    mark(@"sparkle", UIColor.ppMenuPetsAccent, x + 60 + side * 0.21, y + 40, 11, 0);
    mark(@"circle.fill", UIColor.ppMenuPetsAccent, side * 0.28, y + 33, 4, 0);
    mark(@"circle.fill", UIColor.ppMenuPetsAccent, loop, y - 44, 4, 0);
    CGContextRestoreGState(context);
}

@end

@implementation PPProfileShortcut {
    UILabel *_title;
    UILabel *_detail;
}

- (instancetype)initWithSymbol:(NSString *)symbol tint:(UIColor *)color
{
    if ((self = [super initWithFrame:CGRectZero])) {
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        _title = PPPortraitLabel(17, YES, UIFontTextStyleHeadline);
        _detail = PPPortraitLabel(14, NO, UIFontTextStyleFootnote);
        UIStackView *labels = PPPortraitStack(@[_title, _detail], UILayoutConstraintAxisVertical, 2);
        UIStackView *content = PPPortraitStack(@[PortraitBadge(symbol, color), labels], UILayoutConstraintAxisHorizontal, 9);
        content.userInteractionEnabled = NO;
        [self addSubview:content];
        [NSLayoutConstraint activateConstraints:@[
            [content.topAnchor constraintEqualToAnchor:self.topAnchor constant:4],
            [content.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-4],
            [content.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [content.trailingAnchor constraintEqualToAnchor:self.trailingAnchor]
        ]];
    }
    return self;
}

- (void)setTitle:(NSString *)title detail:(NSString *)detail
{
    _title.text = title;
    _detail.text = detail;
    _detail.numberOfLines = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) ? 0 : 2;
    _detail.lineBreakMode = NSLineBreakByTruncatingTail;
    _detail.hidden = detail.length == 0;
    self.accessibilityLabel = title;
    self.accessibilityValue = detail;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.58 : 1;
}

@end

@implementation PPProfilePortraitCell {
    UIView *_surface;
    UIView *_divider;
    UIStackView *_content;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier
{
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
        _surface = [UIView new];
        _surface.translatesAutoresizingMaskIntoConstraints = NO;
        _surface.layer.cornerCurve = kCACornerCurveContinuous;
        _surface.layer.cornerRadius = 18;
        _surface.clipsToBounds = YES;
        _surface.backgroundColor = UIColor.ppSurface;
        [self.contentView addSubview:_surface];
        _content = PPPortraitStack(@[], UILayoutConstraintAxisHorizontal, 12);
        [_surface addSubview:_content];
        _divider = [UIView new];
        _divider.translatesAutoresizingMaskIntoConstraints = NO;
        _divider.backgroundColor = UIColor.ppSeparator;
        [_surface addSubview:_divider];
        NSLayoutConstraint *minimum = [_surface.heightAnchor constraintGreaterThanOrEqualToConstant:54];
        minimum.priority = 999;
        [NSLayoutConstraint activateConstraints:@[
            [_surface.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20],
            [_surface.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20],
            [_surface.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
            [_surface.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor], minimum,
            [_content.leadingAnchor constraintEqualToAnchor:_surface.leadingAnchor constant:16],
            [_content.trailingAnchor constraintEqualToAnchor:_surface.trailingAnchor constant:-16],
            [_content.topAnchor constraintGreaterThanOrEqualToAnchor:_surface.topAnchor constant:12],
            [_content.centerYAnchor constraintEqualToAnchor:_surface.centerYAnchor],
            [_divider.bottomAnchor constraintEqualToAnchor:_surface.bottomAnchor],
            [_divider.leadingAnchor constraintEqualToAnchor:_content.leadingAnchor],
            [_divider.trailingAnchor constraintEqualToAnchor:_content.trailingAnchor],
            [_divider.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale]
        ]];
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated
{
    [super setHighlighted:highlighted animated:animated];
    _surface.backgroundColor = highlighted ? UIColor.tertiarySystemFillColor : UIColor.ppSurface;
}

- (void)roundFirst:(BOOL)first last:(BOOL)last
{
    _surface.layer.maskedCorners = (first ? kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner : 0) |
                                   (last ? kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner : 0);
    _divider.hidden = last;
}

- (void)resetContent
{
    for (UIView *view in [_content.arrangedSubviews copy]) [view removeFromSuperview];
    self.accessibilityIdentifier = nil;
    self.accessibilityValue = nil;
    self.accessibilityHint = nil;
}

- (void)showField:(NSString *)title value:(NSString *)value placeholder:(NSString *)placeholder
           picker:(BOOL)picker stacked:(BOOL)stacked
{
    [self resetContent];
    UILabel *caption = PPPortraitLabel(17, NO, UIFontTextStyleBody);
    caption.text = title;
    UILabel *result = PPPortraitLabel(17, YES, UIFontTextStyleBody);
    result.text = value.length ? value : placeholder;
    if (!value.length) result.textColor = PPPortraitInk();
    result.numberOfLines = stacked ? 0 : 3;
    result.lineBreakMode = NSLineBreakByTruncatingTail;
    if (!stacked) {
        result.textAlignment = Language.isRTL ? NSTextAlignmentLeft : NSTextAlignmentRight;
        [caption setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1 forAxis:UILayoutConstraintAxisHorizontal];
        [caption setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    }
    UIStackView *pair = PPPortraitStack(@[caption, result], stacked ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal,
                                        stacked ? 2 : 12);
    [_content addArrangedSubview:pair];
    [_content addArrangedSubview:PPPortraitSymbol(picker ? @"chevron.down" : (Language.isRTL ? @"chevron.left" : @"chevron.right"),
                                                  12, UIColor.ppTextSecondary)];
    self.accessibilityLabel = title;
    self.accessibilityValue = result.text;
}

- (void)showDestination:(NSString *)title detail:(NSString *)detail
               passport:(BOOL)passport isDefault:(BOOL)isDefault
{
    [self resetContent];
    UIImage *book = passport ? [UIImage imageNamed:@"HomeCompanionPassport"] : nil;
    if (book) {
        UIImageView *image = [[UIImageView alloc] initWithImage:book];
        image.contentMode = UIViewContentModeScaleAspectFit;
        [image.widthAnchor constraintEqualToConstant:58].active = YES;
        [image.heightAnchor constraintEqualToConstant:58].active = YES;
        [_content addArrangedSubview:image];
    } else {
        [_content addArrangedSubview:PortraitBadge(passport ? @"pawprint" : (isDefault ? @"house" : @"mappin.and.ellipse"),
                                                   passport ? UIColor.ppMenuPetsAccent : PPPortraitInk())];
    }
    UILabel *name = PPPortraitLabel(17, YES, UIFontTextStyleHeadline);
    name.text = title;
    UILabel *subtitle = PPPortraitLabel(15, NO, UIFontTextStyleSubheadline);
    subtitle.text = detail;
    subtitle.hidden = !detail.length;
    UIStackView *heading = PPPortraitStack(@[name], UILayoutConstraintAxisHorizontal, 8);
    if (isDefault) {
        UILabel *badge = PPPortraitLabel(14, YES, UIFontTextStyleFootnote);
        badge.text = kLang(@"Default");
        badge.textColor = PPPortraitInk();
        [badge setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1 forAxis:UILayoutConstraintAxisHorizontal];
        if (UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)) {
            heading.axis = UILayoutConstraintAxisVertical;
            heading.alignment = UIStackViewAlignmentFill;
            heading.spacing = 2;
        }
        [heading addArrangedSubview:badge];
    }
    [_content addArrangedSubview:PPPortraitStack(@[heading, subtitle], UILayoutConstraintAxisVertical, 3)];
    [_content addArrangedSubview:PPPortraitSymbol(Language.isRTL ? @"chevron.left" : @"chevron.right", 12, UIColor.ppTextSecondary)];
    self.accessibilityLabel = isDefault ? [NSString stringWithFormat:@"%@, %@", title, kLang(@"Default")] : title;
    self.accessibilityValue = detail;
}

- (void)showAction:(NSString *)title logout:(BOOL)logout
{
    [self resetContent];
    UILabel *label = PPPortraitLabel(17, YES, UIFontTextStyleHeadline);
    label.text = title;
    label.textColor = logout ? AppErrorClr : PPPortraitInk();
    if (logout) label.textAlignment = NSTextAlignmentCenter;
    else [_content addArrangedSubview:PPPortraitSymbol(@"plus", 16, label.textColor)];
    [_content addArrangedSubview:label];
    self.accessibilityLabel = title;
}

@end
