//
//  PPAlertHelper.m
//  Pure Pets
//
//  Reinvented from absolute first principles for iPhone & iPad.
//  Category-defining Apple modal architecture, unified reading axis,
//  zero geometric clipping flaws, hardware keyboard & pointer support.
//

#import "PPAlertHelper.h"
#import "Language.h"
#import "Styling.h"
#import "GM.h"
#import "PPDesignTokens.h"
#import "PPFirebaseSessionBridge.h"
#import <AudioToolbox/AudioToolbox.h>
#import <math.h>

#ifndef PrimaryTextClr
#define PrimaryTextClr (AppPrimaryTextClr ?: UIColor.labelColor)
#endif

#ifndef SeconderyTextClr
#define SeconderyTextClr (AppSecondaryTextClr ?: UIColor.secondaryLabelColor)
#endif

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

// MARK: - ORION Decision Surface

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
    self.alpha = highlighted ? 0.76 : 1.0;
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
@property (nonatomic, strong) UILabel *footnoteLabel;
@property (nonatomic, strong) UIStackView *buttonStackView;
@property (nonatomic, strong) NSLayoutConstraint *cardCenterYConstraint;
@property (nonatomic, strong) UIScrollView *contentScrollView;

@property (nonatomic, strong) PPAlertAppearance *appearance;
@property (nonatomic, assign) BOOL didPreparePresentation;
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
    _iconImage = icon ?: [UIImage systemImageNamed:_appearance.iconSystemName];
    _actionItems = actions ?: @[];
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
    [self applyStyling];
    [self buildActions];
    [self preparePresentationState];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

#pragma mark - First-Principles Hierarchy Construction

- (void)buildHierarchy {
    // A single quiet decision surface; no full-screen blur or duplicate badge.
    self.accessibilityViewIsModal = YES;
    self.dimmingView = [[UIView alloc] init];
    self.dimmingView.translatesAutoresizingMaskIntoConstraints = NO;
    self.dimmingView.backgroundColor = [UIColor colorWithWhite:0 alpha:0.46];
    self.dimmingView.isAccessibilityElement = NO;
    [self addSubview:self.dimmingView];

    UIButton *dismissButton = [UIButton buttonWithType:UIButtonTypeCustom];
    dismissButton.translatesAutoresizingMaskIntoConstraints = NO;
    dismissButton.isAccessibilityElement = NO;
    [dismissButton addTarget:self action:@selector(backgroundTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:dismissButton];

    self.cardContainerView = [[UIView alloc] init];
    self.cardContainerView.translatesAutoresizingMaskIntoConstraints = NO;
    self.cardContainerView.backgroundColor = AppForgroundColr ?: UIColor.secondarySystemBackgroundColor;
    self.cardContainerView.layer.cornerRadius = 26;
    self.cardContainerView.layer.cornerCurve = kCACornerCurveContinuous;
    self.cardContainerView.clipsToBounds = YES;
    self.cardContainerView.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    [self addSubview:self.cardContainerView];

    self.contentScrollView = [[UIScrollView alloc] init];
    self.contentScrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.contentScrollView.alwaysBounceVertical = NO;
    self.contentScrollView.showsHorizontalScrollIndicator = NO;
    self.contentScrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.contentScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.cardContainerView addSubview:self.contentScrollView];

    UIStackView *content = [[UIStackView alloc] init];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.axis = UILayoutConstraintAxisVertical;
    content.alignment = UIStackViewAlignmentFill;
    content.spacing = 12;
    content.semanticContentAttribute = self.cardContainerView.semanticContentAttribute;
    [self.contentScrollView addSubview:content];

    // One semantic anchor, on the reading edge in both Arabic and English.
    UIView *symbolRow = [[UIView alloc] init];
    self.badgeView = [[UIView alloc] init];
    self.badgeView.translatesAutoresizingMaskIntoConstraints = NO;
    self.badgeView.layer.cornerRadius = 14;
    self.badgeView.layer.cornerCurve = kCACornerCurveContinuous;
    self.badgeView.isAccessibilityElement = NO;
    [symbolRow addSubview:self.badgeView];
    self.iconView = [[UIImageView alloc] initWithImage:self.iconImage];
    self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
    self.iconView.contentMode = UIViewContentModeScaleAspectFit;
    self.iconView.isAccessibilityElement = NO;
    [self.badgeView addSubview:self.iconView];
    [content addArrangedSubview:symbolRow];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:PPFontBold(25)];
    self.titleLabel.textColor = PrimaryTextClr;
    self.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.titleLabel.numberOfLines = 0;
    self.titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.titleLabel.text = self.alertTitle;
    self.titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
    [content addArrangedSubview:self.titleLabel];

    self.subtitleLabel = [[UILabel alloc] init];
    self.subtitleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:PPFontRegular(16)];
    self.subtitleLabel.textColor = SeconderyTextClr;
    self.subtitleLabel.adjustsFontForContentSizeCategory = YES;
    self.subtitleLabel.numberOfLines = 0;
    self.subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.subtitleLabel.text = self.alertSubtitle;
    self.subtitleLabel.hidden = self.alertSubtitle.length == 0;
    [content addArrangedSubview:self.subtitleLabel];

    self.inputContainerView = [[UIView alloc] init];
    self.inputContainerView.backgroundColor = AppBackgroundClr ?: UIColor.systemBackgroundColor;
    self.inputContainerView.layer.cornerRadius = 14;
    self.inputContainerView.layer.cornerCurve = kCACornerCurveContinuous;
    self.inputContainerView.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    self.inputContainerView.hidden = self.type != PPAlertTypeTextInput;
    [content addArrangedSubview:self.inputContainerView];

    self.textField = [[UITextField alloc] init];
    self.textField.translatesAutoresizingMaskIntoConstraints = NO;
    self.textField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:PPFontMedium(16)];
    self.textField.textColor = PrimaryTextClr;
    self.textField.tintColor = AppPrimaryClr;
    self.textField.placeholder = self.textPlaceholder ?: @"";
    self.textField.accessibilityLabel = self.textPlaceholder.length ? self.textPlaceholder : self.alertTitle;
    self.textField.text = self.initialText ?: @"";
    self.textField.secureTextEntry = self.secureEntry;
    self.textField.keyboardType = self.keyboardType;
    if (self.verificationCode) {
        self.textField.textContentType = UITextContentTypeOneTimeCode;
        self.textField.autocorrectionType = UITextAutocorrectionTypeNo;
        self.textField.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
        self.textField.textAlignment = NSTextAlignmentCenter;
        self.textField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:25 weight:UIFontWeightMedium]];
    }
    self.textField.returnKeyType = UIReturnKeyDone;
    self.textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.textField.borderStyle = UITextBorderStyleNone;
    self.textField.textAlignment = self.verificationCode ? NSTextAlignmentCenter : Language.alignmentForCurrentLanguage;
    self.textField.adjustsFontForContentSizeCategory = YES;
    self.textField.delegate = self;
    [self.textField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];
    [self.inputContainerView addSubview:self.textField];

    self.footnoteLabel = [[UILabel alloc] init];
    self.footnoteLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:PPFontRegular(13)];
    self.footnoteLabel.textColor = SeconderyTextClr;
    self.footnoteLabel.adjustsFontForContentSizeCategory = YES;
    self.footnoteLabel.numberOfLines = 0;
    self.footnoteLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.footnoteLabel.hidden = YES;
    [content addArrangedSubview:self.footnoteLabel];

    self.buttonStackView = [[UIStackView alloc] init];
    self.buttonStackView.axis = UILayoutConstraintAxisVertical;
    self.buttonStackView.spacing = 8;
    self.buttonStackView.distribution = UIStackViewDistributionFill;
    self.buttonStackView.semanticContentAttribute = self.cardContainerView.semanticContentAttribute;
    [content addArrangedSubview:self.buttonStackView];
    [content setCustomSpacing:16 afterView:self.titleLabel];
    [content setCustomSpacing:20 afterView:self.subtitleLabel];

    UILayoutGuide *safe = self.safeAreaLayoutGuide;
    self.cardCenterYConstraint = [self.cardContainerView.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor];
    self.cardCenterYConstraint.priority = UILayoutPriorityDefaultHigh;
    NSLayoutConstraint *width = [self.cardContainerView.widthAnchor constraintEqualToConstant:UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad ? 440 : 366];
    width.priority = 999;
    NSLayoutConstraint *naturalHeight = [self.contentScrollView.heightAnchor constraintEqualToAnchor:self.contentScrollView.contentLayoutGuide.heightAnchor];
    naturalHeight.priority = 998;
    UILayoutGuide *frame = self.contentScrollView.frameLayoutGuide;
    UILayoutGuide *body = self.contentScrollView.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.dimmingView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.dimmingView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.dimmingView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.dimmingView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [dismissButton.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [dismissButton.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [dismissButton.topAnchor constraintEqualToAnchor:self.topAnchor],
        [dismissButton.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [self.cardContainerView.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        self.cardCenterYConstraint, width,
        [self.cardContainerView.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:20],
        [self.cardContainerView.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-20],
        [self.cardContainerView.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:12],
        [self.cardContainerView.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-12],
        [self.cardContainerView.bottomAnchor constraintLessThanOrEqualToAnchor:self.keyboardLayoutGuide.topAnchor constant:-12],
        [self.contentScrollView.leadingAnchor constraintEqualToAnchor:self.cardContainerView.leadingAnchor],
        [self.contentScrollView.trailingAnchor constraintEqualToAnchor:self.cardContainerView.trailingAnchor],
        [self.contentScrollView.topAnchor constraintEqualToAnchor:self.cardContainerView.topAnchor],
        [self.contentScrollView.bottomAnchor constraintEqualToAnchor:self.cardContainerView.bottomAnchor],
        naturalHeight,
        [body.widthAnchor constraintEqualToAnchor:frame.widthAnchor],
        [content.leadingAnchor constraintEqualToAnchor:body.leadingAnchor constant:24],
        [content.trailingAnchor constraintEqualToAnchor:body.trailingAnchor constant:-24],
        [content.topAnchor constraintEqualToAnchor:body.topAnchor constant:24],
        [content.bottomAnchor constraintEqualToAnchor:body.bottomAnchor constant:-24],
        [self.badgeView.leadingAnchor constraintEqualToAnchor:symbolRow.leadingAnchor],
        [self.badgeView.topAnchor constraintEqualToAnchor:symbolRow.topAnchor],
        [self.badgeView.bottomAnchor constraintEqualToAnchor:symbolRow.bottomAnchor],
        [self.badgeView.widthAnchor constraintEqualToConstant:44],
        [self.badgeView.heightAnchor constraintEqualToConstant:44],
        [self.iconView.centerXAnchor constraintEqualToAnchor:self.badgeView.centerXAnchor],
        [self.iconView.centerYAnchor constraintEqualToAnchor:self.badgeView.centerYAnchor],
        [self.iconView.widthAnchor constraintEqualToConstant:23],
        [self.iconView.heightAnchor constraintEqualToConstant:23],
        [self.textField.leadingAnchor constraintEqualToAnchor:self.inputContainerView.leadingAnchor constant:14],
        [self.textField.trailingAnchor constraintEqualToAnchor:self.inputContainerView.trailingAnchor constant:-14],
        [self.textField.topAnchor constraintEqualToAnchor:self.inputContainerView.topAnchor constant:(self.type == PPAlertTypeTextInput ? 12 : 0)],
        [self.textField.bottomAnchor constraintEqualToAnchor:self.inputContainerView.bottomAnchor constant:(self.type == PPAlertTypeTextInput ? -12 : 0)]
    ]];
    // Hidden arranged input views must be allowed to collapse without conflicts.
    [self.textField setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisVertical];
    for (UILabel *label in @[self.titleLabel, self.subtitleLabel, self.footnoteLabel]) {
        [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.cardContainerView.bounds) - 48;
    BOOL vertical = self.verificationCode || self.actionItems.count != 2 || UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    for (UIButton *button in self.buttonStackView.arrangedSubviews) {
        CGFloat required = [button.currentTitle sizeWithAttributes:@{NSFontAttributeName:button.titleLabel.font}].width + 32;
        if (required > (width - 8) / 2) vertical = YES;
    }
    UILayoutConstraintAxis axis = vertical ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    if (self.buttonStackView.axis != axis) {
        self.buttonStackView.axis = axis;
        self.buttonStackView.distribution = vertical ? UIStackViewDistributionFill : UIStackViewDistributionFillEqually;
    }
    self.inputContainerView.layer.borderColor = [[SeconderyTextClr colorWithAlphaComponent:0.30] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    CGSize viewport = self.contentScrollView.bounds.size;
    if (!CGSizeEqualToSize(viewport, self.lastContentViewportSize)) {
        self.lastContentViewportSize = viewport;
        if (self.textField.isFirstResponder && !self.isDismissingAlert) {
            CGRect field = [self.textField convertRect:self.textField.bounds toView:self.contentScrollView];
            [self.contentScrollView scrollRectToVisible:CGRectInset(field, 0, -8) animated:NO];
        }
    }
}

- (void)applyStyling {
    self.badgeView.backgroundColor = self.appearance.badgeBackgroundColor;
    self.iconView.tintColor = self.appearance.badgeForegroundColor;
}

#pragma mark - Action Buttons & iPad Pointer Interactions

- (void)buildActions {
    for (NSInteger idx = 0; idx < self.actionItems.count; idx += 1) {
        PPAlertActionItem *item = self.actionItems[idx];
        UIButton *button = [self actionButtonForItem:item];
        button.tag = idx;
        [button addTarget:self action:@selector(actionButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.buttonStackView addArrangedSubview:button];
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:52.0].active = YES;

        // iPad Pointer Hover Integration
        if (@available(iOS 13.4, *)) {
            UIPointerInteraction *pointer = [[UIPointerInteraction alloc] initWithDelegate:self];
            [button addInteraction:pointer];
        }
    }
}

- (UIButton *)actionButtonForItem:(PPAlertActionItem *)item {
    UIButton *button = [[PPAlertDecisionButton alloc] initWithFrame:CGRectZero];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.layer.cornerRadius = 15;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    BOOL emphasized = item.style == PPAlertActionStylePrimary || item.style == PPAlertActionStyleDestructive;
    button.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledFontForFont:emphasized ? PPFontBold(17) : PPFontMedium(16)];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.titleLabel.lineBreakMode = NSLineBreakByWordWrapping;
    button.contentEdgeInsets = UIEdgeInsetsMake(12, 14, 12, 14);
    [button setTitle:item.title forState:UIControlStateNormal];
    NSUInteger primaryCount = 0;
    for (PPAlertActionItem *candidate in self.actionItems) {
        if (candidate.style == PPAlertActionStylePrimary || candidate.style == PPAlertActionStyleDestructive) primaryCount++;
    }
    if (emphasized && primaryCount == 1) {
        UIColor *fill = item.style == PPAlertActionStyleDestructive ? [UIColor ppError] : (AppPrimaryClr ?: UIColor.systemBlueColor);
        button.backgroundColor = fill;
        [button setTitleColor:PPAlertActionForeground(fill) forState:UIControlStateNormal];
    } else {
        button.backgroundColor = AppBackgroundClr ?: UIColor.secondarySystemBackgroundColor;
        [button setTitleColor:item.style == PPAlertActionStyleDestructive ? [UIColor ppError] : PrimaryTextClr forState:UIControlStateNormal];
    }
    return button;
}

#pragma mark - Hardware Keyboard Support (iPad & Simulators)

- (BOOL)canBecomeFirstResponder {
    return YES;
}

- (NSArray<UIKeyCommand *> *)keyCommands {
    return @[
        [UIKeyCommand keyCommandWithInput:@"\r"
                            modifierFlags:0
                                   action:@selector(pp_keyboardConfirmAction)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputEscape
                            modifierFlags:0
                                   action:@selector(pp_keyboardCancelAction)]
    ];
}

- (void)pp_keyboardConfirmAction {
    for (NSInteger i = (NSInteger)self.actionItems.count - 1; i >= 0; i--) {
        PPAlertActionItem *item = self.actionItems[i];
        if (item.style == PPAlertActionStylePrimary || item.style == PPAlertActionStyleDestructive) {
            [self handleActionIndex:i];
            return;
        }
    }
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

- (void)textFieldDidChange:(UITextField *)textField {
    if (!self.verificationCode) return;
    NSMutableString *digits = [NSMutableString string];
    for (NSUInteger i = 0; i < textField.text.length && digits.length < 6; i++) {
        unichar c = [textField.text characterAtIndex:i];
        if (c >= 0x0660 && c <= 0x0669) c = c - 0x0660 + '0';
        if (c >= 0x06F0 && c <= 0x06F9) c = c - 0x06F0 + '0';
        if (c >= '0' && c <= '9') [digits appendFormat:@"%C", c];
    }
    textField.text = digits;
    for (UIButton *button in self.buttonStackView.arrangedSubviews) {
        if (self.actionItems[button.tag].style == PPAlertActionStylePrimary) {
            button.enabled = digits.length == 6;
            button.alpha = button.enabled ? 1.0 : 0.45;
        }
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    [self pp_keyboardConfirmAction];
    return YES;
}

#pragma mark - Presentation & Dismissal Lifecycle

- (void)preparePresentationState {
    if (self.didPreparePresentation) return;
    self.didPreparePresentation = YES;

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

    [self layoutIfNeeded];
    [self becomeFirstResponder];

    // Trigger Authentic Apple Semantic Haptic Feedback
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

    // Spring Animation Presentation
    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.cardContainerView.transform = CGAffineTransformIdentity;
        [UIView animateWithDuration:0.18 animations:^{
            self.dimmingView.alpha = 1.0;
            self.cardContainerView.alpha = 1.0;
        } completion:^(BOOL finished) {
            if (self.isDismissingAlert || !self.window) return;
            if (self.type == PPAlertTypeTextInput && self.autoFocusTextField) {
                [self.textField becomeFirstResponder];
            } else {
                UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, self.titleLabel);
            }
        }];
    } else {
        [UIView animateWithDuration:0.32
                              delay:0.0
             usingSpringWithDamping:0.92
              initialSpringVelocity:0.0
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            self.dimmingView.alpha = 1.0;
            self.cardContainerView.alpha = 1.0;
            self.cardContainerView.transform = CGAffineTransformIdentity;
        } completion:^(BOOL finished) {
            if (self.isDismissingAlert || !self.window) return;
            if (self.type == PPAlertTypeTextInput && self.autoFocusTextField) {
                [self.textField becomeFirstResponder];
            } else {
                UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, self.titleLabel);
            }
        }];
    }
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

    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.cardContainerView.transform = CGAffineTransformIdentity;
        [UIView animateWithDuration:0.15 animations:^{
            self.dimmingView.alpha = 0.0;
            self.cardContainerView.alpha = 0.0;
        } completion:^(BOOL finished) {
            [self removeFromSuperview];
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
            if (completion) completion();
        }];
    } else {
        [UIView animateWithDuration:0.22
                              delay:0.0
                            options:UIViewAnimationOptionCurveEaseIn
                         animations:^{
            self.dimmingView.alpha = 0.0;
            self.cardContainerView.alpha = 0.0;
            self.cardContainerView.transform = CGAffineTransformMakeTranslation(0, 5);
        } completion:^(BOOL finished) {
            [self removeFromSuperview];
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
            if (completion) completion();
        }];
    }
}

- (void)backgroundTapped {
    if (self.isDismissingAlert || !self.shouldDismissOnBackgroundTap) return;

    for (NSInteger idx = 0; idx < self.actionItems.count; idx += 1) {
        if (self.actionItems[idx].style == PPAlertActionStyleCancel) {
            [self handleActionIndex:idx];
            return;
        }
    }
    [self dismissWithCompletion:nil];
}

- (BOOL)accessibilityPerformEscape {
    if (!self.shouldDismissOnBackgroundTap || self.isDismissingAlert) return NO;
    [self backgroundTapped];
    return YES;
}

- (void)actionButtonTapped:(UIButton *)sender {
    if (self.isDismissingAlert) return;
    if (@available(iOS 10.0, *)) {
        UIImpactFeedbackGenerator *impact = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [impact impactOccurred];
    }
    [self handleActionIndex:sender.tag];
}

- (void)handleActionIndex:(NSInteger)idx {
    if (self.isDismissingAlert || idx < 0 || idx >= self.actionItems.count) return;
    PPAlertActionItem *item = self.actionItems[idx];
    NSString *inputText = PPAlertTrimmedText(self.textField.text);
    if (self.verificationCode && item.style == PPAlertActionStylePrimary && inputText.length != 6) return;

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

@implementation PPAlertHelper

+ (void)showVerificationCodeIn:(UIViewController *)vc title:(NSString *)title subtitle:(NSString *)subtitle placeholder:(NSString *)placeholder confirm:(NSString *)confirm cancel:(NSString *)cancel completion:(void (^)(NSString * _Nullable))completion {
    NSArray *actions = @[
        [PPAlertActionItem itemWithTitle:confirm style:PPAlertActionStylePrimary completion:^(NSString *text, BOOL didConfirm) { if (completion) completion(text); } simpleCompletion:nil],
        [PPAlertActionItem itemWithTitle:cancel style:PPAlertActionStyleCancel completion:nil simpleCompletion:^{ if (completion) completion(nil); }]
    ];
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeTextInput title:title subtitle:subtitle icon:[UIImage systemImageNamed:@"shield.checkered"] actions:actions placeholder:placeholder initialText:nil secureEntry:NO keyboardType:UIKeyboardTypeNumberPad shouldDismissOnBackgroundTap:NO];
    alert.verificationCode = YES;
    alert.textField.textContentType = UITextContentTypeOneTimeCode;
    alert.textField.autocorrectionType = UITextAutocorrectionTypeNo;
    alert.textField.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    alert.textField.textAlignment = NSTextAlignmentCenter;
    alert.textField.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:25 weight:UIFontWeightMedium]];
    alert.autoFocusTextField = YES;
    [alert showInViewController:vc];
    [alert textFieldDidChange:alert.textField];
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
    PPAlert *alert = [[PPAlert alloc] initWithType:PPAlertTypeError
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

+ (void)showErrorIn:(UIViewController * _Nullable)vc
              title:(NSString *)title
           subtitle:(NSString * _Nullable)subtitle {
    [self showFailIn:vc title:title subtitle:subtitle completion:nil];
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

    PPAlertActionStyle pStyle = (primaryStyle == UIAlertActionStyleDestructive) ? PPAlertActionStyleDestructive : PPAlertActionStylePrimary;
    PPAlertActionStyle sStyle = (secondaryStyle == UIAlertActionStyleDestructive) ? PPAlertActionStyleDestructive : PPAlertActionStyleSecondary;
    PPAlertActionStyle tStyle = (tertiaryStyle == UIAlertActionStyleCancel) ? PPAlertActionStyleCancel : PPAlertActionStyleSecondary;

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
