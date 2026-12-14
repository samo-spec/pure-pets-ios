//
//  PPAlertHelper.m
//  Pure Pets
//
//  Shared modal presentation for status, decisions, prompts and verification.
//

#import "PPAlertHelper.h"
#import "Language.h"
#import "Styling.h"
#import "GM.h"
#import "PPDesignTokens.h"
#import "PPFirebaseSessionBridge.h"
#import "PPThemeRefresh.h"
#import <math.h>

static const NSUInteger PPAlertCodeLength = 6;

#ifndef PPFontBold
#define PPFontBold(size) ([Styling respondsToSelector:@selector(fontBold:)] ? [Styling fontBold:(size)] : ([GM boldFontWithSize:(size)] ?: [UIFont systemFontOfSize:(size) weight:UIFontWeightBold]))
#endif

#ifndef PPFontMedium
#define PPFontMedium(size) ([Styling respondsToSelector:@selector(fontMedium:)] ? [Styling fontMedium:(size)] : ([GM MidFontWithSize:(size)] ?: [UIFont systemFontOfSize:(size) weight:UIFontWeightMedium]))
#endif

#ifndef PPFontRegular
#define PPFontRegular(size) ([Styling respondsToSelector:@selector(fontRegular:)] ? [Styling fontRegular:(size)] : ([GM fontWithSize:(size)] ?: [UIFont systemFontOfSize:(size) weight:UIFontWeightRegular]))
#endif

static NSString *PPAlertSanitizedText(NSString *text, NSString *fallbackKey) {
    if (text.length == 0) return text ?: @"";
    return [PPFirebaseSessionBridge publicMessageForText:text fallbackKey:fallbackKey] ?: text;
}

static NSString *PPAlertTrimmedText(NSString *value) {
    return [value isKindOfClass:NSString.class]
        ? [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
        : @"";
}

// MARK: - Action Item Model

@interface PPAlertActionItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) PPAlertActionStyle style;
@property (nonatomic, copy, nullable) AlertCompletionBlock completion;
@property (nonatomic, copy, nullable) PPAlertSimpleActionBlock simpleCompletion;

+ (instancetype)itemWithTitle:(NSString *)title
                         style:(PPAlertActionStyle)style
                    completion:(AlertCompletionBlock _Nullable)completion
              simpleCompletion:(PPAlertSimpleActionBlock _Nullable)simpleCompletion;
@end

@implementation PPAlertActionItem

+ (instancetype)itemWithTitle:(NSString *)title
                         style:(PPAlertActionStyle)style
                    completion:(AlertCompletionBlock _Nullable)completion
              simpleCompletion:(PPAlertSimpleActionBlock _Nullable)simpleCompletion {
    PPAlertActionItem *item = [[self alloc] init];
    item.title = title ?: @"";
    item.style = style;
    item.completion = completion;
    item.simpleCompletion = simpleCompletion;
    return item;
}

@end

// MARK: - Semantic Appearance Profile

@interface PPAlertAppearance : NSObject
@property (nonatomic, strong) UIColor *accentColor;
@property (nonatomic, copy) NSString *iconSystemName;
@property (nonatomic, strong) UIColor *badgeBackgroundColor;
@property (nonatomic, strong) UIColor *badgeForegroundColor;

+ (instancetype)appearanceForType:(PPAlertType)type;
@end

@implementation PPAlertAppearance

+ (instancetype)appearanceForType:(PPAlertType)type {
    PPAlertAppearance *appearance = [[self alloc] init];
    switch (type) {
        case PPAlertTypeSuccess:
            appearance.accentColor = [UIColor ppSuccess];
            appearance.iconSystemName = @"checkmark";
            break;
        case PPAlertTypeError:
            appearance.accentColor = [UIColor ppError];
            appearance.iconSystemName = @"exclamationmark.circle";
            break;
        case PPAlertTypeWarning:
            appearance.accentColor = [UIColor ppWarning];
            appearance.iconSystemName = @"exclamationmark.triangle";
            break;
        case PPAlertTypeInfo:
            appearance.accentColor = AppPrimaryClr ?: [UIColor ppInfo];
            appearance.iconSystemName = @"info.circle";
            break;
        case PPAlertTypeConfirmation:
            appearance.accentColor = AppPrimaryClr ?: [UIColor systemBlueColor];
            appearance.iconSystemName = @"questionmark.circle";
            break;
        case PPAlertTypeTextInput:
            appearance.accentColor = AppPrimaryClr ?: [UIColor systemBlueColor];
            appearance.iconSystemName = @"square.and.pencil";
            break;
    }
    appearance.badgeBackgroundColor = [appearance.accentColor colorWithAlphaComponent:0.12];
    appearance.badgeForegroundColor = appearance.accentColor;
    return appearance;
}

@end

// MARK: - Action presentation

// Keep the existing semantic hue while increasing contrast against the alert surface.
static UIColor *PPAlertSymbolInk(UIColor *color) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        UIColor *resolved = [color resolvedColorWithTraitCollection:traits];
        CGFloat r, g, b, a;
        if (![resolved getRed:&r green:&g blue:&b alpha:&a]) return resolved;
        BOOL dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
        CGFloat mix = dark ? 0.22 : 0.30;
        CGFloat offset = dark ? mix : 0;
        return [UIColor colorWithRed:r * (1 - mix) + offset
                               green:g * (1 - mix) + offset
                                blue:b * (1 - mix) + offset alpha:a];
    }];
}

static UIColor *PPAlertActionForeground(UIColor *background) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        UIColor *resolved = [background resolvedColorWithTraitCollection:traits];
        CGFloat r = 0, g = 0, b = 0, a = 1, w = 0;
        if (![resolved getRed:&r green:&g blue:&b alpha:&a]) {
            if (![resolved getWhite:&w alpha:&a]) return UIColor.whiteColor;
            r = g = b = w;
        }
        CGFloat (^linear)(CGFloat) = ^CGFloat(CGFloat c) {
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
        };
        CGFloat luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b);
        return luminance > 0.179 ? UIColor.blackColor : UIColor.whiteColor;
    }];
}

@interface PPAlertDecisionButton : UIButton
@end
@implementation PPAlertDecisionButton
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted && self.enabled ? 0.72 : 1.0;
}
- (CGSize)intrinsicContentSize {
    CGSize size = [super intrinsicContentSize];
    CGFloat available = self.bounds.size.width - self.contentEdgeInsets.left - self.contentEdgeInsets.right;
    if (available > 0) {
        CGSize textSize = [self.titleLabel sizeThatFits:CGSizeMake(available, CGFLOAT_MAX)];
        size.height = MAX(size.height, ceil(textSize.height) + self.contentEdgeInsets.top + self.contentEdgeInsets.bottom);
    }
    return size;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MAX(0, self.bounds.size.width - self.contentEdgeInsets.left - self.contentEdgeInsets.right);
    if (fabs(self.titleLabel.preferredMaxLayoutWidth - width) > 0.5) {
        self.titleLabel.preferredMaxLayoutWidth = width;
        [self invalidateIntrinsicContentSize];
    }
}
@end

// MARK: - PPAlert View

@interface PPAlert () <UITextFieldDelegate, UIPointerInteractionDelegate>

@property (nonatomic, assign) PPAlertType type;
@property (nonatomic, copy) NSString *alertTitle;
@property (nonatomic, copy) NSString *alertSubtitle;
@property (nonatomic, strong) UIImage *iconImage;
@property (nonatomic, copy) NSArray<PPAlertActionItem *> *actionItems;
@property (nonatomic, copy, nullable) NSString *textPlaceholder;
@property (nonatomic, copy, nullable) NSString *initialText;
@property (nonatomic, assign) BOOL secureEntry;
@property (nonatomic, assign) BOOL verificationCode;
@property (nonatomic, assign) UIKeyboardType keyboardType;
@property (nonatomic, assign) BOOL shouldDismissOnBackgroundTap;

@property (nonatomic, strong) UIView *dimmingView;
@property (nonatomic, strong) UIView *cardContainerView;
@property (nonatomic, strong) UIView *badgeView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIView *inputContainerView;
@property (nonatomic, strong) UITextField *textField;
@property (nonatomic, strong) UIStackView *headingStack;
@property (nonatomic, strong) UIStackView *cardStack;
@property (nonatomic, strong) UIStackView *scrollStack;
@property (nonatomic, strong) UIStackView *actionPanel;
@property (nonatomic, strong) UIStackView *buttonStackView;
@property (nonatomic, strong) UIStackView *codeProgress;
@property (nonatomic, assign) NSInteger defaultActionIndex;
@property (nonatomic, strong) UIScrollView *contentScrollView;

@property (nonatomic, strong) PPAlertAppearance *appearance;
@property (nonatomic, assign) BOOL readyForActions;
@property (nonatomic, assign) BOOL didRunPresentation;
@property (nonatomic, assign) BOOL isDismissingAlert;
@property (nonatomic, assign) CGSize lastContentViewportSize;

@end

@implementation PPAlert

#pragma mark - Initializers

- (instancetype)initWithType:(PPAlertType)type
                       title:(NSString *)title
                    subtitle:(NSString *)subtitle
                        icon:(UIImage * _Nullable)icon
                confirmTitle:(NSString * _Nullable)confirmTitle
                 cancelTitle:(NSString * _Nullable)cancelTitle
               confirmAction:(AlertCompletionBlock _Nullable)confirmAction
                cancelAction:(void(^ _Nullable)(void))cancelAction {
    NSMutableArray<PPAlertActionItem *> *actions = [NSMutableArray array];
    NSString *safeConfirmTitle = confirmTitle.length ? confirmTitle : (kLang(@"OK") ?: @"OK");
    if (cancelTitle.length > 0) {
        [actions addObject:[PPAlertActionItem itemWithTitle:cancelTitle
                                                      style:PPAlertActionStyleCancel
                                                 completion:nil
                                           simpleCompletion:cancelAction]];
    }
    [actions addObject:[PPAlertActionItem itemWithTitle:safeConfirmTitle
                                                  style:(type == PPAlertTypeError ? PPAlertActionStyleDestructive : PPAlertActionStylePrimary)
                                             completion:confirmAction
                                       simpleCompletion:nil]];

    return [self initWithType:type
                        title:title
                     subtitle:subtitle
                         icon:icon
                      actions:actions
                  placeholder:nil
                  initialText:nil
                  secureEntry:NO
                 keyboardType:UIKeyboardTypeDefault
 shouldDismissOnBackgroundTap:(cancelTitle.length > 0)];
}

- (instancetype)initWithType:(PPAlertType)type
                       title:(NSString *)title
                    subtitle:(NSString *)subtitle
                        icon:(UIImage * _Nullable)icon
                     actions:(NSArray<PPAlertActionItem *> *)actions
                 placeholder:(NSString * _Nullable)placeholder
                 initialText:(NSString * _Nullable)initialText
                 secureEntry:(BOOL)secureEntry
                keyboardType:(UIKeyboardType)keyboardType
 shouldDismissOnBackgroundTap:(BOOL)shouldDismissOnBackgroundTap {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;

    _type = type;
    NSString *titleFallbackKey = type == PPAlertTypeError ? @"Error" :
        (type == PPAlertTypeWarning ? @"alert_eyebrow_warning" : @"Info");
    _alertTitle = PPAlertSanitizedText(title, titleFallbackKey);
    _alertSubtitle = PPAlertSanitizedText(subtitle, @"SomethingWentWrong");
    _appearance = [PPAlertAppearance appearanceForType:type];
    // A caller may have filtered out every unavailable option.
    _actionItems = actions.count ? [actions copy] :
        @[[PPAlertActionItem itemWithTitle:kLang(@"OK") style:PPAlertActionStyleCancel completion:nil simpleCompletion:nil]];
    _defaultActionIndex = NSNotFound;
    NSUInteger primaryCount = 0;
    BOOL hasDestructive = NO;
    for (NSUInteger i = 0; i < _actionItems.count; i++) {
        PPAlertActionStyle style = _actionItems[i].style;
        if (style == PPAlertActionStyleDestructive) hasDestructive = YES;
        if (style == PPAlertActionStylePrimary) {
            _defaultActionIndex = i;
            primaryCount++;
        }
    }
    // Never infer a default from the last row of a list of alternatives.
    if (primaryCount != 1) _defaultActionIndex = NSNotFound;
    if (hasDestructive && !primaryCount) _appearance = [PPAlertAppearance appearanceForType:PPAlertTypeError];
    _iconImage = icon ?: [UIImage systemImageNamed:_appearance.iconSystemName];
    _textPlaceholder = placeholder;
    _initialText = initialText;
    _secureEntry = secureEntry;
    _keyboardType = keyboardType;
    _shouldDismissOnBackgroundTap = shouldDismissOnBackgroundTap;
    _autoFocusTextField = NO;

    self.backgroundColor = UIColor.clearColor;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;

    [self buildHierarchy];
    [self updateInputAppearance];
    [self buildActions];
    [self preparePresentationState];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

#pragma mark - Alert layout

- (void)buildHierarchy {
    self.accessibilityViewIsModal = YES;
    self.accessibilityIdentifier = @"pp.alert";
    self.dimmingView = [UIView new];
    self.dimmingView.translatesAutoresizingMaskIntoConstraints = NO;
    self.dimmingView.backgroundColor = [UIColor colorWithWhite:0 alpha:0.46];
    self.dimmingView.isAccessibilityElement = NO;
    [self addSubview:self.dimmingView];

    UIButton *dismissButton = [UIButton buttonWithType:UIButtonTypeCustom];
    dismissButton.translatesAutoresizingMaskIntoConstraints = NO;
    dismissButton.isAccessibilityElement = NO;
    [dismissButton addTarget:self action:@selector(backgroundTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:dismissButton];

    self.cardContainerView = [UIView new];
    self.cardContainerView.translatesAutoresizingMaskIntoConstraints = NO;
    self.cardContainerView.backgroundColor = UIColor.ppSurface;
    PPApplyContinuousCorners(self.cardContainerView, PPCornerHero);
    self.cardContainerView.clipsToBounds = YES;
    self.cardContainerView.semanticContentAttribute = self.semanticContentAttribute;
    [self addSubview:self.cardContainerView];

    self.contentScrollView = [UIScrollView new];
    self.contentScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.contentScrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.contentScrollView.showsHorizontalScrollIndicator = NO;

    UIStackView *message = [self messageStack];
    self.actionPanel = [self makeActionPanel];
    // Start with everything reachable in a single viewport. After measuring the
    // actual buttons, the panel can sit below the scroller without moving the field.
    self.scrollStack = [[UIStackView alloc] initWithArrangedSubviews:@[message, self.actionPanel]];
    self.scrollStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollStack.axis = UILayoutConstraintAxisVertical;
    [self.contentScrollView addSubview:self.scrollStack];

    self.cardStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.contentScrollView]];
    self.cardStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.cardStack.axis = UILayoutConstraintAxisVertical;
    [self.cardContainerView addSubview:self.cardStack];

    UILayoutGuide *safe = self.safeAreaLayoutGuide;
    UILayoutGuide *body = self.contentScrollView.contentLayoutGuide;
    UILayoutGuide *frame = self.contentScrollView.frameLayoutGuide;
    UIView *card = self.cardContainerView;
    CGFloat preferredWidth = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad ? 440 : 366;
    NSLayoutConstraint *width = [card.widthAnchor constraintEqualToConstant:preferredWidth];
    width.priority = 999;
    NSLayoutConstraint *center = [card.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor];
    center.priority = UILayoutPriorityDefaultLow;
    NSLayoutConstraint *fit = [frame.heightAnchor constraintEqualToAnchor:body.heightAnchor];
    fit.priority = UILayoutPriorityDefaultHigh - 1;
    NSLayoutConstraint *keyboard = [card.bottomAnchor constraintLessThanOrEqualToAnchor:self.keyboardLayoutGuide.topAnchor constant:-PPSpaceMD];
    keyboard.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [self.dimmingView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.dimmingView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.dimmingView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.dimmingView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [dismissButton.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [dismissButton.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [dismissButton.topAnchor constraintEqualToAnchor:self.topAnchor],
        [dismissButton.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [card.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        center, width, fit, keyboard,
        [card.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:PPSpaceLG],
        [card.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-PPSpaceLG],
        [card.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:PPSpaceMD],
        [card.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-PPSpaceMD],
        [self.cardStack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [self.cardStack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [self.cardStack.topAnchor constraintEqualToAnchor:card.topAnchor],
        [self.cardStack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [frame.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin],
        [body.widthAnchor constraintEqualToAnchor:frame.widthAnchor],
        [self.scrollStack.leadingAnchor constraintEqualToAnchor:body.leadingAnchor],
        [self.scrollStack.trailingAnchor constraintEqualToAnchor:body.trailingAnchor],
        [self.scrollStack.topAnchor constraintEqualToAnchor:body.topAnchor],
        [self.scrollStack.bottomAnchor constraintEqualToAnchor:body.bottomAnchor]
    ]];
}

- (UIStackView *)messageStack {
    self.badgeView = [UIView new];
    PPApplyContinuousCorners(self.badgeView, PPCorner16);
    self.badgeView.backgroundColor = self.appearance.badgeBackgroundColor;
    self.badgeView.isAccessibilityElement = NO;
    self.iconView = [[UIImageView alloc] initWithImage:self.iconImage];
    self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
    self.iconView.contentMode = UIViewContentModeScaleAspectFit;
    self.iconView.tintColor = PPAlertSymbolInk(self.appearance.badgeForegroundColor);
    self.iconView.isAccessibilityElement = NO;
    [self.badgeView addSubview:self.iconView];
    [NSLayoutConstraint activateConstraints:@[
        [self.badgeView.widthAnchor constraintEqualToConstant:PPTouchTargetMin],
        [self.badgeView.heightAnchor constraintEqualToAnchor:self.badgeView.widthAnchor],
        [self.iconView.centerXAnchor constraintEqualToAnchor:self.badgeView.centerXAnchor],
        [self.iconView.centerYAnchor constraintEqualToAnchor:self.badgeView.centerYAnchor],
        [self.iconView.widthAnchor constraintEqualToConstant:PPSpaceXL],
        [self.iconView.heightAnchor constraintEqualToAnchor:self.iconView.widthAnchor]
    ]];

    self.titleLabel = [UILabel new];
    self.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:PPFontBold(PPFontTitle2)];
    self.titleLabel.textColor = UIColor.ppTextPrimary;
    self.titleLabel.text = self.alertTitle;
    self.titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    self.titleLabel.accessibilityIdentifier = @"pp.alert.title";

    self.subtitleLabel = [UILabel new];
    self.subtitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:PPFontRegular(PPFontBody)];
    self.subtitleLabel.textColor = UIColor.ppTextSecondary;
    self.subtitleLabel.text = self.alertSubtitle;
    self.subtitleLabel.hidden = self.alertSubtitle.length == 0;
    self.subtitleLabel.accessibilityIdentifier = @"pp.alert.message";
    for (UILabel *label in @[self.titleLabel, self.subtitleLabel]) {
        label.adjustsFontForContentSizeCategory = YES;
        label.numberOfLines = 0;
        label.textAlignment = Language.alignmentForCurrentLanguage;
        [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    }

    self.headingStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.badgeView, self.titleLabel]];
    self.headingStack.spacing = PPSpaceMD;
    self.headingStack.semanticContentAttribute = self.semanticContentAttribute;
    self.headingStack.alignment = UIStackViewAlignmentCenter;
    UIStackView *message = [[UIStackView alloc] initWithArrangedSubviews:@[self.headingStack, self.subtitleLabel]];
    message.axis = UILayoutConstraintAxisVertical;
    message.spacing = PPSpaceMD;
    message.layoutMarginsRelativeArrangement = YES;
    message.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(PPSpaceXL, PPSpaceXL, PPSpaceXL, PPSpaceXL);
    if (self.type == PPAlertTypeTextInput) {
        [message addArrangedSubview:[self makeInputView]];
        [message setCustomSpacing:PPSpaceBase afterView:self.subtitleLabel];
    }
    return message;
}

- (UIView *)makeInputView {
    UIControl *input = [UIControl new];
    input.isAccessibilityElement = NO;
    [input addTarget:self action:@selector(focusInput) forControlEvents:UIControlEventTouchUpInside];
    self.inputContainerView = input;
    self.inputContainerView.backgroundColor = UIColor.ppBackground;
    PPApplyContinuousCorners(self.inputContainerView, PPCorner16);
    self.textField = [UITextField new];
    self.textField.translatesAutoresizingMaskIntoConstraints = NO;
    self.textField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:PPFontMedium(PPFontBody)];
    self.textField.textColor = UIColor.ppTextPrimary;
    self.textField.tintColor = UIColor.ppAccentText;
    self.textField.placeholder = self.textPlaceholder;
    self.textField.accessibilityLabel = self.textPlaceholder.length ? self.textPlaceholder : self.alertTitle;
    self.textField.accessibilityIdentifier = @"pp.alert.input";
    self.textField.secureTextEntry = self.secureEntry;
    self.textField.text = self.initialText ?: @"";
    self.textField.keyboardType = self.keyboardType;
    self.textField.returnKeyType = UIReturnKeyDone;
    self.textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.textField.textAlignment = Language.alignmentForCurrentLanguage;
    self.textField.adjustsFontForContentSizeCategory = YES;
    self.textField.delegate = self;
    [self.textField setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [self.textField setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [self.inputContainerView addSubview:self.textField];
    [NSLayoutConstraint activateConstraints:@[
        [self.inputContainerView.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG],
        [self.textField.leadingAnchor constraintEqualToAnchor:self.inputContainerView.leadingAnchor constant:PPSpaceBase],
        [self.textField.trailingAnchor constraintEqualToAnchor:self.inputContainerView.trailingAnchor constant:-PPSpaceBase],
        [self.textField.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin],
        [self.textField.topAnchor constraintEqualToAnchor:self.inputContainerView.topAnchor constant:PPSpaceSM],
        [self.textField.bottomAnchor constraintEqualToAnchor:self.inputContainerView.bottomAnchor constant:-PPSpaceSM]
    ]];
    return self.inputContainerView;
}

- (UIStackView *)makeActionPanel {
    UIView *rule = [UIView new];
    rule.backgroundColor = UIColor.ppSurfaceBorder;
    [rule.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale].active = YES;
    self.buttonStackView = [UIStackView new];
    self.buttonStackView.axis = UILayoutConstraintAxisVertical;
    self.buttonStackView.spacing = PPSpaceSM;
    self.buttonStackView.semanticContentAttribute = self.semanticContentAttribute;
    self.buttonStackView.layoutMarginsRelativeArrangement = YES;
    self.buttonStackView.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(PPSpaceBase, PPSpaceBase, PPSpaceBase, PPSpaceBase);
    UIStackView *panel = [[UIStackView alloc] initWithArrangedSubviews:@[rule, self.buttonStackView]];
    panel.axis = UILayoutConstraintAxisVertical;
    panel.backgroundColor = UIColor.ppBackground;
    return panel;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.cardContainerView.bounds);
    if (width <= 0) return;
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    CGFloat titleWidth = width - 2 * PPSpaceXL - PPTouchTargetMin - self.headingStack.spacing;
    CGFloat titleHeight = [self.titleLabel sizeThatFits:CGSizeMake(MAX(1, titleWidth), CGFLOAT_MAX)].height;
    BOOL stacked = large || titleHeight > ceil(self.titleLabel.font.lineHeight * 2);
    UILayoutConstraintAxis headingAxis = stacked ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    if (self.headingStack.axis != headingAxis) {
        self.headingStack.axis = headingAxis;
        self.headingStack.alignment = stacked ? UIStackViewAlignmentLeading : UIStackViewAlignmentCenter;
    }

    CGFloat half = (width - 2 * PPSpaceBase - self.buttonStackView.spacing) / 2;
    BOOL pair = !large && self.actionItems.count == 2;
    if (pair) {
        for (UIButton *button in self.buttonStackView.arrangedSubviews) {
            CGFloat textWidth = [button.currentTitle sizeWithAttributes:@{NSFontAttributeName:button.titleLabel.font}].width;
            if (self.actionItems[button.tag].style == PPAlertActionStyleDestructive ||
                [button.currentTitle containsString:@"\n"] || ceil(textWidth) + 2 * PPSpaceBase > half) {
                pair = NO;
                break;
            }
        }
    }
    UILayoutConstraintAxis axis = pair ? UILayoutConstraintAxisHorizontal : UILayoutConstraintAxisVertical;
    if (self.buttonStackView.axis != axis) {
        self.buttonStackView.axis = axis;
        self.buttonStackView.distribution = pair ? UIStackViewDistributionFillEqually : UIStackViewDistributionFill;
    }

    if (self.isDismissingAlert) return;
    [self.cardContainerView layoutIfNeeded];
    CGRect safe = self.safeAreaLayoutGuide.layoutFrame;
    CGFloat bottom = MIN(CGRectGetMaxY(safe), CGRectGetMinY(self.keyboardLayoutGuide.layoutFrame));
    CGFloat available = bottom - CGRectGetMinY(safe) - 2 * PPSpaceMD;
    CGFloat panelHeight = CGRectGetHeight(self.actionPanel.bounds);
    CGFloat readable = MAX(2 * PPButtonHeightLG, CGRectGetHeight(self.inputContainerView.bounds) + 2 * PPSpaceXL);
    BOOL pin = panelHeight > 0 && available - panelHeight >= readable;
    UIStackView *owner = pin ? self.cardStack : self.scrollStack;
    if (self.actionPanel.superview != owner) {
        [self.actionPanel removeFromSuperview];
        [owner addArrangedSubview:self.actionPanel];
        [self setNeedsLayout];
    }
    CGSize viewport = self.contentScrollView.bounds.size;
    if (!CGSizeEqualToSize(viewport, self.lastContentViewportSize)) {
        self.lastContentViewportSize = viewport;
        [self revealFocusedInput];
    }
}

- (void)focusInput {
    if (!self.isDismissingAlert) [self.textField becomeFirstResponder];
}

- (void)revealFocusedInput {
    if (!self.textField.isFirstResponder || self.isDismissingAlert) return;
    CGRect field = [self.inputContainerView convertRect:self.inputContainerView.bounds toView:self.contentScrollView];
    [self.contentScrollView scrollRectToVisible:CGRectInset(field, 0, -PPSpaceSM) animated:NO];
}

- (void)updateInputAppearance {
    if (!self.inputContainerView) return;
    BOOL focused = self.textField.isFirstResponder;
    self.inputContainerView.layer.borderWidth = focused ? PPSpaceXXS : 1.0;
    [self.inputContainerView pp_setBorderColor:focused ? UIColor.ppAccentText : UIColor.ppSurfaceBorder];
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    [self updateInputAppearance];
    [self revealFocusedInput];
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    [self updateInputAppearance];
}

#pragma mark - Action Buttons & iPad Pointer Interactions

- (void)buildActions {
    for (NSInteger idx = 0; idx < self.actionItems.count; idx += 1) {
        PPAlertActionItem *item = self.actionItems[idx];
        UIButton *button = [self actionButtonForItem:item atIndex:idx];
        button.tag = idx;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"pp.alert.action.%ld", (long)idx];
        [button addTarget:self action:@selector(actionButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.buttonStackView addArrangedSubview:button];
        // The old, pinned panel can briefly exceed a resized window before it moves.
        NSLayoutConstraint *target = [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG];
        target.priority = 999;
        target.active = YES;
        if (idx > 0 && item.style == PPAlertActionStyleCancel &&
            self.actionItems[idx - 1].style == PPAlertActionStyleDestructive) {
            [self.buttonStackView setCustomSpacing:PPSpaceBase afterView:self.buttonStackView.arrangedSubviews[idx - 1]];
        }

        // iPad Pointer Hover Integration
        if (@available(iOS 13.4, *)) {
            UIPointerInteraction *pointer = [[UIPointerInteraction alloc] initWithDelegate:self];
            [button addInteraction:pointer];
        }
    }
}

- (UIButton *)actionButtonForItem:(PPAlertActionItem *)item atIndex:(NSInteger)index {
    UIButton *button = [[PPAlertDecisionButton alloc] initWithFrame:CGRectZero];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    PPApplyContinuousCorners(button, PPCorner16);
    BOOL destructive = item.style == PPAlertActionStyleDestructive;
    BOOL primary = index == self.defaultActionIndex;
    UIFont *font = (primary || destructive) ? PPFontBold(PPFontHeadline) : PPFontMedium(PPFontHeadline);
    button.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:font];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.titleLabel.lineBreakMode = NSLineBreakByWordWrapping;
    button.contentEdgeInsets = UIEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    [button setTitle:item.title forState:UIControlStateNormal];
    [button setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1 forAxis:UILayoutConstraintAxisVertical];

    UIColor *ink = UIColor.ppTextPrimary;
    if (primary) {
        button.backgroundColor = UIColor.ppAccentText;
        ink = PPAlertActionForeground(button.backgroundColor);
    } else if (item.style != PPAlertActionStyleCancel) {
        button.backgroundColor = UIColor.ppSurface;
        button.layer.borderWidth = 1;
        UIColor *border = UIColor.ppSurfaceBorder;
        if (destructive) {
            ink = PPAlertSymbolInk(UIColor.ppError);
            border = [ink colorWithAlphaComponent:0.32];
        }
        [button pp_setBorderColor:border];
    }
    [button setTitleColor:ink forState:UIControlStateNormal];
    [button setTitleColor:UIColor.ppTextSecondary forState:UIControlStateDisabled];
    return button;
}

#pragma mark - Hardware keyboard

- (BOOL)canBecomeFirstResponder {
    return YES;
}

- (NSArray<UIKeyCommand *> *)keyCommands {
    NSMutableArray<UIKeyCommand *> *commands = [NSMutableArray array];
    if (self.defaultActionIndex != NSNotFound) {
        [commands addObject:[UIKeyCommand keyCommandWithInput:@"\r" modifierFlags:0 action:@selector(pp_keyboardConfirmAction)]];
    }
    if (self.shouldDismissOnBackgroundTap) {
        [commands addObject:[UIKeyCommand keyCommandWithInput:UIKeyInputEscape modifierFlags:0 action:@selector(pp_keyboardCancelAction)]];
    }
    return commands;
}

- (void)pp_keyboardConfirmAction {
    if (self.defaultActionIndex == NSNotFound || self.textField.markedTextRange) return;
    [self handleActionIndex:self.defaultActionIndex];
}

- (void)pp_keyboardCancelAction {
    [self backgroundTapped];
}

#pragma mark - UIPointerInteractionDelegate (iPad)

- (nullable UIPointerStyle *)pointerInteraction:(UIPointerInteraction *)interaction
                                 styleForRegion:(UIPointerRegion *)region API_AVAILABLE(ios(13.4)) {
    if ([interaction.view isKindOfClass:[UIButton class]]) {
        UITargetedPreview *preview = [[UITargetedPreview alloc] initWithView:interaction.view];
        return [UIPointerStyle styleWithEffect:[UIPointerHighlightEffect effectWithPreview:preview] shape:nil];
    }
    return nil;
}

#pragma mark - Keyboard Management

- (void)configureVerificationCode {
    self.verificationCode = YES;
    self.textField.textContentType = UITextContentTypeOneTimeCode;
    self.textField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.textField.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    self.textField.textAlignment = NSTextAlignmentCenter;
    self.textField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:PPFontTitle2 weight:UIFontWeightMedium]];
    self.autoFocusTextField = YES;

    // The field owns the digits and AutoFill. These marks only show progress.
    UIStackView *progress = [UIStackView new];
    progress.translatesAutoresizingMaskIntoConstraints = NO;
    progress.distribution = UIStackViewDistributionFillEqually;
    progress.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    progress.userInteractionEnabled = NO;
    progress.accessibilityElementsHidden = YES;
    progress.spacing = PPSpaceXS;
    for (NSUInteger index = 0; index < PPAlertCodeLength; index++) {
        UIView *mark = [UIView new];
        mark.layer.cornerRadius = 1;
        [progress addArrangedSubview:mark];
    }
    [self.inputContainerView addSubview:progress];
    [NSLayoutConstraint activateConstraints:@[
        [progress.leadingAnchor constraintEqualToAnchor:self.inputContainerView.leadingAnchor constant:PPSpaceBase],
        [progress.trailingAnchor constraintEqualToAnchor:self.inputContainerView.trailingAnchor constant:-PPSpaceBase],
        [progress.bottomAnchor constraintEqualToAnchor:self.inputContainerView.bottomAnchor constant:-PPSpaceMDHalf],
        [progress.heightAnchor constraintEqualToConstant:PPSpaceXXS]
    ]];
    self.codeProgress = progress;
    [self.textField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];
    [self textFieldDidChange:self.textField];
}

- (void)textFieldDidChange:(UITextField *)textField {
    if (textField.markedTextRange) return;
    NSMutableString *digits = [NSMutableString string];
    NSString *raw = textField.text;
    for (NSUInteger i = 0; i < raw.length && digits.length < PPAlertCodeLength; i++) {
        unichar c = [raw characterAtIndex:i];
        if (c >= 0x0660 && c <= 0x0669) c = c - 0x0660 + '0';
        if (c >= 0x06F0 && c <= 0x06F9) c = c - 0x06F0 + '0';
        if (c >= '0' && c <= '9') [digits appendFormat:@"%C", c];
    }
    if (![raw isEqualToString:digits]) textField.text = digits;
    NSArray<UIView *> *marks = self.codeProgress.arrangedSubviews;
    for (NSUInteger i = 0; i < marks.count; i++) {
        marks[i].backgroundColor = i < digits.length ? UIColor.ppAccentText : UIColor.ppSurfaceBorder;
    }
    if (self.defaultActionIndex != NSNotFound) {
        UIButton *confirm = (UIButton *)self.buttonStackView.arrangedSubviews[self.defaultActionIndex];
        confirm.enabled = digits.length == PPAlertCodeLength;
        confirm.backgroundColor = confirm.enabled ? UIColor.ppAccentText : UIColor.ppSurfaceBorder;
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField.markedTextRange) return NO;
    if (self.defaultActionIndex == NSNotFound) {
        [textField resignFirstResponder];
        [self becomeFirstResponder];
    } else {
        [self pp_keyboardConfirmAction];
    }
    return NO;
}

#pragma mark - Presentation & Dismissal Lifecycle

- (void)preparePresentationState {
    self.dimmingView.alpha = 0.0;
    self.cardContainerView.alpha = 0.0;

    if (!UIAccessibilityIsReduceMotionEnabled()) {
        self.cardContainerView.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.98, 0.98), CGAffineTransformMakeTranslation(0, 10));
    }
}

- (void)showInViewController:(UIViewController * _Nullable)vc {
    if (self.didRunPresentation || self.isDismissingAlert) return;
    UIWindow *window = vc.view.window;
    if (!window) {
        if (@available(iOS 13.0, *)) {
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if ([scene isKindOfClass:[UIWindowScene class]] &&
                    scene.activationState == UISceneActivationStateForegroundActive) {
                    UIWindowScene *windowScene = (UIWindowScene *)scene;
                    for (UIWindow *w in windowScene.windows) {
                        if (w.isKeyWindow) {
                            window = w;
                            break;
                        }
                    }
                    if (!window) window = windowScene.windows.firstObject;
                    if (window) break;
                }
            }
        }
    }
    if (!window) {
        window = [UIApplication sharedApplication].keyWindow ?: [UIApplication sharedApplication].windows.firstObject;
    }
    if (!window) return;

    self.didRunPresentation = YES;
    [window addSubview:self];
    [NSLayoutConstraint activateConstraints:@[
        [self.leadingAnchor constraintEqualToAnchor:window.leadingAnchor],
        [self.trailingAnchor constraintEqualToAnchor:window.trailingAnchor],
        [self.topAnchor constraintEqualToAnchor:window.topAnchor],
        [self.bottomAnchor constraintEqualToAnchor:window.bottomAnchor]
    ]];

    [window layoutIfNeeded];
    [self becomeFirstResponder];

    // Match feedback to the message, independently of button styling.
    if (@available(iOS 10.0, *)) {
        UINotificationFeedbackGenerator *feedback = [[UINotificationFeedbackGenerator alloc] init];
        switch (self.type) {
            case PPAlertTypeSuccess:
                [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];
                break;
            case PPAlertTypeError:
                [feedback notificationOccurred:UINotificationFeedbackTypeError];
                break;
            case PPAlertTypeWarning:
                [feedback notificationOccurred:UINotificationFeedbackTypeWarning];
                break;
            default:
                break;
        }
    }

    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    if (reduce) self.cardContainerView.transform = CGAffineTransformIdentity;
    [UIView animateWithDuration:reduce ? 0.18 : PPAnimDurationNormal
                          delay:0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.dimmingView.alpha = 1;
        self.cardContainerView.alpha = 1;
        self.cardContainerView.transform = CGAffineTransformIdentity;
    } completion:^(__unused BOOL finished) {
        if (self.isDismissingAlert || !self.window) return;
        self.readyForActions = YES;
        if (self.textField.isFirstResponder) return;
        if (self.autoFocusTextField && [self.textField becomeFirstResponder]) return;
        UIView *first = self.alertTitle.length ? self.titleLabel : self.subtitleLabel;
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, first.hidden ? nil : first);
    }];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    // Consume a second tap on the opener while the card or backdrop is in transition.
    if (hit && (!self.readyForActions || self.isDismissingAlert)) return self;
    return hit;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];
    if (self.textField.isFirstResponder) {
        [self.textField resignFirstResponder];
    }
}

- (void)dismissWithCompletion:(void(^ _Nullable)(void))completion {
    if (self.isDismissingAlert) return;
    self.isDismissingAlert = YES;
    // Keep the modal hit-test shield active until removal; callbacks are guarded.
    [self endEditing:YES];
    [self resignFirstResponder];

    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    [UIView animateWithDuration:reduce ? PPAnimDurationFast : 0.18
                          delay:0
                        options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.dimmingView.alpha = 0;
        self.cardContainerView.alpha = 0;
        if (!reduce) self.cardContainerView.transform = CGAffineTransformMakeTranslation(0, PPSpaceXS);
    } completion:^(__unused BOOL finished) {
        [self removeFromSuperview];
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
        if (completion) completion();
    }];
}

- (void)backgroundTapped {
    if (!self.readyForActions || self.isDismissingAlert || !self.shouldDismissOnBackgroundTap) return;

    for (NSInteger idx = 0; idx < self.actionItems.count; idx += 1) {
        if (self.actionItems[idx].style == PPAlertActionStyleCancel) {
            [self handleActionIndex:idx];
            return;
        }
    }
    [self dismissWithCompletion:nil];
}

- (BOOL)accessibilityPerformEscape {
    if (!self.readyForActions || !self.shouldDismissOnBackgroundTap || self.isDismissingAlert) return NO;
    [self backgroundTapped];
    return YES;
}

- (void)actionButtonTapped:(UIButton *)sender {
    if (!self.readyForActions || self.isDismissingAlert || !sender.enabled) return;
    if (@available(iOS 10.0, *)) {
        UIImpactFeedbackGenerator *impact = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [impact impactOccurred];
    }
    [self handleActionIndex:sender.tag];
}

- (void)handleActionIndex:(NSInteger)idx {
    if (!self.readyForActions || self.isDismissingAlert || idx < 0 || idx >= self.actionItems.count) return;
    PPAlertActionItem *item = self.actionItems[idx];
    NSString *inputText = PPAlertTrimmedText(self.textField.text);
    if (self.verificationCode && item.style == PPAlertActionStylePrimary &&
        (self.textField.markedTextRange || inputText.length != PPAlertCodeLength)) return;

    [self dismissWithCompletion:^{
        if (item.completion) {
            item.completion(inputText, (item.style != PPAlertActionStyleCancel));
        } else if (item.simpleCompletion) {
            item.simpleCompletion();
        }
    }];
}

@end

// MARK: - PPAlertHelper Facade Implementation

static PPAlertActionStyle PPAlertStyleForAction(UIAlertActionStyle style, PPAlertActionStyle fallback) {
    if (style == UIAlertActionStyleDestructive) return PPAlertActionStyleDestructive;
    if (style == UIAlertActionStyleCancel) return PPAlertActionStyleCancel;
    return fallback;
}

@implementation PPAlertHelper

+ (void)showVerificationCodeIn:(UIViewController *)vc title:(NSString *)title subtitle:(NSString *)subtitle placeholder:(NSString *)placeholder confirm:(NSString *)confirm cancel:(NSString *)cancel completion:(void (^)(NSString * _Nullable))completion {
    NSArray *actions = @[
        [PPAlertActionItem itemWithTitle:confirm style:PPAlertActionStylePrimary completion:^(NSString *text, BOOL didConfirm) { if (completion) completion(text); } simpleCompletion:nil],
        [PPAlertActionItem itemWithTitle:cancel style:PPAlertActionStyleCancel completion:nil simpleCompletion:^{ if (completion) completion(nil); }]
    ];
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeTextInput title:title subtitle:subtitle icon:[UIImage systemImageNamed:@"shield.checkered"] actions:actions placeholder:placeholder initialText:nil secureEntry:NO keyboardType:UIKeyboardTypeNumberPad shouldDismissOnBackgroundTap:NO];
    [alert configureVerificationCode];
    [alert showInViewController:vc];
}


+ (void)showSuccessIn:(UIViewController * _Nullable)vc
                title:(NSString *)title
             subtitle:(NSString *)subtitle {
    [self showSuccessIn:vc title:title subtitle:subtitle OKAction:nil];
}

+ (void)showSuccessIn:(UIViewController * _Nullable)vc
                title:(NSString *)title
             subtitle:(NSString *)subtitle
             OKAction:(AlertCompletionBlock _Nullable)okAction {
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeSuccess
                                             title:title
                                          subtitle:subtitle
                                              icon:nil
                                      confirmTitle:kLang(@"OK") ?: @"OK"
                                       cancelTitle:nil
                                     confirmAction:okAction
                                      cancelAction:nil];
    [alert showInViewController:vc];
}

+ (void)showSuccessIn:(UIViewController * _Nullable)vc
                title:(NSString *)title
             subtitle:(NSString *)subtitle
        confirmAction:(AlertCompletionBlock _Nullable)confirmAction
         cancelAction:(void (^)(void))cancelAction {
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeSuccess
                                             title:title
                                          subtitle:subtitle
                                              icon:nil
                                      confirmTitle:kLang(@"OK") ?: @"OK"
                                       cancelTitle:kLang(@"Cancel") ?: @"Cancel"
                                     confirmAction:confirmAction
                                      cancelAction:cancelAction];
    [alert showInViewController:vc];
}

+ (void)showFailIn:(UIViewController * _Nullable)vc
             title:(NSString *)title
          subtitle:(NSString * _Nullable)subtitle
        completion:(void (^ _Nullable)(void))completion {
    PPAlertActionItem *acknowledge = [PPAlertActionItem itemWithTitle:kLang(@"OK")
                                                               style:PPAlertActionStylePrimary
                                                          completion:nil
                                                    simpleCompletion:completion];
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeError title:title subtitle:subtitle ?: @""
                                              icon:nil actions:@[acknowledge] placeholder:nil initialText:nil
                                       secureEntry:NO keyboardType:UIKeyboardTypeDefault shouldDismissOnBackgroundTap:NO];
    [alert showInViewController:vc];
}

+ (void)showErrorIn:(UIViewController * _Nullable)vc
              title:(NSString *)title
           subtitle:(NSString * _Nullable)subtitle {
    [self showErrorIn:vc title:title subtitle:subtitle completion:nil];
}

+ (void)showErrorIn:(UIViewController * _Nullable)vc
              title:(NSString *)title
           subtitle:(NSString * _Nullable)subtitle
         completion:(void (^ _Nullable)(void))completion {
    [self showFailIn:vc title:title subtitle:subtitle completion:completion];
}

+ (void)showWarningIn:(UIViewController * _Nullable)vc
                title:(NSString *)title
             subtitle:(NSString * _Nullable)subtitle {
    [self showWarningIn:vc title:title subtitle:subtitle completion:nil];
}

+ (void)showWarningIn:(UIViewController * _Nullable)vc
                title:(NSString *)title
             subtitle:(NSString * _Nullable)subtitle
           completion:(void (^ _Nullable)(void))completion {
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeWarning
                                             title:title
                                          subtitle:subtitle ?: @""
                                              icon:nil
                                      confirmTitle:kLang(@"OK") ?: @"OK"
                                       cancelTitle:nil
                                     confirmAction:^(__unused NSString * _Nullable text, __unused BOOL didConfirm) {
        if (completion) completion();
    } cancelAction:completion];
    [alert showInViewController:vc];
}

+ (void)showInfoIn:(UIViewController * _Nullable)vc
              title:(NSString *)title
           subtitle:(NSString * _Nullable)subtitle {
    [self showInfoIn:vc title:title subtitle:subtitle completion:nil];
}

+ (void)showInfoIn:(UIViewController * _Nullable)vc
             title:(NSString *)title
          subtitle:(NSString *)subtitle
     primaryButton:(NSString *)primaryTitle
   secondaryButton:(NSString *)secondaryTitle
      primaryBlock:(PPAlertSimpleActionBlock)primaryBlock
    secondaryBlock:(PPAlertSimpleActionBlock)secondaryBlock {
    NSArray<PPAlertActionItem *> *actions = @[
        [PPAlertActionItem itemWithTitle:primaryTitle style:PPAlertActionStylePrimary completion:nil simpleCompletion:primaryBlock],
        [PPAlertActionItem itemWithTitle:secondaryTitle style:PPAlertActionStyleSecondary completion:nil simpleCompletion:secondaryBlock]
    ];
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeInfo title:title subtitle:subtitle icon:nil
                                       actions:actions placeholder:nil initialText:nil secureEntry:NO
                                  keyboardType:UIKeyboardTypeDefault shouldDismissOnBackgroundTap:NO];
    [alert showInViewController:vc];
}

+ (void)showInfoIn:(UIViewController * _Nullable)vc
              title:(NSString *)title
           subtitle:(NSString * _Nullable)subtitle
         completion:(void (^ _Nullable)(void))completion {
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeInfo
                                             title:title
                                          subtitle:subtitle ?: @""
                                              icon:nil
                                      confirmTitle:kLang(@"OK") ?: @"OK"
                                       cancelTitle:nil
                                     confirmAction:^(__unused NSString * _Nullable text, __unused BOOL didConfirm) {
        if (completion) completion();
    } cancelAction:completion];
    [alert showInViewController:vc];
}

+ (void)showConfirmationIn:(UIViewController * _Nullable)vc
                     title:(NSString *)title
                  subtitle:(NSString *)subtitle
             confirmButton:(NSString *)confirmTitle
              cancelButton:(NSString *)cancelTitle
                      icon:(UIImage * _Nullable)icon
               confirmBlock:(AlertCompletionBlock _Nullable)confirmBlock
                cancelBlock:(void(^ _Nullable)(void))cancelBlock {
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeConfirmation
                                             title:title
                                          subtitle:subtitle
                                              icon:icon
                                      confirmTitle:confirmTitle
                                        cancelTitle:cancelTitle
                                      confirmAction:confirmBlock
                                       cancelAction:cancelBlock];
    [alert showInViewController:vc];
}

+ (void)showConfirmationIn:(UIViewController * _Nullable)vc
                     title:(NSString *)title
                  subtitle:(NSString *)subtitle
               placeholder:(NSString * _Nullable)placeholder
             confirmButton:(NSString *)confirmTitle
              cancelButton:(NSString * _Nullable)cancelTitle
              confirmBlock:(void(^_Nullable)(void))confirmBlock
               cancelBlock:(void(^_Nullable)(void))cancelBlock {
    [self showConfirmationIn:vc
                       title:title
                    subtitle:subtitle
                 placeholder:placeholder
               confirmButton:confirmTitle
                cancelButton:cancelTitle
                        icon:nil
                confirmBlock:confirmBlock
                 cancelBlock:cancelBlock];
}

+ (void)showConfirmationIn:(UIViewController * _Nullable)vc
                     title:(NSString *)title
                  subtitle:(NSString *)subtitle
               placeholder:(NSString * _Nullable)placeholder
             confirmButton:(NSString *)confirmTitle
              cancelButton:(NSString * _Nullable)cancelTitle
                      icon:(UIImage * _Nullable)icon
              confirmBlock:(void(^_Nullable)(void))confirmBlock
               cancelBlock:(void(^_Nullable)(void))cancelBlock {
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeConfirmation
                                             title:title
                                          subtitle:subtitle
                                              icon:icon
                                      confirmTitle:confirmTitle
                                       cancelTitle:cancelTitle
                                     confirmAction:^(__unused NSString * _Nullable text, __unused BOOL didConfirm) {
        if (confirmBlock) confirmBlock();
    } cancelAction:cancelBlock];
    [alert showInViewController:vc];
}

+ (void)showThreeActionConfirmationIn:(UIViewController * _Nullable)vc
                                title:(NSString *)title
                             subtitle:(NSString * _Nullable)subtitle
                        primaryButton:(NSString *)primaryTitle
                         primaryStyle:(UIAlertActionStyle)primaryStyle
                      secondaryButton:(NSString *)secondaryTitle
                       secondaryStyle:(UIAlertActionStyle)secondaryStyle
                       tertiaryButton:(NSString *)tertiaryTitle
                        tertiaryStyle:(UIAlertActionStyle)tertiaryStyle
                         primaryBlock:(PPAlertSimpleActionBlock _Nullable)primaryBlock
                       secondaryBlock:(PPAlertSimpleActionBlock _Nullable)secondaryBlock
                        tertiaryBlock:(PPAlertSimpleActionBlock _Nullable)tertiaryBlock {
    NSMutableArray<PPAlertActionItem *> *actions = [NSMutableArray array];

    PPAlertActionStyle pStyle = PPAlertStyleForAction(primaryStyle, PPAlertActionStylePrimary);
    PPAlertActionStyle sStyle = PPAlertStyleForAction(secondaryStyle, PPAlertActionStyleSecondary);
    PPAlertActionStyle tStyle = PPAlertStyleForAction(tertiaryStyle, PPAlertActionStyleSecondary);

    if (primaryTitle.length) {
        [actions addObject:[PPAlertActionItem itemWithTitle:primaryTitle style:pStyle completion:nil simpleCompletion:primaryBlock]];
    }
    if (secondaryTitle.length) {
        [actions addObject:[PPAlertActionItem itemWithTitle:secondaryTitle style:sStyle completion:nil simpleCompletion:secondaryBlock]];
    }
    if (tertiaryTitle.length) {
        [actions addObject:[PPAlertActionItem itemWithTitle:tertiaryTitle style:tStyle completion:nil simpleCompletion:tertiaryBlock]];
    }

    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeConfirmation
                                             title:title
                                          subtitle:subtitle ?: @""
                                              icon:nil
                                           actions:actions
                                       placeholder:nil
                                       initialText:nil
                                       secureEntry:NO
                                      keyboardType:UIKeyboardTypeDefault
                      shouldDismissOnBackgroundTap:(tStyle == PPAlertActionStyleCancel)];
    [alert showInViewController:vc];
}

+ (void)showTextFieldAlertIn:(UIViewController * _Nullable)vc
                    title:(NSString *)title
                 subtitle:(NSString * _Nullable)subtitle
              placeholder:(NSString * _Nullable)placeholder
              initialText:(NSString * _Nullable)initialText
              confirmText:(NSString * _Nullable)confirmText
               cancelText:(NSString * _Nullable)cancelText
              completion:(AlertCompletionBlock)completion {
    [self showTextFieldAlertIn:vc
                         title:title
                      subtitle:subtitle
                   placeholder:placeholder
                   initialText:initialText
                   confirmText:confirmText
                    cancelText:cancelText
                   destructive:NO
                    completion:completion];
}

+ (void)showTextFieldAlertIn:(UIViewController * _Nullable)vc
                       title:(NSString *)title
                    subtitle:(NSString * _Nullable)subtitle
                 placeholder:(NSString * _Nullable)placeholder
                 initialText:(NSString * _Nullable)initialText
                 confirmText:(NSString * _Nullable)confirmText
                  cancelText:(NSString * _Nullable)cancelText
                 destructive:(BOOL)destructive
                  completion:(AlertCompletionBlock)completion {
    NSMutableArray<PPAlertActionItem *> *actions = [NSMutableArray array];

    if (cancelText.length > 0) {
        [actions addObject:[PPAlertActionItem itemWithTitle:cancelText
                                                      style:PPAlertActionStyleCancel
                                                 completion:^(__unused NSString * _Nullable text, __unused BOOL didConfirm) {
            if (completion) completion(nil, NO);
        } simpleCompletion:nil]];
    }

    NSString *safeConfirmText = confirmText.length ? confirmText : (kLang(@"OK") ?: @"OK");
    PPAlertActionStyle confirmStyle = destructive ? PPAlertActionStyleDestructive : PPAlertActionStylePrimary;
    [actions addObject:[PPAlertActionItem itemWithTitle:safeConfirmText
                                                  style:confirmStyle
                                             completion:^(NSString * _Nullable text, __unused BOOL didConfirm) {
        if (completion) completion(text, YES);
    } simpleCompletion:nil]];

    UIImage *icon = destructive ? [UIImage systemImageNamed:@"exclamationmark.triangle"] : [UIImage systemImageNamed:@"square.and.pencil"];

    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeTextInput
                                             title:title
                                          subtitle:subtitle ?: @""
                                              icon:icon
                                           actions:actions
                                       placeholder:placeholder
                                       initialText:initialText
                                       secureEntry:NO
                                      keyboardType:UIKeyboardTypeDefault
                      shouldDismissOnBackgroundTap:(cancelText.length > 0)];
    [alert showInViewController:vc];
}

+ (void)showDestructiveTextFieldAlertIn:(UIViewController * _Nullable)vc
                                  title:(NSString *)title
                               subtitle:(NSString * _Nullable)subtitle
                            placeholder:(NSString * _Nullable)placeholder
                            initialText:(NSString * _Nullable)initialText
                            confirmText:(NSString * _Nullable)confirmText
                             cancelText:(NSString * _Nullable)cancelText
                                   icon:(UIImage * _Nullable)icon
                             completion:(AlertCompletionBlock)completion {
    NSMutableArray<PPAlertActionItem *> *actions = [NSMutableArray array];

    if (cancelText.length > 0) {
        [actions addObject:[PPAlertActionItem itemWithTitle:cancelText
                                                      style:PPAlertActionStyleCancel
                                                 completion:^(__unused NSString * _Nullable text, __unused BOOL didConfirm) {
            if (completion) completion(nil, NO);
        } simpleCompletion:nil]];
    }

    NSString *safeConfirmText = confirmText.length ? confirmText : (kLang(@"OK") ?: @"OK");
    [actions addObject:[PPAlertActionItem itemWithTitle:safeConfirmText
                                                  style:PPAlertActionStyleDestructive
                                             completion:^(NSString * _Nullable text, __unused BOOL didConfirm) {
        if (completion) completion(text, YES);
    } simpleCompletion:nil]];

    UIImage *effectiveIcon = icon ?: [UIImage systemImageNamed:@"exclamationmark.triangle"];

    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeTextInput
                                             title:title
                                          subtitle:subtitle ?: @""
                                              icon:effectiveIcon
                                           actions:actions
                                       placeholder:placeholder
                                       initialText:initialText
                                       secureEntry:NO
                                      keyboardType:UIKeyboardTypeDefault
                      shouldDismissOnBackgroundTap:(cancelText.length > 0)];
    [alert showInViewController:vc];
}

+ (void)showActionSheetIn:(UIViewController * _Nullable)vc
                    title:(NSString *)title
                 subtitle:(NSString * _Nullable)subtitle
                  actions:(NSArray<NSString *> *)actionTitles
             actionStyles:(NSArray<NSNumber *> * _Nullable)actionStyles
              cancelTitle:(NSString *)cancelTitle
               completion:(void(^ _Nullable)(NSInteger index))completion {
    NSMutableArray<PPAlertActionItem *> *actions = [NSMutableArray array];

    for (NSInteger idx = 0; idx < actionTitles.count; idx++) {
        NSString *actionTitle = actionTitles[idx];
        if (!actionTitle.length) continue;
        PPAlertActionStyle style = PPAlertActionStylePrimary;
        if (actionStyles && idx < actionStyles.count) {
            style = (PPAlertActionStyle)[actionStyles[idx] integerValue];
        }
        [actions addObject:[PPAlertActionItem itemWithTitle:actionTitle
                                                      style:style
                                                 completion:nil
                                           simpleCompletion:^{
            if (completion) completion(idx);
        }]];
    }

    if (cancelTitle.length > 0) {
        [actions addObject:[PPAlertActionItem itemWithTitle:cancelTitle
                                                      style:PPAlertActionStyleCancel
                                                 completion:nil
                                           simpleCompletion:^{
            if (completion) completion(-1);
        }]];
    }

    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeConfirmation
                                             title:title
                                          subtitle:subtitle ?: @""
                                              icon:[UIImage systemImageNamed:@"slider.horizontal.3"]
                                           actions:actions
                                       placeholder:nil
                                       initialText:nil
                                       secureEntry:NO
                                      keyboardType:UIKeyboardTypeDefault
                      shouldDismissOnBackgroundTap:(cancelTitle.length > 0)];
    [alert showInViewController:vc];
}

+ (void)showTextPromptIn:(UIViewController * _Nullable)vc
                    title:(NSString *)title
                 subtitle:(NSString * _Nullable)subtitle
              placeholder:(NSString * _Nullable)placeholder
              initialText:(NSString * _Nullable)initialText
              confirmText:(NSString * _Nullable)confirmText
               cancelText:(NSString * _Nullable)cancelText
               completion:(void(^)(NSString * _Nullable text))completion {
    [self showTextPromptIn:vc
                     title:title
                  subtitle:subtitle
               placeholder:placeholder
               initialText:initialText
               confirmText:confirmText
                cancelText:cancelText
               secureEntry:NO
              keyboardType:UIKeyboardTypeDefault
                completion:completion];
}

+ (void)showTextPromptIn:(UIViewController * _Nullable)vc
                    title:(NSString *)title
                 subtitle:(NSString * _Nullable)subtitle
              placeholder:(NSString * _Nullable)placeholder
              initialText:(NSString * _Nullable)initialText
              confirmText:(NSString * _Nullable)confirmText
               cancelText:(NSString * _Nullable)cancelText
              secureEntry:(BOOL)secureEntry
             keyboardType:(UIKeyboardType)keyboardType
               completion:(void(^)(NSString * _Nullable text))completion {
    NSMutableArray<PPAlertActionItem *> *actions = [NSMutableArray array];

    if (cancelText.length > 0) {
        [actions addObject:[PPAlertActionItem itemWithTitle:cancelText
                                                      style:PPAlertActionStyleCancel
                                                 completion:^(__unused NSString * _Nullable text, __unused BOOL didConfirm) {
            if (completion) completion(nil);
        } simpleCompletion:nil]];
    }

    NSString *safeConfirmText = confirmText.length ? confirmText : (kLang(@"OK") ?: @"OK");
    [actions addObject:[PPAlertActionItem itemWithTitle:safeConfirmText
                                                  style:PPAlertActionStylePrimary
                                             completion:^(NSString * _Nullable text, __unused BOOL didConfirm) {
        if (completion) completion(text);
    } simpleCompletion:nil]];

    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeTextInput
                                             title:title
                                          subtitle:subtitle ?: @""
                                              icon:nil
                                           actions:actions
                                       placeholder:placeholder
                                       initialText:initialText
                                       secureEntry:secureEntry
                                      keyboardType:keyboardType
                      shouldDismissOnBackgroundTap:(cancelText.length > 0)];
    [alert showInViewController:vc];
}

@end
