//  LeaveFeedbackViewController.m
//  Pure Pets — native, optional exit feedback.
#import "LeaveFeedbackViewController.h"
#import "PPFormEngine.h"
#import "PPDesignTokens.h"
#import <Pure_Pets-Swift.h>
#import <math.h>

static UIFont *PPExitFont(CGFloat size, UIFontTextStyle style, BOOL bold) {
    UIFont *base = bold ? [GM boldFontWithSize:size] : [GM MidFontWithSize:size];
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:
        base ?: [UIFont systemFontOfSize:size weight:bold ? UIFontWeightSemibold : UIFontWeightRegular]];
}

static UILabel *PPExitLabel(NSString *text, CGFloat size, UIFontTextStyle style, BOOL bold, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = PPExitFont(size, style, bold);
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = color;
    label.numberOfLines = 0;
    label.textAlignment = Language.alignmentForCurrentLanguage;
    return label;
}

static UIStackView *PPExitStack(NSArray<UIView *> *views, CGFloat spacing) {
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:views];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = spacing;
    stack.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    return stack;
}

@interface PPExitReasonControl : UIControl
@property (nonatomic, strong) UILabel *reasonLabel;
@property (nonatomic, strong) UIImageView *symbol;
@property (nonatomic, strong) UIImageView *indicator;
- (instancetype)initWithReason:(NSString *)reason icon:(NSString *)icon;
- (void)renderSelection:(BOOL)selected;
@end

@implementation PPExitReasonControl
- (instancetype)initWithReason:(NSString *)reason icon:(NSString *)icon {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.layer.cornerRadius = 10.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 0;
    self.symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium]]];
    self.symbol.contentMode = UIViewContentModeScaleAspectFit;
    self.symbol.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [self.symbol.widthAnchor constraintEqualToConstant:20],
        [self.symbol.heightAnchor constraintEqualToConstant:20]
    ]];
    self.reasonLabel = PPExitLabel(reason, 16, UIFontTextStyleBody, NO, UIColor.ppTextPrimary);
    self.indicator = [UIImageView new];
    self.indicator.contentMode = UIViewContentModeScaleAspectFit;
    [self.indicator.widthAnchor constraintEqualToConstant:22].active = YES;
    [self.indicator.heightAnchor constraintEqualToConstant:22].active = YES;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[self.symbol, self.reasonLabel, self.indicator]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12.0;
    row.semanticContentAttribute = self.semanticContentAttribute;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.userInteractionEnabled = NO;
    [self addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:PPSpaceSM],
        [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-PPSpaceSM],
        [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:PPSpaceMD],
        [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-PPSpaceMD],
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin]
    ]];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = reason;
    self.accessibilityHint = kLang(@"logout_feedback_reason_hint");
    [self renderSelection:NO];
    return self;
}
- (void)renderSelection:(BOOL)selected {
    self.selected = selected;
    self.backgroundColor = selected ? UIColor.ppSoftRose : UIColor.clearColor;
    self.symbol.tintColor = selected ? UIColor.ppAccentText : UIColor.ppTextSecondary;
    self.reasonLabel.textColor = UIColor.ppTextPrimary;
    self.indicator.image = selected ? [UIImage systemImageNamed:@"checkmark"] : nil;
    self.indicator.tintColor = UIColor.ppAccentText;
    UIColor *border = selected ? UIColor.ppAccentText : UIColor.ppSurfaceBorder;
    self.layer.borderWidth = selected || self.traitCollection.accessibilityContrast == UIAccessibilityContrastHigh ? 1.0 : 0.0;
    self.layer.borderColor = [border resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self renderSelection:self.selected];
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.75 : 1;
}
@end

@interface LeaveFeedbackViewController () <UITextViewDelegate>
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) PPFormEngineView *feedbackForm;
@property (nonatomic, strong) UITextView *customReasonField;
@property (nonatomic, strong) NSArray<NSString *> *reasons;
@property (nonatomic, strong) NSArray<PPExitReasonControl *> *reasonControls;
@property (nonatomic, assign) NSInteger selectedReasonIndex;
@property (nonatomic, strong) UIButton *logoutButton;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) UIStackView *topBar;
@property (nonatomic, strong) UIStackView *actionStack;
@property (nonatomic, strong) UILabel *errorLabel;
@property (nonatomic, strong) UIImageView *errorIcon;
@property (nonatomic, strong) UIStackView *errorStack;
@property (nonatomic, assign) BOOL isSigningOut;
@property (nonatomic, strong) UIStackView *contentStack;
@property (nonatomic, strong) UIStackView *feedbackStack;
@property (nonatomic, strong) UIView *reasonSurface;
@property (nonatomic, strong) UIButton *feedbackToggle;
@property (nonatomic, strong) UIImageView *feedbackIcon;
@property (nonatomic, strong) UILabel *feedbackTitleLabel;
@property (nonatomic, strong) UIImageView *feedbackChevron;
@property (nonatomic, assign) BOOL feedbackExpanded;
@property (nonatomic, assign) CGFloat preferredDetentHeight;
@property (nonatomic, assign) BOOL dismissing;

@end

@implementation LeaveFeedbackViewController

- (void)pp_presentFrom:(UIViewController *)presenter {
    if (presenter.presentedViewController || presenter.isBeingDismissed) return;
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    self.preferredDetentHeight = 320.0;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        if (@available(iOS 16.0, *)) {
            __weak typeof(self) weakSelf = self;
            sheet.detents = @[
                [UISheetPresentationControllerDetent customDetentWithIdentifier:@"pp.logout.content"
                    resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
                        CGFloat desired = weakSelf.preferredDetentHeight;
                        return MIN(MAX(204.0, desired), context.maximumDetentValue * 0.90);
                    }],
                UISheetPresentationControllerDetent.largeDetent
            ];
            sheet.selectedDetentIdentifier = @"pp.logout.content";
        } else {
            sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent,
                              UISheetPresentationControllerDetent.largeDetent];
            sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
        }
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 28.0;
        sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
    }
    [presenter presentViewController:self animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.ppBackground;
    self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.view.accessibilityIdentifier = @"logout.confirmation.sheet";
    self.selectedReasonIndex = -1;
    self.reasons = @[kLang(@"reason_toomany_notifications"), kLang(@"reason_not_useful"),
        kLang(@"reason_temp_break"), kLang(@"reason_other")];
    [self pp_buildUI];
    [self pp_render];
}

- (UIView *)pp_header {
    UIView *plate = [UIView new];
    plate.backgroundColor = UIColor.ppSoftRose;
    plate.layer.cornerRadius = 26.0;
    plate.layer.cornerCurve = kCACornerCurveContinuous;

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"rectangle.portrait.and.arrow.right"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold]]];
    icon.tintColor = UIColor.ppError;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [plate addSubview:icon];
    [NSLayoutConstraint activateConstraints:@[
        [plate.widthAnchor constraintEqualToConstant:52.0],
        [plate.heightAnchor constraintEqualToConstant:52.0],
        [icon.centerXAnchor constraintEqualToAnchor:plate.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:plate.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:26.0],
        [icon.heightAnchor constraintEqualToConstant:26.0]
    ]];
    plate.isAccessibilityElement = NO;
    icon.isAccessibilityElement = NO;

    UILabel *title = PPExitLabel(kLang(@"logout_sheet_title"), 22, UIFontTextStyleTitle2, YES, UIColor.ppTextPrimary);
    title.textAlignment = NSTextAlignmentCenter;
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *subtitle = PPExitLabel(kLang(@"logout_sheet_message"), 15, UIFontTextStyleSubheadline, NO, UIColor.ppTextSecondary);
    subtitle.textAlignment = NSTextAlignmentCenter;
    UIStackView *copy = PPExitStack(@[title, subtitle], PPSpaceXS);
    copy.alignment = UIStackViewAlignmentCenter;

    UIStackView *header = PPExitStack(@[plate, copy], PPSpaceMD);
    header.alignment = UIStackViewAlignmentCenter;
    header.axis = UILayoutConstraintAxisVertical;
    [plate setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return header;
}

- (PPFormEngineView *)pp_feedbackForm {
    PPFormStyle *style = [PPFormStyle defaultStyle];
    style.cardBackgroundColor = UIColor.clearColor;
    style.cardBorderWidth = 0;
    style.shadowOpacity = 0;
    style.groupedMode = NO;
    style.hideAccentStrip = YES;
    style.accentTop = 0;
    style.fieldBackgroundColor = [GM AppForegroundColor];
    style.fieldBorderColor = UIColor.ppSurfaceBorder;
    style.fieldBorderWidth = 1;
    style.accentColor = UIColor.ppAccentText;
    style.primaryTextColor = UIColor.ppTextPrimary;
    style.secondaryTextColor = UIColor.ppTextSecondary;
    style.titleFont = PPExitFont(14, UIFontTextStyleSubheadline, YES);
    style.inputFont = PPExitFont(16, UIFontTextStyleBody, NO);
    style.placeholderFont = PPExitFont(15, UIFontTextStyleBody, NO);
    style.fieldCornerRadius = PPCornerSmall;
    style.fieldLeading = 0;
    style.fieldTrailing = 0;
    style.fieldTopInset = PPSpaceXS;
    style.fieldBottomInset = PPSpaceXS;
    style.titleToFieldSpacing = PPSpaceSM;
    style.fieldHorizontalInset = PPSpaceSM;
    style.rowBottomInset = 0;
    style.minimumTextViewFieldHeight = 76;
    PPFormEngineView *form = [[PPFormEngineView alloc] initWithStyle:style];
    PPFormFieldConfig *field = [PPFormFieldConfig fieldWithIdentifier:@"logout.feedback"
        title:kLang(@"logout_feedback_field") placeholder:kLang(@"typeyourreason") inputType:PPFormInputTypeTextView];
    field.required = NO;
    [form setFields:@[field]];
    PPFormFieldRowView *row = [form rowForIdentifier:field.identifier];
    row.titleLabel.numberOfLines = 0;
    row.titleLabel.adjustsFontSizeToFitWidth = NO;
    row.titleLabel.adjustsFontForContentSizeCategory = YES;
    row.externalTextViewDelegate = self;
    self.customReasonField = row.textView;
    self.customReasonField.adjustsFontForContentSizeCategory = YES;
    self.customReasonField.returnKeyType = UIReturnKeyDone;
    self.customReasonField.accessibilityIdentifier = field.identifier;
    self.customReasonField.accessibilityLabel = field.title;
    return form;
}

- (UIButton *)pp_buttonWithTitle:(NSString *)title destructive:(BOOL)destructive action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.attributedTitle = [[NSAttributedString alloc] initWithString:title
        attributes:@{NSFontAttributeName:PPExitFont(18, UIFontTextStyleHeadline, YES)}];
    config.baseForegroundColor = destructive ? UIColor.ppError : UIColor.ppTextPrimary;
    config.background.backgroundColor = UIColor.ppSurface;
    config.background.strokeColor = destructive ? UIColor.ppError : UIColor.ppSurfaceBorder;
    config.background.strokeWidth = 1.0;
    config.background.cornerRadius = PPCornerMedium;
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceMD, PPSpaceBase, PPSpaceMD, PPSpaceBase);
    config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    if (destructive) {
        UIImage *symbol = [UIImage systemImageNamed:@"rectangle.portrait.and.arrow.right"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold]];
        config.image = [symbol imageFlippedForRightToLeftLayoutDirection];
        config.imagePlacement = NSDirectionalRectEdgeLeading;
        config.imagePadding = PPSpaceSM;
    }
    button.configuration = config;
    button.tintColor = destructive ? UIColor.ppError : UIColor.ppTextPrimary;
    button.titleLabel.numberOfLines = 0;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPButtonHeightLG].active = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIButton *)pp_cancelButton {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    UIImage *closeSymbol = [UIImage systemImageNamed:@"xmark"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]];
    config.image = [closeSymbol imageFlippedForRightToLeftLayoutDirection];
    config.imagePlacement = NSDirectionalRectEdgeLeading;
    config.imagePadding = PPSpaceXS;
    config.attributedTitle = [[NSAttributedString alloc] initWithString:kLang(@"logout_stay_signed_in")
        attributes:@{NSFontAttributeName:PPExitFont(15, UIFontTextStyleBody, YES)}];
    config.baseForegroundColor = UIColor.ppAccentText;
    config.background.backgroundColor = UIColor.clearColor;
    config.background.strokeColor = UIColor.clearColor;
    config.background.strokeWidth = 0.0;
    config.contentInsets = NSDirectionalEdgeInsetsMake(PPSpaceXS, 0, PPSpaceXS, 0);
    config.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    button.configuration = config;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    button.accessibilityIdentifier = @"logout.cancel";
    button.accessibilityLabel = kLang(@"logout_stay_signed_in");
    button.accessibilityHint = kLang(@"logout_cancel_hint");
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin].active = YES;
    [button addTarget:self action:@selector(cancelTapped) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)pp_buildUI {
    self.scrollView = [UIScrollView new];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.alwaysBounceVertical = NO;
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [self.view addSubview:self.scrollView];

    NSArray *symbols = @[@"bell.slash", @"hand.thumbsdown", @"moon.zzz", @"ellipsis.bubble"];
    NSMutableArray *controls = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.reasons.count; i++) {
        PPExitReasonControl *control = [[PPExitReasonControl alloc] initWithReason:self.reasons[i] icon:symbols[i]];
        control.tag = i;
        control.accessibilityIdentifier = [NSString stringWithFormat:@"logout.reason.%lu", (unsigned long)i];
        [control addTarget:self action:@selector(reasonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [controls addObject:control];
    }
    self.reasonControls = controls;
    self.feedbackForm = [self pp_feedbackForm];

    UILabel *privacy = PPExitLabel(kLang(@"logout_feedback_local_only"), 13, UIFontTextStyleFootnote, NO, UIColor.ppTextSecondary);
    UIStackView *reasonsStack = PPExitStack(controls, 2.0);
    self.reasonSurface = [UIView new];
    self.reasonSurface.backgroundColor = UIColor.ppSurface;
    self.reasonSurface.layer.cornerRadius = PPCornerMedium;
    self.reasonSurface.layer.cornerCurve = kCACornerCurveContinuous;
    self.reasonSurface.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    self.reasonSurface.layer.borderColor = [UIColor.ppSurfaceBorder resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.reasonSurface.clipsToBounds = YES;
    [self.reasonSurface addSubview:reasonsStack];
    [NSLayoutConstraint activateConstraints:@[
        [reasonsStack.leadingAnchor constraintEqualToAnchor:self.reasonSurface.leadingAnchor constant:PPSpaceXS],
        [reasonsStack.trailingAnchor constraintEqualToAnchor:self.reasonSurface.trailingAnchor constant:-PPSpaceXS],
        [reasonsStack.topAnchor constraintEqualToAnchor:self.reasonSurface.topAnchor constant:PPSpaceXS],
        [reasonsStack.bottomAnchor constraintEqualToAnchor:self.reasonSurface.bottomAnchor constant:-PPSpaceXS]
    ]];
    self.feedbackStack = PPExitStack(@[privacy, self.reasonSurface, self.feedbackForm], PPSpaceSM);

    self.feedbackToggle = [UIButton buttonWithType:UIButtonTypeCustom];
    self.feedbackToggle.translatesAutoresizingMaskIntoConstraints = NO;
    self.feedbackToggle.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.feedbackToggle.backgroundColor = UIColor.ppSurface;
    self.feedbackToggle.layer.cornerRadius = PPCornerMedium;
    self.feedbackToggle.layer.cornerCurve = kCACornerCurveContinuous;
    self.feedbackToggle.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    self.feedbackToggle.layer.borderColor = [UIColor.ppSurfaceBorder resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.feedbackToggle.accessibilityIdentifier = @"logout.feedback.toggle";
    self.feedbackToggle.accessibilityTraits = UIAccessibilityTraitButton;
    self.feedbackToggle.accessibilityLabel = kLang(@"logout_feedback_expand");
    [self.feedbackToggle addTarget:self action:@selector(pp_toggleFeedback) forControlEvents:UIControlEventTouchUpInside];

    self.feedbackIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"text.bubble"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium]]];
    self.feedbackIcon.tintColor = UIColor.ppAccentText;
    self.feedbackIcon.contentMode = UIViewContentModeScaleAspectFit;
    self.feedbackIcon.translatesAutoresizingMaskIntoConstraints = NO;
    self.feedbackTitleLabel = PPExitLabel(kLang(@"logout_feedback_expand"), 15, UIFontTextStyleBody, YES, UIColor.ppTextPrimary);
    self.feedbackTitleLabel.numberOfLines = 2;
    self.feedbackChevron = [UIImageView new];
    self.feedbackChevron.contentMode = UIViewContentModeScaleAspectFit;
    self.feedbackChevron.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *toggleSpacer = [UIView new];
    [toggleSpacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *toggleRow = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.feedbackIcon, self.feedbackTitleLabel, toggleSpacer, self.feedbackChevron
    ]];
    toggleRow.axis = UILayoutConstraintAxisHorizontal;
    toggleRow.alignment = UIStackViewAlignmentCenter;
    toggleRow.spacing = PPSpaceSM;
    toggleRow.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    toggleRow.translatesAutoresizingMaskIntoConstraints = NO;
    toggleRow.userInteractionEnabled = NO;
    [self.feedbackToggle addSubview:toggleRow];
    [NSLayoutConstraint activateConstraints:@[
        [self.feedbackIcon.widthAnchor constraintEqualToConstant:20.0],
        [self.feedbackIcon.heightAnchor constraintEqualToConstant:20.0],
        [self.feedbackChevron.widthAnchor constraintEqualToConstant:16.0],
        [self.feedbackChevron.heightAnchor constraintEqualToConstant:16.0],
        [toggleRow.leadingAnchor constraintEqualToAnchor:self.feedbackToggle.leadingAnchor constant:PPSpaceMD],
        [toggleRow.trailingAnchor constraintEqualToAnchor:self.feedbackToggle.trailingAnchor constant:-PPSpaceMD],
        [toggleRow.topAnchor constraintEqualToAnchor:self.feedbackToggle.topAnchor constant:PPSpaceSM],
        [toggleRow.bottomAnchor constraintEqualToAnchor:self.feedbackToggle.bottomAnchor constant:-PPSpaceSM],
        [self.feedbackToggle.heightAnchor constraintGreaterThanOrEqualToConstant:48.0]
    ]];
    self.feedbackToggle.isAccessibilityElement = YES;
    [self pp_updateFeedbackToggle];

    self.errorLabel = PPExitLabel(@"", 14, UIFontTextStyleFootnote, YES, UIColor.ppTextPrimary);
    self.errorLabel.accessibilityIdentifier = @"logout.error";
    self.errorLabel.accessibilityTraits = UIAccessibilityTraitStaticText;
    self.errorIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"exclamationmark.circle.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]]];
    self.errorIcon.tintColor = UIColor.ppError;
    self.errorIcon.contentMode = UIViewContentModeScaleAspectFit;
    [self.errorIcon.widthAnchor constraintEqualToConstant:20.0].active = YES;
    [self.errorIcon.heightAnchor constraintEqualToConstant:20.0].active = YES;
    self.errorIcon.isAccessibilityElement = NO;
    self.errorStack = PPExitStack(@[self.errorIcon, self.errorLabel], PPSpaceSM);
    self.errorStack.axis = UILayoutConstraintAxisHorizontal;
    self.errorStack.alignment = UIStackViewAlignmentCenter;
    self.errorStack.layoutMarginsRelativeArrangement = YES;
    self.errorStack.layoutMargins = UIEdgeInsetsMake(PPSpaceSM, PPSpaceMD, PPSpaceSM, PPSpaceMD);
    self.errorStack.backgroundColor = UIColor.ppSoftRose;
    self.errorStack.layer.cornerRadius = PPCornerSmall;
    self.errorStack.layer.cornerCurve = kCACornerCurveContinuous;
    self.errorStack.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    self.errorStack.layer.borderColor = [UIColor.ppSurfaceBorder resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.errorStack.clipsToBounds = YES;
    self.errorStack.accessibilityIdentifier = @"logout.error.container";
    self.errorStack.isAccessibilityElement = NO;
    self.errorStack.hidden = YES;

    self.cancelButton = [self pp_cancelButton];
    UIView *topBarSpacer = [UIView new];
    self.topBar = PPExitStack(@[self.cancelButton, topBarSpacer], 0.0);
    self.topBar.axis = UILayoutConstraintAxisHorizontal;
    self.topBar.alignment = UIStackViewAlignmentCenter;
    self.topBar.distribution = UIStackViewDistributionFill;

    self.contentStack = PPExitStack(@[[self pp_header], self.feedbackToggle, self.errorStack], PPSpaceMD);
    [self.scrollView addSubview:self.contentStack];

    self.logoutButton = [self pp_buttonWithTitle:kLang(@"logout") destructive:YES action:@selector(logoutTapped)];
    self.logoutButton.accessibilityIdentifier = @"logout.confirm";
    self.logoutButton.accessibilityLabel = kLang(@"logout");
    self.logoutButton.accessibilityHint = kLang(@"logout_confirm_hint");
    self.actionStack = PPExitStack(@[self.logoutButton], 0.0);
    self.actionStack.alignment = UIStackViewAlignmentFill;
    self.actionStack.distribution = UIStackViewDistributionFill;

    [self.view addSubview:self.topBar];
    [self.view addSubview:self.actionStack];
    [NSLayoutConstraint activateConstraints:@[
        [self.topBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.topBar.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:PPScreenMargin],
        [self.topBar.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-PPScreenMargin],
        [self.topBar.heightAnchor constraintGreaterThanOrEqualToConstant:PPTouchTargetMin],

        [self.scrollView.topAnchor constraintEqualToAnchor:self.topBar.bottomAnchor constant:PPSpaceSM],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.actionStack.topAnchor constant:-PPSpaceSM],

        [self.contentStack.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor constant:PPSpaceBase],
        [self.contentStack.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor constant:PPScreenMargin],
        [self.contentStack.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor constant:-PPScreenMargin],
        [self.contentStack.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor constant:-PPSpaceBase],
        [self.contentStack.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor constant:-2 * PPScreenMargin],

        [self.actionStack.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:PPScreenMargin],
        [self.actionStack.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-PPScreenMargin],
        [self.actionStack.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-PPSpaceSM]
    ]];
}

- (void)pp_updateFeedbackToggle {
    self.feedbackTitleLabel.text = kLang(@"logout_feedback_expand");
    self.feedbackChevron.image = [UIImage systemImageNamed:self.feedbackExpanded ? @"chevron.up" : @"chevron.down"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]];
    self.feedbackChevron.tintColor = UIColor.ppTextSecondary;
    self.feedbackToggle.accessibilityLabel = kLang(@"logout_feedback_expand");
    self.feedbackToggle.accessibilityValue = kLang(self.feedbackExpanded ? @"logout_feedback_expanded" : @"logout_feedback_collapsed");
    self.feedbackToggle.accessibilityHint = kLang(self.feedbackExpanded ? @"logout_feedback_collapse_hint" : @"logout_feedback_expand_hint");
}

- (void)pp_toggleFeedback {
    if (self.isSigningOut || self.dismissing) return;
    self.feedbackExpanded = !self.feedbackExpanded;
    if (!self.feedbackExpanded) [self.view endEditing:YES];
    if (self.feedbackExpanded) {
        [self.contentStack insertArrangedSubview:self.feedbackStack atIndex:2];
    } else {
        [self.contentStack removeArrangedSubview:self.feedbackStack];
        [self.feedbackStack removeFromSuperview];
    }
    [self pp_updateFeedbackToggle];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];

    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = self.sheetPresentationController;
        BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
        if (@available(iOS 16.0, *)) {
            // Refit to the measured content height; the larger native detent remains available by dragging.
            [sheet invalidateDetents];
            void (^selectContentDetent)(void) = ^{
                sheet.selectedDetentIdentifier = @"pp.logout.content";
                [self.view layoutIfNeeded];
            };
            if (reduceMotion) [UIView performWithoutAnimation:selectContentDetent];
            else [sheet animateChanges:selectContentDetent];
        } else {
            NSString *targetDetent = self.feedbackExpanded
                ? UISheetPresentationControllerDetentIdentifierLarge
                : UISheetPresentationControllerDetentIdentifierMedium;
            if (reduceMotion) {
                [UIView performWithoutAnimation:^{ sheet.selectedDetentIdentifier = targetDetent; }];
            } else {
                [sheet animateChanges:^{ sheet.selectedDetentIdentifier = targetDetent; }];
            }
        }
    }
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,
        self.feedbackExpanded ? self.reasonControls.firstObject : self.feedbackToggle);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    CGFloat width = CGRectGetWidth(self.contentStack.bounds);
    if (width <= 0.0) return;

    CGSize contentSize = [self.contentStack systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
        withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGSize actionSize = [self.actionStack systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
        withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];

    CGFloat topBarHeight = MAX(PPTouchTargetMin, CGRectGetHeight(self.topBar.bounds));
    CGFloat safeAreaHeight = self.view.safeAreaInsets.top + self.view.safeAreaInsets.bottom;
    CGFloat fixedSpacing = topBarHeight + PPSpaceSM * 3.0 + PPSpaceBase * 2.0 + safeAreaHeight;
    CGFloat desired = ceil(contentSize.height + actionSize.height + fixedSpacing);
    if (fabs(self.preferredDetentHeight - desired) > 1.0) {
        self.preferredDetentHeight = desired;
        if (@available(iOS 16.0, *)) [self.sheetPresentationController invalidateDetents];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (self.isViewLoaded) {
        CGColorRef border = [UIColor.ppSurfaceBorder resolvedColorWithTraitCollection:self.traitCollection].CGColor;
        self.reasonSurface.layer.borderColor = border;
        self.feedbackToggle.layer.borderColor = border;
        self.errorStack.layer.borderColor = border;
        [self pp_updateFeedbackToggle];
        [self.view setNeedsLayout];
    }
}

- (void)pp_render {
    for (PPExitReasonControl *control in self.reasonControls) {
        [control renderSelection:control.tag == self.selectedReasonIndex];
        control.enabled = !self.isSigningOut;
    }
    self.feedbackToggle.enabled = !self.isSigningOut;
    self.logoutButton.enabled = !self.isSigningOut;
    self.cancelButton.enabled = !self.isSigningOut;
    self.modalInPresentation = self.isSigningOut;
    [self.feedbackForm setFieldEnabled:!self.isSigningOut identifier:@"logout.feedback"];

    UIButtonConfiguration *config = self.logoutButton.configuration;
    NSString *actionTitle = kLang(self.isSigningOut ? @"logging_out" : @"logout");
    config.attributedTitle = [[NSAttributedString alloc] initWithString:actionTitle
        attributes:@{NSFontAttributeName:PPExitFont(18, UIFontTextStyleHeadline, YES)}];
    config.showsActivityIndicator = self.isSigningOut;
    if (self.isSigningOut) {
        config.image = nil;
    } else {
        UIImage *symbol = [UIImage systemImageNamed:@"rectangle.portrait.and.arrow.right"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold]];
        config.image = [symbol imageFlippedForRightToLeftLayoutDirection];
    }
    self.logoutButton.configuration = config;
    self.logoutButton.accessibilityLabel = actionTitle;
}

- (void)reasonTapped:(PPExitReasonControl *)sender {
    if (self.isSigningOut) return;
    self.selectedReasonIndex = self.selectedReasonIndex == sender.tag ? -1 : sender.tag;
    [self.customReasonField resignFirstResponder];
    [self pp_render];
}
- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text {
    if ([text isEqualToString:@"\n"]) { [textView resignFirstResponder]; return NO; }
    return YES;
}
- (void)textViewDidBeginEditing:(UITextView *)textView {
    if (@available(iOS 15.0, *)) {
        self.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.view layoutIfNeeded];
        CGRect rect = [textView convertRect:textView.bounds toView:self.scrollView];
        [self.scrollView scrollRectToVisible:rect animated:!UIAccessibilityIsReduceMotionEnabled()];
    });
}
- (void)cancelTapped {
    if (self.isSigningOut || self.dismissing) return;
    self.dismissing = YES;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)logoutTapped {
    if (self.isSigningOut || self.dismissing) return;
    [self.view endEditing:YES];
    NSString *selectedReason = self.selectedReasonIndex >= 0 ? self.reasons[self.selectedReasonIndex] : @"";
    NSString *typedReason = [self.feedbackForm valueForIdentifier:@"logout.feedback"];
    NSString *finalReason = typedReason.length > 0 ? typedReason : selectedReason;
    // Existing feedback is local-only; avoid putting user-entered text in logs.
    NSLog(@"User logout feedback provided: %@", finalReason.length ? @"YES" : @"NO");
    self.isSigningOut = YES;
    self.errorStack.hidden = YES;
    [self pp_render];
    [UserManager.sharedManager signOutCurrentUserWithCompletion:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                self.isSigningOut = NO;
                self.errorLabel.text = kLang(@"logout_failed_message");
                self.errorStack.hidden = NO;
                [self pp_render];
                UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.errorLabel.text);
                [self.view layoutIfNeeded];
                [self.scrollView scrollRectToVisible:[self.errorStack convertRect:self.errorStack.bounds toView:self.scrollView]
                    animated:!UIAccessibilityIsReduceMotionEnabled()];
                return;
            }
            [self dismissViewControllerAnimated:YES completion:^{
                [[NSNotificationCenter defaultCenter] postNotificationName:@"stopAllListener" object:self userInfo:nil];
                if (self.onLogout) self.onLogout();
            }];
        });
    }];
}
@end
